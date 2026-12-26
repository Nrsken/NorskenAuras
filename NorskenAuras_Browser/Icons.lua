---@class NorskenAuras
local NRSKNUI = _G.NorskenAuras
---@class CDMModule
local CDM = NRSKNUI:GetModule('CDM')
local IconSearch = NRSKNUI.IconSearch
local Browser = NRSKNUI.CDMBrowser
local L = NRSKNUI.Libs.AL

--[[
The icon browser's page, its list and search are NorskenCore_Icons'
]]

local coyield = coroutine.yield
local strlower = string.lower
local ipairs = ipairs

local GetSpellTexture = C_Spell.GetSpellTexture
local GetSpellName = C_Spell.GetSpellName

local cooldowns = {} ---@type NorskenCore.IconEntry[]

local function Load()
    for _, category in ipairs(CDM.Catalogue.CATEGORIES) do
        for _, cooldownID in ipairs(CDM.Catalogue:GetList(category)) do
            local entry = CDM.Catalogue:GetEntry(cooldownID)
            local spellID = entry and (entry.overrideSpellID or entry.spellID)
            local texture = spellID and GetSpellTexture(spellID)
            local name = spellID and GetSpellName(spellID)
            if texture and name then
                cooldowns[#cooldowns + 1] = { texture = texture, name = name, search = strlower(name) }
            end
        end
    end
    coyield()

    IconSearch:Load()
end

Browser:AddPage(Browser.ICONS, {
    gridType = 'IconGrid',
    tileSize = 36,
    loadingText = L['Loading icons...'],
    Load = Load,
    Value = IconSearch.ToFileID,
    Find = function(text)
        local icons = IconSearch:Find(text, cooldowns)
        if text == '' then
            return icons, L['Type a name or an ID to search.']
        end
        return icons, icons[1] == nil and L['No icons found.'] or nil
    end,
    Draw = function(tile, entry)
        tile.picture:SetAllPoints()
        tile.picture:NCSetZoom()
        tile.picture:SetTexture(entry.texture)
    end,
})
