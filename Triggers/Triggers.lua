---@class NorskenAuras
local NRSKNUI = _G.NorskenAuras
---@class CDMModule
local CDM = NRSKNUI:GetModule('CDM')
local L = NRSKNUI.Libs.AL

--[[
The pipeline every trigger type shares, each type's file fills CDM.TriggerTypes
Resolve what a trigger points at, Update its layer from the game, Derive which layer shows
]]

local setmetatable = setmetatable
local CreateFrame = CreateFrame
local format = string.format
local tonumber = tonumber
local GetTime = GetTime
local wipe = table.wipe
local ipairs = ipairs
local pairs = pairs
local next = next

local CreateDuration = C_DurationUtil.CreateDuration
local GetSpellTexture = C_Spell.GetSpellTexture
local GetSpellName = C_Spell.GetSpellName
local NewTimer = C_Timer.NewTimer

CDM.PREVIEW_LENGTH = 7
CDM.PREVIEW_PANDEMIC = 0.3 -- The pandemic border shows at 30% left
CDM.CAST_ICON = 'Interface\\Icons\\INV_Misc_PocketWatch_01'

local QUESTION_MARK = NRSKNUI.QuestionMarkTexture

local TriggerTypes = {} ---@type CDMTriggerTypeSet

-- The types reading a spell's cooldown
-- Items aren't in it as BAG_UPDATE_COOLDOWN covers bags and equipped slots
local SPELL_TYPES = { spell = true, usable = true }

-- The types following their spell's override
local OVERRIDE_TYPES = { spell = true, usable = true, glow = true, known = true, totem = true, timer = true }

local spellIndex = {} ---@type table<number, table<string, true>> spellID -> icon ids watching it

-- Global (0) and unit (-1) check -> variable -> icon ids whose conditions read it
local readerIndex = { [0] = {}, [-1] = {} } ---@type table<number, table<string, table<string, true>>>

-- Each icon's own entries in both, so unwatching it never walks every spell
local spellsOf = {} ---@type table<string, table<number, true>>
local readsOf = {} ---@type table<string, table<number, table<string, true>>>

---@param id string
---@return CDMDisplay
local function BuiltDisplay(id)
    return CDM.icons[id].display
end

-- Preview --

---@param layer CDMLayer
---@return boolean
function CDM.IsPreviewingLayer(layer)
    return CDM.previewing == true and layer.owner.shown == true
end

---A looping fake timer for the options preview
---@param layer CDMLayer
---@param length number
---@return LuaDurationObject
function CDM.PreviewDuration(layer, length)
    local now = GetTime()
    if not layer.previewEnd or now >= layer.previewEnd - 0.05 then
        layer.previewEnd = now + length
        -- A hidden layer's Cooldown never fires OnCooldownDone, so a timer starts it over
        if layer.previewTimer then
            layer.previewTimer:Cancel()
        end
        layer.previewTimer = NewTimer(length, function()
            layer.previewTimer = nil
            if CDM.IsPreviewingLayer(layer) then
                CDM:UpdateLayer(layer)
            end
        end)
    end

    layer.previewDuration = layer.previewDuration or CreateDuration()
    layer.previewDuration:SetTimeFromStart(layer.previewEnd - length, length)
    return layer.previewDuration
end

-- Countdowns --

---Start a layer's countdown of its timerLength over, on a Cast Timer's cast or an Events trigger's event
---@param layer CDMLayer
function CDM.StartCountdown(layer)
    local length = layer.timerLength
    if length <= 0 then return end

    layer.timerEnd = GetTime() + length
    -- Starting again restarts it instead of stacking a second one
    if layer.timerTicker then
        layer.timerTicker:Cancel()
    end
    -- No event fires when our own timer runs out, so this wakes the layer to go inactive
    layer.timerTicker = NewTimer(length, function()
        layer.timerTicker = nil
        CDM:UpdateLayer(layer)
    end)
    CDM:UpdateLayer(layer)
end

---End a running countdown before its time
---@param layer CDMLayer
function CDM.StopCountdown(layer)
    if not layer.timerTicker then return end

    layer.timerTicker:Cancel()
    layer.timerTicker, layer.timerEnd = nil, nil
    CDM:UpdateLayer(layer)
end

