---@class NorskenAuras
local NRSKNUI = _G.NorskenAuras
---@class CDMModule
local CDM = NRSKNUI:GetModule('CDM')
local TriggerTypes = CDM.TriggerTypes
local QUESTION_MARK = NRSKNUI.QuestionMarkTexture
local L = NRSKNUI.Libs.AL

local format = string.format
local wipe = table.wipe
local ipairs = ipairs
local next = next
local type = type

local GetCurrencyInfo = C_CurrencyInfo.GetCurrencyInfo

-- Every field a read holds, so one with no currency is complete too
local UNREAD = {
    known = false,
    name = '',
    icon = QUESTION_MARK,
    quantity = 0,
    max = 0,
    earnedThisWeek = 0,
    weeklyMax = 0,
    totalEarned = 0,
    capped = false,
    weeklyCapped = false,
    seasonCapped = false,
}

local currencyLayers = {} ---@type table<CDMLayer, CDMTrigger>

-- Currencies --

---@param fresh table
---@param currencyID number
local function ReadInto(fresh, currencyID)
    local info = GetCurrencyInfo(currencyID)
    if not info then return end

    local quantity, max = info.quantity, info.maxQuantity
    local earnedThisWeek, weeklyMax = info.quantityEarnedThisWeek, info.maxWeeklyQuantity
    fresh.known, fresh.name, fresh.icon = true, info.name, info.iconFileID
    fresh.quantity, fresh.max = quantity, max
    fresh.earnedThisWeek, fresh.weeklyMax, fresh.totalEarned = earnedThisWeek, weeklyMax, info.totalEarned
    -- A max of 0 means the currency has none
    fresh.capped = max > 0 and quantity >= max
    fresh.weeklyCapped = weeklyMax > 0 and earnedThisWeek >= weeklyMax
    fresh.seasonCapped = max > 0 and info.useTotalEarnedForMaxQty and info.totalEarned >= max
end

local reads = CDM.NewReads(UNREAD, ReadInto)

-- Nil until its trigger resolved, a text styled before that writes nothing
---@param layer CDMLayer
---@return table
local function LayerRead(layer)
    return layer.state.currency or UNREAD
end

-- Events --

local CURRENCY_TYPES = { currency = true }
local events = NRSKNUI:EmbedEvents({})

-- A nil currency means any of them may have changed
---@param currencyID number?
local function OnCurrencyUpdate(_, currencyID)
    local changed
    if currencyID then
        changed = reads:Refresh(currencyID)
    else
        changed = reads:RefreshAll()
    end
    if changed then
        CDM:UpdateAllTriggers(CURRENCY_TYPES)
    end
end

-- Trigger --

-- %p the quantity, %t its max, active while the currency exists
TriggerTypes.currency = {
    PlainNames = true,
    Value = true,
    Decimals = 0,

    Tokens = {
        weekly = function(layer) return format('%d', LayerRead(layer).earnedThisWeek) end,
        weeklyMax = function(layer) return format('%d', LayerRead(layer).weeklyMax) end,
        season = function(layer) return format('%d', LayerRead(layer).totalEarned) end,
    },

    IsKnown = function() return true end,

    ---@param trigger CDMTrigger
    Conform = function(trigger)
        if type(trigger.CurrencyID) ~= 'number' then
            trigger.CurrencyID = nil
        end
    end,

    ---@param layer CDMLayer
    ---@param trigger CDMTrigger
    Resolve = function(layer, trigger)
        layer.spellID, layer.baseSpellID = nil, nil
        if not next(currencyLayers) then
            events:RegisterEvent('CURRENCY_DISPLAY_UPDATE', OnCurrencyUpdate)
            -- The options can read a currency while nothing listens, so those reads may be old
            reads:RefreshAll()
        end
        currencyLayers[layer] = trigger
        local read = reads:Get(trigger.CurrencyID)
        layer.state.currency = read
        CDM:SetIconTexture(layer, read.icon)
    end,

    ---@param layer CDMLayer
    ---@param _ NorskenCore.IconStyle|CDMBarStyle
    ---@param trigger CDMTrigger
    Update = function(layer, _, trigger)
        local state = layer.state
        local read = reads:Get(trigger.CurrencyID)
        -- The icon can come in later than the rest at login
        if read.stamp ~= state.stamp then
            state.stamp = read.stamp
            CDM:SetIconTexture(layer, read.icon)
            CDM:RefreshLayerTokens(layer)
        end

        local name = read.name
        if name == '' and CDM.IsPreviewingLayer(layer) then
            name = L['Currency']
        end
        CDM:SetLayerName(layer, name)
        layer.value, layer.max = read.quantity, read.max
        CDM:SetLayerValue(layer, read.quantity, read.max)
        CDM:UpdateTexts(layer)
    end,

    ---@param layer CDMLayer
    ---@return boolean
    IsActive = function(layer)
        return LayerRead(layer).known or CDM.IsPreviewingLayer(layer)
    end,

    ---@param frame CDMIcon
    Unwatch = function(frame)
        local watching = next(currencyLayers) ~= nil
        for _, layer in ipairs(frame.layers) do
            currencyLayers[layer] = nil
        end

        if watching and not next(currencyLayers) then
            events:UnregisterAllEvents()
            wipe(reads.byID)
        end
    end,

    ---@param trigger CDMTrigger
    ---@return string?
    Name = function(trigger)
        local name = reads:Get(trigger.CurrencyID).name
        if name == '' then return nil end
        return name
    end,

    ---@param trigger CDMTrigger
    ---@return number|string icon
    Texture = function(trigger) return reads:Get(trigger.CurrencyID).icon end,
}

-- Conditions --

CDM.ConditionChecks.currency = {
    active = { type = 'bool', get = TriggerTypes.currency.IsActive },
    quantity = { type = 'number', get = function(layer) return LayerRead(layer).quantity end },
    maxQuantity = { type = 'number', get = function(layer) return LayerRead(layer).max end },
    earnedThisWeek = { type = 'number', get = function(layer) return LayerRead(layer).earnedThisWeek end },
    weeklyMax = { type = 'number', get = function(layer) return LayerRead(layer).weeklyMax end },
    totalEarned = { type = 'number', get = function(layer) return LayerRead(layer).totalEarned end },
    capped = { type = 'bool', get = function(layer) return LayerRead(layer).capped end },
    weeklyCapped = { type = 'bool', get = function(layer) return LayerRead(layer).weeklyCapped end },
    seasonCapped = { type = 'bool', get = function(layer) return LayerRead(layer).seasonCapped end },
}
