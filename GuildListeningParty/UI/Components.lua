-- Guild Listening Party: reusable UI building blocks.
--
-- Every widget is created in Lua from plain frames and textures; the only
-- Blizzard template used anywhere is BackdropTemplate. None of these frames
-- are protected, so they can be shown, hidden and moved during combat.

local _, ns = ...

local UI = ns.UI
local Theme = UI.Theme
local Util = ns.Util

UI.windows = {}

-------------------------------------------------------------------------------
-- Primitives
-------------------------------------------------------------------------------

--- Creates a font string. `font` is a key of Theme.fonts.
function UI.Label(parent, font, text, colorName)
    local label = parent:CreateFontString(nil, "OVERLAY", Theme.Template(font))
    Theme.ApplyFont(label, font)
    label:SetJustifyH("LEFT")
    label:SetJustifyV("MIDDLE")
    if colorName then
        label:SetTextColor(Theme.Color(colorName))
    end
    if text then
        label:SetText(text)
    end
    return label
end

--- A solid colour texture covering `parent`.
function UI.Fill(parent, layer, colorName, alpha)
    local texture = parent:CreateTexture(nil, layer or "BACKGROUND")
    local r, g, b = Theme.Color(colorName)
    texture:SetColorTexture(r, g, b, alpha or 1)
    texture:SetAllPoints(parent)
    return texture
end

--- A one pixel border made of four edge textures. Returns the edges with a
--- SetColor(colorName) helper.
function UI.Border(parent, colorName)
    local edges = {}
    local r, g, b = Theme.Color(colorName)
    for index = 1, 4 do
        local edge = parent:CreateTexture(nil, "BORDER")
        edge:SetColorTexture(r, g, b, 1)
        edges[index] = edge
    end
    edges[1]:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, 0)
    edges[1]:SetPoint("TOPRIGHT", parent, "TOPRIGHT", 0, 0)
    edges[1]:SetHeight(1)
    edges[2]:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", 0, 0)
    edges[2]:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", 0, 0)
    edges[2]:SetHeight(1)
    edges[3]:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, 0)
    edges[3]:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", 0, 0)
    edges[3]:SetWidth(1)
    edges[4]:SetPoint("TOPRIGHT", parent, "TOPRIGHT", 0, 0)
    edges[4]:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", 0, 0)
    edges[4]:SetWidth(1)
    function edges.SetColor(name)
        local red, green, blue = Theme.Color(name)
        for index = 1, 4 do
            edges[index]:SetColorTexture(red, green, blue, 1)
        end
    end
    return edges
end

--- A plain inset panel.
function UI.Box(parent, colorName, borderName)
    local box = CreateFrame("Frame", nil, parent)
    box.fill = UI.Fill(box, "BACKGROUND", colorName or "panel")
    box.border = UI.Border(box, borderName or "borderDim")
    return box
end

-- Small line drawings, `size` square, in the coordinates of a 16 x 16 box
-- (x right, y down): crisp at any scale, and no texture to ship.
local GLYPHS = {
    close = { { 4, 4, 12, 12 }, { 12, 4, 4, 12 } },
    minus = { { 4, 8, 12, 8 } },
    plus = { { 8, 3, 8, 13 }, { 3, 8, 13, 8 } },
    chevron = { { 4, 6, 8, 10 }, { 8, 10, 12, 6 } },
    right = { { 6, 4, 10, 8 }, { 10, 8, 6, 12 } },
    up = { { 4, 10, 8, 6 }, { 8, 6, 12, 10 } },
    down = { { 4, 6, 8, 10 }, { 8, 10, 12, 6 } },
    check = { { 3.5, 8.5, 6.5, 11.5 }, { 6.5, 11.5, 12.5, 4.5 } },
    play = { { 5, 3, 5, 13 }, { 5, 3, 13, 8 }, { 13, 8, 5, 13 } },
    skip = { { 3, 3, 3, 13 }, { 3, 3, 10, 8 }, { 10, 8, 3, 13 }, { 13, 3, 13, 13 } },
    back = { { 13, 3, 13, 13 }, { 13, 3, 6, 8 }, { 6, 8, 13, 13 }, { 3, 3, 3, 13 } },
    stop = { { 4, 4, 12, 4 }, { 12, 4, 12, 12 }, { 12, 12, 4, 12 }, { 4, 12, 4, 4 } },
    list = { { 2, 4, 14, 4 }, { 2, 8, 14, 8 }, { 2, 12, 10, 12 } },
    bars = { { 3, 9, 3, 13 }, { 6.5, 5, 6.5, 13 }, { 10, 8, 10, 13 }, { 13.5, 3, 13.5, 13 } },
    station = {
        { 8, 7, 8, 9 },
        { 5, 4, 3, 8 },
        { 3, 8, 5, 12 },
        { 11, 4, 13, 8 },
        { 13, 8, 11, 12 },
    },
    sliders = { { 2, 5, 14, 5 }, { 2, 11, 14, 11 }, { 10, 3, 10, 7 }, { 5, 9, 5, 13 } },
    -- A microphone: the player's own station.
    mic = {
        { 6, 2, 10, 2 },
        { 10, 2, 10, 8 },
        { 10, 8, 6, 8 },
        { 6, 8, 6, 2 },
        { 3.5, 7, 3.5, 9 },
        { 3.5, 9, 6, 11 },
        { 6, 11, 10, 11 },
        { 10, 11, 12.5, 9 },
        { 12.5, 9, 12.5, 7 },
        { 8, 11, 8, 14 },
        { 5, 14, 11, 14 },
    },
    external = {
        { 9, 3, 13, 3 },
        { 13, 3, 13, 7 },
        { 13, 3, 7, 9 },
        { 11, 9, 11, 13 },
        { 11, 13, 3, 13 },
        { 3, 13, 3, 5 },
        { 3, 5, 7, 5 },
    },
    expand = { { 9, 3, 13, 3 }, { 13, 3, 13, 7 }, { 13, 3, 9, 7 }, { 3, 9, 3, 13 }, { 3, 13, 7, 13 }, { 3, 13, 7, 9 } },
}