---A countdown layer's timer and texts, a looping one while previewing
---@param layer CDMLayer
function CDM.UpdateCountdown(layer)
    local running = layer.timerEnd ~= nil and GetTime() < layer.timerEnd
    layer.timerDuration = layer.timerDuration or CreateDuration()
    if running then
        layer.timerDuration:SetTimeFromStart(layer.timerEnd - layer.timerLength, layer.timerLength)
        layer.duration = layer.timerDuration
    else
        layer.timerEnd = nil
        -- Texts keep counting their last duration, so an ended timer hands them a zero one
        layer.timerDuration:SetTimeFromStart(0, 0)
        layer.duration = layer.timerDuration
        if CDM.IsPreviewingLayer(layer) and layer.timerLength > 0 then
            layer.duration = CDM.PreviewDuration(layer, layer.timerLength)
            running = true
        end
    end

    CDM:SetLayerTimer(layer, running and layer.duration or nil)
    layer.endTime = running and (layer.timerEnd or layer.previewEnd) or nil
    CDM:UpdateTexts(layer)
end

---@param layer CDMLayer
---@return boolean
function CDM.IsCountdownActive(layer)
    return (layer.timerEnd ~= nil and GetTime() < layer.timerEnd) or (CDM.IsPreviewingLayer(layer) and layer.timerLength > 0)
end

-- Reads --

---@class CDMReads
local Reads = {}

local fresh = {}
local stampCount = 0 -- One count for every read, so two never share a stamp

---What was last read of an ID, the empty read without one
---@param id number?
---@return table
function Reads:Get(id)
    if not id then
        return self.none
    end

    local read = self.byID[id]
    if not read then
        read = { id = id }
        self.byID[id] = read
        self:Refresh(id)
    end
    return read
end

---Ask the game again, the read's stamp moves when anything changed
---@param id number
---@return boolean changed
function Reads:Refresh(id)
    local read = self.byID[id]
    if not read then return false end

    for key, value in pairs(self.none) do
        fresh[key] = value
    end
    self.readInto(fresh, id)

    local changed = false
    for key in pairs(self.none) do
        if read[key] ~= fresh[key] then
            read[key] = fresh[key]
            changed = true
        end
    end
    if changed then
        stampCount = stampCount + 1
        read.stamp = stampCount
    end
    return changed
end

---Refresh every read, dropping those not in use when told which are
---@param inUse table<number, true>?
---@return boolean changed
function Reads:RefreshAll(inUse)
    local changed = false
    for id in pairs(self.byID) do
        if inUse and not inUse[id] then
            self.byID[id] = nil
        elseif self:Refresh(id) then
            changed = true
        end
    end
    return changed
end

---What a trigger type last read of each ID it follows, shared by every layer on it
---@param none table every field a read has, with what it holds before the game answers
---@param readInto fun(fresh: table, id: number) writes the game's answer over those
---@return CDMReads
function CDM.NewReads(none, readInto)
    return setmetatable({ none = none, readInto = readInto, byID = {} }, { __index = Reads })
end

-- Watchers --

---Update an icon whenever a spell changes
---@param spellID number?
---@param id string
function CDM:WatchSpell(spellID, id)
    if not spellID then return end

    local watchers = spellIndex[spellID]
    if not watchers then
        watchers = {}
        spellIndex[spellID] = watchers
    end
    watchers[id] = true

    local spells = spellsOf[id]
    if not spells then
        spells = {}
        spellsOf[id] = spells
    end
    spells[spellID] = true
end

---Re-read only the spell triggers on a spell, in the icons watching it
---@param spellID number?
function CDM:UpdateWatchers(spellID)
    local watchers = spellID and spellIndex[spellID]
    if not watchers then return end

    for id in pairs(watchers) do
        self:UpdateTriggers(id, SPELL_TYPES, spellID)
    end
end

---@param types table<string, true>
function CDM:UpdateAllTriggers(types)
    for id in pairs(self.icons) do
        self:UpdateTriggers(id, types)
    end
end

---Whirling Dragon Punch's usability flips on other spells' cooldowns and no event names it
function CDM:RefreshUsable()
    for id, frame in pairs(self.icons) do
        if frame.shown then
            local display = BuiltDisplay(id)
            local changed = false
            for i, trigger in ipairs(display.Triggers) do
                local layer = frame.layers[i]
                local refresh = layer.watchUsable and self.TriggerTypes[trigger.Type].RefreshUsable
                if refresh and refresh(layer) then
                    changed = true
                end
            end

            if changed then
                self:Derive(id, frame, display)
            end
        end
    end
end

