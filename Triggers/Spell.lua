---@class NorskenAuras
local NRSKNUI = _G.NorskenAuras
---@class CDMModule
local CDM = NRSKNUI:GetModule('CDM')
local TriggerTypes = CDM.TriggerTypes
local IsPreviewing = CDM.IsPreviewingLayer
local PreviewDuration = CDM.PreviewDuration
local PREVIEW_LENGTH = CDM.PREVIEW_LENGTH
local GCD_SPELL = NRSKNUI.GCD_SPELL
local L = NRSKNUI.Libs.AL

local CooldownViewerSettings = CooldownViewerSettings
local hooksecurefunc = hooksecurefunc
local issecretvalue = issecretvalue
local CreateFrame = CreateFrame
local format = string.format
local GetTime = GetTime
local ipairs = ipairs
local select = select
local pairs = pairs
local type = type
local _G = _G

local IsSpellOverlayed = C_SpellActivationOverlay.IsSpellOverlayed
local GetSpellCooldownDuration = C_Spell.GetSpellCooldownDuration
local GetSpellChargeDuration = C_Spell.GetSpellChargeDuration
local EnableSpellRangeCheck = C_Spell.EnableSpellRangeCheck
local FindBaseSpellByID = C_SpellBook.FindBaseSpellByID
local CreateDuration = C_DurationUtil.CreateDuration
local GetOverrideSpell = C_Spell.GetOverrideSpell
local GetSpellCooldown = C_Spell.GetSpellCooldown
local GetSpellCharges = C_Spell.GetSpellCharges
local GetSpellTexture = C_Spell.GetSpellTexture
local IsSpellInRange = C_Spell.IsSpellInRange
local IsSpellKnown = C_SpellBook.IsSpellKnown
local IsSpellUsable = C_Spell.IsSpellUsable

local GLOBAL_RECOVERY_CATEGORY = Constants.SpellCooldownConsts.GLOBAL_RECOVERY_CATEGORY
local PET_SPELLS = Enum.SpellBookSpellBank.Pet
local VisibleHidden = Enum.CooldownViewerVisibleSetting.Hidden
local Essential = Enum.CooldownViewerCategory.Essential
local RealTime = Enum.DurationTimeModifier.RealTime
local Utility = Enum.CooldownViewerCategory.Utility

local inCooldownEvent = false
local gcdEnds = 0               -- Steps each time a GCD ends
local gcdPassTime
local gcdStart = 0              -- The running GCD's start, which a press's every event shares
local gcdWaitEnd = 0            -- When the GCD the rechecked layers wait on ends
local changedSpell, changedBase -- The spell the running SPELL_UPDATE_COOLDOWN names
local gcdAtEvent = false
local namedAt = {} ---@type table<number, number> spellID -> when a SPELL_UPDATE_COOLDOWN last named it
local castAt = {} ---@type table<number, number> spellID -> when the player last cast it
local lockouts = {} ---@type table<CDMLayer, true> layers another spell's cast locked out
local recheck = {} ---@type table<CDMLayer, true> layers read mid-GCD outside the cooldown event
local rangeState = {} ---@type table<number, boolean> spellID -> in range, for spells a condition range-checks

-- GCD --

-- No event fires when the GCD ends, so the layers last read on a guess are read again then
-- Its end is known from the GCD spell's own numbers, even with the next GCD queued
local gcdEndFrame ---@type Frame

---@param frame Frame
local function OnGCDEnd(frame)
    if GetTime() < gcdWaitEnd then
        return frame:NCScheduleUpdate()
    end

    gcdEnds = gcdEnds + 1
    for layer in pairs(recheck) do
        recheck[layer] = nil
        CDM:UpdateLayer(layer)
    end
end

local function WaitForGCDEnd()
    local gcd = GetSpellCooldown(GCD_SPELL)
    ---@diagnostic disable-next-line: secret-arithmetic
    gcdWaitEnd = gcd.startTime + gcd.duration
    gcdEndFrame:NCScheduleUpdate()
end

-- Blizzard's charge verdict --

