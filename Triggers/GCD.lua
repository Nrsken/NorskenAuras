---@class NorskenAuras
local NRSKNUI = _G.NorskenAuras
---@class CDMModule
local CDM = NRSKNUI:GetModule('CDM')
local TriggerTypes = CDM.TriggerTypes
local GCD_SPELL = NRSKNUI.GCD_SPELL
local L = NRSKNUI.Libs.AL

local GetTime = GetTime
local ipairs = ipairs
local pairs = pairs
local next = next

local GetSpellCooldown = C_Spell.GetSpellCooldown
local NewTimer = C_Timer.NewTimer

-- The unhasted GCD, which the preview loops until a real one has run
local BASE_GCD_LENGTH = 1.5

local gcdLayers = {} ---@type table<CDMLayer, true>
local gcdRunning = false
local gcdLength = BASE_GCD_LENGTH
local gcdStart, gcdEnd = 0, 0
local endTimer ---@type FunctionContainer?

-- GCD --

-- The GCD spell is never secret, so its numbers are compared in Lua
---@return boolean changed
local function ReadGCD()
    local gcd = GetSpellCooldown(GCD_SPELL)
    if not gcd.isActive then
        local changed = gcdRunning
        gcdRunning = false
        return changed
    end

    local start, length = gcd.startTime, gcd.duration
    ---@diagnostic disable-next-line: secret-comparison
    if gcdRunning and start == gcdStart and length == gcdLength then return false end

    gcdRunning, gcdStart, gcdLength = true, start, length
    ---@diagnostic disable-next-line: secret-arithmetic
    gcdEnd = start + length
    return true
end

local function StopEndTimer()
    if not endTimer then return end

    endTimer:Cancel()
    endTimer = nil
end

local OnGCDEnd

-- No event fires when the GCD ends, so a timer wakes the layers to go inactive
local function StartEndTimer()
    StopEndTimer()
    local now = GetTime()
    if gcdRunning and gcdEnd > now then
        endTimer = NewTimer(gcdEnd - now, OnGCDEnd)
    end
end

local function UpdateGCDLayers()
    StartEndTimer()
    for layer in pairs(gcdLayers) do
        CDM:UpdateLayer(layer)
    end
end

-- A queued cast may start the next GCD before its cooldown event arrives
OnGCDEnd = function()
    endTimer = nil
    ReadGCD()
    UpdateGCDLayers()
end

-- Events --

local events = NRSKNUI:EmbedEvents({})

-- One press fires a burst of these, only the first reads a new GCD
local function OnCooldownEvent()
    if ReadGCD() then
        UpdateGCDLayers()
    end
end

-- Trigger --

TriggerTypes.gcd = {
    PlainNames = true,

    IsKnown = function() return true end,

    ---@param layer CDMLayer
    Resolve = function(layer)
        layer.spellID, layer.baseSpellID = nil, nil
        if not next(gcdLayers) then
            events:RegisterEvent('SPELL_UPDATE_COOLDOWN', OnCooldownEvent)
            ReadGCD()
            StartEndTimer()
        end
        gcdLayers[layer] = true
        CDM:SetIconTexture(layer, nil)
    end,

    ---@param layer CDMLayer
    Update = function(layer)
        layer.timerEnd = gcdRunning and gcdEnd or nil
        layer.timerLength = gcdLength
        CDM.UpdateCountdown(layer)
    end,

    ---@param layer CDMLayer
    ---@param trigger CDMTrigger
    ---@return boolean
    IsActive = function(layer, trigger)
        return trigger.Placeholder == true or CDM.IsCountdownActive(layer)
    end,

    ---@param frame CDMIcon
    Unwatch = function(frame)
        local watching = next(gcdLayers) ~= nil
        for _, layer in ipairs(frame.layers) do
            gcdLayers[layer] = nil
        end

        if watching and not next(gcdLayers) then
            events:UnregisterAllEvents()
            StopEndTimer()
        end
    end,

    ---@return string name
    Name = function() return L['Global Cooldown'] end,
}

-- Conditions --

-- Active is the GCD running, so the look a placeholder has between GCDs is Active off
CDM.ConditionChecks.gcd = {
    active = CDM.ConditionChecks.timer.active,
    remaining = CDM.ConditionChecks.timer.remaining,
}
