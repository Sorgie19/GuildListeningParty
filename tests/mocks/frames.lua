-- Strict mock of the WoW widget API.
--
-- A mocked widget only answers to methods that the real widget type has on
-- the World of Warcraft: Forever client, according to the API manifest
-- generated from Blizzard's documentation (tests/fixtures/forever_api.lua).
-- Calling anything else raises an error, so a typo or an API from another
-- client flavour fails the test suite instead of failing in game.
--
-- A small set of methods has real behaviour (visibility, scripts, text,
-- values, sizes) because the UI smoke tests assert on it; every other known
-- method is accepted and ignored.

local Frames = {}

-- Script objects (documentation tables) that make up each widget type.
local OBJECT = { "SimpleFrameScriptObjectAPI", "SimpleObjectAPI" }
local SCRIPT_REGION = { "SimpleScriptRegionAPI", "SimpleScriptRegionResizingAPI", "SimpleAnimatableObjectAPI" }
local REGION = { "SimpleRegionAPI" }
local FRAME = { "SimpleFrameAPI" }

local function chain(...)
    local result = {}
    for i = 1, select("#", ...) do
        for _, name in ipairs((select(i, ...))) do
            result[#result + 1] = name
        end
    end
    return result
end

local TYPE_OBJECTS = {
    Frame = chain(OBJECT, SCRIPT_REGION, FRAME),
    Button = chain(OBJECT, SCRIPT_REGION, FRAME, { "SimpleButtonAPI" }),
    CheckButton = chain(OBJECT, SCRIPT_REGION, FRAME, { "SimpleButtonAPI", "SimpleCheckboxAPI" }),
    EditBox = chain(OBJECT, SCRIPT_REGION, FRAME, { "SimpleEditBoxAPI" }),
    Slider = chain(OBJECT, SCRIPT_REGION, FRAME, { "SimpleSliderAPI" }),
    StatusBar = chain(OBJECT, SCRIPT_REGION, FRAME, { "SimpleStatusBarAPI" }),
    ScrollFrame = chain(OBJECT, SCRIPT_REGION, FRAME, { "SimpleScrollFrameAPI" }),
    GameTooltip = chain(OBJECT, SCRIPT_REGION, FRAME, { "FrameAPITooltip" }),
    Minimap = chain(OBJECT, SCRIPT_REGION, FRAME),
    Texture = chain(OBJECT, SCRIPT_REGION, REGION, { "SimpleTextureBaseAPI", "SimpleTextureAPI" }),
    MaskTexture = chain(OBJECT, SCRIPT_REGION, REGION, { "SimpleTextureBaseAPI", "SimpleMaskTextureAPI" }),
    Line = chain(OBJECT, SCRIPT_REGION, REGION, { "SimpleTextureBaseAPI", "SimpleLineAPI" }),
    FontString = chain(OBJECT, SCRIPT_REGION, REGION, { "SimpleFontStringAPI" }),
    AnimationGroup = chain(OBJECT, { "SimpleAnimGroupAPI" }),
    Animation = chain(OBJECT, { "SimpleAnimAPI" }),
    Alpha = chain(OBJECT, { "SimpleAnimAPI", "SimpleAnimAlphaAPI" }),
    Translation = chain(OBJECT, { "SimpleAnimAPI", "SimpleAnimTranslationAPI" }),
    Scale = chain(OBJECT, { "SimpleAnimAPI", "SimpleAnimScaleAPI" }),
    Rotation = chain(OBJECT, { "SimpleAnimAPI", "SimpleAnimRotationAPI" }),
}

-- Methods that exist on the client but are not part of the generated
-- documentation. Each is used throughout Blizzard's own interface code.
local UNDOCUMENTED = {
    GameTooltip = { "SetOwner", "AddLine", "AddDoubleLine", "ClearLines", "NumLines" },
}

-- Methods added by Lua mixins of XML templates (not C widget methods).
local TEMPLATES = {
    BackdropTemplate = {
        "SetBackdrop",
        "SetBackdropColor",
        "SetBackdropBorderColor",
        "GetBackdrop",
        "ClearBackdrop",
        "ApplyBackdrop",
    },
}

local function noop() end

-------------------------------------------------------------------------------
-- Behaviour shared by all mocked widgets
-------------------------------------------------------------------------------

local impl = {}

local function runScript(self, name, ...)
    local script = self.__scripts[name]
    if script then
        script(self, ...)
    end
end

local function isVisible(self)
    if not self.__shown then
        return false
    end
    local parent = self.__parent
    if parent then
        return isVisible(parent)
    end
    return true
end

local function notifyVisibility(self, visible)
    runScript(self, visible and "OnShow" or "OnHide")
    for _, child in ipairs(self.__children) do
        if child.__shown then
            notifyVisibility(child, visible)
        end
    end
end

function impl:Show()
    if self.__shown then
        return
    end
    self.__shown = true
    if isVisible(self) then
        notifyVisibility(self, true)
    end
end

function impl:Hide()
    if not self.__shown then
        return
    end
    local wasVisible = isVisible(self)
    self.__shown = false
    if wasVisible then
        notifyVisibility(self, false)
    end
end

function impl:SetShown(shown)
    if shown then
        impl.Show(self)
    else
        impl.Hide(self)
    end
end

function impl:IsShown()
    return self.__shown
end

function impl:IsVisible()
    return isVisible(self)
end

function impl:SetScript(name, handler)
    assert(type(name) == "string", "script name must be a string")
    assert(handler == nil or type(handler) == "function", "script handler must be a function or nil")
    self.__scripts[name] = handler
end

function impl:GetScript(name)
    return self.__scripts[name]
end

function impl:HookScript(name, handler)
    local previous = self.__scripts[name]
    self.__scripts[name] = function(...)
        if previous then
            previous(...)
        end
        handler(...)
    end
end

function impl:RegisterEvent(event)
    local known = self.__factory.knownEvents
    if known and not known[event] then
        error("attempt to register unknown event " .. tostring(event), 2)
    end
    self.__events[event] = true
    self.__factory.eventFrames[self] = true
    return true
end

function impl:UnregisterEvent(event)
    self.__events[event] = nil
end

function impl:UnregisterAllEvents()
    self.__events = {}
end

function impl:IsEventRegistered(event)
    return self.__events[event] == true
end

function impl:SetPoint(point, ...)
    assert(type(point) == "string", "SetPoint requires a point name")
    self.__points[#self.__points + 1] = { point, ... }
end

function impl:ClearAllPoints()
    self.__points = {}
end

function impl:SetAllPoints()
    self.__points = { { "ALL" } }
end

function impl:GetNumPoints()
    return #self.__points
end

function impl:GetPoint(index)
    local point = self.__points[index or 1]
    if not point then
        return nil
    end
    local name, relativeTo, relativePoint, x, y = point[1], point[2], point[3], point[4], point[5]
    if type(relativeTo) ~= "table" then
        -- SetPoint("CENTER", x, y) form
        return name, self.__parent, name, tonumber(relativeTo) or 0, tonumber(relativePoint) or 0
    end
    return name, relativeTo, relativePoint or name, x or 0, y or 0
end

function impl:SetSize(width, height)
    self.__width, self.__height = width, height
    runScript(self, "OnSizeChanged", width, height)
end

function impl:SetWidth(width)
    self.__width = width
end

function impl:SetHeight(height)
    self.__height = height
end

function impl:GetWidth()
    return self.__width
end

function impl:GetHeight()
    return self.__height
end

function impl:GetSize()
    return self.__width, self.__height
end

function impl:GetLeft()
    return 100
end

function impl:GetBottom()
    return 100
end

function impl:GetRight()
    return 100 + self.__width
end

function impl:GetTop()
    return 100 + self.__height
end

function impl:GetCenter()
    return 100 + self.__width / 2, 100 + self.__height / 2
end

function impl:GetEffectiveScale()
    return 1
end

function impl:SetScale(scale)
    assert(type(scale) == "number" and scale > 0, "scale must be a positive number")
    self.__scale = scale
end

function impl:GetScale()
    return self.__scale
end

function impl:SetAlpha(alpha)
    assert(type(alpha) == "number", "alpha must be a number")
    self.__alpha = alpha
end

function impl:GetAlpha()
    return self.__alpha
end

function impl:SetText(text)
    self.__text = text == nil and "" or tostring(text)
    if self.__type == "EditBox" then
        runScript(self, "OnTextChanged", false)
    end
end

function impl:SetFormattedText(fmt, ...)
    self.__text = string.format(fmt, ...)
end

function impl:GetText()
    return self.__text
end

function impl:GetNumber()
    return tonumber(self.__text) or 0
end

function impl:GetStringWidth()
    return #(self.__text or "") * 6
end

impl.GetUnboundedStringWidth = impl.GetStringWidth
impl.GetTextWidth = impl.GetStringWidth

function impl:GetStringHeight()
    return 12
end

function impl:GetNumLines()
    return 1
end

function impl:SetMinMaxValues(low, high)
    assert(type(low) == "number" and type(high) == "number", "min/max must be numbers")
    self.__min, self.__max = low, high
end

function impl:GetMinMaxValues()
    return self.__min, self.__max
end

function impl:SetValue(value)
    assert(type(value) == "number", "value must be a number")
    if self.__min and value < self.__min then
        value = self.__min
    end
    if self.__max and value > self.__max then
        value = self.__max
    end
    local changed = self.__value ~= value
    self.__value = value
    if changed then
        runScript(self, "OnValueChanged", value, false)
    end
end

function impl:GetValue()
    return self.__value
end

function impl:SetChecked(checked)
    self.__checked = checked and true or false
end

function impl:GetChecked()
    return self.__checked
end

function impl:Enable()
    self.__enabled = true
end

function impl:Disable()
    self.__enabled = false
end

function impl:SetEnabled(enabled)
    self.__enabled = enabled and true or false
end

function impl:IsEnabled()
    return self.__enabled
end

function impl:Click(button)
    if self.__enabled and isVisible(self) then
        runScript(self, "OnClick", button or "LeftButton", false)
    end
end

function impl:GetParent()
    return self.__parent
end

function impl:SetParent(parent)
    self.__parent = parent
end

function impl:GetName()
    return self.__name
end

function impl:GetObjectType()
    return self.__type
end

function impl:IsObjectType(typeName)
    return self.__type == typeName
end

function impl:SetTexture(texture)
    self.__texture = texture
    return true
end

function impl:GetTexture()
    return self.__texture
end

--- Fonts: a file under Interface\AddOns loads when it is in the repository
--- (as the game finds a font after a restart); anything else fails, and so
--- does everything while the factory's fontsMissing is set (a game that
--- was not restarted since the font arrived). Returns success, as the
--- client does.
function impl:SetFont(path, height, flags)
    assert(type(path) == "string" and type(height) == "number" and height > 0, "SetFont needs a path and a height")
    local relative = path:match("^Interface\\AddOns\\(.+)$")
    local found = false
    if relative and not self.__factory.fontsMissing then
        local file = io.open((TEST_ROOT or ".") .. "/" .. relative:gsub("\\", "/"), "rb")
        if file then
            file:close()
            found = true
        end
    end
    if found then
        self.__font = { path = path, height = height, flags = flags }
    end
    return found
end

function impl:GetFont()
    local font = self.__font
    if font then
        return font.path, font.height, font.flags
    end
end

function impl:SetColorTexture(r, g, b)
    assert(type(r) == "number" and type(g) == "number" and type(b) == "number", "SetColorTexture needs r, g, b")
    self.__texture = "color"
end

function impl:IsMouseOver()
    return false
end

function impl:IsDragging()
    return false
end

function impl:SetFrameLevel(level)
    self.__level = level
end

function impl:GetFrameLevel()
    return self.__level or 1
end

function impl:SetFrameStrata(strata)
    assert(type(strata) == "string", "strata must be a string")
    self.__strata = strata
end

function impl:GetFrameStrata()
    return self.__strata or "MEDIUM"
end

function impl:EnableMouse(enabled)
    self.__mouse = enabled and true or false
end

function impl:IsMouseEnabled()
    return self.__mouse == true
end

function impl:HasFocus()
    return self.__focus == true
end

-- Keyboard focus of a text box, as the client tracks it: one box at a time.
function impl:SetFocus()
    local factory = self.__factory
    local previous = factory.focused
    if previous == self then
        return
    end
    if previous then
        previous:ClearFocus()
    end
    factory.focused = self
    self.__focus = true
    runScript(self, "OnEditFocusGained")
end

function impl:ClearFocus()
    if not self.__focus then
        return
    end
    self.__focus = false
    if self.__factory.focused == self then
        self.__factory.focused = nil
    end
    runScript(self, "OnEditFocusLost")
end

-- Animations ------------------------------------------------------------------

function impl:Play()
    self.__playing = true
    runScript(self, "OnPlay")
end

function impl:Stop()
    if self.__playing then
        self.__playing = false
        runScript(self, "OnStop")
    end
end

function impl:IsPlaying()
    return self.__playing == true
end

function impl:Finish()
    if self.__playing then
        self.__playing = false
        runScript(self, "OnFinished")
    end
end

-- Tooltip ---------------------------------------------------------------------

function impl:SetOwner(owner)
    self.__owner = owner
    self.__lines = {}
end

function impl:ClearLines()
    self.__lines = {}
end

function impl:AddLine(text)
    self.__lines = self.__lines or {}
    self.__lines[#self.__lines + 1] = tostring(text)
end

function impl:AddDoubleLine(left, right)
    self.__lines = self.__lines or {}
    self.__lines[#self.__lines + 1] = tostring(left) .. " " .. tostring(right)
end

function impl:NumLines()
    return #(self.__lines or {})
end

-------------------------------------------------------------------------------
-- Factory
-------------------------------------------------------------------------------

local function namesOf(manifestEntry)
    local set = {}
    for _, line in ipairs(manifestEntry or {}) do
        for name in line:gmatch("%S+") do
            set[name] = true
        end
    end
    return set
end

--- Creates a widget factory bound to an API manifest and a global table
--- (named frames are registered there, as the client does).
function Frames.new(manifest, globals)
    local factory = { eventFrames = setmetatable({}, { __mode = "k" }), created = 0, playing = {} }

    factory.knownEvents = namesOf(manifest.events)

    assert(manifest.widgets.SimpleFrameAPI, "API manifest is missing the widget documentation")
    local allowedByType = {}
    for typeName, objects in pairs(TYPE_OBJECTS) do
        local allowed = {}
        for _, objectName in ipairs(objects) do
            -- Script objects without any methods (for example the mask texture
            -- API) are absent from the manifest.
            local methods = manifest.widgets[objectName]
            for name in pairs(namesOf(methods)) do
                allowed[name] = true
            end
        end
        for _, name in ipairs(UNDOCUMENTED[typeName] or {}) do
            allowed[name] = true
        end
        allowedByType[typeName] = allowed
    end

    local metatables = {}
    local function metatableFor(typeName)
        if metatables[typeName] then
            return metatables[typeName]
        end
        local allowed = allowedByType[typeName]
        local mt = {}
        mt.__index = function(self, key)
            local template = rawget(self, "__template")
            if template and template[key] then
                return noop
            end
            if allowed[key] then
                return impl[key] or noop
            end
            if type(key) == "string" and key:match("^%u") then
                error(string.format("%s has no method '%s' on this client", typeName, key), 2)
            end
            return nil
        end
        metatables[typeName] = mt
        return mt
    end

    local function new(typeName, name, parent)
        if not TYPE_OBJECTS[typeName] then
            error("unsupported widget type in mock: " .. tostring(typeName), 3)
        end
        local widget = setmetatable({
            __type = typeName,
            __name = name,
            __parent = parent,
            __factory = factory,
            __children = {},
            __scripts = {},
            __events = {},
            __points = {},
            __shown = true,
            __enabled = true,
            __width = 0,
            __height = 0,
            __scale = 1,
            __alpha = 1,
            __text = typeName == "EditBox" and "" or nil,
            __value = 0,
        }, metatableFor(typeName))
        if parent then
            parent.__children[#parent.__children + 1] = widget
        end
        factory.created = factory.created + 1
        return widget
    end

    function factory.CreateFrame(typeName, name, parent, templates)
        assert(type(typeName) == "string", "CreateFrame: frame type required")
        local frame = new(typeName, name, parent)
        if templates then
            local methods = {}
            for template in tostring(templates):gmatch("[^,%s]+") do
                local list = TEMPLATES[template]
                if not list then
                    error("CreateFrame: template not available in mock: " .. template, 2)
                end
                for _, method in ipairs(list) do
                    methods[method] = true
                end
            end
            rawset(frame, "__template", methods)
        end
        if name then
            globals[name] = frame
        end
        return frame
    end

    function impl:CreateTexture(name)
        return new("Texture", name, self)
    end

    function impl:CreateMaskTexture(name)
        return new("MaskTexture", name, self)
    end

    function impl:CreateLine(name)
        return new("Line", name, self)
    end

    function impl:CreateFontString(name)
        return new("FontString", name, self)
    end

    function impl:CreateAnimationGroup(name)
        local group = new("AnimationGroup", name, self)
        group.__shown = false
        return group
    end

    function impl:CreateAnimation(animationType, name)
        animationType = animationType or "Animation"
        if not TYPE_OBJECTS[animationType] then
            error("unsupported animation type in mock: " .. tostring(animationType), 2)
        end
        return new(animationType, name, self)
    end

    --- Dispatches a game event to every frame registered for it.
    function factory.Fire(event, ...)
        local targets = {}
        for frame in pairs(factory.eventFrames) do
            if frame.__events[event] then
                targets[#targets + 1] = frame
            end
        end
        for _, frame in ipairs(targets) do
            runScript(frame, "OnEvent", event, ...)
        end
        return #targets
    end

    factory.new = new
    return factory
end

Frames.TYPE_OBJECTS = TYPE_OBJECTS

return Frames
