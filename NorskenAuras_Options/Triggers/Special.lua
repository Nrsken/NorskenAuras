---@class NorskenAuras
local NRSKNUI = _G.NorskenAuras
---@class CDMModule
local CDM = NRSKNUI:GetModule('CDM')
local Shared = NRSKNUI.CDMOptions
local Apply = NRSKNUI.Enum.Apply
local Theme = NRSKNUI.Theme
local L = NRSKNUI.Libs.AL
local rowH = Theme.rowHeight
local PlaceholderCheckbox = Shared.PlaceholderCheckbox
local TriggerRows = Shared.TriggerRows
local TextCodes = Shared.TextCodes

local TRACKERS = NRSKNUI.ChoiceOptions(CDM.SPECIAL_TRACKERS, {
    ironfur = L['Ironfur'],
})

-- The aura draws the bar, so its texts read as an aura's
TextCodes.special = TextCodes.aura

---@param card KajiGUIFluentCard
---@param typeRow KajiGUIFluentRow
---@param display CDMDisplay
---@param trigger CDMTrigger
---@param id string
---@param apply fun(part: NorskenCore.Apply)
function TriggerRows.special(card, typeRow, display, trigger, id, apply)
    typeRow:Dropdown(L['Tracker'], {
        width = 0.5,
        options = TRACKERS,
        value = trigger.Tracker,
        callback = function(value)
            trigger.Tracker = value
            apply(Apply.All)
        end,
    })
    card:Row(rowH):Checkbox(L['Placeholder'], PlaceholderCheckbox(display, trigger, apply))
end
