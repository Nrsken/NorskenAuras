---@class NorskenAuras
local NRSKNUI = _G.NorskenAuras
---@class CDMModule
local CDM = NRSKNUI:GetModule('CDM')
local Apply = NRSKNUI.Enum.Apply
local L = NRSKNUI.Libs.AL
local GUI = NRSKNUI.GUI

local ipairs = ipairs
local format = string.format
local CopyTable = CopyTable
local RunNextFrame = RunNextFrame

local Shared = NRSKNUI.CDMOptions
local Holder = Shared.Holder
local Reopen = Shared.Reopen
local Tree = Shared.Tree

-- Actions --

---Select a display that was just created and open its name for editing in the tree.
---@param id string
local function SelectAndRename(id)
    CDM:ApplySettings(Apply.All, id)
    Reopen(id)
    RunNextFrame(function()
        local tree = Tree()
        if tree then tree:BeginRename(id) end
    end)
end

local function NewIcon()
    SelectAndRename(CDM:CreateIcon(L['New Icon'], CDM:NewTrigger('spell')))
end

-- A new progress bar starts as a cast bar, its trigger picks what it shows
local function NewProgressBar()
    SelectAndRename(CDM:CreateBar(L['New Progress Bar'], CDM:NewTrigger('cast')))
end

local function NewText()
    SelectAndRename(CDM:CreateText(L['New Text'], CDM:NewTrigger('spell')))
end

local function NewResourceBar()
    SelectAndRename(CDM:CreateResourceBar())
end

---@param dynamic boolean
local function NewGroup(dynamic)
    SelectAndRename(CDM:CreateGroup(dynamic and L['New Dynamic Group'] or L['New Group'], dynamic))
end

local function NewAuraGroup()
    SelectAndRename(CDM:CreateAuraGroup(L['New Aura Group']))
end

---@param id string
local function ToggleDisplay(id)
    local display = CDM:Get(id)
    display.Enabled = not display.Enabled
    CDM:ApplySettings(Apply.Visibility, id)
    local tree = Tree()
    Reopen(tree and tree:GetSelected() or id)
end

---@param id string
local function DuplicateDisplay(id)
    local newId = CDM:Duplicate(id)
    if not newId then return end

    CDM:ApplySettings(Apply.All, { Holder(CDM:Get(newId).parent, newId) })
    Reopen(newId)
end

---Take a display out of its group, rebuilding what held it and what holds it now.
---@param id string
local function Ungroup(id)
    local from = CDM:Get(id).parent
    if not from then return end

    CDM:Ungroup(id)
    CDM:ApplySettings(Apply.All, { Holder(from, id), Holder(CDM:Get(id).parent, id) })
end

