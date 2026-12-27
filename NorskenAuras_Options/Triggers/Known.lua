---@class NorskenAuras
local NRSKNUI = _G.NorskenAuras
local L = NRSKNUI.Libs.AL
local Theme = NRSKNUI.Theme
local rowH = Theme.rowHeight

local Shared = NRSKNUI.CDMOptions
local OverrideCheckbox = Shared.OverrideCheckbox
local InverseCheckbox = Shared.InverseCheckbox
local SpellPicker = Shared.SpellPicker
local TriggerRows = Shared.TriggerRows
local TextCodes = Shared.TextCodes

TextCodes.known = TextCodes.glow

---@param card KajiGUIFluentCard
---@param typeRow KajiGUIFluentRow
---@param display CDMDisplay
---@param trigger CDMTrigger
---@param id string
---@param apply fun(part: NorskenCore.Apply)
function TriggerRows.known(card, typeRow, display, trigger, id, apply)
    SpellPicker(card, typeRow, display, trigger, id, apply)

    local row = card:Row(rowH)
    row:Checkbox(L['Inverse'], InverseCheckbox(trigger, L["Active while you don't know the spell."], apply))
    row:Checkbox(L['Ignore Override'], OverrideCheckbox(trigger, apply))
end
