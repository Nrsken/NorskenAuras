---@class NorskenAuras
local NRSKNUI = _G.NorskenAuras
---@class CDMModule
local CDM = NRSKNUI:GetModule('CDM')
local Apply = NRSKNUI.Enum.Apply
local L = NRSKNUI.Libs.AL
local Theme = NRSKNUI.Theme
local rowH = Theme.rowHeight
local Shared = NRSKNUI.CDMOptions
local SpellList = NRSKNUI.GUISpellList
local CatalogueOptions = Shared.CatalogueOptions
local CataloguePicker = Shared.CataloguePicker
local RenameForSpell = Shared.RenameForSpell
local QUESTION_MARK = Shared.QUESTION_MARK
local SPELL_SOURCES = Shared.SPELL_SOURCES
local TriggerRows = Shared.TriggerRows
local TextCodes = Shared.TextCodes
local Reopen = Shared.Reopen

local tostring = tostring

local GetSpellTexture = C_Spell.GetSpellTexture
local GetSpellName = C_Spell.GetSpellName

TextCodes.spell = {
    p = L['Cooldown time left'],
    t = L['Cooldown length'],
    s = L['Charges or cast count'],
    n = L['Spell name'],
    i = L['Spell icon'],
}

-- What a typed spell can't do for this character
---@param trigger CDMTrigger
---@return KajiGUINotice?
local function SpellNotice(trigger)
    local spellID = trigger.SpellID
    -- Not knowing it is what a Spell Known trigger is for
    if not spellID or trigger.Type == 'known' then return nil end

    if not CDM:KnowsSpell(spellID) then
        return { level = 'info', text = L["You don't know this spell right now, so it stays inactive until you do."] }
    elseif CDM.SPELL_TYPES[trigger.Type] and CDM:LacksChargeVerdict(spellID) then
        return { text = L["Charges can read wrong, as Blizzard's Cooldown Manager doesn't track this spell."] }
    end
end

-- Source and the spell it picks, which every trigger on a spell starts with
---@param card KajiGUIFluentCard
---@param typeRow KajiGUIFluentRow
---@param display CDMDisplay
---@param trigger CDMTrigger
---@param id string
---@param apply fun(part: NorskenCore.Apply)
local function SpellPicker(card, typeRow, display, trigger, id, apply)
    typeRow:Dropdown(L['Source'], {
        width = 0.5,
        options = SPELL_SOURCES,
        value = trigger.Source,
        callback = function(value)
            trigger.Source = value
            if value == 'custom' then
                trigger.CooldownID = nil
            else
                -- A typed spell only stays when the Cooldown Manager has it too
                local cooldownID = trigger.SpellID and CDM.Catalogue:FindBySpell(trigger.SpellID, 'cooldown')
                local info = cooldownID and CDM.Catalogue:GetEntry(cooldownID)
                trigger.CooldownID = cooldownID
                trigger.SpellID = info and info.spellID or nil
            end
            apply(Apply.All)
            card:Rebuild()
        end,
    })

    if trigger.Source ~= 'custom' then
        local Category = Enum.CooldownViewerCategory
        typeRow:Dropdown(L['Spell'], {
            width = 0.5,
            tooltip = L["Spells Blizzard's Cooldown Manager tracks for your current spec."],
            options = CatalogueOptions({ Category.Essential, Category.Utility }),
            value = trigger.CooldownID,
            callback = CataloguePicker(trigger, display, id, apply),
        })
        return
    end

    local typed = trigger.SpellID and tostring(trigger.SpellID) or ''
    typeRow:EditBox(L['Spell'], {
        width = 0.2,
        tooltip = L['A spell ID, or the name of a spell you know.'],
        value = typed,
        notice = SpellNotice(trigger),
        callback = function(text)
            if text == typed then return end

            local info = SpellList:Lookup(text)
            local spellID = info and info.spellID
            if spellID == trigger.SpellID or (not spellID and text ~= '') then
                -- Puts the ID back over a name or a spell that doesn't exist
                card:Rebuild()
                return
            end

            if spellID then
                RenameForSpell(display, trigger, spellID)
            end
            trigger.SpellID = spellID
            apply(Apply.All)
            Reopen(id)
        end,
    })
    local name = trigger.SpellID and GetSpellName(trigger.SpellID)
    typeRow:Icon({
        width = 0.3,
        size = 24,
        yOffset = -14,
        texture = trigger.SpellID and GetSpellTexture(trigger.SpellID) or QUESTION_MARK,
        text = name and { text = name } or nil,
        tooltip = function(tooltip)
            if trigger.SpellID then
                tooltip:SetSpellByID(trigger.SpellID)
            end
        end,
    })
end

---@param trigger CDMTrigger
---@param apply fun(part: NorskenCore.Apply)
---@return table
local function OverrideCheckbox(trigger, apply)
    return {
        width = 0.5,
        tooltip = L['Keep tracking this spell while another spell replaces it.'],
        value = trigger.IgnoreOverride,
        callback = function(checked)
            trigger.IgnoreOverride = checked or nil
            apply(Apply.All)
        end,
    }
end

---@param trigger CDMTrigger
---@param tooltip string
---@param apply fun(part: NorskenCore.Apply)
---@return table
local function InverseCheckbox(trigger, tooltip, apply)
    return {
        width = 0.5,
        tooltip = tooltip,
        value = trigger.Inverse,
        callback = function(checked)
            trigger.Inverse = checked
            apply(Apply.Visibility)
        end,
    }
end

---@param card KajiGUIFluentCard
---@param typeRow KajiGUIFluentRow
---@param display CDMDisplay
---@param trigger CDMTrigger
---@param id string
---@param apply fun(part: NorskenCore.Apply)
function TriggerRows.spell(card, typeRow, display, trigger, id, apply)
    SpellPicker(card, typeRow, display, trigger, id, apply)

    local row = card:Row(rowH)
    row:Dropdown(L['Show'], {
        width = 0.5,
        options = Shared.SHOW_ON,
        value = trigger.ShowOn,
        callback = function(value)
            trigger.ShowOn = value
            apply(Apply.Visibility)
        end,
    })
    row:Checkbox(L['Ignore Override'], OverrideCheckbox(trigger, apply))
end

-- Exports --

Shared.OverrideCheckbox = OverrideCheckbox
Shared.InverseCheckbox = InverseCheckbox
Shared.SpellPicker = SpellPicker
