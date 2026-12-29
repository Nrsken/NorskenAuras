---@class NorskenAuras
local NRSKNUI = _G.NorskenAuras
---@class CDMModule
local CDM = NRSKNUI:GetModule('CDM')
local CenterOffset = NRSKNUI.Pixel.CenterOffset
local ToTenths = NRSKNUI.Pixel.ToTenths
local Apply = NRSKNUI.Enum.Apply
local Anchors = NRSKNUI.Anchors
local L = NRSKNUI.Libs.AL

--[[
Where a display sits, on the screen with a mover, in its group or matched to a group's width
Also keeps a display in place on screen when it moves to another group
]]

local strfind = string.find
local UIParent = UIParent
local sort = table.sort
local wipe = table.wipe
local ipairs = ipairs
local max = math.max
local min = math.min
local pairs = pairs

-- Placing --

---Give a placed display its box for the window and bring along what's anchored to it
---@param frame Frame
---@param id string
---@param locked boolean|string? something else places it, so it only selects; a string says what
---@param fixedX string? a group places it across, so only its distance from it moves; the string says so
function CDM:RegisterAnchor(frame, id, locked, fixedX)
    local display = self:Get(id)
    Anchors:Register(self, id, frame, 'cooldownManager', {
        db = function() return CDM:Get(id) end,
        apply = function(aceModule) aceModule:ApplySettings(Apply.Position, id) end,
        displayName = self:GetName(id),
        bounds = display.type == 'group' and function() return CDM:GetGroupBounds(id) end or nil,
        locked = locked,
        fixedX = fixedX,
        yKey = fixedX and 'MatchYOffset' or nil,
    })
    self:MoveDisplayAnchor(id)
    self:RefreshFollowers(id)
end

---A static group's frame is a small handle, this is the area of what hangs off it
---@param id string
---@return number? left in UIParent's units, nil when nothing inside has a readable size
---@return number? bottom
---@return number? right
---@return number? top
function CDM:GetGroupBounds(id)
    local left, bottom, right, top
    local base = UIParent:GetEffectiveScale()

    for _, leaf in ipairs(self:GetLeaves(id)) do
        local frame = self:GetDisplayFrame(leaf)
        if frame and frame:IsShown() then
            local x, y, width, height = NRSKNUI:GetSafeRect(frame)
            -- Empty slots keep a sliver of size and an icon holding an aura can have a secret one
            if x and y and width and height and width > 1 and height > 1 then
                local ratio = frame:GetEffectiveScale() / base
                local l, b, r, t = x * ratio, y * ratio, (x + width) * ratio, (y + height) * ratio
                left = left and min(left, l) or l
                bottom = bottom and min(bottom, b) or b
                right = right and max(right, r) or r
                top = top and max(top, t) or t
            end
        end
    end

    return left, bottom, right, top
end

---The point a dynamic group is pinned at, the picked one or its grow anchor
---@param frame Frame|NorskenCore.DynamicGroup|CDMChainGroup
---@param display CDMDisplay
---@return string?
function CDM:GroupPoint(frame, display)
    return display.Position.SelfPoint or frame:GetResolvedAnchor(display.Layout.Grow)
end

-- The group a bar matches the width of, the picked one or the one holding its role right now
---@param display CDMDisplay
---@return string? groupId nil when no group holds the role or the picked one isn't built
local function MatchedGroup(display)
    local match = display.MatchWidth
    local groupId = CDM.ANCHOR_ROLES[match] and CDM.roleGroups[match] or match
    return CDM.containers[groupId] and groupId or nil
end

-- The frames at the row's two ends, the whole row for a chain and nil while nothing shows
---@param group NorskenCore.DynamicGroup|CDMChainGroup
---@return Frame? first
---@return Frame? last
local function RowEnds(group)
    if group.isChain then
        ---@cast group CDMChainGroup
        if group.extent > 1 then
            return group.chain, group.chain
        end
        return
    end
    ---@cast group NorskenCore.DynamicGroup
    return group:GetHorizontalEnds()
end

