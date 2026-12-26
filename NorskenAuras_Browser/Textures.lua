---@class NorskenAuras
local NRSKNUI = _G.NorskenAuras
---@class CDMModule
local CDM = NRSKNUI:GetModule('CDM')
local Thumbnail = NRSKNUI.CDMThumbnail
local SHAPES = NRSKNUI.Media.Shapes
local Browser = NRSKNUI.CDMBrowser
local LSM = NRSKNUI.Libs.LSM
local L = NRSKNUI.Libs.AL
local GUI = NRSKNUI.GUI

--[[
The texture browser's categories and search
]]

local coyield = coroutine.yield
local strlower = string.lower
local CopyTable = CopyTable
local strfind = string.find
local tonumber = tonumber
local tostring = tostring
local sort = table.sort
local ipairs = ipairs
local type = type
local _G = _G

local GetAtlasElements = C_Texture.GetAtlasElements
local GetAtlasInfo = C_Texture.GetAtlasInfo

-- Categories --

local SHAPE_LIST = {
    { NRSKNUI.Media.Ring, L['Ring'] },
    { NRSKNUI.WhiteTexture, L['Square'] },
    { SHAPES .. 'Circle.png', L['Circle'] },
    { SHAPES .. 'HalfCircle.png', L['Half Circle'] },
    { SHAPES .. 'SquareOutline.png', L['Square Outline'] },
    { SHAPES .. 'RoundedSquare.png', L['Rounded Square'] },
    { SHAPES .. 'Triangle.png', L['Triangle'] },
    { SHAPES .. 'TriangleOutline.png', L['Triangle Outline'] },
    { SHAPES .. 'Diamond.png', L['Diamond'] },
    { SHAPES .. 'DiamondOutline.png', L['Diamond Outline'] },
    { SHAPES .. 'Hexagon.png', L['Hexagon'] },
    { SHAPES .. 'HexagonOutline.png', L['Hexagon Outline'] },
    { SHAPES .. 'Star.png', L['Star'] },
    { SHAPES .. 'Arrow.png', L['Arrow'] },
    { SHAPES .. 'Chevron.png', L['Chevron'] },
    { SHAPES .. 'Plus.png', L['Plus'] },
    { SHAPES .. 'Cross.png', L['Cross'] },
    { SHAPES .. 'RingThin.png', L['Thin Ring'] },
    { SHAPES .. 'RingWide.png', L['Wide Ring'] },
    { SHAPES .. 'RingSegments.png', L['Segmented Ring'] },
    { SHAPES .. 'RingDots.png', L['Dotted Ring'] },
    { SHAPES .. 'SoftRing.png', L['Soft Ring'] },
    { SHAPES .. 'SoftGlow.png', L['Soft Glow'] },
    { SHAPES .. 'ArcsThin.png', L['Thin Arcs'] },
    { SHAPES .. 'ArcsWide.png', L['Wide Arcs'] },
    { SHAPES .. 'ArcsDouble.png', L['Double Arcs'] },
    { SHAPES .. 'ArcsTapered.png', L['Tapered Arcs'] },
    { SHAPES .. 'ArcsSegments.png', L['Segmented Arcs'] },
    { SHAPES .. 'ArcLeft.png', L['Left Arc'] },
    { SHAPES .. 'ArcTop.png', L['Top Arc'] },
}

