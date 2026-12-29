---@class NorskenAuras
local NRSKNUI = _G.NorskenAuras
---@class CDMModule
local CDM = NRSKNUI:GetModule('CDM')
local UNIT_NAME_PATTERN = NRSKNUI.UNIT_NAME_PATTERN
local LITERAL_PERCENT = NRSKNUI.LITERAL_PERCENT
local CASTER_PATTERN = NRSKNUI.CASTER_PATTERN
local Pixel = NRSKNUI.Pixel

local CreateFrame = CreateFrame
local gmatch = string.gmatch
local strfind = string.find
local strsub = string.sub
local tonumber = tonumber
local gsub = string.gsub
local ceil = math.ceil
local ipairs = ipairs

-- Plain --

-- Whether a %n or token reads plain names and which triggers have the token
-- A bare one reads every trigger, as it's the showing one's
---@param triggers CDMTrigger[]
---@param slot number?
---@param name string
---@return boolean plain, boolean some, boolean all
local function Reads(triggers, slot, name)
    local plain, some, all = true, false, true
    for i, trigger in ipairs(triggers) do
        if not slot or i == slot then
            local triggerType = CDM.TriggerTypes[trigger.Type]
            local has = triggerType.Tokens ~= nil and triggerType.Tokens[name] ~= nil
            plain = plain and triggerType.PlainNames == true
            some, all = some or has, all and has
        end
    end
    return plain, some, all
end

-- Token by token as ExpandText fills them, an unknown one keeps its first letter's meaning
---@param text string
---@param triggers CDMTrigger[]
---@return boolean
local function CanBeSecret(text, triggers)
    if strfind(text, CASTER_PATTERN) then return true end

    text = gsub(gsub(text, '%%%%', LITERAL_PERCENT), UNIT_NAME_PATTERN, '')
    for index, name in gmatch(text, '%%(%d*)%.?(%a+)') do
        local first = strsub(name, 1, 1)
        if CDM.COUNT_TOKENS[name] and CDM.GetCountTrigger(triggers) then return true end

        local plain, some, all = Reads(triggers, tonumber(index), name)
        if not plain and (some or first == 'n') then return true end
        -- Times, values and charges can be secret or are written by the engine
        if not all and (first == 'p' or first == 't' or first == 's') then return true end
    end
    return false
end

-- A %i, %N.i or raid marker, which ExpandText writes as an inline texture
---@param text string
---@return boolean
local function HasTexture(text)
    if strfind(text, '{rt%d}') then return true end

    return strfind(gsub(text, '%%%%', LITERAL_PERCENT), '%%%d*%.?i') ~= nil
end

-- Whether test holds for any text the display can show, a condition's texts included
---@param display CDMDisplay
---@param test fun(text: string, triggers: CDMTrigger[]): boolean
---@return boolean
local function AnyText(display, test)
    local triggers = display.Triggers
    for _, element in ipairs(display.SubRegions) do
        if element.type == 'text' and test(element.Text, triggers) then return true end
    end

    for _, condition in ipairs(display.Conditions) do
        for _, change in ipairs(condition.changes) do
            local property = change.property and CDM:SplitProperty(change.property)
            if property == 'text' and test(change.value, triggers) then return true end
        end
    end
    return false
end

---Whether a text display's words can never be secret, a condition's texts included
---@param display CDMDisplay
---@return boolean
function CDM:TextIsPlain(display)
    return not AnyText(display, CanBeSecret)
end

---Whether any of its texts holds an inline texture, which never follows a native Translation
---@param display CDMDisplay
---@return boolean
function CDM:ShowsInlineTextures(display)
    return AnyText(display, HasTexture)
end

-- Fit --

-- Float noise on a whole pixel mustn't round it up a pixel
local EDGE = 0.001

-- A text never drawn yet measures empty on its first frame shown
local REFIT_FRAMES = 2

---@param frame CDMIcon
local function ShownText(frame)
    local layer = frame.activeLayer or frame.layers[1]
    return layer and layer.texts[1]
end

