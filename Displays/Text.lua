---@class NorskenAuras
local NRSKNUI = _G.NorskenAuras
---@class CDMModule
local CDM = NRSKNUI:GetModule('CDM')
local LITERAL_PERCENT = NRSKNUI.LITERAL_PERCENT
local UNIT_NAME_PATTERN = NRSKNUI.UNIT_NAME_PATTERN

local AbbreviateLargeNumbers = AbbreviateLargeNumbers
local BreakUpLargeNumbers = BreakUpLargeNumbers
local AbbreviateNumbers = AbbreviateNumbers
local UnitPowerPercent = UnitPowerPercent
local CurveConstants = CurveConstants
local issecretvalue = issecretvalue
local setmetatable = setmetatable
local CreateFrame = CreateFrame
local format = string.format
local strfind = string.find
local gsub = string.gsub
local ipairs = ipairs
local unpack = unpack
local type = type

local CreateDurationTextBinding = C_DurationUtil.CreateDurationTextBinding
local GetSpellDisplayCount = C_Spell.GetSpellDisplayCount
local TruncateWhenZero = C_StringUtil.TruncateWhenZero
local GetSpellCastCount = C_Spell.GetSpellCastCount
local GetSpellCharges = C_Spell.GetSpellCharges

local BindingProperty = Enum.DurationTextBindingProperty

-- Number formats for value texts, each takes a secret (LocalizationDocumentation)
local ABBREVIATORS = {
    abbreviate = AbbreviateNumbers,
    large = AbbreviateLargeNumbers,
    breakup = BreakUpLargeNumbers
}

-- A text display's text, by its alignment
local TEXT_PINS = { LEFT = 'LEFT', RIGHT = 'RIGHT', CENTER = 'CENTER', AUTO = 'CENTER' }

-- What a text's color curve checks, each with what scales its threshold to the game's value
local TIME_SCALES = { remaining = 1 }

-- Value is the max, set per curve
local powerScales = { percent = 100 }

-- One SetFormattedText argument per token, refilled on every update
local args = {}

-- The shared Duration Text curve a %p or %t text follows, nil when it keeps its own color
---@param element NorskenCore.SubElement
---@return LuaColorCurveObject?
local function TimeCurve(element)
    return element.GlobalTimeColor and NRSKNUI:GetSharedDurationColorCurve() or nil
end

-- Show and paint --

---@param text CDMIconText
local function SyncCounter(text)
    text.counter:SetShown(text.fs:IsShown() and not CDM.IsPreviewingLayer(text.layer))
end

---@param text CDMIconText
---@param shown boolean
local function ShowText(text, shown)
    text.fs:SetShown(shown)
    if text.kind == 'count' then
        SyncCounter(text)
    end
end

---@param text CDMIconText
---@param color number[]
local function PaintText(text, color)
    text.color = color
    text.fs:SetTextColor(unpack(color))
    if text.kind == 'count' then
        text.counter:SetColors(color, text.fullColor)
    end
end

---@param text CDMIconText
local function ResetText(text)
    if text.binding then
        text.binding:SetToDefaults()
    end
    if text.counter then
        text.counter:Clear()
    end
    text.kind = 'static'
    text.fs:Hide()
end

-- Count --

-- Stand in for the tokens until the text's format is built
CDM.COUNT_TOKENS = { dotted = '\002', enemies = '\003' }

local DOTTED = CDM.COUNT_TOKENS.dotted

-- What a previewed count shows
local PREVIEW_DOTTED = 2
local PREVIEW_ENEMIES = 5