-- Blizzard's viewer reads the secret currentCharges and leaves a plain wasSetFromCharges
-- Shadow Dance needs it, in its buff a charge left and none read alike (CooldownViewer.lua)
local CHARGE_VIEWERS = { 'EssentialCooldownViewer', 'UtilityCooldownViewer' }
local VIEWER_OF = { [Essential] = CHARGE_VIEWERS[1], [Utility] = CHARGE_VIEWERS[2] }
local hookedItems = {} ---@type table<CDMChargeItem, true>
local chargeLayers = {} ---@type table<CDMLayer, true> layers reading a viewer item's verdict

---@param item CDMChargeItem
local function OnItemCached(item)
    for layer in pairs(chargeLayers) do
        if layer.chargeItem == item and item.wasSetFromCharges ~= layer.fromCharges then
            CDM:UpdateLayer(layer)
        end
    end
end

---@param layer CDMLayer
---@return number?
local function ChargeCooldownID(layer)
    return CDM.Catalogue:FindBySpell(layer.baseSpellID, 'cooldown') or CDM.Catalogue:FindBySpell(layer.spellID, 'cooldown')
end

-- Blizzard's viewer icon for this layer's spell, nil when its Cooldown Manager has none
---@param layer CDMLayer
---@return CDMChargeItem? item
local function ChargeItem(layer)
    local cooldownID = ChargeCooldownID(layer)
    local item = layer.chargeItem
    -- A pooled frame can be handed to another entry, so the cached one is checked first
    if item and cooldownID and item.cooldownID == cooldownID then
        return item
    end

    item = cooldownID and CDM:FindViewerItem(CHARGE_VIEWERS, cooldownID)
    if item and not hookedItems[item] then
        hookedItems[item] = true
        hooksecurefunc(item, 'CacheCooldownValues', OnItemCached)
    end
    layer.chargeItem = item
    return item
end

-- Blizzard's word on a charge being left, nil when it has none to give
---@param layer CDMLayer
---@return boolean?
local function ChargesLeft(layer)
    chargeLayers[layer] = true
    local item = ChargeItem(layer)
    local fromCharges = item and item.wasSetFromCharges
    layer.fromCharges = fromCharges
    if type(fromCharges) ~= 'boolean' or issecretvalue(fromCharges) then return nil end

    return fromCharges
end

-- The viewer whose layout category shows the spell, as one spell can have several entries
---@param layer CDMLayer
---@param cooldownInfoByID table<number, CooldownViewerCooldown>
---@return string? viewer nil when every entry is hidden
local function LayoutViewer(layer, cooldownInfoByID)
    for _, info in pairs(cooldownInfoByID) do
        local spellID = info.spellID
        local viewer = VIEWER_OF[info.category]
        if viewer and (spellID == layer.baseSpellID or spellID == layer.spellID or info.overrideSpellID == layer.spellID) then
            return viewer
        end
    end
end

---Loaded charge spells Blizzard gives no verdict for, read off the built layout
---as the icons can come later and a rebuild from our code taints
---@return table<number, number> untracked cooldownID to spellID, its entries all hidden
---@return table<string, table<number, true>> hiddenViewers viewers set Hidden, to their spells
function CDM:GetChargeTrackingGaps()
    local untracked = {} ---@type table<number, number>
    local hiddenViewers = {} ---@type table<string, table<number, true>>
    local cooldownInfoByID = CooldownViewerSettings:GetDataProvider():GetDisplayData().cooldownInfoByID
    for layer in pairs(chargeLayers) do
        local spellID = layer.spellID
        local cooldownID = ChargeCooldownID(layer)
        if spellID and cooldownID and self:GetLoadState(layer.owner.id) == 'loaded' then
            local viewer = LayoutViewer(layer, cooldownInfoByID)
            if not viewer then
                untracked[cooldownID] = spellID
            elseif _G[viewer].visibleSetting == VisibleHidden then
                -- A hidden viewer never builds its icons
                hiddenViewers[viewer] = hiddenViewers[viewer] or {}
                hiddenViewers[viewer][spellID] = true
            end
        end
    end
    return untracked, hiddenViewers
end

-- A zero duration, as texts keep counting the last one they were given
---@param layer CDMLayer
---@return LuaDurationObject
local function ReadyDuration(layer)
    if not layer.readyDuration then
        layer.readyDuration = CreateDuration()
        layer.readyDuration:SetTimeFromStart(0, 0)
    end
    return layer.readyDuration
end

