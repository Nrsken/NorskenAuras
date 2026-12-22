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

local EDGES = {
    { key = 'Show', label = L['On Show'] },
    { key = 'Hide', label = L['On Hide'] },
}

---@param page table
---@param id string
local function BuildActionsTab(page, id)
    local displays, aura = {}, false
    for _, key in ipairs((EditTargets(id))) do
        local display = CDM:Get(key)
        if CDM.LAYERED_TYPES[display.type] then
            displays[#displays + 1] = display
            aura = aura or HasAura(display)
        end
    end

    local card = page:Card(L['Sounds'], 'all')
    if #displays == 0 then
        card:Row(rowHL, 0):Text(nil, { width = 1, text = L['This group has no icons yet.'], bgMode = 'hide' })
        return
    end

    -- Sounds play from the saved actions as a display shows, so an edit has nothing to apply
    local mixed = NRSKNUI.GUIAuraLook.Differ(displays, function(display) return display.Actions end)
    for index, edge in ipairs(EDGES) do
        NRSKNUI.GUISounds.SoundRow(card, {
            label = edge.label,
            db = displays[1].Actions[edge.key],
            soundKey = 'Sound',
            channelKey = 'Channel',
            notice = aura and { level = 'info', text = L["Aura triggers don't play these, set sounds on each spell's speaker instead."] } or nil,
            set = function(key, value)
                for _, display in ipairs(displays) do
                    display.Actions[edge.key][key] = value
                end
            end,
            mixed = function(key) return mixed({ edge.key, key }) end,
            last = index == #EDGES,
        })
    end
end

Shared.BuildActionsTab = BuildActionsTab
