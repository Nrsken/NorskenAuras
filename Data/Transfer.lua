---@class NorskenAuras
local NRSKNUI = _G.NorskenAuras
---@class CDMModule
local CDM = NRSKNUI:GetModule('CDM')
local NorskenAurasAPI = _G.NorskenAurasAPI
local Apply = NRSKNUI.Enum.Apply
local L = NRSKNUI.Libs.AL

local format = string.format
local tremove = table.remove
local CopyTable = CopyTable
local tostring = tostring
local sort = table.sort
local ipairs = ipairs
local abs = math.abs
local max = math.max
local min = math.min
local pairs = pairs
local error = error
local next = next
local time = time
local type = type

local PREFIX = '!NAURAS1!'
local FORMAT_VERSION = 1
local MAX_DEPTH = 32

-- The parts an update can take from an import, as the import page lists them
CDM.IMPORT_CATEGORIES = {
    { key = 'name', label = L['Names'], default = true },
    { key = 'position', label = L['Size & Position'], default = false },
    { key = 'display', label = L['Display'], default = true },
    { key = 'trigger', label = L['Trigger'], default = true },
    { key = 'conditions', label = L['Conditions'], default = true },
    { key = 'actions', label = L['Actions'], default = true },
    { key = 'animation', label = L['Animations'], default = true },
    { key = 'load', label = L['Load'], default = true },
    { key = 'arrangement', label = L['Group Arrangement'], default = true },
    { key = 'metadata', label = L['Meta Data'], default = true },
    { key = 'newchildren', label = L['Add Missing Displays'], default = true },
    { key = 'oldchildren', label = L['Remove Obsolete Displays'], default = true },
}

-- Which category a saved field belongs to, Display takes anything not listed
local FIELD_CATEGORY = {
    name = 'name',
    Position = 'position',
    anchorFrameType = 'position',
    ParentFrame = 'position',
    anchorFrameParent = 'position',
    AnchorUnit = 'position',
    Strata = 'position',
    MatchWidth = 'position',
    MatchSide = 'position',
    Triggers = 'trigger',
    Trigger = 'trigger',
    Activation = 'trigger',
    ActivationCheck = 'trigger',
    DynamicTrigger = 'trigger',
    Conditions = 'conditions',
    Actions = 'actions',
    Animation = 'animation',
    Load = 'load',
    Enabled = 'load',
    Layout = 'arrangement',
    Description = 'metadata',
}

-- Tree bookkeeping, never compared or copied between a match
local INTERNAL = { uid = true, parent = true, order = true, preferToUpdate = true }
local SIZE_KEYS = { Width = true, Height = true }

-- Shared --

-- Size and position are the root's own, inside a group they're how the group is arranged
---@param key string
---@param isRoot boolean
---@return string
local function FieldCategory(key, isRoot)
    local category = FIELD_CATEGORY[key] or 'display'
    if category == 'position' and not isRoot then
        return 'arrangement'
    end
    return category
end

---@param a any
---@param b any
---@return boolean
local function Equal(a, b)
    if type(a) == 'number' and type(b) == 'number' then
        return abs(a - b) < 1e-6
    end
    if type(a) ~= 'table' or type(b) ~= 'table' then
        return a == b
    end
    for key, value in pairs(a) do
        if not Equal(value, b[key]) then return false end
    end
    for key in pairs(b) do
        if a[key] == nil then return false end
    end
    return true
end

---@param value any
---@return any
local function Copy(value)
    return type(value) == 'table' and CopyTable(value) or value
end

