---@class NorskenAuras
local NRSKNUI = _G.NorskenAuras
---@class CDMModule
local CDM = NRSKNUI:GetModule('CDM')
local TriggerTypes = CDM.TriggerTypes
local L = NRSKNUI.Libs.AL

local UnitGroupRolesAssigned = UnitGroupRolesAssigned
local UnitIsFeignDeath = UnitIsFeignDeath
local issecretvalue = issecretvalue
local UnitGUID = UnitGUID
local GetTime = GetTime
local ipairs = ipairs
local pairs = pairs
local next = next

CDM.EVENT_NAMES = {
    enterCombat = L['Enter Combat'],
    leaveCombat = L['Leave Combat'],
    unitDied    = L['Unit Died'],
}

local NAMES = CDM.EVENT_NAMES

local eventLayers = {} ---@type table<CDMLayer, CDMTrigger>

-- What the last change left, so each change can tell its edge
local inCombat = false
local inEncounter = false
local bossFight = false

-- Combat --

-- With Encounter Combat a boss fight counts as combat from its start to its end
---@param trigger CDMTrigger
---@param combat boolean
---@param encounter boolean
---@return boolean
local function InFight(trigger, combat, encounter)
    return combat or (trigger.EncounterCombat == true and encounter)
end

---@param combat boolean
---@param encounter boolean
local function OnCombatChange(combat, encounter)
    -- A pull's combat and encounter start come in either order, so either makes it a boss fight
    if combat and not inCombat then
        bossFight = encounter
    end
    if encounter and not inEncounter then
        bossFight = true
    end

    for layer, trigger in pairs(eventLayers) do
        local event = trigger.Event
        local was, is = InFight(trigger, inCombat, inEncounter), InFight(trigger, combat, encounter)
        if (event == 'enterCombat' and is and not was) or (event == 'leaveCombat' and was and not is) then
            layer.state.bossFight = bossFight
            CDM.StartCountdown(layer)
        elseif event ~= 'unitDied' and was ~= is and trigger.EndOnOpposite then
            CDM.StopCountdown(layer)
        elseif event == 'enterCombat' and bossFight and not layer.state.bossFight and layer.timerTicker then
            -- The encounter started just after the combat this text is showing for
            layer.state.bossFight = true
            CDM:UpdateLayer(layer)
        end
    end
    inCombat, inEncounter = combat, encounter
end

-- Deaths --

-- A wipe's deaths come in a burst, so a group trigger fires DeathLimit times a window
---@param layer CDMLayer
---@param trigger CDMTrigger
---@param now number
---@return boolean
local function DeathShows(layer, trigger, now)
    if trigger.Unit ~= 'group' then return true end

    if not layer.deathWindowStart or now - layer.deathWindowStart > trigger.DeathWindow then
        layer.deathWindowStart, layer.deathCount = now, 0
    end
    if layer.deathCount >= trigger.DeathLimit then return false end

    layer.deathCount = layer.deathCount + 1
    return true
end

---@param guid string
local function OnUnitDied(guid)
    if issecretvalue(guid) then return end

    -- UnitTokenFromGUID never answers a group token, so the group is searched
    local unit
    if guid == NRSKNUI.MyGUID then
        unit = 'player'
    else
        for groupUnit in NRSKNUI:IterateGroupUnits() do
            -- A group member's identity is never secret
            ---@diagnostic disable-next-line: secret-comparison
            if UnitGUID(groupUnit) == guid then
                unit = groupUnit
                break
            end
        end
    end
    -- UNIT_DIED fires for feign death too
    if not unit or UnitIsFeignDeath(unit) then return end

    -- A unit without a role counts as damage, so the DPS sound still plays for it
    local role = UnitGroupRolesAssigned(unit)
    -- A group member's identity is never secret
    ---@diagnostic disable-next-line: secret-comparison
    role = (role == 'TANK' or role == 'HEALER') and role or 'DAMAGER'

    local isPlayer = unit == 'player'
    local now = GetTime()
    for layer, trigger in pairs(eventLayers) do
        local follows = trigger.Event == 'unitDied' and (trigger.Unit == 'player') == isPlayer
        if follows and DeathShows(layer, trigger, now) then
            layer.state.unitGUID, layer.state.role = guid, role
            CDM.StartCountdown(layer)
        end
    end
