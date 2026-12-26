---@class NorskenAuras
local NRSKNUI = _G.NorskenAuras
local IconSearch = NRSKNUI.IconSearch
local Browser = NRSKNUI.CDMBrowser
local Theme = NRSKNUI.Theme
local Kaji = NRSKNUI.Kaji
local L = NRSKNUI.Libs.AL
local GUI = NRSKNUI.GUI

--[[
The toolbar, grid and footer the icon and texture browsers share, each brings its lists and search as a source
]]

local GameTooltip_Hide = GameTooltip_Hide
local cocreate = coroutine.create
local CreateFrame = CreateFrame
local strlower = string.lower
local strtrim = string.trim
local floor = math.floor
local ceil = math.ceil
local ipairs = ipairs
local max = math.max
local min = math.min
local Mixin = Mixin

local NewTimer = C_Timer.NewTimer

-- Pick --

local previewing = false -- The display holds a pick that isn't kept yet

local function ShowPick()
    local pick = Browser.pick
    if not pick then return end
    previewing = true
    Browser.apply(Browser.value, pick.width, pick.height)
end

---@param quiet boolean? only the values, nothing is drawn again
local function TakeBack(quiet)
    if not previewing then return end
    previewing = false
    Browser.restore(quiet)
end

-- Grid --

local TILE_GAP = 4
local MARGIN = Theme.paddingSmall -- Around the toolbar and the tiles, as around a tab strip
local TOOLBAR_INSET = Theme.borderSize + Theme.barInset
local FILTER_WIDTH = 180
local KIND_WIDTH = 110
local PICTURE_SIZE = 24
local LOAD_BAR_WIDTH = 240
local LOAD_BAR_HEIGHT = 10
local NO_ENTRIES = {}

-- What an icon can be picked from
local KINDS = {
    { value = Browser.ICONS, text = L['Icons'] },
    { value = Browser.TEXTURES, text = L['Textures'] },
}

---@class CDMBrowserToolbar : Frame, BackdropTemplate
---@field cornerTicks Texture[]
---@field Icon fun(self: CDMBrowserToolbar, config: table): Frame

---@class CDMBrowserGrid : Frame
---@field source CDMBrowserSource
---@field entries CDMBrowserEntry[]
---@field tiles CDMBrowserTile[]
---@field columns number
---@field first number? the first entry in view
---@field hovered CDMBrowserTile?
---@field width number? the view's, as last laid out
---@field height number?
---@field footer KajiGUIFooterBar
---@field toolbar CDMBrowserToolbar
---@field searchBox KajiGUISearchBox
---@field tools Frame[] the toolbar's pooled widgets
---@field Redraw fun(value: (number|string)?) the toolbar's picture
---@field searchTimer table?
---@field scrollFrame ScrollFrame
---@field scrollChild Frame
---@field scrollbar table
---@field hint FontString
---@field loading Frame
---@field loadTrack Frame
---@field loadBar StatusBar
local GridMixin = {}

---@param tile CDMBrowserTile
local function ShowTileTooltip(tile)
    NRSKNUI:ShowIconTooltip(tile, tile.entry.name, tile.entry.texture)
end

---@return CDMBrowserTile
function GridMixin:CreateTile()
    local tile = CreateFrame('Button', nil, self.scrollChild) ---@type CDMBrowserTile
    tile:NCSetSize(self.source.tileSize, self.source.tileSize)
    tile.grid = self

    tile.background = tile:CreateTexture(nil, 'BACKGROUND')
    tile.background:SetAllPoints()
    tile.picture = tile:CreateTexture(nil, 'ARTWORK')
    tile:NCAddBorders()
    local highlight = tile:CreateTexture(nil, 'HIGHLIGHT')
    highlight:NCSetInside(tile, 1, 1)
    highlight:SetColorTexture(1, 1, 1, 0.2)
    highlight:SetBlendMode('ADD')

    tile:RegisterForClicks('LeftButtonUp')
    tile:SetScript('OnClick', function(button)
        button.grid:Pick(button.entry)
    end)
    tile:SetScript('OnEnter', function(button)
        button.grid.hovered = button
        ShowTileTooltip(button)
    end)
    tile:SetScript('OnLeave', function(button)
        button.grid.hovered = nil
        GameTooltip_Hide()
    end)
    return tile
end

