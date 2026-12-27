---@class NorskenAuras
local NRSKNUI = _G.NorskenAuras
---@class CDMModule
local CDM = NRSKNUI:GetModule('CDM')
local TriggerTypes = CDM.TriggerTypes
local Spell = TriggerTypes.spell

local pairs = pairs

-- Trigger --

-- A Cooldown trigger's layer that is active while the spell can be cast, which its events update too
TriggerTypes.usable = {
    PlainNames = true,

    IsKnown = Spell.IsKnown,

    Resolve = Spell.Resolve,

    IsStale = Spell.IsStale,

    Update = Spell.Update,

    ---@param layer CDMLayer
    ---@param trigger CDMTrigger
    ---@return boolean
    IsActive = function(layer, trigger)
        if CDM.IsPreviewingLayer(layer) then return true end
        if not layer.spellID then return false end

        local state = layer.state
        local usable = state.usable == true and (trigger.IgnoreCooldown or not state.onCooldown)
        return usable ~= trigger.Inverse
    end,

    IsStandby = Spell.IsStandby,

    RefreshUsable = Spell.RefreshUsable,

    Warnings = Spell.Warnings,
}

-- Conditions --

CDM.ConditionChecks.usable = {}
for key, check in pairs(CDM.ConditionChecks.spell) do
    CDM.ConditionChecks.usable[key] = check
end
CDM.ConditionChecks.usable.active = { type = 'bool', get = TriggerTypes.usable.IsActive }
