---@class NorskenAuras
local NRSKNUI = _G.NorskenAuras
local Browser = NRSKNUI.CDMBrowser
local Apply = NRSKNUI.Enum.Apply
local Theme = NRSKNUI.Theme
local L = NRSKNUI.Libs.AL
local rowH = Theme.rowHeight

---@class NRSKNUI.CDMDisplayTab
local DisplayTab = NRSKNUI.CDMDisplayTab
local ICON_SOURCES = DisplayTab.ICON_SOURCES

---Where an icon's art comes from, its trigger or a pick by hand
---@param card table
---@param page table
---@param style table read side
---@param set fun(path: string[], value: any, part: NorskenCore.Apply)
---@param mixed fun(path: (string|number)[], default: any?): KajiGUIMixedEntry[]?
---@param refreshTree fun() the sidebar shows the icon too
---@param keep fun(keys: string[]): fun(quiet: boolean?)
---@param condition string the page condition that shows an icon
function DisplayTab.IconSourceRows(card, page, style, set, mixed, refreshTree, keep, condition)
    local sourceRow = card:Row(rowH)
    sourceRow:Dropdown(L['Icon Source'], {
        width = 0.5,
        conditions = { condition },
        options = ICON_SOURCES,
        value = style.IconSource,
        mixed = mixed({ 'IconSource' }),
        callback = function(value)
            set({ 'IconSource' }, value, Apply.Look)
            refreshTree()
            page:Refresh()
        end,
    })
    local function SetIcon(icon)
        set({ 'ManualIcon' }, icon, Apply.Look)
        refreshTree()
    end
    Browser:IconBox(sourceRow, L['Manual Icon'], {
        conditions = { condition },
        tooltip = L['An icon file ID or an atlas name. Automatic uses it for triggers without an icon of their own, such as Player Stat.'],
        value = style.ManualIcon,
        mixed = mixed({ 'ManualIcon' }),
        callback = function(icon)
            SetIcon(icon)
            card:Rebuild()
        end,
        onClick = function()
            local back = keep({ 'ManualIcon' })
            Browser:Open(Browser.ICONS, {
                value = style.ManualIcon,
                apply = SetIcon,
                restore = function(quiet)
                    back(quiet)
                    refreshTree()
                end,
            })
        end,
    })
end