end

-- Events --

local events = NRSKNUI:EmbedEvents({})
local watching = false

local handlers = {
    NRSKNUI_COMBAT_CHANGED = function(combat) OnCombatChange(combat, inEncounter) end,
    NRSKNUI_ENCOUNTER_CHANGED = function(encounter) OnCombatChange(inCombat, encounter) end,
    UNIT_DIED = OnUnitDied,
}

local function OnEvent(event, ...)
    handlers[event](...)
end

-- UNIT_DIED fires for every mob in a raid, so only a death trigger listens to it
local function WatchEvents()
    if not next(eventLayers) then
        events:UnregisterAllEvents()
        events:UnregisterAllMessages()
        watching = false
        return
    end

    -- A reload mid-fight misses the start events
    if not watching then
        watching = true
        inCombat, inEncounter = NRSKNUI:InCombat(), NRSKNUI:InEncounter()
        bossFight = inEncounter
        events:RegisterMessage('NRSKNUI_COMBAT_CHANGED', OnEvent)
        events:RegisterMessage('NRSKNUI_ENCOUNTER_CHANGED', OnEvent)
    end

    local deaths = false
    for _, trigger in pairs(eventLayers) do
        if trigger.Event == 'unitDied' then
            deaths = true
            break
        end
    end
    if deaths then
        events:RegisterEvent('UNIT_DIED', OnEvent)
    else
        events:UnregisterEvent('UNIT_DIED')
    end
end

-- Trigger --

-- Active for Duration after its event, %unitName the unit that died
TriggerTypes.event = {
    PlainNames = true,

    IsKnown = function() return true end,

    ---@param trigger CDMTrigger
    Conform = function(trigger)
        if not CDM.IsChoice(CDM.EVENTS, trigger.Event) then
            trigger.Event = nil
        end
        if not CDM.IsChoice(CDM.EVENT_UNITS, trigger.Unit) then
            trigger.Unit = nil
        end
    end,

    ---@param layer CDMLayer
    ---@param trigger CDMTrigger
    Resolve = function(layer, trigger)
        layer.spellID, layer.baseSpellID = nil, nil
        layer.timerLength = trigger.Duration
        eventLayers[layer] = trigger
        WatchEvents()
        CDM:SetIconTexture(layer, nil)
    end,

    ---@param layer CDMLayer
    ---@param _ NorskenCore.IconStyle|CDMBarStyle
    ---@param trigger CDMTrigger
    Update = function(layer, _, trigger)
        -- Styling happens before the window opens, so the player stands in here while previewing
        local unitGUID = layer.state.unitGUID or (CDM.IsPreviewingLayer(layer) and NRSKNUI.MyGUID or nil)
        CDM:SetLayerName(layer, NAMES[trigger.Event], unitGUID)
        CDM.UpdateCountdown(layer)
    end,

    IsActive = CDM.IsCountdownActive,

    ---@param frame CDMIcon
    -- Every re-resolve unwatches first, so a showing death text keeps its unit and role
    Unwatch = function(frame)
        local removed = false
        for _, layer in ipairs(frame.layers) do
            if eventLayers[layer] then
                eventLayers[layer] = nil
                removed = true
            end
        end

        if removed then
            WatchEvents()
        end
    end,

    ---@param trigger CDMTrigger
    ---@return string? name
    Name = function(trigger) return NAMES[trigger.Event] end,
}

-- Conditions --

-- Active and Remaining Time read the countdown as a Cast Timer's do
CDM.ConditionChecks.event = {
    active = CDM.ConditionChecks.timer.active,
    remaining = CDM.ConditionChecks.timer.remaining,
    unitRole = { type = 'select', options = 'role', match = function(role, layer) return layer.state.role == role end },
    bossFight = { type = 'bool', get = function(layer) return layer.state.bossFight == true end },
}