---@param text CDMIconText
local function WriteCount(text)
    local previewing = CDM.IsPreviewingLayer(text.layer)
    text.countPreviewed = previewing
    local total, dotted = PREVIEW_ENEMIES, PREVIEW_DOTTED ---@type number, number?
    if not previewing then
        total, dotted = text.counter:GetCount()
    end
    if total == 0 then
        text.fs:SetText('')
        CDM:RefitText(text.layer.owner)
        return
    end

    local count = 0
    if text.fullColor then
        local color = text.color
        args[1], args[2], args[3] = color[1] * 255, color[2] * 255, color[3] * 255
        if not previewing then
            args[1], args[2], args[3] = text.counter:GetColor()
        end
        count = 3
    end
    for _, token in ipairs(text.order) do
        count = count + 1
        args[count] = token == DOTTED and dotted or total
    end
    text.fs:SetFormattedText(text.format, unpack(args, 1, count))
    CDM:RefitText(text.layer.owner)
end

-- Hidden for good without a condition that shows it, so nothing gets built for it
---@param text CDMIconText
---@param display CDMDisplay
---@return boolean
local function CanShow(text, display)
    if text.element.Enabled then return true end

    for _, condition in ipairs(display.Conditions) do
        for _, change in ipairs(condition.changes) do
            local name, sub = CDM:SplitProperty(change.property or '')
            if name == 'visible' and sub then
                local element, ordinal = CDM.ConditionRegions.SubElement(display, sub)
                if element and element.type == 'text' and ordinal == text.ordinal then return true end
            end
        end
    end
    return false
end

