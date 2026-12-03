---@class NorskenAuras
local NRSKNUI = _G.NorskenAuras
---@class CDMModule
local CDM = NRSKNUI:GetModule('CDM')
local LoadConditions = NRSKNUI.LoadConditions

--[[
Which displays show, from their load state and the options' previews
]]

local format = string.format
local tostring = tostring
local wipe = table.wipe
local ipairs = ipairs
local pairs = pairs
local next = next

CDM.previewPages = 'cooldownManager'

-- Load state --

local STATE_RANK = {
    loaded = 3,
    standby = 2,
    unloaded = 1
}

---Whether any trigger is known, the one load input that changes in combat
---@param display CDMDisplay
---@return boolean
function CDM:IsDisplayKnown(display)
    for _, trigger in ipairs(display.Triggers) do
        if self.TriggerTypes[trigger.Type].IsKnown(trigger) then return true end
    end
    return false
end

---Standby when only situational load conditions fail, unloaded when a hard one does
---A group takes the best state inside it
---@param id string
---@return 'loaded'|'standby'|'unloaded'
---@return string? reason why a single display is not loaded, for the debug report
function CDM:GetLoadState(id)
    local display = self:Get(id)
    if not display then
        return 'unloaded', 'missing'
    end
    if not display.Enabled then
        return 'unloaded', 'disabled'
    end

    if self:IsGroup(id) then
        local best
        for _, leafId in ipairs(self:GetLeaves(id)) do
            local state = self:GetLoadState(leafId)
            if not best or STATE_RANK[state] > STATE_RANK[best] then
                best = state
            end
        end
        return best or 'loaded'
    end

    local parent = display.parent
    while parent do
        local group = self:Get(parent)
        if not group.Enabled then
            return 'unloaded', format("group '%s' disabled", self:GetName(parent))
        end
        parent = group.parent
    end

    if self.LAYERED_TYPES[display.type] and not self:IsDisplayKnown(display) then
        return 'unloaded', 'no trigger is known'
    end

    local hard, hardFailed = LoadConditions:Check(display.Load, true)
    if not hard then
        return 'unloaded', 'load condition ' .. tostring(hardFailed)
    end

    local situational, failed = LoadConditions:Check(display.Load)
    if not situational then
        return 'standby', 'load condition ' .. tostring(failed)
    end

    return 'loaded'
end

-- Preview --

---Opening the page previews every loaded display at level 1
function CDM:ShowPreview()
    self.previewing = true
    for id, display in pairs(self.db.Displays) do
        if (self.icons[id] or display.type == 'auragroup') and (self.preview[id] or 0) == 0 and self:GetLoadState(id) == 'loaded' then
            self.preview[id] = 1
        end
    end

    self:RefreshLoad()
end

function CDM:HidePreview()
    self.previewing = false
    for id, level in pairs(self.preview) do
        if level == 1 then
            self.preview[id] = nil
        end
    end
    wipe(self.selectionPreview)

    self:RefreshLoad()
end

---@param id string
---@return string[]
function CDM:GetPreviewTargets(id)
    if self:IsGroup(id) then
        return self:GetLeaves(id)
    end

    return { id }
end

---@param id string
---@return number level 0 hidden, 1 shown by selection or partly (a group), 2 pinned by the eye
function CDM:GetPreview(id)
    if not self:IsGroup(id) then
        return self.preview[id] or 0
    end

    local pinned, hidden, total = 0, 0, 0
    for _, iconId in ipairs(self:GetLeaves(id)) do
        local level = self.preview[iconId] or 0
        total = total + 1
        if level == 2 then
            pinned = pinned + 1
        elseif level == 0 then
            hidden = hidden + 1
        end
    end

    if total == 0 or hidden == total then
        return 0
    end

    return pinned == total and 2 or 1
end

---Pin or clear the preview of a display or of every display in a group
---@param id string
---@param level number
function CDM:SetPreview(id, level)
    for _, iconId in ipairs(self:GetPreviewTargets(id)) do
        self.preview[iconId] = level
    end

    self:RefreshLoad(true) -- A display reads whether it shows, never its level
end

