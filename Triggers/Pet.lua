---@class NorskenAuras
local NRSKNUI = _G.NorskenAuras
---@class CDMModule
local CDM = NRSKNUI:GetModule('CDM')
local TriggerTypes = CDM.TriggerTypes
local L = NRSKNUI.Libs.AL

local UnitIsDeadOrGhost = UnitIsDeadOrGhost
local GetPetActionInfo = GetPetActionInfo
local CreateFrame = CreateFrame
local UnitExists = UnitExists
local pairs = pairs
local next = next
local _G = _G

local GetSpecializationInfo = C_SpecializationInfo.GetSpecializationInfo
local GetSpecialization = C_SpecializationInfo.GetSpecialization
local After = C_Timer.After

local NUM_PET_ACTION_SLOTS = NUM_PET_ACTION_SLOTS
local PET_MODE_DEFENSIVE = PET_MODE_DEFENSIVE
local PET_MODE_PASSIVE = PET_MODE_PASSIVE
local PET_MODE_ASSIST = PET_MODE_ASSIST

CDM.PET_STATE_NAMES = {
    dead      = L['Dead'],
    passive   = PET_MODE_PASSIVE,
    defensive = PET_MODE_DEFENSIVE,
    assist    = PET_MODE_ASSIST,
}

local NAMES = CDM.PET_STATE_NAMES
local REVIVES_PET = NRSKNUI.MyClass == 'HUNTER' -- Only Hunter pets are revived and have a spec, other classes summon a new pet
local petLayers = {} ---@type table<CDMLayer, true>
local alive = false
local died = false
local mode ---@type string?
local modeIcon ---@type string?
local petSpec = 0

-- Pet States --

-- The pet bar has two defensive modes, one choice covers both
local MODE_TOKENS = {
    PET_MODE_PASSIVE = 'passive',
    PET_MODE_DEFENSIVE = 'defensive',
    PET_MODE_DEFENSIVEASSIST = 'defensive',
    PET_MODE_ASSIST = 'assist',
}

-- A pet that died stays dead until a live one shows, so a despawned demon isn't Missing
---@return boolean changed
local function ReadPet()
    local exists = UnitExists('pet')
    local nowAlive = exists and not UnitIsDeadOrGhost('pet')
    local nowDied = died
    if nowAlive then
        nowDied = false
        -- A demon corpse left as the player dies mustn't undo the death clearing it
    elseif exists and (REVIVES_PET or not UnitIsDeadOrGhost('player')) then
        nowDied = true
    end

    local nowMode, nowIcon = nil, nil
    if nowAlive then
        for slot = 1, NUM_PET_ACTION_SLOTS do
            local name, texture, isToken, isActive = GetPetActionInfo(slot)
            if isToken and isActive and MODE_TOKENS[name] then
                nowMode, nowIcon = MODE_TOKENS[name], _G[texture]
                break
            end
        end
    end

    -- Kept while a dead pet is gone, so Dead with a spec stays on
    local nowSpec = nowDied and petSpec or 0
    if exists and REVIVES_PET then
        local index = GetSpecialization(false, true)
        if index then
            nowSpec = GetSpecializationInfo(index, false, true)
        end
    end
    if nowAlive == alive and nowDied == died and nowMode == mode and nowIcon == modeIcon and nowSpec == petSpec then
        return false
    end

    alive, died, mode, modeIcon, petSpec = nowAlive, nowDied, nowMode, nowIcon, nowSpec
    return true
end

-- Events --

local readFrame ---@type Frame?
local PET_TYPES = { pet = true }
local events = NRSKNUI:EmbedEvents({})

local function OnRead()
    if ReadPet() then
        CDM:UpdateAllTriggers(PET_TYPES)
    end
end

local function ScheduleRead()
    readFrame:NCScheduleUpdate()
end

---@param event string
local function OnPetEvent(event)
    -- A summon fires UNIT_PET several times before the pet bar is filled
    if event == 'UNIT_PET' then
        After(0.2, ScheduleRead)
    elseif event == 'PLAYER_DEAD' and died and not REVIVES_PET then
        died = false
        CDM:UpdateAllTriggers(PET_TYPES)
    else
        ScheduleRead()
    end
end

local function StartWatching()
    if not readFrame then
        readFrame = CreateFrame('Frame')
        readFrame:NCSetScheduledUpdate(OnRead)
    end

    events:RegisterUnitEvent('UNIT_PET', 'player', OnPetEvent)
    events:RegisterEvent('PET_BAR_UPDATE', OnPetEvent)
    events:RegisterEvent('PET_SPECIALIZATION_CHANGED', OnPetEvent)
    events:RegisterEvent('UNIT_DIED', OnPetEvent)
    events:RegisterEvent('PLAYER_DEAD', OnPetEvent)
    events:RegisterEvent('PLAYER_ENTERING_WORLD', OnPetEvent)
    ReadPet()
end

-- Nothing clears a death unwatched, so the next watch reads it fresh
local function StopWatching()
    events:UnregisterAllUnitEvents()
    events:UnregisterAllEvents()
    died = false
end

-- Trigger --

-- Active while the pet is in its State, %n the state it's in
TriggerTypes.pet = {
    PlainNames = true,

    IsKnown = function() return true end,

    ---@param trigger CDMTrigger
    Conform = function(trigger)
        if not CDM.IsChoice(CDM.PET_STATES, trigger.State) then
            trigger.State = nil
        end
        if not CDM.IsChoice(CDM.PET_SPECS, trigger.PetSpec) then
            trigger.PetSpec = nil
        end
    end,

    ---@param layer CDMLayer
    Resolve = function(layer)
        layer.spellID, layer.baseSpellID = nil, nil
        if not next(petLayers) then
            StartWatching()
        end
        petLayers[layer] = true
    end,

    ---@param layer CDMLayer
    Update = function(layer)
        CDM:SetIconTexture(layer, modeIcon)
        CDM:SetLayerName(layer, died and NAMES.dead or mode and NAMES[mode] or '')
        CDM:SetLayerValue(layer, 1, 1)
        CDM:UpdateTexts(layer)
    end,

    ---@param layer CDMLayer
    ---@param trigger CDMTrigger
    ---@return boolean
    IsActive = function(layer, trigger)
        if CDM.IsPreviewingLayer(layer) then return true end
        if trigger.PetSpec ~= 0 and trigger.PetSpec ~= petSpec then return false end
        if trigger.State == 'dead' then
            if trigger.Inverse then
                return alive
            end
            return died
        end
        return alive and (mode == trigger.State) ~= trigger.Inverse
    end,

    ---@param id string
    Unwatch = function(id)
        local watching = next(petLayers) ~= nil
        for layer in pairs(petLayers) do
            if layer.owner.id == id then
                petLayers[layer] = nil
            end
        end

        if watching and not next(petLayers) then
            StopWatching()
        end
    end,

    ---@param trigger CDMTrigger
    ---@return string? name
    Name = function(trigger) return NAMES[trigger.State] end,
}

-- Conditions --

CDM.ConditionChecks.pet = {
    active = { type = 'bool', get = TriggerTypes.pet.IsActive },
    petDead = { type = 'bool', get = function() return died end },
    petMode = { type = 'select', options = 'petMode', match = function(value) return mode == value end },
    petSpec = { type = 'select', options = 'petSpec', match = function(specID) return petSpec == specID end },
}
