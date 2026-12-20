---@class NorskenAuras
local NRSKNUI = _G.NorskenAuras
local Apply = NRSKNUI.Enum.Apply
local L = NRSKNUI.Libs.AL

local Shared = NRSKNUI.CDMOptions
local TriggerRows = Shared.TriggerRows
local TextCodes = Shared.TextCodes

TextCodes.currency = {
    p = L['Quantity, the amount you have'],
    t = L['Max quantity, 0 without a cap'],
    n = L['Currency name'],
    i = L['Currency icon'],
    tokens = {
        weekly = L['Earned this week'],
        weeklyMax = L['Weekly max'],
        season = L['Earned this season'],
    },
}

local GetCurrencyListInfo = C_CurrencyInfo.GetCurrencyListInfo
local GetCurrencyListSize = C_CurrencyInfo.GetCurrencyListSize
local ExpandCurrencyList = C_CurrencyInfo.ExpandCurrencyList

-- Built for each card, as a currency can be discovered mid session
---@return table[]
local function CurrencyOptions()
    -- Blizzard's list skips what sits under a collapsed header, so open them for the walk
    local opened = {}
    local index = 1
    -- The list grows as headers open, so its size is read every step
    while index <= GetCurrencyListSize() do
        local info = GetCurrencyListInfo(index)
        if info.isHeader and not info.isHeaderExpanded then
            ExpandCurrencyList(index, true)
            opened[info.name] = true
        end
        index = index + 1
    end

    local options = {}
    for i = 1, GetCurrencyListSize() do
        local info = GetCurrencyListInfo(i)
        if info.isHeader then
            options[#options + 1] = { value = 'header:' .. i, text = info.name, header = true }
        else
            options[#options + 1] = { value = info.currencyID, text = info.name }
        end
    end

    -- Last to first, so a sub header closes before the one holding it
    for i = GetCurrencyListSize(), 1, -1 do
        local info = GetCurrencyListInfo(i)
        if info.isHeader and opened[info.name] then
            ExpandCurrencyList(i, false)
        end
    end
    return options
end

---@param card KajiGUIFluentCard
---@param typeRow KajiGUIFluentRow
---@param trigger CDMTrigger
---@param apply fun(part: NorskenCore.Apply)
function TriggerRows.currency(card, typeRow, _, trigger, _, apply)
    typeRow:Dropdown(L['Currency'], {
        width = 1,
        searchable = true,
        tooltip = L['Currencies this character has never seen are left out.'],
        options = CurrencyOptions(),
        value = trigger.CurrencyID,
        callback = function(value)
            trigger.CurrencyID = value
            apply(Apply.All)
        end,
    })
end
