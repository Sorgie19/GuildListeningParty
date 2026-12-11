-- Guild Listening Party: the Music page of the main window.
--
-- The one place for every song, and for everything done with one.
--
--   * One box along the top finds things. Words filter the list shown as
--     they are typed, and Enter (or Search SoundCloud) asks SoundCloud for
--     them. A pasted SoundCloud link (a track, a playlist, somebody's
--     profile) is played, queued, saved or requested with the buttons that
--     take the search button's place.
--   * On the left, where to look: the songs on this computer (shipped with
--     the addon, or saved from SoundCloud), the playlists and, through the
--     companion app, the player's own SoundCloud.
--   * On the right, what is there. Every row carries the buttons that work
--     for the player right now (see modeOf), and a click on the row does
--     what the first of them does. The heading has the same for the whole
--     list: Play all, Queue all, Save all. While the player's fight
--     playlist is shown, every row also has a small box: where that song
--     begins when it plays as fight music.
--   * Along the bottom, a strip: what the player's station is doing, what
--     the last click did (the addon's chat lines, where the player is
--     looking), and the one button that leads on from here.
--
-- Everything SoundCloud says is shown as text and nothing else: the
-- companion app strips it, Modules/Companion.lua strips it again, and none
-- of it is ever run.

local _, ns = ...

local UI = ns.UI
local Theme = UI.Theme
local Util = ns.Util
local L = ns.L

local PAD = 16
local SIDEBAR_WIDTH = 160
local SOURCE_ROW = 22
local SONG_ROW = 24
local START_BOX_WIDTH = 56 -- a row's box for where the song begins in a fight
local FIND_WIDTH = 400
local ACTIONS_WIDTH = 190 -- the buttons beside the box: together as wide as this
local STRIP_HEIGHT = 32
local STRIP_BUTTON = 130
local NOTICE_SECONDS = 6
local NOTICE_KEY = "music.notice"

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
}

--- What the player can do with a song right now:
---   "dj"       on air: Queue adds it to the queue, Play puts it on
---   "codj"     a co-DJ of the station heard here: both go to its host
---   "request"  listening to a station that takes requests: ask its DJ
---              (the station comes back too)
---   "lineup"   off air, but may DJ: songs wait for the station to start
---   "none"     none of these: a song can only be saved
local function modeOf()
    local Booth = module("Booth")
    if Booth:IsOnAir() then
        return "dj"
    end
    if module("Crew"):IsCoDJ() then
        return "codj"
    end
    local target = module("Requests"):Target()
    if target then
        return "request", target
    end
    if Booth:CanDJ(Booth:GetRoom()) then
        return "lineup"
    end
    return "none"
end

-- The modes in which a song can be queued and played.
local PLAYS = { dj = true, codj = true, lineup = true }

local function refresh(page)
    if page:IsVisible() then
        UI.RefreshMusic(page)
    end
end

-------------------------------------------------------------------------------
-- The strip's notice: what a click just did
-------------------------------------------------------------------------------

--- Shows `text` on the strip for a few seconds.
local function note(page, text)
    if type(text) ~= "string" or text == "" or not page:IsVisible() then
        return
    end
    page.notice = text
    page.noticeUntil = ns.Compat.Uptime() + NOTICE_SECONDS
    module("Scheduler"):Debounce(NOTICE_KEY, NOTICE_SECONDS + 0.1, function()
        refresh(page)
    end)
end

--- For `seconds` from now (a moment, when not given), what the addon says
--- in chat is shown on the strip too. Bounded by time, so that a click
--- that goes wrong cannot leave it on.
local function hear(page, seconds)
    page.hearUntil = ns.Compat.Uptime() + (seconds or 0.05)
end

--- Does what a click asked for, with its chat lines on the strip.
local function act(page, action, ...)
    hear(page)
    local result = action(...)
    refresh(page)
    return result
end

-------------------------------------------------------------------------------
-- The box: words to look for, or a link
-------------------------------------------------------------------------------

local function boxText(page)
    return Util.Trim(page.find:GetText() or "")
end

--- Whether the box holds a link (to play, queue, save or request) and not
--- words (to look for).
local function isLink(text)
    local lower = text:lower()
    for _, site in ipairs({ "soundcloud.com", "youtube.com", "youtu.be" }) do
        if lower:find(site, 1, true) then
            return true
        end
    end
    return lower:find("^https?://") ~= nil
end

--- The words that narrow the list shown. Search results are not narrowed:
--- there, the box holds what was searched for.
local function filterOf(page)
    local text = boxText(page)
    if text == "" or isLink(text) or page.source == "sc:search" then
        return ""
    end
    return text:lower()
end

