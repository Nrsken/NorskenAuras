---@class NorskenAuras
local NRSKNUI = _G.NorskenAuras
---@class CDMModule
local CDM = NRSKNUI:GetModule('CDM')
local L = NRSKNUI.Libs.AL

--[[
Blizzard frames the CDM changes, its own Cooldown Manager and the player cast bar
]]

local EditModePresetLayoutManager = EditModePresetLayoutManager
local CooldownViewerSettings = CooldownViewerSettings
local PlayerCastingBarFrame = PlayerCastingBarFrame
local hooksecurefunc = hooksecurefunc
local RunNextFrame = RunNextFrame
local tAppendAll = tAppendAll
local format = string.format
local tconcat = table.concat
local tremove = table.remove
local ReloadUI = ReloadUI
local sort = table.sort
local ipairs = ipairs
local pairs = pairs
local next = next
local _G = _G

local IsAddOnLoaded = C_AddOns.IsAddOnLoaded
local SaveLayouts = C_EditMode.SaveLayouts
local GetSpellName = C_Spell.GetSpellName
local GetLayouts = C_EditMode.GetLayouts
local SetCVar = C_CVar.SetCVar

local VisibleSettingKey = Enum.EditModeCooldownViewerSetting.VisibleSetting
local CooldownViewerSystem = Enum.EditModeSystem.CooldownViewer
local VisibleAlways = Enum.CooldownViewerVisibleSetting.Always
local Essential = Enum.CooldownViewerCategory.Essential
local OKAY = OKAY

-- Cooldown Manager --

local BLIZZARD_VIEWERS = {
    'EssentialCooldownViewer',
    'UtilityCooldownViewer',
    'BuffIconCooldownViewer',
    'BuffBarCooldownViewer',
}

local PROMPT_WIDTH = 380

local hideViewers = false -- Faded out but running while the module is on
local loginCheck = true
local hookedViewers = {} ---@type table<Frame, true>

-- What the open prompt offers to fix
local untracked = {} ---@type table<number, number>
local hiddenViewers = {} ---@type table<string, table<number, true>>

---Run the charge check once a session, at the first world entry or the first layout after
---Before Blizzard's layout is built every charge spell reads untracked
function CDM:CheckChargeTrackingOnce()
    if not loginCheck or not CooldownViewerSettings:GetDataProvider():GetDisplayData() then return end

    loginCheck = false
    -- A frame on, so every display has read its spell
    RunNextFrame(function()
        CDM:CheckChargeTracking()
    end)
end

-- An icon Blizzard builds from our call is tainted, only a reload makes it safe
local function AddUntrackedCharges()
    local dataProvider = CooldownViewerSettings:GetDataProvider()
    for cooldownID in pairs(untracked) do
        dataProvider:SetCooldownToCategory(cooldownID, Essential)
    end
    CooldownViewerSettings:SaveCurrentLayout()
    ReloadUI()
end

-- GetLayouts leaves out the presets activeLayout counts, so they go in front as in Edit Mode
---@return EditModeLayouts layoutInfo
---@return boolean isPreset a preset can't be saved over
local function ReadLayouts()
    local layoutInfo = GetLayouts()
    local layouts = EditModePresetLayoutManager:GetCopyOfPresetLayouts()
    local isPreset = layoutInfo.activeLayout <= #layouts
    tAppendAll(layouts, layoutInfo.layouts)
    layoutInfo.layouts = layouts
    return layoutInfo, isPreset
end

-- Saved only, as a layout applied from our call taints the bars, so the reload applies it
local function SetHiddenViewersAlways()
    local indices = {} ---@type table<number, true>
    for viewer in pairs(hiddenViewers) do
        indices[_G[viewer].systemIndex] = true
    end

    local layoutInfo = ReadLayouts()
    for _, systemInfo in ipairs(layoutInfo.layouts[layoutInfo.activeLayout].systems) do
        if systemInfo.system == CooldownViewerSystem and indices[systemInfo.systemIndex] then
            for _, setting in ipairs(systemInfo.settings) do
                if setting.setting == VisibleSettingKey then
                    setting.value = VisibleAlways
                end
            end
        end
    end
    SaveLayouts(layoutInfo)
    ReloadUI()
end

-- Each icon takes the mouse for its own tooltip
---@param viewer CooldownViewerMixin|Frame
---@param item Frame
local function ApplyItemMouse(viewer, item)
    item:SetMouseMotionEnabled(viewer.tooltipsShown and not hideViewers)
end

---@param viewer CooldownViewerMixin|Frame
local function ApplyViewerVisibility(viewer)
    viewer:SetAlpha(hideViewers and 0 or 1)
    viewer:EnableMouse(not hideViewers)
    for item in viewer.itemFramePool:EnumerateActive() do
        ApplyItemMouse(viewer, item)
    end
end

