---@class NorskenAuras
local NRSKNUI = _G.NorskenAuras
---@class CDMModule
local CDM = NRSKNUI:GetModule('CDM')
local Apply = NRSKNUI.Enum.Apply
local L = NRSKNUI.Libs.AL
local Theme = NRSKNUI.Theme
local ToTenths = NRSKNUI.Pixel.ToTenths
local PixelStepper = NRSKNUI.Pixel.PixelStepper
local rowH = Theme.rowHeight

local tinsert = table.insert
local pairs, ipairs = pairs, ipairs

---@class NRSKNUI.CDMDisplayTab
local DisplayTab = NRSKNUI.CDMDisplayTab
local AuraLook = NRSKNUI.GUIAuraLook
local Assign = AuraLook.Assign
local Differ = AuraLook.Differ
local SizeRows = AuraLook.SizeRows

local ANCHOR_TYPES = {
    { value = 'SCREEN',      text = L['Screen Center'] },
    { value = 'UIPARENT',    text = L['Screen (UIParent)'] },
    { value = 'SELECTFRAME', text = L['Select Frame'] },
    { value = 'NAMEPLATE',   text = L['Nameplate'] },
}
local ANCHOR_UNITS = NRSKNUI.ChoiceOptions(NRSKNUI.NAMEPLATE_UNITS, {
    target = L['Target'],
    focus = L['Focus'],
})
local STRATA = {
    { value = 'INHERIT',           text = L['Inherited'] },
    { value = 'BACKGROUND',        text = L['Background'] },
    { value = 'LOW',               text = L['Low'] },
    { value = 'MEDIUM',            text = L['Medium'] },
    { value = 'HIGH',              text = L['High'] },
    { value = 'DIALOG',            text = L['Dialog'] },
    { value = 'FULLSCREEN',        text = L['Fullscreen'] },
    { value = 'FULLSCREEN_DIALOG', text = L['Fullscreen Dialog'] },
    { value = 'TOOLTIP',           text = L['Tooltip'] },
}

local MATCH_SIDES = {
    { value = 'BELOW', text = L['Below'] },
    { value = 'ABOVE', text = L['Above'] },
    { value = 'NONE',  text = L['Width Only'] },
}

-- Match Width marks the groups holding a role
local ANCHOR_ROLES = {
    primary = { indicator = 'P', name = L['Class Primary'] },
    secondary = { indicator = 'S', name = L['Class Secondary'] },
}

-- An attached bar's Y Offset is its distance from the group, saved apart from its own spot
---@param display CDMDisplay
---@return string
local function YOffsetKey(display)
    return CDM:IsAttached(display) and 'MatchYOffset' or 'YOffset'
end

