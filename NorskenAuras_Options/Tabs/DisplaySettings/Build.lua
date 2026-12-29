---@class NorskenAuras
local NRSKNUI = _G.NorskenAuras
---@class CDMModule
local CDM = NRSKNUI:GetModule('CDM')
local AuraLook = NRSKNUI.GUIAuraLook
local Apply = NRSKNUI.Enum.Apply
local Theme = NRSKNUI.Theme
local L = NRSKNUI.Libs.AL
local rowHL = Theme.rowHeightLast

local setmetatable = setmetatable
local format = string.format
local ipairs = ipairs

---@class NRSKNUI.CDMDisplayTab
local DisplayTab = NRSKNUI.CDMDisplayTab
local BarColorSettings = DisplayTab.BarColorSettings
local BarIconSettings = DisplayTab.BarIconSettings
local PositionAndSize = DisplayTab.PositionAndSize
local TextureSettings = DisplayTab.TextureSettings
local IconSourceRows = DisplayTab.IconSourceRows
local SparkSettings = DisplayTab.SparkSettings
local BarSettings = DisplayTab.BarSettings
local PipSettings = DisplayTab.PipSettings
local SubElements = DisplayTab.SubElements
local SplitPower = DisplayTab.SplitPower

local TimerTextSettings = AuraLook.TimerTextSettings
local GeneralSettings = AuraLook.GeneralSettings
local SwipeSettings = AuraLook.SwipeSettings
local IconSettings = AuraLook.IconSettings
local TextRows = AuraLook.TextRows
local Heading = AuraLook.Heading
local Section = AuraLook.Section
local Assign = AuraLook.Assign
local Differ = AuraLook.Differ

-- The Width and Height sliders' ends
local MAX_SIZES = { icon = 128, bar = 600, texture = DisplayTab.MAX_TEXTURE_SIZE }

