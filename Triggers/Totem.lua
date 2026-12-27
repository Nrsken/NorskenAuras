---@class NorskenAuras
local NRSKNUI = _G.NorskenAuras
---@class CDMModule
local CDM = NRSKNUI:GetModule('CDM')
local PREVIEW_LENGTH = CDM.PREVIEW_LENGTH
local TriggerTypes = CDM.TriggerTypes
local Spell = TriggerTypes.spell

local GetNumTotemSlots = GetNumTotemSlots
local GetTotemDuration = GetTotemDuration
local issecretvalue = issecretvalue
local GetTotemInfo = GetTotemInfo
local CreateFrame = CreateFrame
local UIParent = UIParent
local wipe = table.wipe
local ipairs = ipairs
local select = select
local pairs = pairs

local CreateDuration = C_DurationUtil.CreateDuration

CDM.TOTEM_DESTROY_BUTTON = 'NA_DestroyTotem'
CDM.TOTEM_SLOT_COUNT = 8

---@class CDMTotemSlot
---@field spellID number? nil while neither a cast nor the game says which totem it is
---@field order number the higher one was placed later

local slots = {} ---@type table<number, CDMTotemSlot>
local placed = 0
local tracking = false
local totemLayers = {} ---@type table<CDMLayer, true>
local zeroDuration = CreateDuration()

-- Slots --

---@param layer CDMLayer
---@param spellID number?
---@return boolean
local function IsLayerSpell(layer, spellID)
    return spellID ~= nil and (layer.spellID == spellID or layer.baseSpellID == spellID)
end

---@param spellID number?
local function UpdateSpellLayers(spellID)
    for layer in pairs(totemLayers) do
        if IsLayerSpell(layer, spellID) then
            CDM:UpdateLayer(layer)
        end
    end
end

-- Which totem a slot holds is secret in combat, whether it holds one never is
-- So the slot our cast just filled is that spell's
---@param castSpellID number?
local function ReadSlots(castSpellID)
    for slot = 1, GetNumTotemSlots() do
        local info = slots[slot]
        if not GetTotemDuration(slot) then
            if info then
                slots[slot] = nil
                UpdateSpellLayers(info.spellID)
            end
        elseif not (info and info.spellID) then
            if not info then
                placed = placed + 1
                info = { spellID = castSpellID, order = placed }
                slots[slot] = info
            end
            if not info.spellID then
                local spellID = select(7, GetTotemInfo(slot))
                info.spellID = not issecretvalue(spellID) and spellID or nil
            end
            UpdateSpellLayers(info.spellID)
        end
    end
end

-- The slot of the layer's newest totem
---@param layer CDMLayer
---@return number? slot
local function FindSlot(layer)
    local newest
    for slot, info in pairs(slots) do
        if IsLayerSpell(layer, info.spellID) and (not newest or info.order > slots[newest].order) then
            newest = slot
        end
    end
    return newest
end

-- Destroy buttons --

local destroyButtonsMade = false

-- Only a secure button may dismiss a totem, so the macro clicks one per slot
local function CreateDestroyButtons()
    if destroyButtonsMade then return end

    destroyButtonsMade = true
    for slot = 1, CDM.TOTEM_SLOT_COUNT do
        local button = CreateFrame('Button', CDM.TOTEM_DESTROY_BUTTON .. slot, UIParent, 'SecureActionButtonTemplate')
        button:SetAttribute('type', 'destroytotem')
        button:SetAttribute('totem-slot', slot)
        -- A macro's click comes as a release, which these two make act at any key press setting
        button:SetAttribute('typerelease', 'destroytotem')
        button:SetAttribute('pressAndHoldAction', true)
        button:RegisterForClicks('AnyUp', 'AnyDown')
    end
end

-- Events --

local events = NRSKNUI:EmbedEvents({})

---@param spellID number
local function OnCast(_, _, _, spellID)
    if not issecretvalue(spellID) then
        ReadSlots(spellID)
    end
end

---@param slot number
local function OnTotemUpdate(_, slot)
    local before = slots[slot]
    ReadSlots()
    -- The same totem placed again only brings a new timer
    if before and slots[slot] == before then
        UpdateSpellLayers(before.spellID)
    end
end

-- A loading screen or a restriction ending can show which totem an unmatched slot holds
local function OnReadable()
    ReadSlots()
end

-- Never stops with the displays, as one loading in combat can't ask what is up
local function StartTracking()
    if tracking then return end

    tracking = true
    events:RegisterUnitEvent('UNIT_SPELLCAST_SUCCEEDED', 'player', OnCast)
    events:RegisterEvent('PLAYER_TOTEM_UPDATE', OnTotemUpdate)
    events:RegisterEvent('PLAYER_ENTERING_WORLD', OnReadable)
    events:RegisterEvent('ADDON_RESTRICTION_STATE_CHANGED', OnReadable)
    ReadSlots()
    NRSKNUI:RunWhenSafe(CreateDestroyButtons)
end

-- Trigger --

---@param layer CDMLayer
---@return boolean
local function IsUp(layer)
    return CDM.IsPreviewingLayer(layer) or FindSlot(layer) ~= nil
end

-- Active while a totem the spell placed is up
TriggerTypes.totem = {
    PlainNames = true,

    IsKnown = Spell.IsKnown,

    ---@param layer CDMLayer
    ---@param trigger CDMTrigger
    Resolve = function(layer, trigger)
        CDM.FollowSpell(layer, trigger)
        StartTracking()
        totemLayers[layer] = true
    end,

    IsStale = Spell.IsStale,

    ---@param layer CDMLayer
    Update = function(layer)
        local slot = FindSlot(layer)
        local duration = slot and GetTotemDuration(slot)
        if not duration and CDM.IsPreviewingLayer(layer) then
            duration = CDM.PreviewDuration(layer, PREVIEW_LENGTH)
        end

        CDM:SetLayerTimer(layer, duration)
        -- Texts keep counting their last duration, so a gone totem hands them a zero one
        layer.duration = duration or zeroDuration
        CDM:UpdateTexts(layer)
    end,

    ---@param layer CDMLayer
    ---@param trigger CDMTrigger
    ---@return boolean
    IsActive = function(layer, trigger)
        return IsUp(layer) or (trigger.Placeholder == true and layer.spellID ~= nil)
    end,

    IsStandby = Spell.IsStandby,

    ---@param frame CDMIcon
    Unwatch = function(frame)
        for _, layer in ipairs(frame.layers) do
            totemLayers[layer] = nil
        end
    end,

    UnregisterEvents = function()
        events:UnregisterAllEvents()
        events:UnregisterAllUnitEvents()
        wipe(slots)
        tracking = false
    end,

    Warnings = Spell.Warnings,
}

-- Conditions --

-- Active is the totem being up, so Active off is the look of a placeholder without one
CDM.ConditionChecks.totem = {
    active = { type = 'bool', get = IsUp },
    overridden = CDM.ConditionChecks.spell.overridden,
    remaining = CDM.ConditionChecks.spell.remaining,
}
