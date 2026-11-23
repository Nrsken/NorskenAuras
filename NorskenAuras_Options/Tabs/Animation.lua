---@class NorskenAuras
local NRSKNUI = _G.NorskenAuras
---@class CDMModule
local CDM = NRSKNUI:GetModule('CDM')
local L = NRSKNUI.Libs.AL
local Theme = NRSKNUI.Theme
local rowHL = Theme.rowHeightLast

local ipairs = ipairs

local Shared = NRSKNUI.CDMOptions
local EditTargets = Shared.EditTargets
local HasAura = CDM.HasAura

local AURA_NOTICES = {
    Start = { level = 'info', text = L["Auras replay this when you enter or leave combat and can't grow or shrink."] },
    Main = { level = 'info', text = L["Auras can't pulse, spin or flip, the game draws them."] },
    Finish = { level = 'info', text = L["Auras don't play this, the game hides them at once."] },
}
local MATCHED = { level = 'info', text = L["A bar matching a group's width can't grow, shrink, pulse, spin or flip."] }
local MATCHED_NOTICES = { Start = MATCHED, Main = MATCHED, Finish = MATCHED }

---@param page table
---@param id string
local function BuildAnimationTab(page, id)
    local displays, animations, ids, aura, matched, noScale = {}, {}, {}, false, false, false
    for _, key in ipairs((EditTargets(id))) do
        local display = CDM:Get(key)
        local animation = display.Animation
        if animation then
            displays[#displays + 1] = display
            animations[#animations + 1] = animation
            ids[#ids + 1] = key
            aura = aura or HasAura(display)
            matched = matched or display.MatchWidth ~= nil
            noScale = noScale or not CDM.TakesScaling(display)
        end
    end

    local card = page:Card(L['Animations'], 'all')
    if #animations == 0 then
        card:Row(rowHL, 0):Text(nil, { width = 1, text = L['This group has no icons yet.'], bgMode = 'hide' })
        return
    end

    local Assign = NRSKNUI.GUIAuraLook.Assign
    local mixed = NRSKNUI.GUIAuraLook.Differ(displays, function(display) return display.Animation end)

    ---@param part NorskenCore.Apply
    ---@param more boolean? another set follows, which applies both at once
    local function set(path, value, part, more)
        for _, animation in ipairs(animations) do
            Assign(animation, path, value)
        end
        if not more then
            CDM:ApplySettings(part, ids)
            CDM:ReplayAnimation(ids)
        end
    end

    card:Rebuild(function()
        NRSKNUI.GUIAnimations.Build(card, {
            animation = animations[1],
            set = set,
            mixed = mixed,
            notices = aura and AURA_NOTICES or matched and MATCHED_NOTICES or nil,
            noScale = noScale,
        })
    end)
end

Shared.BuildAnimationTab = BuildAnimationTab