-- The game's own proc art by file ID, named after the files
-- The tall ones sit at the sides of your character and the wide ones above it
local TALL_ALERTS = {
    { '449486', 'Arcane Missiles' },
    { '449487', 'Blood Surge' },
    { '449488', 'Brain Freeze' },
    { '449490', 'Hot Streak' },
    { '449491', 'Imp Empowerment' },
    { '449492', 'Nightfall' },
    { '449493', 'Sudden Death' },
    { '449494', 'Sword and Board' },
    { '450913', 'Art of War' },
    { '450914', 'Eclipse Moon' },
    { '450915', 'Eclipse Sun' },
    { '450917', 'Generic Arc 01' },
    { '450918', 'Generic Arc 02' },
    { '450919', 'Generic Arc 03' },
    { '450920', 'Generic Arc 04' },
    { '450921', 'Generic Arc 05' },
    { '450922', 'Generic Arc 06' },
    { '450925', 'Grand Crusader' },
    { '450929', 'Natures Grace' },
    { '450932', 'Sudden Doom' },
    { '450933', 'Surge of Light' },
    { '458740', 'Killing Machine' },
    { '458741', 'Molten Core' },
    { '459313', 'Daybreak' },
    { '510823', 'Feral Omen of Clarity' },
    { '511104', 'Blood Boil' },
    { '592058', 'Surge of Darkness' },
    { '603338', 'Dark Tiger' },
    { '603339', 'White Tiger' },
    { '623950', 'Monk Ox' },
    { '623951', 'Monk Serpent' },
    { '623952', 'Monk Tiger' },
    { '656728', 'Shadow Word Insanity' },
    { '774420', 'Tooth and Claw' },
    { '801267', 'Imp Empowerment Green' },
    { '801268', 'Molten Core Green' },
    { '962497', 'Raging Blow' },
    { '1001511', 'Monk Blackout Kick' },
    { '1001512', 'Monk Tiger Palm' },
    { '1027131', 'Arcane Missiles 1' },
    { '1027132', 'Arcane Missiles 2' },
    { '1027133', 'Arcane Missiles 3' },
    { '1028091', 'Monk Ox 2' },
    { '1028092', 'Monk Ox 3' },
    { '1029138', 'Thrill of the Hunt 1' },
    { '1029139', 'Thrill of the Hunt 2' },
    { '1029140', 'Thrill of the Hunt 3' },
    { '1030393', 'Bandits Guile' },
    { '1057288', 'Echo of the Elements' },
    { '2888300', 'Demonic Core Vertical' },
}
local WIDE_ALERTS = {
    { '449489', 'Frozen Fingers' },
    { '450916', 'Focus Fire' },
    { '450923', 'Generic Top 01' },
    { '450924', 'Generic Top 02' },
    { '450926', 'Lock and Load' },
    { '450927', 'Maelstrom Weapon' },
    { '450928', 'Master Marksman' },
    { '450930', 'Rime' },
    { '450931', 'Slice and Dice' },
    { '457658', 'Impact' },
    { '459314', 'Hand of Light' },
    { '460830', 'Backlash' },
    { '460831', 'Fury of Stormrage' },
    { '461878', 'Dark Transformation' },
    { '463452', 'Shooting Stars' },
    { '467696', 'Fulmination' },
    { '469752', 'Serendipity' },
    { '510822', 'Berserk' },
    { '511105', 'Necropolis' },
    { '511469', 'Denounce' },
    { '627609', 'Shadow of Death' },
    { '627610', 'Ultimatum' },
    { '801266', 'Backlash Green' },
    { '898423', 'Predatory Swiftness' },
    { '1028136', 'Maelstrom Weapon 1' },
    { '1028137', 'Maelstrom Weapon 2' },
    { '1028138', 'Maelstrom Weapon 3' },
    { '1028139', 'Maelstrom Weapon 4' },
    { '1518303', 'Predatory Swiftness Green' },
    { '2851787', 'Demonic Core' },
    { '2851788', 'High Tide' },
}
local ALERT_LONG_SIZE = 256
local ALERT_SHORT_SIZE = 128

local FIRST_RAID_MARKER = 137001 -- UI-RaidTargetingIcon_1, the others follow it
local RAID_MARKER_COUNT = 8

local SHARED_MEDIA = { 'spark', 'statusbar', 'background' }

---@type table<string, CDMTextureEntry[]>
local lists = { shapes = {}, alerts = {}, markers = {}, media = {}, atlas = {} }

