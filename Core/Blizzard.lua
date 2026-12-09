---@class NorskenAuras
local NRSKNUI = _G.NorskenAuras
---@class CDMModule
local CDM = NRSKNUI:GetModule('CDM')
local L = NRSKNUI.Libs.AL

--[[
Blizzard frames the CDM changes, its own Cooldown Manager and the player cast bar
]]

local CooldownViewerSettings = CooldownViewerSettings
local PlayerCastingBarFrame = PlayerCastingBarFrame
local hooksecurefunc = hooksecurefunc
local RunNextFrame = RunNextFrame
local format = string.format
local tconcat = table.concat
local ReloadUI = ReloadUI
local sort = table.sort
local ipairs = ipairs
local pairs = pairs
local _G = _G

local GetSpellName = C_Spell.GetSpellName
local SetCVar = C_CVar.SetCVar

local Essential = Enum.CooldownViewerCategory.Essential

-- Cooldown Manager --

local BLIZZARD_VIEWERS = {
    'EssentialCooldownViewer',
    'UtilityCooldownViewer',
    'BuffIconCooldownViewer',
    'BuffBarCooldownViewer',
}

local hideViewers = false -- Faded out but running while the module is on
local loginCheck = true
local hookedViewers = {} ---@type table<Frame, true>
local untracked = {} ---@type table<number, number> what the open prompt offers to add

-- Waits for Blizzard's layouts, before them every charge spell reads untracked
local function OnViewerRefreshed()
    if not loginCheck or not CooldownViewerSettings:GetDataProvider():GetDisplayData() then return end

    loginCheck = false
    -- A frame on, so every viewer has its icons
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

---Fade Blizzard's Cooldown Manager out while ours runs and back in when it stops
---It keeps running, as tracked bars and charge state are only readable off it
---@param hide boolean
function CDM:SetBlizzardViewers(hide)
    hideViewers = hide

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
                hooksecurefunc(viewer, 'RefreshLayout', OnViewerRefreshed)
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

---Ask to add the loaded charge spells Blizzard's Cooldown Manager hides, never in combat
---@return boolean asked
function CDM:CheckChargeTracking()
    if NRSKNUI:InCombat() then return false end

    local found = self:GetUntrackedChargeSpells()
    local names = {} ---@type string[]
    for _, spellID in pairs(found) do
        names[#names + 1] = GetSpellName(spellID)
    end
    if #names == 0 then return false end

    untracked = found
    sort(names)
    NRSKNUI.GUI:Prompt({
        title = L['Cooldown Manager'],
        text = format(L["Blizzard's Cooldown Manager hides %s, so their charges can read wrong. Add them and reload?"], tconcat(names, ', ')),
        acceptText = L['Add and Reload'],
        onAccept = function()
            NRSKNUI:RunWhenSafe(AddUntrackedCharges)
        end,
    })
    return true
end

-- Cast bar --

function CDM:HidePlayerCastBar()
    NRSKNUI:RunWhenSafe(function()
        PlayerCastingBarFrame:NCBanish()
    end)
end