---@param card table
---@param page table
---@param style table
---@param set fun(path: string[], value: any, part: NorskenCore.Apply)
---@param mixed fun(path: (string|number)[], default: any?): KajiGUIMixedEntry[]? where the displays edited together disagree (AuraLook.Differ)
---@param displays table[] the displays this edits: one, a group's or a multi selection's, each written to
---@param apply fun(part: NorskenCore.Apply) rebuilds them, which places them again
---@param maxSize number
---@param noSize boolean? a text display fits its text
local function PositionAndSize(card, page, style, set, mixed, displays, apply, maxSize, noSize)
    -- a setting is there when it means something for any of them, as WA shows every option across a selection
    local function any(test)
        for _, display in ipairs(displays) do
            if test(display) then return true end
        end
        return false
    end
    local first = displays[1]

    -- named per type: a mixed selection builds this once for each type on one page
    local ownWidthGroup, matchedGroup, freeGroup = 'cdm:ownWidth:' .. first.type, 'cdm:matched:' .. first.type, 'cdm:free:' .. first.type
    local movableGroup = 'cdm:movable:' .. first.type
    -- On a class no group holds its role on, a matched bar is at its own width and spot
    page:SetCondition(ownWidthGroup, function() return any(function(d) return not CDM:GetMatchedWidth(d) end) end)
    page:SetCondition(matchedGroup, function() return any(function(d) return d.MatchWidth ~= nil end) end)
    -- A dynamic group places its icons itself, an attached bar only moves up and down
    page:SetCondition(movableGroup, function() return any(function(d) return not CDM:IsDynamic(d.parent) end) end)
    page:SetCondition(freeGroup, function()
        return any(function(d) return not CDM:IsDynamic(d.parent) and not CDM:IsAttached(d) end)
    end)

    -- offsets, strata and Match Width live on the display itself, not its style
    local function itself(display) return display end
    local placed = Differ(displays, itself)

    -- Match Width only reaches the bars outside a dynamic group
    local bars = {}
    for _, display in ipairs(displays) do
        if display.type == 'bar' and not CDM:IsDynamic(display.parent) then
            bars[#bars + 1] = display
        end
    end
    local matched = Differ(bars, itself)
    if bars[1] then
        local groups, hasRole = {}, false
        for groupId, other in pairs(CDM.db.Displays) do
            if other.type == 'dynamicgroup' then
                local role = other.UFAnchor and ANCHOR_ROLES[other.UFAnchor]
                hasRole = hasRole or role ~= nil
                groups[#groups + 1] = {
                    value = groupId,
                    text = other.name or groupId,
                    indicator = role and role.indicator,
                    tooltip = role and role.name,
                }
            end
        end
        table.sort(groups, function(x, y) return x.text < y.text end)
        tinsert(groups, 1, { value = 'none', text = L['None'] })
        tinsert(groups, 2, { value = 'primary', text = ANCHOR_ROLES.primary.name, indicator = ANCHOR_ROLES.primary.indicator })
        tinsert(groups, 3, { value = 'secondary', text = ANCHOR_ROLES.secondary.name, indicator = ANCHOR_ROLES.secondary.indicator })

        local function match(key, value)
            for _, bar in ipairs(bars) do
                bar[key] = value
                -- A matched bar can't scale, so its scaling presets go
                if key == 'MatchWidth' then
                    CDM:ConformAnimation(bar)
                end
            end
            if key == 'MatchWidth' then
                CDM:DropBadAnchors()
                apply(Apply.Animation)
            end
            apply(Apply.Layout) -- A bar's Place reads its group, the group re-places its bars after each layout
            card:Rebuild() -- Y Offset shows another value once attached and a role no group holds gets a notice
        end
        local matchRow = card:Row(rowH)
        matchRow:Dropdown(L['Match Width'], {
            width = 0.5,
            tooltip = L['Keeps the bar as wide as the group you pick. Class Primary and Class Secondary use the group of the class you are playing, so one bar works on all your characters.'],
            notice = not hasRole and any(function(d) return CDM.ANCHOR_ROLES[d.MatchWidth] == true end) and {
                level = 'warning',
                text = L["No group has an Anchor Role yet. Pick one on a dynamic group's Group tab."],
            } or nil,
            options = groups,
            searchable = true,
            value = bars[1].MatchWidth or 'none',
            mixed = matched({ 'MatchWidth' }, 'none'),
            callback = function(value) match('MatchWidth', value ~= 'none' and value or nil) end,
        })
        matchRow:Dropdown(L['Attach'], {
            width = 0.5,
            conditions = { matchedGroup },
            tooltip = L['Sticks the bar to the group, and Y Offset sets the gap between them. Width Only leaves the bar where you put it.'],
            options = MATCH_SIDES,
            value = bars[1].MatchSide or 'BELOW',
            mixed = matched({ 'MatchSide' }, 'BELOW'),
            callback = function(value) match('MatchSide', value) end,
        })
        card:Row(rowH):Slider(L['Minimum Width'], {
            width = 1,
            conditions = { matchedGroup },
            tooltip = L['The bar never gets narrower than this, even when the group does. 0 turns it off.'],
            min = 0,
            max = maxSize,
            step = 1,
            value = bars[1].Position.MatchMinWidth,
            mixed = matched({ 'Position', 'MatchMinWidth' }),
            callback = function(value)
                for _, bar in ipairs(bars) do
                    bar.Position.MatchMinWidth = value
                end
                apply(Apply.Layout)
            end,
        })
        card:Separator(nil, { inSection = true })
    end

    if not noSize then
        SizeRows(card, style, set, mixed, maxSize, { ownWidthGroup })
    end

    ---@param part NorskenCore.Apply? Position when nil
    local function place(path, value, part)
        for _, display in ipairs(displays) do
            Assign(display, path, value)
        end
        apply(part or Apply.Position)
    end

    local display = first
    local position = display.Position

    -- what a display can anchor to: inside a dynamic group the group places it
    if any(function(d) return not CDM:IsDynamic(d.parent) end) then
        card:Row(rowH):Dropdown(L['Anchored To'], {
            width = 1,
            conditions = { freeGroup },
            options = ANCHOR_TYPES,
            value = display.anchorFrameType or 'SCREEN',
            mixed = placed({ 'anchorFrameType' }, 'SCREEN'),
            callback = function(value)
                -- A text sizes itself differently on a nameplate
                place({ 'anchorFrameType' }, value, Apply.Layout)
                card:Rebuild()
            end,
        })

        if any(function(d) return d.anchorFrameType == 'NAMEPLATE' end) then
            card:Row(rowH):Dropdown(L['Unit'], {
                width = 1,
                conditions = { freeGroup },
                tooltip = L['It shows while the unit has a nameplate.'],
                options = ANCHOR_UNITS,
                value = display.AnchorUnit,
                mixed = placed({ 'AnchorUnit' }),
                callback = function(value) place({ 'AnchorUnit' }, value) end,
            })
        end

        if any(function(d) return d.anchorFrameType == 'SELECTFRAME' end) then
            local gui = page.gui
            local frameRow = card:Row(rowH)
            local names = NRSKNUI.CDMOptions.FrameNames(displays)
            local frameBox
            frameBox = frameRow:EditBox(L['Frame'], {
                width = 0.5,
                conditions = { freeGroup },
                tooltip = names.tooltip,
                value = names.describe(display.ParentFrame),
                mixed = placed({ 'ParentFrame' }),
                callback = function(text)
                    local frameName = names.read(text) or display.ParentFrame
                    frameBox:SetValue(names.describe(frameName))
                    place({ 'ParentFrame' }, frameName, Apply.Layout)
                end,
            })
            frameRow:Button(L['Select Frame'], {
                width = 0.5,
                height = 24,
                yOffset = -14,
                conditions = { freeGroup },
                callback = function()
                    local chooser = gui:GetFrameChooser()
                    chooser:Start(function(frameName, isPreview)
                        if not frameName then return end

                        frameBox:SetValue(names.describe(frameName))
                        if not isPreview then
                            place({ 'ParentFrame' }, frameName, Apply.Layout)
                        end
                    end, display.ParentFrame, names.find)
                end,
            })

            card:Row(rowH):Checkbox(L['Set Parent to Anchor'], {
                conditions = { freeGroup },
                value = display.anchorFrameParent,
                mixed = placed({ 'anchorFrameParent' }),
                tooltip = L['Hides and fades along with the frame it is anchored to'],
                callback = function(checked) place({ 'anchorFrameParent' }, checked) end,
            })
        end
    end

    local onFrame = first.anchorFrameType == 'SELECTFRAME' or first.anchorFrameType == 'NAMEPLATE'
    local onScreen = not first.parent and not onFrame
    local pickerRow = card:Row(80)
    pickerRow:AnchorPicker(L['Anchor From'], {
        width = 0.5,
        conditions = { freeGroup },
        value = position.AnchorFrom,
        mixed = placed({ 'Position', 'AnchorFrom' }),
        callback = function(value) place({ 'Position', 'AnchorFrom' }, value) end,
    })
    pickerRow:AnchorPicker(onScreen and L["To Screen's"] or L["To Frame's"], {
        width = 0.5,
        conditions = { freeGroup },
        value = position.AnchorTo,
        mixed = placed({ 'Position', 'AnchorTo' }),
        callback = function(value) place({ 'Position', 'AnchorTo' }, value) end,
    })

    local stepper = PixelStepper()
    local offsetRow = card:Row(rowH)
    local xSlider = offsetRow:Slider(L['X Offset'], {
        width = 0.5,
        conditions = { freeGroup },
        min = -1000,
        max = 1000,
        step = 0.1,
        stepper = stepper,
        showMixedValue = true,
        value = position.XOffset,
        mixed = placed({ 'Position', 'XOffset' }),
        callback = function(value) place({ 'Position', 'XOffset' }, ToTenths(value)) end,
    })
    local ySlider = offsetRow:Slider(L['Y Offset'], {
        width = 0.5,
        conditions = { movableGroup },
        min = -1000,
        max = 1000,
        step = 0.1,
        stepper = stepper,
        showMixedValue = true,
        value = position[YOffsetKey(display)],
        mixed = Differ(displays, function(d) return d.Position[YOffsetKey(d)] end)({}),
        callback = function(value)
            for _, d in ipairs(displays) do
                d.Position[YOffsetKey(d)] = ToTenths(value)
            end
            apply(Apply.Position)
        end,
    })
    -- A drag of its box on screen
    card:OnExternalRefresh(function()
        xSlider:SetValue(position.XOffset)
        ySlider:SetValue(position[YOffsetKey(display)])
    end)

    card:Row(rowH):Dropdown(L['Frame Strata'], {
        width = 1,
        conditions = { movableGroup },
        options = STRATA,
        value = display.Strata or 'INHERIT',
        mixed = placed({ 'Strata' }, 'INHERIT'),
        callback = function(value) place({ 'Strata' }, value ~= 'INHERIT' and value or nil) end,
    })
end

DisplayTab.PositionAndSize = PositionAndSize
