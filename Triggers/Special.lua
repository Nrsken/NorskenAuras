---@class NorskenAuras
local NRSKNUI = _G.NorskenAuras
---@class CDMModule
local CDM = NRSKNUI:GetModule('CDM')
local TriggerTypes = CDM.TriggerTypes
local AuraType = TriggerTypes.aura

local issecretvalue = issecretvalue
local tremove = table.remove
local GetTime = GetTime
local ipairs = ipairs
local abs = math.abs
local max = math.max
local pairs = pairs
local next = next

local GetPlayerAuraBySpellID = C_UnitAuras.GetPlayerAuraBySpellID
local CreateDuration = C_DurationUtil.CreateDuration
local GetSpellTexture = C_Spell.GetSpellTexture
local IsSpellKnown = C_SpellBook.IsSpellKnown
local GetSpellName = C_Spell.GetSpellName
local NewTimer = C_Timer.NewTimer

-- A cast and the aura it put on start this close together
local MATCH_WINDOW = 0.2
-- A cast's aura can land a moment after the cast event, so an aura read finds it gone
local AURA_LAG = 0.5
-- A timer can fire a hair before the cast it waits for ends
local EXPIRY_SLACK = 0.01

-- Each tracker's spell and length, talents adding to every cast, one arming a longer next
local TRACKERS = {
    ironfur = {
        spell = 192081, -- Ironfur, the cast and the aura
        length = 7,
        bonuses = {
            [393611] = 2, -- Ursoc's Endurance
        },
        -- Guardian of Elune, a Mangle arms it and a Frenzied Regeneration takes it instead
        armed = { talent = 155578, by = 33917, spentBy = 22842, seconds = 3, window = 15 },
    },
}

-- What the trackers run on, each list shared by every layer on the tracker
local auraTriggers = {} ---@type table<string, CDMTrigger>
local casts = {} ---@type table<string, CDMSpecialCast[]>
local watchers = {} ---@type table<string, table<CDMLayer, true>>

-- One timer per tracker for the cast ending first, each with its own callback made once
local expiryTimers = {} ---@type table<string, table>
local expirers = {} ---@type table<string, fun()>

-- Casts as they came
local armedUntil = {} ---@type table<string, number>
local lastCastAt = {} ---@type table<string, number>
local lastCastArmed = {} ---@type table<string, boolean>

local events = NRSKNUI:EmbedEvents({})

-- The aura trigger a tracker runs on, made once with a placeholder and once without
---@param special CDMTrigger
---@return CDMTrigger
local function AuraTrigger(special)
    local key = special.Placeholder and special.Tracker .. ':placeholder' or special.Tracker
    local trigger = auraTriggers[key]
    if not trigger then
        trigger = CDM:NewTrigger('aura')
        trigger.Source = 'custom'
        trigger.SpellIDs = { TRACKERS[special.Tracker].spell }
        trigger.Placeholder = special.Placeholder
        auraTriggers[key] = trigger
    end
    return trigger
end

-- What the talents known now add to every cast
---@param tracker table
---@return number
local function Bonus(tracker)
    local seconds = 0
    for talent, add in pairs(tracker.bonuses) do
        if IsSpellKnown(talent) then
            seconds = seconds + add
        end
    end
    return seconds
end

---@param key string
local function Redraw(key)
    local layers = watchers[key]
    if not layers then return end

    for layer in pairs(layers) do
        CDM:DrawTicks(layer)
    end
end

---@param key string
local function ScheduleExpiry(key)
    local timer = expiryTimers[key]
    if timer then
        timer:Cancel()
    end
    expiryTimers[key] = nil

    local first
    for _, cast in ipairs(casts[key]) do
        if not first or cast.ends < first then
            first = cast.ends
        end
    end
    if first then
        expiryTimers[key] = NewTimer(max(first - GetTime(), 0), expirers[key])
    end
end

-- Drops every cast that ran out, then waits for the next
---@param key string
local function ExpireDue(key)
    local now = GetTime()
    local list = casts[key]
    for i = #list, 1, -1 do
        if list[i].ends <= now + EXPIRY_SLACK then
            tremove(list, i)
        end
    end
    ScheduleExpiry(key)
    Redraw(key)
end

