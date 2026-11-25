---@class NorskenAuras
local NRSKNUI = _G.NorskenAuras
---@class CDMModule
local CDM = NRSKNUI:GetModule('CDM')
local Apply = NRSKNUI.Enum.Apply
local Theme = NRSKNUI.Theme
local L = NRSKNUI.Libs.AL
local rowH = Theme.rowHeight

local Shared = NRSKNUI.CDMOptions
local TriggerRows = Shared.TriggerRows
local TextCodes = Shared.TextCodes

local ipairs = ipairs

TextCodes.pet = {
    n = L['Pet state'],
}

local STATES = NRSKNUI.ChoiceOptions(CDM.PET_STATES, CDM.PET_STATE_NAMES)

-- The Pet Specialization check's list, Any first
local SPECS = { { value = 0, text = L['Any'] } }
for _, option in ipairs(NRSKNUI.CDMConditionsTab.SELECT_OPTIONS.petSpec) do
    SPECS[#SPECS + 1] = option
end

---@param card KajiGUIFluentCard
---@param typeRow KajiGUIFluentRow
---@param trigger CDMTrigger
---@param apply fun(part: NorskenCore.Apply)
function TriggerRows.pet(card, typeRow, _, trigger, _, apply)
    typeRow:Dropdown(L['State'], {
        width = 0.5,
        tooltip = L['Dead stays on after the pet despawns, until a live pet is out or you die. A Hunter pet stays dead until revived.'],
        options = STATES,
        value = trigger.State,
        callback = function(value)
            trigger.State = value
            apply(Apply.Visibility)
        end,
    })
    typeRow:Checkbox(L['Inverse'], {
        width = 0.5,
        tooltip = L['Active while a live pet is not in this state.'],
        value = trigger.Inverse,
        callback = function(checked)
            trigger.Inverse = checked
            apply(Apply.Visibility)
        end,
    })
    local row = card:Row(rowH)
    row:Dropdown(L['Pet Specialization'], {
        width = 1,
        tooltip = L['Only Hunter pets have one.'],
        options = SPECS,
        value = trigger.PetSpec,
        callback = function(value)
            trigger.PetSpec = value
            apply(Apply.Visibility)
        end,
    })
end