---@param layer CDMLayer
local function WatchRange(layer)
    local spellID = layer.spellID
    if not spellID or rangeState[spellID] ~= nil or not CDM:ConditionsUse(layer.owner.display, layer.index, 'inRange') then return end
    EnableSpellRangeCheck(spellID, true)
    rangeState[spellID] = IsSpellInRange(spellID) ~= false
end

---@param charges SpellChargeInfo?
---@return boolean
local function HasCharges(charges)
    return charges ~= nil and charges.maxCharges > 1
end

---A charge spell the Cooldown Manager has no entry for, so Blizzard never says if one is left
---@param spellID number
---@return boolean
function CDM:LacksChargeVerdict(spellID)
    return HasCharges(GetSpellCharges(spellID)) and not self.Catalogue:FindBySpell(spellID, 'cooldown')
end

-- Trigger --

---Whether the player or their pet has the spell now, in combat too
---@param spellID number
---@return boolean
function CDM:KnowsSpell(spellID)
    if IsSpellKnown(spellID) or IsSpellKnown(GetOverrideSpell(spellID)) or IsSpellKnown(spellID, PET_SPELLS) then return true end

    -- Glacial Spike never reads known, it only has a base while it replaces Frostbolt
    local base = FindBaseSpellByID(spellID)
    return base ~= nil and base ~= spellID and GetOverrideSpell(base) == spellID and IsSpellKnown(base)
end

---@param trigger CDMTrigger
---@return number? spellID nil for none or one this character doesn't know
---@return number? texture
---@return boolean? overridden
local function ReadSpell(trigger)
    local base = trigger.SpellID
    if not base then return nil end

    -- A spell this character doesn't know never reads, the game reports a shared category's
    -- cooldown on every spell in it
    if not CDM:KnowsSpell(base) then
        return nil, (GetSpellTexture(base))
    end

    -- Read even when the icon ignores the override, so an Overridden condition can follow it
    local override = GetOverrideSpell(base)
    local overridden = override ~= base
    if trigger.IgnoreOverride then
        return base, select(2, GetSpellTexture(base)), overridden
    end
    return override, (GetSpellTexture(override)), overridden
end

-- Point a layer at its trigger's spell as the game has it now
---@param layer CDMLayer
---@param trigger CDMTrigger
local function FollowSpell(layer, trigger)
    local base = trigger.SpellID
    local spellID, texture, overridden = ReadSpell(trigger)
    layer.baseSpellID, layer.spellID, layer.overridden = base, spellID, overridden
    CDM:SetIconTexture(layer, texture)

    -- ResolveOverrides finds the displays to re-resolve through the spell index
    CDM:WatchSpell(base, layer.owner.id)
    -- The swap back only names the spell this one replaces
    local replaced = base and FindBaseSpellByID(base)
    layer.replacedSpellID = replaced ~= base and replaced or nil
    CDM:WatchSpell(layer.replacedSpellID, layer.owner.id)
end

-- An empty trigger still previews, so a new display shows while it's set up
---@param layer CDMLayer
local function UpdateWithoutSpell(layer)
    if IsPreviewing(layer) then
        layer.state.onCooldown = true
        layer.count = 1
        layer.duration = PreviewDuration(layer, PREVIEW_LENGTH)
        CDM:SetLayerTimer(layer, layer.duration)
        CDM:UpdateTexts(layer)
    elseif layer.previewEnd then
        -- Nothing reads a missing spell, so the preview's cooldown would outlive the options
        layer.previewEnd = nil
        layer.state = {}
        layer.count, layer.duration = nil, nil
        CDM:SetLayerTimer(layer, nil)
        CDM:UpdateTexts(layer)
    end
end