--- A glyph (a key of GLYPHS) drawn with lines, `size` square. Returns a
--- frame with SetColor(colorName) and SetGlyph(kind).
function UI.Glyph(parent, kind, size, colorName, thickness)
    local glyph = CreateFrame("Frame", nil, parent)
    size = size or 12
    glyph:SetSize(size, size)
    glyph.lines = {}
    glyph.colorName = colorName or "textDim"
    local scale = size / 16

    function glyph:SetColor(name)
        self.colorName = name
        local r, g, b = Theme.Color(name)
        for _, line in ipairs(self.lines) do
            line:SetColorTexture(r, g, b, 1)
        end
    end

    function glyph:SetGlyph(name)
        local segments = GLYPHS[name] or {}
        for index, segment in ipairs(segments) do
            local line = self.lines[index]
            if not line then
                line = self:CreateLine(nil, "ARTWORK")
                line:SetThickness(thickness or 1.5)
                self.lines[index] = line
            end
            line:SetStartPoint("TOPLEFT", self, segment[1] * scale, -segment[2] * scale)
            line:SetEndPoint("TOPLEFT", self, segment[3] * scale, -segment[4] * scale)
            line:Show()
        end
        for index = #segments + 1, #self.lines do
            self.lines[index]:Hide()
        end
        self.kind = name
        self:SetColor(self.colorName)
    end

    glyph:SetGlyph(kind)
    return glyph
end

--- Plays a short interface click.
function UI.ClickSound(on)
    ns.Compat.PlayKit(on == false and "IG_MAINMENU_OPTION_CHECKBOX_OFF" or "IG_MAINMENU_OPTION_CHECKBOX_ON")
end

local function resolve(value)
    if type(value) == "function" then
        return value()
    end
    return value
end

--- Shows the standard game tooltip for `owner`. `title` and `text` may be
--- strings or functions returning strings; `text` may also be a list.
function UI.ShowTooltip(owner, title, text)
    title = resolve(title)
    if not title or title == "" then
        return
    end
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:ClearLines()
    GameTooltip:AddLine(title, Theme.Color("heading"))
    text = resolve(text)
    local r, g, b = Theme.Color("textDim")
    if type(text) == "table" then
        for _, line in ipairs(text) do
            GameTooltip:AddLine(line, r, g, b, true)
        end
    elseif text and text ~= "" then
        GameTooltip:AddLine(text, r, g, b, true)
    end
    GameTooltip:Show()
end

function UI.HideTooltip()
    GameTooltip:Hide()
end

-------------------------------------------------------------------------------
-- Controls
-------------------------------------------------------------------------------

-- How each style of button looks: fill, border and text, at rest and under
-- the mouse. A fill or border of false is not drawn.
local BUTTON_STYLES = {
    secondary = {
        fill = "panel",
        hoverFill = "panelRaised",
        border = "border",
        hoverBorder = "borderHover",
        text = "text",
    },
    primary = {
        fill = "accent",
        hoverFill = "accent",
        border = "accent",
        hoverBorder = "text",
        text = "onAccent",
    },
    ghost = {
        fill = false,
        hoverFill = "panelRaised",
        border = false,
        hoverBorder = false,
        text = "textDim",
        hoverText = "text",
    },
    danger = {
        fill = false,
        hoverFill = "redDim",
        border = "redDim",
        hoverBorder = "red",
        text = "red",
    },
    -- A quiet bordered button: one of many, as on the rows of a list.
    outline = {
        fill = false,
        hoverFill = "panelRaised",
        border = "border",
        hoverBorder = "accent",
        text = "textDim",
        hoverText = "text",
    },
}

