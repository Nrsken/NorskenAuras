---@class NorskenAuras
local NRSKNUI = _G.NorskenAuras
local L = NRSKNUI.Libs.AL

--[[
Opens the icon and texture browsers from a page, theirs come from NorskenAuras_Browser once that has loaded
]]

local CopyTable = CopyTable
local tonumber = tonumber
local tostring = tostring
local type = type

local BROWSER = 'NorskenAuras_Browser'
local PICTURE_SIZE = 24

---@class CDMBrowser
local Browser = {}
NRSKNUI.CDMBrowser = Browser

Browser.ICONS = 'cdm:iconpicker'
Browser.TEXTURES = 'cdm:texturepicker'

-- A page's key to the function building it, filled by the browser addon
Browser.pages = {} ---@type table<string, fun(page: table)>

---Open a browser for one field, picks show on the display and only Okay keeps one
---@param key string Browser.TEXTURES or Browser.ICONS, an icon can switch to both
---@param field CDMBrowserField
function Browser:Open(key, field)
    if not NRSKNUI:LoadIconSearch() or not NRSKNUI:LoadPart(BROWSER) then return end

    self.value, self.apply, self.restore, self.returnKey = field.value, field.apply, field.restore, self.currentKey
    -- A copy, as the display's own style changes with each pick
    self.style = field.style and CopyTable(field.style)
    if self.style then
        self.width, self.height = self.style.Width, self.style.Height
    end
    self.search, self.category, self.pick = '', nil, nil
    -- An icon that holds a name came from the textures
    self.navigate(type(field.value) == 'string' and self.TEXTURES or key)
end

---The small picture beside a box, showing what it holds
---@param row table
---@param config CDMBrowserPicture
---@return fun(value: (number|string)?) redraw with another icon or the style's changes
function Browser:Picture(row, config)
    local style, onClick = config.style, config.onClick
    local draw = style and function(canvas, size)
        return NRSKNUI.CDMThumbnail:Draw(canvas, { type = 'texture', Style = style }, size)
    end
    local icon = row:Icon({
        fixedWidth = PICTURE_SIZE,
        size = PICTURE_SIZE,
        yOffset = -14,
        conditions = config.conditions,
        texture = config.value or NRSKNUI.QuestionMarkTexture,
        draw = draw,
        tooltip = onClick and (style and L['Browse textures'] or L['Browse icons']),
        onClick = onClick and function(button)
            if button == 'LeftButton' then
                onClick()
            end
        end,
    })
    return function(value)
        if draw then
            icon:DrawCanvas(draw, PICTURE_SIZE)
        else
            icon:SetTexture(value)
        end
    end
end

---A box for an icon's file ID or atlas name, with its picture opening the browser
---@param row table
---@param label string
---@param config CDMBrowserIconBox
function Browser:IconBox(row, label, config)
    local value = config.value
    local text = value and tostring(value) or ''
    row:EditBox(label, {
        width = 'fill',
        conditions = config.conditions,
        tooltip = config.tooltip,
        notice = value and NRSKNUI.CDMDisplayTab.ArtNotice(text),
        value = text,
        mixed = config.mixed,
        callback = function(typed)
            config.callback(tonumber(typed) or (typed ~= '' and typed or nil))
        end,
    })
    self:Picture(row, { value = value, conditions = config.conditions, onClick = config.onClick })
end
