-- Guild Listening Party: the main window.
--
-- Four pages:
--   Now Playing  what is on air, the listener's controls, the DJ booth and
--                what comes next (UI/NowPlaying.lua)
--   Music        every song: the library, playlists, the player's own
--                SoundCloud, and a box to paste a link (UI/Music.lua)
--   Listeners    who is on air and who is listening (this file)
--   Settings     the player's choices (UI/Settings.lua)
-- A second small window shows the status report as copyable text, and the
-- mini player (UI/MiniPlayer.lua) shows what is on while the window is shut.

local _, ns = ...

local UI = ns.UI
local Theme = UI.Theme
local Events = ns.Events
local L = ns.L

local PROGRESS_KEY = "ui.progress"
local PAGES = { "now", "music", "listeners", "settings" }
-- Older page names, still accepted.
local ALIASES = { station = "now", soundcloud = "music" }

local function module(name)
    return ns:GetModule(name)
end

-------------------------------------------------------------------------------
-- Listeners page: who is on air and who is listening
-------------------------------------------------------------------------------

local function createListenerRow(list)
    local row = CreateFrame("Frame", nil, list)
    row.name = UI.Label(row, "small", "")
    row.name:SetPoint("LEFT", row, "LEFT", 6, 0)
    row.name:SetPoint("RIGHT", row, "RIGHT", -6, 0)
    row.name:SetWordWrap(false)
    return row
end

local function updateListenerRow(row, listener)
    row.name:SetText(listener.me and string.format(L.WHO_YOU, listener.name) or listener.name)
    row.name:SetTextColor(Theme.Color(listener.me and "gold" or "text"))
end

local function buildListeners(page)
    page.djHeader = UI.Section(page, L.LISTENERS_DJ_HEADER, 600)
    page.djHeader:SetPoint("TOPLEFT", page, "TOPLEFT", 12, -8)

    page.dj = UI.Label(page, "title", "")
    page.dj:SetPoint("TOPLEFT", page.djHeader, "BOTTOMLEFT", 0, -10)
    page.dj:SetPoint("RIGHT", page, "RIGHT", -12, 0)
    page.dj:SetWordWrap(false)

    page.listHeader = UI.Section(page, "", 600)
    page.listHeader:SetPoint("TOPLEFT", page.dj, "BOTTOMLEFT", 0, -18)

    page.empty = UI.Label(page, "small", "", "textDim")
    page.empty:SetPoint("TOPLEFT", page.listHeader, "BOTTOMLEFT", 0, -10)
    page.empty:SetPoint("RIGHT", page, "RIGHT", -12, 0)
    page.empty:SetWordWrap(true)

    page.hint = UI.Label(page, "small", "", "textDim")
    page.hint:SetSize(600, 30)
    page.hint:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", 12, 4)
    page.hint:SetWordWrap(true)
    page.hint:SetJustifyV("TOP")

    page.list = UI.List(page, 20, createListenerRow, updateListenerRow)
    page.list.fallbackHeight = 260
    page.list:SetPoint("TOPLEFT", page.listHeader, "BOTTOMLEFT", -2, -8)
    page.list:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -2, 40)
    return page
end

local function refreshListeners(page, view)
    if view.onAir then
        page.dj:SetText(view.mine and string.format(L.WHO_YOU, view.djName) or view.djName)
        page.dj:SetTextColor(Theme.Color("text"))
    else
        page.dj:SetText(L.NOW_SILENCE)
        page.dj:SetTextColor(Theme.Color("textDim"))
    end
    page.listHeader:SetText(string.format(L.LISTENERS_HEADER, #view.listeners))
    page.list:SetItems(view.listeners)
    if not view.onAir then
        page.empty:SetText(L.LISTENERS_EMPTY_OFF_AIR)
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

local function build()
    local window = UI.Window("GuildListeningPartyWindow", {
        title = L.ADDON_TITLE,
        width = 640,
        height = 480,
        point = { "CENTER", 0, 40 },
        escClose = true,
    })
    local content = window.content

    window.tabs = {}
    local previous
    for _, name in ipairs(PAGES) do
        local tab = UI.Button(content, L["TAB_" .. name:upper()], 104, 22, function()
            UI:ShowPage(name)
        end)
        if previous then
            tab:SetPoint("LEFT", previous, "RIGHT", 4, 0)
        else
            tab:SetPoint("TOPLEFT", content, "TOPLEFT", 2, 0)
        end
        window.tabs[name] = tab
        previous = tab
    end

    window.version = UI.Label(content, "dim", "v" .. ns.Compat.GetAddOnVersion())
    window.version:SetPoint("TOPRIGHT", content, "TOPRIGHT", -4, -5)
    window.version:SetJustifyH("RIGHT")

    window.pages = {}
    for _, name in ipairs(PAGES) do
        local page = CreateFrame("Frame", nil, content)
        page:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -30)
        page:SetPoint("BOTTOMRIGHT", content, "BOTTOMRIGHT", 0, 0)
        page:Hide()
        window.pages[name] = page
    end

    UI.BuildNowPlaying(window.pages.now)
    UI.BuildMusic(window.pages.music)
    buildListeners(window.pages.listeners)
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
        version = Theme.Colorize(string.format(L.UPDATE_LABEL, newest), "gold")
    end
    window.version:SetText(version)

    -- The tab says how many are listening, whichever page is showing.
    local audience = module("Audience"):GetView()
    window.tabs.listeners:SetLabel(
        audience.onAir and string.format(L.TAB_LISTENERS_COUNT, #audience.listeners) or L.TAB_LISTENERS
    )

    local view = module("Station"):GetView()
    self.lastView = view
    if self.page == "settings" then
        UI.RefreshSettings(window.pages.settings)
    elseif self.page == "listeners" then
        refreshListeners(window.pages.listeners, audience)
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
        edit:SetFontObject(_G[Theme.fonts.small])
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
    "SETTINGS_CHANGED",
    "ROSTER_UPDATED",
    "GUILD_CHANGED",
    "GROUP_CHANGED",
    "UPDATE_AVAILABLE",
    "LIBRARY_CHANGED",
    "COMPANION_CHANGED",
}) do
    Events:Subscribe(event, refreshSoon, UI)
end
