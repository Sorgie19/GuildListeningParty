-- Guild Listening Party: the main window.
--
-- Four pages:
--   Now Playing  what is on air, the listener's controls, the DJ booth and
--                what comes next (UI/NowPlaying.lua)
--   Music        every song: the library, playlists, the player's own
--                SoundCloud, and a box to paste a link (UI/Music.lua)
--   Stations     every station on air: the party's, the guild's and the
--                global ones, and who listens to the one heard here
--                (UI/Stations.lua)
--   Settings     the player's choices (UI/Settings.lua)
-- A second small window shows the status report as copyable text, and the
-- mini player (UI/MiniPlayer.lua) shows what is on while the window is shut.

local _, ns = ...

local UI = ns.UI
local Theme = UI.Theme
local Events = ns.Events
local L = ns.L

local PROGRESS_KEY = "ui.progress"
local PAGES = { "now", "music", "stations", "settings" }
-- Older page names, still accepted.
local ALIASES = { station = "now", soundcloud = "music", listeners = "stations", global = "stations" }

local function module(name)
    return ns:GetModule(name)
end

-------------------------------------------------------------------------------
-- The window
-------------------------------------------------------------------------------

local SIDEBAR_WIDTH = 140
local NAV_GLYPHS = { now = "play", music = "list", stations = "station", settings = "sliders" }

local function build()
    local window = UI.Window("GuildListeningPartyWindow", {
        title = L.ADDON_TITLE,
        width = 770,
        height = 446,
        point = { "CENTER", 0, 40 },
        escClose = true,
    })
    local content = window.content

    -- The sidebar: a link per page, and the version at the bottom.
    local sidebar = CreateFrame("Frame", nil, content)
    sidebar:SetPoint("TOPLEFT", content, "TOPLEFT", 0, 0)
    sidebar:SetPoint("BOTTOMLEFT", content, "BOTTOMLEFT", 0, 0)
    sidebar:SetWidth(SIDEBAR_WIDTH)
    sidebar.fill = UI.Fill(sidebar, "BACKGROUND", "sidebar")
    sidebar.line = sidebar:CreateTexture(nil, "BORDER")
    sidebar.line:SetColorTexture(Theme.Color("borderDim"))
    sidebar.line:SetWidth(1)
    sidebar.line:SetPoint("TOPRIGHT", sidebar, "TOPRIGHT", 0, 0)
    sidebar.line:SetPoint("BOTTOMRIGHT", sidebar, "BOTTOMRIGHT", 0, 0)
    window.sidebar = sidebar

    window.tabs = {}
    local previous
    for _, name in ipairs(PAGES) do
        local tab = UI.NavButton(sidebar, NAV_GLYPHS[name], L["TAB_" .. name:upper()], function()
            UI:ShowPage(name)
        end)
        if previous then
            tab:SetPoint("TOPLEFT", previous, "BOTTOMLEFT", 0, -2)
            tab:SetPoint("TOPRIGHT", previous, "BOTTOMRIGHT", 0, -2)
        else
            tab:SetPoint("TOPLEFT", sidebar, "TOPLEFT", 8, -10)
            tab:SetPoint("TOPRIGHT", sidebar, "TOPRIGHT", -8, -10)
        end
        window.tabs[name] = tab
        previous = tab
    end

    window.version = UI.Label(sidebar, "dim", "v" .. ns.Compat.GetAddOnVersion(), "textFaint")
    window.version:SetPoint("BOTTOMLEFT", sidebar, "BOTTOMLEFT", 18, 12)
    window.version:SetPoint("RIGHT", sidebar, "RIGHT", -10, 0)
    window.version:SetWordWrap(true)

    window.pages = {}
    for _, name in ipairs(PAGES) do
        local page = CreateFrame("Frame", nil, content)
        page:SetPoint("TOPLEFT", sidebar, "TOPRIGHT", 0, 0)
        page:SetPoint("BOTTOMRIGHT", content, "BOTTOMRIGHT", 0, 0)
        page:Hide()
        window.pages[name] = page
    end

    UI.BuildNowPlaying(window.pages.now)
    UI.BuildMusic(window.pages.music)
    UI.BuildStations(window.pages.stations)
    UI.BuildSettings(window.pages.settings)

    function window:Refresh()
        UI:Refresh()
    end
    window:SetScript("OnShow", function()
        module("Scheduler"):StartTicker(PROGRESS_KEY, 0.5, function()
            UI:RefreshProgress()
        end)
        UI:Refresh()
    end)
    window:SetScript("OnHide", function()
        module("Scheduler"):StopTicker(PROGRESS_KEY)
        module("Global"):Watch(false)
        if UI.menu then
            UI.menu:Hide()
        end
    end)

    UI.window = window
    UI.page = "now"
    return window