---@param page table
---@param iconIds string[] one type: a mixed group or selection builds one block per type
---@param apply fun(part: NorskenCore.Apply)
---@param refreshTree fun()
---@param triggerChip fun(index: number, trigger: table): string a trigger's icon and name
---@param opts? { title?: string, noGeneral?: boolean } set on each type's block of a mixed one
function DisplayTab:Build(page, iconIds, apply, refreshTree, triggerChip, opts)
    local title = opts and opts.title or L['Display']
    local noGeneral = opts and opts.noGeneral
    if #iconIds == 0 then
        page:Card(title, 'all'):Row(rowHL, 0):Text(nil, { width = 1, text = L['This group has no icons yet.'], bgMode = 'hide' })
        return
    end

    local icons = {} ---@type table[]
    for _, id in ipairs(iconIds) do
        local display = CDM:Get(id)
        -- An aura group edits as an icon with no triggers of its own, writes reach the group
        if display.type == 'auragroup' then
            display = setmetatable({ Triggers = {} }, { __index = display, __newindex = display })
        end
        icons[#icons + 1] = display
    end
    local auraGroup = icons[1].type == 'auragroup'
    local style = icons[1].Style

    local mixed = Differ(icons, function(display) return display.Style end)

    -- The shared rows send Position for an element's own anchor, which only a restyle places
    -- The display's own spot goes through Layout's apply(Apply.Position)
    ---@param part NorskenCore.Apply
    local function applyElement(part)
        apply(part == Apply.Position and Apply.Look or part)
    end

    ---@param path string[]
    ---@param value any
    ---@param part NorskenCore.Apply
    ---@param more boolean? another set follows, which applies both at once
    local function set(path, value, part, more)
        for _, display in ipairs(icons) do
            Assign(display.Style, path, value)
        end
        if not more then
            applyElement(part)
        end
    end

    -- Takes style values back to what they are now, for picks shown before they're kept
    ---@param keys string[]
    ---@return fun(quiet: boolean?) back quiet leaves the drawing to a set that follows
    local function keep(keys)
        local saved = {} ---@type table<string, any>[]
        for i, display in ipairs(icons) do
            saved[i] = {}
            for _, key in ipairs(keys) do
                saved[i][key] = display.Style[key]
            end
        end
        return function(quiet)
            for i, display in ipairs(icons) do
                for _, key in ipairs(keys) do
                    display.Style[key] = saved[i][key]
                end
            end
            if not quiet then
                applyElement(Apply.Layout)
            end
        end
    end

    local isBar = icons[1].type == 'bar'
    local isTexture = icons[1].type == 'texture'
    -- A mixed selection has one per type, each keeping its own open state
    local sizeKey = 'size:' .. icons[1].type
    if icons[1].type == 'text' then
        -- Its one text is its only sub element
        ---@param path string[]
        ---@param value any
        ---@param part NorskenCore.Apply
        local function setText(path, value, part)
            for _, display in ipairs(icons) do
                Assign(display.SubRegions[1], path, value)
            end
            applyElement(part)
        end
        local textMixed = Differ(icons, function(display) return display.SubRegions[1] end)

        -- A Grid dynamic group gives it a fixed cell instead of fitting it
        local inGrid = false
        for _, display in ipairs(icons) do
            inGrid = inGrid or (CDM:IsDynamic(display.parent) and CDM:Get(display.parent).Layout.Grow == 'GRID')
        end
        page:Card(title, 'all'):Rebuild(function(card)
            if Section(card, 'text', L['Text Settings']) then
                TextRows(card, page, icons[1].SubRegions[1], setText, textMixed, 'cdm:main', {
                    displays = icons,
                    slot = 1,
                    main = true,
                    isValue = DisplayTab.IsValueTrigger,
                    codes = NRSKNUI.CDMOptions.TextSections,
                    checkCount = DisplayTab.CheckCount,
                })
            end
            Heading(card, L['Layout'])
            if Section(card, sizeKey, inGrid and L['Position and Size Settings'] or L['Position Settings']) then
                PositionAndSize(card, page, style, set, mixed, icons, apply, 600, not inGrid)
            end
            if not noGeneral and Section(card, 'general', L['General']) then
                GeneralSettings(card, page, style, set, mixed, false)
            end
        end)
        return
    end
    if auraGroup then
        page:Card(title, 'all'):Rebuild(function(card)
            AuraLook.AuraGroupRows(card, page, style, set, mixed, noGeneral, function()
                SubElements(card, page, icons, applyElement, triggerChip)
            end)
        end)
        return
    end
    page:Card(title, 'all'):Rebuild(function(card)
        if isBar then
            if Section(card, 'bar', L['Bar Settings']) then
                BarSettings(card, page, style, set, mixed)
            end
            if Section(card, 'barColor', L['Color Settings']) then
                BarColorSettings(card, page, style, set, mixed, icons)
            end
            if Section(card, 'spark', L['Spark Settings']) then
                SparkSettings(card, page, style, set, mixed)
            end
            Heading(card, L['Icon'])
            if Section(card, 'barIcon', L['Icon Settings']) then
                BarIconSettings(card, page, style, set, mixed, refreshTree, keep)
            end
            local powerType
            for _, display in ipairs(icons) do
                powerType = powerType or SplitPower(display)
            end
            if powerType then
                Heading(card, CDM.POWER_NAMES[powerType])
                if Section(card, 'pips', format(L['%s Settings'], CDM.PIP_NAMES[powerType])) then
                    PipSettings(card, style, set, mixed)
                end
            end
        elseif isTexture then
            if Section(card, 'texture', L['Texture Settings']) then
                TextureSettings(card, style, set, mixed, refreshTree, keep)
            end
        else
            if Section(card, 'icon', L['Icon Settings']) then
                IconSettings(card, page, style, set, mixed, function()
                    IconSourceRows(card, page, style, set, mixed, refreshTree, keep, 'cdm:icon')
                end)
            end
            if Section(card, 'swipe', L['Swipe Settings']) then
                SwipeSettings(card, page, style, set, mixed)
            end
            local triggers = icons[1].Triggers
            for _, display in ipairs(icons) do
                if #display.Triggers > #triggers then
                    triggers = display.Triggers
                end
            end
            if Section(card, 'timerText', L['Timer Text Settings']) then
                TimerTextSettings(card, page, style, set, mixed, triggers)
            end
        end
        Heading(card, L['Layout'])
        if Section(card, sizeKey, L['Position and Size Settings']) then
            PositionAndSize(card, page, style, set, mixed, icons, apply, MAX_SIZES[icons[1].type])
        end
        if not noGeneral and Section(card, 'general', L['General']) then
            GeneralSettings(card, page, style, set, mixed, isBar)
        end

        Heading(card, L['Sub Elements'])
        SubElements(card, page, icons, applyElement, triggerChip)
    end)
end

---General across every type, for a group or selection holding more than one
---@param page table
---@param iconIds string[]
---@param apply fun(part: NorskenCore.Apply)
function DisplayTab:BuildShared(page, iconIds, apply)
    local icons = {} ---@type table[]
    for _, id in ipairs(iconIds) do
        icons[#icons + 1] = CDM:Get(id)
    end
    local mixed = Differ(icons, function(display) return display.Style end)

    ---@param path string[]
    ---@param value any
    ---@param part NorskenCore.Apply
    local function set(path, value, part)
        for _, display in ipairs(icons) do
            Assign(display.Style, path, value)
        end
        apply(part)
    end

    page:Card(format(L['All (%d)'], #icons), 'all'):Rebuild(function(card)
        if Section(card, 'general', L['General']) then
            GeneralSettings(card, page, icons[1].Style, set, mixed, false)
        end
    end)
end
