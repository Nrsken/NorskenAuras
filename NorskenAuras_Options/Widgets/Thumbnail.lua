---@class NorskenAuras
local NRSKNUI = _G.NorskenAuras
---@class CDMModule
local CDM = NRSKNUI:GetModule('CDM')

local UnitPowerType = UnitPowerType
local CreateFrame = CreateFrame
local floor = math.floor
local ipairs = ipairs
local unpack = unpack
local abs = math.abs
local cos = math.cos
local max = math.max
local rad = math.rad
local sin = math.sin

local WHITE = NRSKNUI.WhiteTexture
local QUESTION_MARK = NRSKNUI.QuestionMarkTexture
local FILL = 0.7 -- how full the mini bar is drawn

-- The WA-style group pictures, at 32px: width, height, colour, and the offset below the piece above.
local GROUP_BLOCKS = {
    { 24, 8,  { 0.8, 0, 0, 0.5 } },
    { 20, 20, { 0.2, 0.8, 0.2, 0.5 }, 5 },
    { 20, 12, { 0.1, 0.25, 1, 0.5 },  8, -5 },
}
local DYNAMIC_BLOCKS = {
    { 24, 6,  { 0.8, 0, 0, 1 } },
    { 12, 12, { 0.2, 0.8, 0.2, 1 }, -2 },
    { 30, 4,  { 0.1, 0.25, 1, 1 },  -2 },
}

---@class NRSKNUI.CDMThumbnail
local Thumbnail = {}
NRSKNUI.CDMThumbnail = Thumbnail

---@param host Frame
---@return CDMThumbnailParts
local function Parts(host)
    local parts = host.nuiThumb
    if parts then return parts end
    parts = {} ---@type CDMThumbnailParts
    parts.bar = CreateFrame('Frame', nil, host)
    parts.barBg = parts.bar:CreateTexture(nil, 'BACKGROUND')
    parts.barBg:SetAllPoints()
    parts.barBg:SetTexture(WHITE)
    parts.fill = parts.bar:CreateTexture(nil, 'ARTWORK')
    parts.icon = host:CreateTexture(nil, 'ARTWORK')
    parts.blocks = {}
    for i = 1, 3 do
        parts.blocks[i] = host:CreateTexture(nil, 'ARTWORK')
    end
    parts.art = host:CreateTexture(nil, 'ARTWORK')
    parts.line = host:CreateTexture(nil, 'OVERLAY')
    parts.line:SetColorTexture(1, 1, 1, 1)
    for _, texture in ipairs({ parts.barBg, parts.fill, parts.icon, parts.line, parts.art, unpack(parts.blocks) }) do
        texture:NCDisablePixelSnap()
    end
    parts.anim = CreateFrame('Frame', nil, host)
    parts.text = host:CreateFontString(nil, 'OVERLAY')
    parts.text:SetPoint('CENTER')
    host.nuiThumb = parts
    return parts
end

---@param parts CDMThumbnailParts
local function HideAll(parts)
    parts.bar:Hide()
    parts.icon:Hide()
    parts.art:Hide()
    for _, block in ipairs(parts.blocks) do block:Hide() end
    parts.line:Hide()
    parts.anim:Hide()
    parts.anim:SetScript('OnUpdate', nil)
    parts.text:Hide()
end

---The bar's fill colour as it would draw outside combat: custom, class, or the current power's.
---@param style table
---@return number[]
local function BarColor(style)
    if style.BarColorMode == 'class' then return { NRSKNUI:GetClassColor(NRSKNUI.MyClass):GetRGBA() } end
    if style.BarColorMode == 'power' then
        local color = NRSKNUI.Colors.power[UnitPowerType('player')]
        if color then return { color:GetRGB() } end
    end
    return style.BarColor
end

---@param host Frame
---@param display CDMDisplay a bar
---@param size number
---@param texture string|number? the bar's icon
local function DrawBar(host, display, size, texture)
    local parts = Parts(host)
    local style = display.Style
    local vertical = style.Orientation == 'VERTICAL'
    local reverse = style.ReverseFill
    local length, thickness = size - 4, floor(size * 0.5)

    local bar, icon, fill = parts.bar, parts.icon, parts.fill
    bar:ClearAllPoints()
    icon:ClearAllPoints()
    local barLength = length
    if style.IconShow then
        barLength = length - thickness
        icon:NCSetSize(thickness, thickness)
        NRSKNUI:SetIconArt(icon, texture or QUESTION_MARK)
        icon:NCSetZoom()
        icon:Show()
    end

    local side = style.IconSide
    if vertical then
        local top = side == 'TOP' or side == 'LEFT'
        bar:NCSetSize(thickness, barLength)
        if style.IconShow then
            icon:NCSetPoint(top and 'TOP' or 'BOTTOM', host, top and 'TOP' or 'BOTTOM', 0, top and -2 or 2)
            bar:NCSetPoint(top and 'TOP' or 'BOTTOM', icon, top and 'BOTTOM' or 'TOP')
        else
            bar:NCSetPoint('CENTER', host, 'CENTER')
        end
    else
        local left = side == 'LEFT' or side == 'TOP'
        bar:NCSetSize(barLength, thickness)
        if style.IconShow then
            icon:NCSetPoint(left and 'LEFT' or 'RIGHT', host, left and 'LEFT' or 'RIGHT', left and 2 or -2, 0)
            bar:NCSetPoint(left and 'LEFT' or 'RIGHT', icon, left and 'RIGHT' or 'LEFT')
        else
            bar:NCSetPoint('CENTER', host, 'CENTER')
        end
    end

    parts.barBg:SetVertexColor(unpack(style.BackgroundColor))
    fill:SetTexture(NRSKNUI:GetStatusbar(style))
    fill:SetVertexColor(unpack(BarColor(style)))
    fill:ClearAllPoints()
    if vertical then
        local from = reverse and 'TOP' or 'BOTTOM'
        fill:NCSetPoint(from .. 'LEFT', bar, from .. 'LEFT')
        fill:NCSetPoint(from .. 'RIGHT', bar, from .. 'RIGHT')
        fill:NCSetHeight(barLength * FILL)
    else
        local from = reverse and 'RIGHT' or 'LEFT'
        fill:NCSetPoint('TOP' .. from, bar, 'TOP' .. from)
        fill:NCSetPoint('BOTTOM' .. from, bar, 'BOTTOM' .. from)
        fill:NCSetWidth(barLength * FILL)
    end
    bar:Show()
