---@class NorskenAuras
local NRSKNUI = _G.NorskenAuras
---@class CDMModule
local CDM = NRSKNUI:GetModule('CDM')

local CopyTable = CopyTable
local pairs = pairs
local type = type

---@param into table
---@param from table
---@return table into
local function Merge(into, from)
    for key, value in pairs(from) do
        if type(value) == 'table' and type(into[key]) == 'table' then
            Merge(into[key], value)
        else
            into[key] = value
        end
    end

    return into
end

-- Styles --

-- Every new bar starts from this, the icon keys stay so a bar's icon reads as an icon's does
---@type CDMBarStyle
CDM.BAR_STYLE_TEMPLATE = Merge(CopyTable(NRSKNUI.ICON_STYLE_TEMPLATE), {
    Width = 200,
    Height = 20,
    DrawSwipe = false,
    UseGlobalBar = true,
    StatusBarTexture = 'NorskenUI',
    BarColorMode = 'custom',
    BarColor = { 0.35, 0.55, 0.85, 1 },
    BackgroundColor = { 0, 0, 0, 0.8 },
    Orientation = 'HORIZONTAL',
    ReverseFill = false,
    Inverse = false,
    Smooth = true,
    Spark = true,
    UseGlobalSpark = true,
    SparkTexture = 'Solid',
    SparkScale = 1,
    SparkWidth = 2,
    SparkColor = { 1, 1, 1, 1 },
    IconShow = true,
    IconSide = 'LEFT',
    LatencyColor = { 1, 0.2, 0.2, 0.5 },
    PipSpacing = 1,
})

-- A text fits its text, its size is only its cell in a Grid dynamic group
---@type NorskenCore.IconStyle
CDM.TEXT_STYLE_TEMPLATE = Merge(CopyTable(NRSKNUI.ICON_STYLE_TEMPLATE), {
    Width = 100,
    Height = 20,
    DrawSwipe = false,
})

-- Its art shows whatever the trigger is, saved as text even for a file ID
-- The conform puts back the template's when the type differs
---@type NorskenCore.IconStyle
CDM.TEXTURE_STYLE_TEMPLATE = Merge(CopyTable(NRSKNUI.ICON_STYLE_TEMPLATE), {
    Width = 100,
    Height = 100,
    DrawSwipe = false,
    Texture = NRSKNUI.Media.Ring,
    BlendMode = 'BLEND',
    Mirror = false,
    Rotation = 0,
})

CDM.BLEND_MODES = { 'BLEND', 'ADD' }

-- An aura group's buttons start with no swipe, a reversed one when turned on
---@type NorskenCore.IconStyle
CDM.AURA_GROUP_STYLE_TEMPLATE = Merge(CopyTable(NRSKNUI.ICON_STYLE_TEMPLATE), {
    Width = 50,
    Height = 50,
    DrawSwipe = false,
    Reverse = true,
    Tooltip = true,
    TooltipHideInCombat = false,
    DispelIcon = false,
    DispelIconSize = 12,
})

---@type table<string, NorskenCore.IconStyle>
CDM.STYLE_TEMPLATES = {
    icon = NRSKNUI.ICON_STYLE_TEMPLATE,
    bar = CDM.BAR_STYLE_TEMPLATE,
    text = CDM.TEXT_STYLE_TEMPLATE,
    texture = CDM.TEXTURE_STYLE_TEMPLATE,
    auragroup = CDM.AURA_GROUP_STYLE_TEMPLATE,
}

-- The middle of the screen, the Match ones are for a bar matching a group's width
CDM.POSITION_TEMPLATE = { AnchorFrom = 'CENTER', AnchorTo = 'CENTER', XOffset = 0, YOffset = 0, MatchYOffset = 0, MatchMinWidth = 0 }

-- A group's UFAnchor, which a bar's Match Width can name instead of one group
CDM.ANCHOR_ROLES = { primary = true, secondary = true }

-- A new dynamic group's layout
CDM.LAYOUT_TEMPLATE = { Grow = 'HORIZONTAL', Spacing = 2, UseLimit = false, Limit = 10 }