-- Anchored to the shown text, as its size turns secret with the text and is never read back
---@param frame CDMIcon
local function FitText(frame)
    local text = ShownText(frame)
    if not text then return end
    if frame.fitText ~= text.fs then
        frame.fitText = text.fs
        local first, last = frame.fitProbes[1], frame.fitProbes[2]
        first:ClearAllPoints()
        first:SetPoint('TOPLEFT', text.fs, 'TOPLEFT')
        last:ClearAllPoints()
        last:SetPoint('BOTTOMRIGHT', text.fs, 'BOTTOMRIGHT')
    end
    CDM.MeasureBounds(frame)
    if frame.chainGroup then
        frame.chainGroup:Remeasure()
    end
end

-- Plain words measured in Lua, so the dynamic group it sits in can lay it out
---@param frame CDMIcon
local function FitWords(frame)
    local text = ShownText(frame)
    if not text then return end

    local mult = Pixel.GetMult()
    local element = text.element
    -- A fixed width text justifies inside its whole width
    local words = element.WidthMode == 'fixed' and element.FixedWidth or text.fs:GetStringWidth()
    local width = ceil(words / mult - EDGE) * mult
    local height = ceil(text.fs:GetStringHeight() / mult - EDGE) * mult
    if width == frame.wordsWidth and height == frame.wordsHeight then return end

    frame.wordsWidth, frame.wordsHeight = width, height
    frame:NCSetSize(width, height)
    local group = CDM.containers[frame.groupId]
    ---@cast group NorskenCore.DynamicGroup
    group:NotifyChildResized(frame.id, width, height)
end

-- The frames after a change, every frame while the game writes a duration text
---@param frame CDMIcon
local function Refit(frame)
    if frame.fitsText then
        FitText(frame)
    else
        FitWords(frame)
    end

    frame.refitFrames = frame.refitFrames - 1
    if frame.refitFrames > 0 then return end
    local text = ShownText(frame)
    if text and text.kind == 'duration' then
        frame.refitFrames = 1
        return
    end
    frame:SetScript('OnUpdate', nil)
end

---Fit a text display to its text again, after anything that can change the text's size
---@param frame CDMIcon
function CDM:RefitText(frame)
    if not (frame.fitsText or frame.fitsWords) then return end
    if frame.refitFrames == 0 then
        frame:SetScript('OnUpdate', Refit)
    end
    frame.refitFrames = REFIT_FRAMES
end

---A text display's frame follows its text, unless it sits in a Grid dynamic group
---Plain words in another dynamic group are measured in Lua, the rest fit by the engine
---On a nameplate the engine can't, so there the text pins where its frame hangs
---@param frame CDMIcon
---@param display CDMDisplay
function CDM:SetupTextFit(frame, display)
    local isText = display.type == 'text'
    frame.onNameplate = self:OnNameplate(display)
    local dynamic = self:IsDynamic(display.parent)
    local inChain = dynamic and self:WantsChain(display.parent)
    -- A Grid dynamic group reads its children's sizes, so a text there keeps the style's box
    local inGrid = dynamic and self:Get(display.parent).Layout.Grow == 'GRID'
    local fits = isText and (inChain or not dynamic and not frame.onNameplate)
    local words = isText and dynamic and not inChain and not inGrid and self:TextIsPlain(display)
    if fits and not frame.fitProbes then
        frame.fitProbes = {}
        for i = 1, 2 do
            local probe = CreateFrame('Frame', nil, frame)
            probe:SetSize(0.001, 0.001)
            frame.fitProbes[i] = probe
        end
    end
    -- Made the first time a text fits
    if frame.fitProbes then
        for _, probe in ipairs(frame.fitProbes) do
            probe:SetShown(fits)
        end
    end
    frame.fitsText, frame.fitText = fits, nil

    -- The restyle put the style's box back, the words keep theirs until they change
    frame.fitsWords = words
    if words and frame.wordsWidth then
        frame:NCSetSize(frame.wordsWidth, frame.wordsHeight)
    elseif not words then
        frame.wordsWidth, frame.wordsHeight = nil, nil
    end

    -- The refit shrinks the frame toward where it hangs and an animation draws it shrunk,
    -- so the text pins there too
    frame.fitPin = nil
    if inChain then
        frame.fitPin = 'TOPLEFT'
    elseif words then
        frame.fitPin = 'CENTER'
    elseif not dynamic then
        frame.fitPin = display.Position.AnchorFrom
    end
    frame.refitFrames = 0
    frame:SetScript('OnUpdate', nil)
    self:RefitText(frame)
end

-- Exports --

CDM.FitWords = FitWords
