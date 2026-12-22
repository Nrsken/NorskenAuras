---@class NorskenAuras
local NRSKNUI = _G.NorskenAuras
---@class CDMModule
local CDM = NRSKNUI:GetModule('CDM')
local Shared = NRSKNUI.CDMOptions
local Theme = NRSKNUI.Theme
local L = NRSKNUI.Libs.AL
local GUI = NRSKNUI.GUI
local NewProgressBar = Shared.NewProgressBar
local NewAuraGroup = Shared.NewAuraGroup
local NewGroup = Shared.NewGroup
local NewIcon = Shared.NewIcon
local NewText = Shared.NewText

local CreateFrame = CreateFrame
local floor = math.floor
local GetTime = GetTime
local ipairs = ipairs
local unpack = unpack
local max = math.max
local min = math.min

local GetSpellTexture = C_Spell.GetSpellTexture

local CooldownViewerCategory = Enum.CooldownViewerCategory

-- Pictures --

-- For when the Cooldown Manager has fewer spells than a picture needs
local SAMPLE_ICONS = {
    'Interface\\Icons\\Spell_Holy_SealOfSalvation',
    'Interface\\Icons\\INV_Sword_62',
    'Interface\\Icons\\Spell_Holy_WordFortitude',
    'Interface\\Icons\\Spell_Nature_Lightning',
    'Interface\\Icons\\Ability_Rogue_Sprint',
    'Interface\\Icons\\Spell_Fire_Fireball02',
}
local SAMPLE_STACKS = { 3, nil, 2 }
local SAMPLE_COOLDOWN = 10
local SAMPLE_SLOTS = 6
-- Seconds for an icon to leave the Dynamic Group picture and come back
local DYNAMIC_CYCLE = 8
-- Seconds each fade and slide in it takes
local DYNAMIC_STEP = 0.5