-- Their icons are Blizzard's, so fading the viewers would fade them too
local function ViewersSkinned()
    for _, addon in ipairs(NRSKNUI.VIEWER_SKIN_ADDONS) do
        if IsAddOnLoaded(addon) then
            return true
        end
    end
    return false
end

---Fade Blizzard's Cooldown Manager out while ours runs and back in when it stops
---It keeps running, as tracked bars and charge state are only readable off it
---@param hide boolean
function CDM:SetBlizzardViewers(hide)
    hideViewers = hide and not ViewersSkinned()

    NRSKNUI:RunWhenSafe(function()
        SetCVar('cooldownViewerEnabled', '1')

        for _, name in ipairs(BLIZZARD_VIEWERS) do
            local viewer = _G[name]
            if not hookedViewers[viewer] then
                hookedViewers[viewer] = true
                -- Blizzard fades the viewers itself from its visibility and combat settings
                hooksecurefunc(viewer, 'SetAlpha', function(bar, alpha)
                    if hideViewers and alpha ~= 0 then
                        bar:SetAlpha(0)
                    end
                end)
                -- Not Visibility Hidden, as a hidden viewer drops the events our triggers read
                hooksecurefunc(viewer, 'OnAcquireItemFrame', ApplyItemMouse)
                hooksecurefunc(viewer, 'SetTooltipsShown', ApplyViewerVisibility)
                -- The layout is often built before this hook, so the world entry asks too
                hooksecurefunc(viewer, 'RefreshLayout', function()
                    self:CheckChargeTrackingOnce()
                end)
            end
            ApplyViewerVisibility(viewer)
        end
    end)
end

---The frame a viewer draws for a Cooldown Manager entry, nil while none of them draws it
---@param viewers string[]
---@param cooldownID number
---@return any? item
function CDM:FindViewerItem(viewers, cooldownID)
    for _, name in ipairs(viewers) do
        for item in _G[name].itemFramePool:EnumerateActive() do
            if item.cooldownID == cooldownID then
                return item
            end
        end
    end
end

-- Sorted and read as a sentence, A, B and C
---@param names string[]
local function JoinNames(names)
    sort(names)
    local last = tremove(names)
    if #names == 0 then
        return last
    end
    return format(L['%s and %s'], tconcat(names, ', '), last)
end

---Ask to fix the loaded charge spells Blizzard gives no verdict for, never in combat
---@return boolean asked
function CDM:CheckChargeTracking()
    if NRSKNUI:InCombat() then return false end

    local found, hidden = self:GetChargeTrackingGaps()
    local names = {} ---@type string[]
    if next(found) then
        for _, spellID in pairs(found) do
            names[#names + 1] = GetSpellName(spellID)
        end
        untracked = found
        NRSKNUI.GUI:Prompt({
            title = L['Cooldown Manager'],
            text = format(L["Blizzard's Cooldown Manager hides %s, so their charges can read wrong. Add them and reload?"], JoinNames(names)),
            width = PROMPT_WIDTH,
            acceptText = L['Add and Reload'],
            onAccept = function()
                NRSKNUI:RunWhenSafe(AddUntrackedCharges)
            end,
        })
        return true
    end
    if not next(hidden) then return false end

    local bars = {} ---@type string[]
    for viewer, spellIDs in pairs(hidden) do
        bars[#bars + 1] = _G[viewer]:GetSystemName()
        for spellID in pairs(spellIDs) do
            names[#names + 1] = GetSpellName(spellID)
        end
    end
    hiddenViewers = hidden
    local plural = #bars > 1
    local barList = JoinNames(bars)
    local nameList = JoinNames(names)

    local _, isPreset = ReadLayouts()
    if isPreset then
        local text = plural and L['Edit Mode hides %s, so charges of %s can read wrong. Copy your preset layout, then set their Visibility to Always.']
            or L['Edit Mode hides %s, so charges of %s can read wrong. Copy your preset layout, then set its Visibility to Always.']
        NRSKNUI.GUI:Prompt({
            title = L['Cooldown Manager'],
            text = format(text, barList, nameList),
            width = PROMPT_WIDTH,
            acceptText = OKAY,
        })
    else
        local text = plural and L['Edit Mode hides %s, so charges of %s can read wrong. Set their Visibility to Always and reload? They stay invisible.']
            or L['Edit Mode hides %s, so charges of %s can read wrong. Set its Visibility to Always and reload? It stays invisible.']
        NRSKNUI.GUI:Prompt({
            title = L['Cooldown Manager'],
            text = format(text, barList, nameList),
            width = PROMPT_WIDTH,
            acceptText = L['Set and Reload'],
            onAccept = function()
                NRSKNUI:RunWhenSafe(SetHiddenViewersAlways)
            end,
        })
    end
    return true
end

-- Cast bar --

function CDM:HidePlayerCastBar()
    NRSKNUI:RunWhenSafe(function()
        PlayerCastingBarFrame:NCBanish()
    end)
end