end

function UI:GetWindow()
    return self.window or build()
end

--- Redraws the page that is showing.
function UI:Refresh()
    local window = self.window
    if not window or not window:IsVisible() then
        return
    end
    for name, tab in pairs(window.tabs) do
        tab:SetActive(name == self.page)
        window.pages[name]:SetShown(name == self.page)
    end
    local newest = module("Updates"):GetNewest()
    local version = "v" .. ns.Compat.GetAddOnVersion()
    if newest then
        version = Theme.Colorize(string.format(L.UPDATE_LABEL, newest), "warn")
    end
    window.version:SetText(version)

    -- The sidebar says how many stations are on air, whichever page is showing.
    local stations = module("Station"):GetStations()
    window.tabs.stations:SetBadge(#stations > 0 and tostring(#stations) or "")

    -- The list of global stations is kept fresh while the Stations page is
    -- open.
    module("Global"):Watch(self.page == "stations")

    local view = module("Station"):GetView()
    self.lastView = view
    if self.page == "settings" then
        UI.RefreshSettings(window.pages.settings)
    elseif self.page == "stations" then
        UI.RefreshStations(window.pages.stations, module("Audience"):GetView())
    elseif self.page == "music" then
        UI.RefreshMusic(window.pages.music)
    else
        UI.RefreshNowPlaying(window.pages.now, view, module("Booth"):GetView())
    end
end

--- Twice a second while the window is open: the clock, the bar, the hint.
function UI:RefreshProgress()
    local window = self.window
    if not window or not window:IsVisible() or self.page ~= "now" then
        return
    end
    local view = module("Station"):GetView()
    self.lastView = view
    UI.RefreshNowCard(window.pages.now, view, module("Booth"):GetView())
end

function UI:ShowPage(name)
    local window = self:GetWindow()
    name = ALIASES[name] or name
    if window.pages[name] then
        self.page = name
    end
    window:Show()
    self:Refresh()
end

function UI:Toggle()
    local window = self:GetWindow()
    if window:IsShown() then
        window:Hide()
    else
        window:Show()
        self:Refresh()
    end
end

-------------------------------------------------------------------------------
-- Status window: a copyable summary
-------------------------------------------------------------------------------

function UI:ShowStatus()
    local window = self.statusWindow
    if not window then
        window = UI.Window("GuildListeningPartyStatusWindow", {
            title = L.STATUS_TITLE,
            width = 580,
            height = 440,
            point = { "CENTER", 0, 0 },
            strata = "DIALOG",
            escClose = true,
        })
        window.hint = UI.Label(window.content, "dim", L.STATUS_HINT)
        window.hint:SetPoint("BOTTOMLEFT", window.content, "BOTTOMLEFT", 6, 2)
        window.hint:SetPoint("RIGHT", window.content, "RIGHT", -6, 0)

        local scroll = UI.ScrollArea(window.content)
        scroll:SetPoint("TOPLEFT", window.content, "TOPLEFT", 6, -4)
        scroll:SetPoint("BOTTOMRIGHT", window.content, "BOTTOMRIGHT", -6, 20)
        local edit = CreateFrame("EditBox", nil, scroll)
        edit:SetMultiLine(true)
        edit:SetAutoFocus(false)
        edit:SetFontObject(_G[Theme.Template("small")])
        Theme.ApplyFont(edit, "small")
        edit:SetWidth(540)
        edit:SetScript("OnEscapePressed", function(box)
            box:ClearFocus()
        end)
        scroll:SetScrollChild(edit)
        window.edit = edit
        self.statusWindow = window
    end
    window.edit:SetText(ns.Diagnostics:BuildText())
    window.edit:SetCursorPosition(0)
    window:Show()
end

-------------------------------------------------------------------------------
-- Keeping the window current
-------------------------------------------------------------------------------

local function refreshSoon()
    if UI.window then
        UI.RefreshSoon("main", UI.window)
    end
end

for _, event in ipairs({
    "STATION_CHANGED",
    "BOOTH_CHANGED",
    "POLICY_CHANGED",
    "AUDIENCE_CHANGED",
    "REQUESTS_CHANGED",
    "SETTINGS_CHANGED",
    "ROSTER_UPDATED",
    "GUILD_CHANGED",
    "GROUP_CHANGED",
    "UPDATE_AVAILABLE",
    "LIBRARY_CHANGED",
    "COMPANION_CHANGED",
    "GLOBAL_CHANGED",
}) do
    Events:Subscribe(event, refreshSoon, UI)
end
