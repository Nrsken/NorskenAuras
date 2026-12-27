---@class NorskenAuras
local NRSKNUI = _G.NorskenAuras
local L = NRSKNUI.Libs.AL
local Theme = NRSKNUI.Theme
local rowH = Theme.rowHeight

local Shared = NRSKNUI.CDMOptions
local OverrideCheckbox = Shared.OverrideCheckbox
local SpellPicker = Shared.SpellPicker
local TriggerRows = Shared.TriggerRows
local TextCodes = Shared.TextCodes

TextCodes.glow = {
    n = L['Spell name'],
    i = L['Spell icon'],
}

---@param card KajiGUIFluentCard
---@param typeRow KajiGUIFluentRow
---@param display CDMDisplay
---@param trigger CDMTrigger
---@param id string
---@param apply fun(part: NorskenCore.Apply)
function TriggerRows.glow(card, typeRow, display, trigger, id, apply)
    SpellPicker(card, typeRow, display, trigger, id, apply)
    card:Row(rowH):Checkbox(L['Ignore Override'], OverrideCheckbox(trigger, apply))
end
