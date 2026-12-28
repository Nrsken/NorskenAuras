---@class NorskenAuras
local NRSKNUI = _G.NorskenAuras

-- Displays are account wide and load conditions do the work, so there are no profiles
NRSKNUI.Defaults = {
    global = {
        HidePlayerCastBar = true,
        AnchorMinWidth = 230,
        TrinketBlacklist = {}, -- [itemID] = true, trinkets whose on-use isn't worth tracking
        Version = 0,
        OutlinesFollowGlobal = false, -- Set once the texts' outlines moved onto Global
        Displays = {}, -- 'cdm:N' keys, user data only
        BrokenDisplays = {}, -- Saved displays no repair could save, kept for a bug report
        AuraSounds = {}, -- [spellID][unit] = the sounds every Custom aura trigger listing it plays
        SidebarCollapsed = { ['*'] = {} }, -- [page][section key] = true
        Theme = NRSKNUI.GUI:NewThemeStore(),
        Minimap = { hide = false, hideCompartment = false },
    },
    char = {
        SpecialLengths = {}, -- [tracker key] = its base length as the aura last read outside combat
    },
}
