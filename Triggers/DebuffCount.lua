---@class NorskenAuras
local NRSKNUI = _G.NorskenAuras
---@class CDMModule
local CDM = NRSKNUI:GetModule('CDM')
local TriggerTypes = CDM.TriggerTypes
local Aura = TriggerTypes.aura

local ipairs = ipairs
local next = next

local countLayers = {} ---@type table<CDMLayer, true>

-- Events --

local COUNT_TYPES = { debuffCount = true }
local listener = {}

local function OnEnemiesChanged()
    CDM:UpdateAllTriggers(COUNT_TYPES)
end

-- Trigger --

---@param layer CDMLayer
---@return number
local function GetEnemies(layer)
    return NRSKNUI:GetNameplateEnemies(layer.owner.display.Triggers[layer.index].CountEnemies)
end

---The trigger a %dotted or %enemies without a number reads
---@param triggers CDMTrigger[]
---@return number?
function CDM.GetCountTrigger(triggers)
    for i, trigger in ipairs(triggers) do
        if TriggerTypes[trigger.Type].Counts then
            return i
        end
    end
    return nil
end

-- Active while an enemy counts, how many have the debuff is secret so only a text shows it
TriggerTypes.debuffCount = {
    Counts = true,
    PlainNames = true,

    IsKnown = Aura.IsKnown,

    ---@param trigger CDMTrigger
    Conform = function(trigger)
        if not CDM.IsChoice(NRSKNUI.AURA_COUNT_MODES, trigger.CountEnemies) then
            trigger.CountEnemies = nil
        end
    end,

    ---@param layer CDMLayer
    ---@param trigger CDMTrigger
    Resolve = function(layer, trigger)
        layer.spellID, layer.baseSpellID = nil, nil
        if not next(countLayers) then
            NRSKNUI.NameplateEnemies.RegisterCallback(listener, 'Changed', OnEnemiesChanged)
        end
        countLayers[layer] = true
        CDM:SetIconTexture(layer, CDM:GetTriggerTexture(trigger))
        -- The spells its texts count can be others now
        CDM:RefreshLayerTokens(layer)
    end,

    ---@param layer CDMLayer
    Update = function(layer)
        CDM:SetLayerValue(layer, 1, 1)
        CDM:UpdateTexts(layer)
    end,

    ---@param layer CDMLayer
    ---@return boolean
    IsActive = function(layer)
        return CDM.IsPreviewingLayer(layer) or GetEnemies(layer) > 0
    end,

    ---@param frame CDMIcon
    Unwatch = function(frame)
        local watching = next(countLayers) ~= nil
        for _, layer in ipairs(frame.layers) do
            countLayers[layer] = nil
        end

        if watching and not next(countLayers) then
            NRSKNUI.NameplateEnemies.UnregisterCallback(listener, 'Changed')
        end
    end,

    Warnings = Aura.Warnings,
}

-- Conditions --

CDM.ConditionChecks.debuffCount = {
    active = { type = 'bool', get = TriggerTypes.debuffCount.IsActive },
    enemies = { type = 'number', get = GetEnemies },
}