---@param id string
---@param into string[]
---@return string[]
local function CollectSubtree(id, into)
    into[#into + 1] = id
    for _, child in ipairs(CDM:GetChildren(id)) do
        CollectSubtree(child.key, into)
    end

    return into
end

-- A payload display's children in their saved order
---@param d table<string, CDMDisplay>
---@param parentKey string
---@return string[]
local function PayloadChildren(d, parentKey)
    local keys = {}
    for key, display in pairs(d) do
        if display.parent == parentKey then
            keys[#keys + 1] = key
        end
    end

    sort(keys, function(a, b)
        local oa, ob = d[a].order or 0, d[b].order or 0
        if oa ~= ob then
            return oa < ob
        end
        return a < b
    end)
    return keys
end

-- A role means the same everywhere, a group is named by the id its import key has here
---@param match string?
---@param ids table<string, string>
---@return string?
local function MatchHere(match, ids)
    return CDM.ANCHOR_ROLES[match] and match or ids[match]
end

-- Export --

-- The saved sounds of every spell the triggers list, laid out as AuraSounds
---@param triggers CDMTrigger[]
---@param into table<number, table<string, CDMAuraSound>>
local function CollectSounds(triggers, into)
    for _, trigger in ipairs(triggers) do
        if CDM.ListsSounds(trigger) then
            local unit = trigger.Unit
            for _, spellID in ipairs(trigger.SpellIDs) do
                local entry = CDM:GetAuraSound(spellID, unit)
                if entry then
                    local units = into[spellID]
                    if not units then
                        units = {}
                        into[spellID] = units
                    end
                    units[unit] = CopyTable(entry)
                end
            end
        end
    end
end

---A display and everything inside it as an import string
---@param id string
---@return string? text
function CDM:Export(id)
    if not self:Get(id) then return nil end

    local d = {}
    for _, key in ipairs(CollectSubtree(id, {})) do
        local copy = CopyTable(self:Get(key))
        copy.preferToUpdate = nil
        d[key] = copy
    end
    d[id].parent = nil
    d[id].order = nil
    for _, copy in pairs(d) do
        self:ConformMatchWidth(copy, d)
    end
    CDM.ConformAnchors(d)

    -- The sounds its spells play go with it
    local sounds = {}
    for _, copy in pairs(d) do
        if copy.Triggers then
            CollectSounds(copy.Triggers, sounds)
        end
    end

    local payload = { _v = FORMAT_VERSION, _s = self.SCHEMA_VERSION, _a = NRSKNUI.Version, _t = time(), root = id, d = d }
    payload.sounds = next(sounds) and sounds or nil
    local encoded = NRSKNUI:EncodeTable(payload)
    if not encoded then return nil end

    return PREFIX .. encoded
end

-- Decode --

-- A missing or wrongly typed field takes the template's
-- A table is only filled when missing, deeper would add choices to a trigger's own options
---@param trigger CDMTrigger
local function ConformTrigger(trigger)
    -- An empty list is saved as none, as the options save it
    if type(trigger.SpellIDs) ~= 'table' or not trigger.SpellIDs[1] then
        trigger.SpellIDs = nil
    end
    local conform = CDM.TriggerTypes[trigger.Type].Conform
    if conform then
        conform(trigger)
    end
    for key, value in pairs(CDM.TRIGGER_TEMPLATES[trigger.Type]) do
        if type(trigger[key]) ~= type(value) then
            trigger[key] = type(value) == 'table' and CopyTable(value) or value
        end
    end
end

-- A grow no group knows takes the template's
---@param layout CDMLayout
---@param default string
local function ConformGrow(layout, default)
    if not NRSKNUI:HasDynamicGroupGrower(layout.Grow) then
        layout.Grow = default
    end
end

-- Glow numbers that break at zero or less
---@type NorskenCore.GlowKey[]
local GLOW_POSITIVE = { 'Lines', 'Particles', 'Frequency', 'Thickness', 'Scale', 'Duration' }

-- An icon's look, which an aura group's buttons share
---@param display CDMDisplay
local function ConformLook(display)
    if type(display.SubRegions) ~= 'table' then
        display.SubRegions = display.type == 'auragroup' and NRSKNUI:DefaultAuraGroupSubRegions({}) or {}
    end
    -- Before the template fills in a toggle the save never had
    NRSKNUI:UpgradeIconZoom(display)
    NRSKNUI:ConformTable(display, { Style = CDM.STYLE_TEMPLATES[display.type] })
    -- The game errors on a blend mode it doesn't know
    if display.type == 'texture' and not CDM.IsChoice(CDM.BLEND_MODES, display.Style.BlendMode) then
        display.Style.BlendMode = CDM.TEXTURE_STYLE_TEMPLATE.BlendMode
    end
    NRSKNUI:ConformSubRegions(display.SubRegions)
    -- A text still holding the Use Global Font checkbox (until 2026-12) moves to Global
    NRSKNUI:UpgradeFontSettings(display.Style, {}, NRSKNUI.GlobalFontWasOff)
    NRSKNUI:UpgradeFontSettings(display.SubRegions, {}, NRSKNUI.GlobalFontWasOff)
    for _, element in ipairs(display.SubRegions) do
        -- A glow errors on a type it doesn't know and an import can carry a zero speed
        if element.type == 'glow' then
            local template = NRSKNUI.GLOW_TEMPLATE
            if not CDM.IsChoice(NRSKNUI.GLOW_TYPES, element.Type) then
                element.Type = template.Type
            end
            if not CDM.IsChoice(NRSKNUI.GLOW_COLOR_MODES, element.ColorMode) then
                element.ColorMode = template.ColorMode
            end
            for _, key in ipairs(GLOW_POSITIVE) do
                if element[key] <= 0 then
                    element[key] = template[key]
                end
            end
        end
    end
end

---A choice the library doesn't have or the display can't take goes back to the template's
---Also after a trigger edit, as a display that gains an aura loses its scaling presets
---@param display CDMDisplay
function CDM:ConformAnimation(display)
    NRSKNUI:ConformTable(display, { Animation = NRSKNUI.ANIMATION_TEMPLATE })
    local scales = CDM.TakesScaling(display)
    for phase, default in pairs(NRSKNUI.ANIMATION_TEMPLATE) do
        local slot = display.Animation[phase]
        if not CDM.IsChoice(NRSKNUI.ANIMATION_PRESETS[phase], slot.Preset)
            or not scales and NRSKNUI:AnimationPresetScales(phase, slot.Preset) then
            slot.Preset = default.Preset
        end
        if not CDM.IsChoice(NRSKNUI.ANIMATION_SMOOTHING, slot.Smoothing) then
            slot.Smoothing = default.Smoothing
        end
        -- An import can carry what the sliders never allow, a zero loop or a pulse by 1/0
        if slot.Duration <= 0 then
            slot.Duration = default.Duration
        end
        if slot.Scale <= 0 then
            slot.Scale = default.Scale
        end
    end
end

---Drop a Match Width whose group isn't there or whose bar is laid out by a dynamic group
---@param display CDMDisplay
---@param displays table<string, CDMDisplay> where its groups are, the saved ones or an import's
function CDM:ConformMatchWidth(display, displays)
    local match = display.MatchWidth
    if match == nil then return end

    local parent, group = displays[display.parent], displays[match]
    local found = CDM.ANCHOR_ROLES[match] or group and group.type == 'dynamicgroup'
    if not found or parent and parent.type == 'dynamicgroup' then
        display.MatchWidth = nil
    end
end

---@param display CDMDisplay
local function ConformActions(display)
    NRSKNUI:ConformTable(display, { Actions = CDM.ACTIONS_TEMPLATE })
    for edge, default in pairs(CDM.ACTIONS_TEMPLATE) do
        local action = display.Actions[edge]
        if not CDM.IsChoice(NRSKNUI.SOUND_CHANNELS, action.Channel) then
            action.Channel = default.Channel
        end
    end
end

-- A Custom rule reads triggers' Active only, never an aura's as the game keeps those secret
---@param display CDMDisplay
---@param check any
---@return boolean keep
local function ConformRuleCheck(display, check)
    if type(check) ~= 'table' then return false end

    if CDM.COMBINATIONS[check.variable] then
        if type(check.checks) ~= 'table' then
            check.checks = {}
        end
        for i = #check.checks, 1, -1 do
            if not ConformRuleCheck(display, check.checks[i]) then
                tremove(check.checks, i)
            end
        end
        return true
    end

    if check.variable ~= 'active' or type(check.trigger) ~= 'number' then return false end
    local trigger = display.Triggers[check.trigger]
    if not trigger or CDM.TriggerTypes[trigger.Type].Secret then return false end

    if type(check.value) ~= 'boolean' then
        check.value = true
    end
    return true
end

---Keep Required for Activation something the triggers can meet, after any trigger edit
---@param display CDMDisplay
function CDM:ConformActivation(display)
    -- With only auras left nothing could meet a rule and the options hide the choice
    if not CDM.HasReadableTrigger(display) or not CDM.IsChoice(CDM.ACTIVATION, display.Activation) then
        display.Activation = CDM.ACTIVATION[1]
    end
    if display.ActivationCheck ~= nil and not ConformRuleCheck(display, display.ActivationCheck) then
        display.ActivationCheck = nil
    end
    -- An emptied rule stays Custom, the options warn it can't show the display
    if display.Activation == 'custom' and not display.ActivationCheck then
        display.ActivationCheck = { variable = 'AND', checks = {} }
    end
end

-- All of and Any of need their list, a plain check its trigger
-- Talent checks get their entry list only with fill, so a refused display stays as saved
---@param display CDMDisplay
---@param check any
---@param fill boolean
---@return boolean ok
local function ConformCheck(display, check, fill)
    if type(check) ~= 'table' then return false end

    if CDM.COMBINATIONS[check.variable] then
        if type(check.checks) ~= 'table' then return false end
        for _, sub in ipairs(check.checks) do
            if not ConformCheck(display, sub, fill) then return false end
        end
        return true
    end

    if type(check.trigger) ~= 'number' then return false end
    if check.entries ~= nil then
        -- Talent checks from before PvP talents
        if fill and check.pvp == nil then
            check.pvp = {}
        end
        return type(check.entries) == 'table' and (check.pvp == nil or type(check.pvp) == 'table')
    end
    local trigger = CDM:GetCheckTrigger(display, check.trigger)
    -- A power trigger counted stacks in their own check until Value took any property
    if fill and trigger and trigger.Type == 'power' and check.variable == 'stacks' then
        check.variable = 'value'
    end
    local checks = trigger and CDM:GetTriggerChecks(trigger)
    local def = checks and checks[check.variable]
    if fill and def and def.talents then
        check.entries, check.pvp = {}, {}
    end
    return true
end

-- What no default fills, as dropping a trigger, element or condition moves numbers after it
---@param display table
---@return boolean
local function Repairable(display)
    if not CDM.DISPLAY_TYPES[display.type] then return false end

    if CDM.LAYERED_TYPES[display.type] then
        if type(display.Triggers) ~= 'table' then return false end
        for _, trigger in ipairs(display.Triggers) do
            if type(trigger) ~= 'table' or not CDM.TRIGGER_TEMPLATES[trigger.Type] then return false end
        end
    end
    if type(display.SubRegions) == 'table' then
        -- As far as the conform walks, so a hole can't shift what a condition numbers
        for i = 1, #display.SubRegions do
            local element = display.SubRegions[i]
            if type(element) ~= 'table' or not NRSKNUI.SUBREGION_TEMPLATES[element.type] then return false end
        end
    end
    if type(display.Conditions) == 'table' then
        for _, condition in ipairs(display.Conditions) do
            if type(condition) ~= 'table' or not ConformCheck(display, condition.check, false) then return false end
        end
    end
    return true
end

---Fill in an imported or saved display so nothing reads a missing field, in the WA style
---False only for what can't be filled, as a trigger or condition number would move
---@param display table
---@param id string its key, the name when it has none
---@return boolean ok
function CDM:ConformDisplay(display, id)
    if not Repairable(display) then return false end

    if type(display.name) ~= 'string' then
        display.name = id
    end
    if type(display.uid) ~= 'string' then
        display.uid = self:NewUid()
    end
    if type(display.Enabled) ~= 'boolean' then
        display.Enabled = false
    end
    if type(display.order) ~= 'number' then
        display.order = nil
    end
    if type(display.anchorFrameType) ~= 'string' then
        display.anchorFrameType = 'UIPARENT'
    end
    if type(display.ParentFrame) ~= 'string' then
        display.ParentFrame = 'UIParent'
    elseif display.ParentFrame == NRSKNUI.OLD_CDM_ANCHOR then
        display.ParentFrame = NRSKNUI.CDM_ANCHOR
    end
    -- New displays start on, saves from before it existed stay as they were
    if type(display.anchorFrameParent) ~= 'boolean' then
        display.anchorFrameParent = false
    end
    if not CDM.IsChoice(NRSKNUI.NAMEPLATE_UNITS, display.AnchorUnit) then
        display.AnchorUnit = NRSKNUI.NAMEPLATE_UNITS[1]
    end
    if type(display.Conditions) ~= 'table' then
        display.Conditions = {}
    end
    for _, condition in ipairs(display.Conditions) do
        ConformCheck(display, condition.check, true)
        if type(condition.changes) ~= 'table' then
            condition.changes = {}
        end
    end
    -- YOffset was the distance from the group until a bar kept its own spot too
    if display.MatchWidth and type(display.Position) == 'table' and display.Position.MatchYOffset == nil then
        display.Position.MatchYOffset = display.Position.YOffset
    end
    NRSKNUI:ConformTable(display, { Position = CDM.POSITION_TEMPLATE })

    if CDM.LAYERED_TYPES[display.type] then
        for _, trigger in ipairs(display.Triggers) do
            ConformTrigger(trigger)
        end
        self:ConformActivation(display)
        ConformLook(display)
        NRSKNUI:ConformTable(display, { Load = NRSKNUI.LoadConditions:GetDefaults() })
        NRSKNUI.LoadConditions:Conform(display.Load)
        self:ConformAnimation(display)
        ConformActions(display)
    elseif display.type == 'auragroup' then
        if type(display.Trigger) ~= 'table' then
            display.Trigger = NRSKNUI.AuraTriggers:New()
        end
        local unit = display.Trigger.Unit
        if not NRSKNUI.AuraTriggers:OffersUnit(unit) then
            NRSKNUI:Print(format(L['Aura group "%s" had an unusable unit (%s), so it now watches the player.'], display.name, tostring(unit)))
            display.Trigger.Unit = 'player'
        end
        NRSKNUI:ConformTable(display, CDM.AURA_GROUP_TEMPLATE)
        ConformGrow(display.Layout, CDM.AURA_GROUP_TEMPLATE.Layout.Grow)
        ConformLook(display)
        NRSKNUI:ConformTable(display, { Load = NRSKNUI.LoadConditions:GetDefaults() })
        NRSKNUI.LoadConditions:Conform(display.Load)
        self:ConformAnimation(display)
        display.Actions = nil
    else
        -- A group draws nothing of its own, so a look it carries is dropped
        display.Style = nil
        display.SubRegions = nil
        display.Animation = nil
        display.Actions = nil
        if display.type == 'dynamicgroup' then
            NRSKNUI:ConformTable(display, { Layout = CDM.LAYOUT_TEMPLATE })
            ConformGrow(display.Layout, CDM.LAYOUT_TEMPLATE.Grow)
        end
    end
    return true
end

-- Every display in a payload is reachable from the root and the tree follows the group rules
---@param d table<string, CDMDisplay>
---@param root string
---@return string? error
local function ValidateTree(d, root)
    local uids = {}
    for key, display in pairs(d) do
        if type(key) ~= 'string' or type(display) ~= 'table' or not CDM:ConformDisplay(display, key) then
            return L['The string is damaged.']
        end
        -- A uid twice would match two displays to one, so the second gets its own
        if uids[display.uid] then
            display.uid = CDM:NewUid()
        end
        uids[display.uid] = true
    end

    -- Reads the groups of the others, so only once every display passed
    for key, display in pairs(d) do
        if key == root then
            if display.parent ~= nil then
                return L['The string is damaged.']
            end
        else
            local parent = d[display.parent]
            if not parent or not CDM:HoldsType(parent.type, display.type) then
                return L['The string is damaged.']
            end

            local walk, depth = display, 0
            while walk.parent ~= nil do
                depth = depth + 1
                if depth > MAX_DEPTH then
                    return L['The string is damaged.']
                end
                walk = d[walk.parent]
                if not walk then
                    return L['The string is damaged.']
                end
            end
        end
        CDM:ConformMatchWidth(display, d)
    end
    CDM.ConformAnchors(d)
end

-- Imported sounds keep what makes sense, the rest is dropped
---@param sounds any
---@return table<number, table<string, CDMAuraSound>>?
local function ConformSounds(sounds)
    if type(sounds) ~= 'table' then return nil end

    for spellID, units in pairs(sounds) do
        if type(spellID) ~= 'number' or type(units) ~= 'table' then
            sounds[spellID] = nil
        else
            for unit, entry in pairs(units) do
                if type(entry) ~= 'table' or not NRSKNUI.AuraTriggers:OffersUnit(unit) then
                    units[unit] = nil
                else
                    NRSKNUI:ConformTable(entry, CDM.AURA_SOUND_TEMPLATE)
                    for _, event in ipairs(NRSKNUI.AURA_SOUND_EVENTS) do
                        local sound = entry[event.key]
                        if not CDM.IsChoice(NRSKNUI.SOUND_CHANNELS, sound.Channel) then
                            sound.Channel = CDM.AURA_SOUND_TEMPLATE[event.key].Channel
                        end
                    end
                    -- The game refuses a sound throttled outside 0 to 5
                    entry.Throttle = min(max(entry.Throttle, 0), 5)
                end
            end
            if not next(units) then
                sounds[spellID] = nil
            end
        end
    end
    return next(sounds) and sounds or nil
end

---Read an import string, nil with an error the page can show when it isn't one
---@param text string
---@return CDMImportPayload?
---@return string? error
function CDM:DecodeImport(text)
    -- Base64 has no whitespace, so a string copied in wrapped lines still reads
    text = text:gsub('%s+', '')
    if text == '' then return nil end
    if text:sub(1, #PREFIX) ~= PREFIX then
        return nil, L['This is not a NorskenAuras string.']
    end

    local payload = NRSKNUI:DecodeTable(text:sub(#PREFIX + 1))
    if not payload or type(payload.d) ~= 'table' or type(payload.root) ~= 'string'
        or type(payload.d[payload.root]) ~= 'table' or type(payload._s) ~= 'number' then
        return nil, L['The string is damaged.']
    end
    if payload._s > self.SCHEMA_VERSION then
        return nil, L['This string was made with a newer NorskenAuras; update to import it.']
    end
    if payload._s < self.SCHEMA_VERSION then
        return nil, L['This string was made with an older NorskenAuras and can no longer be imported.']
    end

    local treeError = ValidateTree(payload.d, payload.root)
    if treeError then
        return nil, treeError
    end
    payload.sounds = ConformSounds(payload.sounds)

    return payload
end

-- Match --

-- Which categories differ between a local display and its import
---@param old CDMDisplay
---@param new CDMDisplay
---@param isRoot boolean
---@param matches table<string, string> the local id of every import key both sides have
---@param into table<string, true>
local function Differences(old, new, isRoot, matches, into)
    local sizeCategory = isRoot and 'position' or 'arrangement'
    local function Compare(key)
        if INTERNAL[key] then return end
        if key == 'Style' then
            for styleKey in pairs(SIZE_KEYS) do
                if not Equal(old.Style[styleKey], new.Style[styleKey]) then
                    into[sizeCategory] = true
                end
            end
            for styleKey, value in pairs(old.Style) do
                if not SIZE_KEYS[styleKey] and not Equal(value, new.Style[styleKey]) then
                    into.display = true
                end
            end
            for styleKey in pairs(new.Style) do
                if not SIZE_KEYS[styleKey] and old.Style[styleKey] == nil then
                    into.display = true
                end
            end
        elseif key == 'MatchWidth' then
            -- A group only the import has is always a difference
            local match = MatchHere(new.MatchWidth, matches)
            if old.MatchWidth ~= match or new.MatchWidth and not match then
                into[FieldCategory(key, isRoot)] = true
            end
        elseif key == 'ParentFrame' then
            if old.ParentFrame ~= CDM.MapAnchor(new.ParentFrame, matches) then
                into[FieldCategory(key, isRoot)] = true
            end
        elseif not Equal(old[key], new[key]) then
            into[FieldCategory(key, isRoot)] = true
        end
    end
    for key in pairs(old) do
        Compare(key)
    end
    for key in pairs(new) do
        if old[key] == nil then
            Compare(key)
        end
    end
end

---What importing a payload would do, a match to update or a plain copy
---@param payload CDMImportPayload
---@return CDMImportPlan
function CDM:PlanImport(payload)
    local d, root = payload.d, payload.root
    local count = 0
    for _ in pairs(d) do
        count = count + 1
    end
    local plan = { payload = payload, count = count, matches = {}, added = {}, modified = {}, removed = {}, categories = {} }

    local target = self:GetByUid(d[root].uid)
    if not target or self:Get(target).type ~= d[root].type then
        -- The same uid on another kind of display, so only a copy makes sense
        plan.blocked = target ~= nil
        return plan
    end

    local localByUid = {}
    for _, id in ipairs(CollectSubtree(target, {})) do
        localByUid[self:Get(id).uid] = id
    end
    plan.target = target
    plan.matches[root] = target
    for key, display in pairs(d) do
        local id = key ~= root and localByUid[display.uid]
        if id then
            if self:Get(id).type ~= display.type then
                plan.blocked = true
                return plan
            end
            plan.matches[key] = id
        end
    end

    local matchedLocal = {}
    for key, id in pairs(plan.matches) do
        matchedLocal[id] = key
        local changed = {}
        Differences(self:Get(id), d[key], key == root, plan.matches, changed)
        if next(changed) then
            plan.modified[key] = changed
            for category in pairs(changed) do
                plan.categories[category] = true
            end
        end
        -- A matched display moved to another group
        if key ~= root and plan.matches[d[key].parent] ~= self:Get(id).parent then
            plan.categories.arrangement = true
        end
    end
    for key in pairs(d) do
        if not plan.matches[key] then
            plan.added[#plan.added + 1] = key
        end
    end
    for _, id in ipairs(CollectSubtree(target, {})) do
        if not matchedLocal[id] then
            plan.removed[#plan.removed + 1] = id
        end
    end
    if plan.added[1] then
        plan.categories.newchildren = true
    end
    if plan.removed[1] then
        plan.categories.oldchildren = true
    end

    -- Sibling order changed among displays both sides have
    for key, id in pairs(plan.matches) do
        if CDM.GROUP_TYPES[d[key].type] then
            local newOrder, oldOrder = {}, {}
            for _, childKey in ipairs(PayloadChildren(d, key)) do
                if plan.matches[childKey] then
                    newOrder[#newOrder + 1] = plan.matches[childKey]
                end
            end
            for _, child in ipairs(self:GetChildren(id)) do
                if matchedLocal[child.key] and plan.matches[d[matchedLocal[child.key]].parent] == id then
                    oldOrder[#oldOrder + 1] = child.key
                end
            end
            if not Equal(newOrder, oldOrder) then
                plan.categories.arrangement = true
            end
        end
    end

    return plan
end

-- Apply --

---@param parentId string
local function Renumber(parentId)
    for index, child in ipairs(CDM:GetChildren(parentId)) do
        CDM:Get(child.key).order = index
    end
end

-- An import as new displays at the top level, uids already in use get fresh ones
---@param payload CDMImportPayload
---@return string rootId
local function ImportAsCopy(payload)
    local d, root = payload.d, payload.root
    local store = CDM.db.Displays
    local used = {}
    for _, display in pairs(store) do
        used[display.uid] = true
    end

    local ids = {}
    for key, display in pairs(d) do
        local id = CDM.NextId()
        local copy = CopyTable(display)
        if used[copy.uid] then
            copy.uid = CDM:NewUid()
        end
        used[copy.uid] = true
        store[id] = copy
        ids[key] = id
    end
    for key, id in pairs(ids) do
        local display = store[id]
        display.parent = d[key].parent and ids[d[key].parent]
        display.MatchWidth = MatchHere(display.MatchWidth, ids)
        display.ParentFrame = CDM.MapAnchor(display.ParentFrame, ids)
    end

    store[ids[root]].order = nil
    return ids[root]
end

-- The matched displays updated in place with the picked categories
---@param plan CDMImportPlan
---@param picked table<string, boolean>
local function ImportAsUpdate(plan, picked)
    local d, root = plan.payload.d, plan.payload.root
    local store = CDM.db.Displays
    local sizeCategory = function(key) return key == root and 'position' or 'arrangement' end

    -- Final id of every import key that ends up in the store
    local ids = {}
    for key, id in pairs(plan.matches) do
        ids[key] = id
    end
    if picked.newchildren then
        local byUid = {}
        for _, display in pairs(store) do
            byUid[display.uid] = display
        end
        for _, key in ipairs(plan.added) do
            local id = CDM.NextId()
            local copy = CopyTable(d[key])
            -- Moved out of the group locally, so it stays a separate display
            -- The copy keeps the uid, which the next update finds it by
            local moved = byUid[copy.uid]
            if moved then
                moved.uid = CDM:NewUid()
            end
            store[id] = copy
            ids[key] = id
        end
        for _, key in ipairs(plan.added) do
            local copy = store[ids[key]]
            copy.MatchWidth = MatchHere(copy.MatchWidth, ids)
            copy.ParentFrame = CDM.MapAnchor(copy.ParentFrame, ids)
        end
    end

    for key, id in pairs(plan.matches) do
        local old, new = store[id], d[key]
        local keys = {}
        for field in pairs(old) do
            keys[field] = true
        end
        for field in pairs(new) do
            keys[field] = true
        end
        for field in pairs(keys) do
            if not INTERNAL[field] and field ~= 'Style' and picked[FieldCategory(field, key == root)] then
                -- These hold an import key, so they need the id that key got here
                if field == 'MatchWidth' then
                    old.MatchWidth = MatchHere(new.MatchWidth, ids)
                elseif field == 'ParentFrame' then
                    old.ParentFrame = CDM.MapAnchor(new.ParentFrame, ids)
                else
                    old[field] = Copy(new[field])
                end
            end
        end
        if new.Style then
            local style = picked.display and CopyTable(new.Style) or old.Style
            for sizeKey in pairs(SIZE_KEYS) do
                style[sizeKey] = picked[sizeCategory(key)] and new.Style[sizeKey] or old.Style[sizeKey]
            end
            old.Style = style
        end
    end

    -- The import's tree when Group Arrangement is picked, else new displays join the local one
    local touched = {}
    if picked.arrangement then
        for key, id in pairs(ids) do
            if key ~= root then
                local parentKey = d[key].parent
                -- A group whose new parent was left out moves further up, as staying could close a loop
                while not ids[parentKey] and d[key].type == 'group' do
                    parentKey = d[parentKey].parent
                end
                local parentId = ids[parentKey]
                if parentId then
                    store[id].parent = parentId
                    store[id].order = d[key].order
                    touched[parentId] = true
                end
            end
        end
    elseif picked.newchildren then
        local parentKeys = {}
        for _, key in ipairs(plan.added) do
            parentKeys[d[key].parent] = true
        end
        for parentKey in pairs(parentKeys) do
            local parentId = ids[parentKey]
            touched[parentId] = true
            -- Whole orders first, so a new one fits right after the one before it in the import
            Renumber(parentId)
            local siblings, order = PayloadChildren(d, parentKey), 0
            for _, key in ipairs(siblings) do
                local display = store[ids[key]]
                if not plan.matches[key] then
                    order = order + 1 / (#siblings + 1)
                    display.parent, display.order = parentId, order
                elseif display.parent == parentId then
                    order = display.order
                end
            end
        end
    end

    if picked.oldchildren then
        local removed = CopyTable(plan.removed)
        sort(removed, function(a, b) return CDM:GetDepth(a) > CDM:GetDepth(b) end)
        for _, id in ipairs(removed) do
            if CDM:Get(id) and not (CDM:IsGroup(id) and CDM:GetChildren(id)[1]) then
                touched[store[id].parent or ''] = true
                CDM:Delete(id)
            end
        end
    end

    for parentId in pairs(touched) do
        if store[parentId] then
            Renumber(parentId)
        end
    end

    -- Taking only some parts can leave a width or an animation it can't have where it is now
    for _, id in pairs(ids) do
        local display = store[id]
        CDM:ConformMatchWidth(display, store)
        if CDM.LAYERED_TYPES[display.type] then
            CDM:ConformAnimation(display)
        end
    end
    CDM.ConformAnchors(store)
end

---Add or update displays from a planned import, the caller refreshes what shows
---@param plan CDMImportPlan
---@param mode 'copy'|'update'
---@param picked table<string, boolean> the update categories that were ticked
---@return string rootId
function CDM:ApplyImport(plan, mode, picked)
    -- A sound already set here for the spell stays
    if plan.payload.sounds then
        for spellID, units in pairs(plan.payload.sounds) do
            for unit, entry in pairs(units) do
                if not self:GetAuraSound(spellID, unit) then
                    self:SetAuraSound(spellID, unit, CopyTable(entry))
                end
            end
        end
    end

    local target = plan.target
    if mode == 'update' and target and not plan.blocked then
        ImportAsUpdate(plan, picked)
        -- A newer version of this string defaults to Update next time
        self:Get(target).preferToUpdate = true
        return target
    end
    return ImportAsCopy(plan.payload)
end

-- Installer API --

--[[ Example usage:

*    local state, err = NorskenAurasAPI:CheckImport(importString) -- 'new', 'update' or 'current'
*    NorskenAurasAPI:ImportDisplay(importString, state == 'new' and 'copy' or 'update')
*    NorskenAurasAPI:HasDisplay(uid) -- True while the display with the root's uid is still here

* An update takes what the import page ticks by default, so the user's own size and position stay.
]]

local DEFAULT_PICKED = {}
for _, category in ipairs(CDM.IMPORT_CATEGORIES) do
    DEFAULT_PICKED[category.key] = category.default
end

---Whether a string adds a display, updates the one here or matches it
---@param importString string
---@return 'new'|'update'|'current'|nil state
---@return string? error
function NorskenAurasAPI:CheckImport(importString)
    local payload, err = CDM:DecodeImport(importString)
    if not payload then
        return nil, err
    end

    local plan = CDM:PlanImport(payload)
    if not plan.target or plan.blocked then
        return 'new'
    end

    for category in pairs(plan.categories) do
        if DEFAULT_PICKED[category] then
            return 'update'
        end
    end
    return 'current'
end

---Import as a copy or as an update of the display already here, once out of combat
---@param importString string
---@param mode 'update'|'copy' an update of a string CheckImport calls new imports as a copy
---@return boolean? accepted
---@return string? error
function NorskenAurasAPI:ImportDisplay(importString, mode)
    if mode ~= 'update' and mode ~= 'copy' then
        error(format("NorskenAurasAPI:ImportDisplay mode must be 'update' or 'copy', got %s", tostring(mode)), 2)
    end

    local payload, err = CDM:DecodeImport(importString)
    if not payload then
        return nil, err
    end

    -- Planned once it runs, as the tree can change while combat holds it back
    NRSKNUI:RunWhenSafe(function()
        CDM:ApplyImport(CDM:PlanImport(payload), mode, DEFAULT_PICKED)
        CDM:ApplySettings(Apply.All)
    end)
    return true
end

---Whether a display with this uid is here, without decoding a string
---@param uid string
---@return boolean
function NorskenAurasAPI:HasDisplay(uid)
    return CDM:GetByUid(uid) ~= nil
end