--- A flat, square push button. Supports a style (SetStyle: "secondary",
--- the default, "primary", "ghost", "danger" or "outline"), a highlighted state
--- (SetActive), a disabled state (SetUsable), a glyph instead of or before
--- the text (SetGlyph) and an optional tooltip (SetTip).
function UI.Button(parent, text, width, height, onClick)
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(width or 100, height or 22)
    button.fill = UI.Fill(button, "BACKGROUND", "panel")
    button.border = UI.Border(button, "border")
    button.label = UI.Label(button, "button", text)
    button.label:SetPoint("CENTER", button, "CENTER", 0, 0)
    button.label:SetJustifyH("CENTER")
    button.active = false
    button.style = "secondary"
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")

    local function paint(self, hovered)
        local style = BUTTON_STYLES[self.style] or BUTTON_STYLES.secondary
        hovered = hovered and self:IsEnabled()
        local fill = hovered and style.hoverFill or style.fill
        if not self:IsEnabled() and self.style == "primary" then
            fill = "panelRaised"
        end
        if fill then
            local r, g, b = Theme.Color(fill)
            self.fill:SetColorTexture(r, g, b, 1)
            self.fill:Show()
        else
            self.fill:Hide()
        end
        local border = hovered and style.hoverBorder or style.border
        if self.active then
            border = "accent"
        end
        for index = 1, 4 do
            self.border[index]:SetShown(border ~= false)
        end
        if border then
            self.border.SetColor(not self:IsEnabled() and "border" or border)
        end
        local textColor
        if not self:IsEnabled() then
            textColor = "locked"
        elseif self.active then
            textColor = "accent"
        else
            textColor = hovered and style.hoverText or style.text
        end
        self.label:SetTextColor(Theme.Color(textColor))
        if self.glyph then
            self.glyph:SetColor(textColor)
        end
    end
    button.Paint = paint

    function button:SetStyle(name)
        self.style = BUTTON_STYLES[name] and name or "secondary"
        paint(self, false)
        return self
    end

    --- Draws a glyph: alone and centred when the button has no text,
    --- otherwise before the text.
    function button:SetGlyph(kind, size)
        if not self.glyph then
            self.glyph = UI.Glyph(self, kind, size or 12)
        else
            self.glyph:SetGlyph(kind)
        end
        self.glyphAlone = nil
        self:LayoutGlyph()
        paint(self, false)
        return self
    end

    --- Places the glyph: centred alone, or before the text when there is
    --- some (again whenever the text comes or goes).
    function button:LayoutGlyph()
        local alone = (self.label:GetText() or "") == ""
        if not self.glyph or self.glyphAlone == alone then
            return
        end
        self.glyphAlone = alone
        self.glyph:ClearAllPoints()
        self.label:ClearAllPoints()
        if alone then
            self.glyph:SetPoint("CENTER", self, "CENTER", 0, 0)
            self.label:SetPoint("CENTER", self, "CENTER", 0, 0)
        else
            self.glyph:SetPoint("LEFT", self, "LEFT", 9, 0)
            self.label:SetPoint("LEFT", self.glyph, "RIGHT", 6, 0)
            self.label:SetPoint("RIGHT", self, "RIGHT", -8, 0)
        end
    end

    button:SetScript("OnEnter", function(self)
        paint(self, true)
        UI.ShowTooltip(self, self.tipTitle, self.tipText)
    end)
    button:SetScript("OnLeave", function(self)
        paint(self, false)
        UI.HideTooltip()
    end)
    button:SetScript("OnClick", function(self, mouseButton)
        if onClick then
            onClick(self, mouseButton)
        end
    end)

    function button:SetLabel(value)
        self.label:SetText(value)
        self:LayoutGlyph()
    end
    function button:SetActive(active)
        self.active = active and true or false
        paint(self, false)
    end
    function button:SetTip(title, body)
        self.tipTitle, self.tipText = title, body
    end
    function button:SetUsable(usable)
        self:SetEnabled(usable and true or false)
        paint(self, false)
    end
    paint(button, false)
    return button
end

--- A checkbox bound to a getter/setter pair. The checked state is drawn as
--- a tick mark, not only as a colour change.
function UI.Checkbox(parent, text, getter, setter)
    local check = CreateFrame("Button", nil, parent)
    check:SetSize(340, 20)
    check.box = UI.Box(check, "sidebar", "border")
    check.box:SetSize(14, 14)
    check.box:SetPoint("LEFT", check, "LEFT", 0, 0)
    check.tick = UI.Glyph(check.box, "check", 12, "onAccent", 2)
    check.tick:SetPoint("CENTER", check.box, "CENTER", 0, 0)
    check.label = UI.Label(check, "small", text)
    check.label:SetPoint("LEFT", check.box, "RIGHT", 8, 0)

    function check:Refresh()
        local value = getter() == true
        self.tick:SetShown(value)
        local r, g, b = Theme.Color(value and "accent" or "sidebar")
        self.box.fill:SetColorTexture(r, g, b, 1)
        self.box.border.SetColor(value and "accent" or "border")
        self.label:SetTextColor(Theme.Color(self:IsEnabled() and "text" or "locked"))
    end
    function check:SetTip(title, body)
        self.tipTitle, self.tipText = title, body
    end
    function check:SetUsable(usable)
        self:SetEnabled(usable and true or false)
        self:Refresh()
    end
    check:SetScript("OnClick", function(self)
        local value = getter() ~= true
        UI.ClickSound(value)
        setter(value)
        self:Refresh()
    end)
    check:SetScript("OnEnter", function(self)
        self.box.border.SetColor("accent")
        UI.ShowTooltip(self, self.tipTitle, self.tipText)
    end)
    check:SetScript("OnLeave", function(self)
        self.box.border.SetColor(getter() == true and "accent" or "border")
        UI.HideTooltip()
    end)
    check:Refresh()
    return check
end

--- A section heading with a thin line under it, `width` wide.
function UI.Section(parent, text, width)
    local header = UI.Label(parent, "header", text, "heading")
    header:SetWidth(width or 360)
    header.line = parent:CreateTexture(nil, "ARTWORK")
    local r, g, b = Theme.Color("borderDim")
    header.line:SetColorTexture(r, g, b, 1)
    header.line:SetHeight(1)
    header.line:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, -3)
    header.line:SetPoint("TOPRIGHT", header, "BOTTOMRIGHT", 0, -3)
    return header
