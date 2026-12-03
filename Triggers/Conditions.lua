---@class NorskenAuras
local NRSKNUI = _G.NorskenAuras
---@class CDMModule
local CDM = NRSKNUI:GetModule('CDM')
local TriggerTypes = CDM.TriggerTypes
local LoadConditions = NRSKNUI.LoadConditions

local ipairs = ipairs
local pairs = pairs
local next = next

local CONDITIONS_ICON = 'Interface\\Icons\\INV_Misc_Gear_01'
local CONDITIONS_TYPES = { conditions = true }

local conditionLayers = {} ---@type table<CDMLayer, CDMTrigger>

---@param changed table<string, true>?
local function OnStateChanged(_, changed)
    for layer, trigger in pairs(conditionLayers) do
        if LoadConditions:Reads(trigger.Conditions, changed) then
            CDM:UpdateTriggers(layer.owner.id, CONDITIONS_TYPES)
        end
    end
end

-- Trigger --

-- Active while the player's states match, its Conditions read as a load block
TriggerTypes.conditions = {
    PlainNames = true,

    IsKnown = function() return true end,

    ---@param layer CDMLayer
    ---@param trigger CDMTrigger
    Resolve = function(layer, trigger)
        layer.spellID, layer.baseSpellID = nil, nil
        if not next(conditionLayers) then
            LoadConditions.RegisterCallback(CDM, 'StateChanged', OnStateChanged)
        end
        conditionLayers[layer] = trigger
        CDM:SetIconTexture(layer, CONDITIONS_ICON)
    end,

    ---@param layer CDMLayer
    Update = function(layer)
        CDM:SetLayerName(layer, '')
        CDM:SetLayerValue(layer, 1, 1)
        CDM:UpdateTexts(layer)
    end,

    ---@param layer CDMLayer
    ---@param trigger CDMTrigger
    ---@return boolean
    IsActive = function(layer, trigger)
        if CDM.IsPreviewingLayer(layer) then return true end
        return (LoadConditions:Check(trigger.Conditions))
    end,

    ---@param frame CDMIcon
    Unwatch = function(frame)
        local watching = next(conditionLayers) ~= nil
        for _, layer in ipairs(frame.layers) do
            conditionLayers[layer] = nil
        end

        if watching and not next(conditionLayers) then
            LoadConditions.UnregisterCallback(CDM, 'StateChanged')
        end
    end,

    ---@return string icon
    Texture = function() return CONDITIONS_ICON end,
}

-- Conditions --

CDM.ConditionChecks.conditions = {
    active = { type = 'bool', get = TriggerTypes.conditions.IsActive },
}
