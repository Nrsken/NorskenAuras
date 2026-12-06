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
}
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
}

-- Match Width marks the groups the unit frame anchor follows
local ANCHOR_ROLES = {
    primary = { color = Theme.accent, tooltip = L['Primary unit frame anchor'] },
    secondary = { color = Theme.textSecondary, tooltip = L['Secondary unit frame anchor'] },
}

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
    local unmatchedGroup, matchedGroup, freeGroup = 'cdm:unmatched:' .. first.type, 'cdm:matched:' .. first.type, 'cdm:free:' .. first.type
    local offsetGroup = 'cdm:offset:' .. first.type
    page:SetCondition(unmatchedGroup, function() return any(function(d) return not d.MatchWidth end) end)
    page:SetCondition(matchedGroup, function() return any(function(d) return d.MatchWidth ~= nil end) end)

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
        local groups = {}
        for groupId, other in pairs(CDM.db.Displays) do
            if other.type == 'dynamicgroup' then
                local role = other.UFAnchor and ANCHOR_ROLES[other.UFAnchor]
                groups[#groups + 1] = {
                    value = groupId,
                    text = other.name or groupId,
                    indicator = role and role.color,
                    tooltip = role and role.tooltip,
                }
            end
        end
        table.sort(groups, function(x, y) return x.text < y.text end)
        tinsert(groups, 1, { value = 'none', text = L['None'] })

        local function match(key, value)
            for _, bar in ipairs(bars) do
                -- Y Offset was the bar's spot on screen, matched it's the distance from the group
                if key == 'MatchWidth' and value and not bar.MatchWidth then
                    bar.Position.YOffset = 0
                end
                bar[key] = value
                -- A matched bar can't scale, so its scaling presets go
                if key == 'MatchWidth' then
                    CDM:ConformAnimation(bar)
                end
            end
            if key == 'MatchWidth' then
                apply(Apply.Animation)
            end
            apply(Apply.Layout) -- A bar's Place reads its group, the group re-places its bars after each layout
            -- A new group can reset Y Offset, which the slider has to show
            if key == 'MatchWidth' then
                card:Rebuild()
            else
                page:Refresh()
            end
        end
        local matchRow = card:Row(rowH)
        matchRow:Dropdown(L['Match Width'], {
            width = 0.5,
            tooltip = L["Take a dynamic group's width and sit against it. The width follows the group as icons come and go."],
            options = groups,
            searchable = true,
            value = bars[1].MatchWidth or 'none',
            mixed = matched({ 'MatchWidth' }, 'none'),
            callback = function(value) match('MatchWidth', value ~= 'none' and value or nil) end,
        })
        matchRow:Dropdown(L['Attach'], {
            width = 0.5,
            conditions = { matchedGroup },
            options = MATCH_SIDES,
            value = bars[1].MatchSide or 'BELOW',
            mixed = matched({ 'MatchSide' }, 'BELOW'),
            callback = function(value) match('MatchSide', value) end,
        })
        card:Separator(nil, { inSection = true })
    end

    if not noSize then
        SizeRows(card, style, set, mixed, maxSize, { unmatchedGroup })
    end
    -- A dynamic group places its icons itself and a matched bar sits on its group
    page:SetCondition(freeGroup, function()
        return any(function(d) return not CDM:IsDynamic(d.parent) and not d.MatchWidth end)
    end)
    -- A matched bar's Y Offset moves it off its group
    page:SetCondition(offsetGroup, function()
        return any(function(d) return not CDM:IsDynamic(d.parent) end)
    end)

    local function place(path, value)
        for _, display in ipairs(displays) do
            Assign(display, path, value)
        end
        apply(Apply.Position)
    end

    local display = first
    local position = display.Position

    -- what a display can anchor to: inside a dynamic group the group places it
    if any(function(d) return not CDM:IsDynamic(d.parent) end) then
        local function rebuild(key, value)
            place({ key }, value)
            card:Rebuild()
        end
        card:Row(rowH):Dropdown(L['Anchored To'], {
            width = 1,
            conditions = { freeGroup },
            options = ANCHOR_TYPES,
            value = display.anchorFrameType or 'SCREEN',
            mixed = placed({ 'anchorFrameType' }, 'SCREEN'),
            callback = function(value) rebuild('anchorFrameType', value) end,
        })

        if any(function(d) return d.anchorFrameType == 'SELECTFRAME' end) then
            local gui = page.gui
            local frameRow = card:Row(rowH)
            local frameBox = frameRow:EditBox(L['Frame'], {
                width = 0.5,
                conditions = { freeGroup },
                value = display.ParentFrame or '',
                mixed = placed({ 'ParentFrame' }),
                callback = function(text) place({ 'ParentFrame' }, text ~= '' and text or nil) end,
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

                        frameBox:SetValue(frameName)
                        if not isPreview then
                            place({ 'ParentFrame' }, frameName)
                        end
                    end, display.ParentFrame or '')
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

    local onScreen = not first.parent and first.anchorFrameType ~= 'SELECTFRAME'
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
        conditions = { offsetGroup },
        min = -1000,
        max = 1000,
        step = 0.1,
        stepper = stepper,
        showMixedValue = true,
        value = position.YOffset,
        mixed = placed({ 'Position', 'YOffset' }),
        callback = function(value) place({ 'Position', 'YOffset' }, ToTenths(value)) end,
    })
    -- a drag of its box on screen
    card:OnExternalRefresh(function()
        xSlider:SetValue(position.XOffset)
        ySlider:SetValue(position.YOffset)
    end)

    card:Row(rowH):Dropdown(L['Frame Strata'], {
        width = 1,
        conditions = { freeGroup },
        options = STRATA,
        value = display.Strata or 'INHERIT',
        mixed = placed({ 'Strata' }, 'INHERIT'),
        callback = function(value) place({ 'Strata' }, value ~= 'INHERIT' and value or nil) end,
    })
end

DisplayTab.PositionAndSize = PositionAndSize