end

--- A one-line text box with a dark background. `hint` is shown, dimmed,
--- while the box is empty and has no focus.
function UI.TextBox(parent, width, maxBytes, hint)
    local box = CreateFrame("EditBox", nil, parent)
    box:SetSize(width, 20)
    box:SetAutoFocus(false)
    box:SetFontObject(_G[Theme.Template("small")])
    Theme.ApplyFont(box, "small")
    box:SetTextColor(Theme.Color("text"))
    box:SetTextInsets(8, 8, 0, 0)
    box:SetMaxBytes(maxBytes or 255)
    box.fill = UI.Fill(box, "BACKGROUND", "sidebar")
    box.border = UI.Border(box, "border")
    box.hint = UI.Label(box, "small", hint or "", "textFaint")
    box.hint:SetPoint("LEFT", box, "LEFT", 9, 0)
    box.hint:SetPoint("RIGHT", box, "RIGHT", -8, 0)
    box.hint:SetWordWrap(false)

    local function showHint(self)
        self.hint:SetShown(not self:HasFocus() and (self:GetText() or "") == "")
    end
    box:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
    end)
    box:SetScript("OnEditFocusGained", function(self)
        self.border.SetColor("accent")
        showHint(self)
    end)
    box:SetScript("OnEditFocusLost", function(self)
        self.border.SetColor("border")
        showHint(self)
    end)
    box:SetScript("OnTextChanged", function(self)
        showHint(self)
        if self.onChange then
            self.onChange(self:GetText() or "")
        end
    end)
    showHint(box)
    return box
end

--- A scrollable area: returns the scroll frame, whose `content` child holds
--- what scrolls. The caller sets the content's height.
function UI.ScrollArea(parent)
    local scroll = CreateFrame("ScrollFrame", nil, parent)
    scroll:EnableMouseWheel(true)
    scroll.content = CreateFrame("Frame", nil, scroll)
    scroll.content:SetSize(10, 10)
    scroll:SetScrollChild(scroll.content)
    scroll:SetScript("OnMouseWheel", function(self, delta)
        local range = self:GetVerticalScrollRange() or 0
        local current = self:GetVerticalScroll() or 0
        self:SetVerticalScroll(Util.Clamp(current - delta * 40, 0, math.max(0, range)))
    end)
    scroll:SetScript("OnSizeChanged", function(self, width)
        if width and width > 0 then
            self.content:SetWidth(width)
        end
    end)
    return scroll
end

-------------------------------------------------------------------------------
-- Drop-down choices
-------------------------------------------------------------------------------

local MENU_ROW = 20
local MENU_ROWS = 12

--- The one menu that is open, and the invisible layer behind it that closes
--- it on a click anywhere else.
local function menuFrame()
    if UI.menu then
        return UI.menu
    end
    local catcher = CreateFrame("Button", nil, UIParent)
    catcher:SetAllPoints(UIParent)
    catcher:SetFrameStrata("FULLSCREEN_DIALOG")
    catcher:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    catcher:Hide()

    local menu = CreateFrame("Frame", "GuildListeningPartyMenu", UIParent)
    menu.fill = UI.Fill(menu, "BACKGROUND", "panel", 0.99)
    menu.border = UI.Border(menu, "border")
    menu:SetFrameStrata("FULLSCREEN_DIALOG")
    menu:SetFrameLevel(catcher:GetFrameLevel() + 10)
    menu:EnableMouse(true)
    menu:Hide()
    menu.catcher = catcher
    catcher:SetScript("OnClick", function()
        menu:Hide()
    end)
    menu:SetScript("OnHide", function()
        catcher:Hide()
        menu.owner = nil
    end)
    table.insert(UISpecialFrames, "GuildListeningPartyMenu")

    menu.list = UI.List(menu, MENU_ROW, function(list)
        local row = CreateFrame("Button", nil, list)
        row.fill = UI.Fill(row, "BACKGROUND", "panelHover", 0)
        row.label = UI.Label(row, "small", "")
        row.label:SetPoint("LEFT", row, "LEFT", 6, 0)
        row.label:SetPoint("RIGHT", row, "RIGHT", -4, 0)
        row.label:SetWordWrap(false)
        row:RegisterForClicks("LeftButtonUp")
        row:SetScript("OnEnter", function(self)
            local r, g, b = Theme.Color("panelHover")
            self.fill:SetColorTexture(r, g, b, 0.9)
        end)
        row:SetScript("OnLeave", function(self)
            local r, g, b = Theme.Color("panelHover")
            self.fill:SetColorTexture(r, g, b, 0)
        end)
        row:SetScript("OnClick", function(self)
            local owner = menu.owner
            if owner and self.item then
                UI.ClickSound(true)
                owner:Choose(self.item.value)
            end
        end)
        return row
    end, function(row, item)
        row.item = item
        row.label:SetText(item.text)
        local owner = menu.owner
        local chosen = owner and owner.getter() == item.value
        row.label:SetTextColor(Theme.Color(chosen and "accent" or "text"))
    end)
    menu.list:SetPoint("TOPLEFT", menu, "TOPLEFT", 4, -4)
    menu.list:SetPoint("BOTTOMRIGHT", menu, "BOTTOMRIGHT", -2, 4)
    UI.menu = menu
    return menu
end

