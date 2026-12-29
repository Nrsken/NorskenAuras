---@class NorskenAuras
local NRSKNUI = _G.NorskenAuras
---@class CDMModule
local CDM = NRSKNUI:GetModule('CDM')
local CanAnchorTo = CDM.CanAnchorTo
local GetAnchorId = CDM.GetAnchorId
local PREFIX = CDM.ANCHOR_PREFIX
local Shared = NRSKNUI.CDMOptions
local L = NRSKNUI.Libs.AL

local GetCursorPosition = GetCursorPosition
local strsub = string.sub
local ipairs = ipairs
local pairs = pairs

-- Whether each display being edited can be anchored to this one
---@param displays CDMDisplay[]
---@param otherId string
---@return boolean
local function AllCanAnchor(displays, otherId)
    for _, display in ipairs(displays) do
        local id = CDM:GetByUid(display.uid)
        if not (id and CanAnchorTo(id, otherId, CDM.db.Displays)) then return false end
    end
    return true
end

-- The smallest display under the cursor, so an icon wins over the group around it
---@param displays CDMDisplay[]
---@return string? id
---@return Frame? frame
local function FindUnderCursor(displays)
    local cursorX, cursorY = GetCursorPosition()
    local bestId, bestFrame, bestArea
    for id, other in pairs(CDM.db.Displays) do
        -- A static group's own frame is only a handle
        local frame = other.type ~= 'group' and CDM:GetDisplayFrame(id)
        if frame and frame:IsVisible() then
            local left, bottom, width, height = NRSKNUI:GetSafeRect(frame)
            if left and bottom and width and height then
                local scale = frame:GetEffectiveScale()
                local x, y = cursorX / scale - left, cursorY / scale - bottom
                local inside = x >= 0 and y >= 0 and x <= width and y <= height
                if inside and (not bestArea or width * height < bestArea) and AllCanAnchor(displays, id) then
                    bestId, bestFrame, bestArea = id, frame, width * height
                end
            end
        end
    end
    return bestId, bestFrame
end

---How Select Frame finds, shows and reads other displays for the ones being edited
---@param displays CDMDisplay[]
---@return KajiGUIFrameNames
function Shared.FrameNames(displays)
    ---@param frameName string
    ---@return string
    local function Describe(frameName)
        local id = GetAnchorId(frameName)
        return id and PREFIX .. CDM:GetName(id) or frameName
    end

    return {
        tooltip = L["A frame's name, or NorskenAuras: and the name of a display."],
        describe = Describe,

        find = function()
            local id, frame = FindUnderCursor(displays)
            if not id then return nil end

            local frameName = PREFIX .. id
            return frame, frameName, Describe(frameName)
        end,

        read = function(text)
            if text == '' then
                return 'UIParent'
            end
            if strsub(text, 1, #PREFIX) ~= PREFIX then
                return text
            end

            local name = strsub(text, #PREFIX + 1)
            for id in pairs(CDM.db.Displays) do
                if CDM:GetName(id) == name and AllCanAnchor(displays, id) then
                    return PREFIX .. id
                end
            end
            return nil
        end,
    }
end
