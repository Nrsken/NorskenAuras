---@class NorskenAuras
local NRSKNUI = _G.NorskenAuras
---@class CDMModule
local CDM = NRSKNUI:GetModule('CDM')
local SharedPages = NRSKNUI.GUISharedPages
local Shared = NRSKNUI.CDMOptions
local L = NRSKNUI.Libs.AL
local GUI = NRSKNUI.GUI
local ScheduleAnchorUpdate = Shared.ScheduleAnchorUpdate
local ShowGlobalSettings = Shared.ShowGlobalSettings
local Reopen = Shared.Reopen

SharedPages:RegisterGlobalPage(GUI, NRSKNUI, ShowGlobalSettings)

-- What shows with no display picked, the addon's own settings
---@param page table
local function BuildHomePage(page)
    SharedPages:WelcomeCard(page, NRSKNUI, L['Welcome to NorskenAuras'], nil, {
        label = L['Trinket Blacklist'],
        tooltip = L['Trinkets that are never tracked, for on-use effects that only switch a mode.'],
        callback = function()
            -- This way in has no trigger to go back to
            Shared.trinketReturnKey = nil
            Reopen(Shared.TRINKETS)
        end,
    })

    local settings = page:Card(L['Settings'], 'all')
    SharedPages:AddonSettings(settings, NRSKNUI)
    settings:SettingRows(CDM.db, {
        {
            key = 'HidePlayerCastBar',
            label = L['Hide Blizzard Player Cast Bar'],
            tooltip = L["For a cast bar of your own. Showing Blizzard's again takes a reload."],
        },
    }, function()
        if not CDM.db.HidePlayerCastBar then
            GUI:ReloadPrompt(L["Blizzard's cast bar comes back after a reload. Reload now?"])
        elseif CDM:IsEnabled() then
            CDM:HidePlayerCastBar()
        end
    end)
    settings:SettingRows(NRSKNUI:GetAnchorsSettings(), {
        {
            key = 'BoxArrowKeys',
            label = L['Nudge With Arrow Keys'],
            tooltip = L["The arrow keys move the picked display's box while this window is open, instead of your character."],
        },
    }, Shared.UpdateHelp)
    settings:SettingRows(CDM.db, {
        {
            key = 'AnchorMinWidth',
            label = L['Minimum Gap Between Unit Frames'],
            tooltip = L['Unit frames anchored to your cooldowns stay at least this far apart, even when only a few cooldowns show.'],
            slider = { min = 0, max = 600, step = 1 },
            link = SharedPages:CDMAnchorLink(GUI),
        },
    }, ScheduleAnchorUpdate)

    SharedPages:SupportCard(page, NRSKNUI)
end

Shared.BuildHomePage = BuildHomePage
