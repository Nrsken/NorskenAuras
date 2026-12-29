---@class NorskenAuras
local NRSKNUI = _G.NorskenAuras
---@class CDMModule
local CDM = NRSKNUI:GetModule('CDM')
local L = NRSKNUI.Libs.AL
local Browser = NRSKNUI.CDMBrowser
local Kaji = NRSKNUI.Kaji

local CreateFrame = CreateFrame
local tconcat = table.concat
local ipairs = ipairs
local select = select
local type = type

---@class CDMOptions
local Shared = {}
NRSKNUI.CDMOptions = Shared

local PAGE = 'cooldownManager'
local GENERAL = 'cdm:general'
local NEW = 'cdm:new'
local TRINKETS = 'cdm:trinkets'
local IMPORT = 'cdm:import'
local SECTION_LOADED = 'cdm:section:loaded'
local SECTION_UNLOADED = 'cdm:section:unloaded'
local QUESTION_MARK = NRSKNUI.QuestionMarkTexture

local TABS = {
    { id = 'group',       text = L['Group'] },
    { id = 'display',     text = L['Display'] },
    { id = 'trigger',     text = L['Trigger'] },
    { id = 'conditions',  text = L['Conditions'] },
    { id = 'actions',     text = L['Actions'] },
    { id = 'animation',   text = L['Animations'] },
    { id = 'load',        text = L['Load'] },
    { id = 'information', text = L['Information'] },
}

-- Several picked rows edit together, in the WA style: only what every display has, nothing that is one display's own.
local MULTI_TABS = {
    { id = 'display',   text = L['Display'] },
    { id = 'actions',   text = L['Actions'] },
    { id = 'animation', text = L['Animations'] },
    { id = 'load',      text = L['Load'] },
}

-- An aura group edits like a dynamic group of aura icons, with the triggers it draws from.
local AURA_GROUP_TABS = {
    { id = 'group',       text = L['Group'] },
    { id = 'display',     text = L['Display'] },
    { id = 'trigger',     text = L['Trigger'] },
    { id = 'conditions',  text = L['Conditions'] },
    { id = 'animation',   text = L['Animations'] },
    { id = 'load',        text = L['Load'] },
    { id = 'information', text = L['Information'] },
}

local TYPE_NAMES = {
    icon = L['Icon'],
    bar = L['Progress Bar'],
    text = L['Text'],
    texture = L['Texture'],
    group = L['Group'],
    dynamicgroup = L['Dynamic Group'],
    auragroup = L['Aura Group'],
}

-- [group uid] = true for the session, by uid as an id can be reused
local expandedGroups = {}
-- [id] = the row's own warnings as the tree last drew them, joined
local drawnWarnings = {}
-- [id] = whether the tree last drew the row's sound mark
local drawnSounds = {}

---@return table? tree
local function Tree()
    local window = NRSKNUI.GUIFrame
    return window and window.content.currentId == PAGE and window.content.miniSidebar or nil
end

