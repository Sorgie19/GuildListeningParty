-- Guild Listening Party: the main window.
--
-- Five pages:
--   Now Playing  what is on air, the listener's controls, the DJ booth and
--                what comes next (UI/NowPlaying.lua)
--   Music        every song: the library, playlists, the player's own
--                SoundCloud, and a box to paste a link (UI/Music.lua)
--   Stations     the stations on air, and who listens to the one heard here
--                (this file)
--   Global       the global stations, for everybody with the addon and the
--                companion app (UI/Global.lua)
--   Settings     the player's choices (UI/Settings.lua)
-- A second small window shows the status report as copyable text, and the
-- mini player (UI/MiniPlayer.lua) shows what is on while the window is shut.

local _, ns = ...

local UI = ns.UI
local Theme = UI.Theme
local Events = ns.Events
local L = ns.L

local PROGRESS_KEY = "ui.progress"
local PAGES = { "now", "music", "stations", "global", "settings" }
-- Older page names, still accepted.
local ALIASES = { station = "now", soundcloud = "music", listeners = "stations" }
local STATION_ROW = 44
local STATION_ROWS = 4
local LISTENER_ROW = 24
local PAD = 16

local function module(name)
    return ns:GetModule(name)
end

-------------------------------------------------------------------------------
-- Stations page: the stations on air, and who listens to the one heard here
-------------------------------------------------------------------------------

local function createStationRow(list)
    local row = CreateFrame("Frame", nil, list)
    row.fill = UI.Fill(row, "BACKGROUND", "panel")
    row.line = row:CreateTexture(nil, "BORDER")
    row.line:SetColorTexture(Theme.Color("borderDim"))
    row.line:SetHeight(1)
    row.line:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 0)
    row.line:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 0, 0)
    row.cover = UI.Cover(row, 30)
    row.cover:SetPoint("LEFT", row, "LEFT", 8, 0)

    row.close = UI.Button(row, L.STATIONS_END, 44, 22, function()
        local item = row.item
        if item then
            UI.Confirm(string.format(L.STATIONS_CONFIRM_END, item.name), function()
                ns.SlashCommands.CloseStation(item.key)
            end)
        end
    end)
    row.close:SetStyle("danger")
    row.close:SetPoint("RIGHT", row, "RIGHT", -8, 0)
    row.close:SetTip(L.STATIONS_END, L.STATIONS_END_TIP)

    row.tune = UI.Button(row, L.STATIONS_TUNE, 66, 22, function()
        if row.item then
            ns.SlashCommands.TuneTo(row.item.key)
        end
    end)
    row.tune:SetPoint("RIGHT", row.close, "LEFT", -6, 0)
    row.tune:SetTip(L.STATIONS_TUNE, L.STATIONS_TUNE_TIP)

    -- The station heard here: a tag where its Tune in would be.
    row.marker = CreateFrame("Frame", nil, row)
    row.marker:SetSize(72, 22)
    row.marker:SetPoint("RIGHT", row.close, "LEFT", -6, 0)
    row.marker.fill = UI.Fill(row.marker, "BACKGROUND", "accentDim")
    row.marker.dot = row.marker:CreateTexture(nil, "ARTWORK")
    row.marker.dot:SetColorTexture(Theme.Color("accent"))
    row.marker.dot:SetSize(6, 6)
    row.marker.dot:SetPoint("LEFT", row.marker, "LEFT", 9, 0)
    row.marker.label = UI.Label(row.marker, "button", L.STATIONS_HEARD, "accent")
    row.marker.label:SetPoint("LEFT", row.marker.dot, "RIGHT", 6, 0)

    row.count = UI.Label(row, "small", "", "textFaint")
    row.count:SetPoint("RIGHT", row.tune, "LEFT", -12, 0)
    row.count:SetWidth(80)
    row.count:SetJustifyH("RIGHT")

    -- The station's name above; its DJ and song below.
    row.name = UI.Label(row, "strong", "")
    row.name:SetPoint("TOPLEFT", row.cover, "TOPRIGHT", 10, 0)
    row.name:SetPoint("RIGHT", row.count, "LEFT", -10, 0)
    row.name:SetWordWrap(false)

    row.dj = UI.Label(row, "small", "", "textDim")
    row.dj:SetPoint("BOTTOMLEFT", row.cover, "BOTTOMRIGHT", 10, 0)
    row.dj:SetWidth(110)
    row.dj:SetWordWrap(false)

    row.song = UI.Label(row, "small", "", "textFaint")
    row.song:SetPoint("LEFT", row.dj, "RIGHT", 8, 0)
    row.song:SetPoint("RIGHT", row.count, "LEFT", -10, 0)
    row.song:SetWordWrap(false)
    return row
