---@class NorskenAuras
local NRSKNUI = _G.NorskenAuras
local CDM = NRSKNUI:GetModule('CDM')
local L = NRSKNUI.Libs.AL
local GUI = NRSKNUI.GUI

local PreviewManager = NRSKNUI.PreviewManager
local SharedPages = NRSKNUI.GUISharedPages
local Shared = NRSKNUI.CDMOptions
local GENERAL = Shared.GENERAL
local PAGE = Shared.PAGE
local Reopen = Shared.Reopen
local ShowGlobalSettings = Shared.ShowGlobalSettings
local UpdateBox = Shared.UpdateBox

local tAppendAll = tAppendAll

local HELP_GAP = 6

-- Declared first, onShow below refers to it
---@type KajiGUIWindow
local window
window = GUI:CreateGUIWindow({
    name = 'NorskenAurasFrame',
    size = { 950, 700 },
    minSize = { 800, 700 },
    defaultPage = PAGE,
    logo = {
        layers = {
            {
                texture = NRSKNUI.Media.Logo,
                glow = NRSKNUI.Media.LogoGlow,
                size = 40,
                anchor = { 'LEFT', 'LEFT', -8, 1 },
                color = 'accent',
                alpha = 1,
            },
        },
        title = 'Norsken',
        titleAccent = NRSKNUI.shortName,
        version = NRSKNUI:GetVersionText(),
    },
    state = {
        load = function()
            return NRSKNUI.db.global.GUIState
        end,
        save = function(data)
            data.currentPage = nil
            NRSKNUI.db.global.GUIState = data
        end,
    },
    onShow = function()
        NRSKNUI.GUIOpen = true
        PreviewManager:SetGUIOpen(true)
        PreviewManager:SetPage(window.content.currentId)
    end,
    onClose = function()
        NRSKNUI.GUIOpen = false
        -- The box goes before the previews end, else it follows its display away for a frame
        NRSKNUI.Anchors:SetBox(nil)
        -- One prompt shows at a time, adding the spells reloads anyway
        if not CDM:CheckChargeTracking() then
            NRSKNUI:PromptPendingReload()
        end
        PreviewManager:SetGUIOpen(false)
    end,
    onCombatDefer = function()
        NRSKNUI:Print(L['Options will open after combat ends.'])
    end,
})

SharedPages:AddWindowButtons(window, function() Reopen(GENERAL) end)
window:AddHeaderButton(SharedPages:HeaderButton('global', function() ShowGlobalSettings() end))
window:AddHeaderButton(SharedPages:HeaderButton('theme', function() ShowGlobalSettings(SharedPages.THEME_ITEM) end))
local gridButton = window:AddHeaderButton(SharedPages:HeaderButton('grid', function(btn)
    local shown = not NRSKNUI:GetAnchorsSettings().Grid
    NRSKNUI.Anchors:SetGrid(shown)
    btn:SetActive(shown)
end))

-- Help --

local helpOpen = false

-- Made on the first click
---@type NorskenCore.KeysCard?
local helpCard

---@return NorskenCore.KeysCard
local function CreateHelpCard()
    local rows = {
        L['Display List'],
        { keys = { L['Ctrl'], L['LMB'] }, text = L['Pick another display'] },
        { keys = { L['Shift'], L['LMB'] }, text = L['Pick a range'] },
        { keys = { L['RMB'] }, text = L['More options'] },
        { keys = { L['Drag'] }, text = L['Move into a group'] },
        L['Selected Box'],
        { keys = { L['Drag'] }, text = L['Move it, Shift turns snapping off'] },
    }
    tAppendAll(rows, NRSKNUI.Anchors:NudgeKeys(function() return NRSKNUI:GetAnchorsSettings().BoxArrowKeys end))
    rows[#rows + 1] = { keys = { L['Shift'] }, text = L['Hold to fade the box'] }

    local card = NRSKNUI.Anchors:CreateKeysCard(GUI, rows, window.frame)
    card:NCSetPoint('TOPRIGHT', window.header, 'BOTTOMRIGHT', -HELP_GAP, -HELP_GAP)
    return card
end

local helpButton = window:AddHeaderButton(SharedPages:HeaderButton('help', function(btn)
    helpCard = helpCard or CreateHelpCard()
    helpOpen = not helpOpen
    btn:SetActive(helpOpen)
    Shared.UpdateHelp()
    helpCard.fader(helpOpen and 1 or 0)
end))

-- The arrow rows dim while Nudge With Arrow Keys is off
function Shared.UpdateHelp()
    if helpCard then
        helpCard.keys:UpdateStates()
    end
end

-- Window scripts --

window.content.onPageChanged = function(pageId, previousId)
    PreviewManager:SetPage(pageId)
    UpdateBox()
    if pageId ~= previousId then
        NRSKNUI:PromptPendingReload()
    end
end

-- The frame's own scripts, so anchors mode putting the window away takes the box too
window.frame:HookScript('OnShow', function()
    -- Account-wide, anchors mode may have changed it
    gridButton:SetActive(NRSKNUI:GetAnchorsSettings().Grid)
    UpdateBox()
end)
window.frame:HookScript('OnHide', function()
    UpdateBox()
    helpOpen = false
    helpButton:SetActive(false)
    -- Hidden outright, a fade would only run once the window is back
    if helpCard then
        helpCard:Hide()
    end
end)

SharedPages:AddSupportFooter(window, NRSKNUI)

NRSKNUI.GUIFrame = window