---@param layer CDMLayer
---@param cooldown SpellCooldownInfo?
---@param active boolean
---@return boolean active
---@return boolean gcdRunning
local function SettleGCD(layer, cooldown, active)
    local state = layer.state
    local spellID = layer.spellID
    local gcdRunning = false
    if inCooldownEvent then
        local onGCD = active and cooldown.isOnGCD == true
        -- A GCD outlasting a short cooldown (Berserk Thrash) reads on GCD, so the real one is held
        -- An event naming the spell (Sharp Reflexes) or none (Devour on Cull) makes that copy stale
        local changed = changedSpell == nil or spellID == changedSpell or layer.baseSpellID == changedSpell or spellID == changedBase
        if changed then
            layer.realCooldown = nil
        end
        -- Charge spells aren't held, a reset no event names reads exactly like this
        -- So they count as ready once the GCD outlasts the recharge
        if not onGCD or changed or state.hasCharges then
            layer.heldGCD = nil
        elseif not layer.heldGCD and layer.realCooldown then
            layer.heldGCD = gcdEnds
        end
        state.onGCD = onGCD
        layer.readInGCD = gcdAtEvent
        if layer.heldGCD then
            recheck[layer] = true
            WaitForGCDEnd()
        else
            recheck[layer] = nil
        end
    else
        gcdRunning = GetSpellCooldown(GCD_SPELL).isActive
        if gcdRunning then
            if active and not state.onCooldown and not layer.readInGCD then
                -- A GCD its cooldown event hasn't reached yet, SPELL_UPDATE_CHARGES fires first
                state.onGCD = true
            end
            recheck[layer] = true
            WaitForGCDEnd()
        else
            -- The API can still read active the frame its swipe ends
            -- Blizzard's viewer trusts its end time there (IsExpired)
            if layer.timerDone then
                active = false
            end
            state.onGCD, layer.readInGCD = false, false
        end
    end
    -- The real cooldown was shorter than that GCD, so it's over too
    if layer.heldGCD ~= gcdEnds then
        layer.heldGCD = nil
    end
    return active, gcdRunning
end

---@param layer CDMLayer
---@param cooldown SpellCooldownInfo?
---@param active boolean
---@return boolean
local function IsLockout(layer, cooldown, active)
    local state = layer.state
    if not state.hasCharges then
        local ready = not active or state.onGCD
        local wasReady = layer.wasReady
        layer.wasReady = ready
        if not active then
            layer.readyAt = GetTime()
        end
        local readyAt = layer.readyAt
        if ready or not readyAt then
            lockouts[layer] = nil
            return false
        end

        -- Only judged where it starts, Felblade's own cooldown reads like a lockout later on
        if not wasReady and not lockouts[layer] then return false end
        local cast = castAt[layer.spellID]
        local baseCast = castAt[layer.baseSpellID]
        local uncast = not (cast and cast >= readyAt) and not (baseCast and baseCast >= readyAt)
        local category = cooldown.activeCategory
        local secret = issecretvalue(category)
        local locked
        if lockouts[layer] then
            locked = uncast and (secret or category == nil)
        else
            -- Another spell's cast (Glide on Vengeful Retreat) leaves no category and isOnGCD nil
            locked = uncast and not secret and category == nil and cooldown.isOnGCD == nil
        end
        lockouts[layer] = locked or nil
        return locked
    end

    -- Without Blizzard's verdict Roll with charges left reads no category
    -- With the category secret a lockout leaves isOnGCD nil, out of charges reads false
    local category = active and cooldown.activeCategory
    local chargesLeft = ChargesLeft(layer)
    if not state.recharging then
        -- Every charge is up, so anything running is a lockout (Glide on Fel Rush)
        return true
    elseif chargesLeft ~= nil then
        -- Blizzard's verdict, only given while recharging, so false there means none left
        return chargesLeft
    elseif issecretvalue(category) then
        return cooldown.isOnGCD == nil
    end
    return active and category == nil
end

-- Texts never count down the GCD, the swipe only shows it when the style asks
---@param layer CDMLayer
---@param style NorskenCore.IconStyle|CDMBarStyle
---@param spellID number
---@param held boolean
---@param lockout boolean
---@param active boolean
---@param gcdRunning boolean
---@return LuaDurationObject? duration
---@return LuaDurationObject? swipe
local function ReadDurations(layer, style, spellID, held, lockout, active, gcdRunning)
    local state = layer.state
    local duration, swipe
    if held then
        duration, swipe = layer.realCooldown, layer.realCooldown
    elseif state.recharging and not state.onCooldown then
        duration = GetSpellChargeDuration(spellID)
        swipe = duration
    elseif lockout or not active then
        duration, swipe = ReadyDuration(layer), nil
    else
        -- Mid-GCD this read can take the GCD for the cooldown, so the event's copy is reused
        local cached = gcdRunning and layer.realCooldown
        duration = cached or GetSpellCooldownDuration(spellID, true)
        swipe = style.ShowGCD and GetSpellCooldownDuration(spellID) or duration
    end

    if not state.onCooldown then
        layer.realCooldown = nil
    elseif not held and duration and duration ~= layer.realCooldown then
        -- A fresh read keeps a moderated cooldown's rate current
        layer.realCooldown = duration:Copy()
    end
    return duration, swipe