--- A button that opens a list of choices ({ value = ..., text = ... }) and
--- shows the one chosen. `options` is that list, or a function returning it
--- (for choices that come and go, such as playlists).
function UI.Dropdown(parent, width, options, getter, setter)
    local dropdown
    dropdown = UI.Button(parent, "", width, 20, function()
        UI.ClickSound(true)
        if UI.menu and UI.menu:IsShown() and UI.menu.owner == dropdown then
            UI.menu:Hide()
        else
            dropdown:Open()
        end
    end)
    dropdown.getter, dropdown.setter = getter, setter
    dropdown.label:ClearAllPoints()
    dropdown.label:SetPoint("LEFT", dropdown, "LEFT", 8, 0)
    dropdown.label:SetPoint("RIGHT", dropdown, "RIGHT", -20, 0)
    dropdown.label:SetJustifyH("LEFT")
    dropdown.label:SetWordWrap(false)
    dropdown.arrow = UI.Glyph(dropdown, "chevron", 10, "textDim")
    dropdown.arrow:SetPoint("RIGHT", dropdown, "RIGHT", -7, 0)

    function dropdown:GetOptions()
        local list = type(options) == "function" and options() or options
        return list or {}
    end

    function dropdown:Refresh()
        local current = getter()
        local list = self:GetOptions()
        local text = list[1] and list[1].text or ""
        for _, option in ipairs(list) do
            if option.value == current then
                text = option.text
            end
        end
        self:SetLabel(text)
    end

    --- Picks a value, as a click in the menu does.
    function dropdown:Choose(value)
        if UI.menu and UI.menu.owner == self then
            UI.menu:Hide()
        end
        setter(value)
        self:Refresh()
    end

    --- Picks the choice after the current one (or before it, with -1).
    function dropdown:Step(direction)
        local list = self:GetOptions()
        if #list == 0 then
            return
        end
        local index = 1
        for position, option in ipairs(list) do
            if option.value == getter() then
                index = position
            end
        end
        index = (index - 1 + (direction or 1)) % #list + 1
        self:Choose(list[index].value)
    end

    function dropdown:Open()
        local menu = menuFrame()
        local list = self:GetOptions()
        menu.owner = self
        menu:ClearAllPoints()
        menu:SetPoint("TOPLEFT", self, "BOTTOMLEFT", 0, -2)
        menu:SetWidth(math.max(self:GetWidth() or width, width))
        menu:SetHeight(math.min(#list, MENU_ROWS) * MENU_ROW + 8)
        menu.list.fallbackHeight = math.min(#list, MENU_ROWS) * MENU_ROW
        menu.list.offset = 0
        menu.catcher:Show()
        menu:Show()
        menu.list:SetItems(list)
    end

    dropdown:Refresh()
    return dropdown
end

--- A label with a drop-down choice to its right, `width` wide in all.
function UI.LabeledDropdown(parent, text, options, getter, setter, width, dropWidth)
    local holder = CreateFrame("Frame", nil, parent)
    holder:SetSize(width or 340, 22)
    holder.label = UI.Label(holder, "small", text)
    holder.label:SetPoint("LEFT", holder, "LEFT", 0, 0)
    holder.button = UI.Dropdown(holder, dropWidth or 160, options, getter, setter)
    holder.button:SetPoint("RIGHT", holder, "RIGHT", 0, 0)
    function holder:Refresh()
        self.button:Refresh()
    end
    function holder:SetTip(title, body)
        self.button:SetTip(title, body)
    end
    function holder:Choose(value)
        self.button:Choose(value)
    end
    function holder:Step(direction)
        self.button:Step(direction)
    end
    return holder
end

--- A horizontal progress bar. SetProgress takes a 0..1 fraction.
function UI.Bar(parent, height)
    local bar = CreateFrame("Frame", nil, parent)
    bar:SetHeight(height or 8)
    bar.fill = UI.Fill(bar, "BACKGROUND", "track")
    bar.fraction = 0
    bar.progress = bar:CreateTexture(nil, "ARTWORK")
    bar.progress:SetColorTexture(1, 1, 1, 1)
    bar.progress:SetPoint("TOPLEFT", bar, "TOPLEFT", 0, 0)
    bar.progress:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 0, 0)
    bar.progress:SetVertexColor(Theme.Color("accent"))

    function bar:Layout()
        local width = self:GetWidth()
        if not width or width <= 0 then
            width = self.fallbackWidth or 100
        end
        self.progress:SetWidth(math.max(1, width * self.fraction))
        self.progress:SetShown(self.fraction > 0)
    end
    function bar:SetProgress(fraction, colorName)
        self.fraction = Util.Clamp(fraction or 0, 0, 1)
        if colorName then
            self.progress:SetVertexColor(Theme.Color(colorName))
        end
        self:Layout()
    end
    bar:SetScript("OnSizeChanged", function(self)
        self:Layout()
    end)
    return bar
end

--- A horizontal slider from `low` to `high` in whole steps: drag the thumb,
--- click the track, or turn the mouse wheel over it (`wheelStep` a notch).
--- `onChange(value)` runs only for the player's moves, not when the code
--- shows a value with `slider:ShowValue(value)`.
function UI.Slider(parent, width, low, high, onChange, wheelStep)
    local slider = CreateFrame("Slider", nil, parent)
    slider:SetSize(width, 16)
    slider:SetOrientation("HORIZONTAL")
    slider:SetMinMaxValues(low, high)
    slider:SetValueStep(1)
    slider:SetObeyStepOnDrag(true)
    slider:EnableMouseWheel(true)

    slider.track = slider:CreateTexture(nil, "BACKGROUND")
    slider.track:SetPoint("LEFT", slider, "LEFT", 0, 0)
    slider.track:SetPoint("RIGHT", slider, "RIGHT", 0, 0)
    slider.track:SetHeight(3)
    slider.track:SetColorTexture(Theme.Color("track"))
    slider.filled = slider:CreateTexture(nil, "ARTWORK")
    slider.filled:SetPoint("LEFT", slider, "LEFT", 0, 0)
    slider.filled:SetHeight(3)
    slider.filled:SetColorTexture(Theme.Color("accent"))
    slider.thumb = slider:CreateTexture(nil, "OVERLAY")
    slider.thumb:SetSize(3, 12)
    slider.thumb:SetColorTexture(Theme.Color("text"))
    slider:SetThumbTexture(slider.thumb)

    local function paint(self, value)
        local fraction = (value - low) / math.max(1, high - low)
        self.filled:SetWidth(math.max(1, width * fraction))
        self.filled:SetShown(fraction > 0)
    end
    slider:SetScript("OnValueChanged", function(self, value)
        value = math.floor(value + 0.5)
        paint(self, value)
        if not self.quiet and value ~= self.shown then
            self.shown = value
            onChange(value)
        end
    end)
    slider:SetScript("OnMouseWheel", function(self, delta)
        local value = Util.Clamp(math.floor((self:GetValue() or low) + 0.5) + delta * (wheelStep or 1), low, high)
        self:SetValue(value)
    end)
    slider:SetScript("OnEnter", function(self)
        if self.tipTitle then
            UI.ShowTooltip(self, self.tipTitle, self.tipText)
        end
    end)
    slider:SetScript("OnLeave", UI.HideTooltip)

    --- Shows `value` without calling onChange (the setting changed elsewhere).
    function slider:ShowValue(value)
        self.quiet = true
        self.shown = value
        self:SetValue(value)
        self.quiet = false
        paint(self, value)
    end
    function slider:SetTip(title, body)
        self.tipTitle, self.tipText = title, body
    end
    function slider:SetUsable(usable)
        self:SetEnabled(usable and true or false)
        self.thumb:SetColorTexture(Theme.Color(usable and "text" or "locked"))
    end
    return slider
end

--- A virtual scrolling list: only as many row frames exist as fit on
--- screen, however many items there are. `createRow(list)` builds a row and
--- `updateRow(row, item, index)` fills it.
function UI.List(parent, rowHeight, createRow, updateRow)
    local list = CreateFrame("Frame", nil, parent)
    list:SetClipsChildren(true)
    list:EnableMouseWheel(true)
    list.rows = {}
    list.items = {}
    list.offset = 0
    list.rowHeight = rowHeight

    list.track = list:CreateTexture(nil, "BACKGROUND")
    list.track:SetColorTexture(Theme.Color("borderDim"))
    list.track:SetPoint("TOPRIGHT", list, "TOPRIGHT", 0, 0)
    list.track:SetPoint("BOTTOMRIGHT", list, "BOTTOMRIGHT", 0, 0)
    list.track:SetWidth(3)
    list.thumb = list:CreateTexture(nil, "ARTWORK")
    list.thumb:SetColorTexture(Theme.Color("borderHover"))
    list.thumb:SetWidth(3)

    function list:VisibleCount()
        local height = self:GetHeight()
        if not height or height <= 0 then
            height = self.fallbackHeight or (rowHeight * 8)
        end
        -- The game reports a height a hair under what was asked for (39.99
        -- for two rows of 20): without the pixel of slack, a list made to
        -- fit its rows exactly shows one row fewer and a scroll bar.
        return math.max(1, math.floor((height + 1) / rowHeight)), height
    end

    function list:Refresh()
        local visible, height = self:VisibleCount()
        local total = #self.items
        local maxOffset = math.max(0, total - visible)
        self.offset = Util.Clamp(self.offset, 0, maxOffset)
        for index = 1, visible do
            local row = self.rows[index]
            if not row then
                row = createRow(self)
                row:SetHeight(rowHeight)
                row:SetPoint("TOPLEFT", self, "TOPLEFT", 0, -(index - 1) * rowHeight)
                row:SetPoint("RIGHT", self, "RIGHT", -8, 0)
                self.rows[index] = row
            end
            local item = self.items[index + self.offset]
            if item then
                updateRow(row, item, index + self.offset)
                row:Show()
            else
                row:Hide()
            end
        end
        for index = visible + 1, #self.rows do
            self.rows[index]:Hide()
        end

        local scrollable = total > visible
        self.track:SetShown(scrollable)
        self.thumb:SetShown(scrollable)
        if scrollable then
            local thumbHeight = math.max(12, height * visible / total)
            local travel = height - thumbHeight
            self.thumb:SetHeight(thumbHeight)
            self.thumb:ClearAllPoints()
            self.thumb:SetPoint("TOPRIGHT", self, "TOPRIGHT", 0, -travel * (self.offset / maxOffset))
        end
    end

    function list:SetItems(items)
        self.items = items or {}
        self:Refresh()
    end

    list:SetScript("OnMouseWheel", function(self, delta)
        self.offset = self.offset - delta * 3
        self:Refresh()
    end)
    list:SetScript("OnSizeChanged", function(self)
        self:Refresh()
    end)
    return list
end

-------------------------------------------------------------------------------
-- Windows
-------------------------------------------------------------------------------

--- Creates a movable window with a title bar, close button and a position
--- that is remembered.
---
--- options: title, width, height, point = { point, x, y }, strata,
---   escClose   close with the Escape key
function UI.Window(name, options)
    local window = CreateFrame("Frame", name, UIParent)
    window.layoutKey = name
    window.options = options
    window:SetSize(options.width, options.height)
    window:SetFrameStrata(options.strata or "MEDIUM")
    window:SetToplevel(true)
    window:SetClampedToScreen(true)
    window:SetMovable(true)
    window:EnableMouse(true)
    window:SetDontSavePosition(true)
    window.fill = UI.Fill(window, "BACKGROUND", "window", 0.98)
    window.border = UI.Border(window, "panelHover")

    local titleBar = CreateFrame("Frame", nil, window)
    titleBar:SetPoint("TOPLEFT", window, "TOPLEFT", 1, -1)
    titleBar:SetPoint("TOPRIGHT", window, "TOPRIGHT", -1, -1)
    titleBar:SetHeight(30)
    titleBar:EnableMouse(true)
    titleBar:RegisterForDrag("LeftButton")
    titleBar.line = titleBar:CreateTexture(nil, "BORDER")
    titleBar.line:SetColorTexture(Theme.Color("borderDim"))
    titleBar.line:SetHeight(1)
    titleBar.line:SetPoint("BOTTOMLEFT", titleBar, "BOTTOMLEFT", 0, 0)
    titleBar.line:SetPoint("BOTTOMRIGHT", titleBar, "BOTTOMRIGHT", 0, 0)
    window.titleBar = titleBar

    window.logo = titleBar:CreateTexture(nil, "ARTWORK")
    window.logo:SetTexture(Theme.textures.icon)
    window.logo:SetSize(16, 16)
    window.logo:SetPoint("LEFT", titleBar, "LEFT", 10, 0)

    window.title = UI.Label(titleBar, "title", options.title, "heading")
    window.title:SetPoint("LEFT", window.logo, "RIGHT", 8, 0)

    window.closeButton = UI.Button(titleBar, "", 22, 22, function()
        window:Hide()
    end)
    window.closeButton:SetStyle("ghost"):SetGlyph("close", 12)
    window.closeButton:SetPoint("RIGHT", titleBar, "RIGHT", -5, 0)
    window.closeButton:SetTip(ns.L.CLOSE)

    window.content = CreateFrame("Frame", nil, window)
    window.content:SetPoint("TOPLEFT", titleBar, "BOTTOMLEFT", 0, 0)
    window.content:SetPoint("BOTTOMRIGHT", window, "BOTTOMRIGHT", -1, 1)

    function window:SaveLayout()
        local point, _, relativePoint, x, y = self:GetPoint(1)
        if not point then
            return
        end
        ns.Database:SetWindowLayout(self.layoutKey, {
            point = point,
            relativePoint = relativePoint or point,
            x = x or 0,
            y = y or 0,
        })
    end

    --- Positions the window from its saved layout, or its default place.
    function window:ApplyLayout()
        local layout = ns.Database:GetWindowLayout(self.layoutKey)
        self:ClearAllPoints()
        if layout then
            self:SetPoint(layout.point, UIParent, layout.relativePoint or layout.point, layout.x, layout.y)
        else
            local default = options.point or { "CENTER", 0, 0 }
            self:SetPoint(default[1], UIParent, default[1], default[2], default[3])
        end
    end

    function window:Toggle()
        self:SetShown(not self:IsShown())
    end

    titleBar:SetScript("OnDragStart", function()
        window:StartMoving()
    end)
    titleBar:SetScript("OnDragStop", function()
        window:StopMovingOrSizing()
        window:SaveLayout()
    end)

    if options.escClose and name then
        table.insert(UISpecialFrames, name)
    end

    window:Hide()
    window:ApplyLayout()
    UI.windows[#UI.windows + 1] = window
    return window
end

--- A song's cover tile, `size` square: a flat colour picked from the song's
--- number (the same song always gets the same one), with sound bars drawn
--- on it. Grey with nothing on, dark red for fight music (SetTrack).
function UI.Cover(parent, size)
    local cover = CreateFrame("Frame", nil, parent)
    cover:SetSize(size, size)
    cover.fill = UI.Fill(cover, "BACKGROUND", "panelRaised")
    local glyphSize = math.floor(size * 0.4)
    cover.glyph = UI.Glyph(cover, "bars", glyphSize, "textFaint", math.max(1.5, size / 30))
    cover.glyph:SetPoint("BOTTOMLEFT", cover, "BOTTOMLEFT", math.floor(size * 0.12), math.floor(size * 0.12))
    -- A small tile (a row of a list) is the colour alone.
    cover.glyph:SetShown(size >= 24)

    -- "SOUNDCLOUD" in a corner for a SoundCloud track (large tiles only).
    cover.tag = CreateFrame("Frame", nil, cover)
    cover.tag.fill = UI.Fill(cover.tag, "BACKGROUND", "coverTag", 0.55)
    cover.tag.label = UI.Label(cover.tag, "eyebrow", ns.L.COVER_SOUNDCLOUD, "text")
    cover.tag.label:SetPoint("CENTER", cover.tag, "CENTER", 0, 0)
    cover.tag:SetSize(70, 14)
    cover.tag:SetPoint("TOPRIGHT", cover, "TOPRIGHT", -6, -6)
    cover.tag:Hide()

    --- Colours the tile for the song `trackId` (nil: nothing on); `remote`
    --- marks a SoundCloud track.
    function cover:SetTrack(trackId, fight, remote)
        local name = "panelRaised"
        local on = type(trackId) == "number" and trackId > 0
        if fight then
            name = "coverFight"
        elseif on then
            name = "cover" .. (math.floor(trackId) % Theme.COVERS + 1)
        end
        local r, g, b = Theme.Color(name)
        self.fill:SetColorTexture(r, g, b, 1)
        self.glyph:SetColor(fight and "fight" or (on and "text" or "textFaint"))
        self.tag:SetShown(remote == true and on and size >= 80)
        -- Where it plays from: a number from YOUTUBE_BASE up is a video.
        local youtube = on and trackId >= ns.Constants.YOUTUBE_BASE
        self.tag.label:SetText(youtube and ns.L.COVER_YOUTUBE or ns.L.COVER_SOUNDCLOUD)
        self.colorName = name
    end

    cover:SetTrack(nil)
    return cover
end

--- A page link in a window's sidebar: a glyph, a label and a count on the
--- right. The page showing has a raised fill, an accent bar on its left
--- edge and an accent glyph (SetActive). SetTip gives it a tooltip that
--- says what the page is for.
function UI.NavButton(parent, glyph, text, onClick)
    local button = CreateFrame("Button", nil, parent)
    button:SetHeight(28)
    button.fill = UI.Fill(button, "BACKGROUND", "panelRaised")
    button.bar = button:CreateTexture(nil, "ARTWORK")
    button.bar:SetColorTexture(Theme.Color("accent"))
    button.bar:SetWidth(2)
    button.bar:SetPoint("TOPLEFT", button, "TOPLEFT", 0, 0)
    button.bar:SetPoint("BOTTOMLEFT", button, "BOTTOMLEFT", 0, 0)
    button.icon = UI.Glyph(button, glyph, 13, "textFaint")
    button.icon:SetPoint("LEFT", button, "LEFT", 10, 0)
    button.badge = UI.Label(button, "small", "", "textFaint")
    button.badge:SetPoint("RIGHT", button, "RIGHT", -10, 0)
    button.badge:SetJustifyH("RIGHT")
    button.label = UI.Label(button, "strong", text)
    button.label:SetPoint("LEFT", button.icon, "RIGHT", 9, 0)
    button.label:SetPoint("RIGHT", button.badge, "LEFT", -4, 0)
    button.label:SetWordWrap(false)
    button.active = false
    button:RegisterForClicks("LeftButtonUp")

    local function paint(self, hovered)
        self.fill:SetShown(self.active or hovered)
        self.fill:SetAlpha(self.active and 1 or 0.6)
        self.bar:SetShown(self.active)
        self.icon:SetColor(self.active and "accent" or "textFaint")
        self.label:SetTextColor(Theme.Color((self.active or hovered) and "text" or "textDim"))
    end
    button:SetScript("OnEnter", function(self)
        paint(self, true)
        UI.ShowTooltip(self, self.tipTitle, self.tipText)
    end)
    button:SetScript("OnLeave", function(self)
        paint(self, false)
        UI.HideTooltip()
    end)
    button:SetScript("OnClick", function(self)
        UI.ClickSound(true)
        if onClick then
            onClick(self)
        end
    end)
    function button:SetTip(title, body)
        self.tipTitle, self.tipText = title, body
    end
    function button:SetActive(active)
        self.active = active and true or false
        paint(self, false)
    end
    function button:SetLabel(value)
        self.label:SetText(value)
    end
    --- The text at the right: a count, or a word in `colorName`.
    function button:SetBadge(value, colorName)
        self.badge:SetText(value or "")
        self.badge:SetTextColor(Theme.Color(colorName or "textFaint"))
    end
    paint(button, false)
    return button
end

--- Moves every window back to its default position.
function UI:ResetWindows()
    ns.Database:ResetWindowLayouts()
    for _, window in ipairs(self.windows) do
        window:ApplyLayout()
    end
    if self.minimapButton then
        ns.Settings:Set("minimapAngle", ns.Settings:GetDefault("minimapAngle"))
        self.minimapButton:UpdatePosition()
    end
end

-------------------------------------------------------------------------------
-- Confirmation dialog
-------------------------------------------------------------------------------

StaticPopupDialogs.GUILDLISTENINGPARTY_CONFIRM = {
    text = "%s",
    button1 = ns.L.YES,
    button2 = ns.L.NO,
    OnAccept = function(_, callback)
        if type(callback) == "function" then
            callback()
        end
    end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    preferredIndex = 3,
}

--- Asks the player to confirm before running `onAccept`.
function UI.Confirm(text, onAccept)
    StaticPopup_Show("GUILDLISTENINGPARTY_CONFIRM", text, nil, onAccept)
end

--- Coalesces refresh requests for a view: however many events arrive in a
--- burst, the view redraws once, and only while it is visible.
function UI.RefreshSoon(key, view)
    ns:GetModule("Scheduler"):Debounce("ui." .. key, 0.1, function()
        if view:IsVisible() then
            view:Refresh()
        end
    end)
end