-- Kept per character, so a bar holds its size while the group hides, through a reload too
---@param uid string the group's
---@param first Frame
---@param last Frame
local function SaveRow(uid, first, last)
    local left, bottom, _, height = NRSKNUI:GetSafeRect(first)
    local lastLeft, _, lastWidth = NRSKNUI:GetSafeRect(last)
    if not (left and bottom and height and lastLeft and lastWidth) then return end

    local saved = NRSKNUI:GetCharacterSettings()
    if not saved.MatchedRows then
        saved.MatchedRows = {}
    end
    local row = saved.MatchedRows[uid]
    if not row then
        row = {}
        saved.MatchedRows[uid] = row
    end
    local scale = first:GetEffectiveScale() / UIParent:GetEffectiveScale()
    row.left, row.width = left * scale, (lastLeft + lastWidth - left) * scale
    row.bottom, row.top = bottom * scale, (bottom + height) * scale
end

-- The matched group's row as it last showed, nil for a bar at its own size
---@param display CDMDisplay
---@return CDMMatchedRow?
local function MatchedRow(display)
    local groupId = display.MatchWidth and MatchedGroup(display)
    local rows = NRSKNUI:GetCharacterSettings().MatchedRows
    if groupId and rows then
        return rows[CDM:Get(groupId).uid]
    end
end

---@param display CDMDisplay
---@return number? width nil for a bar at its own
function CDM:GetMatchedWidth(display)
    local row = MatchedRow(display)
    return row and max(row.width, display.Position.MatchMinWidth)
end

---Where a bar wider than its row starts from the row's left edge, it grows as the row does
---@param point string the group's resolved anchor
---@param rowWidth number
---@param width number
---@return number
function CDM.WideStart(point, rowWidth, width)
    if strfind(point, 'LEFT') then
        return 0
    elseif strfind(point, 'RIGHT') then
        return rowWidth - width
    end
    return CenterOffset(rowWidth, width)
end

---Whether a bar sits on its group right now, not on a class where no group holds its role
---@param display CDMDisplay
---@return boolean
function CDM:IsAttached(display)
    if not display.MatchWidth or display.MatchSide == 'NONE' then return false end
    local groupId = MatchedGroup(display)
    if not groupId then return false end

    local group = self.containers[groupId]
    ---@cast group NorskenCore.DynamicGroup|CDMChainGroup
    return RowEnds(group) ~= nil or MatchedRow(display) ~= nil
end

---@param id string
function CDM:PlaceMatchedBar(id)
    local frame, display = self.icons[id], self:Get(id)
    if frame and display and not self:IsDynamic(display.parent) then
        self:Place(frame, id, display)
    end
end