---Re-derive only the icons whose conditions read a global (0) or player/unit (-1) check
---@param triggerIndex number
---@param variable string
---@param other string?
function CDM:DeriveUsing(triggerIndex, variable, other)
    local byVariable = readerIndex[triggerIndex]
    local readers = byVariable[variable]
    if readers then
        for id in pairs(readers) do
            self:Derive(id)
        end
    end

    local otherReaders = other and byVariable[other]
    if not otherReaders then return end
    for id in pairs(otherReaders) do
        if not (readers and readers[id]) then
            self:Derive(id)
        end
    end
end

---@param check CDMCheck
---@param id string
local function IndexReaders(check, id)
    if CDM.COMBINATIONS[check.variable] then
        for _, sub in ipairs(check.checks) do
            IndexReaders(sub, id)
        end
        return
    end

    local byVariable = readerIndex[check.trigger]
    if not byVariable then return end
    local readers = byVariable[check.variable]
    if not readers then
        readers = {}
        byVariable[check.variable] = readers
    end
    readers[id] = true

    local reads = readsOf[id]
    if not reads then
        reads = { [0] = {}, [-1] = {} }
        readsOf[id] = reads
    end
    reads[check.trigger][check.variable] = true
end

---Before a re-resolve or when the pooled frame moves to another display
---@param frame CDMIcon
function CDM:UnwatchIcon(frame)
    for _, triggerType in pairs(self.TriggerTypes) do
        if triggerType.Unwatch then
            triggerType.Unwatch(frame)
        end
    end

    local id = frame.id
    local spells = spellsOf[id]
    if spells then
        for spellID in pairs(spells) do
            local watchers = spellIndex[spellID]
            watchers[id] = nil
            if not next(watchers) then
                spellIndex[spellID] = nil
            end
        end
        wipe(spells)
    end

    local reads = readsOf[id]
    if not reads then return end
    for triggerIndex, variables in pairs(reads) do
        local byVariable = readerIndex[triggerIndex]
        for variable in pairs(variables) do
            local readers = byVariable[variable]
            readers[id] = nil
            if not next(readers) then
                byVariable[variable] = nil
            end
        end
        wipe(variables)
    end
end

-- Trigger info --

---Whether a saved value is one of a choice list's, such as CDM.SHOW_ON
---@param choices string[]
---@param value any
---@return boolean
function CDM.IsChoice(choices, value)
    for _, choice in ipairs(choices) do
        if choice == value then return true end
    end
    return false
end

---A spell or item trigger's Show this addon doesn't know, put back to the template's
---@param trigger CDMTrigger
function CDM.ConformShowOn(trigger)
    if not CDM.IsChoice(CDM.SHOW_ON, trigger.ShowOn) then
        trigger.ShowOn = nil
    end
end

-- The types following an aura's spells
local AURA_SPELL_TYPES = { aura = true, auraoverlay = true, debuffCount = true }

---A custom aura goes by its own first ID, not one left from a Cooldown Manager pick
---@param trigger CDMTrigger
---@return number?
function CDM:GetTriggerSpell(trigger)
    if AURA_SPELL_TYPES[trigger.Type] then
        if trigger.Source == 'custom' then
            return trigger.SpellIDs and trigger.SpellIDs[1]
        end

        local info = trigger.CooldownID and self.Catalogue:GetEntry(trigger.CooldownID)
        if info then
            return self.Catalogue:DisplaySpell(info)
        end
    end

    return trigger.SpellID or (trigger.SpellIDs and trigger.SpellIDs[1])
end

---@param trigger CDMTrigger
---@return (number|string)? texture
function CDM:GetTriggerTexture(trigger)
    local texture = self.TriggerTypes[trigger.Type].Texture
    if texture then
        return texture(trigger)
    end

    local spellID = self:GetTriggerSpell(trigger)
    return spellID and GetSpellTexture(spellID)
end

-- Depth first in display order, an empty group has no entry in the index
---@param id string
---@param childIndex table<string, CDMTreeEntry[]>
---@return string? id
local function FirstLeaf(id, childIndex)
    local children = childIndex[id]
    if not children then return nil end
    for _, child in ipairs(children) do
        local leaf = child.key
        if CDM:IsGroup(leaf) then
            leaf = FirstLeaf(leaf, childIndex)
        end
        if leaf then
            return leaf
        end
    end
    return nil
end