---@param ids string[]
---@param keepChildren boolean?
local function DeleteDisplays(ids, keepChildren)
    -- what held them and what a removed group hands on; Release re-places Match Width bars
    local touched, kept = {}, {}
    for _, id in ipairs(ids) do
        local display = CDM:Get(id)
        if display then
            touched[#touched + 1] = Holder(display.parent, id)
            if keepChildren then
                for _, child in ipairs(CDM:GetChildren(id)) do
                    kept[#kept + 1] = child.key
                end
            end
        end
    end

    for _, id in ipairs(ids) do
        CDM:Delete(id, keepChildren) -- a child already taken by its group is skipped
    end
    for _, key in ipairs(kept) do
        local display = CDM:Get(key)
        if display then
            touched[#touched + 1] = Holder(display.parent, key)
        end
    end
    CDM:ApplySettings(Apply.All, touched)
    Reopen()
end

local COPY_PARTS = {
    { part = 'all',        text = L['Everything'], paste = L['Paste Settings'] },
    { part = 'display',    text = L['Display'],    paste = L['Paste Display Settings'] },
    { part = 'trigger',    text = L['Trigger'],    paste = L['Paste Trigger Settings'] },
    { part = 'conditions', text = L['Conditions'], paste = L['Paste Condition Settings'] },
    { part = 'actions',    text = L['Actions'],    paste = L['Paste Action Settings'] },
    { part = 'animation',  text = L['Animations'], paste = L['Paste Animation Settings'] },
    { part = 'load',       text = L['Load'],       paste = L['Paste Load Settings'] },
}
local GROUP_PARTS = {
    { part = 'group', text = L['Group'], paste = L['Paste Group Settings'] },
}
-- An aura group has no conditions or actions
local AURA_GROUP_PARTS = { COPY_PARTS[1], COPY_PARTS[2], COPY_PARTS[3], COPY_PARTS[6], COPY_PARTS[7] }

local clipboard ---@type { source: table, part: table }? -- kept for the session only

---@param id string
local function PasteSettings(id)
    CDM:PasteSettings(clipboard.source, id, clipboard.part.part)
    CDM:ApplySettings(Apply.All, id)
    Reopen(id)
end

---@param id string
---@param keepChildren boolean?
local function DeletePrompt(id, keepChildren)
    local name = CDM:GetName(id)
    local inside = not keepChildren and CDM:IsGroup(id) and #CDM:GetLeaves(id) or 0
    local text
    if keepChildren then
        text = format(L["Remove the group '%s'? Everything inside it stays."], name)
    elseif inside > 0 then
        text = format(L["Delete '%s' and the %d displays inside it? This cannot be undone."], name, inside)
    else
        text = format(L["Delete '%s'? This cannot be undone."], name)
    end

    GUI:Prompt({
        title = L['Delete'],
        text = text,
        onAccept = function() DeleteDisplays({ id }, keepChildren) end,
        acceptText = L['Delete'],
        cancelText = L['Cancel'],
    })
end

---Right click on a multi selection.
---@param ids string[]
local function MultiContextMenu(ids)
    GUI:ShowContextMenu({
        {
            text = L['Delete All'],
            onClick = function()
                -- everything that goes: the picked rows and what their groups hold, each once
                local going, count = {}, 0
                for _, id in ipairs(ids) do
                    local all = CDM:IsGroup(id) and CDM:GetLeaves(id) or {}
                    all[#all + 1] = id
                    for _, key in ipairs(all) do
                        if not going[key] then
                            going[key] = true
                            count = count + 1
                        end
                    end
                end
                GUI:Prompt({
                    title = L['Delete All'],
                    text = format(L['Delete %d displays? This cannot be undone.'], count),
                    onAccept = function() DeleteDisplays(ids) end,
                    acceptText = L['Delete'],
                    cancelText = L['Cancel'],
                })
            end,
        },
    })
end

---A built-in aura group's two resets, as the Auras page had them: its spells, or everything.
---@param id string
---@param entries table[]
local function BuiltinResetEntries(id, entries)
    local display = CDM:Get(id)
    local edited = {}
    for _, shipped in ipairs(NRSKNUI.AuraTriggers:GetShippedLists(display.Trigger)) do
        if shipped.Added or shipped.Removed then
            edited[#edited + 1] = shipped
        end
    end
    if edited[1] then
        entries[#entries + 1] = {
            text = L['Reset Spells to Default'],
            onClick = function()
                GUI:Prompt({
                    title = L['Reset Spells to Default'],
                    text = L['Remove the spells you added and switch every default spell back on?'],
                    onAccept = function()
                        for _, shipped in ipairs(edited) do
                            shipped.Added, shipped.Removed = nil, nil
                        end
                        NRSKNUI.AuraTriggers:Invalidate()
                        Reopen(id)
                    end,
                    acceptText = L['Reset'],
                    cancelText = L['Cancel'],
                })
            end,
        }
    end
    entries[#entries + 1] = {
        text = L['Reset Everything to Default'],
        onClick = function()
            GUI:Prompt({
                title = L['Reset Everything to Default'],
                text = format(L["Put '%s' back to how it shipped, spells, layout and position included?"], CDM:GetName(id)),
                onAccept = function()
                    CDM:ResetBuiltin(id)
                    CDM:ApplySettings(Apply.All, id)
                    NRSKNUI.AuraTriggers:Invalidate()
                    Reopen(id)
                end,
                acceptText = L['Reset'],
                cancelText = L['Cancel'],
            })
        end,
    }
end

---@param id string
local function ContextMenu(id)
    local display = CDM:Get(id)
    local isGroup = CDM:IsGroup(id)
    local entries = {}
    entries[#entries + 1] = { text = display.Enabled and L['Disable'] or L['Enable'], onClick = function() ToggleDisplay(id) end }
    entries[#entries + 1] = { text = L['Rename'], onClick = function() Tree():BeginRename(id) end }
    entries[#entries + 1] = { text = L['Duplicate'], onClick = function() DuplicateDisplay(id) end }
    entries[#entries + 1] = {
        text = L['Export'],
        onClick = function()
            local text = CDM:Export(id)
            if text then GUI:CopyDialog(format(L['Export %s'], CDM:GetName(id)), text) end
        end,
    }

    local copyEntries = {}
    local parts = isGroup and GROUP_PARTS or display.type == 'auragroup' and AURA_GROUP_PARTS or COPY_PARTS
    for _, part in ipairs(parts) do
        copyEntries[#copyEntries + 1] = {
            text = part.text,
            onClick = function() clipboard = { source = CopyTable(display), part = part } end,
        }
    end
    entries[#entries + 1] = { text = L['Copy settings...'], submenu = copyEntries }
    if clipboard and CDM:CanPasteSettings(clipboard.source, id, clipboard.part.part) then
        entries[#entries + 1] = { text = clipboard.part.paste, onClick = function() PasteSettings(id) end }
    end
    if display.builtin then BuiltinResetEntries(id, entries) end

    if display.parent then
        entries[#entries + 1] = {
            text = L['Remove from Group'],
            onClick = function()
                Ungroup(id)
                Reopen(id)
            end,
        }
    end

    entries[#entries + 1] = { divider = true }
    if isGroup then
        entries[#entries + 1] = { text = L['Ungroup'], onClick = function() DeletePrompt(id, true) end }
        entries[#entries + 1] = { text = L['Delete Group and Contents'], onClick = function() DeletePrompt(id) end }
    else
        entries[#entries + 1] = { text = L['Delete'], onClick = function() DeletePrompt(id) end }
    end

    GUI:ShowContextMenu(entries)
end

Shared.ContextMenu = ContextMenu
Shared.MultiContextMenu = MultiContextMenu
Shared.NewAuraGroup = NewAuraGroup
Shared.NewGroup = NewGroup
Shared.NewIcon = NewIcon
Shared.NewProgressBar = NewProgressBar
Shared.NewResourceBar = NewResourceBar
Shared.NewText = NewText
Shared.Ungroup = Ungroup