---A top-level display sits on the screen with a mover, one in a group hangs off its frame
---@param frame Frame
---@param id string
---@param display CDMDisplay
---@param point string? a dynamic group's grow anchor, used over Position.AnchorFrom
function CDM:Place(frame, id, display, point)
    local parent = display.parent and self:Get(display.parent)
    local position = display.Position
    ---@cast frame CDMPlaced
    local extraX, extraY = frame.conditionX or 0, frame.conditionY or 0 -- Offset conditions, never saved

    self:DropSpan(frame)
    self.matchedBars[id] = display.MatchWidth
    local groupId = display.MatchWidth and MatchedGroup(display)
    if groupId then
        local matched = self.containers[groupId]
        ---@cast matched NorskenCore.DynamicGroup|CDMChainGroup
        local first, last = RowEnds(matched)
        if first and last then
            -- A chained row can have a secret size, its group never does
            local chained = matched.isChain
            SaveRow(self:Get(groupId).uid, chained and matched or first, chained and matched or last)
        end
        local row = MatchedRow(display)
        frame:NCSetSize(self:GetMatchedWidth(display) or display.Style.Width, display.Style.Height)

        if self:IsAttached(display) then
            local above = display.MatchSide == 'ABOVE'
            local edge, groupEdge = above and 'BOTTOM' or 'TOP', above and 'TOP' or 'BOTTOM'
            local y = position.MatchYOffset + extraY
            frame:SetParent(parent and self.containers[display.parent] or UIParent)
            self.anchoredTo[id] = nil
            frame:ClearAllPoints()

            local minWidth = position.MatchMinWidth
            if first and last and (matched.isChain or not row or row.width >= minWidth) then
                local padX, padY = 0, 0
                if matched.isChain then
                    ---@cast matched CDMChainGroup
                    -- Its slots each carry their spacing on the right or bottom
                    if matched.grow.horizontal then
                        padX = matched.config.Spacing
                    elseif not above then
                        padY = matched.config.Spacing
                    end
                    if minWidth > 0 then
                        first = matched:UseSpan(frame, minWidth)
                        last = first
                    end
                end
                -- Anchored to the group's end icons so the bar stretches with them
                frame:NCSetPoint(edge .. 'LEFT', first, groupEdge .. 'LEFT', extraX, y + padY)
                frame:NCSetPoint(edge .. 'RIGHT', last, groupEdge .. 'RIGHT', extraX - padX, y + padY)
            else
                ---@cast row -nil
                local point = matched:GetResolvedAnchor(self:Get(groupId).Layout.Grow)
                ---@cast point -nil
                local x = extraX + CDM.WideStart(point, row.width, max(row.width, minWidth))
                if first then
                    frame:NCSetPoint(edge .. 'LEFT', first, groupEdge .. 'LEFT', x, y)
                else
                    frame:NCSetGridPoint(edge .. 'LEFT', UIParent, 'BOTTOMLEFT', row.left + x, (above and row.top or row.bottom) + y)
                end
            end

            frame:SetFrameStrata(display.Strata or matched:GetFrameStrata())
            self:RegisterAnchor(frame, id, nil, L["It matches a group's width, so only its Y Offset moves."])
            return
        end
    elseif display.MatchWidth then
        frame:NCSetSize(display.Style.Width, display.Style.Height)
    end

    self:HangDisplay(id, display)

    -- Inside a group it hangs off the group's frame
    if parent then
        local host = self.containers[display.parent]
        -- A picked frame wins over the group, as its parent too when asked
        local target = frame:NCParentToAnchor(display, host) or host
        frame:ClearAllPoints()

        -- The path a drag places with, anything else hops on release
        frame:NCSetGridPoint(point or position.AnchorFrom, target, position.AnchorTo, position.XOffset + extraX, position.YOffset + extraY)
        frame:SetFrameStrata(display.Strata or host:GetFrameStrata())
        self:RegisterAnchor(frame, id, self:IsDynamic(display.parent))
        return
    end

    -- On the screen it gets a mover
    frame:NCParentToAnchor(display, UIParent)
    if point then
        ---@cast frame NorskenCore.DynamicGroup
        frame:UpdateGroupPosition(display, display.Layout.Grow, extraX, extraY)
    else
        frame:NCApplyPosition(display, extraX, extraY)
    end

    self:RegisterAnchor(frame, id)
end

-- Keeping place --

---@param frame Frame
---@param point string
---@return number? x, number? y screen coordinates
local function PointCoords(frame, point)
    -- An icon in a group holding an aura has a secret position and size
    local left, bottom, width, height = NRSKNUI:GetSafeRect(frame)
    if not (left and bottom and width and height) then return end

    local scale = frame:GetEffectiveScale()
    local x = point:find('LEFT') and left or point:find('RIGHT') and left + width or left + width / 2
    local y = point:find('TOP') and bottom + height or point:find('BOTTOM') and bottom or bottom + height / 2

    return x * scale, y * scale
end

---Rewrite a display's offsets so it stays where it is on screen under a new parent
---@param id string
---@param parentId string?
function CDM:KeepPlace(id, parentId)
    local display = self:Get(id)
    local position = display and display.Position
    local frame = self:GetDisplayFrame(id)
    if not (position and frame) then return end
    -- Anchored to its frame or nameplate, wherever its group goes
    if display.anchorFrameType == 'SELECTFRAME' or display.anchorFrameType == 'NAMEPLATE' then return end
    if self:IsAttached(display) then return end

    local host = not parentId and UIParent or self.containers[parentId]
    if not host then return end

    local point = display.type == 'dynamicgroup' and self:GroupPoint(frame, display) or position.AnchorFrom
    local fx, fy = PointCoords(frame, point)
    local hx, hy = PointCoords(host, position.AnchorTo)
    if not (fx and hx) then return end

    -- What's on screen includes the offset conditions, which aren't saved
    local scale = frame:GetEffectiveScale()
    position.XOffset = ToTenths((fx - hx) / scale - (frame.conditionX or 0))
    position.YOffset = ToTenths((fy - hy) / scale - (frame.conditionY or 0))
