---@class NorskenAuras
local NRSKNUI = _G.NorskenAuras
local Apply = NRSKNUI.Enum.Apply
local L = NRSKNUI.Libs.AL
local Theme = NRSKNUI.Theme
local rowH = Theme.rowHeight

local Shared = NRSKNUI.CDMOptions
local OverrideCheckbox = Shared.OverrideCheckbox
local InverseCheckbox = Shared.InverseCheckbox
local SpellPicker = Shared.SpellPicker
local TriggerRows = Shared.TriggerRows
local TextCodes = Shared.TextCodes

TextCodes.usable = TextCodes.spell

---@param card KajiGUIFluentCard
---@param typeRow KajiGUIFluentRow
---@param display CDMDisplay
---@param trigger CDMTrigger
---@param id string
---@param apply fun(part: NorskenCore.Apply)
function TriggerRows.usable(card, typeRow, display, trigger, id, apply)
    SpellPicker(card, typeRow, display, trigger, id, apply)

    local row = card:Row(rowH)
    row:Checkbox(L['Ignore Cooldown'], {
        width = 0.5,
        tooltip = L['Only check resources and other requirements, a spell on cooldown still counts as usable.'],
        value = trigger.IgnoreCooldown,
        callback = function(checked)
            trigger.IgnoreCooldown = checked
            apply(Apply.Visibility)
        end,
    })
    row:Checkbox(L['Inverse'], InverseCheckbox(trigger, L["Active while the spell isn't usable."], apply))
    card:Row(rowH):Checkbox(L['Ignore Override'], OverrideCheckbox(trigger, apply))
end
