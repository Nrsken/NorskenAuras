---@class NorskenAuras
local NRSKNUI = _G.NorskenAuras
---@class CDMModule
local CDM = NRSKNUI:GetModule('CDM')
local Apply = NRSKNUI.Enum.Apply
local L = NRSKNUI.Libs.AL
local Theme = NRSKNUI.Theme
local rowH = Theme.rowHeight

local gmatch = string.gmatch
local CopyTable = CopyTable
local tonumber = tonumber
local sort = table.sort
local ipairs = ipairs
local min = math.min

---@class NRSKNUI.CDMDisplayTab
local DisplayTab = NRSKNUI.CDMDisplayTab
local AuraLook = NRSKNUI.GUIAuraLook
local Section = AuraLook.Section
local SplitPower = DisplayTab.SplitPower

local TICK_PLACEMENTS = {
    { value = 'auto',    text = L['Automatic'] },
    { value = 'value',   text = L['At Value'] },
    { value = 'percent', text = L['At Percent'] },
}
-- Offered on a bar whose Specials trigger keeps its casts
local CAST_TICK_PLACEMENTS = CopyTable(TICK_PLACEMENTS)
CAST_TICK_PLACEMENTS[#CAST_TICK_PLACEMENTS + 1] = { value = 'casts', text = L['Earlier Casts'] }

-- Sections --

---@param card table
---@param page table
---@param element table read side
---@param set fun(path: string[], value: any, part: NorskenCore.Apply)
---@param mixed fun(path: (string|number)[], default: any?): KajiGUIMixedEntry[]? where the displays edited together disagree (AuraLook.Differ)
---@param key string
---@param casts boolean every display edited has a Specials trigger, so Earlier Casts can draw
local function TickRows(card, page, element, set, mixed, key, casts)
    local shown, placed, manualLength = key .. ':shown', key .. ':placed', key .. ':length'
    local function on() return element.Enabled == true or mixed({ 'Enabled' }) end
    page:SetCondition(shown, on)
    page:SetCondition(placed, function()
        return on() and (element.Placement == 'value' or element.Placement == 'percent' or mixed({ 'Placement' }))
    end)
    page:SetCondition(manualLength, function() return on() and (not element.AutoLength or mixed({ 'AutoLength' })) end)

    local showRow = card:Row(rowH)
    showRow:Checkbox(L['Show Tick'], {
        width = 0.5,
        value = element.Enabled,
        mixed = mixed({ 'Enabled' }),
        callback = function(checked)
            set({ 'Enabled' }, checked, Apply.Visibility)
            page:Refresh()
        end,
    })
    showRow:ColorPicker(L['Tick Color'], {
        width = 0.5,
        conditions = { shown },
        value = element.Color,
        mixed = mixed({ 'Color' }),
        callback = function(r, g, b, a) set({ 'Color' }, { r, g, b, a }, Apply.Color) end,
    })

    local placeRow = card:Row(rowH)
    placeRow:Dropdown(L['Placement'], {
        width = 0.5,
        conditions = { shown },
        tooltip = L['Automatic splits combo points, chi and other point resources into segments, and marks channel ticks and empower stages. At Value counts power, or seconds into a cast.'],
        options = casts and CAST_TICK_PLACEMENTS or TICK_PLACEMENTS,
        value = element.Placement,
        mixed = mixed({ 'Placement' }),
        callback = function(value)
            set({ 'Placement' }, value, Apply.Layout)
            page:Refresh()
        end,
    })
    placeRow:EditBox(L['Placements'], {
        width = 0.5,
        conditions = { placed },
        tooltip = L['One or more values, comma separated.'],
        value = element.Placements,
        mixed = mixed({ 'Placements' }),
        callback = function(text) set({ 'Placements' }, text, Apply.Layout) end,
    })

    local sizeRow = card:Row(rowH)
    sizeRow:Slider(L['Thickness'], {
        width = 0.5,
        conditions = { shown },
        min = 1,
        max = 10,
        step = 1,
        value = element.Thickness,
        mixed = mixed({ 'Thickness' }),
        callback = function(value) set({ 'Thickness' }, value, Apply.Layout) end,
    })
    sizeRow:Checkbox(L['Automatic Length'], {
        width = 0.5,
        conditions = { shown },
        tooltip = L['Spans the whole bar.'],
        value = element.AutoLength,
        mixed = mixed({ 'AutoLength' }),
        callback = function(checked)
            set({ 'AutoLength' }, checked, Apply.Layout)
            page:Refresh()
        end,
    })
    card:Row(rowH):Slider(L['Length'], {
        width = 0.5,
        conditions = { manualLength },
        min = 1,
        max = 100,
        step = 1,
        value = element.Length,
        mixed = mixed({ 'Length' }),
        callback = function(value) set({ 'Length' }, value, Apply.Layout) end,
    })
end

-- A glow is hidden until a condition shows it, so its settings stay editable while Show Glow is off
---@param card KajiGUIFluentCard
---@param element NorskenCore.SubElement
---@param set fun(path: string[], value: any, part: NorskenCore.Apply)
---@param mixed fun(path: (string|number)[], default: any?): KajiGUIMixedEntry[]? where the displays edited together disagree (AuraLook.Differ)
local function GlowRows(card, element, set, mixed)
    card:Row(rowH):Checkbox(L['Show Glow'], {
        width = 1,
        tooltip = L['Shows the glow all the time. Leave it off and let a condition show it, like Proc Glow.'],
        value = element.Enabled,
        mixed = mixed({ 'Enabled' }),
        callback = function(checked) set({ 'Enabled' }, checked, Apply.Visibility) end,
    })
    NRSKNUI.Kaji.GlowRows(card, element, function(key, value, part) set({ key }, value, part) end, {
        mixed = function(key) return mixed({ key }) end,
    })
end

---@param text string
---@param display CDMDisplay
---@return boolean dotted it holds %dotted
---@return string? problem why it can't count
local function CheckCount(text, display)
    local triggers = display.Triggers
    local dotted, from, problem = false, nil, nil
    for index, name in gmatch(text, '%%(%d*)%.?(%a+)') do
        if CDM.COUNT_TOKENS[name] then
            dotted = dotted or name == 'dotted'
            local slot = tonumber(index) or CDM.GetCountTrigger(triggers)
            local trigger = slot and triggers[slot]
            from = from or slot
            if not (trigger and CDM.TriggerTypes[trigger.Type].Counts) then
                problem = L['Only an Enemy Debuff Count trigger fills in %dotted and %enemies.']
            elseif slot ~= from then
                problem = L['A text counts for one trigger only. Add a second text for the other.']
            end
        end
    end

    local hasDuration, hasCharges = NRSKNUI:ClassifyText(text)
    if from and not problem and (hasDuration or hasCharges) then
        problem = L["A count can't share a text with a time or stacks. Add a second text for it."]
    end
    return dotted, problem
end

-- Sub elements --

---The shared sub element list plus the CDM's own: glows, ticks, aura overlays between rows,
---pips and the conditions that point at elements by index.
---@param card table
---@param page table
---@param icons table[]
---@param apply fun(part: NorskenCore.Apply)
---@param triggerChip fun(index: number, trigger: table): string
local function SubElements(card, page, icons, apply, triggerChip)
    local first = icons[1]
    local count = #first.SubRegions
    local powerType
    for _, display in ipairs(icons) do
        powerType = powerType or SplitPower(display)
    end

    -- The overlays sit in the list at their slot (one icon only: slots differ per icon), listed bottom layer first like the elements.
    local overlays = {}
    if #icons == 1 then
        for i, trigger in ipairs(first.Triggers) do
            if trigger.Type == 'auraoverlay' then
                overlays[#overlays + 1] = i
            end
        end
    end
    local function SlotOf(i) return min(first.Triggers[i].Slot, count) end
    sort(overlays, function(a, b)
        if SlotOf(a) ~= SlotOf(b) then return SlotOf(a) < SlotOf(b) end
        return a > b -- an earlier trigger draws on top, so it lists after
    end)
    local function Move(i, by)
        first.Triggers[i].Slot = SlotOf(i) + by
        apply(Apply.Look)
        card:Rebuild()
    end

    local casts = first.type == 'bar'
    if casts then
        for _, display in ipairs(icons) do
            local special = false
            for _, trigger in ipairs(display.Triggers) do
                special = special or trigger.Type == 'special'
            end
            casts = casts and special
        end
    end

    local adds = { { 'text', L['Add Text'] }, { 'border', L['Add Border'] }, { 'glow', L['Add Glow'] } }
    if first.type == 'bar' then
        adds[#adds + 1] = { 'tick', L['Add Tick'] }
    elseif first.type == 'auragroup' then
        adds[#adds + 1] = { 'auratype', L['Add Aura Type Texture'] }
    end

    AuraLook.SubElements(card, page, icons, apply, {
        adds = adds,
        pipName = CDM.PIP_NAMES[powerType or false],
        isValue = DisplayTab.IsValueTrigger,
        codes = NRSKNUI.CDMOptions.TextSections,
        checkCount = first.type ~= 'auragroup' and CheckCount or nil,
        dropped = CDM:DroppedAuraTexts(first),
        rows = function(_, _, element, set, mixed, key)
            if element.type == 'glow' then
                GlowRows(card, element, set, mixed)
            elseif element.type == 'tick' then
                TickRows(card, page, element, set, mixed, key, casts)
            end
        end,
        remap = function(display, remap, index, by)
            CDM:RemapConditionSubRegions(display, remap)
            -- a copied or removed element moves the overlays' slots along
            for _, trigger in ipairs(by and display.Triggers or {}) do
                if trigger.Type == 'auraoverlay' and trigger.Slot >= index then
                    trigger.Slot = trigger.Slot + by
                end
            end
        end,
        overlays = {
            rows = function(slot)
                for _, i in ipairs(overlays) do
                    if SlotOf(i) == slot and Section(card, 'cdm:overlay:' .. i, L['Aura Overlay'], {
                            summary = triggerChip(i, first.Triggers[i]),
                            onMoveUp = slot > 0 and function() Move(i, -1) end or nil,
                            onMoveDown = slot < count and function() Move(i, 1) end or nil,
                        }) then
                        card:Row(rowH):Text(nil, { width = 1, text = L['Rows above draw under its Aura Icon.'], bgMode = 'hide' })
                    end
                end
            end,
            -- the overlay row right above or below an element, which a move of that element crosses instead of swapping
            adjacent = function(slot, closestFirst)
                local found
                for _, i in ipairs(overlays) do
                    if SlotOf(i) == slot and not (closestFirst and found) then
                        found = i
                    end
                end
                return found
            end,
            move = Move,
        },
    })
end

DisplayTab.CheckCount = CheckCount
DisplayTab.SubElements = SubElements
