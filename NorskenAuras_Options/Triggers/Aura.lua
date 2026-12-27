---@class NorskenAuras
local NRSKNUI = _G.NorskenAuras
---@class CDMModule
local CDM = NRSKNUI:GetModule('CDM')
local AuraTriggers = NRSKNUI.AuraTriggers
local Apply = NRSKNUI.Enum.Apply
local Theme = NRSKNUI.Theme
local L = NRSKNUI.Libs.AL
local rowHL = Theme.rowHeightLast
local rowH = Theme.rowHeight

local issecretvalue = issecretvalue
local format = string.format
local tconcat = table.concat
local tostring = tostring
local sort = table.sort
local ipairs = ipairs
local error = error
local pairs = pairs

local GetMaxStacks = C_Spell.GetSpellMaxCumulativeAuraApplications
local GetSpellName = C_Spell.GetSpellName

local Shared = NRSKNUI.CDMOptions
local AURA_BAR_MODES = Shared.AURA_BAR_MODES
local SPELL_SOURCES = Shared.SPELL_SOURCES
local CatalogueOptions = Shared.CatalogueOptions
local CataloguePicker = Shared.CataloguePicker
local RefreshTree = Shared.RefreshTree
local TriggerRows = Shared.TriggerRows
local TextCodes = Shared.TextCodes
local SpellList = NRSKNUI.GUISpellList
local GUISounds = NRSKNUI.GUISounds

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

-- The Placeholder checkbox, an aura trigger's, a Specials tracker's and a GCD trigger's
---@param display CDMDisplay
---@param trigger CDMTrigger
---@param apply fun(part: NorskenCore.Apply)
---@return table
local function PlaceholderCheckbox(display, trigger, apply)
    local tooltip
    if trigger.Type == 'gcd' then
        tooltip = L['Keep the display up between global cooldowns.']
    elseif trigger.Type == 'totem' then
        tooltip = L['Keep the display up while the totem is missing.']
    elseif display.type == 'bar' then
        tooltip = L['Keep the empty bar and its border up while the aura is missing. Its look is the While Missing condition.']
    else
        tooltip = L['Keep the icon up while the aura is missing. Its look is the While Missing condition.']
    end

    return {
        width = 0.5,
        tooltip = tooltip,
        value = trigger.Placeholder,
        callback = function(checked)
            trigger.Placeholder = checked or nil
            apply(Apply.All)
        end,
    }
end

-- Sounds --

local SOUND_FLYOUT_WIDTH = 460

local EVENT_LABELS = {
    Apply = L['On Apply'],
    Stack = L['On Stack'],
    Remove = L['On Remove'],
}

---@param unit string
---@return string
local function UnitLabel(unit)
    for _, option in ipairs(AuraTriggers.UnitOptions) do
        if option.value == unit then
            return option.text
        end
    end
    error(format('no unit option for %s', tostring(unit)), 2)
end

---@param page KajiGUIPage
---@param spellID number
---@param trigger CDMTrigger
---@param id string the display being edited, which Also On leaves out
---@param paint fun() lights the speaker or puts it out
local function BuildSounds(page, spellID, trigger, id, paint)
    local unit = trigger.Unit
    local card = page:Card(format(L['%s on %s'], GetSpellName(spellID) or tostring(spellID), UnitLabel(unit)), 'all')
    card:Rebuild(function(fluent)
        if trigger.OwnOnly then
            fluent:SetNotice({ level = 'info', text = L["Plays for anyone's aura, the game can't check Cast by Me."] })
        end

        local others = {}
        local users = CDM:GetSoundUsers(spellID, unit)
        if users then
            for user in pairs(users) do
                if user ~= id then
                    others[#others + 1] = CDM:GetName(user)
                end
            end
        end
        if others[1] then
            sort(others)
            fluent:Row(rowH):Text(nil, {
                width = 1,
                height = rowH,
                text = NRSKNUI:ColorText(format(L['Also on %s'], tconcat(others, ', ')), Theme.textMuted),
                bgMode = 'hide',
            })
        end

        -- Nothing is saved until a change, an unset spell shows the template
        local shown = CDM:GetAuraSound(spellID, unit) or CDM.AURA_SOUND_TEMPLATE
        local function Edit(change)
            local played = CDM:PlaysAuraSound(spellID, unit)
            change(CDM:EditAuraSound(spellID, unit))
            CDM:ApplyAuraSound(spellID, unit)
            paint()
            -- Every display listing the spell carries the tree's sound mark
            if CDM:PlaysAuraSound(spellID, unit) ~= played then
                RefreshTree()
            end
        end

        for _, event in ipairs(NRSKNUI.AURA_SOUND_EVENTS) do
            local key = event.key
            GUISounds.SoundRow(fluent, {
                label = EVENT_LABELS[key],
                db = shown[key],
                soundKey = 'Sound',
                channelKey = 'Channel',
                set = function(field, value)
                    Edit(function(saved) saved[key][field] = value end)
                end,
            })
        end
        fluent:Row(rowHL, 0):Slider(L['Throttle'], {
            width = 1,
            min = 0,
            max = 5,
            step = 0.5,
            value = shown.Throttle,
            tooltip = L['Seconds before this sound can play again.'],
            callbackOnRelease = true,
            callback = function(value)
                Edit(function(saved) saved.Throttle = value end)
            end,
        })
    end)
end

-- Each Custom list spell's speaker, opening its sounds on the trigger's unit
---@param trigger CDMTrigger
---@param id string
---@return NorskenCore.SpellListRowButton
local function SpeakerButton(trigger, id)
    return {
        image = NRSKNUI.Media.SoundIcon,
        title = L['Sounds'],
        tooltip = L['Played as this aura lands, stacks or goes.'],
        lit = function(spellID) return CDM:PlaysAuraSound(spellID, trigger.Unit) end,
        onClick = function(spellID, speaker, paint)
            speaker.gui:ToggleFlyout(speaker, {
                width = SOUND_FLYOUT_WIDTH,
                build = function(page) BuildSounds(page, spellID, trigger, id, paint) end,
            })
        end,
    }
end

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
        options = SPELL_SOURCES,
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
        source.rowButton = SpeakerButton(trigger, id)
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
    local placeholder = PlaceholderCheckbox(display, trigger, apply)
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

-- Exports --

Shared.PlaceholderCheckbox = PlaceholderCheckbox
