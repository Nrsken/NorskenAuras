---@class NorskenAuras
local NRSKNUI = _G.NorskenAuras
---@class CDMModule
local CDM = NRSKNUI:GetModule('CDM')
local Browser = NRSKNUI.CDMBrowser
local Apply = NRSKNUI.Enum.Apply
local Theme = NRSKNUI.Theme
local L = NRSKNUI.Libs.AL
local rowH = Theme.rowHeight

---@class NRSKNUI.CDMDisplayTab
local DisplayTab = NRSKNUI.CDMDisplayTab

local max = math.max
local min = math.min

-- The Width and Height sliders' end, some of the game's art is far bigger
DisplayTab.MAX_TEXTURE_SIZE = 1000

local BLEND_MODES = {
    { value = 'BLEND', text = L['Opaque'] },
    { value = 'ADD', text = L['Glow'], tooltip = L['Adds its light to what is behind it, so black turns see-through.'] },
}

---The warning on a Texture box whose art the game doesn't have
---@param art string
---@return table?
function DisplayTab.ArtNotice(art)
    if NRSKNUI:IsArt(art) then return nil end
    return { level = 'warning', text = L['The game has no texture with this name.'] }
end

---@param card table
---@param style NorskenCore.IconStyle
---@param set fun(path: string[], value: any, part: NorskenCore.Apply, more: boolean?)
---@param mixed fun(path: (string|number)[], default: any?): KajiGUIMixedEntry[]?
---@param refreshTree fun() the sidebar draws the texture too
---@param keep fun(keys: string[]): fun(quiet: boolean?)
function DisplayTab.TextureSettings(card, style, set, mixed, refreshTree, keep)
    local redraw ---@type fun()
    ---@param key string
    ---@param value any
    ---@param part NorskenCore.Apply
    local function change(key, value, part)
        set({ key }, value, part)
        redraw()
        refreshTree()
    end

    local textureRow = card:Row(rowH)
    textureRow:EditBox(L['Texture'], {
        width = 'fill',
        tooltip = L['A file ID, a file path or an atlas name.'],
        notice = DisplayTab.ArtNotice(style.Texture),
        value = style.Texture,
        mixed = mixed({ 'Texture' }),
        callback = function(text)
            -- An empty box goes back to the texture a new display starts with
            change('Texture', text ~= '' and text or CDM.TEXTURE_STYLE_TEMPLATE.Texture, Apply.Look)
            card:Rebuild()
        end,
    })
    redraw = Browser:Picture(textureRow, {
        style = style,
        onClick = function()
            local back = keep({ 'Texture', 'Width', 'Height' })
            Browser:Open(Browser.TEXTURES, {
                value = style.Texture,
                style = style,
                apply = function(texture, width, height)
                    -- The pick before may have brought a size
                    back(true)
                    -- Art with proportions of its own brings its size
                    if width and height then
                        local scale = min(1, DisplayTab.MAX_TEXTURE_SIZE / max(width, height))
                        set({ 'Width' }, width * scale, Apply.Layout, true)
                        set({ 'Height' }, height * scale, Apply.Layout, true)
                    end
                    set({ 'Texture' }, texture, Apply.Layout)
                    refreshTree()
                end,
                restore = function(quiet)
                    back(quiet)
                    refreshTree()
                end,
            })
        end,
    })

    local colorRow = card:Row(rowH)
    colorRow:ColorPicker(L['Color'], {
        width = 0.5,
        value = style.Color,
        mixed = mixed({ 'Color' }),
        callback = function(r, g, b, a) change('Color', { r, g, b, a }, Apply.Color) end,
    })
    colorRow:Dropdown(L['Blend Mode'], {
        width = 0.5,
        options = BLEND_MODES,
        value = style.BlendMode,
        mixed = mixed({ 'BlendMode' }),
        callback = function(value) change('BlendMode', value, Apply.Look) end,
    })

    card:Row(rowH):Slider(L['Rotation'], {
        width = 1,
        min = 0,
        max = 360,
        step = 1,
        value = style.Rotation,
        mixed = mixed({ 'Rotation' }),
        callback = function(value) change('Rotation', value, Apply.Look) end,
    })

    local lookRow = card:Row(rowH)
    lookRow:Checkbox(L['Mirror'], {
        width = 0.5,
        value = style.Mirror,
        mixed = mixed({ 'Mirror' }),
        callback = function(checked) change('Mirror', checked, Apply.Look) end,
    })
    lookRow:Checkbox(L['Desaturate'], {
        width = 0.5,
        value = style.Desaturate,
        mixed = mixed({ 'Desaturate' }),
        callback = function(checked) change('Desaturate', checked, Apply.Color) end,
    })
end