---@param key string
---@param now number
---@param length number
local function AddCast(key, now, length)
    local duration = CreateDuration()
    duration:SetTimeFromStart(now, length)
    local list = casts[key]
    list[#list + 1] = { start = now, ends = now + length, duration = duration }
    ScheduleExpiry(key)
    Redraw(key)
end

---@param key string
local function ClearCasts(key)
    local list = casts[key]
    for i = #list, 1, -1 do
        list[i] = nil
    end
    ScheduleExpiry(key)
    Redraw(key)
end

---@param layer CDMLayer
local function DropLayer(layer)
    local key = layer.tracker
    if not key then return end

    local layers = watchers[key]
    layers[layer] = nil
    if not next(layers) then
        watchers[key] = nil
    end
    layer.tracker, layer.casts = nil, nil
    if not next(watchers) then
        events:UnregisterUnitEvent('UNIT_AURA', 'player')
    end
end

-- Events --

---@param spellID number
local function OnCast(_, _, _, spellID)
    -- A secret key can't be compared
    if issecretvalue(spellID) then return end

    local now = GetTime()
    for key, tracker in pairs(TRACKERS) do
        local armed = tracker.armed
        if spellID == tracker.spell then
            local armedEnd = armedUntil[key]
            local boosted = armedEnd ~= nil and armedEnd > now
            armedUntil[key] = nil
            lastCastAt[key], lastCastArmed[key] = now, boosted
            if watchers[key] then
                local base = NRSKNUI.db.char.SpecialLengths[key] or tracker.length
                AddCast(key, now, base + Bonus(tracker) + (boosted and armed.seconds or 0))
            end
        elseif armed and spellID == armed.by and IsSpellKnown(armed.talent) then
            armedUntil[key] = now + armed.window
        elseif armed and spellID == armed.spentBy then
            armedUntil[key] = nil
        end
    end
end

-- Outside combat the aura is the truth, so it teaches the length and drops casts it lost
local function OnAura()
    if NRSKNUI:AreAurasSecret() then return end

    local now = GetTime()
    for key in pairs(watchers) do
        local tracker = TRACKERS[key]
        local at = lastCastAt[key]
        local aura = GetPlayerAuraBySpellID(tracker.spell)
        if not aura then
            if casts[key][1] and (not at or now - at > AURA_LAG) then
                ClearCasts(key)
            end
        elseif at and not lastCastArmed[key] then
            local duration, expires = aura.duration, aura.expirationTime
            if not issecretvalue(duration) and not issecretvalue(expires) and abs(expires - duration - at) < MATCH_WINDOW then
                NRSKNUI.db.char.SpecialLengths[key] = duration - Bonus(tracker)
            end
        end
    end
end

-- Trigger --

-- Secret, as the aura draws the bar and we never learn it's up
TriggerTypes.special = {
    Secret = true,

    ---@param trigger CDMTrigger
    ---@return boolean
    IsKnown = function(trigger) return IsSpellKnown(TRACKERS[trigger.Tracker].spell) end,

    ---@param trigger CDMTrigger
    Conform = function(trigger)
        if not CDM.IsChoice(CDM.SPECIAL_TRACKERS, trigger.Tracker) then
            trigger.Tracker = CDM.TRIGGER_TEMPLATES.special.Tracker
        end
    end,

    ---@param trigger CDMTrigger
    ---@return string?
    Name = function(trigger) return GetSpellName(TRACKERS[trigger.Tracker].spell) end,

    ---@param trigger CDMTrigger
    ---@return number?
    Texture = function(trigger) return GetSpellTexture(TRACKERS[trigger.Tracker].spell) end,

    ---@param layer CDMLayer
    ---@param trigger CDMTrigger
    Resolve = function(layer, trigger)
        local key = trigger.Tracker
        if layer.tracker ~= key then
            DropLayer(layer)
            watchers[key] = watchers[key] or {}
            watchers[key][layer] = true
            casts[key] = casts[key] or {}
            expirers[key] = expirers[key] or function() ExpireDue(key) end
            layer.tracker, layer.casts = key, casts[key]
            events:RegisterUnitEvent('UNIT_AURA', 'player', OnAura)
        end
        AuraType.Resolve(layer, AuraTrigger(trigger))
    end,

    ---@param layer CDMLayer
    ---@param trigger CDMTrigger
    ---@return boolean
    IsStale = function(layer, trigger) return AuraType.IsStale(layer, AuraTrigger(trigger)) end,

    ---@param layer CDMLayer
    ---@param style CDMBarStyle
    ---@param trigger CDMTrigger
    Update = function(layer, style, trigger)
        AuraType.Update(layer, style, AuraTrigger(trigger))
        -- A preview shows sample casts, the live bar its own
        CDM:DrawTicks(layer)
    end,

    IsActive = AuraType.IsActive,
}

---@param frame CDMIcon
TriggerTypes.special.Unwatch = function(frame)
    for _, layer in ipairs(frame.layers) do
        DropLayer(layer)
    end
end

TriggerTypes.special.RegisterEvents = function()
    events:RegisterUnitEvent('UNIT_SPELLCAST_SUCCEEDED', 'player', OnCast)
    if next(watchers) then
        events:RegisterUnitEvent('UNIT_AURA', 'player', OnAura)
    end
end

TriggerTypes.special.UnregisterEvents = function()
    events:UnregisterAllUnitEvents()
end

-- Conditions --

-- The aura's own, as it draws the bar, Is Missing painting its placeholder
CDM.ConditionChecks.special = CDM.ConditionChecks.aura
