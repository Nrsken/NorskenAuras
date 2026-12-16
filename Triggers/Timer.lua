---@class NorskenAuras
local NRSKNUI = _G.NorskenAuras
---@class CDMModule
local CDM = NRSKNUI:GetModule('CDM')
local TriggerTypes = CDM.TriggerTypes
local L = NRSKNUI.Libs.AL

local issecretvalue = issecretvalue
local format = string.format
local GetTime = GetTime
local ipairs = ipairs
local pairs = pairs
local next = next

local GetOverrideSpell = C_Spell.GetOverrideSpell
local GetSpellTexture = C_Spell.GetSpellTexture
local IsSpellKnown = C_SpellBook.IsSpellKnown

local timerIndex = {} ---@type table<number, table<CDMLayer, true>> cast spellID -> timer layers it starts

---@param layer CDMLayer
local function DropCasts(layer)
    if not layer.castIDs then return end
    for _, castID in ipairs(layer.castIDs) do
        local layers = timerIndex[castID]
        if layers then
            layers[layer] = nil
            if not next(layers) then
                timerIndex[castID] = nil
            end
        end
    end
    layer.castIDs = nil
end

-- Trigger --

---@param trigger CDMTrigger
---@return number? spellID the override unless the trigger ignores it
---@return number? texture
local function ReadSpell(trigger)
    local base = trigger.SpellID
    if not base then return nil end

    local spellID = trigger.IgnoreOverride and base or GetOverrideSpell(base)
    return spellID, (GetSpellTexture(spellID))
end

TriggerTypes.timer = {
    ---@param trigger CDMTrigger
    ---@return boolean
    IsKnown = function(trigger)
        local spellID = trigger.SpellID
        if not spellID then return false end

        -- A talent-replaced spell is only known as its override
        return IsSpellKnown(spellID) or IsSpellKnown(GetOverrideSpell(spellID))
    end,

    ---Which casts start this layer's timer and its icon
    ---@param layer CDMLayer
    ---@param trigger CDMTrigger
    Resolve = function(layer, trigger)
        local base = trigger.SpellID

        -- An override swap re-resolves without Unwatch, so the old casts come off here
        DropCasts(layer)

        -- Casting the base spell, its override or one of the extra spells starts the timer
        local spellID, texture = ReadSpell(trigger)
        local castIDs = {}
        if base then
            ---@cast spellID -nil
            castIDs[1], castIDs[2] = base, spellID
            if trigger.AlsoSpellIDs then
                for _, extraID in ipairs(trigger.AlsoSpellIDs) do
                    castIDs[#castIDs + 1] = extraID
                end
            end
        end
        for _, castID in ipairs(castIDs) do
            timerIndex[castID] = timerIndex[castID] or {}
            timerIndex[castID][layer] = true
        end
        layer.castIDs = castIDs
        layer.spellID, layer.baseSpellID = spellID, base
        layer.timerLength = trigger.Duration

        -- ResolveOverrides finds the displays to re-resolve through the spell index
        CDM:WatchSpell(base, layer.owner.id)
        CDM:SetIconTexture(layer, texture)
    end,

    ---@param layer CDMLayer
    ---@param trigger CDMTrigger
    ---@return boolean
    IsStale = function(layer, trigger)
        local spellID, texture = ReadSpell(trigger)
        return spellID ~= layer.spellID or texture ~= layer.texture
    end,

    Update = CDM.UpdateCountdown,

    IsActive = CDM.IsCountdownActive,
}

---Warning text for Information tab's problem list
---@param i number
---@param trigger CDMTrigger
---@param warnings string[]
TriggerTypes.timer.Warnings = function(i, trigger, warnings)
    if trigger.SpellID then
        CDM:WarnUnknownSpell(warnings, i, trigger.SpellID)
    else
        warnings[#warnings + 1] = format(L['Trigger %d: no spell chosen.'], i)
    end
end

---@param frame CDMIcon
TriggerTypes.timer.Unwatch = function(frame)
    for _, layer in ipairs(frame.layers) do
        DropCasts(layer)
    end
end

-- Events --

local events = NRSKNUI:EmbedEvents({})

---@param spellID number
local function OnCast(_, _, _, spellID)
    -- A secret key can't index timerIndex
    if issecretvalue(spellID) then return end

    -- Nearly every cast is on a spell no timer watches
    local layers = timerIndex[spellID]
    if not layers then return end

    for layer in pairs(layers) do
        CDM.StartCountdown(layer)
    end
end

TriggerTypes.timer.RegisterEvents = function()
    events:RegisterUnitEvent('UNIT_SPELLCAST_SUCCEEDED', 'player', OnCast)
end

TriggerTypes.timer.UnregisterEvents = function()
    events:UnregisterAllUnitEvents()
end

-- Conditions --

CDM.ConditionChecks.timer = {
    active    = { type = 'bool', get = CDM.IsCountdownActive },
    remaining = { type = 'number', get = function(layer) return layer.endTime and layer.endTime - GetTime() or 0 end },
}
