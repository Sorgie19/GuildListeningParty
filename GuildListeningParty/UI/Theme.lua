-- Guild Listening Party: visual theme. Colours, fonts and texture paths used
-- by every window: dark charcoal panels, bronze borders, gold headings and a
-- teal accent for anything that is on air.

local _, ns = ...

local UI = {}
ns.UI = UI

local Theme = {}
UI.Theme = Theme

Theme.colors = {
    window = { 0.06, 0.06, 0.07 },
    panel = { 0.10, 0.10, 0.11 },
    panelRaised = { 0.15, 0.14, 0.14 },
    panelHover = { 0.21, 0.19, 0.17 },
    border = { 0.62, 0.47, 0.25 },
    borderDim = { 0.30, 0.25, 0.19 },
    gold = { 1.00, 0.82, 0.00 },
    text = { 0.93, 0.90, 0.84 },
    textDim = { 0.62, 0.59, 0.54 },
    accent = { 0.33, 0.80, 0.82 },
    accentDim = { 0.14, 0.36, 0.38 },
    green = { 0.35, 0.90, 0.45 },
    red = { 0.92, 0.36, 0.32 },
    locked = { 0.46, 0.44, 0.42 },
}

Theme.fonts = {
    title = "GameFontNormalLarge",
    header = "GameFontNormal",
    body = "GameFontHighlight",
    small = "GameFontHighlightSmall",
    dim = "GameFontDisableSmall",
}

local MEDIA = "Interface\\AddOns\\GuildListeningParty\\Media\\"

Theme.textures = {
    -- Original artwork shipped with the addon (see Media/README.md).
    icon = MEDIA .. "Icon.tga",
    -- Built-in client art, referenced by path and never redistributed.
    backdropFill = "Interface\\ChatFrame\\ChatFrameBackground",
    backdropEdge = "Interface\\Tooltips\\UI-Tooltip-Border",
    statusBar = "Interface\\TargetingFrame\\UI-StatusBar",
    check = "Interface\\Buttons\\UI-CheckBox-Check",
    minimapBorder = "Interface\\Minimap\\MiniMap-TrackingBorder",
    minimapHighlight = "Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight",
    minimapBackground = "Interface\\Minimap\\UI-Minimap-Background",
}

Theme.backdrop = {
    bgFile = Theme.textures.backdropFill,
    edgeFile = Theme.textures.backdropEdge,
    tile = true,
    tileSize = 16,
    edgeSize = 14,
    insets = { left = 3, right = 3, top = 3, bottom = 3 },
}

function Theme.Color(name)
    local color = Theme.colors[name] or Theme.colors.text
    return color[1], color[2], color[3]
end

--- Wraps text in a colour escape sequence.
function Theme.Colorize(text, name)
    local r, g, b = Theme.Color(name)
    return string.format("|cff%02x%02x%02x%s|r", r * 255, g * 255, b * 255, tostring(text))
end
