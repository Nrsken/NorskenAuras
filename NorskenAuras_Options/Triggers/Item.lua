---@class NorskenAuras
local NRSKNUI = _G.NorskenAuras
local Apply = NRSKNUI.Enum.Apply
local L = NRSKNUI.Libs.AL
local Theme = NRSKNUI.Theme
local rowH = Theme.rowHeight

local tostring = tostring
local tonumber = tonumber

local GetItemIconByID = C_Item.GetItemIconByID
local GetItemNameByID = C_Item.GetItemNameByID

local Shared = NRSKNUI.CDMOptions
local ITEMS = Shared.ITEMS
local QUESTION_MARK = Shared.QUESTION_MARK
local Reopen = Shared.Reopen
local TRINKETS = Shared.TRINKETS
local TriggerRows = Shared.TriggerRows
local TextCodes = Shared.TextCodes

TextCodes.item = {
    p = L['Cooldown time left'],
    t = L['Cooldown length'],
    s = L['Count in your bags'],
    n = L['Item name'],
    i = L['Item icon'],
}

---@param card KajiGUIFluentCard
---@param typeRow KajiGUIFluentRow
---@param display CDMDisplay
---@param trigger CDMTrigger
---@param id string
---@param apply fun(part: NorskenCore.Apply)
function TriggerRows.item(card, typeRow, display, trigger, id, apply)
    typeRow:Dropdown(L['Item'], {
        width = 0.5,
        options = ITEMS,
        value = trigger.Item,
        callback = function(value)
            trigger.Item = value
            apply(Apply.All)
            card:Rebuild()
        end,
    })
    if trigger.Item == 'trinket1' or trigger.Item == 'trinket2' then
        local trinketRow = card:Row(rowH)
        trinketRow:Checkbox(L['Hide Passive Trinkets'], {
            width = 0.5,
            tooltip = L['A trinket without an on-use effect is not tracked.'],
            value = trigger.HidePassive,
            callback = function(checked)
                trigger.HidePassive = checked
                apply(Apply.All)
            end,
        })
        trinketRow:Button(L['Trinket Blacklist'], {
            width = 0.5,
            height = 24,
            yOffset = -14,
            tooltip = L['Trinkets that are never tracked, for on-use effects that only switch a mode.'],
            callback = function()
                Shared.trinketReturnKey = id
                Reopen(TRINKETS)
            end,
        })
    elseif trigger.Item == 'custom' then
        local itemRow = card:Row(rowH)
        itemRow:EditBox(L['Item ID'], {
            width = 0.5,
            value = trigger.ItemID and tostring(trigger.ItemID) or '',
            callback = function(text)
                trigger.ItemID = tonumber(text)
                apply(Apply.All)
                card:Rebuild()
            end,
        })
        local name = trigger.ItemID and GetItemNameByID(trigger.ItemID)
        itemRow:Icon({
            width = 0.5,
            size = 24,
            yOffset = -14,
            texture = trigger.ItemID and GetItemIconByID(trigger.ItemID) or QUESTION_MARK,
            text = name and { text = name } or nil,
            tooltip = function(tooltip)
                if trigger.ItemID then tooltip:SetItemByID(trigger.ItemID) end
            end,
        })
    end
    local showRow = card:Row(rowH)
    showRow:Dropdown(L['Show'], {
        width = 0.5,
        options = Shared.SHOW_ON,
        value = trigger.ShowOn,
        callback = function(value)
            trigger.ShowOn = value
            apply(Apply.Visibility)
        end,
    })
    if trigger.Item ~= 'trinket1' and trigger.Item ~= 'trinket2' then
        showRow:Checkbox(L['Show When Not in Bags'], {
            width = 0.5,
            tooltip = L["Keep showing the item even when not in bags."],
            value = trigger.ShowNotOwned,
            callback = function(checked)
                trigger.ShowNotOwned = checked
                apply(Apply.All)
            end,
        })
    end
end
