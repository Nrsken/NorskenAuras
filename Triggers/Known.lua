---@class NorskenAuras
local NRSKNUI = _G.NorskenAuras
---@class CDMModule
local CDM = NRSKNUI:GetModule('CDM')
local TriggerTypes = CDM.TriggerTypes
local Spell = TriggerTypes.spell

-- Trigger --

-- Active while the character knows the spell, a proc spell only while it replaces another
TriggerTypes.known = {
    PlainNames = true,

    -- Loaded either way, as Inverse is active without the spell
    IsKnown = function() return true end,

    Resolve = CDM.FollowSpell,

    IsStale = Spell.IsStale,

    ---@param layer CDMLayer
    Update = function(layer)
        CDM:SetLayerValue(layer, 1, 1)
        CDM:UpdateTexts(layer)
    end,

    ---@param layer CDMLayer
    ---@param trigger CDMTrigger
    ---@return boolean
    IsActive = function(layer, trigger)
        if CDM.IsPreviewingLayer(layer) then return true end
        if not trigger.SpellID then return false end

        return (layer.spellID ~= nil) ~= trigger.Inverse
    end,

    Warnings = Spell.Warnings,
}

-- Conditions --

CDM.ConditionChecks.known = {
    active = { type = 'bool', get = TriggerTypes.known.IsActive },
    overridden = CDM.ConditionChecks.spell.overridden,
}
