-- Guild Listening Party: visual theme. Colours, fonts and textures used by
-- every window: a dark, flat player with square corners, one teal accent for
-- what is on air or chosen, and the Inter typeface (shipped in Media/Fonts,
-- SIL Open Font License) with the game's own fonts as a fallback.

local _, ns = ...

local UI = {}
ns.UI = UI

local Theme = {}
UI.Theme = Theme

local function hex(value)
    return {
        tonumber(value:sub(1, 2), 16) / 255,
        tonumber(value:sub(3, 4), 16) / 255,
        tonumber(value:sub(5, 6), 16) / 255,
    }
end

Theme.colors = {
    -- Surfaces, darkest first.
    sidebar = hex("0F1015"),
    window = hex("121318"),
    panel = hex("171920"),
    panelRaised = hex("1C1E25"),
    panelHover = hex("23252D"),
    track = hex("262830"),
    -- Lines.
    borderDim = hex("1E2027"),
    border = hex("2A2D36"),
    borderHover = hex("3A3E4A"),
    -- Text.
    heading = hex("F2F3F5"),
    text = hex("F2F3F5"),
    textDim = hex("A3A8B4"),
    textFaint = hex("8A8F9C"),
    locked = hex("5B606C"),
    -- The accent: on air, chosen, the main action. Text on it is onAccent.
    accent = hex("2DD4BF"),
    accentDim = hex("17302F"),
    onAccent = hex("0B0C10"),
    -- Signals.
    warn = hex("FBBF24"),
    gold = hex("FBBF24"),
    green = hex("4ADE80"),
    red = hex("FCA5A5"),
    redDim = hex("4B2A2D"),
    fight = hex("FB923C"),
    -- Cover tiles: the game cannot show SoundCloud's artwork, so each song
    -- gets one of these flat, muted colours from its number. They are kept
    -- dark: the game's gamma lifts dark colours a good deal on screen.
    cover1 = hex("20243A"),
    cover2 = hex("182C2B"),
    cover3 = hex("2C2034"),
    cover4 = hex("182630"),
    cover5 = hex("35211C"),
    cover6 = hex("212A1E"),
    coverFight = hex("3A1814"),
    coverTag = hex("0B0C10"),
}

Theme.COVERS = 6

local MEDIA = "Interface\\AddOns\\GuildListeningParty\\Media\\"
local FONTS = MEDIA .. "Fonts\\"

Theme.faces = {
    regular = FONTS .. "Inter-Regular.ttf",
    medium = FONTS .. "Inter-Medium.ttf",
    semibold = FONTS .. "Inter-SemiBold.ttf",
    bold = FONTS .. "Inter-Bold.ttf",
}

--- Each text style: the game font it falls back to (and starts from), and
--- the Inter face and size it is drawn in when the game has the font. A
--- game that was not restarted since the font arrived only has the fallback.
--- Ordinary text is Medium, not Regular: light text on a dark ground looks
--- thinner than it is, and the game's scaling softens thin strokes.
Theme.fonts = {
    display = { template = "GameFontHighlightLarge", face = "bold", size = 17 },
    title = { template = "GameFontNormalLarge", face = "bold", size = 13 },
    header = { template = "GameFontNormal", face = "semibold", size = 12 },
    body = { template = "GameFontHighlight", face = "medium", size = 12 },
    strong = { template = "GameFontHighlight", face = "semibold", size = 12 },
    button = { template = "GameFontHighlightSmall", face = "semibold", size = 11 },
    small = { template = "GameFontHighlightSmall", face = "medium", size = 11 },
    dim = { template = "GameFontDisableSmall", face = "medium", size = 10 },
    eyebrow = { template = "GameFontDisableSmall", face = "bold", size = 8 },
}

Theme.textures = {
    -- Original artwork shipped with the addon (see Media/README.md).
    icon = MEDIA .. "Icon.tga",
    -- Built-in client art, referenced by path and never redistributed.
    minimapBorder = "Interface\\Minimap\\MiniMap-TrackingBorder",
    minimapHighlight = "Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight",
    minimapBackground = "Interface\\Minimap\\UI-Minimap-Background",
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

--- The game font template a text style starts from.
function Theme.Template(style)
    local font = Theme.fonts[style] or Theme.fonts.body
    return font.template
end

--- How many screen pixels one interface unit covers (1 when the game does
--- not say).
function Theme.PixelsPerUnit()
    local physical = GetPhysicalScreenSize and select(2, GetPhysicalScreenSize())
    local height = GetScreenHeight and GetScreenHeight()
    if type(physical) == "number" and physical > 0 and type(height) == "number" and height > 0 then
        return physical / height
    end
    return 1
end

--- A text height in interface units that is a whole number of screen
--- pixels: glyphs drawn at a fraction of a pixel come out soft.
function Theme.CrispSize(size)
    local perUnit = Theme.PixelsPerUnit()
    return math.max(1, math.floor(size * perUnit + 0.5)) / perUnit
end

--- Draws `target` (a font string or an edit box) in a text style: Inter
--- when the game has the font, otherwise the template it started from, which
--- is left as it was. Returns whether Inter is in use.
function Theme.ApplyFont(target, style)
    local font = Theme.fonts[style] or Theme.fonts.body
    local called, ok = pcall(target.SetFont, target, Theme.faces[font.face], Theme.CrispSize(font.size), "")
    if called and ok then
        target:SetShadowOffset(0, 0)
        return true
    end
    -- The font file is not there (yet): back to the game's own font.
    local fallback = _G[font.template]
    if fallback then
        target:SetFontObject(fallback)
    end
    return false
end

-- The game loads a font file the first time something uses it, and a label
-- given its text before the file has loaded can stay blank (the section
-- headings did). So every face is loaded now, as the addon loads, long
-- before a window is built.
do
    local preload = CreateFrame("Frame", nil, UIParent)
    preload:SetSize(1, 1)
    preload:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 0, 0)
    preload:SetAlpha(0)
    Theme.preloaded = {}
    for name, path in pairs(Theme.faces) do
        local text = preload:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        text:SetPoint("TOPLEFT", preload, "TOPLEFT", 0, 0)
        if pcall(text.SetFont, text, path, 12, "") then
            text:SetText(name)
        end
        Theme.preloaded[name] = text
    end
end
