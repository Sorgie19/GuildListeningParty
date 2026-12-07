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
    local label = parent:CreateFontString(nil, "OVERLAY", Theme.fonts[font] or Theme.fonts.body)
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
    GameTooltip:AddLine(title, 1, 0.82, 0)
    text = resolve(text)
    if type(text) == "table" then
        for _, line in ipairs(text) do
            GameTooltip:AddLine(line, 0.93, 0.90, 0.84, true)
        end
    elseif text and text ~= "" then
        GameTooltip:AddLine(text, 0.93, 0.90, 0.84, true)
    end
    GameTooltip:Show()
end

function UI.HideTooltip()
    GameTooltip:Hide()
end

-------------------------------------------------------------------------------
-- Controls
-------------------------------------------------------------------------------

--- A flat push button. Supports a highlighted state (SetActive), a disabled
--- state (SetUsable) and an optional tooltip (SetTip).
function UI.Button(parent, text, width, height, onClick)
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(width or 100, height or 22)
    button.fill = UI.Fill(button, "BACKGROUND", "panelRaised")
    button.border = UI.Border(button, "borderDim")
    button.label = UI.Label(button, "small", text)
    button.label:SetPoint("CENTER", button, "CENTER", 0, 0)
    button.label:SetJustifyH("CENTER")
    button.active = false
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")

    local function paint(self, hovered)
        local name = hovered and self:IsEnabled() and "panelHover" or "panelRaised"
        local r, g, b = Theme.Color(name)
        self.fill:SetColorTexture(r, g, b, 1)
        self.border.SetColor(self.active and "accent" or (hovered and "border" or "borderDim"))
        if not self:IsEnabled() then
            self.label:SetTextColor(Theme.Color("locked"))
        elseif self.active then
            self.label:SetTextColor(Theme.Color("gold"))
        else
            self.label:SetTextColor(Theme.Color("text"))
        end
    end
    button.Paint = paint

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
    check.box = UI.Box(check, "panel", "border")
    check.box:SetSize(14, 14)
    check.box:SetPoint("LEFT", check, "LEFT", 0, 0)
    check.tick = check.box:CreateTexture(nil, "OVERLAY")
    check.tick:SetTexture(Theme.textures.check)
    check.tick:SetPoint("CENTER", check.box, "CENTER", 0, 0)
    check.tick:SetSize(18, 18)
    check.label = UI.Label(check, "small", text)
    check.label:SetPoint("LEFT", check.box, "RIGHT", 8, 0)

    function check:Refresh()
        local value = getter() == true
        self.tick:SetShown(value)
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
        self.box.border.SetColor("border")
        UI.HideTooltip()
    end)
    check:Refresh()
    return check
end

--- A labelled button that cycles through a fixed list of options
--- ({ value = ..., text = ... }). Left click advances, right click goes back.
function UI.Cycle(parent, text, options, getter, setter, width, buttonWidth)
    local holder = CreateFrame("Frame", nil, parent)
    holder:SetSize(width or 340, 22)
    holder.label = UI.Label(holder, "small", text)
    holder.label:SetPoint("LEFT", holder, "LEFT", 0, 0)

    local function indexOf(value)
        for index, option in ipairs(options) do
            if option.value == value then
                return index
            end
        end
        return 1
    end

    holder.button = UI.Button(holder, "", buttonWidth or 160, 20, function(_, mouseButton)
        local index = indexOf(getter())
        if mouseButton == "RightButton" then
            index = index - 1
            if index < 1 then
                index = #options
            end
        else
            index = index % #options + 1
        end
        UI.ClickSound(true)
        setter(options[index].value)
        holder:Refresh()
    end)
    holder.button:SetPoint("RIGHT", holder, "RIGHT", 0, 0)

    function holder:Refresh()
        self.button:SetLabel(options[indexOf(getter())].text)
    end
    function holder:SetTip(title, body)
        self.button:SetTip(title, body)
    end
    holder:Refresh()
    return holder
end

--- A horizontal progress bar. SetProgress takes a 0..1 fraction.
function UI.Bar(parent, height)
    local bar = CreateFrame("Frame", nil, parent)
    bar:SetHeight(height or 8)
    bar.fill = UI.Fill(bar, "BACKGROUND", "window")
    bar.fraction = 0
    bar.progress = bar:CreateTexture(nil, "ARTWORK")
    bar.progress:SetTexture(Theme.textures.statusBar)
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
    list.track:SetColorTexture(Theme.colors.panel[1], Theme.colors.panel[2], Theme.colors.panel[3], 1)
    list.track:SetPoint("TOPRIGHT", list, "TOPRIGHT", 0, 0)
    list.track:SetPoint("BOTTOMRIGHT", list, "BOTTOMRIGHT", 0, 0)
    list.track:SetWidth(4)
    list.thumb = list:CreateTexture(nil, "ARTWORK")
    list.thumb:SetColorTexture(Theme.colors.border[1], Theme.colors.border[2], Theme.colors.border[3], 1)
    list.thumb:SetWidth(4)

    function list:VisibleCount()
        local height = self:GetHeight()
        if not height or height <= 0 then
            height = self.fallbackHeight or (rowHeight * 8)
        end
        return math.max(1, math.floor(height / rowHeight)), height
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
    local window = CreateFrame("Frame", name, UIParent, "BackdropTemplate")
    window.layoutKey = name
    window.options = options
    window:SetSize(options.width, options.height)
    window:SetBackdrop(Theme.backdrop)
    window:SetFrameStrata(options.strata or "MEDIUM")
    window:SetToplevel(true)
    window:SetClampedToScreen(true)
    window:SetMovable(true)
    window:EnableMouse(true)
    window:SetDontSavePosition(true)
    local r, g, b = Theme.Color("window")
    window:SetBackdropColor(r, g, b, 0.96)
    window:SetBackdropBorderColor(Theme.Color("border"))

    local titleBar = CreateFrame("Frame", nil, window)
    titleBar:SetPoint("TOPLEFT", window, "TOPLEFT", 4, -4)
    titleBar:SetPoint("TOPRIGHT", window, "TOPRIGHT", -4, -4)
    titleBar:SetHeight(22)
    titleBar:EnableMouse(true)
    titleBar:RegisterForDrag("LeftButton")
    titleBar.fill = UI.Fill(titleBar, "BACKGROUND", "panelRaised", 0.9)
    window.titleBar = titleBar

    window.title = UI.Label(titleBar, "header", options.title, "gold")
    window.title:SetPoint("LEFT", titleBar, "LEFT", 8, 0)

    window.closeButton = UI.Button(titleBar, "x", 18, 18, function()
        window:Hide()
    end)
    window.closeButton:SetPoint("RIGHT", titleBar, "RIGHT", -2, 0)
    window.closeButton:SetTip(ns.L.CLOSE)

    window.content = CreateFrame("Frame", nil, window)
    window.content:SetPoint("TOPLEFT", titleBar, "BOTTOMLEFT", 2, -4)
    window.content:SetPoint("BOTTOMRIGHT", window, "BOTTOMRIGHT", -6, 6)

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