---The selected display previews at level 1, the last one drops back unless pinned
---@param id string?
function CDM:SetSelectionPreview(id)
    local previous = {}
    for _, key in ipairs(self.selectionPreview) do
        previous[key] = true
    end

    -- Takes what nothing else shows and what it previewed itself last time
    local wanted, same = {}, true
    if id and self:Get(id) then
        for _, iconId in ipairs(self:GetPreviewTargets(id)) do
            local level = self.preview[iconId] or 0
            if level == 0 or (level == 1 and previous[iconId]) then
                wanted[#wanted + 1] = iconId
                same = same and level == 1
            end
        end
    end
    if same and #wanted == #self.selectionPreview then return end

    local keep = {}
    for _, key in ipairs(wanted) do
        keep[key] = true
        if (self.preview[key] or 0) == 0 then
            self.preview[key] = 1
        end
    end
    for key in pairs(previous) do
        if not keep[key] and self.preview[key] == 1 then
            self.preview[key] = nil
        end
    end
    wipe(self.selectionPreview)
    for i, key in ipairs(wanted) do
        self.selectionPreview[i] = key
    end

    self:RefreshLoad(true)
end

---@param id string
---@return boolean
function CDM:IsPreviewed(id)
    return self.previewing == true and (self.preview[id] or 0) > 0
end

---Play Start again on each display's own frame, so the options show what an animation does
---An aura group previews with stand-ins the game never animates, so it has nothing to play
---@param ids string[]
function CDM:ReplayAnimation(ids)
    for _, id in ipairs(ids) do
        local frame = self.icons[id]
        if frame and frame.animator and frame.shown then
            frame.animator:Show()
        end
    end
end

-- Visibility --

-- Reused by every pass over the containers
local wantedContainers = {} ---@type table<string, true>

-- A container shows while anything under it does
---@param self CDMModule
local function ShowContainers(self)
    wipe(wantedContainers)
    for id, shown in pairs(self.displayShown) do
        if shown then
            -- A parent already marked had its own parents marked with it
            local parent = self:Get(id).parent
            while parent and not wantedContainers[parent] do
                wantedContainers[parent] = true
                parent = self:Get(parent).parent
            end
        end
    end

    for id, container in pairs(self.containers) do
        container:SetShown(wantedContainers[id] == true)
    end
end

---@param self CDMModule
---@param id string
---@param frame CDMIcon
---@param shown boolean
local function ShowIcon(self, id, frame, shown)
    frame.shown = shown
    if shown then
        self:UpdateIcon(id)
    else
        self:ApplyVisibility(id, frame)
    end
end

-- Tell whoever follows the CDM, its anchors, the options page and Blizzard's viewers
---@param self CDMModule
local function AnnounceLayout(self)
    self:SendMessage('NRSKNUI_CDM_LAYOUT_CHANGED')
    if self.onStateChanged then
        self.onStateChanged()
    end
end

-- Reused by the full pass, the icons hidden only by situational load conditions
local standbyIcons = {} ---@type table<string, true>

---Show what's loaded, only what's previewed while the options are open
---Hidden displays stop updating
---@param changedOnly boolean? rebuild only what just loaded, a display that stayed is current
function CDM:RefreshLoad(changedOnly)
    local previewing = self.previewing
    local displayShown = self.displayShown
    wipe(displayShown)
    wipe(standbyIcons)
    for id, display in pairs(self.db.Displays) do
        if self.icons[id] or display.type == 'auragroup' then
            if previewing then
                displayShown[id] = self:IsPreviewed(id)
            else
                local state = self:GetLoadState(id)
                displayShown[id] = state == 'loaded'
                standbyIcons[id] = state == 'standby' or nil
            end
        end
    end
    ShowContainers(self)

    for id, frame in pairs(self.icons) do
        frame.known = self:IsDisplayKnown(frame.display)
        local standby = standbyIcons[id] == true
        if not changedOnly or (frame.shown == true) ~= displayShown[id] or (frame.standby == true) ~= standby then
            frame.standby = standby
            ShowIcon(self, id, frame, displayShown[id])
        end
    end
    self:RefreshAuraGroups()

    AnnounceLayout(self)
end

-- Reused by the targeted passes, the displays whose load to check again
local recheck = {} ---@type table<string, true>

-- Nothing else is redone and nothing is announced unless one of them loads or unloads
---@param self CDMModule
local function RecheckLoad(self)
    if not next(recheck) then return end
    -- The options tree shows every display's load state, so it gets the full pass
    if self.previewing then
        wipe(recheck)
        self:RefreshLoad(true)
        return
    end

    local displayShown = self.displayShown
    local flipped, groupFlipped = false, false
    for id in pairs(recheck) do
        local state = self:GetLoadState(id)
        local loaded = state == 'loaded'
        local frame = self.icons[id]
        if frame then
            local standby = state == 'standby'
            if loaded ~= displayShown[id] or (frame.standby == true) ~= standby then
                displayShown[id] = loaded
                frame.standby = standby
                flipped = true
                ShowIcon(self, id, frame, loaded)
            end
        elseif loaded ~= displayShown[id] then
            displayShown[id] = loaded
            flipped, groupFlipped = true, true
        end
    end
    wipe(recheck)
    if not flipped then return end

    ShowContainers(self)
    if groupFlipped then
        self:RefreshAuraGroups()
    end
    AnnounceLayout(self)
end

---A state the game changed, only a display whose Load reads it can load or unload
---@param changed table<string, true> from LoadConditions' Changed callback
function CDM:RefreshLoadState(changed)
    for id in pairs(self.displayShown) do
        if LoadConditions:Reads(self:Get(id).Load, changed) then
            recheck[id] = true
        end
    end
    RecheckLoad(self)
end

---Load again only the icons among ids whose known trigger appeared or went away
---@param ids table<string, any> icon ids as keys
function CDM:RefreshKnown(ids)
    for id in pairs(ids) do
        local frame = self.icons[id]
        local known = self:IsDisplayKnown(frame.display)
        if known ~= frame.known then
            frame.known = known
            recheck[id] = true
        end
    end
    RecheckLoad(self)
end

-- Exports --

CDM.STATE_RANK = STATE_RANK