---@param category string
---@param texture string
---@param name string
---@param width number?
---@param height number?
local function Add(category, texture, name, width, height)
    local list = lists[category]
    list[#list + 1] = { texture = texture, name = name, search = strlower(name), width = width, height = height }
end

for _, shape in ipairs(SHAPE_LIST) do
    Add('shapes', shape[1], shape[2])
end
for _, alert in ipairs(TALL_ALERTS) do
    Add('alerts', alert[1], alert[2], ALERT_SHORT_SIZE, ALERT_LONG_SIZE)
end
for _, alert in ipairs(WIDE_ALERTS) do
    Add('alerts', alert[1], alert[2], ALERT_LONG_SIZE, ALERT_SHORT_SIZE)
end
for i = 1, RAID_MARKER_COUNT do
    Add('markers', tostring(FIRST_RAID_MARKER + i - 1), _G['RAID_TARGET_' .. i])
end
for _, mediaType in ipairs(SHARED_MEDIA) do
    for _, name in ipairs(LSM:List(mediaType)) do
        local value = LSM:Fetch(mediaType, name, true)
        -- None is an empty path and some addons register a spark as a table
        if type(value) ~= 'table' and value ~= '' then
            Add('media', tostring(value), name)
        end
    end
end

local CHUNK = 2000

local function Load()
    local names = GetAtlasElements()
    coyield()
    sort(names)
    for i, name in ipairs(names) do
        Add('atlas', name, name)
        if i % CHUNK == 0 then
            coyield()
        end
    end
end

-- Page --

local ALL = 'all'
local TILE_SIZE = 84
local PICTURE_SIZE = 72
local CATEGORIES = {
    { value = 'shapes', text = L['Shapes'] },
    { value = 'alerts', text = L['Blizzard Alerts'] },
    { value = 'markers', text = L['Raid Markers'] },
    { value = 'media', text = L['Shared Media'] },
    { value = 'atlas', text = L['Blizzard Atlas'] },
    { value = ALL, text = L['All'] },
}

-- The display's style, unturned and with each tile's art, an icon field has none
local look ---@type NorskenCore.IconStyle

-- Open on the category the current texture is from
---@param texture string
---@return string
local function CategoryOf(texture)
    for _, category in ipairs({ 'alerts', 'markers', 'media' }) do
        for _, entry in ipairs(lists[category]) do
            if entry.texture == texture then
                return category
            end
        end
    end
    return GetAtlasInfo(texture) and 'atlas' or 'shapes'
end

Browser:AddPage(Browser.TEXTURES, {
    gridType = 'TextureGrid',
    tileSize = TILE_SIZE,
    Load = Load,
    -- An icon field holds file IDs as numbers
    Value = function(texture) return not Browser.style and tonumber(texture) or texture end,
    Find = function(text)
        local found = {}
        for _, category in ipairs(CATEGORIES) do
            local list = lists[category.value]
            if list and (text ~= '' or Browser.category == ALL or Browser.category == category.value) then
                for _, entry in ipairs(list) do
                    if text == '' or strfind(entry.search, text, 1, true) then
                        found[#found + 1] = entry
                    end
                end
            end
        end
        return found, found[1] == nil and L['No textures found.'] or nil
    end,
    ---@param tile CDMBrowserTile
    ---@param entry CDMTextureEntry
    Draw = function(tile, entry)
        local atlas = not entry.width and GetAtlasInfo(entry.texture)
        if atlas and atlas.width > 0 and atlas.height > 0 then
            entry.width, entry.height = atlas.width, atlas.height
        end
        look.Texture = entry.texture
        look.Width, look.Height = entry.width or 1, entry.height or 1
        Thumbnail:DrawArt(tile.picture, tile, look, PICTURE_SIZE)
    end,
    ---@param entry CDMTextureEntry
    OnPick = function(entry)
        local style = Browser.style
        if not style then return end

        style.Texture = entry.texture
        style.Width, style.Height = entry.width or Browser.width, entry.height or Browser.height
    end,
    AddFilter = function(toolbar, refresh)
        look = CopyTable(Browser.style or CDM.TEXTURE_STYLE_TEMPLATE)
        look.Rotation = 0
        Browser.category = Browser.category or CategoryOf(tostring(Browser.value))
        return GUI:CreateDropdown(toolbar, nil, {
            bare = true,
            options = CATEGORIES,
            value = Browser.category,
            callback = function(value)
                Browser.category = value
                refresh()
            end,
        })
    end,
})