end

-- Anchor roles --

-- Reused on every call, at each combat end and layout change
local holders = {} ---@type string[]
local loaded = {} ---@type table<string, string>
local standby = {} ---@type table<string, string>
local groupStates = {} ---@type table<string, CDMLoadState>

---Whether a display hangs off a nameplate, where nothing can be measured
---By itself, through a group it's in or through the display it's anchored to
---@param display CDMDisplay?
---@return boolean
function CDM:OnNameplate(display)
    while display do
        if not self:IsDynamic(display.parent) then
            local anchorType = display.anchorFrameType
            if anchorType == 'NAMEPLATE' then return true end
            local anchorId = anchorType == 'SELECTFRAME' and CDM.GetAnchorId(display.ParentFrame)
            if anchorId and self:OnNameplate(self:Get(anchorId)) then return true end
        end
        display = display.parent and self:Get(display.parent)
    end
    return false
end

-- The first loaded group with each role in tree order wins
-- One hidden only by situational load conditions keeps its role, so its followers stay put
---@param self CDMModule
---@return string? primary group ids
---@return string? secondary
local function RoleHolders(self)
    -- The best state inside each group, none for a group with nothing to load
    wipe(groupStates)
    for id in pairs(self.displayShown) do
        local state = self.loadStates[id] or self:GetLoadState(id)
        if state ~= 'unloaded' then
            -- A parent already marked had its own parents marked with it
            local parent = self:Get(id).parent
            while parent and groupStates[parent] ~= 'loaded' and groupStates[parent] ~= state do
                groupStates[parent] = state
                parent = self:Get(parent).parent
            end
        end
    end

    wipe(holders)
    for id in pairs(self.containers) do
        -- The unit frames can't follow one that moves with a nameplate
        if groupStates[id] and self:Get(id).UFAnchor and not self:OnNameplate(self:Get(id)) then
            holders[#holders + 1] = id
        end
    end
    sort(holders, self.TreeBefore)

    wipe(loaded)
    wipe(standby)
    for _, id in ipairs(holders) do
        local role = self:Get(id).UFAnchor
        local byRole = groupStates[id] == 'loaded' and loaded or standby
        byRole[role] = byRole[role] or id
    end

    local primary = loaded.primary or standby.primary
    local secondary = loaded.secondary or standby.secondary
    if not primary then
        return secondary -- A lone secondary takes the primary role
    end

    return primary, secondary
end

---The groups the unit frame anchor follows
---@return Frame? primary, Frame? secondary, number minWidth
function CDM:GetAnchorGroups()
    local primary, secondary = RoleHolders(self)
    local containers = self.containers
    return primary and containers[primary], secondary and containers[secondary], self.db.AnchorMinWidth
end

---Bars matching a role move to the group holding it now, after a load or role change
function CDM:UpdateRoleGroups()
    local followed = false
    for _, match in pairs(self.matchedBars) do
        followed = followed or self.ANCHOR_ROLES[match] == true
    end
    if not followed then return end

    local roleGroups = self.roleGroups
    local oldPrimary, oldSecondary = roleGroups.primary, roleGroups.secondary
    local primary, secondary = RoleHolders(self)
    -- A class with one group gives both roles that one
    secondary = secondary or primary
    if primary == oldPrimary and secondary == oldSecondary then return end

    roleGroups.primary, roleGroups.secondary = primary, secondary
    for id, match in pairs(self.matchedBars) do
        if match == 'primary' and primary ~= oldPrimary or match == 'secondary' and secondary ~= oldSecondary then
            self:PlaceMatchedBar(id)
        end
    end
end