end

local function updateStationRow(row, station)
    row.item = station
    row.marker:SetShown(station.tuned)
    local name = station.name
    if station.mine then
        name = string.format(L.STATIONS_YOURS, name)
    elseif station.room == "party" then
        name = string.format(L.STATIONS_PARTY, name)
    end
    if station.crewMine then
        name = string.format(L.STATIONS_CODJ, name)
    end
    row.name:SetText(name)
    row.name:SetTextColor(Theme.Color(station.tuned and "accent" or "text"))
    row.cover:SetTrack(station.trackId)
    local r, g, b = Theme.Color(station.tuned and "panelRaised" or "panel")
    row.fill:SetColorTexture(r, g, b, 1)
    row.dj:SetText(station.djName)
    local song = ""
    if station.lost then
        song = L.STATIONS_LOST
    elseif station.track then
        song = station.track.title
    elseif station.trackId then
        song = L.NOW_UNKNOWN_SONG
    end
    row.song:SetText(song)
    row.count:SetText(string.format(L.STATIONS_LISTENING, station.listeners))
    -- Tune in: any station but the one heard here (and the player's own).
    row.tune:SetShown(not station.tuned and not station.mine)
    row.tune:SetUsable(station.canTune)
    row.close:SetShown(station.closable == true)
end

local function createListenerRow(list)
    local row = CreateFrame("Frame", nil, list)
    row.line = row:CreateTexture(nil, "BORDER")
    row.line:SetColorTexture(Theme.Color("borderDim"))
    row.line:SetHeight(1)
    row.line:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 0)
    row.line:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 0, 0)
    -- A square of colour before each name: the accent for you and the crew.
    row.dot = row:CreateTexture(nil, "ARTWORK")
    row.dot:SetSize(8, 8)
    row.dot:SetPoint("LEFT", row, "LEFT", 8, 0)
    -- The host makes a listener a co-DJ, or no longer one.
    row.codj = UI.Button(row, "", 64, 20, function()
        local item = row.item
        if item then
            ns.SlashCommands.SetCoDJ(item.key, item.crew ~= nil)
        end
    end)
    row.codj:SetPoint("RIGHT", row, "RIGHT", -2, 0)
    row.name = UI.Label(row, "small", "")
    row.name:SetPoint("LEFT", row.dot, "RIGHT", 10, 0)
    row.name:SetPoint("RIGHT", row.codj, "LEFT", -6, 0)
    row.name:SetWordWrap(false)
    return row
end

local function updateListenerRow(row, listener)
    row.item = listener
    local name = listener.me and string.format(L.WHO_YOU, listener.name) or listener.name
    if listener.crew then
        name = string.format(L.LISTENER_CODJ, name, listener.crew)
    end
    row.name:SetText(name)
    local marked = listener.me or listener.crew
    row.name:SetTextColor(Theme.Color(marked and "accent" or "text"))
    row.dot:SetColorTexture(Theme.Color(marked and "accent" or "borderHover"))
    row.codj:SetShown(listener.hosting == true and not listener.me)
    if listener.crew then
        row.codj:SetLabel(L.STATIONS_CODJ_REMOVE)
        row.codj:SetTip(L.STATIONS_CODJ_REMOVE, L.STATIONS_CODJ_REMOVE_TIP)
    else
        row.codj:SetLabel(L.STATIONS_CODJ_ADD)
        row.codj:SetTip(L.STATIONS_CODJ_ADD, L.STATIONS_CODJ_ADD_TIP)
    end
end

