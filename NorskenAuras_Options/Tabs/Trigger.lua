---@class NorskenAuras
local NRSKNUI = _G.NorskenAuras
---@class CDMModule
local CDM = NRSKNUI:GetModule('CDM')
local Apply = NRSKNUI.Enum.Apply
local L = NRSKNUI.Libs.AL
local Theme = NRSKNUI.Theme
local TriggerEditor = NRSKNUI.GUITriggerEditor
local AuraTriggers = NRSKNUI.AuraTriggers
local rowH = Theme.rowHeight

local tinsert, tremove = table.insert, table.remove
local format = string.format
local CopyTable = CopyTable
local ipairs = ipairs

local Shared = NRSKNUI.CDMOptions
local Applier = Shared.Applier
local LinkedAuraTrigger = Shared.LinkedAuraTrigger
local LinkedCountTrigger = Shared.LinkedCountTrigger
local NormalizeAuraTypes = Shared.NormalizeAuraTypes
local TRIGGER_GROUPS = Shared.TRIGGER_GROUPS
local TRIGGER_LISTS = Shared.TRIGGER_LISTS
local TriggerLabel = Shared.TriggerLabel
local TriggerRows = Shared.TriggerRows
local TriggerTitle = Shared.TriggerTitle
local triggerOpen = Shared.triggerOpen
local IfLine = NRSKNUI.CDMConditionsTab.IfLine

-- Types that start on rows of their own height, an unused type row would leave a gap
local OWN_ROWS = { conditions = true }

