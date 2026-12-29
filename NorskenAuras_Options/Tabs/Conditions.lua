---@class NorskenAuras
local NRSKNUI = _G.NorskenAuras
---@class CDMModule
local CDM = NRSKNUI:GetModule('CDM')
local Browser = NRSKNUI.CDMBrowser
local Apply = NRSKNUI.Enum.Apply
local Theme = NRSKNUI.Theme
local Kaji = NRSKNUI.Kaji
local L = NRSKNUI.Libs.AL
local rowH = Theme.rowHeight

local GetSpecializationInfoByID = GetSpecializationInfoByID
local setmetatable = setmetatable
local format = string.format
local tconcat = table.concat
local tinsert = table.insert
local tremove = table.remove
local CopyTable = CopyTable
local tonumber = tonumber
local tostring = tostring
local ipairs = ipairs
local select = select
local pairs = pairs
local type = type

local CHECK_ORDER = {
    'active',
    'casting',
    'channeling',
    'notInterruptible',
    'empowering',
    'empowerStage',
    'succeeded',
    'interrupted',
    'failed',
    'onCooldown',
    'onGCD',
    'recharging',
    'waiting',
    'charged',
    'noCharges',
    'usable',
    'noPower',
    'inRange',
    'proc',
    'overridden',
    'remaining',
    'percent',
    'value',
    'count',
    'stacks',
    'voidMeta',
    'collapsingStar',
    'owned',
    'isCurrentSpec',
    'lootSpecID',
    'inHuntZone',
    'preyState',
    'reputation',
    'totalReputation',
    'standing',
    'reputationKind',
    'level',
    'maxLevel',
    'capped',
    'atWar',
    'bonusRep',
    'paragon',
    'paragonReward',
    'enemies',
    'quantity',
    'maxQuantity',
    'earnedThisWeek',
    'weeklyMax',
    'totalEarned',
    'weeklyCapped',
    'seasonCapped',
    'unitRole',
    'bossFight',
    'petDead',
    'petMode',
    'petSpec',
    'pandemic',
    'missing',
    'combat',
    'hasTarget',
    'hasFocus',
    'attackable',
    'classInGroup',
    'spec',
    'talent',
}
local CHECK_NAMES = {
    active = L['Active'],
    casting = L['Casting'],
    channeling = L['Channeling'],
    notInterruptible = L['Non-Interruptible'],
    empowering = L['Empowering'],
    empowerStage = L['Empower Stage'],
    succeeded = L['Succeeded'],
    interrupted = L['Interrupted'],
    failed = L['Failed'],
    onCooldown = L['On Cooldown'],
    onGCD = L['On Global Cooldown'],
    recharging = L['Recharging'],
    waiting = L['Waiting'],
    charged = L['Supercharged'],
    voidMeta = L['In Void Metamorphosis'],
    collapsingStar = L['Collapsing Star Ready'],
    noCharges = L['No Charges Left'],
    usable = L['Usable'],
    noPower = L['Not Enough Resources'],
    inRange = L['In Range'],
    proc = L['Proc Glow'],
    overridden = L['Spell Overridden'],
    remaining = L['Remaining Time'],
    percent = L['Percent'],
    value = L['Value'],
    count = L['Count'],
    stacks = L['Stacks'],
    owned = L['In Bags'],
    isCurrentSpec = L['Is Current Spec'],
    lootSpecID = L['Loot Specialization'],
    inHuntZone = L['In Hunt Zone'],
    preyState = L['Progress State'],
    reputation = L['Reputation'],
    totalReputation = L['Total Reputation'],
    standing = L['Standing'],
    reputationKind = L['Reputation Type'],
    level = L['Level'],
    maxLevel = L['Max Level'],
    capped = L['Capped'],
    atWar = L['At War'],
    bonusRep = L['Bonus Reputation Gain'],
    paragon = L['Is Paragon Reputation'],
    paragonReward = L['Paragon Reward Pending'],
    enemies = L['Enemies Counted'],
    quantity = L['Quantity'],
    maxQuantity = L['Max Quantity'],
    earnedThisWeek = L['Earned This Week'],
    weeklyMax = L['Weekly Max'],
    totalEarned = L['Earned This Season'],
    weeklyCapped = L['Capped This Week'],
    seasonCapped = L['Capped This Season'],
    unitRole = L['Unit Role'],
    bossFight = L['Boss Fight'],
    petDead = L['Pet Dead'],
    petMode = L['Pet Mode'],
    petSpec = L['Pet Specialization'],
    combat = L['In Combat'],
    hasTarget = L['Has Target'],
    hasFocus = L['Has Focus'],
    attackable = L['Attackable Target'],
    classInGroup = L['Class in Group'],
    spec = L['Specialization'],
    talent = L['Talent'],
}
-- An aura's checks are states of the aura, worded as such in the If list and in a condition's title.
local AURA_CHECK_NAMES = {
    active = L['Is Up'],
    pandemic = L['In Pandemic'],
    missing = L['Is Missing']
}
local AURA_TITLES = {
    active = L['While %s is up'],
    pandemic = L['While %s is in pandemic'],
    missing = L['While %s is missing']
}
-- Strings, since a dropdown option can't carry false as its value.
local BOOLEAN = {
    { value = 'true',  text = L['True'] },
    { value = 'false', text = L['False'] },
}
-- Values a select check picks from, by its def.options; specs build on first use, like the CDM Strings page's.
local SELECT_OPTIONS = setmetatable({
    class = {},
    role = {
        { value = 'TANK',    text = L['Tank'] },
        { value = 'HEALER',  text = L['Healer'] },
        { value = 'DAMAGER', text = L['DPS'] },
    },
    preyState = {
        { value = Enum.PreyHuntProgressState.Cold,  text = L['Cold'] },
        { value = Enum.PreyHuntProgressState.Warm,  text = L['Warm'] },
        { value = Enum.PreyHuntProgressState.Hot,   text = L['Hot'] },
        { value = Enum.PreyHuntProgressState.Final, text = L['Final'] },
    },
}, {
    __index = function(options, key)
        if key ~= 'spec' then return end
        local specs = {}
        for _, class in ipairs(NRSKNUI:GetClassSpecs()) do
            for _, spec in ipairs(class.specs) do
                local text = format('|T%s:0:0:0:0:64:64:5:59:5:59|t %s', spec.icon, spec.name)
                specs[#specs + 1] = { value = spec.id, text = NRSKNUI:ColorTextByClass(text, class.file) }
            end
        end
        options.spec = specs
        return specs
    end,
})
for _, token in ipairs(CLASS_SORT_ORDER) do
    local name = LOCALIZED_CLASS_NAMES_MALE[token] or token
    SELECT_OPTIONS.class[#SELECT_OPTIONS.class + 1] = { value = token, text = NRSKNUI:ColorTextByClass(name, token) }
end

SELECT_OPTIONS.reputationKind = {
    { value = 'standard',   text = L['Standard'] },
    { value = 'friendship', text = L['Friendship'] },
    { value = 'renown',     text = L['Renown'] },
}

-- A faction's eight reactions, Hated to Exalted
SELECT_OPTIONS.standing = {}
for reaction = 1, MAX_REPUTATION_REACTION do
    SELECT_OPTIONS.standing[reaction] = { value = reaction, text = CDM.StandingLabel(reaction) }
end

SELECT_OPTIONS.petMode = {}
for _, state in ipairs(CDM.PET_STATES) do
    if state ~= 'dead' then
        SELECT_OPTIONS.petMode[#SELECT_OPTIONS.petMode + 1] = { value = state, text = CDM.PET_STATE_NAMES[state] }
    end
end

-- The game names the pet specs in the player's language, 0 is the trigger's Any
SELECT_OPTIONS.petSpec = {}
for _, specID in ipairs(CDM.PET_SPECS) do
    if specID ~= 0 then
        SELECT_OPTIONS.petSpec[#SELECT_OPTIONS.petSpec + 1] = { value = specID, text = select(2, GetSpecializationInfoByID(specID)) }
    end
end

local OPERATORS = NRSKNUI.OPERATOR_OPTIONS
-- A curve steps at its point, so a value is either below it or at it and up.
local CURVE_OPERATORS = { OPERATORS[1], OPERATORS[4] }
local SELECT_OPERATORS = { OPERATORS[3], OPERATORS[6] }
-- Number checks with a slider; the rest type their number.
local CHECK_RANGES = {
    remaining = { min = -50, max = 500, step = 0.1 },
    percent   = { min = 0, max = 100, step = 1 },
}
local SUB_NAMES = { text = L['Text'], border = L['Border'], glow = L['Glow'], tick = L['Tick'] }
local TALENT_SECTIONS = {
    main = L['Class & Spec Talents'], apex = L['Apex Talents'], hero = L['Hero Talents'], pvp = L['PvP Talents'],
}
local REMOVE = 'remove'
local RULE_CHECKS = { active = true } -- All a Custom activation rule reads
local MAX_DEPTH = 3
local INDENT = 16
local MIN_LIGHT = 0.35 -- a colour value in a condition's title is lifted to at least this brightness

---@class CDMConditionPropertyOption
---@field key string
---@field text string
---@field kind string which widget sets its value
---@field only string? the one display type that has it
---@field noText boolean? not on text displays
---@field noTexture boolean? not on texture displays
---@field up boolean? an aura's While Up check can put it on the aura's button
---@field pandemic boolean? the same for In Pandemic
---@field auraOnly boolean? no other check can
---@field missing boolean? a lone aura's While Missing check can put it on its placeholder
---@field whole boolean? on the display's own frame, so any check can put it on a lone aura too
---@field auraGroup boolean? on an aura group trigger's own buttons
---@field stacksOnly boolean? only while the bar shows stacks

---@type CDMConditionPropertyOption[]
local PROPERTIES = {
    { key = 'auraIcon',        text = L['Aura Icon'],               kind = 'bool',  up = true,       auraOnly = true, only = 'icon' },
    { key = 'auraTexture',     text = L['Aura Icon Texture'],       kind = 'icon',  up = true,       auraOnly = true, only = 'icon' },
    { key = 'auraColor',       text = L['Aura Icon Color'],         kind = 'color', up = true,       auraOnly = true, only = 'icon' },
    { key = 'auraDesaturate',  text = L['Aura Icon Desaturate'],    kind = 'bool',  up = true,       auraOnly = true, only = 'icon' },
    { key = 'auraSwipe',       text = L['Aura Icon Swipe'],         kind = 'bool',  up = true,       auraOnly = true, only = 'icon' },
    { key = 'auraInverse',     text = L['Aura Icon Inverse Swipe'], kind = 'bool',  up = true,       auraOnly = true, only = 'icon' },
    { key = 'fillOverlay',     text = L['Fill Overlay'],            kind = 'color', up = true,       auraOnly = true, only = 'bar' },
    { key = 'missingOverlay',  text = L['Missing Overlay'],         kind = 'color', up = true,       auraOnly = true, only = 'bar' },
    { key = 'barOverlay',      text = L['Bar Overlay'],             kind = 'color', up = true,       auraOnly = true, only = 'bar' },
    { key = 'pandemicColor',   text = L['Pandemic Border'],         kind = 'color', pandemic = true, auraOnly = true, auraGroup = true },
    { key = 'desaturate',      text = L['Desaturate'],              kind = 'bool',  noText = true,   missing = true },
    { key = 'color',           text = L['Icon Color'],              kind = 'color', noText = true,   missing = true, noTexture = true },
    { key = 'color',           text = L['Color'],                   kind = 'color', only = 'texture', missing = true },
    { key = 'texture',         text = L['Texture'],                 kind = 'texture', only = 'texture' },
    { key = 'mirror',          text = L['Mirror'],                  kind = 'bool',  only = 'texture' },
    { key = 'rotation',        text = L['Rotation'],                kind = 'rotation', only = 'texture' },
    { key = 'show',            text = L['Show Display'],            kind = 'bool',  whole = true },
    { key = 'alpha',           text = L['Alpha'],                   kind = 'alpha', missing = true, whole = true },
    { key = 'swipe',           text = L['Show Swipe'],              kind = 'bool',  only = 'icon' },
    { key = 'inverse',         text = L['Inverse Swipe'],           kind = 'bool',  only = 'icon' },
    { key = 'edge',            text = L['Show Edge'],               kind = 'bool',  only = 'icon' },
    { key = 'swipeColor',      text = L['Swipe Color'],             kind = 'color', only = 'icon' },
    { key = 'barColor',        text = L['Bar Color'],               kind = 'color', only = 'bar' },
    { key = 'maxStacks',       text = L['Max Stacks'],              kind = 'stacks', only = 'bar', stacksOnly = true, whole = true },
    { key = 'backgroundColor', text = L['Background Color'],        kind = 'color', only = 'bar',  missing = true },
    { key = 'sound',           text = L['Play Sound'],              kind = 'sound', whole = true },
}
-- Added to the saved position, so a mover drag keeps working underneath.
local OFFSETS = {
    { key = 'xOffset', text = L['X Offset'], kind = 'offset', whole = true },
    { key = 'yOffset', text = L['Y Offset'], kind = 'offset', whole = true },
}

local condOpen = {} -- [display uid][index] = open, for the session; a uid is never reused, unlike an id

-- what a new change starts at, by its kind (colours make their own table each time)
local DEFAULT_VALUES = { bool = true, alpha = 0.5, fontSize = 20, stacks = 10, offset = 0, text = '%p', texture = CDM.TEXTURE_STYLE_TEMPLATE.Texture, rotation = 0 }

---@class NRSKNUI.CDMConditionsTab
local ConditionsTab = {}
NRSKNUI.CDMConditionsTab = ConditionsTab
ConditionsTab.SELECT_OPTIONS = SELECT_OPTIONS -- The Loot Specialization trigger picks from the same spec list
-- A durability trigger's Show At Value picks as a Percent check does
ConditionsTab.PERCENT_RANGE = CHECK_RANGES.percent

---@param index number
---@return string
local function AuraGroupTriggerTitle(index)
    return format(L['Trigger %d'], index)
end

---Every property a change can set on this icon, its sub elements included.
---@param display table
---@return table[] list, table<string, table> byKey
local function PropertyList(display)
    local list, byKey = {}, {}
    local function add(entry)
        list[#list + 1] = entry
        byKey[entry.key] = entry
    end
    local kind = display.type
    local auraGroup = kind == 'auragroup'
    if not (CDM.LAYERED_TYPES[kind] or auraGroup) then
        for _, entry in ipairs(OFFSETS) do
            add(entry)
        end
        return list, byKey
    end

    if auraGroup then
        for _, entry in ipairs(PROPERTIES) do
            if entry.auraGroup then
                add(entry)
            end
        end
    else
        -- Max Stacks only means something on a bar counting an aura's stacks
        local stacksBar = false
        for _, trigger in ipairs(display.Triggers) do
            if trigger.Type == 'aura' and trigger.BarMode == 'stacks' then
                stacksBar = true
            end
        end

        for _, entry in ipairs(PROPERTIES) do
            local onType = not entry.only or entry.only == kind
            local off = entry.noText and kind == 'text' or entry.noTexture and kind == 'texture' or entry.stacksOnly and not stacksBar
            if onType and not off then
                add(entry)
            end
        end
    end
    -- a dynamic group owns its icons' slots
    if not CDM:IsDynamic(display.parent) then
        for _, entry in ipairs(OFFSETS) do add(entry) end
    end

    local counts = {}
    for n, element in ipairs(display.SubRegions) do
        counts[element.type] = (counts[element.type] or 0) + 1
        local name = kind == 'text' and L['Text'] or format('%s %d', SUB_NAMES[element.type] or element.type, counts[element.type])
        -- An overlay holds glows and texts but never a border, as borders belong to the icon's frame
        local onAura = element.type == 'glow' or element.type == 'text'
        local onPlaceholder = element.type == 'border' or element.type == 'text' -- A glow would show around the aura too
        if auraGroup and onAura then
            add({ key = 'sub.' .. n .. '.visible', text = format(L['%s Visible'], name), kind = 'bool', up = true, pandemic = element.type == 'glow', auraOnly = true })
            if element.type == 'text' then
                add({ key = 'sub.' .. n .. '.color', text = format(L['%s Color'], name), kind = 'color', up = true, auraOnly = true })
            end
        elseif not auraGroup then
            -- Under an aura's check the change puts the element on its overlay and says so
            add({ key = 'sub.' .. n .. '.visible', text = format(L['%s Visible'], name), overlayText = format(L['%s on Overlay'], name), kind = 'bool', up = onAura, pandemic = element.type == 'glow', missing = onPlaceholder })
            if element.type ~= 'glow' then
                add({ key = 'sub.' .. n .. '.color', text = format(L['%s Color'], name), overlayText = format(L['%s Color on Overlay'], name), kind = 'color', up = onAura, missing = onPlaceholder, curve = element.type == 'text' })
            end
            if element.type == 'text' then
                add({ key = 'sub.' .. n .. '.fontSize', text = format(L['%s Font Size'], name), kind = 'fontSize' })
                -- A text display's one text would read 'Text Display Text'
                add({ key = 'sub.' .. n .. '.text', text = kind == 'text' and L['Display Text'] or format(L['%s Display Text'], name), kind = 'text' })
            end
        end
    end
    return list, byKey
end

---@param entry table
---@param variable string?
---@param def table? the check's definition
---@return boolean
local function Allowed(entry, variable, def, loneAura)
    -- a lone aura is only ever its button, which only its own checks reach; anything else gets the whole display
    if loneAura and not (def and (def.secret or def.curve)) then
        return entry.whole == true
    end
    if def and def.curve then
        return entry.curve == true
    end
    if not (def and def.secret) then
        return not entry.auraOnly
    end
    if variable == 'pandemic' then
        return entry.pandemic == true
    end
    if variable == 'missing' then
        return entry.missing == true
    end
    return entry.up == true
end

---@param entry table
---@return any
local function DefaultValue(entry)
    if entry.kind == 'color' then
        return entry.pandemic and entry.auraOnly and { 1, 0.25, 0.25, 1 } or { 1, 1, 1, 1 }
    end
    return DEFAULT_VALUES[entry.kind]
end

---@param display table
---@param check table
---@return table? trigger, table? def
local function CheckDef(display, check)
    local trigger = CDM:GetCheckTrigger(display, check.trigger)
    local checks = trigger and CDM:GetTriggerChecks(trigger)
    return trigger, checks and checks[check.variable]
end

---The curve check a top All of holds beside its spec and talent checks; the condition only colours what that check would.
---@param display table
---@param check table
---@return table? part
local function CurvePart(display, check)
    if check.variable ~= 'AND' then return nil end

    for _, sub in ipairs(check.checks) do
        local _, def = CheckDef(display, sub)
        if def and def.curve then
            return sub
        end
    end
end

---Whether the game decides this check out of our sight (an aura's own checks, the colour curves), so nothing knows if it matched.
---Only the top check counts or the curve check its All of holds.
---@param display table
---@param check table
---@return boolean
local function GameDecided(display, check)
    local _, def = CheckDef(display, CurvePart(display, check) or check)
    return def ~= nil and (def.secret == true or def.curve == true)
end

---@param trigger table?
---@param skipSecret boolean? inside a combination, where an aura's checks can't be combined
---@param skipCurve boolean? inside a combination with no room for a curve check
---@param only table<string, boolean>? the checks allowed, on a group or beside a curve check
---@return table[] options, string? first
local function CheckOptions(trigger, skipSecret, skipCurve, only)
    local checks = trigger and CDM:GetTriggerChecks(trigger)
    local options, first = {}, nil
    for _, key in ipairs(CHECK_ORDER) do
        local def = checks and checks[key]
        if def and not (skipSecret and def.secret) and not (skipCurve and def.curve) and not (only and not only[key]) and not (key == 'missing' and not trigger.Placeholder)
            and not (key == 'charged' and not CDM.CHARGED_POWER[trigger.PowerType])
            and not ((key == 'voidMeta' or key == 'collapsingStar') and trigger.PowerType ~= CDM.SOULS)
            and not (key == 'unitRole' and trigger.Event ~= 'unitDied')
            and not (key == 'bossFight' and trigger.Event == 'unitDied') then
            options[#options + 1] = { value = key, text = def.secret and AURA_CHECK_NAMES[key] or CHECK_NAMES[key] }
            first = first or key
        end
    end
    return options, first
end

---A condition's header: '5. [icon] Blade of Justice On Cooldown' or '5. While [icon] Art of War is up', its changes as the summary.
---@param index number
---@param condition table
---@param byKey table<string, table>
---@param display table
---@param triggerChip fun(index: number, trigger: table): string
---@return string title, string? summary
local function Title(index, condition, byKey, display, triggerChip)
    local check = condition.check
    local trigger, def = CheckDef(display, check)
    local name = CHECK_NAMES[check.variable]
    local ifText
    if CDM.COMBINATIONS[check.variable] then
        ifText = format('%s (%d)', check.variable == 'AND' and L['All of'] or L['Any of'], #check.checks)
    elseif def and def.secret and trigger then
        ifText = format(AURA_TITLES[check.variable], triggerChip(check.trigger, trigger))
    elseif def and name then
        if def.type == 'number' then
            name = format('%s %s %s', name, check.op or '<', tostring(check.value or 0))
        elseif def.type == 'bool' and check.value == false then
            name = format(L['Not %s'], name)
        elseif def.type == 'select' then
            for _, option in ipairs(SELECT_OPTIONS[def.options]) do
                if option.value == check.value then
                    name = format(check.op == '~=' and '%s ~= %s' or '%s: %s', name, option.text)
                    break
                end
            end
            if def.talents then
                local picks = 0
                for _ in pairs(check.entries) do
                    picks = picks + 1
                end
                for _ in pairs(check.pvp) do
                    picks = picks + 1
                end
                name = format(L['%s (%d picked)'], name, picks)
            end
        end
        ifText = check.trigger > 0 and trigger and format('%s %s', triggerChip(check.trigger, trigger), name) or name
    end
    local title = ifText and format('%d. %s', index, ifText) or format('%d.', index)

    local secret = def ~= nil and def.secret == true
    local names = {}
    for _, change in ipairs(condition.changes) do
        local entry = change.property and byKey[change.property]
        local value = change.value
        local text = entry and (secret and check.variable ~= 'missing' and entry.overlayText or entry.text)
        if entry and entry.overlayText and secret and entry.kind == 'bool' then
            names[#names + 1] = value ~= false and text or format('%s %s', text, L['OFF'])
        elseif entry and entry.kind == 'bool' then
            names[#names + 1] = format('%s %s', text, value ~= false and L['ON'] or L['OFF'])
        elseif entry and entry.kind == 'color' and type(value) == 'table' then
            local r, g, b = value[1] or 1, value[2] or 1, value[3] or 1
            -- The name is drawn in the colour, lifted toward white just enough to read on the dark header when it's very dark.
            local light = 0.299 * r + 0.587 * g + 0.114 * b
            if light < MIN_LIGHT then
                local lift = (MIN_LIGHT - light) / (1 - light)
                r, g, b = r + (1 - r) * lift, g + (1 - g) * lift, b + (1 - b) * lift
            end
            names[#names + 1] = format('|cff%02x%02x%02x%s|r', r * 255, g * 255, b * 255, text)
        elseif entry and entry.kind == 'text' and type(value) == 'string' then
            names[#names + 1] = format('%s "%s"', text, value)
        elseif entry and value ~= nil and type(value) ~= 'table' then
            names[#names + 1] = format('%s %s', text, tostring(value))
        elseif entry then
            names[#names + 1] = text
        end
    end
    return title, names[1] and tconcat(names, ', ') or nil
end

---Every check a condition line can use, grouped under the trigger it reads.
---@param display table
---@param triggerTitle fun(index: number, trigger: table): string
---@param depth number how deep inside combinations the line sits
---@param removable boolean
---@param parent table? the combination the line is part of
---@param own table? the part the line edits, nil for a new one
---@param rule boolean? a Custom activation rule, which only reads the triggers' Active
---@return table[]
local function IfOptions(display, triggerTitle, depth, removable, parent, own, rule)
    -- a top All of takes one curve check while its other parts are spec and talent checks, which the curve is built from
    local curveSlot, besideCurve = parent ~= nil and depth == 1 and parent.variable == 'AND', false
    if curveSlot then
        for _, sub in ipairs(parent.checks) do
            local _, def = CheckDef(display, sub)
            if sub ~= own and def and def.curve then
                besideCurve = true
            elseif sub ~= own and not (sub.trigger == -1 and CDM.GROUP_CHECKS[sub.variable]) then
                curveSlot = false
            end
        end
    end
    curveSlot = curveSlot and not besideCurve

    local options = {}
    if depth < MAX_DEPTH and not (parent and CurvePart(display, parent)) then
        options[1] = { value = 'header:combinations', text = L['Combinations'], header = true }
        options[2] = { value = 'AND', text = L['All of'] }
        -- an Any of can't hold the curve check this All of has
        if not (own and CurvePart(display, own)) then
            options[3] = { value = 'OR', text = L['Any of'] }
        end
    end
    local group = not CDM.LAYERED_TYPES[display.type]
    local only = rule and RULE_CHECKS or (group or besideCurve) and CDM.GROUP_CHECKS or nil
    local function addGroup(index, trigger, title, allowed)
        local checks = CheckOptions(trigger, depth > 0 or rule, depth > 0 and not curveSlot, allowed)
        if not checks[1] then return end
        options[#options + 1] = { value = 'header:' .. index, text = title, header = true }
        for _, option in ipairs(checks) do
            options[#options + 1] = { value = index .. ':' .. option.value, text = option.text }
        end
    end
    if not group then
        for index, trigger in ipairs(display.Triggers) do
            addGroup(index, trigger, triggerTitle(index, trigger), only)
        end
    elseif display.type == 'auragroup' then
        -- Its triggers' checks style their own buttons, so the group's limits don't reach them
        for index = 1, NRSKNUI:CountTriggerBranches(display.Trigger) do
            addGroup(index, CDM.AURA_GROUP_BRANCH, triggerTitle(index, CDM.AURA_GROUP_BRANCH), nil)
        end
    end
    if not (group or rule) then
        addGroup(0, CDM.GLOBAL_TRIGGER, L['Global Conditions'], only)
    end
    if not rule then
        addGroup(-1, CDM.GROUP_TRIGGER, L['Player/Unit Conditions'], only)
    end
    if removable then options[#options + 1] = { value = REMOVE, text = L['Remove'], color = Theme.error, action = true } end
    return options
end

---Point a check at an If option; a plain check turned into a combination becomes its first part.
---@param display table
---@param check table
---@param value string
local function SetCheck(display, check, value)
    if CDM.COMBINATIONS[value] then
        if not CDM.COMBINATIONS[check.variable] then
            local _, def = CheckDef(display, check)
            check.checks = {}
            if def and not def.secret and not (def.curve and value ~= 'AND') then
                check.checks[1] = {
                    trigger = check.trigger, variable = check.variable, op = check.op, value = check.value,
                    entries = check.entries, pvp = check.pvp,
                }
            end
            check.trigger, check.op, check.value, check.entries, check.pvp = nil, nil, nil, nil, nil
        end
        check.variable = value
        return
    end

    local triggerIndex, variable = value:match('^(%-?%d+):(.+)$')
    check.trigger, check.variable, check.checks = tonumber(triggerIndex), variable, nil
    local _, def = CheckDef(display, check)
    check.entries = def and def.talents and {} or nil
    check.pvp = def and def.talents and {} or nil
    if def and def.type == 'number' then
        check.op, check.value = '<', 3
    elseif def and def.type == 'select' then
        local spec = def.options == 'spec' and NRSKNUI.MySpec.id
        check.op, check.value = nil, spec or SELECT_OPTIONS[def.options][1].value
    else
        check.op, check.value = nil, true
    end
end

---The value half of a check's line: True/False, or an operator and a number.
---@param row table
---@param check table
---@param def table
---@param onChange fun()
local function ValueControls(row, check, def, onChange)
    if def.type == 'select' then
        if def.negatable then
            row:Dropdown(nil, {
                width = 0.15,
                options = SELECT_OPERATORS,
                value = check.op or '==',
                callback = function(value)
                    check.op = value
                    onChange()
                end,
            })
        end
        row:Dropdown(nil, {
            width = def.negatable and 0.35 or 0.5,
            options = SELECT_OPTIONS[def.options],
            value = check.value,
            callback = function(value)
                check.value = value
                onChange()
            end,
        })
    elseif def.type == 'number' then
        row:Dropdown(nil, {
            width = 0.15,
            options = def.curve and CURVE_OPERATORS or OPERATORS,
            value = check.op or '<',
            callback = function(value)
                check.op = value
                onChange()
            end,
        })
        local range = CHECK_RANGES[check.variable]
        if range then
            row:Slider(nil, {
                width = 0.35,
                min = range.min,
                max = range.max,
                step = range.step,
                value = tonumber(check.value) or 0,
                callback = function(value)
                    check.value = value
                    onChange()
                end,
            })
        else
            row:EditBox(nil, {
                width = 0.35,
                value = tostring(check.value or 0),
                callback = function(text)
                    check.value = tonumber(text) or 0
                    onChange()
                end,
            })
        end
    else
        row:Dropdown(nil, {
            width = 0.5,
            options = BOOLEAN,
            value = tostring(check.value ~= false),
            callback = function(value)
                check.value = value == 'true'
                onChange()
            end,
        })
    end
end

-- One check's line, then its parts on a combination and an empty line to add another
---@param builder CDMIfBuilder
---@param check table
---@param onChange fun() applies a value edit
---@param depth number
---@param label string?
---@param parent table? the combination it's part of, which Remove takes it out of
---@param subIndex number?
local function IfLine(builder, check, onChange, depth, label, parent, subIndex)
    local card, display, triggerTitle, Edit = builder.card, builder.display, builder.triggerTitle, builder.edit
    local _, def = CheckDef(display, check)
    local combination = CDM.COMBINATIONS[check.variable]

    local row = card:Row(rowH, nil, depth * INDENT)
    row:Dropdown(label, {
        width = 0.5,
        tooltip = def and def.secret and (check.variable == 'missing' and L["The game hides whether an aura is up, so this check can't be combined with others and only changes the placeholder."]
                or L["The game hides whether an aura is up, so this check can't be combined with others and only changes the aura's own button."])
            or def and def.curve and (check.variable == 'stacks' and L["The game reads this in combat, so it only colors a text showing this aura's %s and only combines with spec and talent checks."]
                or L["The game reads this in combat, so it only colors a text showing this trigger's %p and only combines with spec and talent checks."]) or nil,
        options = IfOptions(display, triggerTitle, depth, parent ~= nil, parent, check, builder.rule),
        value = combination and check.variable or (check.trigger and check.variable and check.trigger .. ':' .. check.variable) or nil,
        callback = function(value)
            Edit(function()
                if value == REMOVE then
                    tremove(parent.checks, subIndex)
                else
                    SetCheck(display, check, value)
                end
            end)
        end,
    })
    if def and not def.secret then
        -- A talent tree is per spec, so a new spec starts a new pick
        ValueControls(row, check, def, def.talents and function() Edit(function() check.entries, check.pvp = {}, {} end) end or onChange)
    end
    if def and def.talents then
        local width = card.real and card.real.content and card.real.content:GetWidth() or 0
        -- The card hasn't been laid out yet
        if width <= 0 then
            width = 400
        end
        width = width - card.page.gui.theme.sectionIndent - depth * INDENT
        for _, section in ipairs(Kaji.TalentTreeSections(check.value)) do
            card:Separator(TALENT_SECTIONS[section], { useLabel = true, centered = true, height = 20, spacing = 10, inSection = true })
            card:Row(Kaji.TalentTreeHeight(check.value, width, section), nil, depth * INDENT):Widget('TalentTree', nil, {
                width = 1,
                specID = check.value,
                section = section,
                entries = section == 'pvp' and check.pvp or check.entries,
                onChange = onChange,
            })
        end
    end
    if not combination then return end

    local join = check.variable == 'AND' and L['and %s'] or L['or %s']
    local joinWord = check.variable == 'AND' and L['and'] or L['or']
    for i, sub in ipairs(check.checks) do
        local subTrigger = sub.trigger and sub.trigger > 0 and CDM:GetCheckTrigger(display, sub.trigger)
        local title = subTrigger and triggerTitle(sub.trigger, subTrigger)
        local subLabel = title
        if i > 1 then
            subLabel = title and format(join, title) or joinWord
        end
        IfLine(builder, sub, onChange, depth + 1, subLabel, check, i)
    end

    card:Row(rowH, nil, (depth + 1) * INDENT):Dropdown(check.checks[1] and joinWord or nil, {
        width = 0.5,
        options = IfOptions(display, triggerTitle, depth + 1, false, check, nil, builder.rule),
        callback = function(value)
            Edit(function()
                local sub = {}
                SetCheck(display, sub, value)
                tinsert(check.checks, sub)
            end)
        end,
    })
end
ConditionsTab.IfLine = IfLine -- The Trigger tab builds a Custom activation rule with it

-- This card is gone by the pick, so each one applies the display on its own
---@param key string
---@param change table
---@param style NorskenCore.IconStyle?
local function BrowseValue(key, change, style)
    local before, id = change.value, Browser.currentKey
    local function SetValue(texture)
        change.value = texture
        CDM:ApplySettings(Apply.All, id)
    end
    Browser:Open(key, {
        value = before,
        style = style,
        apply = SetValue,
        restore = function(quiet)
            change.value = before
            if not quiet then
                CDM:ApplySettings(Apply.All, id)
            end
        end,
    })
end

---@param row table
---@param entry table
---@param change table
---@param set fun(value: any)
---@param edit fun(fn: fun())
---@param style NorskenCore.IconStyle the display's, a texture is drawn with it
---@param panel KajiGUISidePanelConfig? a text value's code panel
local function ValueWidget(row, entry, change, set, edit, style, panel)
    if entry.kind == 'bool' then
        local on = change.value ~= false
        row:Checkbox(on and L['ON'] or L['OFF'], {
            width = 0.5,
            value = on,
            callback = function(checked) edit(function() change.value = checked end) end,
        })
    elseif entry.kind == 'icon' then
        Browser:IconBox(row, L['Icon'], {
            tooltip = L['An icon file ID or an atlas name.'],
            value = change.value,
            callback = function(icon) edit(function() change.value = icon end) end,
            onClick = function()
                BrowseValue(Browser.ICONS, change)
            end,
        })
    elseif entry.kind == 'color' then
        row:ColorPicker(L['Color'], {
            width = 0.5,
            value = change.value,
            callback = function(r, g, b, a) set({ r, g, b, a }) end,
        })
    elseif entry.kind == 'alpha' then
        row:Slider(L['Alpha'], {
            width = 0.5,
            min = 0,
            max = 1,
            step = 0.05,
            value = change.value,
            callback = set,
        })
    elseif entry.kind == 'offset' then
        row:Slider(L['Offset'], {
            width = 0.5,
            min = -500,
            max = 500,
            step = 1,
            value = change.value,
            callback = set,
        })
    elseif entry.kind == 'texture' then
        row:EditBox(L['Texture'], {
            width = 'fill',
            tooltip = L['A file ID, a file path or an atlas name.'],
            notice = NRSKNUI.CDMDisplayTab.ArtNotice(change.value),
            value = change.value,
            callback = function(text)
                -- An empty box goes back to what a new change starts at
                edit(function() change.value = text ~= '' and text or DEFAULT_VALUES.texture end)
            end,
        })
        local look = CopyTable(style)
        look.Texture = change.value
        Browser:Picture(row, {
            style = look,
            onClick = function()
                BrowseValue(Browser.TEXTURES, change, look)
            end,
        })
    elseif entry.kind == 'rotation' then
        row:Slider(L['Rotation'], {
            width = 0.5,
            min = 0,
            max = 360,
            step = 1,
            value = change.value,
            callback = set,
        })
    elseif entry.kind == 'fontSize' then
        row:Slider(L['Size'], {
            width = 0.5,
            min = 6,
            max = 72,
            step = 1,
            value = change.value,
            callback = set,
        })
    elseif entry.kind == 'stacks' then
        row:Slider(L['Max Stacks'], {
            width = 0.5,
            min = 1,
            max = 100,
            step = 1,
            value = change.value,
            callback = set,
        })
    elseif entry.kind == 'text' then
        row:EditBox(L['Display Text'], {
            width = 0.5,
            value = change.value or '',
            panel = panel,
            callback = function(text) edit(function() change.value = text end) end,
        })
    elseif entry.kind == 'sound' then
        row:Dropdown(L['Sound'], {
            width = 0.5,
            media = 'sound',
            searchable = true,
            value = change.value or 'None',
            callback = function(value) edit(function() change.value = value end) end,
        })
    end
end

---The Conditions tab for one icon.
---@param page table
---@param id string
---@param apply fun(part: NorskenCore.Apply)
---@param triggerTitle fun(index: number, trigger: table): string
---@param triggerChip fun(index: number, trigger: table): string the trigger's icon and name, which names the layer it draws
function ConditionsTab:Build(page, id, apply, triggerTitle, triggerChip)
    local display = CDM:Get(id)
    -- Page.lua only opens a tab on a display that exists
    ---@cast display -nil
    local conditions = display.Conditions
    -- An aura group's triggers are numbered branches with no name of their own
    if display.type == 'auragroup' then
        triggerTitle, triggerChip = AuraGroupTriggerTitle, AuraGroupTriggerTitle
    end
    -- only ever alone: beside other triggers it's an overlay (NormalizeAuraTypes)
    local first = display.Triggers and display.Triggers[1]
    local loneAura = first ~= nil and (first.Type == 'aura' or first.Type == 'special')
    condOpen[display.uid] = condOpen[display.uid] or {}
    local opened = condOpen[display.uid]

    local firstCheck
    if CDM.LAYERED_TYPES[display.type] then
        for index, trigger in ipairs(display.Triggers) do
            local _, variable = CheckOptions(trigger)
            if variable and not firstCheck then
                firstCheck = { trigger = index, variable = variable, value = true }
            end
        end
    else
        firstCheck = { trigger = -1, variable = 'spec', value = NRSKNUI.MySpec.id }
    end

    page:Card(L['Conditions'], 'all'):Rebuild(function(card)
        -- a list edit changes what the display reads, so it builds again
        local function Edit(fn)
            fn()
            apply(Apply.All)
            card:Rebuild()
        end

        local properties, byKey = PropertyList(display)
        local builder = { card = card, display = display, triggerTitle = triggerTitle, edit = Edit } ---@type CDMIfBuilder

        for index, condition in ipairs(conditions) do
            local check = condition.check
            local trigger, def = CheckDef(display, check)
            local secret = def ~= nil and def.secret == true
            -- an All of with a curve check reaches only what that check can colour
            local decider = CurvePart(display, check) or check
            local _, deciderDef = CheckDef(display, decider)
            -- Else If needs to know whether the one above matched, which the game keeps to itself for these
            local above = index > 1 and conditions[index - 1].check
            local noElseIf = above and (GameDecided(display, check) or GameDecided(display, above))
            local linked = condition.linked and above and not noElseIf
            local aboveDef
            if above then
                aboveDef = select(2, CheckDef(display, above))
            end
            local besideAura = secret or (aboveDef ~= nil and aboveDef.secret == true)

            local open = opened[index]
            if open == nil then
                open = #conditions <= 2
            end

            -- the open state travels with its condition, as WA's collapse data does
            local title, summary = Title(index, condition, byKey, display, triggerChip)
            local expanded, header = card:Section(title, {
                key = 'cdm:condition:' .. index,
                summary = summary,
                collapsed = not open,
                onToggle = function()
                    opened[index] = not open
                    card:Rebuild()
                end,
                onMoveUp = index > 1 and function()
                    Edit(function()
                        conditions[index], conditions[index - 1] = conditions[index - 1], conditions[index]
                        opened[index], opened[index - 1] = opened[index - 1], opened[index]
                    end)
                end or nil,
                onMoveDown = index < #conditions and function()
                    Edit(function()
                        conditions[index], conditions[index + 1] = conditions[index + 1], conditions[index]
                        opened[index], opened[index + 1] = opened[index + 1], opened[index]
                    end)
                end or nil,
                onDuplicate = function()
                    Edit(function()
                        -- opened has holes (unset = the default), so it shifts by hand rather than with tinsert
                        for i = #conditions, index + 1, -1 do
                            opened[i + 1] = opened[i]
                        end
                        opened[index + 1] = opened[index]
                        tinsert(conditions, index + 1, CopyTable(condition))
                    end)
                end,
                onDelete = function()
                    Edit(function()
                        for i = index, #conditions do
                            opened[i] = opened[i + 1]
                        end
                        tremove(conditions, index)
                    end)
                end,
            })

            if expanded then
                -- a value edit keeps the card, so only the header is retitled
                local function Retitle()
                    local newTitle, newSummary = Title(index, condition, byKey, display, triggerChip)
                    header:SetSummary(newSummary)
                    header:SetTitle(newTitle)
                end
                -- the game decides some checks, built into the buttons and texts; the rest decide
                -- when the changes apply
                local function ApplyValue()
                    apply(GameDecided(display, check) and Apply.Look or Apply.Visibility)
                    Retitle()
                end
                -- A change's value only moves what the engine puts on, so re-running the conditions is enough; sliders call
                -- this while dragging and a full rebuild redraws every display and the list. The game styles aura and curve
                -- checks into the button and texts, so those still rebuild.
                local function ApplyChange()
                    if CDM.icons[id] and not GameDecided(display, check) then
                        CDM:Derive(id)
                        Retitle()
                    else
                        ApplyValue()
                    end
                end

                local ifLabel = linked and L['Else If'] or L['If']
                if check.trigger and check.trigger > 0 and trigger then
                    ifLabel = format(linked and L['Else If %s'] or L['If %s'], triggerTitle(check.trigger, trigger))
                end
                IfLine(builder, check, ApplyValue, 0, ifLabel)

                for changeIndex, change in ipairs(condition.changes) do
                    local used = {}
                    for other, otherChange in ipairs(condition.changes) do
                        if other ~= changeIndex and otherChange.property then used[otherChange.property] = true end
                    end
                    -- one already set that can't reach the display stays listed, so it shows with its warning
                    local current = change.property and byKey[change.property]
                    local unreachable = current ~= nil and not Allowed(current, decider.variable, deciderDef, loneAura)
                    local options = {}
                    for _, entry in ipairs(properties) do
                        if not used[entry.key] and (Allowed(entry, decider.variable, deciderDef, loneAura) or entry == current) then
                            options[#options + 1] = { value = entry.key, text = secret and check.variable ~= 'missing' and entry.overlayText or entry.text }
                        end
                    end
                    options[#options + 1] = { value = REMOVE, text = L['Remove this property'], color = Theme.error, action = true }

                    local changeRow = card:Row(rowH)
                    changeRow:Dropdown(changeIndex == 1 and L['Then'] or L['And'], {
                        width = 0.5,
                        notice = unreachable and { text = L["This can't change an aura's icon, the game locks it."] } or nil,
                        options = options,
                        value = change.property,
                        callback = function(value)
                            Edit(function()
                                if value == REMOVE then
                                    tremove(condition.changes, changeIndex)
                                else
                                    change.property = value
                                    change.value = DefaultValue(byKey[value])
                                end
                            end)
                        end,
                    })
                    local entry = change.property and byKey[change.property]
                    if entry then
                        local panel
                        if entry.kind == 'text' then
                            panel = NRSKNUI.GUIAuraLook.TextPanel(format('condition%d:%d', index, changeIndex),
                                display.Triggers, NRSKNUI.CDMOptions.TextSections, display.Trigger)
                        end
                        ValueWidget(changeRow, entry, change, function(value)
                            change.value = value
                            ApplyChange()
                        end, Edit, display.Style, panel)
                    end
                end

                local addRow = card:Row(index > 1 and rowH or 30)
                addRow:Button(L['Add Property Change'], {
                    width = 0.5,
                    height = 24,
                    yOffset = index > 1 and -14 or nil,
                    callback = function() Edit(function() condition.changes[#condition.changes + 1] = {} end) end,
                })
                if index > 1 then
                    local elseIfKey = 'cdm:elseIf:' .. index
                    page:SetCondition(elseIfKey, function() return not noElseIf end)
                    addRow:Checkbox(L['Else If'], {
                        width = 0.5,
                        conditions = { elseIfKey },
                        tooltip = L['Only checked when the condition above it does not match.'],
                        notice = noElseIf and {
                            level = 'info',
                            title = L['Else If'],
                            text = besideAura and L["Else If doesn't work next to aura checks, the game keeps them secret."]
                                or L["Else If doesn't work next to power, time or stack checks, the game reads them in combat."],
                        } or nil,
                        value = linked == true,
                        callback = function(checked) Edit(function() condition.linked = checked or nil end) end,
                    })
                end
                --if index < #conditions then card:Separator() end -- the last one meets the divider above Add Condition
            end
        end
        card:EndSection()

        if #conditions > 0 then
            card:Separator()
        end

        card:Row(24):Button(L['Add Condition'], {
            width = 1,
            height = 24,
            callback = function()
                Edit(function()
                    conditions[#conditions + 1] = { check = CopyTable(firstCheck or { trigger = 0, variable = 'combat', value = true }), changes = { {} } }
                    opened[#conditions] = true
                end)
            end,
        })
    end)
end