---@param tile CDMBrowserTile
function GridMixin:PaintTile(tile)
    local bg = Theme.bgDark
    tile.background:SetColorTexture(bg[1], bg[2], bg[3], 1)
    local picked = self.source.Value(tile.entry.texture) == Browser.value
    local color = picked and Theme.accent or Theme.border
    tile:SetBorderColor(color[1], color[2], color[3], 1)
end

function GridMixin:PaintTiles()
    for _, tile in ipairs(self.tiles) do
        if tile:IsShown() then
            self:PaintTile(tile)
        end
    end
end

-- Shows it on the display, only Okay keeps it
---@param entry CDMBrowserEntry
function GridMixin:Pick(entry)
    local source = self.source
    Browser.pick, Browser.value = entry, source.Value(entry.texture)
    if source.OnPick then
        source.OnPick(entry)
    end
    self.Redraw(Browser.value)
    self.footer.text:SetText(entry.name)
    ShowPick()
    self:PaintTiles()
end

-- Only the rows in view have tiles, so a long list makes no more frames than fit
---@param force boolean? the entries or the size changed, not only the scroll
function GridMixin:Layout(force)
    local source, columns, entries = self.source, self.columns, self.entries
    local step = source.tileSize + TILE_GAP
    local first = max(0, floor((self.scrollFrame:GetVerticalScroll() - MARGIN) / step)) * columns + 1
    if first == self.first and not force then return end
    self.first = first

    local last = min(#entries, first + (ceil(self.scrollFrame:GetHeight() / step) + 1) * columns - 1)
    local used = 0
    for index = first, last do
        used = used + 1
        local tile = self.tiles[used]
        if not tile then
            tile = self:CreateTile()
            self.tiles[used] = tile
        end

        local column, row = (index - 1) % columns, floor((index - 1) / columns)
        tile:ClearAllPoints()
        tile:NCSetPoint('TOPLEFT', self.scrollChild, 'TOPLEFT', MARGIN + column * step, -(MARGIN + row * step))

        local entry = entries[index]
        tile.entry = entry
        source.Draw(tile, entry)
        self:PaintTile(tile)
        tile:Show()
        -- Scrolled by a row, the tile under the mouse stays but shows another entry
        if tile == self.hovered then
            ShowTileTooltip(tile)
        end
    end

    for i = used + 1, #self.tiles do
        self.tiles[i]:Hide()
    end
end

---@param width number
---@return number columns
---@return number height
function GridMixin:Measure(width)
    local step = self.source.tileSize + TILE_GAP
    local columns = max(1, floor((width - MARGIN * 2 + TILE_GAP) / step))
    return columns, ceil(#self.entries / columns) * step - TILE_GAP + MARGIN * 2
end

-- Size the content to the entries and the width, then fill what's in view
function GridMixin:Refresh()
    local width, visible = self.scrollFrame:GetWidth(), self.scrollFrame:GetHeight()
    self.width, self.height = width, visible
    -- Not laid out yet, OnLayout comes back
    if width <= 0 then return end

    local columns, height = self:Measure(width)
    if height > visible then
        width = width - Theme.scrollbarWidth
        columns, height = self:Measure(width)
    end
    self.columns = columns
    self.scrollChild:NCSetSize(width, height)
    self.scrollbar:UpdateVisibility(height, visible)
    self.scrollFrame:UpdateScrollChildRect()
    self:Layout(true)
end

-- From the page too, as a grid placed at its last size raises no OnSizeChanged
function GridMixin:OnLayout()
    local width, height = self.scrollFrame:GetSize()
    if width ~= self.width or height ~= self.height then
        self:Refresh()
    end
end

---@param entries CDMBrowserEntry[]
---@param hint string? shown in place of the entries
function GridMixin:SetEntries(entries, hint)
    self.entries = entries
    self.scrollbar:SetValue(0)
    self.scrollFrame:SetVerticalScroll(0)
    self:Refresh()
    self.hint:SetText(hint or '')
end

-- Nothing is searched before every list is in, so results never fill in late
function GridMixin:Search()
    if self.source.loaded then
        self:SetEntries(self.source.Find(strlower(strtrim(Browser.search))))
    end
end

function GridMixin:CancelSearch()
    if self.searchTimer then
        self.searchTimer:Cancel()
        self.searchTimer = nil
    end
end

function GridMixin:QueueSearch()
    self:CancelSearch()
    self.searchTimer = NewTimer(IconSearch.DELAY, function()
        self.searchTimer = nil
        self:Search()
    end)
end

-- Runs while the page shows, so closing the window or entering combat pauses the load
---@param self Frame
local function OnLoadUpdate(self)
    local grid = self.grid ---@type CDMBrowserGrid
    local source = grid.source
    local thread = source.loader or cocreate(source.Load)
    -- Cleared first, so a load that raises starts over on the next open
    source.loader = nil
    self:Hide()
    local done, progress = IconSearch.Continue(thread)
    if done then
        source.loaded = true
        grid:Search()
        return
    end

    source.loader = thread
    self:Show()
    if progress then
        grid.hint:SetText(source.loadingText)
        grid.loadBar:SetValue(progress)
        grid.loadTrack:Show()
    end
end

function GridMixin:Restyle()
    local accent, muted = Theme.accent, Theme.textMuted
    Kaji.RefreshBackdrop(self.toolbar)
    GUI:PaintCornerTicks(self.toolbar.cornerTicks)
    Kaji.RefreshBackdrop(self.loadTrack)
    self.loadBar:SetStatusBarColor(accent[1], accent[2], accent[3], 1)
    self.hint:SetTextColor(muted[1], muted[2], muted[3], 1)
    self:PaintTiles()
end

function GridMixin:OnAcquire(parent)
    self:SetParent(parent)
    self:ClearAllPoints()
    self.loadTrack:Hide()
    self:Restyle()

    local source, toolbar, searchBox = self.source, self.toolbar, self.searchBox
    -- The box keeps its text while the page is built again
    if Browser.search == '' then
        searchBox.Clear()
        self:CancelSearch()
    end
    searchBox:ClearAllPoints()
    searchBox:NCSetPoint('RIGHT', toolbar, 'RIGHT', -(TOOLBAR_INSET + PICTURE_SIZE), 0)
    local x = TOOLBAR_INSET
    ---@param filter Frame
    ---@param width number
    local function Place(filter, width)
        filter:NCSetWidth(width)
        filter:NCSetPoint('LEFT', toolbar, 'LEFT', x, 0)
        self.tools[#self.tools + 1] = filter
        x = x + width + Theme.barInset
    end
    -- Only a texture field comes with a style, an icon takes both
    if not Browser.style then
        Place(GUI:CreateDropdown(toolbar, nil, {
            bare = true,
            options = KINDS,
            value = source.key,
            callback = function(key)
                Browser.search = ''
                Browser.navigate(key)
            end,
        }), KIND_WIDTH)
    end
    if source.AddFilter then
        Place(source.AddFilter(toolbar, function() self:Search() end), FILTER_WIDTH)
    end
    -- The box has the gap to the filter inside it
    searchBox:NCSetPoint('LEFT', toolbar, 'LEFT', x - Theme.barInset, 0)
    self.Redraw = Browser:Picture(toolbar, { value = Browser.value, style = Browser.style })

    self:Show()
    self:SetEntries(NO_ENTRIES)
    self:Search()
    self.loading:SetShown(not source.loaded)
end

function GridMixin:OnRelease()
    self:CancelSearch()
    self.loading:Hide()
    GUI:ReleaseAll(self.tools)
    self:SetEntries(NO_ENTRIES)
end

---@param source CDMBrowserSource
---@return CDMBrowserGrid
local function CreateGrid(source)
    local frame = Mixin(CreateFrame('Frame'), GridMixin)
    frame.source, frame.entries, frame.tiles, frame.columns = source, NO_ENTRIES, {}, 1
    frame.tools = {}

    -- A panel as a page's tab strip is
    local toolbar = CreateFrame('Frame', nil, frame, 'BackdropTemplate') ---@type CDMBrowserToolbar
    toolbar:NCSetPoint('TOPLEFT', frame, 'TOPLEFT', MARGIN, -MARGIN)
    toolbar:NCSetPoint('TOPRIGHT', frame, 'TOPRIGHT', -MARGIN, -MARGIN)
    toolbar:NCSetHeight(GUI:SearchBoxHeight() + Theme.borderSize * 2)
    GUI:SetBackdrop(toolbar, { bg = 'bgMedium', border = 'border', edgeSize = 'borderSize' })
    toolbar.cornerTicks = GUI:CreateCornerTicks(toolbar, toolbar)
    frame.toolbar = toolbar
    GUI.RegisterCallback(toolbar, 'ThemeChanged', function() frame:Restyle() end)

    -- Takes a picture as a page's row does
    function toolbar:Icon(config)
        local icon = GUI:CreateIcon(self, nil, config)
        icon:NCSetPoint('RIGHT', self, 'RIGHT', -TOOLBAR_INSET, 0)
        frame.tools[#frame.tools + 1] = icon
        return icon
    end

    frame.searchBox = GUI:CreateSearchBox(toolbar, {
        onChanged = function(text)
            Browser.search = text
            frame:QueueSearch()
        end,
    })

    local scrollFrame = CreateFrame('ScrollFrame', nil, frame)
    scrollFrame:SetClipsChildren(true)
    scrollFrame:NCSetPoint('TOPLEFT', toolbar, 'BOTTOMLEFT', -MARGIN, 0)
    scrollFrame:NCSetPoint('BOTTOMRIGHT', frame, 'BOTTOMRIGHT', 0, 0)
    frame.scrollFrame = scrollFrame

    local scrollChild = CreateFrame('Frame', nil, scrollFrame)
    scrollChild:NCSetSize(1, 1)
    scrollFrame:SetScrollChild(scrollChild)
    frame.scrollChild = scrollChild

    frame.scrollbar = GUI:CreateScrollbar(scrollFrame, {
        width = Theme.scrollbarWidth,
        thumbHeight = 40,
        padding = { top = -1, bottom = -1, right = 0 },
        scrollStep = source.tileSize + TILE_GAP,
        anchorToScrollFrame = true,
    })
    frame.scrollbar.onValueChanged = function() frame:Layout() end
    scrollFrame:HookScript('OnSizeChanged', function() frame:OnLayout() end)

    local hint = frame:CreateFontString(nil, 'OVERLAY')
    GUI:ApplyFont(hint, 'normal')
    hint:NCSetPoint('TOP', scrollFrame, 'TOP', 0, -16)
    frame.hint = hint

    local loading = CreateFrame('Frame', nil, frame)
    loading:SetAllPoints()
    loading:SetScript('OnUpdate', OnLoadUpdate)
    loading.grid = frame
    frame.loading = loading

    local loadTrack = CreateFrame('Frame', nil, loading, 'BackdropTemplate')
    loadTrack:NCSetSize(LOAD_BAR_WIDTH, LOAD_BAR_HEIGHT)
    loadTrack:NCSetPoint('TOP', hint, 'BOTTOM', 0, -8)
    GUI:SetBackdrop(loadTrack, { bg = 'bgDark', bgAlpha = 0.9, border = 'widgetBorder', borderAlpha = 1 })
    frame.loadTrack = loadTrack

    local loadBar = CreateFrame('StatusBar', nil, loadTrack)
    loadBar:NCSetInside(loadTrack, 1, 1)
    loadBar:SetStatusBarTexture(NRSKNUI.WhiteTexture)
    loadBar:SetMinMaxValues(0, 1)
    frame.loadBar = loadBar

    return frame
end

-- Page --

local function Back()
    Browser.navigate(Browser.returnKey)
end

local footer = GUI:CreateFooterBar(NRSKNUI.GUIFrame.content.frame)
footer:Hide()
footer:AddButton(L['Cancel'], { neutral = true, callback = Back })
footer:AddButton(L['Okay'], {
    callback = function()
        previewing = false
        Back()
    end,
})

-- The footer is there as long as the browser, so every way out but Okay takes the pick back
-- A window closed for combat shows the pick again once it's back
footer:SetScript('OnHide', function() TakeBack() end)
footer:SetScript('OnShow', ShowPick)
-- A reload or logout hides nothing and by then the defaults a redraw reads can be gone
footer:RegisterEvent('PLAYER_LOGOUT')
footer:SetScript('OnEvent', function() TakeBack(true) end)

---@param key string
---@param source CDMBrowserSource
function Browser:AddPage(key, source)
    source.key = key
    Kaji:RegisterWidgetType(source.gridType, function()
        local grid = CreateGrid(source)
        grid.footer = footer
        return grid
    end)

    self.pages[key] = function(page)
        footer.text:SetText(self.pick and self.pick.name or '')
        page:SetFooter(footer)
        page:Fill(source.gridType)
    end
end