-- What a layered display does as it shows and hides, an aura group can't know either
CDM.ACTIONS_TEMPLATE = {
    Show = { Sound = 'None', Channel = NRSKNUI.SOUND_CHANNELS[1] },
    Hide = { Sound = 'None', Channel = NRSKNUI.SOUND_CHANNELS[1] },
}

-- A spell's sounds on a unit, which the game plays itself as its aura changes
---@type CDMAuraSound
CDM.AURA_SOUND_TEMPLATE = {
    Apply = { Sound = 'None', Channel = NRSKNUI.SOUND_CHANNELS[1] },
    Stack = { Sound = 'None', Channel = NRSKNUI.SOUND_CHANNELS[1] },
    Remove = { Sound = 'None', Channel = NRSKNUI.SOUND_CHANNELS[1] },
    Throttle = 0,
}

-- Triggers --

-- What a display's triggers need for it to show, Custom reads its ActivationCheck
CDM.ACTIVATION = { 'any', 'all', 'custom' }

-- Choices a trigger saves as a value, in the options' order, which keep the labels
CDM.SHOW_ON = { 'always', 'cooldown', 'ready' }      -- Spell and item triggers
CDM.DURABILITY_SHOW_ON = { 'always', 'value' }
CDM.EVENTS = { 'enterCombat', 'leaveCombat', 'unitDied' }
CDM.EVENT_UNITS = { 'group', 'player' }              -- Whose death a Unit Died trigger follows
CDM.CAST_MODES = { 'all', 'specific' }
CDM.POWER_MODES = { 'bar', 'static', 'progress' }
CDM.CURRENT_SPEC = { 'any', 'current', 'other' }   -- Loot spec triggers
CDM.HUNT_TEXTS = { 'title', 'state', 'hint' }      -- What a prey trigger's %n reads
CDM.PET_STATES = { 'dead', 'passive', 'defensive', 'assist' }
CDM.PET_SPECS = { 0, 74, 81, 79 }                  -- Any, then Ferocity, Tenacity and Cunning
CDM.SPECIAL_TRACKERS = { 'ironfur' }               -- Each a CDM.SpecialTrackers entry
-- A new trigger of each type is a copy, a type without one doesn't exist
---@type table<string, CDMTrigger>
CDM.TRIGGER_TEMPLATES = {
    spell       = { Type = 'spell', Source = 'cdm', ShowOn = 'always' },
    usable      = { Type = 'usable', Source = 'cdm', IgnoreCooldown = false, Inverse = false },
    glow        = { Type = 'glow', Source = 'cdm' },
    known       = { Type = 'known', Source = 'cdm', Inverse = false },
    totem       = { Type = 'totem', Source = 'cdm' },
    -- The same keys, as an aura beside other triggers becomes an overlay in place
    aura        = { Type = 'aura', Source = 'cdm', Unit = 'player', OwnOnly = true, Slot = 0 },
    auraoverlay = { Type = 'auraoverlay', Source = 'cdm', Unit = 'player', OwnOnly = true, Slot = 0 },
    debuffCount = { Type = 'debuffCount', Source = 'cdm', OwnOnly = true, CountEnemies = 'group' },
    item        = { Type = 'item', Item = 'trinket1', HidePassive = true, ShowOn = 'always', ShowNotOwned = false },
    timer       = { Type = 'timer', Duration = 8 },
    gcd         = { Type = 'gcd' },
    power       = { Type = 'power', Mode = 'bar', Overflow = false }, -- PowerType holds a number or a name, so its Conform fills it
    viewerbar   = { Type = 'viewerbar' },
    cast        = { Type = 'cast', Casts = 'all', HoldTime = 0.5, ShowLatency = true },
    stat        = { Type = 'stat', Stat = 'haste' },
    lootSpec    = { Type = 'lootSpec', CurrentSpec = 'any', SpecIDs = {} },
    prey        = { Type = 'prey', Text = 'title' },
    durability  = { Type = 'durability', ShowOn = 'always', Operator = '<=', Threshold = 30 },
    faction     = { Type = 'faction', UseWatched = false },
    currency    = { Type = 'currency' },
    pet         = { Type = 'pet', State = 'dead', Inverse = false, PetSpec = 0 },
    event       = {
        Type = 'event', Event = 'enterCombat', Duration = 2.5, EncounterCombat = false, EndOnOpposite = true,
        Unit = 'group', DeathLimit = 4, DeathWindow = 10,
    },
    conditions  = { Type = 'conditions', Conditions = { State = { Always = true } } },
    special     = { Type = 'special', Tracker = 'ironfur' },
}
-- The trigger types an aura button draws, which show and hide by the game alone
CDM.AURA_TRIGGERS = { aura = true, auraoverlay = true, special = true }
-- The trigger types each display type takes, in its Type dropdown's order
-- A text has no aura button to draw an aura through
CDM.DISPLAY_TRIGGERS = {
    icon = {
        'spell', 'glow', 'known', 'usable', 'totem', 'aura', 'auraoverlay', 'debuffCount', 'item', 'timer', 'gcd',
        'event', 'stat', 'lootSpec', 'prey', 'durability', 'faction', 'currency', 'pet', 'conditions',
    },
    bar = {
        'cast', 'power', 'aura', 'stat', 'prey', 'durability', 'faction', 'currency', 'pet', 'conditions',
        'viewerbar', 'spell', 'glow', 'known', 'usable', 'totem', 'item', 'timer', 'gcd', 'event', 'auraoverlay',
        'debuffCount', 'special',
    },
    text = {
        'spell', 'glow', 'known', 'usable', 'totem', 'debuffCount', 'power', 'stat', 'cast', 'item', 'timer', 'gcd',
        'event', 'lootSpec', 'prey', 'durability', 'faction', 'currency', 'pet', 'conditions',
    },
    texture = {
        'spell', 'glow', 'known', 'usable', 'totem', 'aura', 'debuffCount', 'power', 'stat', 'cast', 'item', 'timer',
        'gcd', 'event', 'lootSpec', 'prey', 'durability', 'faction', 'currency', 'pet', 'conditions',
    },
}

