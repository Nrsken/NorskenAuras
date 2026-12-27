---@class NorskenAuras
local NRSKNUI = _G.NorskenAuras
local Theme = NRSKNUI.Theme
local L = NRSKNUI.Libs.AL
---@class CDMModule
local CDM = NRSKNUI:GetModule('CDM')
local rowH = Theme.rowHeight

local Shared = NRSKNUI.CDMOptions
local PlaceholderCheckbox = Shared.PlaceholderCheckbox
local OverrideCheckbox = Shared.OverrideCheckbox
local SpellPicker = Shared.SpellPicker
local TriggerRows = Shared.TriggerRows
local TextCodes = Shared.TextCodes

local GetMacroIndexByName = GetMacroIndexByName
local InCombatLockdown = InCombatLockdown
local GetNumMacros = GetNumMacros
local CreateMacro = CreateMacro
local PickupMacro = PickupMacro
local tconcat = table.concat

local MAX_ACCOUNT_MACROS = Constants.MacroConsts.MAX_ACCOUNT_MACROS

local MACRO_NAME = '!NADestroyTotem'
local MACRO_ICON = 3565451

TextCodes.totem = {
    p = L['Time left'],
    t = L['Duration'],
    n = L['Spell name'],
    i = L['Spell icon'],
}

-- Puts the macro on the cursor, made on the first drag
local function PickupDestroyMacro()
    if InCombatLockdown() then
        NRSKNUI:Print(L["Macros can't be placed in combat."])
        return
    end

    if GetMacroIndexByName(MACRO_NAME) == 0 then
        if GetNumMacros() >= MAX_ACCOUNT_MACROS then
            NRSKNUI:Print(L['There is no free general macro slot.'])
            return
        end

        local lines = {}
        for slot = 1, CDM.TOTEM_SLOT_COUNT do
            lines[slot] = '/click ' .. CDM.TOTEM_DESTROY_BUTTON .. slot
        end
        CreateMacro(MACRO_NAME, MACRO_ICON, tconcat(lines, '\n'), false)
    end
    PickupMacro(GetMacroIndexByName(MACRO_NAME))
end

---@param card KajiGUIFluentCard
---@param typeRow KajiGUIFluentRow
---@param display CDMDisplay
---@param trigger CDMTrigger
---@param id string
---@param apply fun(part: NorskenCore.Apply)
function TriggerRows.totem(card, typeRow, display, trigger, id, apply)
    SpellPicker(card, typeRow, display, trigger, id, apply)

    local row = card:Row(rowH)
    row:Checkbox(L['Placeholder'], PlaceholderCheckbox(display, trigger, apply))
    row:Checkbox(L['Ignore Override'], OverrideCheckbox(trigger, apply))

    card:Row(rowH):Icon({
        width = 1,
        size = 32,
        texture = MACRO_ICON,
        hover = true,
        text = { text = L['Destroy Totems Macro'], description = L['Drag it to your action bar.'] },
        tooltipTitle = L['Destroy Totems Macro'],
        tooltip = L['Removes all your totems. Needs a loaded totem display.'],
        onDrag = PickupDestroyMacro,
    })
end
