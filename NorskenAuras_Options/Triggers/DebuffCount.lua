---@class NorskenAuras
local NRSKNUI = _G.NorskenAuras
local rowH = NRSKNUI.Theme.rowHeight
local Apply = NRSKNUI.Enum.Apply
local L = NRSKNUI.Libs.AL

local Shared = NRSKNUI.CDMOptions
local AuraSpellRows = Shared.AuraSpellRows
local TriggerRows = Shared.TriggerRows
local TextCodes = Shared.TextCodes

-- The order of Core's AURA_COUNT_MODES
local COUNT_ENEMIES = NRSKNUI.ChoiceOptions(NRSKNUI.AURA_COUNT_MODES, {
    all = L['All Nameplates'],
    player = L['In Combat With You'],
    group = L['In Combat With You or Party'],
})

TextCodes.debuffCount = {
    n = L['Spell name'],
    i = L['Spell icon'],
    extra = {
        { code = 'dotted', label = L['Enemies with the debuff'], perTrigger = true },
        { code = 'enemies', label = L['Enemies counted'], perTrigger = true },
    },
}

---@param card KajiGUIFluentCard
---@param typeRow KajiGUIFluentRow
---@param display CDMDisplay
---@param trigger CDMTrigger
---@param id string
---@param apply fun(part: NorskenCore.Apply)
function TriggerRows.debuffCount(card, typeRow, display, trigger, id, apply)
    local spellRow = AuraSpellRows(card, typeRow, display, trigger, id, apply)
    spellRow:Checkbox(L['Cast by Me'], {
        width = 0.5,
        value = trigger.OwnOnly,
        callback = function(checked)
            trigger.OwnOnly = checked
            apply(Apply.All)
        end,
    })

    -- A Custom list leaves room beside Cast by Me
    local custom = trigger.Source == 'custom'
    local countRow = custom and spellRow or card:Row(rowH)
    countRow:Dropdown(L['Count Enemies'], {
        width = custom and 0.5 or 1,
        tooltip = L['Show the count with %dotted and %enemies in a text.'],
        options = COUNT_ENEMIES,
        value = trigger.CountEnemies,
        callback = function(value)
            trigger.CountEnemies = value
            apply(Apply.All)
        end,
    })
end
