---@class NorskenAuras
local NRSKNUI = _G.NorskenAuras
---@class CDMModule
local CDM = NRSKNUI:GetModule('CDM')

local format = string.format
local CopyTable = CopyTable
local ipairs = ipairs
local pairs = pairs
local next = next

-- The trigger types whose Custom spell list takes a sound per spell
local LISTS_SOUNDS = { aura = true, auraoverlay = true }

local sounds = NRSKNUI:NewAuraSounds()
local events = NRSKNUI:EmbedEvents({})

---@class CDMSoundPair
---@field spellID number
---@field unit string
---@field users table<string, true> the displays listing the spell on the unit

-- Keyed 'spellID:unit', as the registry keys them
local pairsByKey = {} ---@type table<string, CDMSoundPair>
local displayKeys = {} ---@type table<string, string[]>

---Whether a trigger lists spells that can each take a sound
---@param trigger CDMTrigger
---@return boolean
function CDM.ListsSounds(trigger)
    return LISTS_SOUNDS[trigger.Type] == true and trigger.Source == 'custom' and trigger.SpellIDs ~= nil
end

---@param spellID number
---@param unit string
---@return string
local function PairKey(spellID, unit)
    return format('%d:%s', spellID, unit)
end

-- Listings --

-- A sound goes with the last listing of its spell, so listing it again starts fresh
---@param keys string[]
local function DropUnlisted(keys)
    local saved = CDM.db.AuraSounds
    for _, key in ipairs(keys) do
        local pair = pairsByKey[key]
        if pair and not next(pair.users) then
            pairsByKey[key] = nil
            sounds:Remove(key)
            local units = saved[pair.spellID]
            if units then
                units[pair.unit] = nil
                if not next(units) then
                    saved[pair.spellID] = nil
                end
            end
        end
    end
end

---@param id string
---@return string[]? keys what it listed until now
local function Uncount(id)
    local keys = displayKeys[id]
    displayKeys[id] = nil
    if not keys then return nil end

    for _, key in ipairs(keys) do
        pairsByKey[key].users[id] = nil
    end
    return keys
end

---Count what a display lists again after a full build, dropping sounds it alone listed
---@param id string
---@param display CDMDisplay
function CDM:CountSoundUsers(id, display)
    local old = Uncount(id)
    local keys = {}
    for _, trigger in ipairs(display.Triggers) do
        if CDM.ListsSounds(trigger) then
            local unit = trigger.Unit
            for _, spellID in ipairs(trigger.SpellIDs) do
                local key = PairKey(spellID, unit)
                local pair = pairsByKey[key]
                if not pair then
                    pair = { spellID = spellID, unit = unit, users = {} }
                    pairsByKey[key] = pair
                end
                pair.users[id] = true
                keys[#keys + 1] = key
            end
        end
    end
    displayKeys[id] = keys[1] and keys or nil

    if old then
        DropUnlisted(old)
    end
end

---A deleted display lists nothing, so sounds it alone listed go
---@param id string
function CDM:ForgetSoundUsers(id)
    local old = Uncount(id)
    if old then
        DropUnlisted(old)
    end
end

---Drop saved sounds no display lists, once every display was counted
function CDM:PruneAuraSounds()
    local saved = self.db.AuraSounds
    for spellID, units in pairs(saved) do
        for unit in pairs(units) do
            if not pairsByKey[PairKey(spellID, unit)] then
                units[unit] = nil
            end
        end
        if not next(units) then
            saved[spellID] = nil
        end
    end
end

---The displays listing a spell on a unit, nil for none
---@param spellID number
---@param unit string
---@return table<string, true>?
function CDM:GetSoundUsers(spellID, unit)
    local pair = pairsByKey[PairKey(spellID, unit)]
    return pair and pair.users
end

-- Saved sounds --

---Nil until something was first set for the spell on that unit
---@param spellID number
---@param unit string
---@return CDMAuraSound?
function CDM:GetAuraSound(spellID, unit)
    local units = self.db.AuraSounds[spellID]
    return units and units[unit]
end

---Whether a spell plays anything on the unit, as a sound set back to None leaves its entry
---@param spellID number
---@param unit string
---@return boolean
function CDM:PlaysAuraSound(spellID, unit)
    local entry = self:GetAuraSound(spellID, unit)
    if not entry then return false end

    for _, event in ipairs(NRSKNUI.AURA_SOUND_EVENTS) do
        if entry[event.key].Sound ~= 'None' then return true end
    end
    return false
end

---Whether any spell a display lists plays a sound, for a group any display inside
---@param id string
---@return boolean
function CDM:DisplayPlaysSounds(id)
    if self:IsGroup(id) then
        for _, leaf in ipairs(self:GetLeaves(id)) do
            if self:DisplayPlaysSounds(leaf) then return true end
        end
        return false
    end

    local display = self:Get(id)
    if not display.Triggers then return false end

    for _, trigger in ipairs(display.Triggers) do
        if CDM.ListsSounds(trigger) then
            for _, spellID in ipairs(trigger.SpellIDs) do
                if self:PlaysAuraSound(spellID, trigger.Unit) then return true end
            end
        end
    end
    return false
end

---@param spellID number
---@param unit string
---@param entry CDMAuraSound
function CDM:SetAuraSound(spellID, unit, entry)
    local saved = self.db.AuraSounds
    local units = saved[spellID]
    if not units then
        units = {}
        saved[spellID] = units
    end
    units[unit] = entry
end

---The saved sounds to change, made from the template the first time
---@param spellID number
---@param unit string
---@return CDMAuraSound
function CDM:EditAuraSound(spellID, unit)
    local entry = self:GetAuraSound(spellID, unit)
    if not entry then
        entry = CopyTable(self.AURA_SOUND_TEMPLATE)
        self:SetAuraSound(spellID, unit, entry)
    end
    return entry
end

-- Registering --

-- Plays while any display listing it is loaded or on standby
---@param pair CDMSoundPair
---@return boolean
local function IsLoaded(pair)
    local loadStates = CDM.loadStates
    for id in pairs(pair.users) do
        if (loadStates[id] or CDM:GetLoadState(id)) ~= 'unloaded' then
            return true
        end
    end
    return false
end

---@param spellID number
---@param unit string
---@param entry CDMAuraSound?
local function Register(spellID, unit, entry)
    local key = PairKey(spellID, unit)
    local pair = pairsByKey[key]
    if entry and pair and IsLoaded(pair) then
        sounds:Set(key, unit, spellID, entry)
    else
        sounds:Remove(key)
    end
end

local function RegisterAll()
    for spellID, units in pairs(CDM.db.AuraSounds) do
        for unit, entry in pairs(units) do
            Register(spellID, unit, entry)
        end
    end
end

---The game takes a changed sound at once
---@param spellID number
---@param unit string
function CDM:ApplyAuraSound(spellID, unit)
    Register(spellID, unit, self:GetAuraSound(spellID, unit))
end

-- Every load pass announces the layout, standby included
function CDM:EnableAuraSounds()
    events:RegisterMessage('NRSKNUI_CDM_LAYOUT_CHANGED', RegisterAll)
end

function CDM:DisableAuraSounds()
    events:UnregisterAllMessages()
    sounds:Clear()
end