local function narrowed(items, filter)
    if filter == "" then
        return items
    end
    local found = {}
    for _, item in ipairs(items) do
        if ((item.title or "") .. " " .. (item.artist or "")):lower():find(filter, 1, true) then
            found[#found + 1] = item
        end
    end
    return found
end

--- What stands between the player and a search of SoundCloud: nothing
--- ("search"), signing in ("signin"), the companion app ("app"), or
--- something no button here clears ("off").
local function searchState(view)
    if view.status == "ready" then
        if view.signedIn then
            return "search"
        end
        return view.signInAvailable and "signin" or "off"
    end
    return (view.status == "helpers" or view.status == "searching") and "app" or "off"
end

-------------------------------------------------------------------------------
-- Where to look: the sidebar
-------------------------------------------------------------------------------

--- The entries of the sidebar: headings and sources.
local function sources(page)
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
    source("saved", L.MUSIC_SAVED, all - shipped)
    source("builtin", L.MUSIC_BUILTIN, shipped)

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
    local state = searchState(view)
    if view.status ~= "ready" then
        -- Not a place, but the way to one where a click can help.
        if state == "app" then
            source("sc:app", L.LINK_TITLE, nil, { action = "app" })
        else
            source("sc:app", L.MUSIC_NO_APP, nil, { dim = true })
        end
    elseif view.signedIn then
        if page.found then
            source("sc:search", L.MUSIC_SEARCH_RESULTS, page.found.items and #page.found.items or nil)
        end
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

--- The songs of a local source.
local function localSongs(key)
    local Library = module("Library")
    if key == "builtin" or key == "saved" then
        local songs = {}
        for _, track in ipairs(Library:List()) do
            if (track.remote == true) == (key == "saved") then
                songs[#songs + 1] = track
            end
        end
        return songs
    elseif key:find("^playlist:") then
        local playlist = Library:GetPlaylist(tonumber(key:match("%d+")))
        return playlist and playlist.tracks or {}
    end
    return Library:List()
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

--- Asks SoundCloud for the words in the box. The results stay in the
--- sidebar, to come back to.
local function search(page)
    local query = boxText(page)
    page.find:ClearFocus()
    if query == "" or isLink(query) then
        return false
    end
    local found = { query = query }
    page.found = found
    page.source = "sc:search"
    page.back = nil
    ask(page, { kind = "search", query = query, title = L.SC_LIST_TITLE_SEARCH }, function(answer)
        module("Companion"):Search(query, function(ok, result)
            if ok then
                found.items = result.items
            end
            answer(ok, result)
        end)
    end)
    refresh(page)
    return true
end

--- The search button: searches, or clears what stands in the way.
local function searchOrFix(page)
    local state = searchState(module("Companion"):GetView())
    if state == "app" then
        UI:ShowAppLink()
    elseif state == "signin" then
        act(page, ns.SlashCommands.SignIn)
    elseif state == "search" and not search(page) then
        -- Nothing to look for yet: the box is where it is typed.
        page.find:SetFocus()
        note(page, L.MUSIC_SEARCH_EMPTY)
        refresh(page)
    end
end

--- Picks where to look.
local function choose(page, entry)
    if entry.heading or entry.dim then
        return
    end
    if entry.action == "signin" then
        act(page, ns.SlashCommands.SignIn)
        return
    elseif entry.action == "app" then
        UI:ShowAppLink()
        return
    end
    if entry.key == "sc:search" and page.source == entry.key then
        return -- already there: a search still on its way is left alone
    end
    page.source = entry.key
    page.back = nil
    page.token = {}
    page.list.offset = 0
    page.browse, page.items, page.loading, page.message = nil, nil, false, nil
    if entry.key == "sc:search" then
        -- The results as they came, and what was searched for back in the box.
        local found = page.found or { query = "" }
        page.browse = { kind = "search", query = found.query, title = L.SC_LIST_TITLE_SEARCH }
        page.items = found.items or {}
        page.find:SetText(found.query)
    else
        page.find:SetText("")
        local sc = entry.sc
        if sc then
            ask(page, { kind = sc.kind, title = L[sc.title] }, function(answer)
                module("Companion"):RequestList(sc.kind, nil, answer)
            end)
        end
    end
    refresh(page)
end

local function openPlaylist(page, item)
    -- Remember the list the playlist was picked from, for "Back".
    page.back = { browse = page.browse, items = page.items }
    page.find:SetText("")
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
        page.find:SetText("")
        page.browse, page.items, page.loading, page.message = back.browse, back.items, false, nil
        refresh(page)
    end
end

--- Whether a row is a song that can be played here (a SoundCloud track
--- that SoundCloud lets play in full, or a song of the library).
local function usable(item)
    if item.kind == "playlist" then
        return false
    end
    return item.kind ~= "track" or item.access == "playable"
end

--- What is shown: every item of the source, those the box's words leave,
--- and whether the source is one of the player's SoundCloud.
local function shown(page)
    local sc = (page.source or ""):find("^sc:") ~= nil
    local all = sc and (page.items or {}) or localSongs(page.source)
    return all, narrowed(all, filterOf(page)), sc
end

--- The songs shown that can be played, as library entries: a SoundCloud
--- track of a list is saved to the song list first. Stops, after saying
--- why, when the song list is full.
local function entriesShown(page)
    local _, items = shown(page)
    local entries = {}
    for _, item in ipairs(items) do
        if usable(item) then
            local entry = item
            if item.kind == "track" then
                entry = ns.SlashCommands.SaveTrack(item)
                if not entry then
                    break
                end
            end
            entries[#entries + 1] = entry
        end
    end
    return entries
end

--- The playlist the list shown is, when it is one whole: its number, 0 for
--- all songs, nil for anything else (a part of a list is queued instead).
local function playlistShown(page)
    if filterOf(page) ~= "" then
        return nil
    end
    if page.source == "all" then
        return 0
    end
    local id = page.source:find("^playlist:") and tonumber(page.source:match("%d+"))
    return id and module("Library"):GetPlaylist(id) and id or nil
end

--- What a list of the player's SoundCloud is called as a saved playlist,
--- and where it came from (so that saving it again brings it up to date).
local function listIdentity(page)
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
    local source
    if browse.kind == "playlist" then
        source = module("Library").PlaylistSource("playlist", browse.playlist)
    elseif browse.kind == "search" then
        source = "search:" .. Util.Trim(browse.query or ""):lower()
    elseif browse.kind then
        source = "mine:" .. browse.kind
    end
    return name, source
end

--- Play all, Queue all and Save all: the whole list shown.
local function useAll(page, action)
    local _, _, sc = shown(page)
    local entries = entriesShown(page)
    if #entries == 0 then
        return
    end
    local whole = filterOf(page) == ""
    if sc and whole and action ~= "queue" then
        -- A whole list of SoundCloud's is kept as a playlist (and played
        -- as one). Queueing leaves no playlist behind.
        local name, source = listIdentity(page)
        ns.SlashCommands.UseList(name, entries, action, source)
    elseif action == "save" then
        say(L.MUSIC_MSG_SAVED_COUNT, #entries)
    elseif action == "queue" then
        ns.SlashCommands.QueueAll(entries)
    else
        ns.SlashCommands.PlayAll(entries, playlistShown(page))
    end
end

-------------------------------------------------------------------------------
-- A song's buttons
-------------------------------------------------------------------------------

local function isSaved(item)
    local Library = module("Library")
    return Library:Get(Library.RemoteId(item.scId)) ~= nil
end

--- The library entry of a row's song: itself, or a SoundCloud track of a
--- list, saved to the song list first. Nil, after saying why, for a track
--- that cannot be played here or a song list that is full.
local function entryOf(item)
    if item.kind ~= "track" then
        return item
    end
    if item.access ~= "playable" then
        say(item.access == "preview" and L.SC_MSG_PREVIEW or L.SC_MSG_BLOCKED)
        return nil
    end
    return ns.SlashCommands.SaveTrack(item)
end

local ACTIONS = {}

function ACTIONS.queue(_, item)
    local entry = entryOf(item)
    if entry then
        ns.SlashCommands.QueueSong(entry.id)
    end
end

function ACTIONS.play(page, item)
    local entry = entryOf(item)
    if not entry then
        return
    end
    if page.mode == "lineup" then
        -- Off air: the player is asked whether to start their station.
        ns.SlashCommands.StartWith(entry.id)
    else
        ns.SlashCommands.PlaySong(entry.id)
    end
end

function ACTIONS.request(_, item)
    -- A track of a list and a saved track carry the same four things.
    ns.SlashCommands.RequestTrack(item)
end

function ACTIONS.save(_, item)
    local entry = entryOf(item)
    if entry then
        say(L.SC_MSG_SAVED, entry.title)
    end
end

function ACTIONS.remove(_, item)
    if item.remote and not item.kind and module("Library"):RemoveRemote(item.id) then
        say(L.MUSIC_MSG_REMOVED, item.title)
    end
end

-- How each button of a row looks. Their tooltips say what they do for the
-- player as things stand (ROW_TIPS).
local ROW_BUTTONS = {
    queue = { text = "SC_QUEUE", width = 50 },
    play = { text = "SC_PLAY", width = 38 },
    request = { text = "SC_REQUEST", width = 60 },
    save = { text = "SC_SAVE", width = 42 },
    remove = { glyph = "close", width = 20 },
}
local ROW_BUTTON_ORDER = { "queue", "play", "request", "save", "remove" }

local ROW_TIPS = {
    queue = { dj = "MUSIC_TIP_QUEUE_DJ", codj = "MUSIC_TIP_QUEUE_CODJ", lineup = "MUSIC_TIP_QUEUE_LINEUP" },
    play = { dj = "MUSIC_TIP_PLAY_DJ", codj = "MUSIC_TIP_PLAY_CODJ", lineup = "MUSIC_TIP_PLAY_LINEUP" },
    request = { request = "MUSIC_TIP_REQUEST" },
}

-- What a click on the row itself does, in its tooltip.
local ROW_CLICK_TIPS = {
    queue = { dj = "MUSIC_ROW_TIP_DJ", codj = "MUSIC_ROW_TIP_CODJ", lineup = "MUSIC_ROW_TIP_LINEUP" },
    request = { request = "MUSIC_ROW_TIP_REQUEST" },
    save = { none = "MUSIC_ROW_TIP_SAVE" },
}

--- The buttons the rows of the list shown have room for, in order: the
--- same for every row, so that what stands before them lines up. `sc`
--- says the list is one of the player's SoundCloud.
local function columnsFor(page, sc)
    local names = {}
    if PLAYS[page.mode] then
        names[1], names[2] = "queue", "play"
    elseif page.mode == "request" then
        names[1] = "request"
    end
    if sc then
        names[#names + 1] = "save"
    elseif page.source == "saved" then
        -- Taking a saved track off the list is done where only those are.
        names[#names + 1] = "remove"
    end
    return names
end

--- Whether a row has the button `name` of its list's columns.
local function offers(name, item)
    if not usable(item) then
        return false
    end
    if name == "request" then
        -- Only a SoundCloud track can be asked for: the DJ's copy has no
        -- other way to get a song it does not hold.
        return item.kind == "track" or item.remote == true
    elseif name == "save" then
        return not isSaved(item)
    elseif name == "remove" then
        return item.remote == true
    end
    return true
end

--- Why a click on a row does nothing, for the strip.
local function whyNot(page, item)
    if item.kind == "track" and item.access ~= "playable" then
        return item.access == "preview" and L.SC_MSG_PREVIEW or L.SC_MSG_BLOCKED
    end
    if page.mode == "request" then
        return L.MUSIC_MSG_REQUEST_BUILTIN
    end
    if item.kind == "track" then
        return L.MUSIC_MSG_ALREADY_SAVED
    end
    return L.MUSIC_STRIP_NONE
end

-------------------------------------------------------------------------------
-- Where a song begins as fight music: the box on the fight playlist's rows
-------------------------------------------------------------------------------

--- Whether the list shown is the player's fight playlist.
local function fightListShown(page)
    local playlist = module("Library"):GetPlaylist(ns.Settings:Get("fightPlaylist"))
    return playlist ~= nil and page.source == "playlist:" .. playlist.id
end

--- Keeps what a row's box says: the time the song numbered `id` begins at
--- when it plays as fight music, or its start for an empty box. Says what
--- was kept, or why nothing was.
local function keepFightStart(id, text)
    local Library = module("Library")
    local track = Library:Get(id)
    if not track then
        return
    end
    text = Util.Trim(text or "")
    local position = text == "" and 0 or Util.ParseDuration(text)
    if not position then
        say(L.JUMP_MSG_BAD)
        return
    end
    local before = Library:FightStart(id)
    local at, why = Library:SetFightStart(id, position)
    if not at then
        if why == "past" then
            say(L.JUMP_MSG_PAST_END, Util.FormatDuration(track.seconds))
        elseif why == "fixed" then
            say(L.FIGHT_START_MSG_FIXED, track.title)
        elseif why == "full" then
            say(L.FIGHT_START_MSG_FULL)
        end
    elseif at ~= position then
        -- A built-in song begins at its ten-second pieces only.
        say(L.FIGHT_START_MSG_NEAREST, track.title, Util.FormatDuration(at))
    elseif at ~= before then
        if at == 0 then
            say(L.FIGHT_START_MSG_CLEARED, track.title)
        else
            say(L.FIGHT_START_MSG_SET, track.title, Util.FormatDuration(at))
        end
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
        local entry = self.item
        paint(self, entry and not entry.heading and not entry.dim)
        if entry and entry.action == "app" then
            UI.ShowTooltip(self, L.WELCOME_GET_APP, L.WELCOME_GET_APP_TIP)
        elseif entry and entry.action == "signin" then
            UI.ShowTooltip(self, L.MUSIC_SIGN_IN, L.SC_SIGN_IN_TIP)
        elseif entry and entry.dim then
            UI.ShowTooltip(self, entry.text, L.MUSIC_APP_NEEDED)
        end
    end)
    row:SetScript("OnLeave", function(self)
        paint(self, false)
        UI.HideTooltip()
    end)
    row.Paint = paint
    return row
end

local function updateSourceRow(row, entry)
    row.item = entry
    row.selected = not entry.heading and row.page.source == entry.key
    row:Paint(false)
    -- The count stands at the edge unless the x does.
    row.count:ClearAllPoints()
    if entry.removable then
        row.count:SetPoint("RIGHT", row.remove, "LEFT", -4, 0)
    else
        row.count:SetPoint("RIGHT", row, "RIGHT", -6, 0)
    end
    row.label:ClearAllPoints()
    row.label:SetPoint("LEFT", row, "LEFT", entry.heading and 6 or 12, entry.heading and -3 or 0)
    row.label:SetPoint("RIGHT", row.count, "LEFT", -4, 0)
    row.label:SetText(entry.heading and entry.text:upper() or entry.text)
    local color = "text"
    if entry.heading then
        color = "textFaint"
    elseif entry.dim then
        color = "locked"
    elseif row.selected or entry.action then
        color = "accent" -- where the player is, or a way on
    end
    row.label:SetTextColor(Theme.Color(color))
    row.count:SetText(entry.count and tostring(entry.count) or "")
    row.remove:SetShown(entry.removable == true)
end

local function createSongRow(list)
    local row = CreateFrame("Button", nil, list)
    row.fill = UI.Fill(row, "BACKGROUND", "panelHover", 0)
    row:RegisterForClicks("LeftButtonUp")

    row.buttons = {}
    for _, name in ipairs(ROW_BUTTON_ORDER) do
        local look = ROW_BUTTONS[name]
        local button = UI.Button(row, look.text and L[look.text] or "", look.width, 18, function()
            if row.item then
                act(row.page, ACTIONS[name], row.page, row.item)
            end
        end)
        if look.glyph then
            button:SetStyle("ghost"):SetGlyph(look.glyph, 10)
            button:SetTip(L.LIBRARY_REMOVE_TIP)
        else
            button:SetStyle("outline")
            button:SetTip(L[look.text], function()
                local key = ROW_TIPS[name] and ROW_TIPS[name][row.page.mode]
                return key and L[key] or L.SC_SAVE_TIP
            end)
        end
        button:SetPoint("RIGHT", row, "RIGHT", -2, 0)
        button:Hide()
        row.buttons[name] = button
    end

    -- One of the player's SoundCloud playlists opens: an arrow says so.
    row.open = UI.Glyph(row, "right", 10, "textFaint")
    row.open:SetPoint("RIGHT", row, "RIGHT", -6, 0)
    row.open:Hide()

    -- A track that is in the song list already: said where Save would be.
    row.saved = UI.Label(row, "small", L.SC_SAVED, "accent")
    row.saved:SetWidth(ROW_BUTTONS.save.width)
    row.saved:SetJustifyH("CENTER")
    row.saved:Hide()

    row.info = UI.Label(row, "small", "", "textFaint")
    row.info:SetPoint("RIGHT", row, "RIGHT", -6, 0)
    row.info:SetJustifyH("RIGHT")

    -- On the player's fight playlist: where the song begins in a fight.
    -- Enter keeps what was typed, and so does leaving the box; Escape
    -- brings back what it said.
    local start = UI.TextBox(row, START_BOX_WIDTH, 9, L.FIGHT_START_HINT)
    start:SetHeight(18)
    start:SetTextInsets(6, 6, 0, 0)
    start:Hide()
    row.start = start
    local focusGained = start:GetScript("OnEditFocusGained")
    start:SetScript("OnEditFocusGained", function(self)
        focusGained(self)
        self.songId = row.item and row.item.id or nil
        self.dropped = nil
    end)
    start:SetScript("OnEnterPressed", function(self)
        self:ClearFocus() -- keeps it, through OnEditFocusLost
    end)
    start:SetScript("OnEscapePressed", function(self)
        self.dropped = "escape"
        self:ClearFocus()
    end)
    local focusLost = start:GetScript("OnEditFocusLost")
    start:SetScript("OnEditFocusLost", function(self)
        focusLost(self)
        local id, dropped = self.songId, self.dropped
        self.songId, self.dropped = nil, nil
        if dropped == "reused" then
            return -- the row is being drawn for another song
        end
        if id and not dropped then
            act(row.page, keepFightStart, id, self:GetText())
        else
            refresh(row.page)
        end
    end)
    start:SetScript("OnEnter", function(self)
        local item = row.item
        local lines = { L.FIGHT_START_TIP }
        if item and not item.remote then
            lines[#lines + 1] = L.FIGHT_START_TIP_BUILTIN
        end
        UI.ShowTooltip(self, L.FIGHT_START_TIP_TITLE, lines)
    end)
    start:SetScript("OnLeave", function()
        UI.HideTooltip()
    end)

    -- The song's colour, as on its cover tile on Now Playing.
    row.cover = UI.Cover(row, 14)
    row.cover:SetPoint("LEFT", row, "LEFT", 6, 0)

    row.title = UI.Label(row, "small", "")
    row.title:SetPoint("LEFT", row.cover, "RIGHT", 8, 0)
    row.title:SetPoint("RIGHT", row.info, "LEFT", -8, 0)
    row.title:SetWordWrap(false)

    row:SetScript("OnClick", function(self)
        local item = self.item
        if not item then
            return
        end
        local page = self.page
        if item.kind == "playlist" then
            UI.ClickSound(true)
            openPlaylist(page, item)
        elseif self.default then
            UI.ClickSound(true)
            act(page, ACTIONS[self.default], page, item)
        else
            note(page, whyNot(page, item))
            refresh(page)
        end
    end)
    row:SetScript("OnEnter", function(self)
        local r, g, b = Theme.Color("panelHover")
        self.fill:SetColorTexture(r, g, b, 0.7)
        local item = self.item
        if item then
            local page = self.page
            local lines = {}
            if item.artist and item.artist ~= "" then
                lines[#lines + 1] = item.artist
            end
            if item.kind == "playlist" then
                lines[#lines + 1] = L.SC_ROW_TIP_PLAYLIST
            elseif self.default and ROW_CLICK_TIPS[self.default][page.mode] then
                lines[#lines + 1] = L[ROW_CLICK_TIPS[self.default][page.mode]]
            else
                lines[#lines + 1] = whyNot(page, item)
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
    local page = row.page
    local Library = module("Library")
    local sc = item.kind == "track"

    -- The list's columns of buttons, from the right edge inwards, and the
    -- words before them. A click on the row stands for the first button it
    -- has (never for taking a track off the list).
    local columns = item.kind == "playlist" and {} or page.columns
    local wanted = {}
    local edge = -2
    row.default = nil
    row.saved:Hide()
    for index = #columns, 1, -1 do
        local name = columns[index]
        local button = row.buttons[name]
        button:ClearAllPoints()
        button:SetPoint("RIGHT", row, "RIGHT", edge, 0)
        if offers(name, item) then
            wanted[name] = true
            if name ~= "remove" then
                row.default = name
            end
        elseif name == "save" and usable(item) then
            row.saved:ClearAllPoints()
            row.saved:SetPoint("RIGHT", row, "RIGHT", edge, 0)
            row.saved:Show()
        end
        edge = edge - ROW_BUTTONS[name].width - 3
    end
    for name, button in pairs(row.buttons) do
        button:SetShown(wanted[name] == true)
    end
    -- On the player's fight playlist: the box for where the song begins in
    -- a fight, between the song's length and the buttons.
    local start = row.start
    local fightStart = page.fightList == true and not sc and item.kind ~= "playlist"
    if start:HasFocus() and (not fightStart or start.songId ~= item.id) then
        -- The row shows another song now: what was being typed is dropped.
        start.dropped = "reused"
        start:ClearFocus()
    end
    start:SetShown(fightStart)
    if fightStart then
        start:ClearAllPoints()
        start:SetPoint("RIGHT", row, "RIGHT", edge - 4, 0)
        edge = edge - START_BOX_WIDTH - 6
        if not start:HasFocus() then
            local at = Library:FightStart(item.id)
            start:SetText(at > 0 and Util.FormatDuration(at) or "")
        end
    end
    row.open:SetShown(item.kind == "playlist")
    if item.kind == "playlist" then
        edge = edge - 16
    end
    row.info:ClearAllPoints()
    row.info:SetPoint("RIGHT", row, "RIGHT", edge - 4, 0)

    if item.kind == "playlist" then
        -- One of the player's SoundCloud playlists: a click opens it.
        row.cover:SetTrack(nil)
        row.title:SetText(item.title)
        row.title:SetTextColor(Theme.Color("heading"))
        row.info:SetText(string.format(L.MUSIC_TRACKS, item.count))
        return
    end

    local id = sc and Library.RemoteId(item.scId) or item.id
    row.cover:SetTrack(id)
    local text = item.title
    if item.artist ~= "" then
        text = text .. "  " .. Theme.Colorize(item.artist, "textDim")
    end
    if not sc and item.remote then
        -- Where a saved track plays from: SoundCloud, or (a video) YouTube.
        local from = item.video and L.LIBRARY_YOUTUBE or L.LIBRARY_SOUNDCLOUD
        text = Theme.Colorize(from, "textFaint") .. " " .. text
    end
    local color = "text"
    local info = Util.FormatDuration(item.duration)
    if sc and item.access == "blocked" then
        info, color = L.SC_BLOCKED, "locked"
    elseif sc and item.access == "preview" then
        info, color = L.SC_PREVIEW, "textDim"
    else
        -- Where the song stands: on now, waiting in the queue, asked for.
        local mark
        if page.nowId == id then
            mark, color = L.MUSIC_MARK_NOW, "accent"
        elseif page.queued[id] then
            mark = L.MUSIC_MARK_QUEUED
        elseif page.askedId == id then
            mark = L.MUSIC_MARK_ASKED
        end
        if mark then
            info = Theme.Colorize(mark, "accent") .. "  " .. info
        end
    end
    row.title:SetText(text)
    row.title:SetTextColor(Theme.Color(color))
    row.info:SetText(info)
end

-------------------------------------------------------------------------------
-- Building
-------------------------------------------------------------------------------

-- The strip's button: where the player goes on from here.
local STRIP_BUTTONS = {
    start = {
        label = "BOOTH_START_STATION",
        tip = "MUSIC_STRIP_START_TIP",
        run = function(page)
            act(page, ns.SlashCommands.ToggleAir)
        end,
    },
    station = {
        label = "TAB_DJ",
        tip = "MUSIC_STRIP_STATION_TIP",
        run = function()
            UI:ShowPage("dj")
        end,
    },
    app = {
        label = "WELCOME_GET_APP",
        tip = "WELCOME_GET_APP_TIP",
        run = function()
            UI:ShowAppLink()
        end,
    },
}

local function buildFind(page)
    page.find = UI.TextBox(page, FIND_WIDTH, ns.Constants.URL_MAX_BYTES, L.MUSIC_FIND_HINT)
    page.find:SetHeight(24)
    page.find:SetTextInsets(8, 26, 0, 0)
    page.find:SetPoint("TOPLEFT", page, "TOPLEFT", PAD, -14)
    page.find:SetScript("OnEnter", function(self)
        UI.ShowTooltip(
            self,
            L.MUSIC_FIND_TITLE,
            { L.MUSIC_FIND_TIP_WORDS, L.MUSIC_FIND_TIP_LINK, L.MUSIC_FIND_TIP_TIME }
        )
    end)
    page.find:SetScript("OnLeave", function()
        UI.HideTooltip()
    end)
    page.find.onChange = function()
        page.list.offset = 0
        refresh(page)
    end

    -- Empties the box, and with it the list's narrowing.
    page.clear = UI.Button(page.find, "", 18, 18, function()
        page.find:SetText("")
        page.find:ClearFocus()
    end)
    page.clear:SetStyle("ghost"):SetGlyph("close", 9)
    page.clear:SetPoint("RIGHT", page.find, "RIGHT", -3, 0)
    page.clear:SetTip(L.MUSIC_CLEAR, L.MUSIC_CLEAR_TIP)
    page.clear:Hide()

    page.searchButton = UI.Button(page, L.SC_SEARCH_SOURCE, ACTIONS_WIDTH, 24, function()
        searchOrFix(page)
    end)
    page.searchButton:SetPoint("LEFT", page.find, "RIGHT", 6, 0)
    page.searchButton:SetTip(function()
        return page.searchButton.label:GetText()
    end, function()
        local state = searchState(module("Companion"):GetView())
        if state == "app" then
            return L.WELCOME_GET_APP_TIP
        elseif state == "signin" then
            return L.SC_SIGN_IN_TIP
        end
        return state == "search" and L.MUSIC_SEARCH_TIP or L.SC_SIGNIN_UNAVAILABLE
    end)

    -- A link in the box: what to do with it. The companion app looks it up.
    local function useLink(action)
        local text = page.find:GetText() or ""
        page.find:ClearFocus()
        page.status = L.SC_MSG_WORKING
        hear(page, ns.Constants.RESOLVE_TIMEOUT + 1)
        local function done(ok)
            page.status = nil
            page.hearUntil = nil
            if ok then
                page.find:SetText("")
            end
            refresh(page)
        end
        local sent
        if action == "request" then
            sent = ns.SlashCommands.Request(text, done)
        else
            -- A long playlist comes in parts: the strip says how far it is.
            sent = ns.SlashCommands.UseLink(text, action, done, function(count)
                if page.status then
                    page.status = string.format(L.SC_MSG_WORKING_COUNT, count)
                    hear(page, ns.Constants.RESOLVE_TIMEOUT + 1)
                    refresh(page)
                end
            end)
        end
        if not sent then
            page.status = nil
        end
        refresh(page)
    end

    page.play = UI.Button(page, L.SC_PLAY, 58, 24, function()
        useLink("play")
    end)
    page.play:SetStyle("primary")
    page.play:SetPoint("LEFT", page.find, "RIGHT", 6, 0)
    page.play:SetTip(L.SC_PLAY, function()
        return page.mode == "lineup" and L.MUSIC_TIP_PLAY_LINEUP or L.SC_PLAY_TIP
    end)
    page.queue = UI.Button(page, L.SC_QUEUE, 62, 24, function()
        useLink("queue")
    end)
    page.queue:SetPoint("LEFT", page.play, "RIGHT", 4, 0)
    page.queue:SetTip(L.SC_QUEUE, function()
        return page.mode == "lineup" and L.MUSIC_TIP_QUEUE_LINEUP or L.SC_QUEUE_TIP
    end)
    -- A listener asks the station's DJ for the track instead.
    page.request = UI.Button(page, L.SC_REQUEST, 124, 24, function()
        useLink("request")
    end)
    page.request:SetStyle("primary")
    page.request:SetPoint("LEFT", page.find, "RIGHT", 6, 0)
    page.request:SetTip(L.SC_REQUEST, L.SC_REQUEST_TIP)
    page.save = UI.Button(page, L.SC_SAVE, 62, 24, function()
        useLink("save")
    end)
    page.save:SetTip(L.SC_SAVE, L.SC_SAVE_TIP)

    page.find:SetScript("OnEnterPressed", function(self)
        local text = boxText(page)
        if text == "" then
            self:ClearFocus()
        elseif not isLink(text) then
            -- Words: SoundCloud is asked when it can be; the list stays
            -- narrowed either way.
            if searchState(module("Companion"):GetView()) == "search" then
                search(page)
            else
                self:ClearFocus()
            end
        elseif PLAYS[page.mode] then
            useLink("play")
        else
            useLink(page.mode == "request" and "request" or "save")
        end
    end)
end

local function buildStrip(page)
    local strip = UI.Box(page)
    strip:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", PAD, 14)
    strip:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -PAD, 14)
    strip:SetHeight(STRIP_HEIGHT)

    -- A square marker: the accent while the player's songs reach somebody.
    strip.dot = strip:CreateTexture(nil, "ARTWORK")
    strip.dot:SetSize(8, 8)
    strip.dot:SetPoint("LEFT", strip, "LEFT", 12, 0)
    strip.dot:SetColorTexture(Theme.Color("textFaint"))

    strip.button = UI.Button(strip, "", STRIP_BUTTON, 22, function()
        local action = STRIP_BUTTONS[strip.action or ""]
        if action then
            action.run(page)
        end
    end)
    strip.button:SetPoint("RIGHT", strip, "RIGHT", -5, 0)
    strip.button:SetTip(function()
        local action = STRIP_BUTTONS[strip.action or ""]
        return action and L[action.label] or nil
    end, function()
        local action = STRIP_BUTTONS[strip.action or ""]
        return action and L[action.tip] or nil
    end)

    strip.text = UI.Label(strip, "small", "", "textDim")
    strip.text:SetPoint("LEFT", strip.dot, "RIGHT", 8, 0)
    strip.text:SetPoint("RIGHT", strip.button, "LEFT", -10, 0)
    strip.text:SetWordWrap(false)
    return strip
end

function UI.BuildMusic(page)
    page.source = "all"
    page.mode = "none"
    page.queued = {}
    page.columns = {}

    buildFind(page)
    page.strip = buildStrip(page)
    local bottom = 14 + STRIP_HEIGHT + 8

    -- Where to look.
    page.sidebar = UI.Box(page)
    page.sidebar:SetPoint("TOPLEFT", page, "TOPLEFT", PAD, -48)
    page.sidebar:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", PAD, bottom)
    page.sidebar:SetWidth(SIDEBAR_WIDTH)
    page.sources = UI.List(page.sidebar, SOURCE_ROW, function(list)
        local row = createSourceRow(list)
        row.page = page
        return row
    end, updateSourceRow)
    page.sources.fallbackHeight = 300
    page.sources:SetPoint("TOPLEFT", page.sidebar, "TOPLEFT", 2, -6)
    page.sources:SetPoint("BOTTOMRIGHT", page.sidebar, "BOTTOMRIGHT", -2, 6)

    -- What is there.
    local panel = UI.Box(page)
    panel:SetPoint("TOPLEFT", page.sidebar, "TOPRIGHT", 10, 0)
    panel:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -PAD, bottom)
    page.panel = panel

    page.backButton = UI.Button(panel, L.SC_BACK, 48, 22, function()
        goBack(page)
    end)
    page.backButton:SetPoint("TOPLEFT", panel, "TOPLEFT", 6, -6)
    page.backButton:SetTip(L.SC_BACK, L.SC_BACK_TIP)

    -- The whole list at once, from the right: Play all, Queue all, Save all.
    page.saveAll = UI.Button(panel, L.SC_SAVE_ALL, 64, 22, function()
        act(page, useAll, page, "save")
    end)
    page.saveAll:SetTip(L.SC_SAVE_ALL, L.SC_SAVE_ALL_TIP)
    page.queueAll = UI.Button(panel, L.MUSIC_QUEUE_ALL, 72, 22, function()
        act(page, useAll, page, "queue")
    end)
    page.queueAll:SetTip(L.MUSIC_QUEUE_ALL, function()
        return page.mode == "lineup" and L.MUSIC_QUEUE_ALL_TIP_LINEUP or L.MUSIC_QUEUE_ALL_TIP
    end)
    page.playAll = UI.Button(panel, L.MUSIC_PLAY_ALL, 62, 22, function()
        act(page, useAll, page, "play")
    end)
    page.playAll:SetTip(L.MUSIC_PLAY_ALL, function()
        return page.mode == "lineup" and L.MUSIC_PLAY_ALL_TIP_LINEUP or L.MUSIC_PLAY_ALL_TIP
    end)

    page.listHeader = UI.Label(panel, "header", "", "heading")
    page.listHeader:SetWordWrap(false)

    page.empty = UI.Label(panel, "small", "", "textDim")
    page.empty:SetPoint("TOPLEFT", panel, "TOPLEFT", 12, -50)
    page.empty:SetPoint("RIGHT", panel, "RIGHT", -12, 0)
    page.empty:SetWordWrap(true)
    page.empty:SetJustifyV("TOP")

    -- Nothing of the player's own matches: SoundCloud may have it.
    page.emptySearch = UI.Button(panel, L.MUSIC_SEARCH_FOR_IT, 170, 22, function()
        search(page)
    end)
    page.emptySearch:SetStyle("primary")
    page.emptySearch:SetPoint("TOPLEFT", panel, "TOPLEFT", 12, -78)
    page.emptySearch:SetTip(L.SC_SEARCH_SOURCE, L.MUSIC_SEARCH_TIP)
    page.emptySearch:Hide()

    -- A line under the heading, as under a table's header.
    panel.line = panel:CreateTexture(nil, "BORDER")
    panel.line:SetColorTexture(Theme.Color("borderDim"))
    panel.line:SetHeight(1)
    panel.line:SetPoint("TOPLEFT", panel, "TOPLEFT", 1, -34)
    panel.line:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -1, -34)

    page.list = UI.List(panel, SONG_ROW, function(list)
        local row = createSongRow(list)
        row.page = page
        return row
    end, updateSongRow)
    page.list.fallbackHeight = 264
    page.list:SetPoint("TOPLEFT", panel, "TOPLEFT", 4, -38)
    page.list:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -2, 4)

    -- What the addon says in chat about a click made here is shown on the
    -- strip too (see hear).
    ns.Logger.echo = function(text)
        if page.hearUntil and ns.Compat.Uptime() <= page.hearUntil then
            note(page, text)
        end
    end
    return page
end

-------------------------------------------------------------------------------
-- Redrawing
-------------------------------------------------------------------------------

local SOURCE_TITLES = { all = "MUSIC_ALL", builtin = "MUSIC_BUILTIN", saved = "MUSIC_SAVED" }
local SEARCH_LABELS = { search = "SC_SEARCH_SOURCE", signin = "MUSIC_SIGN_IN_TO_SEARCH", app = "WELCOME_GET_APP" }

--- The buttons beside the box: for a link what to do with it, otherwise
--- the search.
local function refreshFind(page, view, mode)
    local text = boxText(page)
    local link = isLink(text)
    local plays = PLAYS[mode] == true
    local ready = view.status == "ready" and not page.status
    page.clear:SetShown(text ~= "")
    page.searchButton:SetShown(not link)
    page.play:SetShown(link and plays)
    page.queue:SetShown(link and plays)
    page.request:SetShown(link and mode == "request")
    page.save:SetShown(link)
    for _, button in ipairs({ page.play, page.queue, page.request, page.save }) do
        button:SetUsable(ready)
    end
    -- Save stands after the others, or alone across their room.
    page.save:ClearAllPoints()
    if plays then
        page.save:SetPoint("LEFT", page.queue, "RIGHT", 4, 0)
    elseif mode == "request" then
        page.save:SetPoint("LEFT", page.request, "RIGHT", 4, 0)
    else
        page.save:SetPoint("LEFT", page.find, "RIGHT", 6, 0)
    end
    page.save:SetWidth((plays or mode == "request") and 62 or ACTIONS_WIDTH)
    page.save:SetStyle((plays or mode == "request") and "secondary" or "primary")

    local state = searchState(view)
    page.searchButton:SetLabel(L[SEARCH_LABELS[state] or "SC_SEARCH_SOURCE"])
    page.searchButton:SetUsable(state ~= "off")
    -- With words in the box, searching is the next thing to do.
    page.searchButton:SetStyle(state ~= "off" and text ~= "" and "primary" or "secondary")
    return state, link
end

--- The strip: what the player's station is doing, or what a click did.
local function refreshStrip(page, view, mode, target, link, station)
    local strip = page.strip
    local booth = module("Booth"):GetView()
    local text, color, dot, action = L.MUSIC_STRIP_NONE, "textDim", "textFaint", "station"
    local emphasis = false
    local function bright(value)
        return Theme.Colorize(value, "text")
    end
    if mode == "dj" then
        dot = "accent"
        local now = booth.trackId ~= 0 and module("Library"):Get(booth.trackId)
        if now then
            text = string.format(L.MUSIC_STRIP_NOW, bright(now.title))
            if booth.next then
                text = text .. "   " .. string.format(L.MUSIC_STRIP_NEXT, bright(booth.next.title))
            end
        else
            text = L.MUSIC_STRIP_SILENT
        end
        if #booth.queue > 0 then
            text = text .. "   " .. string.format(L.MUSIC_STRIP_QUEUE, #booth.queue)
        end
    elseif mode == "codj" then
        dot = "accent"
        text = string.format(L.MUSIC_STRIP_CODJ, bright(station.djName or "?"))
    elseif mode == "request" then
        local asked = module("Requests"):GetAsked()
        if asked then
            text = string.format(L.MUSIC_HINT_REQUEST_WAITING, target.djName, bright(asked.title))
        else
            text = string.format(L.MUSIC_HINT_REQUEST, target.djName)
        end
        action = nil
    elseif mode == "lineup" then
        action = "start"
        if booth.checking then
            text = L.BOOTH_MSG_CHECKING
        elseif booth.full then
            -- The button cannot be used: say why.
            text, color = L.BOOTH_NEXT_FULL, "warn"
        elseif #booth.queue > 0 then
            text = string.format(L.MUSIC_STRIP_LINED_UP, #booth.queue, bright(booth.queue[1].title))
            emphasis = true
        else
            text = L.MUSIC_STRIP_OFF_AIR
        end
    end
    -- A link that cannot be looked up: say what is missing, offer the way.
    if link and view.status ~= "ready" then
        text, color = L.MUSIC_APP_NEEDED, "warn"
        if searchState(view) == "app" then
            action = "app"
        end
    elseif link then
        -- A link with a time in it: say that it was understood, before the
        -- player picks what to do with it.
        local offset = Util.LinkStart(boxText(page))
        if offset then
            text, color = string.format(L.MUSIC_LINK_STARTS_AT, bright(Util.FormatDuration(offset))), "textDim"
        end
    elseif fightListShown(page) then
        -- The fight playlist: what the boxes on its rows are for.
        text, color = L.MUSIC_STRIP_FIGHT_LIST, "textDim"
    end
    if page.status then
        text, color = page.status, "text"
    elseif page.notice and ns.Compat.Uptime() < (page.noticeUntil or 0) then
        text, color = page.notice, "text"
    else
        page.notice = nil
    end
    strip.text:SetText(text)
    strip.text:SetTextColor(Theme.Color(color))
    strip.dot:SetColorTexture(Theme.Color(dot))

    strip.action = action
    strip.button:SetShown(action ~= nil)
    strip.text:ClearAllPoints()
    strip.text:SetPoint("LEFT", strip.dot, "RIGHT", 8, 0)
    if action then
        strip.button:SetLabel(L[STRIP_BUTTONS[action].label])
        strip.button:SetStyle((emphasis or action == "app") and "primary" or "secondary")
        strip.button:SetUsable(action ~= "start" or (not booth.checking and not booth.full))
        strip.text:SetPoint("RIGHT", strip.button, "LEFT", -10, 0)
    else
        strip.text:SetPoint("RIGHT", strip, "RIGHT", -10, 0)
    end
end

--- Which songs are on, waiting and asked for: each row says so.
local function refreshMarks(page, mode, station)
    page.nowId = station.status ~= "offair" and station.trackId ~= 0 and station.trackId or nil
    page.queued = {}
    if mode == "codj" then
        for _, entry in ipairs(station.upnext or {}) do
            page.queued[entry.track] = true
        end
    elseif mode == "dj" or mode == "lineup" then
        for _, track in ipairs(module("Booth"):GetView().queue) do
            page.queued[track.id] = true
        end
    end
    local asked = mode == "request" and module("Requests"):GetAsked()
    page.askedId = asked and asked.track or nil
end

function UI.RefreshMusic(page)
    local view = module("Companion"):GetView()
    local mode, target = modeOf()
    page.mode = mode
    -- As the station heard here is now: a click redraws the page before
    -- the window's own view of it is renewed.
    local station = module("Station"):GetView()
    refreshMarks(page, mode, station)
    local state, link = refreshFind(page, view, mode)
    refreshStrip(page, view, mode, target, link, station)

    -- A list of the player's SoundCloud that is no longer there (signed
    -- out, app gone) gives way to all songs.
    local list = sources(page)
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

    local all, items, sc = shown(page)
    page.columns = columnsFor(page, sc)
    -- The player's fight playlist: its rows say where each song begins.
    page.fightList = not sc and fightListShown(page)
    local filter = filterOf(page)
    local songs = 0
    for _, item in ipairs(items) do
        if usable(item) then
            songs = songs + 1
        end
    end

    -- The heading, between Back and the buttons for the whole list.
    local settled = not (sc and page.loading)
    page.backButton:SetShown(page.back ~= nil)
    page.saveAll:SetShown(sc and settled and songs > 0)
    page.queueAll:SetShown((mode == "dj" or mode == "lineup") and settled and songs > 0)
    page.playAll:SetShown(page.queueAll:IsShown())
    local edge = -6
    local leftmost
    for _, button in ipairs({ page.saveAll, page.queueAll, page.playAll }) do
        if button:IsShown() then
            button:ClearAllPoints()
            button:SetPoint("TOPRIGHT", page.panel, "TOPRIGHT", edge, -6)
            edge = edge - button:GetWidth() - 4
            leftmost = button
        end
    end
    page.listHeader:ClearAllPoints()
    page.listHeader:SetPoint("TOPLEFT", page.panel, "TOPLEFT", page.back and 62 or 10, -11)
    if leftmost then
        page.listHeader:SetPoint("RIGHT", leftmost, "LEFT", -8, 0)
    else
        page.listHeader:SetPoint("RIGHT", page.panel, "RIGHT", -10, 0)
    end

    local title, empty = "", ""
    if sc then
        local browse = page.browse
        if browse and browse.kind == "playlist" then
            title = string.format(L.SC_LIST_TITLE_PLAYLIST, browse.name, #items)
        elseif browse then
            title = string.format(browse.title, #items)
        end
        if page.loading then
            empty = L.SC_LOADING
        elseif page.message and #all == 0 then
            empty = page.message
        elseif #all == 0 then
            empty = L.SC_EMPTY
        end
    else
        local name
        if page.source:find("^playlist:") then
            local playlist = module("Library"):GetPlaylist(tonumber(page.source:match("%d+")))
            name = playlist and playlist.name or L.PLAYLIST_ALL
        else
            name = L[SOURCE_TITLES[page.source] or "MUSIC_ALL"]
        end
        title = string.format(L.LIBRARY_TITLE_PLAYLIST, name, #items)
        if page.fightList then
            title = title .. "  " .. Theme.Colorize(L.MUSIC_FIGHT_LIST, "accent")
        end
        if module("Library"):Count() == 0 then
            empty = L.LIBRARY_EMPTY
        elseif page.source == "saved" and #all == 0 then
            empty = L.MUSIC_SAVED_EMPTY
        elseif #all == 0 then
            empty = L.SC_EMPTY
        end
    end
    -- The box's words left nothing: SoundCloud may have it.
    local unmatched = empty == "" and #items == 0 and filter ~= ""
    if unmatched then
        empty = string.format(L.MUSIC_NO_MATCH, boxText(page))
    end
    page.listHeader:SetText(title)
    page.empty:SetText(empty)
    page.empty:SetShown(empty ~= "")
    page.emptySearch:SetShown(unmatched and state == "search")
    page.list:SetItems(items)
end

--- Shows a source of the Music page from elsewhere ("playlist:<id>").
function UI.ShowMusicSource(page, key)
    for _, entry in ipairs(sources(page)) do
        if entry.key == key then
            choose(page, entry)
        end
    end
end
