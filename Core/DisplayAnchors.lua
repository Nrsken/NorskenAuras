---@class NorskenAuras
local NRSKNUI = _G.NorskenAuras
---@class CDMModule
local CDM = NRSKNUI:GetModule('CDM')
local Apply = NRSKNUI.Enum.Apply

--[[
Displays anchored to other displays, through a named frame that sits on the other one
The saved ParentFrame holds the other display's id after a prefix, so it outlives a rename
]]

local CreateFrame = CreateFrame
local strsub = string.sub
local UIParent = UIParent
local ipairs = ipairs
local pairs = pairs
local next = next

local PREFIX = 'NorskenAuras:'

-- Links --

---The display a saved ParentFrame names
---@param frameName string
---@return string? id
function CDM.GetAnchorId(frameName)
    if strsub(frameName, 1, #PREFIX) ~= PREFIX then return nil end

    return strsub(frameName, #PREFIX + 1)
end

---The same ParentFrame after displays got other ids, the screen for one that got none
---@param frameName string
---@param ids table<string, string>
---@return string frameName
function CDM.MapAnchor(frameName, ids)
    local id = CDM.GetAnchorId(frameName)
    if not id then
        return frameName
    end
    return ids[id] and PREFIX .. ids[id] or 'UIParent'
end

-- Whether placing one display waits on another, through a group, its link or Match Width
---@param displays table<string, CDMDisplay>
---@param id string
---@param otherId string
---@param seen table<string, true>
---@return boolean
local function Reaches(displays, id, otherId, seen)
    if id == otherId then return true end
    local display = displays[id]
    if not display or seen[id] then return false end
    seen[id] = true

    if display.parent and Reaches(displays, display.parent, otherId, seen) then return true end
    local anchorId = CDM.GetAnchorId(display.ParentFrame)
    if anchorId and Reaches(displays, anchorId, otherId, seen) then return true end

    -- The class anchor and a matched role follow whichever group holds the role
    local match = display.MatchWidth
    local onRoles = display.ParentFrame == NRSKNUI.CDM_ANCHOR
    if match and not CDM.ANCHOR_ROLES[match] then
        return Reaches(displays, match, otherId, seen)
    elseif match or onRoles then
        for groupId, group in pairs(displays) do
            if group.UFAnchor and (onRoles or group.UFAnchor == match) and Reaches(displays, groupId, otherId, seen) then
                return true
            end
        end
    end
    return false
end

---Whether a display can be anchored to another, not while that one waits on it
---@param id string
---@param otherId string
---@param displays table<string, CDMDisplay> the saved ones or an import's
---@return boolean
function CDM.CanAnchorTo(id, otherId, displays)
    return displays[otherId] ~= nil and not Reaches(displays, otherId, id, {})
end

---Put displays linked to a missing one or in a loop back on the screen
---@param displays table<string, CDMDisplay> the saved ones or an import's
---@param goneId string? one about to be deleted
---@return string[] dropped ids that were anchored by their link
function CDM.ConformAnchors(displays, goneId)
    local dropped = {}
    for id, display in pairs(displays) do
        local anchorId = CDM.GetAnchorId(display.ParentFrame)
        if anchorId and (anchorId == goneId or not CDM.CanAnchorTo(id, anchorId, displays)) then
            display.ParentFrame = 'UIParent'
            if display.anchorFrameType == 'SELECTFRAME' then
                display.anchorFrameType = 'UIPARENT'
                dropped[#dropped + 1] = id
            end
        end
    end
    return dropped
end

---Drop saved links an edit broke, each display stays where it is on screen
---Runs before the edit is applied, as the game errors on frames anchored in a loop
---@param goneId string? one about to be deleted
function CDM:DropBadAnchors(goneId)
    local dropped = CDM.ConformAnchors(self.db.Displays, goneId)
    if not dropped[1] then return end

    for _, id in ipairs(dropped) do
        self:KeepPlace(id, self:Get(id).parent)
    end
    self:ApplySettings(Apply.Position, dropped)
end

-- Frames --

---@class CDMDisplayAnchor : Frame
---@field display Frame? the display's frame it sits on

local anchors = {} ---@type table<string, CDMDisplayAnchor>

---@param id string
---@return Frame?
function CDM:GetDisplayFrame(id)
    return self.containers[id] or self.icons[id] or self:GetAuraHost(id)
end

---Move the frame others hang on onto the display's, hidden while the display isn't built
---@param id string
function CDM:MoveDisplayAnchor(id)
    local anchor = anchors[id]
    if not anchor then return end

    local frame = self:GetDisplayFrame(id)
    if frame ~= anchor.display then
        anchor.display = frame
        anchor:SetParent(frame or UIParent)
        anchor:ClearAllPoints()
        anchor:SetAllPoints(frame or UIParent)
    end
    anchor:SetShown(frame ~= nil)
end

---Note what a display about to be placed hangs on, whose frame Core then finds by its name
---@param id string
---@param display CDMDisplay
function CDM:HangDisplay(id, display)
    local anchorId = display.anchorFrameType == 'SELECTFRAME' and CDM.GetAnchorId(display.ParentFrame) or nil
    self.anchoredTo[id] = anchorId
    if not anchorId or anchors[anchorId] then return end

    -- A plain frame until a display is under it
    local anchor = CreateFrame('Frame', PREFIX .. anchorId, UIParent) --[[@as CDMDisplayAnchor]]
    -- Or a text would fit itself around what hangs on it
    anchor:SetIgnoringChildrenForBounds(true)
    anchors[anchorId] = anchor
    self:MoveDisplayAnchor(anchorId)
end

---Take displays off old links, as a full build can hang them the other way round
function CDM:CutOldAnchors()
    for id, anchorId in pairs(self.anchoredTo) do
        local display, frame = self:Get(id), self:GetDisplayFrame(id)
        if frame and not (display and CDM.GetAnchorId(display.ParentFrame) == anchorId) then
            frame:ClearAllPoints()
            frame:SetParent(UIParent)
        end
    end
end

---Snap what hangs on a display or on one in it to the pixel grid, after it moved or resized
---@param id string
function CDM:RefreshFollowers(id)
    if not next(self.anchoredTo) then return end

    local swapped ---@type string[]?
    for followerId, anchorId in pairs(self.anchoredTo) do
        local other, frame = self:Get(anchorId), self:GetDisplayFrame(followerId)
        if frame and other and (anchorId == id or other.parent == id) then
            local onNameplate = self:OnNameplate(self:Get(followerId))
            if not self:IsAuraGroup(followerId) and frame.onNameplate ~= onNameplate then
                swapped = swapped or {}
                swapped[#swapped + 1] = followerId
            else
                frame:NCRefreshGridPoint(anchors[anchorId])
                self:RefreshFollowers(followerId)
            end
        end
    end

    -- Its text fits itself another way on a nameplate
    if swapped then
        self:ApplySettings(Apply.All, swapped)
    end
end

-- Exports --

CDM.ANCHOR_PREFIX = PREFIX