-- The spec's first known Cooldown Manager spells, stock icons after them
---@param categories number[] Enum.CooldownViewerCategory values
---@param count number
---@return (string|number)[]
local function SampleIcons(categories, count)
    local icons = {}
    for _, category in ipairs(categories) do
        for _, cooldownID in ipairs(CDM.Catalogue:GetList(category)) do
            local info = CDM.Catalogue:GetEntry(cooldownID)
            local texture = info and info.isKnown and info.spellID and GetSpellTexture(info.spellID)
            if texture and #icons < count then
                icons[#icons + 1] = texture
            end
        end
    end
    for i = #icons + 1, count do
        icons[i] = SAMPLE_ICONS[i]
    end
    return icons
end

---@param canvas Frame
---@param layer DrawLayer
---@return Texture
local function SampleTexture(canvas, layer)
    local texture = canvas:CreateTexture(nil, layer)
    texture:NCDisablePixelSnap()
    return texture
end

-- Kept on the canvas, the Icon widget hides them before each draw
---@param canvas Frame
---@return table
local function SampleParts(canvas)
    local parts = canvas.nuiSample
    if parts then
        return parts
    end

    parts = { icons = {}, edges = {}, stacks = {} }
    for i = 1, SAMPLE_SLOTS do
        parts.edges[i] = SampleTexture(canvas, 'BORDER')
        parts.edges[i]:SetColorTexture(0, 0, 0, 1)
        parts.icons[i] = SampleTexture(canvas, 'ARTWORK')
        parts.icons[i]:NCSetZoom()
        parts.stacks[i] = canvas:CreateFontString(nil, 'OVERLAY')
    end
    -- A bar's black edge
    parts.frame = SampleTexture(canvas, 'BACKGROUND')
    parts.frame:SetColorTexture(0, 0, 0, 1)
    parts.barBg = SampleTexture(canvas, 'BORDER')
    parts.barFill = SampleTexture(canvas, 'ARTWORK')
    parts.timer = canvas:CreateFontString(nil, 'OVERLAY')
    parts.cooldown = CreateFrame('Cooldown', nil, canvas, 'CooldownFrameTemplate')
    parts.cooldown:SetDrawEdge(false)
    parts.cooldown:SetDrawBling(false)
    parts.cooldown:SetScript('OnCooldownDone', function(cooldown)
        cooldown:SetCooldown(GetTime(), SAMPLE_COOLDOWN)
    end)
    -- A plain frame until a draw sets its fields, hidden with the canvas so the picture stops
    parts.driver = CreateFrame('Frame', nil, canvas) --[[@as CDMSampleDriver]]
    canvas.nuiSample = parts
    return parts
end

-- From the canvas's top left
---@param region Texture
---@param x number
---@param y number
---@param width number
---@param height number
local function Place(region, x, y, width, height)
    region:ClearAllPoints()
    region:NCSetSize(width, height)
    region:NCSetPoint('TOPLEFT', region:GetParent(), 'TOPLEFT', x, -y)
    region:Show()
end

-- The nth icon with its black edge
---@param parts table
---@param n number
---@param texture string|number
---@param size number
---@param x number
---@param y number
---@return Texture icon
local function SampleIcon(parts, n, texture, size, x, y)
    Place(parts.edges[n], x, y, size, size)
    parts.edges[n]:SetAlpha(1)
    local icon = parts.icons[n]
    Place(icon, x + 1, y + 1, size - 2, size - 2)
    icon:SetTexture(texture)
    icon:SetAlpha(1)
    return icon
end

-- Centered, 1px between the icons
---@param parts table
---@param icons (string|number)[]
---@param count number
---@param size number
---@param width number
---@param height number
---@return Texture[]
local function SampleRow(parts, icons, count, size, width, height)
    local x, y = floor((width - (count * size + count - 1)) / 2), floor((height - size) / 2)
    local placed = {}
    for i = 1, count do
        placed[i] = SampleIcon(parts, i, icons[i], size, x + (i - 1) * (size + 1), y)
    end
    return placed
end

-- The spec's first cooldown with its swipe running
---@param canvas Frame
---@param height number
---@param width number
---@return boolean
local function DrawIconSample(canvas, height, width)
    local parts = SampleParts(canvas)
    local icon = SampleIcon(parts, 1, SampleIcons({ CooldownViewerCategory.Essential }, 1)[1], height, floor((width - height) / 2), 0)
    local cooldown = parts.cooldown
    cooldown:ClearAllPoints()
    cooldown:NCSetInside(icon, 0, 0)
    cooldown:Show()
    cooldown:SetCooldown(GetTime(), SAMPLE_COOLDOWN)
    -- Blizzard's countdown has its own shadowed font, the GUI's are outlined without one
    local countdown = cooldown:GetCountdownFontString()
    if countdown then
        GUI:ApplyFont(countdown, 'large')
    end
    return true
end

-- The default bar texture in the class color, a cooldown icon and a timer
---@param canvas Frame
---@param height number
---@param width number
---@return boolean
local function DrawProgressSample(canvas, height, width)
    local parts = SampleParts(canvas)
    local style = CDM.BAR_STYLE_TEMPLATE
    local barHeight = floor(height * 0.45)
    local y = floor((height - barHeight) / 2)
    Place(parts.frame, 0, y, width, barHeight)
    SampleIcon(parts, 1, SampleIcons({ CooldownViewerCategory.Essential }, 1)[1], barHeight, 0, y)
    local inner = width - barHeight - 1
    Place(parts.barBg, barHeight, y + 1, inner, barHeight - 2)
    parts.barBg:SetColorTexture(unpack(style.BackgroundColor))
    Place(parts.barFill, barHeight, y + 1, floor(inner * 0.65), barHeight - 2)
    parts.barFill:SetTexture(NRSKNUI:GetStatusbar(style))
    parts.barFill:SetVertexColor(NRSKNUI:GetClassColor(NRSKNUI.MyClass):GetRGB())
    local timer = parts.timer
    GUI:ApplyFont(timer, 'small')
    timer:SetText('6.2')
    timer:ClearAllPoints()
    timer:NCSetPoint('RIGHT', parts.barBg, 'RIGHT', -2, 0)
    timer:Show()
    return true
end

-- Six of the spec's cooldowns in two rows
---@param canvas Frame
---@param height number
---@param width number
---@return boolean
local function DrawGroupSample(canvas, height, width)
    local parts = SampleParts(canvas)
    local icons = SampleIcons({ CooldownViewerCategory.Essential, CooldownViewerCategory.Utility }, 6)
    local size = floor((height - 1) / 2)
    local x = floor((width - (3 * size + 2)) / 2)
    for i = 1, 6 do
        SampleIcon(parts, i, icons[i], size, x + ((i - 1) % 3) * (size + 1), floor((i - 1) / 3) * (size + 1))
    end
    return true
end

---@param p number
---@return number
local function Ease(p)
    p = max(0, min(p, 1))
    return p * p * (3 - 2 * p)
end

-- The middle icon fades out and the others close up, then they part and it comes back
---@param driver CDMSampleDriver
---@param elapsed number
local function StepDynamic(driver, elapsed)
    driver.t = (driver.t + elapsed) % DYNAMIC_CYCLE
    local t = driver.t
    -- Full for 2.5s, fade and close, hold for 2.5s, then part and fade back in
    local step = DYNAMIC_STEP
    local gone = Ease((t - 2.5) / step) * (1 - Ease((t - 6.5) / step))
    local closed = Ease((t - 3) / step) * (1 - Ease((t - 6) / step))
    local parts, icons, size = driver.parts, driver.icons, driver.size
    local three = floor((driver.width - (3 * size + 2)) / 2)
    local two = floor((driver.width - (2 * size + 1)) / 2)
    local y = floor((driver.height - size) / 2)
    SampleIcon(parts, 1, icons[1], size, floor(three + (two - three) * closed + 0.5), y)
    SampleIcon(parts, 2, icons[2], size, three + size + 1, y)
    SampleIcon(parts, 3, icons[3], size, floor(three + 2 * (size + 1) + (two - three - size - 1) * closed + 0.5), y)
    parts.icons[2]:SetAlpha(1 - gone)
    parts.edges[2]:SetAlpha(1 - gone)
end

-- A centered row of cooldowns that one leaves and rejoins
---@param canvas Frame
---@param height number
---@param width number
---@return boolean
local function DrawDynamicSample(canvas, height, width)
    local parts = SampleParts(canvas)
    local driver = parts.driver
    driver.parts, driver.t = parts, 0
    driver.icons = SampleIcons({ CooldownViewerCategory.Essential, CooldownViewerCategory.Utility }, 3)
    driver.size, driver.width, driver.height = min(height, floor((width - 2) / 3)), width, height
    StepDynamic(driver, 0)
    driver:SetScript('OnUpdate', StepDynamic)
    driver:Show()
    return true
end

-- Three of the spec's tracked buffs, two with stacks
---@param canvas Frame
---@param height number
---@param width number
---@return boolean
local function DrawAuraSample(canvas, height, width)
    local parts = SampleParts(canvas)
    local icons = SampleIcons({ CooldownViewerCategory.TrackedBuff, CooldownViewerCategory.TrackedBar }, 3)
    local placed = SampleRow(parts, icons, 3, min(height, floor((width - 2) / 3)), width, height)
    for i, icon in ipairs(placed) do
        local stack = parts.stacks[i]
        if SAMPLE_STACKS[i] then
            GUI:ApplyFont(stack, 'normal')
            stack:SetText(SAMPLE_STACKS[i])
            stack:ClearAllPoints()
            stack:NCSetPoint('BOTTOMRIGHT', icon, 'BOTTOMRIGHT', 1, 0)
            stack:Show()
        end
    end
    return true
end

-- A word in the accent
---@param canvas Frame
---@return boolean
local function DrawTextSample(canvas)
    local fs = canvas.nuiTextSample or canvas:CreateFontString(nil, 'OVERLAY')
    canvas.nuiTextSample = fs
    GUI:ApplyFont(fs, 'large')
    fs:SetText('Abc')
    fs:SetTextColor(Theme.accent[1], Theme.accent[2], Theme.accent[3], 1)
    fs:ClearAllPoints()
    fs:NCSetPoint('CENTER', canvas, 'CENTER', 0, 0)
    fs:Show()
    return true
end

-- A ring in the accent until Texture exists
---@param canvas Frame
---@param height number
---@return boolean
local function DrawTextureSample(canvas, height)
    local texture = canvas.nuiTextureSample or canvas:CreateTexture(nil, 'ARTWORK')
    canvas.nuiTextureSample = texture
    texture:SetTexture(NRSKNUI.Media.Ring)
    texture:SetVertexColor(Theme.accent[1], Theme.accent[2], Theme.accent[3], 1)
    texture:ClearAllPoints()
    texture:NCSetSize(height, height)
    texture:NCSetPoint('CENTER', canvas, 'CENTER', 0, 0)
    texture:NCDisablePixelSnap()
    texture:Show()
    return true
end

-- Page --

local ROW_HEIGHT = 48
local ROW_PICTURE_HEIGHT = 40
local ROW_PICTURE_WIDTH = 84

-- A type that isn't built yet shows grayed out
local NEW_TYPES = {
    {
        text = L['Icon'],
        description = L['Shows a spell, aura or item icon with its cooldown and charges'],
        draw = DrawIconSample,
        create = function() NewIcon() end,
    },
    {
        text = L['Progress Bar'],
        description = L['Shows a bar that fills or drains, with an icon, name and timer'],
        draw = DrawProgressSample,
        create = function() NewProgressBar() end,
    },
    {
        text = L['Text'],
        description = L['Shows text with timers, stacks and names'],
        draw = DrawTextSample,
        create = function() NewText() end,
    },
    {
        text = L['Group'],
        description = L['Moves and sets up several displays at the same time'],
        draw = DrawGroupSample,
        create = function() NewGroup(false) end,
    },
    {
        text = L['Dynamic Group'],
        description = L['A group that automatically positions its displays'],
        draw = DrawDynamicSample,
        create = function() NewGroup(true) end,
    },
    {
        text = L['Aura Group'],
        description = L['Shows every buff or debuff that matches its filters, one icon each'],
        draw = DrawAuraSample,
        create = function() NewAuraGroup() end,
    },
    {
        text = L['Texture'],
        description = L['Shows an image of your choice'],
        draw = DrawTextureSample,
        disabled = true,
    },
}

---@param page table
local function BuildNewPage(page)
    -- The last row's spacing and the card's padding match its side padding
    local gap, edge = Theme.paddingSmall, Theme.paddingMedium - Theme.paddingSmall
    local card = page:Card(L['New Display'], 'all')
    for i, entry in ipairs(NEW_TYPES) do
        local create = entry.create
        card:Row(ROW_HEIGHT, i == #NEW_TYPES and edge or gap):Icon({
            width = 1,
            row = true,
            rowHeight = ROW_HEIGHT,
            size = ROW_PICTURE_HEIGHT,
            previewWidth = ROW_PICTURE_WIDTH,
            showBorder = false,
            disabled = entry.disabled,
            draw = entry.draw,
            text = { text = entry.text, description = entry.description, color = Theme.accent, size = 'large' },
            tooltipTitle = entry.text,
            tooltip = entry.description,
            onClick = create and function(button)
                if button == 'LeftButton' then
                    create()
                end
            end,
        })
    end
end

-- Exports --

Shared.BuildNewPage = BuildNewPage