local function buildStations(page)
    page.stationsHeader = UI.Section(page, "", 596)
    page.stationsHeader:SetPoint("TOPLEFT", page, "TOPLEFT", PAD, -14)

    page.stations = UI.List(page, STATION_ROW, createStationRow, updateStationRow)
    page.stations.fallbackHeight = STATION_ROW * STATION_ROWS
    page.stations:SetPoint("TOPLEFT", page.stationsHeader, "BOTTOMLEFT", 0, -10)
    page.stations:SetPoint("RIGHT", page, "RIGHT", -PAD + 8, 0)
    page.stations:SetHeight(STATION_ROW * STATION_ROWS)

    page.stationsEmpty = UI.Label(page, "small", L.STATIONS_EMPTY, "textDim")
    page.stationsEmpty:SetPoint("TOPLEFT", page.stationsHeader, "BOTTOMLEFT", 0, -12)
    page.stationsEmpty:SetPoint("RIGHT", page, "RIGHT", -PAD, 0)

    page.listHeader = UI.Section(page, "", 596)
    page.listHeader:SetPoint("TOPLEFT", page.stationsHeader, "BOTTOMLEFT", 0, -(STATION_ROW * STATION_ROWS + 30))

    page.empty = UI.Label(page, "small", "", "textDim")
    page.empty:SetPoint("TOPLEFT", page.listHeader, "BOTTOMLEFT", 0, -12)
    page.empty:SetPoint("RIGHT", page, "RIGHT", -PAD, 0)
    page.empty:SetWordWrap(true)

    page.hint = UI.Label(page, "small", "", "textFaint")
    page.hint:SetSize(596, 30)
    page.hint:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", PAD, 8)
    page.hint:SetWordWrap(true)
    page.hint:SetJustifyV("TOP")

    page.list = UI.List(page, LISTENER_ROW, createListenerRow, updateListenerRow)
    page.list.fallbackHeight = 100
    page.list:SetPoint("TOPLEFT", page.listHeader, "BOTTOMLEFT", 0, -8)
    page.list:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -PAD + 8, 42)
    return page
end

local function refreshStations(page, stations, view)
    local Booth = module("Booth")
    local officer = Booth:GetTier("guild") == 2
    local onAir = Booth:IsOnAir()
    for _, station in ipairs(stations) do
        station.canTune = not onAir
        station.closable = officer and station.room == "guild" and not station.mine
    end
    page.stationsHeader:SetText(string.format(L.STATIONS_HEADER, #stations))
    page.stations:SetItems(stations)
    page.stationsEmpty:SetShown(#stations == 0)

    -- A global station's listeners are counted by the website, not named.
    local session = module("Station"):GetSession()
    local global = view.onAir and session ~= nil and session.room == ns.Constants.GLOBAL_ROOM
    if global then
        local count = view.mine and module("Audience"):CountFor(session.room, session.id, false) or nil
        if not count then
            for _, station in ipairs(module("Station"):GetStations(true)) do
                if station.key == session.key then
                    count = station.listeners
                end
            end
        end
        page.listHeader:SetText(string.format(L.LISTENERS_HEADER, view.stationName, count or 0))
    elseif view.onAir then
        page.listHeader:SetText(string.format(L.LISTENERS_HEADER, view.stationName, #view.listeners))
    else
        page.listHeader:SetText(L.LISTENERS_HEADER_NONE)
    end
    -- Who is on the crew: the host's own list, or the one its host said.
    local crew = view.mine and module("Crew"):GetList() or (module("Station"):GetSession() or {}).crew or {}
    for _, listener in ipairs(view.listeners) do
        listener.hosting = view.mine
        for index, key in ipairs(crew) do
            if key == listener.key then
                listener.crew = index
            end
        end
    end
    page.list:SetItems(view.listeners)
    if not view.onAir then
        page.empty:SetText(L.LISTENERS_EMPTY_OFF_AIR)
    elseif global then
        page.empty:SetText(L.LISTENERS_GLOBAL)
    elseif #view.listeners == 0 then
        page.empty:SetText(L.LISTENERS_EMPTY)
    else
        page.empty:SetText("")
    end
    page.hint:SetText(view.hidden and L.LISTENERS_HINT_HIDDEN or L.LISTENERS_HINT)
end

-------------------------------------------------------------------------------
-- The window
-------------------------------------------------------------------------------

local SIDEBAR_WIDTH = 140
local NAV_GLYPHS = { now = "play", music = "list", stations = "station", global = "globe", settings = "sliders" }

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
    buildStations(window.pages.stations)
    UI.BuildGlobal(window.pages.global)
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

    -- The list of global stations is kept fresh while its page is open.
    module("Global"):Watch(self.page == "global")

    local view = module("Station"):GetView()
    self.lastView = view
    if self.page == "settings" then
        UI.RefreshSettings(window.pages.settings)
    elseif self.page == "global" then
        UI.RefreshGlobal(window.pages.global)
    elseif self.page == "stations" then
        refreshStations(window.pages.stations, stations, module("Audience"):GetView())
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