---@param page table
---@param id string
local function BuildTriggerTab(page, id)
    local display = CDM:Get(id)
    -- Page.lua only opens a tab on a display that exists
    ---@cast display -nil
    local triggers = display.Triggers
    local apply = Applier(id)

    page:Card(L['Triggers'], 'all'):Rebuild(function(card)
        local function Edit(fn)
            fn()
            NormalizeAuraTypes(display)
            CDM:ConformActivation(display)
            CDM:ConformAnimation(display)
            apply(Apply.All)
            card:Rebuild()
        end

        -- overlays sit outside the combination, as SelectLayer skips them: the game keeps whether they're up to itself;
        -- a lone aura is the whole display, so it still stands as its one trigger
        local combined, hasAura = {}, false
        for i, trigger in ipairs(triggers) do
            hasAura = hasAura or CDM.AURA_TRIGGERS[trigger.Type] == true
            -- A count has no say beside others either, but a Custom rule can ask for it
            local counts = CDM.TriggerTypes[trigger.Type].Counts and not CDM.TriggerDecides(display, i)
            if trigger.Type ~= 'auraoverlay' and (not counts or display.Activation == 'custom') then
                combined[#combined + 1] = i
            end
        end
        local custom = display.Activation == 'custom'
        local rule = custom and display.ActivationCheck or nil

        if combined[1] then
            if card:Section(L['Trigger Combination'], {
                    key = 'cdm:combination',
                    collapsed = triggerOpen.combination,
                    onToggle = function()
                        triggerOpen.combination = not triggerOpen.combination or nil
                        card:Rebuild()
                    end,
                }) then
                local several = combined[2] ~= nil

                -- A rule can only want triggers the game lets us read
                local readable = CDM.HasReadableTrigger(display)

                local choices = {}
                for _, choice in ipairs(CDM.ACTIVATION) do
                    if (choice ~= 'all' or several) and (choice ~= 'custom' or readable or custom) then
                        choices[#choices + 1] = choice
                    end
                end
                -- One trigger reads as itself
                local labels = {
                    any = several and L['Any Triggers'] or format(L['Trigger %d'], combined[1]),
                    all = L['All Triggers'],
                    custom = L['Custom'],
                }

                local notice
                if rule and not CDM.RuleCanShow(display) then
                    notice = { level = 'warning', text = L['No trigger in this rule has to be active, so the display never shows.'] }
                elseif hasAura then
                    notice = { level = 'info', text = L["Aura triggers aren't part of the combination system, the game keeps them secret."] }
                end

                card:Row(rowH):Dropdown(L['Required for Activation'], {
                    width = 1,
                    notice = notice,
                    options = NRSKNUI.ChoiceOptions(choices, labels),
                    value = (several or custom) and display.Activation or 'any',
                    callback = function(value)
                        Edit(function()
                            display.Activation = value
                            if value == 'custom' and not display.ActivationCheck then
                                display.ActivationCheck = CDM:NewActivationCheck(display)
                            end
                        end)
                    end,
                })

                if rule then
                    -- The rule only decides when the display shows, so its edits leave the build alone
                    local function RuleChanged()
                        apply(Apply.Visibility)
                        card:Rebuild()
                    end
                    local function EditRule(fn)
                        fn()
                        RuleChanged()
                    end

                    local first = not CDM.COMBINATIONS[rule.variable] and triggers[rule.trigger]
                    local label = first and format(L['If %s'], TriggerTitle(rule.trigger, first)) or L['If']
                    local builder = { card = card, display = display, triggerTitle = TriggerTitle, edit = EditRule, rule = true } ---@type CDMIfBuilder
                    IfLine(builder, rule, RuleChanged, 0, label)
                end

                local dynamic
                if several then
                    dynamic = { { value = 0, text = L['Dynamic information from first active trigger'] } }
                    for _, i in ipairs(combined) do
                        dynamic[#dynamic + 1] = { value = i, text = format(L['Dynamic information from Trigger %d'], i) }
                    end
                end

                if several then
                    local pin = display.DynamicTrigger
                    local pinned = pin and triggers[pin] and triggers[pin].Type ~= 'aura' and triggers[pin].Type ~= 'auraoverlay'
                    card:Row(rowH):Dropdown(L['Dynamic Information'], {
                        width = 1,
                        options = dynamic,
                        value = pinned and pin or 0,
                        callback = function(value) Edit(function() display.DynamicTrigger = value ~= 0 and value or nil end) end,
                    })
                end
            end
            card:EndSection()
        end

        -- Aura alone, Aura Overlay beside other triggers; a group takes its first member's place.
        local types, members, groupOf = {}, {}, {}
        for _, entry in ipairs(TRIGGER_LISTS[display.type]) do
            local group = entry.group
            if group then
                if not members[group] then
                    members[group] = {}
                    types[#types + 1] = { value = group, text = TRIGGER_GROUPS[group] }
                end
                tinsert(members[group], entry)
                groupOf[entry.value] = group
            elseif not (entry.value == 'aura' and #triggers > 1 or entry.value == 'auraoverlay' and #triggers == 1) then
                types[#types + 1] = entry
            end
        end

        for index, trigger in ipairs(triggers) do
            local title = TriggerLabel(index, trigger)

            local open = triggerOpen[index]
            if open == nil then open = #triggers == 1 end

            -- A trigger the Custom rule doesn't want only feeds conditions and texts
            local infoOnly = rule and not CDM.TriggerTypes[trigger.Type].Secret and not CDM.RuleWants(rule, index)

            local expanded = card:Section(title, {
                key = 'cdm:trigger:' .. index,
                collapsed = not open,
                info = infoOnly and L['This trigger never shows the display, conditions and texts can still read it.'] or nil,
                onToggle = function()
                    triggerOpen[index] = not open
                    card:Rebuild()
                end,
                onMoveUp = index > 1 and function()
                    Edit(function()
                        triggers[index], triggers[index - 1] = triggers[index - 1], triggers[index]
                        CDM:RemapConditionTriggers(display, TriggerEditor.SwapIndices(index, index - 1))
                    end)
                end or nil,
                onMoveDown = index < #triggers and function()
                    Edit(function()
                        triggers[index], triggers[index + 1] = triggers[index + 1], triggers[index]
                        CDM:RemapConditionTriggers(display, TriggerEditor.SwapIndices(index, index + 1))
                    end)
                end or nil,
                onDuplicate = function()
                    -- at the end as WA does, so no other trigger's number changes and %N. texts keep reading the same one
                    Edit(function()
                        triggers[#triggers + 1] = CopyTable(trigger)
                    end)
                end,
                onDelete = #triggers > 1 and function()
                    Edit(function()
                        tremove(triggers, index)
                        CDM:RemapConditionTriggers(display, TriggerEditor.DropIndex(index))
                    end)
                end or nil,
            })

            if expanded then
                local function SetType(value)
                    if value == trigger.Type then return end
                    Edit(function()
                        local new
                        if value == 'debuffCount' then
                            new = LinkedCountTrigger(display)
                        else
                            new = (value == 'aura' or value == 'auraoverlay') and LinkedAuraTrigger(display) or CDM:NewTrigger(value)
                        end
                        new.Type = value
                        triggers[index] = new
                        -- A Specials bar shows its earlier casts as ticks, so it starts with one
                        if value == 'special' then
                            local hasCasts = false
                            for _, element in ipairs(display.SubRegions) do
                                hasCasts = hasCasts or element.type == 'tick' and element.Placement == 'casts'
                            end
                            if not hasCasts then
                                tinsert(display.SubRegions, NRSKNUI:NewSubRegion('tick', { Placement = 'casts' }))
                            end
                        end
                    end)
                end

                local group = groupOf[trigger.Type]
                local typeRow = card:Row(rowH)
                typeRow:Dropdown(L['Type'], {
                    width = 0.5,
                    options = types,
                    value = group or trigger.Type,
                    callback = function(value)
                        if value == group then return end
                        SetType(members[value] and members[value][1].value or value)
                    end,
                })
                -- the group's own dropdown takes the type row, so the type's rows start below it
                if group then
                    typeRow:Dropdown(nil, {
                        width = 0.5,
                        options = members[group],
                        value = trigger.Type,
                        callback = SetType,
                    })
                    typeRow = not OWN_ROWS[trigger.Type] and card:Row(rowH) or nil
                end

                local rows = TriggerRows[trigger.Type]
                if rows then rows(card, typeRow, display, trigger, id, apply) end
            end
        end
        card:EndSection()

        card:Separator()

        card:Row(30, 0):Button(L['Add Trigger'], {
            width = 1,
            height = 24,
            callback = function()
                Edit(function()
                    -- hasAura is this build's, which every edit rebuilds; appended like any trigger: as the icon's only aura it becomes an overlay, which shows whatever its number
                    local aura = display.type == 'icon' and not hasAura and LinkedAuraTrigger(display)
                    if aura then
                        triggers[#triggers + 1] = aura
                    else
                        -- an empty one, as WA adds; copying trigger 1's spell left its Cooldown Manager pick blank
                        triggers[#triggers + 1] = CDM:NewTrigger('spell')
                    end
                end)
            end,
        })
    end)
end

---An aura group's triggers as an icon's: their shared unit where the combination sits,
---then a section each.
---@param page table
---@param id string
local function BuildAuraGroupTriggerTab(page, id)
    local display = CDM:Get(id)
    display.Trigger = display.Trigger or AuraTriggers:New()
    local trigger = display.Trigger

    TriggerEditor:BuildSections(page, trigger, {
        title = L['Triggers'],
        apply = Applier(id),
        open = triggerOpen,
        -- A button kept through the edit isn't handed over again, so restyle it
        remap = function(map)
            CDM:RemapConditionTriggers(display, map)
            CDM:ApplySettings(Apply.Look, id)
        end,
        top = function(card, edit)
            if card:Section(L['Aura Group'], {
                    key = 'cdm:auragroup',
                    collapsed = triggerOpen.auraGroup,
                    onToggle = function()
                        triggerOpen.auraGroup = not triggerOpen.auraGroup or nil
                        card:Rebuild()
                    end,
                }) then
                card:Row(rowH):Dropdown(L['Unit'], {
                    width = 1,
                    options = AuraTriggers.UnitOptions,
                    value = trigger.Unit,
                    tooltip = L['Every trigger in this display watches this unit.'],
                    callback = function(value) edit(function() trigger.Unit = value end) end,
                })
            end
            card:EndSection()
        end,
    })
end

Shared.BuildTriggerTab = BuildTriggerTab
Shared.BuildAuraGroupTriggerTab = BuildAuraGroupTriggerTab