---The icon a display's tree row shows, a group's own or else its first display's
---@param id string
---@param childIndex table<string, CDMTreeEntry[]> from CDM:GetChildrenIndex
---@return number|string texture
function CDM:GetDisplayIcon(id, childIndex)
    local display = self:Get(id)
    if self:IsGroup(id) then
        local leaf = FirstLeaf(id, childIndex)
        return display.Icon or (leaf and self:GetDisplayIcon(leaf, childIndex)) or QUESTION_MARK
    end

    if self.LAYERED_TYPES[display.type] then
        local style = display.Style
        -- As SetIconTexture draws it
        if style.IconSource == 'manual' and style.ManualIcon then
            return style.ManualIcon
        end
        for _, trigger in ipairs(display.Triggers) do
            -- An overlay sits on the icon below it
            if trigger.Type ~= 'auraoverlay' then
                local cast = trigger.Type == 'cast' and self.CAST_ICON
                return self:GetTriggerTexture(trigger) or cast or style.ManualIcon or QUESTION_MARK
            end
        end
        return style.ManualIcon or QUESTION_MARK
    end
    if display.Icon then
        return display.Icon
    end

    -- An aura group shows the lowest spell ID of its first spell list, presets resolved
    if display.type == 'auragroup' then
        for _, branch in ipairs(NRSKNUI:GetTriggerBranches(display.Trigger)) do
            local spellIDs = branch.candidates and branch.candidates.includeSpellIDs
            local lowest
            if spellIDs then
                for spellID in pairs(spellIDs) do
                    if not lowest or spellID < lowest then
                        lowest = spellID
                    end
                end
            end
            if lowest then
                return GetSpellTexture(lowest) or QUESTION_MARK
            end
        end
    end
    return QUESTION_MARK
end

---@param trigger CDMTrigger
---@return string? name
function CDM:GetTriggerName(trigger)
    local name = self.TriggerTypes[trigger.Type].Name
    if name then
        return name(trigger)
    end

    local spellID = self:GetTriggerSpell(trigger)
    return spellID and GetSpellName(spellID)
end

