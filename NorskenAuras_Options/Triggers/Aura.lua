---@class NorskenAuras
local NRSKNUI = _G.NorskenAuras
---@class CDMModule
local CDM = NRSKNUI:GetModule('CDM')
local AuraTriggers = NRSKNUI.AuraTriggers
local Apply = NRSKNUI.Enum.Apply
local Theme = NRSKNUI.Theme
local L = NRSKNUI.Libs.AL
local rowH = Theme.rowHeight

local tinsert = table.insert
local ipairs = ipairs
local issecretvalue = issecretvalue

local GetMaxStacks = C_Spell.GetSpellMaxCumulativeAuraApplications

local Shared = NRSKNUI.CDMOptions
local AURA_BAR_MODES = Shared.AURA_BAR_MODES
local AURA_SOURCES = Shared.AURA_SOURCES
local CatalogueOptions = Shared.CatalogueOptions
local CataloguePicker = Shared.CataloguePicker
local SpellList = NRSKNUI.GUISpellList
local TriggerRows = Shared.TriggerRows
local TextCodes = Shared.TextCodes

TextCodes.aura = {
    p = L['Time left'],
    t = L['Total time'],
    s = L['Stacks'],
    n = L['Spell name'],
    i = L['Spell icon'],
    extra = { { code = 'casterName', label = L['Who cast the aura'], perTrigger = true } },
    tips = { casterName = L['Only works as a text of its own.'] },
}
TextCodes.auraoverlay = TextCodes.aura

---@param card KajiGUIFluentCard
---@param typeRow KajiGUIFluentRow
---@param display CDMDisplay
---@param trigger CDMTrigger
---@param id string
---@param apply fun(part: NorskenCore.Apply)
function TriggerRows.aura(card, typeRow, display, trigger, id, apply)
    local Category = Enum.CooldownViewerCategory
    local function set(key, value)
        trigger[key] = value
        apply(Apply.All)
    end

    typeRow:Dropdown(L['Source'], {
        width = 0.5,
        options = AURA_SOURCES,
        value = trigger.Source,
        callback = function(value)
            set('Source', value)
            card:Rebuild()
        end,
    })

    -- custom: the spell list, then Unit beside Aura Type; the catalogue keeps Aura beside Unit
    local custom = trigger.Source == 'custom'
    local auraRow, mineRow
    if custom then
        local source = SpellList:ArraySource(trigger, function() return trigger.SpellIDs or {} end, function(ids)
            trigger.SpellIDs = ids[1] and ids or nil
        end, function()
            apply(Apply.All)
            card:Rebuild()
        end)
        SpellList:BuildAdd(card, source)
        SpellList:BuildList(card, source)
        -- the list ends flush, so the rule brings its own gap; inSection keeps it in the trigger's section
        card:Separator(nil, { inSection = true, height = 16 })
        auraRow = card:Row(rowH)
    else
        auraRow = card:Row(rowH)
        auraRow:Dropdown(L['Aura'], {
            width = 0.5,
            tooltip = L["Auras Blizzard's Cooldown Manager tracks for your current spec."],
            options = CatalogueOptions({ Category.TrackedBuff, Category.TrackedBar }),
            value = trigger.CooldownID,
            callback = CataloguePicker(trigger, display, id, apply),
        })
    end
    auraRow:Dropdown(L['Unit'], {
        width = 0.5,
        options = AuraTriggers.UnitOptions,
        value = trigger.Unit,
        callback = function(value)
            set('Unit', value)
            card:Rebuild() -- an unset Aura Type follows the unit
        end,
    })

    local typeRow = custom and auraRow or card:Row(rowH)
    typeRow:Dropdown(L['Aura Type'], {
        width = 0.5,
        options = NRSKNUI.GUITriggerEditor.AuraTypes,
        value = CDM:GetAuraBase(trigger),
        tooltip = L['Spell lists match buffs on friendly units and debuffs on enemies only.'],
        callback = function(value) set('Base', value) end,
    })

    mineRow = custom and card:Row(rowH) or typeRow
    mineRow:Checkbox(L['Cast by Me'], {
        width = 0.5,
        value = trigger.OwnOnly,
        callback = function(checked) set('OwnOnly', checked) end,
    })
    if trigger.Type ~= 'aura' then return end
    if not custom then
        mineRow = card:Row(rowH) -- Cast by Me already shares its row with Aura Type
    end
    local placeholder = {
        width = 0.5,
        tooltip = display.type == 'bar' and L['Keep the empty bar and its border up while the aura is missing. Its look is the While Missing condition.']
            or L['Keep the icon up while the aura is missing. Its look is the While Missing condition.'],
        value = trigger.Placeholder,
        callback = function(checked)
            trigger.Placeholder = checked or nil
            -- Its look is a While Missing condition, so it stays editable; a new one starts dimmed and grey.
            local index = tIndexOf(display.Triggers, trigger)
            local seeded = false
            for _, condition in ipairs(display.Conditions) do
                if condition.check.trigger == index and condition.check.variable == 'missing' then
                    seeded = true
                end
            end
            if checked and index and not seeded then
                tinsert(display.Conditions, {
                    check = { trigger = index, variable = 'missing', value = true },
                    changes = { { property = 'desaturate', value = true }, { property = 'alpha', value = 0.5 } },
                })
            end
            apply(Apply.All)
        end,
    }
    if display.type ~= 'bar' then
        mineRow:Checkbox(L['Placeholder'], placeholder)
        return
    end

    -- A lone aura is the bar itself: its button fills it from the duration or the stacks.
    mineRow:Dropdown(L['Bar Shows'], {
        width = 0.5,
        tooltip = L['Duration drains with the time left; Stacks fills with the stack count. %p and %s work in both.'],
        options = AURA_BAR_MODES,
        value = trigger.BarMode or 'duration',
        callback = function(value)
            trigger.BarMode = value ~= 'duration' and value or nil
            if value == 'stacks' and not trigger.MaxStacks then
                -- The game's own cap, read once here (secret while auras are restricted); editable after.
                local spellID = CDM:GetTriggerSpell(trigger)
                local cap = spellID and GetMaxStacks(spellID)
                trigger.MaxStacks = cap and not issecretvalue(cap) and cap > 0 and cap or 10
            end
            apply(Apply.All)
            card:Rebuild()
        end,
    })
    local barRow = card:Row(rowH)
    barRow:Checkbox(L['Placeholder'], placeholder)
    if trigger.BarMode == 'stacks' then
        barRow:Slider(L['Max Stacks'], {
            width = 0.5,
            tooltip = L['The stack count of a full bar.'],
            min = 1,
            max = 100,
            step = 1,
            value = trigger.MaxStacks,
            callback = function(value) set('MaxStacks', value) end,
        })
    end
end

TriggerRows.auraoverlay = TriggerRows.aura
