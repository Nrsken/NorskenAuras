---@class NorskenAuras
local NRSKNUI = _G.NorskenAuras
---@class CDMModule
local CDM = NRSKNUI:GetModule('CDM')
local TriggerTypes = CDM.TriggerTypes
local Spell = TriggerTypes.spell

local ipairs = ipairs
local pairs = pairs
local next = next

local IsSpellOverlayed = C_SpellActivationOverlay.IsSpellOverlayed

local glowLayers = {} ---@type table<CDMLayer, true>

-- Events --

local events = NRSKNUI:EmbedEvents({})

---@param spellID number
local function OnGlow(_, spellID)
    for layer in pairs(glowLayers) do
        if layer.spellID == spellID or layer.baseSpellID == spellID then
            CDM:UpdateLayer(layer)
        end
    end
end

-- Trigger --

-- Active while the game glows the spell's button for a proc
TriggerTypes.glow = {
    PlainNames = true,

    IsKnown = Spell.IsKnown,

    ---@param layer CDMLayer
    ---@param trigger CDMTrigger
    Resolve = function(layer, trigger)
        if not next(glowLayers) then
            events:RegisterEvent('SPELL_ACTIVATION_OVERLAY_GLOW_SHOW', OnGlow)
            events:RegisterEvent('SPELL_ACTIVATION_OVERLAY_GLOW_HIDE', OnGlow)
        end
        glowLayers[layer] = true

        CDM.FollowSpell(layer, trigger)
    end,

    IsStale = Spell.IsStale,

    ---@param layer CDMLayer
    Update = function(layer)
        layer.state.proc = layer.spellID ~= nil and IsSpellOverlayed(layer.spellID)
        CDM:SetLayerValue(layer, 1, 1)
        CDM:UpdateTexts(layer)
    end,

    ---@param layer CDMLayer
    ---@return boolean
    IsActive = function(layer)
        return CDM.IsPreviewingLayer(layer) or layer.state.proc == true
    end,

    IsStandby = Spell.IsStandby,

    ---@param frame CDMIcon
    Unwatch = function(frame)
        local watching = next(glowLayers) ~= nil
        for _, layer in ipairs(frame.layers) do
            glowLayers[layer] = nil
        end

        if watching and not next(glowLayers) then
            events:UnregisterAllEvents()
        end
    end,

    Warnings = Spell.Warnings,
}

-- Conditions --

CDM.ConditionChecks.glow = {
    active = { type = 'bool', get = TriggerTypes.glow.IsActive },
    overridden = CDM.ConditionChecks.spell.overridden,
}