-- Sub elements --

-- What a new display of each type starts with
---@type table<string, fun(): NorskenCore.SubElement[]>
CDM.DEFAULT_SUBREGIONS = {
    -- A 1px border with the time in the middle and charges in the corner
    icon = function()
        return {
            NRSKNUI:NewSubRegion('border'),
            NRSKNUI:NewSubRegion('text'),
            NRSKNUI:NewSubRegion('text', { Text = '%s', FontSize = 13, Position = { AnchorFrom = 'AUTO', AnchorTo = 'BOTTOMRIGHT', XOffset = -1, YOffset = 2 } }),
        }
    end,
    -- A 1px border with the name left and the time or value right
    bar = function()
        return {
            NRSKNUI:NewSubRegion('border'),
            NRSKNUI:NewSubRegion('text', { Text = '%n', FontSize = 12, Position = { AnchorFrom = 'AUTO', AnchorTo = 'LEFT', XOffset = 4, YOffset = 0 } }),
            NRSKNUI:NewSubRegion('text', { Text = '%p', FontSize = 12, Position = { AnchorFrom = 'AUTO', AnchorTo = 'RIGHT', XOffset = -4, YOffset = 0 } }),
        }
    end,
    -- The one text it is
    text = function()
        return { NRSKNUI:NewSubRegion('text', { FontSize = 20, Justify = 'LEFT' }) }
    end,
    texture = function()
        return {}
    end,
}

-- Aura groups --

-- Any aura group's own fields, which a new one starts from and the conform fills in
CDM.AURA_GROUP_TEMPLATE = {
    Enabled = true,
    Style = CDM.AURA_GROUP_STYLE_TEMPLATE,
    Layout = { Grow = 'GRID', Align = 'CENTER', Spacing = 1, RowSpacing = 1, GridType = 'LU', GridWidth = 6 },
    maxFrameCount = 6,
    previewLimit = 6,
    sortMethod = 'ExpirationOnly',
    sortDirection = 'Normal',
    anchorFrameType = 'UIPARENT',
    ParentFrame = 'UIParent',
    anchorFrameParent = true,
    AnchorUnit = NRSKNUI.NAMEPLATE_UNITS[1],
}