---@param warnings string[]
---@param i number the trigger
---@param spellID number
function CDM:WarnUnknownSpell(warnings, i, spellID)
    if not GetSpellName(spellID) then
        warnings[#warnings + 1] = format(L['Trigger %d: spell ID %d does not exist.'], i, spellID)
    end
end

---Problems found from the settings alone, for the Information tab
---@param id string
---@return string[]
function CDM:GetWarnings(id)
    local display = self:Get(id)
    local warnings = {}

    -- The first child will do, as the tree asks this of every group on each draw
    if self:IsGroup(id) then
        for _, other in pairs(self.db.Displays) do
            if other.parent == id then
                return warnings
            end
        end
        warnings[1] = L['This group is empty.']
        return warnings
    end

    -- What a %N. token can read
    local readable
    if display.type == 'auragroup' then
        -- An aura group's trigger branch N
        readable = NRSKNUI:CountTriggerBranches(display.Trigger)
    else
        readable = #display.Triggers
        for i, trigger in ipairs(display.Triggers) do
            local warn = self.TriggerTypes[trigger.Type].Warnings
            if warn then
                warn(i, trigger, warnings)
            end
        end
        if display.Activation == 'custom' and not self.RuleCanShow(display) then
            warnings[#warnings + 1] = L['No trigger in this rule has to be active, so the display never shows.']
        end
    end

    local dropped = self:DroppedAuraTexts(display)
    local textIndex = 0
    for _, element in ipairs(display.SubRegions) do
        if element.type == 'text' then
            textIndex = textIndex + 1
            for source in element.Text:gmatch(NRSKNUI.TRIGGER_TOKEN_PATTERN) do
                local n = tonumber(source)
                if n < 1 or n > readable then
                    warnings[#warnings + 1] = format(L['Text %d reads trigger %d, which does not exist.'], textIndex, n)
                end
            end
            if dropped[element] then
                warnings[#warnings + 1] = format(L["Text %d stays empty: an earlier text already shows the aura's timer, stacks, caster or name."], textIndex)
            end
        end
    end

    return warnings
end

-- Resolve --

---@param frame CDMIcon
---@param display CDMDisplay
function CDM:ResolveTriggers(frame, display)
    self:UnwatchIcon(frame)
    for _, condition in ipairs(display.Conditions) do
        IndexReaders(condition.check, frame.id)
    end

    for i, trigger in ipairs(display.Triggers) do
        local layer = frame.layers[i]
        local triggerType = self.TriggerTypes[trigger.Type]
        local secret = triggerType.Secret == true

        -- An aura layer is drawn by its aura button, so its own parts hide
        layer.Icon:SetShown(not secret and self:ShowsIcon(layer, frame.style, display))
        if layer.isBar then
            layer.Bar:SetShown(not secret)
        end
        layer.Cooldown:SetShown(not secret)
        layer.textHost:SetShown(not secret)
        layer.borderHost:SetShown(not secret)
        if not secret then
            self:ReleaseAuraLayer(layer)
        end

        -- Ones left by another trigger type would show in this one's %s and tooltip
        layer.count, layer.itemID, layer.viewerSpellID = nil, nil, nil
        triggerType.Resolve(layer, trigger)
    end
end

---Whether the game points a trigger elsewhere now than its last resolve left it
---@param frame CDMIcon
---@param display CDMDisplay
---@return boolean
function CDM:IsDisplayStale(frame, display)
    for i, trigger in ipairs(display.Triggers) do
        local isStale = self.TriggerTypes[trigger.Type].IsStale
        if isStale and isStale(frame.layers[i], trigger) then return true end
    end
    return false
end

---Point triggers at their overrides again, for one base spell or all
---@param baseSpellID number?
function CDM:ResolveOverrides(baseSpellID)
    local ids = self.icons
    if baseSpellID then
        -- Those triggers watch their own spell, so a spell no one watches is on no trigger
        ids = spellIndex[baseSpellID]
        if not ids then return end
    end
    for id in pairs(ids) do
        local frame, display = self.icons[id], BuiltDisplay(id)
        local changed = false
        for i, trigger in ipairs(display.Triggers) do
            local layer = frame.layers[i]
            local swapped = not baseSpellID or trigger.SpellID == baseSpellID or layer.replacedSpellID == baseSpellID
            if swapped and OVERRIDE_TYPES[trigger.Type] then
                local before, wasOverridden = layer.spellID, layer.overridden
                self.TriggerTypes[trigger.Type].Resolve(layer, trigger)
                -- An Ignore Override icon keeps its spell, but its Overridden condition still flips
                changed = changed or layer.spellID ~= before or layer.overridden ~= wasOverridden
            end
        end

        if changed then
            self:UpdateIcon(id)
        end
    end
end

---Re-read every icon that follows an override, a talent can swap one with no override event
function CDM:RefreshSpellTextures()
    for id, frame in pairs(self.icons) do
        for i, trigger in ipairs(BuiltDisplay(id).Triggers) do
            local layer = frame.layers[i]
            if layer.spellID and OVERRIDE_TYPES[trigger.Type] then
                local icon, original = GetSpellTexture(layer.spellID)
                -- Ignore Override keeps the base spell's own icon, as Resolve does, but not on a timer
                self:SetIconTexture(layer, trigger.Type ~= 'timer' and trigger.IgnoreOverride and original or icon)
            end
        end
    end
end

-- Visibility --

-- The triggers a Custom rule can show are the ones it wants active
---@param check CDMCheck
---@param index number
---@return boolean
local function RuleWants(check, index)
    if CDM.COMBINATIONS[check.variable] then
        for _, sub in ipairs(check.checks) do
            if RuleWants(sub, index) then return true end
        end
        return false
    end

    return check.trigger == index and check.value ~= false
end

-- Only these can be combined, shown by the display itself or animated on its frame
---@param display CDMDisplay
---@return boolean
local function HasReadableTrigger(display)
    for _, trigger in ipairs(display.Triggers) do
        if not CDM.TriggerTypes[trigger.Type].Secret then return true end
    end
    return false
end

---Whether a trigger has a say in when the display shows, a count only when no other has
---@param display CDMDisplay
---@param index number
---@return boolean
function CDM.TriggerDecides(display, index)
    local triggerTypes = CDM.TriggerTypes
    local triggerType = triggerTypes[display.Triggers[index].Type]
    if triggerType.Secret then return false end
    if not triggerType.Counts then return true end

    for _, trigger in ipairs(display.Triggers) do
        local other = triggerTypes[trigger.Type]
        if not (other.Secret or other.Counts) then return false end
    end
    return true
end

-- A rule that wants no readable trigger active never shows
---@param display CDMDisplay
---@return boolean
local function RuleCanShow(display)
    for i, trigger in ipairs(display.Triggers) do
        if not CDM.TriggerTypes[trigger.Type].Secret and RuleWants(display.ActivationCheck, i) then return true end
    end
    return false
end

---Any, All or a Custom rule, the first active trigger shows unless one is pinned
---@param frame CDMIcon
---@param display CDMDisplay
function CDM:SelectLayer(frame, display)
    local triggers = display.Triggers
    -- Not while editing, one inactive trigger would blank the preview
    local activation = self.previewing and 'any' or display.Activation
    local requireAll = activation == 'all'
    local rule = activation == 'custom' and display.ActivationCheck or nil
    local first, blocked, standby = nil, false, nil

    -- The first active trigger, with All any inactive one blocks
    for i, trigger in ipairs(triggers) do
        local triggerType = self.TriggerTypes[trigger.Type]
        local wanted = not rule or RuleWants(rule, i)
        -- A Custom rule can still ask for a count
        if CDM.TriggerDecides(display, i) or (rule and triggerType.Counts) then
            if triggerType.IsActive(frame.layers[i], trigger) then
                if wanted then
                    first = first or i
                end
            else
                if requireAll then
                    blocked = true
                end
                if not standby and triggerType.IsStandby and triggerType.IsStandby(frame.layers[i], trigger) then
                    standby = i
                end
            end
        end
    end

    -- A Custom rule also needs one of the triggers it wants up
    if rule and not (first and CDM.CheckMatches(rule, display, frame)) then
        blocked = true
    end

    if blocked then
        first = nil
    end

    -- Hidden but ready, a condition's Show Display can bring it up
    frame.standbyLayer = not blocked and standby and frame.layers[standby] or nil

    local pin = display.DynamicTrigger
    local pinTrigger = pin and triggers[pin]
    if not pinTrigger then
        pin = nil
    end
    local pinSecret = pinTrigger and self.TriggerTypes[pinTrigger.Type].Secret == true
    -- A pin needs something active and an aura might be
    local pinned = pin ~= nil and (first ~= nil or pinSecret)

    -- Show the chosen layer
    local maybeAura, placeholder = false, false
    for i, trigger in ipairs(triggers) do
        local secret = self.TriggerTypes[trigger.Type].Secret == true
        local show
        if blocked then
            show = false
        elseif trigger.Type == 'auraoverlay' then
            show = true
        elseif pinned then
            show = i == pin
        elseif secret then
            -- Unreadable, so it covers the active layer while up
            show = first == nil or i < first
        else
            show = i == first
        end

        -- Its aura may be up, so keep the icon visible
        if secret and show then
            maybeAura = true
        end
        if secret and show and trigger.Placeholder and (trigger.Type == 'aura' or trigger.Type == 'special') then
            placeholder = true
        end
        frame.layers[i]:SetShown(show)
    end

    frame.placeholder = placeholder
    local shown = frame.activeLayer
    if pinned then
        frame.activeLayer = not pinSecret and frame.layers[pin] or nil
    else
        frame.activeLayer = first and frame.layers[first] or nil
    end
    -- A text display fits the shown layer's text
    if frame.activeLayer ~= shown then
        self:RefitText(frame)
    end
    frame.hasActive = frame.activeLayer ~= nil or maybeAura
end

---@param display CDMDisplay
---@param shown boolean
local function PlayActions(display, shown)
    local action = display.Actions[shown and 'Show' or 'Hide']
    if action.Sound ~= 'None' then
        NRSKNUI:PlaySafeSound(action.Sound, action.Channel)
    end
end

-- The layer a Finish held up goes, unless it's the one showing again
---@param frame CDMIcon
local function EndFinish(frame)
    local layer = frame.finishLayer
    if not layer then return end

    frame.finishLayer = nil
    if layer ~= frame.activeLayer then
        layer:Hide()
    end
end

-- Actions and animations follow the frame's own layers, an aura's button plays its own
-- A preview plays Start and Main without sounds, the pass after it only takes the state
---@param frame CDMIcon
---@param visible boolean
---@param live boolean loaded and not previewed
local function PlayEdges(frame, visible, live)
    local animator = frame.animator
    if not live then
        frame.ownShown = nil
        if animator and frame.shown == false then
            animator:Sync(false)
        elseif animator and frame.shown and not animator.shown then
            -- A preview plays what the display does as it shows, sounds stay quiet
            animator:Show()
        end
        return
    end

    local own = visible and frame.activeLayer ~= nil
    local was = frame.ownShown
    frame.ownShown = own
    if own then
        frame.lastLayer = frame.activeLayer
    end
    if was == nil or was == own then
        if animator and not animator:IsFinishing() then
            animator:Sync(own)
        end
        return
    end

    PlayActions(frame.display, own)
    if not animator then return end

    if own then
        animator:Show()
    elseif visible or not animator.finish then
        -- Nothing holds the hide without a Finish or while an aura keeps the frame up
        animator:Sync(false)
    else
        frame.finishLayer = frame.lastLayer
        animator:Hide(frame.finishDone)
    end
end

---Shown while loaded and active or while previewed, a hidden icon frees its group slot
---A Finish holds the hide, keeping its last layer up, until it ends
---@param id string
---@param frame CDMIcon
function CDM:ApplyVisibility(id, frame)
    local visible = frame.shown and (self.previewing or (frame.hasActive and not frame.forceHidden)) or false
    PlayEdges(frame, visible, frame.shown and not self.previewing)

    local animator = frame.animator
    if animator and animator:IsFinishing() then
        if not visible then
            -- SelectLayer hid it this pass
            frame.finishLayer:Show()
            return
        end
        animator:Sync(false)
    end
    EndFinish(frame)

    local group = frame.groupId and self.containers[frame.groupId]

    if group and group.isChain then
        ---@cast group CDMChainGroup
        -- Show Display off hides the aura too, not only the slot
        local loaded = frame.shown == true and (self.previewing or not frame.forceHidden)
        -- A placeholder keeps its slot open while the aura is missing
        local logic = frame.activeLayer ~= nil or frame.placeholder
        group:SetChildVisible(id, loaded, self.previewing or logic)
        return
    end

    ---@cast group NorskenCore.DynamicGroup?
    if group then
        if visible then
            group:ActivateChild(id)
        else
            group:DeactivateChild(id)
        end
    else
        frame:SetShown(visible)
    end
end

-- Update --

---@param frame CDMIcon
---@param trigger CDMTrigger
---@param i number
local function RunTrigger(frame, trigger, i)
    local triggerType = CDM.TriggerTypes[trigger.Type]
    triggerType.Update(frame.layers[i], frame.style, trigger)

    -- Conditions override this after, an aura layer's icon is set by its Update
    if not triggerType.Secret then
        frame.layers[i].Icon:SetDesaturated(frame.style.Desaturate)
    end
end

---@param id string
---@param frame CDMIcon
---@param display CDMDisplay
local function Settle(id, frame, display)
    -- A %N.p text reads a trigger that may have updated after its own
    for i = 1, #display.Triggers do
        local layer = frame.layers[i]
        if layer.sourced or layer.auraSourced then
            CDM:UpdateTexts(layer)
        end
    end

    CDM:Derive(id, frame, display)
end

-- Only shown icons update, a hidden one catches up when RefreshLoad shows it again
---@param id string
---@return CDMIcon? frame
---@return CDMDisplay? display
local function Live(id)
    local frame = CDM.icons[id]
    if frame and frame.shown then
        return frame, BuiltDisplay(id)
    end
end

---Every trigger re-read, for builds and settings, combat events use the narrower ones below
---@param id string
function CDM:UpdateIcon(id)
    local frame, display = Live(id)
    if not frame then return end

    ---@cast display -nil
    for i, trigger in ipairs(display.Triggers) do
        RunTrigger(frame, trigger, i)
    end

    Settle(id, frame, display)
end

---Re-read the triggers of these types, only those on a spell when given
---@param id string
---@param types table<string, true>
---@param spellID number?
function CDM:UpdateTriggers(id, types, spellID)
    local frame, display = Live(id)
    if not frame then return end

    ---@cast display -nil
    local ran = false
    for i, trigger in ipairs(display.Triggers) do
        local layer = frame.layers[i]
        if types[trigger.Type] and (not spellID or layer.spellID == spellID or layer.baseSpellID == spellID) then
            RunTrigger(frame, trigger, i)
            ran = true
        end
    end

    if ran then
        Settle(id, frame, display)
    end
end

---Re-read the one trigger behind a layer, for its own timers and events
---@param layer CDMLayer
function CDM:UpdateLayer(layer)
    -- A released frame's timers can still fire
    local id = layer.owner.id
    if not id then return end
    local frame, display = Live(id)
    if not frame then return end
    ---@cast display -nil
    -- A layer past the last trigger, left over from a removed one
    local trigger = display.Triggers[layer.index]
    if not trigger then return end

    RunTrigger(frame, trigger, layer.index)
    Settle(id, frame, display)
end

---Pick the shown layer and re-run conditions and visibility, reading no trigger
---@param id string
---@param frame CDMIcon?
---@param display CDMDisplay?
function CDM:Derive(id, frame, display)
    if not frame then
        frame, display = Live(id)
    end
    if not frame then return end

    ---@cast display -nil
    self:SelectLayer(frame, display)
    self:EvaluateConditions(id, frame, display)
    self:ApplyVisibility(id, frame)
end

-- Events --

local loadCheckFrame ---@type Frame
local events = NRSKNUI:EmbedEvents({})

-- Override swaps waiting for the next cooldown event or frame
local pendingAllOverrides = false
local pendingOverrides = {} ---@type table<number, true> base spells
local overrideFrame ---@type Frame

local function CheckLoadScheduled()
    CDM:RefreshKnown(CDM.icons)
end

---Apply the override swaps queued since the last cooldown event, before its reads
function CDM:ResolvePendingOverrides()
    if not pendingAllOverrides and not next(pendingOverrides) then return end

    if pendingAllOverrides then
        self:ResolveOverrides()
    else
        for baseSpellID in pairs(pendingOverrides) do
            self:ResolveOverrides(baseSpellID)
        end
    end
    pendingAllOverrides = false
    wipe(pendingOverrides)
end

local function ResolveOverridesScheduled()
    CDM:ResolvePendingOverrides()
end

-- Void Metamorphosis takes Cull off Reap and puts it back with no cooldown event between
-- Waiting for one keeps Cull's state, a real swap still lands before the event's reads
---@param baseSpellID number? nil for every spell
local function QueueOverrides(baseSpellID)
    if baseSpellID then
        pendingOverrides[baseSpellID] = true
    else
        pendingAllOverrides = true
    end
    overrideFrame:NCScheduleUpdate()
end

-- What every trigger reacts to, each trigger type registers its own events besides
local handlers = {
    SPELL_UPDATE_USES = function(spellID, baseSpellID)
        CDM:UpdateWatchers(spellID)
        if baseSpellID ~= spellID then
            CDM:UpdateWatchers(baseSpellID)
        end
    end,
    SPELL_UPDATE_USABLE = function()
        CDM:RefreshUsable()
    end,
    PLAYER_TARGET_CHANGED = function()
        CDM:DeriveUsing(0, 'hasTarget', 'attackable')
        -- Usability can change with the target
        CDM:RefreshUsable()
    end,
    PLAYER_FOCUS_CHANGED = function()
        CDM:DeriveUsing(0, 'hasFocus')
    end,
    GROUP_ROSTER_UPDATE = function()
        CDM:DeriveUsing(-1, 'classInGroup')
    end,
    SPELL_UPDATE_ICON = QueueOverrides,
    COOLDOWN_VIEWER_SPELL_OVERRIDE_UPDATED = function(baseSpellID, overrideSpellID)
        QueueOverrides(baseSpellID)
        -- A trigger on the proc spell itself (Glacial Spike) isn't watching its base yet
        if overrideSpellID then
            QueueOverrides(overrideSpellID)
        end
    end,
}

---The catalogue rebuilt (SPELLS_CHANGED and others), so displays re-resolve once
---@param changedOnly boolean only those the game points elsewhere now
function CDM:OnCatalogueChanged(changedOnly)
    self:ResolveAll(changedOnly)
    if not NRSKNUI:InCombat() then return end

    -- The pass waits for combat to end, what loads and the spell icons can't
    loadCheckFrame:NCScheduleUpdate()
    self:RefreshSpellTextures()
end

local function OnEvent(event, ...)
    handlers[event](...)
end

local function OnCombatChanged()
    CDM:DeriveUsing(0, 'combat')
end

function CDM:RegisterTriggerEvents()
    if not loadCheckFrame then
        loadCheckFrame = CreateFrame('Frame')
        loadCheckFrame:NCSetScheduledUpdate(CheckLoadScheduled)
        overrideFrame = CreateFrame('Frame')
        overrideFrame:NCSetScheduledUpdate(ResolveOverridesScheduled)
    end

    for event in pairs(handlers) do
        events:RegisterEvent(event, OnEvent)
    end
    events:RegisterMessage('NRSKNUI_COMBAT_CHANGED', OnCombatChanged)

    for _, triggerType in pairs(self.TriggerTypes) do
        if triggerType.RegisterEvents then
            triggerType.RegisterEvents()
        end
    end
end

function CDM:UnregisterTriggerEvents()
    events:UnregisterAllEvents()
    events:UnregisterAllMessages()

    for _, triggerType in pairs(self.TriggerTypes) do
        if triggerType.UnregisterEvents then
            triggerType.UnregisterEvents()
        end
    end
end

-- Exports --

CDM.SPELL_TYPES = SPELL_TYPES
CDM.TriggerTypes = TriggerTypes
CDM.ConditionReaders = readerIndex -- RefreshPlayerConditions also checks their curve gates
CDM.RuleWants = RuleWants -- The options mark a trigger the rule doesn't want
CDM.RuleCanShow = RuleCanShow -- The options and GetWarnings, which sits above it
CDM.HasReadableTrigger = HasReadableTrigger
