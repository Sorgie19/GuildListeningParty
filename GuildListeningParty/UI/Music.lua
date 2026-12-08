-- Guild Listening Party: the Music page of the main window.
--
-- The one place for every song. Along the top, a box to paste a SoundCloud
-- link (a track, a playlist or somebody's profile). On the left, where to
-- look: the songs on this computer (shipped with the addon, or saved from
-- SoundCloud), the playlists, and, through the companion app, the player's
-- own SoundCloud. On the right, what is there, with a search box.
--
-- Everything SoundCloud says is shown as text and nothing else: the
-- companion app strips it, Modules/Companion.lua strips it again, and none
-- of it is ever run.

local _, ns = ...

local UI = ns.UI
local Theme = UI.Theme
local Util = ns.Util
local L = ns.L

local SIDEBAR_WIDTH = 170
local PAD = 16
local ROW = 22

local function module(name)
    return ns:GetModule(name)
end

local function say(fmt, ...)
    ns.Logger:Print(fmt, ...)
end

-- The player's own SoundCloud lists, through the companion app.
local SC_LISTS = {
    { key = "sc:likes", kind = "likes", text = "SC_LIST_LIKES", title = "SC_LIST_TITLE_LIKES" },
    { key = "sc:playlists", kind = "playlists", text = "SC_LIST_PLAYLISTS", title = "SC_LIST_TITLE_PLAYLISTS" },
    { key = "sc:uploads", kind = "uploads", text = "SC_LIST_UPLOADS", title = "SC_LIST_TITLE_UPLOADS" },
    { key = "sc:following", kind = "following", text = "SC_LIST_FOLLOWING", title = "SC_LIST_TITLE_FOLLOWING" },
    { key = "sc:search", kind = "search", text = "SC_SEARCH_SOURCE", title = "SC_LIST_TITLE_SEARCH" },
}

--- Whether the player can put songs on: the DJ on air, or a co-DJ of the
--- station heard here (whose songs go to the host).
local function canPlay()
    return module("Booth"):IsOnAir() or module("Crew"):IsCoDJ()
end

local function refresh(page)
    if page:IsVisible() then
        UI.RefreshMusic(page)
    end
end

-------------------------------------------------------------------------------
-- Where to look: the sidebar
-------------------------------------------------------------------------------

--- The entries of the sidebar: headings and sources.
local function sources()
    local Library, Companion = module("Library"), module("Companion")
    local list = {}
    local function heading(text)
        list[#list + 1] = { heading = true, text = text }
    end
    local function source(key, text, count, extra)
        local entry = { key = key, text = text, count = count }
        for name, value in pairs(extra or {}) do
            entry[name] = value
        end
        list[#list + 1] = entry
    end

    local all, shipped = Library:Count(), Library:ShippedCount()
    heading(L.MUSIC_HEADER_LIBRARY)
    source("all", L.MUSIC_ALL, all)
    source("builtin", L.MUSIC_BUILTIN, shipped)
    source("saved", L.MUSIC_SAVED, all - shipped)

    local playlists = Library:GetPlaylists()
    if #playlists > 0 then
        heading(L.MUSIC_HEADER_PLAYLISTS)
        for _, playlist in ipairs(playlists) do
            source("playlist:" .. playlist.id, playlist.name, #playlist.tracks, {
                playlist = playlist.id,
                removable = Library.IsSavedPlaylistId(playlist.id),
            })
        end
    end

    heading(L.MUSIC_HEADER_SOUNDCLOUD)
    local view = Companion:GetView()
    if view.status ~= "ready" then
        source("sc:app", L.MUSIC_NO_APP, nil, { dim = true })
    elseif view.signedIn then
        for _, entry in ipairs(SC_LISTS) do
            source(entry.key, L[entry.text], nil, { sc = entry })
        end
    elseif view.signInAvailable then
        source("sc:signin", L.MUSIC_SIGN_IN, nil, { action = "signin" })
    else
        source("sc:app", L.MUSIC_NO_SIGNIN, nil, { dim = true })
    end
    return list
end

-------------------------------------------------------------------------------
-- What is there: local songs and SoundCloud lists
-------------------------------------------------------------------------------

--- Songs of a local source, filtered by the search text.
local function localSongs(key, filter)
    local Library = module("Library")
    local songs
    if key == "builtin" or key == "saved" then
        songs = {}
        for _, track in ipairs(Library:List()) do
            if (track.remote == true) == (key == "saved") then
                songs[#songs + 1] = track
            end
        end
    elseif key:find("^playlist:") then
        local playlist = Library:GetPlaylist(tonumber(key:match("%d+")))
        songs = playlist and playlist.tracks or {}
    else
        songs = Library:List()
    end
    filter = Util.Trim(filter or ""):lower()
    if filter == "" then
        return songs
    end
    local found = {}
    for _, track in ipairs(songs) do
        if (track.title .. " " .. track.artist):lower():find(filter, 1, true) then
            found[#found + 1] = track
        end
    end
    return found
end

--- Asks the companion app for a list and shows it when it comes.
local function ask(page, browse, request)
    page.browse = browse
    page.items = nil
    page.loading = true
    page.message = nil
    page.list.offset = 0
    local token = {}
    page.token = token
    request(function(ok, result)
        if page.token ~= token then
            return -- the player has moved on to another list
        end
        page.loading = false
        if ok then
            page.items = result.items
        else
            page.items = {}
            page.message = ns.SlashCommands.SoundCloudError(result)
        end
        refresh(page)
    end)
end

local function searchSoundCloud(page)
    local query = Util.Trim(page.search:GetText() or "")
    page.search:ClearFocus()
    if query == "" then
        return
    end
    ask(page, { kind = "search", query = query, title = L.SC_LIST_TITLE_SEARCH }, function(answer)
        module("Companion"):Search(query, answer)
    end)
    refresh(page)
end

--- Picks where to look.
local function choose(page, entry)
    if entry.heading or entry.dim then
        return
    end
    if entry.action == "signin" then
        local asked, why = module("Companion"):SignIn()
        if asked then
            say(L.SC_MSG_SIGNING_IN)
        elseif why == "unavailable" then
            say(L.SC_SIGNIN_UNAVAILABLE)
        end
        return
    end
    page.source = entry.key
    page.back = nil
    page.token = {}
    page.list.offset = 0
    page.search:SetText("")
    page.browse, page.items, page.loading, page.message = nil, nil, false, nil
    local sc = entry.sc
    if sc and sc.kind ~= "search" then
        ask(page, { kind = sc.kind, title = L[sc.title] }, function(answer)
            module("Companion"):RequestList(sc.kind, nil, answer)
        end)
    end
    refresh(page)
end

local function openPlaylist(page, item)
    -- Remember the list the playlist was picked from, for "Back".
    page.back = { browse = page.browse, items = page.items }
    ask(page, { kind = "playlist", playlist = item.scId, name = item.title }, function(answer)
        module("Companion"):RequestList("playlist", item.scId, answer)
    end)
    refresh(page)
end

local function goBack(page)
    local back = page.back
    if back then
        page.back = nil
        page.token = {}
        page.browse, page.items, page.loading, page.message = back.browse, back.items, false, nil
        refresh(page)
    end
end

--- The SoundCloud tracks of the list shown that can be played here.
local function playableItems(page)
    local tracks = {}
    for _, item in ipairs(page.items or {}) do
        if item.kind == "track" and item.access == "playable" then
            tracks[#tracks + 1] = item
        end
    end
    return tracks
end

--- Plays, queues or keeps a song: a library entry, or a SoundCloud track of
--- a list (saved first).
local function use(item, action)
    local entry = item
    if item.kind == "track" then
        if item.access == "blocked" then
            say(L.SC_MSG_BLOCKED)
            return
        end
        entry = ns.SlashCommands.SaveTrack(item)
        if not entry then
            return
        end
        if action == "save" or not canPlay() then
            say(L.SC_MSG_SAVED, entry.title)
            return
        end
    end
    if action == "play" then
        ns.SlashCommands.PlaySong(entry.id)
    elseif action == "queue" then
        ns.SlashCommands.QueueSong(entry.id)
    end
end

-------------------------------------------------------------------------------
-- Rows
-------------------------------------------------------------------------------

local function createSourceRow(list)
    local row = CreateFrame("Button", nil, list)
    row.fill = UI.Fill(row, "BACKGROUND", "panelHover", 0)
    row:RegisterForClicks("LeftButtonUp")
    row.remove = UI.Button(row, "", 16, 16, function()
        local entry = row.item
        if entry and entry.removable then
            local playlist = module("Library"):GetPlaylist(entry.playlist)
            if playlist then
                UI.Confirm(string.format(L.BOOTH_CONFIRM_DELETE_PLAYLIST, playlist.name), function()
                    module("Library"):RemovePlaylist(playlist.id)
                    if ns.Settings:Get("playlist") == playlist.id then
                        ns.Settings:Set("playlist", 0)
                    end
                end)
            end
        end
    end)
    row.remove:SetStyle("ghost"):SetGlyph("close", 9)
    row.remove:SetPoint("RIGHT", row, "RIGHT", -2, 0)
    row.remove:SetTip(L.BOOTH_DELETE_PLAYLIST_TIP)
    row.count = UI.Label(row, "small", "", "textFaint")
    row.count:SetPoint("RIGHT", row.remove, "LEFT", -4, 0)
    row.count:SetJustifyH("RIGHT")
    row.label = UI.Label(row, "small", "")
    row.label:SetPoint("LEFT", row, "LEFT", 8, 0)
    row.label:SetPoint("RIGHT", row.count, "LEFT", -4, 0)
    row.label:SetWordWrap(false)
    row:SetScript("OnClick", function(self)
        if self.item then
            UI.ClickSound(true)
            choose(self.page, self.item)
        end
    end)
    -- The source shown has the accent's dark fill; others light up under
    -- the mouse.
    local function paint(self, hovered)
        local name = self.selected and "accentDim" or "panelHover"
        local r, g, b = Theme.Color(name)
        self.fill:SetColorTexture(r, g, b, (self.selected or hovered) and 1 or 0)
    end
    row:SetScript("OnEnter", function(self)
        paint(self, self.item and not self.item.heading)
    end)
    row:SetScript("OnLeave", function(self)
        paint(self, false)
    end)
    row.Paint = paint
    return row
end

local function updateSourceRow(row, entry)
    row.item = entry
    row.selected = not entry.heading and row.page.source == entry.key
    row:Paint(false)
    row.label:ClearAllPoints()
    row.label:SetPoint("LEFT", row, "LEFT", entry.heading and 6 or 12, entry.heading and -3 or 0)
    row.label:SetPoint("RIGHT", row.count, "LEFT", -4, 0)
    row.label:SetText(entry.heading and entry.text:upper() or entry.text)
    local color = entry.heading and "textFaint" or (entry.dim and "locked" or (row.selected and "accent" or "text"))
    row.label:SetTextColor(Theme.Color(color))
    row.count:SetText(entry.count and tostring(entry.count) or "")
    row.remove:SetShown(entry.removable == true)
end

local function createSongRow(list)
    local row = CreateFrame("Button", nil, list)
    row.fill = UI.Fill(row, "BACKGROUND", "panelHover", 0)
    row:RegisterForClicks("LeftButtonUp")

    row.add = UI.Button(row, "", 20, 18, function()
        if row.item then
            use(row.item, "queue")
        end
    end)
    row.add:SetStyle("ghost"):SetGlyph("plus", 11)
    row.add:SetPoint("RIGHT", row, "RIGHT", -2, 0)
    row.add:SetTip(L.LIBRARY_QUEUE_TIP)
    row.play = UI.Button(row, "", 20, 18, function()
        if row.item then
            use(row.item, "play")
        end
    end)
    row.play:SetStyle("ghost"):SetGlyph("play", 11)
    row.play:SetPoint("RIGHT", row.add, "LEFT", -1, 0)
    row.play:SetTip(L.LIBRARY_PLAY_TIP)
    row.remove = UI.Button(row, "", 20, 18, function()
        local track = row.item
        if track and track.remote and not track.kind then
            module("Library"):RemoveRemote(track.id)
        end
    end)
    row.remove:SetStyle("ghost"):SetGlyph("close", 10)
    row.remove:SetPoint("RIGHT", row.play, "LEFT", -1, 0)
    row.remove:SetTip(L.LIBRARY_REMOVE_TIP)
    row.save = UI.Button(row, L.SC_SAVE, 46, 18, function()
        if row.item then
            use(row.item, "save")
            refresh(row.page)
        end
    end)
    row.save:SetPoint("RIGHT", row.add, "RIGHT", 0, 0)
    row.save:SetTip(L.SC_SAVE, L.SC_SAVE_TIP)

    row.info = UI.Label(row, "small", "", "textFaint")
    row.info:SetPoint("RIGHT", row.remove, "LEFT", -6, 0)
    row.info:SetJustifyH("RIGHT")

    -- The song's colour, as on its cover tile on Now Playing.
    row.cover = UI.Cover(row, 14)
    row.cover:SetPoint("LEFT", row, "LEFT", 6, 0)

    row.title = UI.Label(row, "small", "")
    row.title:SetPoint("LEFT", row.cover, "RIGHT", 8, 0)
    row.title:SetPoint("RIGHT", row.info, "LEFT", -6, 0)
    row.title:SetWordWrap(false)

    row:SetScript("OnClick", function(self)
        local item = self.item
        if not item then
            return
        end
        if item.kind == "playlist" then
            openPlaylist(self.page, item)
        elseif canPlay() then
            use(item, "play")
        elseif item.kind == "track" then
            use(item, "save")
            refresh(self.page)
        else
            say(L.BOOTH_MSG_NOT_ON_AIR)
        end
    end)
    row:SetScript("OnEnter", function(self)
        local r, g, b = Theme.Color("panelHover")
        self.fill:SetColorTexture(r, g, b, 0.7)
        local item = self.item
        if item then
            local lines = {}
            if item.artist and item.artist ~= "" then
                lines[#lines + 1] = item.artist
            end
            if item.kind == "playlist" then
                lines[#lines + 1] = L.SC_ROW_TIP_PLAYLIST
            else
                lines[#lines + 1] = canPlay() and L.LIBRARY_ROW_TIP_DJ or L.LIBRARY_ROW_TIP
            end
            UI.ShowTooltip(self, item.title, lines)
        end
    end)
    row:SetScript("OnLeave", function(self)
        local r, g, b = Theme.Color("panelHover")
        self.fill:SetColorTexture(r, g, b, 0)
        UI.HideTooltip()
    end)
    return row
end

local function updateSongRow(row, item)
    row.item = item
    local Library = module("Library")
    local onAir = canPlay()
    local view = UI.lastView
    if item.kind == "track" then
        row.cover:SetTrack(Library.RemoteId(item.scId))
    else
        row.cover:SetTrack(item.kind ~= "playlist" and item.id or nil)
    end
    if item.kind == "playlist" then
        -- One of the player's SoundCloud playlists: a click opens it.
        row.title:SetText(item.title)
        row.title:SetTextColor(Theme.Color("heading"))
        row.info:SetText(tostring(item.count))
        row.add:Hide()
        row.play:Hide()
        row.remove:Hide()
        row.save:Hide()
        return
    end
    local text = item.title
    if item.artist ~= "" then
        text = text .. "  " .. Theme.Colorize(item.artist, "textDim")
    end
    local color = "text"
    local info
    if item.kind == "track" then
        -- A track of a SoundCloud list, saved or not.
        info = Util.FormatDuration(item.duration)
        local saved = Library:Get(Library.RemoteId(item.scId)) ~= nil
        if item.access == "blocked" then
            info, color = L.SC_BLOCKED, "locked"
        elseif item.access == "preview" then
            info, color = L.SC_PREVIEW, "textDim"
        elseif saved then
            info = Theme.Colorize(L.SC_SAVED, "accent") .. "  " .. info
        end
        local playable = item.access == "playable"
        row.play:SetShown(playable and onAir)
        row.add:SetShown(playable and onAir)
        row.save:SetShown(playable and not onAir and not saved)
        row.remove:Hide()
    else
        -- A song of the library.
        info = Util.FormatDuration(item.duration)
        if item.remote then
            text = Theme.Colorize(L.LIBRARY_SOUNDCLOUD, "textFaint") .. " " .. text
        end
        local current = view and view.trackId == item.id and view.status ~= "offair"
        color = current and "accent" or "text"
        row.play:SetShown(onAir)
        row.add:SetShown(onAir)
        row.save:Hide()
        row.remove:SetShown(item.remote == true and row.page.source == "saved")
    end
    row.title:SetText(text)
    row.title:SetTextColor(Theme.Color(color))
    row.info:SetText(info)
end

-------------------------------------------------------------------------------
-- Building
-------------------------------------------------------------------------------

function UI.BuildMusic(page)
    page.source = "all"

    -- Pasting a link.
    page.link = UI.TextBox(page, 380, ns.Constants.URL_MAX_BYTES, L.SC_PASTE_HINT)
    page.link:SetHeight(24)
    page.link:SetPoint("TOPLEFT", page, "TOPLEFT", PAD, -14)
    page.link:SetScript("OnEnter", function(self)
        UI.ShowTooltip(self, L.SC_PASTE_HEADER, L.SC_PASTE_TIP)
    end)
    page.link:SetScript("OnLeave", function()
        UI.HideTooltip()
    end)

    local function useLink(action)
        local text = page.link:GetText() or ""
        page.link:ClearFocus()
        page.status = L.SC_MSG_WORKING
        refresh(page)
        local sent = ns.SlashCommands.UseLink(text, action, function(ok)
            page.status = nil
            if ok then
                page.link:SetText("")
            end
            refresh(page)
        end)
        if not sent then
            page.status = nil
            refresh(page)
        end
    end

    page.play = UI.Button(page, L.SC_PLAY, 60, 24, function()
        useLink("play")
    end)
    page.play:SetStyle("primary")
    page.play:SetPoint("LEFT", page.link, "RIGHT", 6, 0)
    page.play:SetTip(L.SC_PLAY, L.SC_PLAY_TIP)
    page.queue = UI.Button(page, L.SC_QUEUE, 60, 24, function()
        useLink("queue")
    end)
    page.queue:SetPoint("LEFT", page.play, "RIGHT", 4, 0)
    page.queue:SetTip(L.SC_QUEUE, L.SC_QUEUE_TIP)
    page.save = UI.Button(page, L.SC_SAVE, 60, 24, function()
        useLink("save")
    end)
    page.save:SetPoint("LEFT", page.queue, "RIGHT", 4, 0)
    page.save:SetTip(L.SC_SAVE, L.SC_SAVE_TIP)

    -- A listener asks the station's DJ for the track instead (in the place
    -- of Play and Queue, which only a DJ on air can use).
    local function request()
        local text = page.link:GetText() or ""
        page.link:ClearFocus()
        page.status = L.SC_MSG_WORKING
        refresh(page)
        local sent = ns.SlashCommands.Request(text, function(ok)
            page.status = nil
            if ok then
                page.link:SetText("")
            end
            refresh(page)
        end)
        if not sent then
            page.status = nil
            refresh(page)
        end
    end
    page.request = UI.Button(page, L.SC_REQUEST, 124, 24, request)
    page.request:SetStyle("primary")
    page.request:SetPoint("LEFT", page.link, "RIGHT", 6, 0)
    page.request:SetTip(L.SC_REQUEST, L.SC_REQUEST_TIP)
    page.request:Hide()

    page.link:SetScript("OnEnterPressed", function()
        if canPlay() then
            useLink("play")
        elseif module("Requests"):Target() and module("Companion"):IsReady() then
            request()
        else
            useLink("save")
        end
    end)

    page.getApp = UI.Button(page, L.WELCOME_GET_APP, 130, 20, function()
        UI:ShowAppLink()
    end)
    page.getApp:SetStyle("primary")
    page.getApp:SetPoint("TOPRIGHT", page, "TOPRIGHT", -PAD, -44)
    page.getApp:SetTip(L.WELCOME_GET_APP, L.WELCOME_GET_APP_TIP)

    page.statusLine = UI.Label(page, "small", "", "textFaint")
    page.statusLine:SetPoint("TOPLEFT", page.link, "BOTTOMLEFT", 1, -8)
    page.statusLine:SetPoint("RIGHT", page.getApp, "LEFT", -8, 0)
    page.statusLine:SetWordWrap(false)

    -- Where to look.
    page.sidebar = UI.Box(page)
    page.sidebar:SetPoint("TOPLEFT", page, "TOPLEFT", PAD, -70)
    page.sidebar:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", PAD, 14)
    page.sidebar:SetWidth(SIDEBAR_WIDTH)
    page.sources = UI.List(page.sidebar, ROW, function(list)
        local row = createSourceRow(list)
        row.page = page
        return row
    end, updateSourceRow)
    page.sources.fallbackHeight = 340
    page.sources:SetPoint("TOPLEFT", page.sidebar, "TOPLEFT", 4, -6)
    page.sources:SetPoint("BOTTOMRIGHT", page.sidebar, "BOTTOMRIGHT", 4, 6)

    -- What is there.
    local panel = UI.Box(page)
    panel:SetPoint("TOPLEFT", page.sidebar, "TOPRIGHT", 12, 0)
    panel:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -PAD, 14)
    page.panel = panel

    page.search = UI.TextBox(panel, 150, 80, L.MUSIC_FILTER_HINT)
    page.search:SetHeight(22)
    page.search:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -8, -7)
    page.search.onChange = function()
        if not (page.source or ""):find("^sc:") then
            page.list.offset = 0
            refresh(page)
        end
    end
    page.search:SetScript("OnEnterPressed", function(self)
        if page.source == "sc:search" then
            searchSoundCloud(page)
        else
            self:ClearFocus()
        end
    end)

    page.listHeader = UI.Label(panel, "header", "", "heading")
    page.listHeader:SetWordWrap(false)

    page.saveAll = UI.Button(panel, L.SC_SAVE_ALL, 70, 22, function()
        local entries = {}
        for _, item in ipairs(playableItems(page)) do
            local entry = ns.SlashCommands.SaveTrack(item)
            if not entry then
                break
            end
            entries[#entries + 1] = entry
        end
        -- Kept as a playlist named after the list it came from.
        local browse = page.browse or {}
        local names = {
            likes = L.SC_LIST_NAME_LIKES,
            uploads = L.SC_LIST_NAME_UPLOADS,
            following = L.SC_LIST_NAME_FOLLOWING,
        }
        local name = browse.name
            or (browse.kind == "search" and string.format(L.SC_LIST_NAME_SEARCH, browse.query or ""))
            or names[browse.kind]
            or L.SC_PLAYLIST_UNNAMED
        -- Saved again from the same list, it is brought up to date.
        local source
        if browse.kind == "playlist" then
            source = module("Library").PlaylistSource("playlist", browse.playlist)
        elseif browse.kind == "search" then
            source = "search:" .. Util.Trim(browse.query or ""):lower()
        elseif browse.kind then
            source = "mine:" .. browse.kind
        end
        ns.SlashCommands.UseList(name, entries, "save", source)
        refresh(page)
    end)
    page.saveAll:SetPoint("RIGHT", page.search, "LEFT", -6, 0)
    page.saveAll:SetTip(L.SC_SAVE_ALL, L.SC_SAVE_ALL_TIP)

    page.backButton = UI.Button(panel, L.SC_BACK, 54, 22, function()
        goBack(page)
    end)
    page.backButton:SetPoint("RIGHT", page.saveAll, "LEFT", -4, 0)

    page.empty = UI.Label(panel, "small", "", "textDim")
    page.empty:SetPoint("TOPLEFT", panel, "TOPLEFT", 10, -40)
    page.empty:SetPoint("RIGHT", panel, "RIGHT", -10, 0)
    page.empty:SetWordWrap(true)
    page.empty:SetJustifyV("TOP")

    -- A line under the heading, as under a table's header.
    panel.line = panel:CreateTexture(nil, "BORDER")
    panel.line:SetColorTexture(Theme.Color("borderDim"))
    panel.line:SetHeight(1)
    panel.line:SetPoint("TOPLEFT", panel, "TOPLEFT", 1, -36)
    panel.line:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -1, -36)

    page.list = UI.List(panel, ROW, function(list)
        local row = createSongRow(list)
        row.page = page
        return row
    end, updateSongRow)
    page.list.fallbackHeight = 300
    page.list:SetPoint("TOPLEFT", panel, "TOPLEFT", 4, -40)
    page.list:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -2, 4)
    return page
end

-------------------------------------------------------------------------------
-- Redrawing
-------------------------------------------------------------------------------

local SOURCE_TITLES = { all = "MUSIC_ALL", builtin = "MUSIC_BUILTIN", saved = "MUSIC_SAVED" }

function UI.RefreshMusic(page)
    local view = module("Companion"):GetView()
    local ready = view.status == "ready"
    local onAir = canPlay()
    -- The DJ (and a co-DJ) plays and queues; a listener asks the DJ (Request).
    local Requests = module("Requests")
    local target = not onAir and Requests:Target() or nil
    page.play:SetShown(onAir)
    page.queue:SetShown(onAir)
    page.request:SetShown(not onAir)
    page.play:SetUsable(ready and onAir)
    page.queue:SetUsable(ready and onAir)
    page.request:SetUsable(ready and target ~= nil and not page.status)
    page.save:SetUsable(ready)
    page.getApp:SetShown(view.status == "helpers" or view.status == "searching")
    local asked = target and Requests:GetAsked()
    if page.status then
        page.statusLine:SetText(page.status)
    elseif not ready then
        page.statusLine:SetText(L.MUSIC_APP_NEEDED)
    elseif asked then
        page.statusLine:SetText(string.format(L.MUSIC_HINT_REQUEST_WAITING, target.djName, asked.title))
    elseif target then
        page.statusLine:SetText(string.format(L.MUSIC_HINT_REQUEST, target.djName))
    else
        page.statusLine:SetText(onAir and L.MUSIC_HINT_DJ or L.MUSIC_HINT_OFF_AIR)
    end

    -- A list of the player's SoundCloud that is no longer there (signed
    -- out, app gone) gives way to all songs.
    local list = sources()
    local known = false
    for _, entry in ipairs(list) do
        if entry.key == page.source then
            known = true
        end
    end
    if not known and not page.back then
        page.source = "all"
        page.browse, page.items, page.loading = nil, nil, false
    end
    page.sources:SetItems(list)

    local scSource = (page.source or ""):find("^sc:") ~= nil
    page.search.hint:SetText(page.source == "sc:search" and L.MUSIC_SEARCH_HINT or L.MUSIC_FILTER_HINT)
    page.backButton:SetShown(page.back ~= nil)
    page.saveAll:SetShown(scSource and not page.loading and #playableItems(page) > 0)
    -- The heading takes the room the two buttons leave.
    local rightOf = page.search
    if page.backButton:IsShown() then
        rightOf = page.backButton
    elseif page.saveAll:IsShown() then
        rightOf = page.saveAll
    end
    page.listHeader:ClearAllPoints()
    page.listHeader:SetPoint("TOPLEFT", page.panel, "TOPLEFT", 10, -12)
    page.listHeader:SetPoint("RIGHT", rightOf, "LEFT", -8, 0)

    local items, title
    if scSource then
        items = page.items or {}
        local browse = page.browse
        if browse and browse.kind == "playlist" then
            title = string.format(L.SC_LIST_TITLE_PLAYLIST, browse.name, #items)
        elseif browse then
            title = string.format(browse.title, #items)
        else
            title = L.SC_SEARCH_SOURCE
        end
        if page.loading then
            page.empty:SetText(L.SC_LOADING)
        elseif page.message and #items == 0 then
            page.empty:SetText(page.message)
        elseif not browse then
            page.empty:SetText(L.MUSIC_SEARCH_FIRST)
        else
            page.empty:SetText(#items == 0 and L.SC_EMPTY or "")
        end
    else
        items = localSongs(page.source, page.search:GetText())
        local name
        if page.source:find("^playlist:") then
            local playlist = module("Library"):GetPlaylist(tonumber(page.source:match("%d+")))
            name = playlist and playlist.name or L.PLAYLIST_ALL
        else
            name = L[SOURCE_TITLES[page.source] or "MUSIC_ALL"]
        end
        title = string.format(L.LIBRARY_TITLE_PLAYLIST, name, #items)
        if module("Library"):Count() == 0 then
            page.empty:SetText(L.LIBRARY_EMPTY)
        elseif page.source == "saved" and #items == 0 then
            page.empty:SetText(L.MUSIC_SAVED_EMPTY)
        else
            page.empty:SetText(#items == 0 and L.SC_EMPTY or "")
        end
    end
    page.listHeader:SetText(title)
    page.empty:SetShown(page.empty:GetText() ~= "")
    page.list:SetItems(items)
end

--- Shows a source of the Music page from elsewhere ("playlist:<id>").
function UI.ShowMusicSource(page, key)
    for _, entry in ipairs(sources()) do
        if entry.key == key then
            choose(page, entry)
        end
    end
end