---@param text CDMIconText
---@param raw string
---@param layer CDMLayer
local function ConfigureCount(text, raw, layer)
    if text.binding then
        text.binding:SetToDefaults()
    end
    local element, display = text.element, layer.owner.display
    ---@cast element -nil
    text.kind, text.source, text.layer = 'count', nil, layer
    text.canShow = CanShow(text, display)

    -- The game writes a time and stacks itself, so neither fits in here
    local order = {}
    raw = gsub(gsub(raw, '%%%d*%.?[pts]', ''), '%%', '%%%%')
    local pattern = gsub(gsub(raw, '[\002\003]', function(token)
        order[#order + 1] = token
        return token == DOTTED and '%.0f' or '%d'
    end), LITERAL_PERCENT, '%%%%')
    text.order = order
    text.fullColor = element.UseAllDottedColor and element.AllDottedColor or nil
    text.format = text.fullColor and '|cff%02x%02x%02x' .. pattern .. '|r' or pattern

    local counter = text.counter
    if not counter then
        counter = NRSKNUI:NewAuraCounter(text.fs:GetParent(), function() WriteCount(text) end)
        text.counter = counter
    end
    counter:SetColors(text.color, text.fullColor)
    SyncCounter(text)

    local trigger = display.Triggers[text.countFrom]
    local spellIDs = CDM:GetAuraSpellIDs(trigger)
    if spellIDs then
        counter:SetCount(spellIDs, trigger.OwnOnly, trigger.CountEnemies)
    else
        counter:Clear()
    end
    WriteCount(text)
end

-- Configure --

-- A fitting text display's text pins where its frame hangs, any other by its justify
---@param layer CDMLayer
---@param element NorskenCore.SubElement
---@return string?
local function TextPin(layer, element)
    if not layer.isText then return nil end

    return layer.owner.fitPin or TEXT_PINS[element.Justify]
end

-- Times and power values can be secret, so only a binding or SetFormattedText shows them

---@param layer CDMLayer
---@param index number
---@return CDMIconText
local function AcquireText(layer, index)
    local text = layer.texts[index]
    if not text then
        local host = CreateFrame('Frame', nil, layer.textHost)
        host:SetAllPoints()
        text = { fs = host:CreateFontString(nil, 'OVERLAY'), host = host, kind = 'static', format = '', tokens = 0, ordinal = index } --[[@as CDMIconText]]
        layer.texts[index] = text
    end

    return text
end

-- The game only reads a percent, so a Value threshold needs a plain max
---@param text CDMIconText
---@param display CDMDisplay
---@param index number the power trigger
---@param max any
local function PowerColorCurve(text, display, index, max)
    local plain = not issecretvalue(max)
    if plain then
        text.curveMax = max
    end

    powerScales.value = plain and max and max > 0 and max or nil
    text.valueCurve = CDM:TextColorCurve(display, index, powerScales, text.ordinal, text.element.Color)
end

-- The text being expanded, so TokenValue needs no new closure per call
local tokenLayer ---@type CDMLayer
local tokenText ---@type CDMIconText

-- A trigger type's own token, %standing on the layer's trigger or %2.standing on Trigger 2
---@param index number?
---@param name string
---@return string?
local function TokenValue(index, name)
    local owner = tokenLayer.owner
    local triggers = owner.display.Triggers
    local slot = index or tokenLayer.index
    if not index and CDM.COUNT_TOKENS[name] then
        -- The layer showing a count is seldom the one that counts
        slot = CDM.GetCountTrigger(triggers) or slot
    end
    local trigger = triggers[slot]
    local triggerType = trigger and CDM.TriggerTypes[trigger.Type]
    local read = triggerType and triggerType.Tokens and triggerType.Tokens[name]
    local countToken = triggerType and triggerType.Counts and CDM.COUNT_TOKENS[name]
    if not (read or countToken) then return nil end

    tokenText.tokenSources = tokenText.tokenSources or {}
    tokenText.tokenSources[slot] = true
    if countToken then
        -- A text counts for the first trigger it names
        tokenText.countFrom = tokenText.countFrom or slot
        return tokenText.countFrom == slot and countToken or ''
    end
    local source = owner.layers[slot]
    return source and read(source) or ''
end

---@param text CDMIconText
---@param element NorskenCore.SubElement
---@param spellName string
---@param layer CDMLayer
---@param triggers CDMTrigger[]
local function ConfigureText(text, element, spellName, layer, triggers)
    CDM:RefitText(layer.owner)
    text.element = element
    -- A spell trigger hides short countdowns through it
    text.fs:SetAlpha(1)
    text.usesName = strfind(element.Text, '%%n') ~= nil
    text.usesUnit = strfind(element.Text, UNIT_NAME_PATTERN) ~= nil
    text.abbreviate, text.valueCurve, text.percent, text.colorsByValue, text.curveMax = nil, nil, nil, nil, nil
    text.colorCurve, text.tokenSources, text.countFrom = nil, nil, nil

    local own = triggers[layer.index]
    tokenLayer, tokenText = layer, text
    local raw = NRSKNUI:ExpandText(element, spellName, own and CDM:GetTriggerTexture(own), triggers, CDM, layer.unitGUID,
        TokenValue)
    if text.countFrom then
        ConfigureCount(text, raw, layer)
        return
    end
    if text.counter then
        text.counter:Clear()
    end

    local hasDuration, hasCharges, source = NRSKNUI:ClassifyText(raw)
    if source == layer.index or not (hasDuration or hasCharges) then
        source = nil
    end
    text.source = source

    -- Whose conditions can color it
    local display = text.ordinal and layer.owner.display
    local reads = triggers[source or layer.index]
    local readsType = reads and CDM.TriggerTypes[reads.Type]

    -- An Each Rune %p is that rune's recharge
    -- Anywhere else a value trigger's %p is its value and %t its max
    local perPip = element.EachPip and reads and reads.Type == 'power' and reads.Mode ~= 'bar' and layer.isBar
    if readsType and readsType.Value and not perPip and (hasDuration or hasCharges) then
        if text.binding then
            text.binding:SetToDefaults()
        end

        local mode = element.NumberFormat
        -- One count for every token or one per token
        local auto = mode == 'auto' and readsType.Decimals
        local percent = mode == 'percent' and reads.Type == 'power'
        local order = {}
        local pattern = gsub(gsub(raw, '%%', '%%%%'), '%%%%%d*%.?([pts])', function(token)
            order[#order + 1] = token
            local decimals = mode == 'decimals' and element.Decimals or (type(auto) == 'table' and auto[token] or auto)
            if percent and token == 'p' then
                decimals = 0
            end
            if token == 's' or not decimals then
                return '%s'
            end

            -- SetFormattedText takes secrets in number specs too
            return format('%%.%df', decimals)
        end)
        text.format = gsub(pattern, LITERAL_PERCENT, '%%%%')
        text.order, text.kind = order, 'value'
        text.abbreviate, text.percent = ABBREVIATORS[mode], percent

        if display and reads.Type == 'power' then
            local index = source or layer.index
            text.colorsByValue = CDM:ConditionsUse(display, index, 'value') or nil
            PowerColorCurve(text, display, index, (source and layer.owner.layers[source] or layer).max)
        end
        return
    end

    -- Another trigger's aura time stays inside its own button and a missing trigger has none
    local sourceType = source and triggers[source] and CDM.TriggerTypes[triggers[source].Type]
    if source and not (sourceType and not sourceType.Secret) then
        if text.binding then
            text.binding:SetToDefaults()
        end
        text.kind, text.source = 'static', nil
        text.fs:SetText('')
        return
    end

    if hasDuration then
        text.binding = text.binding or CreateDurationTextBinding()
        local binding = text.binding
        -- The only way to drop a color curve an earlier style set
        binding:SetToDefaults()
        binding:SetFontString(text.fs)
        binding:SetTextFormat(NRSKNUI:DurationTextFormat(raw, element))
        binding:SetZeroDurationText('')
        binding:SetExpiredText('')
        local curve = TimeCurve(element)
        if display then
            curve = CDM:TextColorCurve(display, source or layer.index, TIME_SCALES, text.ordinal, element.Color, curve)
        end
        if curve then
            binding:SetTextColorCurve(curve, BindingProperty.RemainingDuration)
        end
        text.colorCurve = curve
        binding:SetEnabled(true)
        text.kind = 'duration'
        return
    end

    if text.binding then
        text.binding:SetToDefaults()
    end

    text.hideZero = element.HideZero
    if hasCharges then
        -- Every other % is escaped, so only the %s tokens take the count
        local pattern, tokens = gsub(gsub(raw, '%%', '%%%%'), '%%%%%d*%.?s', '%%s')
        text.format, text.tokens, text.kind = gsub(pattern, LITERAL_PERCENT, '%%%%'), tokens, 'charges'
    else
        text.kind = 'static'
        text.fs:SetText((gsub(raw, LITERAL_PERCENT, '%%')))
    end
end

-- Update --

---@param from CDMLayer
---@param token string?
---@param abbreviate (fun(value: number): string)? the number format, which takes a secret
---@param percent boolean? %p as a share of the max, 0 to 100
---@return any
local function ValueOf(from, token, abbreviate, percent)
    local value
    if token == 'p' and percent then
        local powerType = from.powerType
        -- A real power's percent can be secret, so the game scales that one
        if CDM.PLAIN_POWER[powerType] then
            return CDM.PlainPowerPercent(from)
        end
        return UnitPowerPercent('player', powerType --[[@as Enum.PowerType]], false, CurveConstants.ScaleTo100)
    elseif token == 'p' then
        value = from.value or 0
    elseif token == 't' then
        value = from.max or 0
    else
        return token and '' or nil
    end

    if abbreviate then
        return abbreviate(value)
    end

    return value
end

---@param text CDMIconText
---@param from CDMLayer the layer whose trigger the text reads
local function UpdateText(text, from)
    if text.kind == 'duration' then
        if from.duration then
            text.binding:SetDuration(from.duration)
        end
    elseif text.kind == 'charges' then
        local hideZero = text.hideZero
        local charges = from.count
        local spellID = from.spellID
        if charges and hideZero then
            charges = TruncateWhenZero(charges)
        end
        if not charges and spellID then
            if from.state.hasCharges and hideZero then
                -- The display count is a string, so a zero only blanks from the secret number behind it
                charges = TruncateWhenZero(GetSpellCharges(spellID).currentCharges)
            elseif from.state.hasCharges then
                charges = GetSpellDisplayCount(spellID)
            else
                -- Stacks without charges like Soul Fragments count as casts, where zero reads blank
                charges = TruncateWhenZero(GetSpellCastCount(spellID))
            end
        end

        if charges then
            for i = 1, text.tokens do
                args[i] = charges
            end
            text.fs:SetFormattedText(text.format, unpack(args, 1, text.tokens))
        else
            text.fs:SetText('')
        end
    elseif text.kind == 'value' then
        local order, abbreviate, percent = text.order, text.abbreviate, text.percent
        for i = 1, #order do
            args[i] = ValueOf(from, order[i], abbreviate, percent)
        end
        text.fs:SetFormattedText(text.format, unpack(args, 1, #order))

        -- A Value condition's share moves with the max (talents), a secret max keeps the last one
        local max = from.max
        if text.colorsByValue and not issecretvalue(max) and max ~= text.curveMax then
            PowerColorCurve(text, CDM:Get(from.owner.id), from.index, max)
        end

        -- The curve takes the percent even when it's secret and gives back a usable color
        if text.valueCurve and CDM.PLAIN_POWER[from.powerType] then
            text.fs:SetTextColor(text.valueCurve:Evaluate((from.value or 0) / (from.max or 1)):GetRGBA())
        elseif text.valueCurve and from.powerType then
            local color = UnitPowerPercent('player', from.powerType --[[@as Enum.PowerType]], false, text.valueCurve) --[[@as colorRGBA]]
            text.fs:SetTextColor(color:GetRGBA())
        end
    elseif text.kind == 'count' then
        SyncCounter(text)
        -- Built before it shows, as that has to wait for combat to end
        local previewing = CDM.IsPreviewingLayer(text.layer)
        if text.canShow and text.layer.owner.shown and not previewing then
            text.counter:Prepare()
        end
        -- The counter writes the live one
        if previewing ~= text.countPreviewed then
            WriteCount(text)
        end
    end
end

---Feed a layer's texts their trigger's latest timing, charges and values
---@param layer CDMLayer
function CDM:UpdateTexts(layer)
    local owner = layer.owner
    local layers = owner.layers
    for i = 1, layer.textCount do
        local text = layer.texts[i]
        UpdateText(text, text.source and layers[text.source] or layer)
    end
    self:RefitText(owner)

    local refs = layer.auraRefs
    if refs and refs.sourced then
        for i = 1, refs.sourcedCount do
            local text = refs.sourced[i]
            UpdateText(text, layers[text.source])
        end
    end

    if layer.gatedTexts then
        self:UpdateStatCopies(layer)
    end
end

-- Copies --

---A copy of a layer's text on another parent, read with another name
---@param layer CDMLayer
---@param ordinal number which of the layer's texts
---@param copy CDMIconText? the copy made last time
---@param parent Frame
---@param name string? what its %n reads, the layer's trigger name when nil
---@param triggers CDMTrigger[]? what its %N tokens read, the display's triggers when nil
---@return CDMIconText?
function CDM:StyleTextCopy(layer, ordinal, copy, parent, name, triggers)
    local own = layer.texts[ordinal]
    local element = own and own.element
    if not element then
        return copy
    end

    copy = copy or { kind = 'static', format = '', tokens = 0, ordinal = ordinal } --[[@as CDMIconText]]
    if not copy.fs then
        copy.fs = parent:CreateFontString(nil, 'OVERLAY')
    end

    local fs = copy.fs
    fs:SetFontStyle(element, element.FontSize, nil, nil, true)
    NRSKNUI:PlaceText(fs, element, layer.isBar and layer.Bar or layer, TextPin(layer, element))
    PaintText(copy, element.Color)
    ShowText(copy, element.Enabled)

    triggers = triggers or layer.owner.display.Triggers
    ConfigureText(copy, element, name or self:GetTriggerName(triggers[layer.index]) or '', layer, triggers)
    -- It reads what it's handed, never another trigger
    copy.source = nil
    return copy
end

---Feed a text copy its values, as UpdateTexts feeds a layer's own texts
---@param copy CDMIconText
---@param from table anything with the fields a text reads (value, max, duration)
function CDM:UpdateTextCopy(copy, from)
    UpdateText(copy, from)
end

-- Bound texts --

---@param texts table<number, CDMIconText> by text ordinal
---@return table<number, FontString>
local function ShownStrings(texts)
    local strings = {}
    for ordinal, text in pairs(texts) do
        if text.fs:IsShown() then
            strings[ordinal] = text.fs
        end
    end
    return strings
end

---Cut a layer's bound texts short, after they're placed or a condition shows or hides one
---@param layer CDMLayer
---@param ownOnly boolean? leaves the pip and stat gate copies, still placed for the last style
function CDM:BindLayerTexts(layer, ownOnly)
    if not layer.hasBoundTexts then return end

    local subRegions, parent = layer.subRegions, layer.isBar and layer.Bar or layer
    local own = ShownStrings(layer.texts)
    NRSKNUI:BindTexts(subRegions, parent, own)
    if ownOnly then return end

    for i = 1, layer.pipCount do
        local pip = layer.pips[i]
        NRSKNUI:BindTexts(subRegions, pip, ShownStrings(pip.texts))
    end
    if layer.gatedTexts then
        for _, gate in ipairs(layer.statGates) do
            NRSKNUI:BindTexts(subRegions, parent, ShownStrings(gate.texts), own)
        end
    end
end

-- Live text --

---What a layer's %n and %unitName texts write, set live instead of at styling
---@param layer CDMLayer
---@param name string
---@param unitGUID string?
function CDM:SetLayerName(layer, name, unitGUID)
    local nameChanged, unitChanged = layer.shownName ~= name, layer.unitGUID ~= unitGUID
    if not (nameChanged or unitChanged) then return end

    layer.shownName, layer.unitGUID = name, unitGUID
    for i = 1, layer.textCount do
        local text = layer.texts[i]
        if (nameChanged and text.usesName) or (unitChanged and text.usesUnit) then
            ConfigureText(text, text.element, name, layer, layer.owner.display.Triggers)
        end
    end
end

---Rewrite the display's texts that hold one of this layer's named tokens
---@param layer CDMLayer
function CDM:RefreshLayerTokens(layer)
    local owner = layer.owner
    local triggers = owner.display.Triggers
    for i = 1, owner.layerCount do
        local other = owner.layers[i]
        for j = 1, other.textCount do
            local text = other.texts[j]
            local sources = text.tokenSources
            if sources and sources[layer.index] then
                local trigger = triggers[other.index]
                local name = other.shownName or (trigger and self:GetTriggerName(trigger)) or ''
                ConfigureText(text, text.element, name, other, triggers)
                UpdateText(text, text.source and owner.layers[text.source] or other)
            end
        end
    end
end

---A condition's Display Text on one of a layer's texts, read like the element's own
---@param layer CDMLayer
---@param text CDMIconText
---@param element NorskenCore.SubElement
---@param value string
function CDM:SetDisplayText(layer, text, element, value)
    local triggers = layer.owner.display.Triggers
    local trigger = triggers[layer.index]
    local name = layer.shownName or (trigger and self:GetTriggerName(trigger)) or ''
    ConfigureText(text, setmetatable({ Text = value }, { __index = element }), name, layer, triggers)
    if text.source then
        layer.sourced = true
    end
    UpdateText(text, text.source and layer.owner.layers[text.source] or layer)
end

-- Exports --

-- What the layer, aura button and bar pip files build their texts with
CDM.Text = {
    Acquire = AcquireText,
    Configure = ConfigureText,
    Paint = PaintText,
    Pin = TextPin,
    Reset = ResetText,
    Show = ShowText,
    TIME_SCALES = TIME_SCALES,
    TimeCurve = TimeCurve,
}