end

---@param layer CDMLayer
---@param spellID number
local function ReadUsable(layer, spellID)
    local usable, noPower = IsSpellUsable(spellID)
    layer.state.usable = usable
    -- Unusable for another reason (Roll's lockout, a stun) says nothing about power
    if usable or noPower then
        layer.state.noPower = noPower
    end
end

-- Hide %p on very short cooldowns, a lockout (Felblade after Retreat) looks like one
---@param layer CDMLayer
---@param duration LuaDurationObject
local function FadeShortCooldown(layer, duration)
    local alpha = 1
    if layer.state.onCooldown or layer.state.recharging then
        -- The result is a number or a color by the curve's kind, this one's a float curve
        alpha = duration:EvaluateTotalDuration(NRSKNUI.curves.CountdownAlpha, RealTime) --[[@as number]]
    end
    for i = 1, layer.textCount do
        local text = layer.texts[i]
        if text.kind == 'duration' and not text.source then
            text.fs:SetAlpha(alpha)
        end
    end
end

-- Cooldown, charges, usability, range and proc glow
-- Only SPELL_UPDATE_COOLDOWN tells a GCD from a real cooldown, much of this keeps them apart
TriggerTypes.spell = {
    PlainNames = true,

    -- A custom one stays loaded while unknown, as loading per proc skips its Start and sound
    ---@param trigger CDMTrigger
    ---@return boolean
    IsKnown = function(trigger)
        local base = trigger.SpellID
        return base ~= nil and (trigger.Source == 'custom' or CDM:KnowsSpell(base))
    end,

    Conform = CDM.ConformShowOn,

    ---@param layer CDMLayer
    ---@param trigger CDMTrigger
    Resolve = function(layer, trigger)
        -- Found again on the next update, for whichever spell the layer tracks now
        chargeLayers[layer], layer.chargeItem, layer.fromCharges = nil, nil, nil
        local display = layer.owner.display
        layer.watchUsable = trigger.Type == 'usable' or CDM:ConditionsUse(display, layer.index, 'usable') or CDM:ConditionsUse(display, layer.index, 'noPower')

        local before = layer.spellID
        FollowSpell(layer, trigger)
        local spellID = layer.spellID
        if trigger.SpellID and not spellID then
            layer.realCooldown, layer.heldGCD = nil, nil
            lockouts[layer], layer.wasReady, layer.readyAt = nil, nil, nil
            layer.state = {}
            CDM:SetLayerTimer(layer, nil)
            return
        end

        if spellID ~= before then
            -- The old spell's copy, GCD hold and flag (Rising Sun Kick into Rushing Wind Kick)
            layer.realCooldown, layer.heldGCD = nil, nil
            lockouts[layer], layer.wasReady, layer.readyAt = nil, nil, nil
            local named = namedAt[spellID]
            local gcd = GetSpellCooldown(GCD_SPELL).isActive
            -- Cast this GCD before the swap, Flying Serpent Kick cancelled mid-GCD
            layer.state.onGCD = gcd and not (named and gcdPassTime and named >= gcdPassTime)
            layer.readInGCD = gcd
        end
        CDM:WatchSpell(spellID, layer.owner.id)
        WatchRange(layer)
    end,

    ---@param layer CDMLayer
    ---@param trigger CDMTrigger
    ---@return boolean
    IsStale = function(layer, trigger)
        local spellID, texture, overridden = ReadSpell(trigger)
        return spellID ~= layer.spellID or texture ~= layer.texture or overridden ~= layer.overridden
    end,

    ---@param layer CDMLayer
    ---@param style NorskenCore.IconStyle|CDMBarStyle
    Update = function(layer, style)
        local spellID = layer.spellID
        if not spellID then
            UpdateWithoutSpell(layer)
            return
        end

        local state = layer.state
        local cooldown = GetSpellCooldown(spellID)
        local charges = GetSpellCharges(spellID)
        state.hasCharges = HasCharges(charges)
        state.recharging = state.hasCharges and charges.isActive
        local active, gcdRunning = SettleGCD(layer, cooldown, cooldown ~= nil and cooldown.isActive)
        local held = layer.heldGCD ~= nil
        local lockout = IsLockout(layer, cooldown, active)
        state.onCooldown = held or (active and not state.onGCD and not lockout)

        local duration, swipe = ReadDurations(layer, style, spellID, held, lockout, active, gcdRunning)
        if IsPreviewing(layer) and not state.onCooldown and not state.recharging then
            duration = PreviewDuration(layer, PREVIEW_LENGTH)
            swipe = duration
            -- The preview's fake cooldown shows the on cooldown conditions too
            state.onCooldown = true
        end

        -- Only for a condition that reads it, as RefreshUsable
        if layer.watchUsable then
            ReadUsable(layer, spellID)
        end
        state.proc = IsSpellOverlayed(spellID)
        state.inRange = rangeState[spellID]
        CDM:SetLayerTimer(layer, swipe)
        if not layer.isBar then -- A GCD-only swipe would count the GCD
            layer.Cooldown:SetHideCountdownNumbers(not CDM:ShowsTimerText(layer, style) or not (state.onCooldown or state.recharging))
        end
        layer.duration = duration
        CDM:UpdateTexts(layer)
        if duration then
            FadeShortCooldown(layer, duration)
        end
    end,

    ---@param layer CDMLayer
    ---@param trigger CDMTrigger
    ---@return boolean
    IsActive = function(layer, trigger)
        if IsPreviewing(layer) then return true end
        if not layer.spellID then return false end
        local showOn = trigger.ShowOn
        if showOn == 'always' then return true end
        local busy = layer.state.onCooldown == true or layer.state.recharging == true
        return busy == (showOn == 'cooldown')
    end,

    ---@param layer CDMLayer
    IsStandby = function(layer)
        return layer.spellID ~= nil
    end,

    ---@param frame CDMIcon
    Unwatch = function(frame)
        for _, layer in ipairs(frame.layers) do
            chargeLayers[layer], lockouts[layer] = nil, nil
        end
    end,
}

---@param i number
---@param trigger CDMTrigger
---@param warnings string[]
TriggerTypes.spell.Warnings = function(i, trigger, warnings)
    if trigger.SpellID then
        CDM:WarnUnknownSpell(warnings, i, trigger.SpellID)
    else
        warnings[#warnings + 1] = format(L['Trigger %d: no spell chosen.'], i)
    end
end

---@param layer CDMLayer
---@return boolean changed
TriggerTypes.spell.RefreshUsable = function(layer)
    if not layer.spellID then return false end
    local state = layer.state
    local usable, noPower = IsSpellUsable(layer.spellID)
    local changed = usable ~= state.usable
    state.usable = usable
    if (usable or noPower) and noPower ~= state.noPower then
        state.noPower = noPower
        changed = true
    end
    return changed
end

-- Events --

-- Asked live, as a spell can gain its second charge mid fight
---@param frame CDMIcon
---@return boolean
local function ShowsChargeSpell(frame)
    for i, trigger in ipairs(frame.display.Triggers) do
        local layer = frame.layers[i]
        if CDM.SPELL_TYPES[trigger.Type] and layer.spellID then
            -- One that just lost its charges still has to drop them
            if layer.state.hasCharges or HasCharges(GetSpellCharges(layer.spellID)) then return true end
        end
    end
    return false
end

-- The event names no spell, so every shown display is asked
local function UpdateCharges()
    for id, frame in pairs(CDM.icons) do
        if frame.shown and ShowsChargeSpell(frame) then
            CDM:UpdateTriggers(id, CDM.SPELL_TYPES)
        elseif frame.shown then
            -- Cast counts (Soul Fragments) change on it too and only texts show those
            for i, trigger in ipairs(frame.display.Triggers) do
                local layer = frame.layers[i]
                if CDM.SPELL_TYPES[trigger.Type] or layer.sourced or layer.auraSourced then
                    CDM:UpdateTexts(layer)
                end
            end
        end
    end
end

-- isOnGCD is only trusted inside SPELL_UPDATE_COOLDOWN (SpellSharedDocumentation.lua)
-- So cooldown updates run in the handler, never a frame later
local handlers = {
    SPELL_UPDATE_COOLDOWN = function(spellID, baseSpellID, _, startRecoveryCategory)
        inCooldownEvent = true
        changedSpell, changedBase = spellID, baseSpellID
        gcdAtEvent = GetSpellCooldown(GCD_SPELL).isActive
        local gcd = startRecoveryCategory == GLOBAL_RECOVERY_CATEGORY
        local now = GetTime()
        if spellID then
            namedAt[spellID] = now
        end
        -- One press fires a burst of GCD events in a frame, the first one's pass read every spell
        local fullPass = not spellID or (gcd and now ~= gcdPassTime)
        if fullPass and gcd then
            gcdPassTime = now
            -- A new GCD ended the last one, maybe this frame before OnGCDEnd ran
            local start = GetSpellCooldown(GCD_SPELL).startTime
            ---@diagnostic disable-next-line: secret-comparison
            if start ~= gcdStart then
                gcdStart = start
                gcdEnds = gcdEnds + 1
            end
        end
        -- Swaps queued this frame are read in here, outside an event their GCD is only a guess
        CDM:ResolvePendingOverrides()
        if fullPass then
            CDM:UpdateAllTriggers(CDM.SPELL_TYPES)
        else
            CDM:UpdateWatchers(spellID)
            if baseSpellID ~= spellID then
                CDM:UpdateWatchers(baseSpellID)
            end
        end
        inCooldownEvent = false
        changedSpell, changedBase = nil, nil
    end,
    SPELL_UPDATE_CHARGES = UpdateCharges,
    SPELL_ACTIVATION_OVERLAY_GLOW_SHOW = function(spellID) CDM:UpdateWatchers(spellID) end,
    SPELL_ACTIVATION_OVERLAY_GLOW_HIDE = function(spellID) CDM:UpdateWatchers(spellID) end,
    SPELL_RANGE_CHECK_UPDATE = function(spellID, inRange, checksRange)
        if rangeState[spellID] == nil then return end
        rangeState[spellID] = not checksRange or inRange == true
        CDM:UpdateWatchers(spellID)
    end,
}

local events = NRSKNUI:EmbedEvents({})

local function OnEvent(event, ...)
    handlers[event](...)
end

-- A cast arriving after its cooldown read was taken for a lockout corrects it
---@param spellID number
local function OnSpellCast(_, _, _, spellID)
    castAt[spellID] = GetTime()
    for layer in pairs(lockouts) do
        if layer.spellID == spellID or layer.baseSpellID == spellID then
            CDM:UpdateLayer(layer)
        end
    end
end

TriggerTypes.spell.RegisterEvents = function()
    if not gcdEndFrame then
        gcdEndFrame = CreateFrame('Frame')
        gcdEndFrame:NCSetScheduledUpdate(OnGCDEnd)
    end

    for event in pairs(handlers) do
        events:RegisterEvent(event, OnEvent)
    end
    events:RegisterUnitEvent('UNIT_SPELLCAST_SUCCEEDED', 'player', OnSpellCast)
end

TriggerTypes.spell.UnregisterEvents = function()
    events:UnregisterAllEvents()
    events:UnregisterAllUnitEvents()
end

-- Conditions --

CDM.ConditionChecks.spell = {
    active = { type = 'bool', get = TriggerTypes.spell.IsActive },
    onCooldown = { type = 'bool', get = function(layer) return layer.state.onCooldown == true end },
    onGCD = { type = 'bool', get = function(layer) return layer.state.onGCD == true end },
    recharging = { type = 'bool', get = function(layer) return layer.state.recharging == true end },
    noCharges = { type = 'bool', get = function(layer) return layer.state.onCooldown == true end },
    usable = { type = 'bool', get = function(layer) return layer.state.usable == true end },
    noPower = { type = 'bool', get = function(layer) return layer.state.noPower == true end },
    inRange = { type = 'bool', get = function(layer) return layer.state.inRange ~= false end },
    proc = { type = 'bool', get = function(layer) return layer.state.proc == true end },
    overridden = { type = 'bool', get = function(layer) return layer.overridden == true end },
    remaining = { type = 'number', curve = true },  -- Secret in combat, only a %p text's color follows it
}

-- Exports --

CDM.FollowSpell = FollowSpell