end

---@param parts CDMThumbnailParts
---@param host Frame
---@param blocks table[]
---@param scale number
local function StackBlocks(parts, host, blocks, scale)
    local previous
    for i, spec in ipairs(blocks) do
        local block = parts.blocks[i]
        block:ClearAllPoints()
        block:NCSetSize(spec[1] * scale, spec[2] * scale)
        block:SetColorTexture(unpack(spec[3]))
        block:SetAlpha(1)
        if previous then
            block:NCSetPoint('TOP', previous, 'BOTTOM', (spec[5] or 0) * scale, (spec[4] or 0) * scale)
        else
            block:NCSetPoint('TOP', host, 'TOP', 0, -6 * scale)
        end
        block:Show()
        previous = block
    end
end

-- The dynamic group picture: the middle block slides into the top one and back, every 3s.
---@param anim Frame
---@param elapsed number
local function Animate(anim, elapsed)
    anim.elapsed = (anim.elapsed + elapsed) % 3
    local t, block = anim.elapsed, anim.block
    local scale = anim.scale
    if t < 0.5 then
        block:NCSetPoint('TOP', anim.top, 'BOTTOM', 0, (-2 + 28 * t) * scale)
        block:SetAlpha(1 - 2 * t)
    elseif t >= 1.5 and t < 2 then
        block:NCSetPoint('TOP', anim.top, 'BOTTOM', 0, (-2 + 28 * (2 - t)) * scale)
        block:SetAlpha(2 * t - 3)
    end
end

---Draw a texture display's art in the middle of its host, as large as fits
---@param art Texture
---@param host Frame
---@param style NorskenCore.IconStyle
---@param size number
function Thumbnail:DrawArt(art, host, style, size)
    local turn = rad(style.Rotation)
    local along, across = abs(cos(turn)), abs(sin(turn))
    -- Its corners reach further once turned, so it shrinks to stay inside
    local scale = size / max(style.Width * along + style.Height * across, style.Width * across + style.Height * along)
    NRSKNUI:StyleArt(art, style)
    art:SetVertexColor(unpack(style.Color))
    art:SetDesaturated(style.Desaturate)
    art:ClearAllPoints()
    art:NCSetSize(style.Width * scale, style.Height * scale)
    art:NCSetPoint('CENTER', host, 'CENTER')
end

---Draw a WeakAuras-style picture of a display into `host`; false when a plain texture shows it better.
---@param host Frame
---@param display table
---@param size number
---@param texture string|number? the display's icon, for a bar's icon
---@return boolean drawn
function Thumbnail:Draw(host, display, size, texture)
    local parts = Parts(host)
    HideAll(parts)

    if display.type == 'bar' then
        DrawBar(host, display, size, texture)
        return true
    end
    if display.type == 'text' then
        local element = display.SubRegions[1]
        if not element then return false end
        parts.text:SetFontStyle(element, floor(size * 0.45), nil, nil, true)
        parts.text:SetTextColor(unpack(element.Color))
        parts.text:SetText('Abc')
        parts.text:Show()
        return true
    end
    if display.type == 'texture' then
        self:DrawArt(parts.art, host, display.Style, size)
        parts.art:Show()
        return true
    end
    if display.Icon or not CDM.GROUP_TYPES[display.type] then return false end

    local scale = size / 32
    if display.type == 'group' then
        StackBlocks(parts, host, GROUP_BLOCKS, scale)
        return true
    end

    StackBlocks(parts, host, DYNAMIC_BLOCKS, scale)
    parts.line:NCSetSize(1, size)
    parts.line:ClearAllPoints()
    parts.line:NCSetPoint('CENTER', host, 'CENTER')
    parts.line:Show()
    local anim = parts.anim
    anim.elapsed, anim.scale, anim.top, anim.block = 0, scale, parts.blocks[1], parts.blocks[2]
    anim:SetScript('OnUpdate', Animate)
    anim:Show()
    return true
end