---Every display a tab edits for the shown row: with two or more rows picked (it among them) each picked display,
---a picked group standing for everything inside it; else a group's displays or the row alone.
---@param id string
---@return string[] ids each once, in tree order
---@return boolean multi whether it's a multi selection
local function EditTargets(id)
    local tree = Tree()
    local picked = tree and tree.picked and tree.picked[id] and tree:GetPicked()
    if not (picked and picked[2]) then
        return CDM:IsGroup(id) and CDM:GetLeaves(id) or { id }, false
    end

    local ids, seen = {}, {}
    for _, key in ipairs(picked) do
        for _, leaf in ipairs(CDM:IsGroup(key) and CDM:GetLeaves(key) or { key }) do
            if not seen[leaf] then
                seen[leaf] = true
                ids[#ids + 1] = leaf
            end
        end
    end
    return ids, true
end

local treeDirty = false
-- made with the tree, so its draw waits for the window to show
local drawer ---@type Frame

---Draw the tree now, which a queued draw then doesn't repeat.
---@param tree table
---@return table leaves
local function DrawTree(tree)
    treeDirty = false
    return tree:SetItems()
end

local function DrawIfDirty()
    local tree = Tree()
    if not (treeDirty and tree) then return end

    if tree.frame:IsVisible() then
        DrawTree(tree)
    else
        drawer:NCScheduleUpdate() -- a slider let go as the window closed
    end
end

local function RefreshTree()
    local tree = Tree()
    if not tree then return end

    treeDirty = true
    if not drawer then
        drawer = CreateFrame('Frame', nil, tree.frame)
        -- one draw for all of a frame's changes, once the window shows and no slider is held
        drawer:NCSetScheduledUpdate(function()
            Kaji.AfterSliderDrag(DrawIfDirty)
        end, true)
    end
    drawer:NCScheduleUpdate()
end

-- the tree's own drop or rename draws at once: a frame later its rows flash the old state
local function RedrawTree()
    local tree = Tree()
    if tree then
        DrawTree(tree)
    end
end

-- A browser shows the display it was opened from, so its picks can be seen on it
---@param key string?
local function PreviewSelection(key)
    CDM:SetSelectionPreview(Browser.pages[key] and Browser.returnKey or key)
end

local function Reopen(selectKey)
    local window = NRSKNUI.GUIFrame
    if not window then return end

    if selectKey and CDM:Get(selectKey) then
        for _, ancestor in ipairs(CDM:GetAncestors(selectKey)) do
            expandedGroups[CDM:Get(ancestor).uid] = true
        end
    end

    -- on the open page the tree stays: it draws once and the row is selected as a click does
    local tree = Tree()
    if not (tree and window:IsShown()) then
        window:ShowPage(PAGE, selectKey and { itemKey = selectKey } or nil)
        return
    end

    local key = selectKey or tree:GetSelected()
    -- Before the draw, so it shows the preview
    PreviewSelection(key)
    local found = false
    for _, data in ipairs(DrawTree(tree)) do
        if data.key == key then
            found = true
            break
        end
    end
    tree:Select(found and key or GENERAL, true) -- picks stay while the key is among them
end

Browser.navigate = Reopen

-- next frame: the page, the tree and what a change rebuilt have all settled by then
local boxUpdater = CreateFrame('Frame')
boxUpdater:NCSetScheduledUpdate(function()
    local window, tree = NRSKNUI.GUIFrame, Tree()
    local key = tree and window:IsShown() and tree:GetSelected()
    local alone = key and CDM:Get(key) and not select(2, EditTargets(key))
    NRSKNUI.Anchors:SetBox(alone and key or nil)
end)

local function UpdateBox()
    boxUpdater:NCScheduleUpdate()
end

NRSKNUI:RegisterMessage('NRSKNUI_CDM_LAYOUT_CHANGED', UpdateBox)
NRSKNUI:RegisterMessage('NRSKNUI_NAMEPLATE_ANCHOR_MOVED', UpdateBox)

---@param itemKey string? the Global Settings item to open on
local function ShowGlobalSettings(itemKey)
    NRSKNUI.GUIFrame:ShowPage(NRSKNUI.GUISharedPages.GLOBAL_PAGE, itemKey and { itemKey = itemKey } or nil)
end

---What rebuilds when a display joins or leaves a group: a dynamic group lays out its
---displays, a static one draws nothing, so there only the display itself.
---@param groupId string?
---@param id string
---@return string
local function Holder(groupId, id)
    return CDM:IsDynamic(groupId) and groupId --[[@as string]] or id
end

-- Besides its name, an edit can change a row's warnings and its sound mark
---@param id string
---@return boolean
local function RowMoved(id)
    if drawnWarnings[id] ~= tconcat(CDM:GetWarnings(id), '\n') then return true end

    return CDM:Get(id) ~= nil and drawnSounds[id] ~= CDM:DisplayPlaysSounds(id)
end

-- The tree draws again only when an edit changed what a row shows
---@param scope string|string[]|nil
---@return fun(part: NorskenCore.Apply)
local function Applier(scope)
    return function(part)
        CDM:ApplySettings(part, scope)
        if type(scope) == 'table' then
            for _, id in ipairs(scope) do
                if RowMoved(id) then
                    RefreshTree()
                    return
                end
            end
        elseif scope and RowMoved(scope) then
            RefreshTree()
        end
    end
end

---@param key string
---@return boolean
local function IsCollapsed(key)
    return NRSKNUI.db.global.SidebarCollapsed[PAGE][key] == true
end

Shared.AURA_GROUP_TABS = AURA_GROUP_TABS
Shared.MULTI_TABS = MULTI_TABS
Shared.EditTargets = EditTargets
Shared.PreviewSelection = PreviewSelection
Shared.Applier = Applier
Shared.drawnWarnings = drawnWarnings
Shared.drawnSounds = drawnSounds
Shared.GENERAL = GENERAL
Shared.Holder = Holder
Shared.IMPORT = IMPORT
Shared.NEW = NEW
Shared.IsCollapsed = IsCollapsed
Shared.PAGE = PAGE
Shared.QUESTION_MARK = QUESTION_MARK
Shared.RedrawTree = RedrawTree
Shared.RefreshTree = RefreshTree
Shared.Reopen = Reopen
Shared.SECTION_LOADED = SECTION_LOADED
Shared.SECTION_UNLOADED = SECTION_UNLOADED
Shared.ShowGlobalSettings = ShowGlobalSettings
Shared.TABS = TABS
Shared.TRINKETS = TRINKETS
Shared.TYPE_NAMES = TYPE_NAMES
Shared.Tree = Tree
Shared.UpdateBox = UpdateBox
Shared.expandedGroups = expandedGroups
