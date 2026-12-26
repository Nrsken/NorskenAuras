---@class NorskenAuras
local NRSKNUI = _G.NorskenAuras
local L = NRSKNUI.Libs.AL

local Shared = NRSKNUI.CDMOptions
local PlaceholderCheckbox = Shared.PlaceholderCheckbox
local TriggerRows = Shared.TriggerRows
local TextCodes = Shared.TextCodes

TextCodes.gcd = {
    p = L['Time left'],
    t = L['Duration'],
    n = L['Global Cooldown'],
}

---@param typeRow KajiGUIFluentRow
---@param display CDMDisplay
---@param trigger CDMTrigger
---@param apply fun(part: NorskenCore.Apply)
function TriggerRows.gcd(_, typeRow, display, trigger, _, apply)
    typeRow:Checkbox(L['Placeholder'], PlaceholderCheckbox(display, trigger, apply))
end
