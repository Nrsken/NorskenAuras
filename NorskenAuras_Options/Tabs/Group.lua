---@class NorskenAuras
local NRSKNUI = _G.NorskenAuras
---@class CDMModule
local CDM = NRSKNUI:GetModule('CDM')
local AuraLook = NRSKNUI.GUIAuraLook
local Browser = NRSKNUI.CDMBrowser
local Shared = NRSKNUI.CDMOptions
local Apply = NRSKNUI.Enum.Apply
local Theme = NRSKNUI.Theme
local L = NRSKNUI.Libs.AL
local PositionConfig = Shared.PositionConfig
local RefreshTree = Shared.RefreshTree
local Applier = Shared.Applier
local Section = AuraLook.Section
local rowH = Theme.rowHeight

local format = string.format

local ANCHOR_ROLES = {
    { value = 'none',      text = L['None'] },
    { value = 'primary',   text = L['Primary'] },
    { value = 'secondary', text = L['Secondary'] },
}

local function ScheduleAnchorUpdate()
    CDM:SendMessage('NRSKNUI_CDM_LAYOUT_CHANGED')
end

---@param page table
---@param id string
local function BuildGroupTab(page, id)
    local display = CDM:Get(id)
    local apply = Applier(id)
    local dynamic = display.type == 'dynamicgroup'
    local auraGroup = display.type == 'auragroup'
    local grow = (dynamic or auraGroup) and display.Layout.Grow

    page:Card(L['Group'], 'all'):Rebuild(function(card)
        if Section(card, 'groupIcon', L['Group Icon']) then
            local iconRow = card:Row(rowH)
            local function SetIcon(icon)
                display.Icon = icon
                RefreshTree()
            end
            Browser:IconBox(iconRow, L['Icon'], {
                tooltip = auraGroup and L['The icon this aura group shows in the list. Empty uses its first spell.']
                    or L['The icon this group shows in the list. Empty uses its first icon.'],
                value = display.Icon,
                callback = function(icon)
                    SetIcon(icon)
                    card:Rebuild()
                end,
                onClick = function()
                    local before = display.Icon
                    Browser:Open(Browser.ICONS, {
                        value = before,
                        apply = SetIcon,
                        restore = function() SetIcon(before) end,
                    })
                end,
            })
        end

        local unsized = dynamic and CDM:OnNameplate(display) and CDM:GetUnsizedChild(id)
        if (dynamic or auraGroup) and Section(card, 'groupLayout', L['Dynamic Group Settings'], {
            notice = unsized and {
                level = 'warning',
                title = L['Nameplate'],
                text = format(L["%s keeps its spot on a nameplate, even while it isn't showing. An aura group closes the gaps."], CDM:GetName(unsized)),
            } or nil,
        }) then
            card:Premade('DynamicGroupCard', {
                db = display.Layout,
                showLimit = dynamic,
                extraRows = auraGroup and function(c) AuraLook.AuraGroupCountRows(c, display, apply) end or nil,
                -- A chained group never reads the limit, asked each rebuild as Grid lifts it
                limitNotice = function()
                    local chained, child = CDM:WantsChain(id)
                    return chained and {
                        level = 'info',
                        title = L['Limit Information'],
                        text = format(L["%s can show a secret value, so we can't count how many are showing. Use Grid if you need a limit."], CDM:GetName(child)),
                    } or nil
                end,
                onChangeCallback = function()
                    -- A picked point belongs to the direction it was picked for
                    if display.Layout.Grow ~= grow then
                        grow = display.Layout.Grow
                        display.Position.SelfPoint = nil
                    end
                    apply(Apply.Layout)
                end,
            })
        end

        if dynamic and Section(card, 'groupAnchor', L['Class Group']) then
            card:Row(rowH):Dropdown(L['Anchor Role'], {
                width = 1,
                options = ANCHOR_ROLES,
                value = display.UFAnchor or 'none',
                tooltip = L['Unit frames and bars set to Class Primary or Class Secondary follow the loaded group with this role. Give one group per class or spec the Primary role.'],
                callback = function(value)
                    display.UFAnchor = value ~= 'none' and value or nil
                    CDM:DropBadAnchors()
                    ScheduleAnchorUpdate()
                end,
            })
        end

        if Section(card, 'groupPosition', L['Position and Size Settings']) then
            card:Premade('PositionCard', PositionConfig(id))
        end
    end)
end

Shared.BuildGroupTab = BuildGroupTab
Shared.ScheduleAnchorUpdate = ScheduleAnchorUpdate
