-- Guild Listening Party: the song library.
--
-- The songs ship inside the addon (the Music folder) and are described by
-- Data/Library.lua, which scripts/library.mjs generates. An addon cannot
-- look inside a folder, so that list is the only way it knows what exists.
--
-- The client can only play a file from its beginning. So that a listener
-- who arrives mid-song can still be put at the right spot, every song is
-- also stored as overlapping pieces that start every "partLength" seconds
-- (Music/parts/NNN-KKKK.ogg: piece K of song NNN starts K * partLength
-- seconds in). The late listener waits for the next piece and plays piece
-- after piece from there; each piece fades in and out over a tenth of a
-- second, so two in a row cross-fade.
--
-- A song is identified by its number. Numbers are given out once and never
-- reused, which is what lets a DJ say "play song 12" to copies of the addon
-- that may hold more or fewer songs.

local _, ns = ...

local Constants = ns.Constants
local Util = ns.Util

local Library = ns:NewModule("Library")

local function validTrack(track)
    return type(track) == "table"
        and Util.IsCount(track.id)
        and track.id >= 1
        and track.id <= Constants.MAX_TRACK_ID
        and type(track.file) == "string"
        and track.file ~= ""
        and type(track.title) == "string"
        and Util.IsFiniteNumber(track.duration)
        and track.duration > 0
        and track.duration <= Constants.MAX_DURATION
end

-------------------------------------------------------------------------------
-- SoundCloud tracks
--
-- A SoundCloud track is not shipped: the companion app streams it (see
-- docs/BRIDGE.md). Its song number is Constants.REMOTE_BASE plus SoundCloud's
-- own number for it, so it can never be taken for a shipped song. The ones a
-- player has saved (their "crate") are kept in the saved data and listed
-- after the shipped songs; what other DJs said about theirs is remembered
-- for the session only.
-------------------------------------------------------------------------------

--- True for the song number of a SoundCloud track.
function Library.IsRemoteId(id)
    return Util.IsCount(id) and id > Constants.REMOTE_BASE and id <= Constants.REMOTE_BASE + Constants.MAX_REMOTE_ID
end

--- The song number of the SoundCloud track that SoundCloud numbers `scId`.
function Library.RemoteId(scId)
    return Constants.REMOTE_BASE + scId
end

--- SoundCloud's own number of a SoundCloud track's song number (and for a
--- YouTube video, what the companion app knows it by: docs/YOUTUBE.md).
function Library.SoundCloudId(id)
    return id - Constants.REMOTE_BASE
end

--- True for the song number of a YouTube video.
function Library.IsYouTubeId(id)
    return Library.IsRemoteId(id) and id >= Constants.YOUTUBE_BASE
end

--- The song number of the YouTube video `video` (its eleven-character
--- id), or nil for what is none.
function Library.YouTubeNumber(video)
    return Util.YouTubeNumber(video)
end

--- Whether `video` is the video the song number `id` stands for. A
--- number means nothing else: nobody can make it mean another video.
function Library.IsVideoOf(video, id)
    return video ~= nil and Util.YouTubeNumber(video) == id
end

local function remoteEntry(saved, index)
    return {
        id = Library.RemoteId(saved.id),
        remote = true,
        scId = saved.id,
        title = saved.title ~= "" and saved.title or ns.L.TRACK_UNNAMED,
        artist = saved.artist,
        duration = saved.duration,
        seconds = saved.duration,
        parts = 0,
        index = index,
        video = saved.video, -- a YouTube video's id; nil for a SoundCloud track
    }
end

local function crate()
    local db = ns.Database:Get()
    return db and db.crate
end

local function savedPlaylists()
    local db = ns.Database:Get()
    return db and db.scPlaylists
end

local function fightStarts()
    local db = ns.Database:Get()
    return db and db.fightStarts
end

function Library:Initialize()
    self.list = {}
    self.byId = {}
    self.revision = 0
    self.skipped = 0
    self.partLength = 0 -- seconds between two join points; 0 = no pieces
    self.playlists = {} -- { id, name, tracks = { entries }, position = { [song id] = place } }
    self.playlistById = {}
    self.shipped = 0 -- how many of the songs in the list ship with the addon
    self.heard = {} -- song number -> { title, artist }: said by a DJ
    self.heardOrder = {}
    self.videos = {} -- song number -> a YouTube video's id, as a DJ said it
    self.videoOrder = {}
    self.shippedPlaylists = {} -- as the song list gives them
    self.fightStart = {} -- song number -> where it begins as fight music (seconds)
    for _, entry in ipairs(fightStarts() or {}) do
        self.fightStart[entry.id] = entry.at
    end
    self:LoadShipped()
    self.shipped = #self.list
    for _, saved in ipairs(crate() or {}) do
        local entry = remoteEntry(saved, #self.list + 1)
        self.list[entry.index] = entry
        self.byId[entry.id] = entry
    end
    self:RebuildPlaylists()
end

--- Lists the playlists again: those shipped in the song list, then those
--- the player saved from SoundCloud.
function Library:RebuildPlaylists()
    self.playlists = {}
    self.playlistById = {}
    for _, playlist in ipairs(self.shippedPlaylists) do
        self:AddPlaylist(playlist)
    end
    for _, saved in ipairs(savedPlaylists() or {}) do
        local tracks = {}
        for index, scId in ipairs(saved.tracks) do
            tracks[index] = Library.RemoteId(scId)
        end
        self:AddPlaylist({ id = saved.id, name = saved.name, tracks = tracks })
    end
end

--- True for the number of a playlist the player saved from SoundCloud.
function Library.IsSavedPlaylistId(id)
    return Util.IsCount(id) and id > Constants.SAVED_PLAYLIST_BASE and id <= Constants.SAVED_PLAYLIST_BASE + 100000
end

--- Where a saved playlist came from, so that saving it again brings that
--- one up to date and never replaces another: SoundCloud's own number for
--- it when the app gave one ("playlist:123", or "likes:183" for what a
--- person liked), otherwise the link as pasted, without the parts that do
--- not change the page. Nil when there is neither.
function Library.PlaylistSource(kind, id, link)
    if Util.IsCount(id) and id >= 1 and id <= Constants.MAX_REMOTE_ID then
        return string.format("%s:%.0f", kind == "likes" and "likes" or "playlist", id)
    end
    if type(link) ~= "string" then
        return nil
    end
    local text = Util.Trim(link):lower()
    text = text:gsub("^https?://", "")
    text = text:gsub("^www%.", "")
    text = text:gsub("^m%.", "")
    text = text:gsub("[?#].*$", "")
    text = text:gsub("/+$", "")
    if text == "" then
        return nil
    end
    return Util.SanitizeText("link:" .. text, Constants.PLAYLIST_SOURCE_LENGTH)
end

--- Whether a saved playlist other than `own` is called `name` (in any case).
local function nameTaken(list, name, own)
    local lower = name:lower()
    for _, saved in ipairs(list) do
        if saved ~= own and saved.name:lower() == lower then
            return true
        end
    end
    return false
end

--- `name`, or with a number after it when another saved playlist has it:
--- "Chill (2)", "Chill (3)".
local function freeName(list, name, own)
    if not nameTaken(list, name, own) then
        return name
    end
    for number = 2, Constants.SAVED_PLAYLIST_LIMIT + 1 do
        local suffix = string.format(" (%d)", number)
        local limit = Constants.PLAYLIST_NAME_LENGTH - #suffix
        local candidate = Util.CleanName(name, limit, limit) .. suffix
        if not nameTaken(list, candidate, own) then
            return candidate
        end
    end
    return name
end

--- Saves SoundCloud tracks, already in the song list, as a playlist called
--- `name`. `source` says where they came from (Library.PlaylistSource, or
--- "mine:likes" and the like for the player's own lists): the playlist
--- saved from there before is brought up to date, and one from anywhere
--- else is never replaced, whatever it is called. A name another playlist
--- already has gets a number after it. A playlist saved before 0.4.4 has no
--- source: one of the same name is taken to be this one (except those
--- called "SoundCloud track", which is what every pasted playlist was
--- called then). Returns the playlist, or nil and why not: "empty" or
--- "full".
function Library:SavePlaylist(name, entries, source)
    local list = savedPlaylists()
    name = Util.CleanName(name, Constants.PLAYLIST_NAME_LENGTH, Constants.PLAYLIST_NAME_LENGTH)
    if name == "" then
        name = ns.L.SC_PLAYLIST_UNNAMED
    end
    if type(source) ~= "string" or source == "" then
        source = nil
    end
    local tracks, seen = {}, {}
    for _, entry in ipairs(entries) do
        if entry.remote and not seen[entry.scId] and #tracks < Constants.SAVED_PLAYLIST_TRACKS then
            seen[entry.scId] = true
            tracks[#tracks + 1] = entry.scId
        end
    end
    if not list or #tracks == 0 then
        return nil, "empty"
    end
    local record
    local highest = Constants.SAVED_PLAYLIST_BASE
    for _, saved in ipairs(list) do
        highest = math.max(highest, saved.id)
        if source and saved.source == source then
            record = saved
        end
    end
    if not record then
        for _, saved in ipairs(list) do
            local legacy = not saved.source and saved.name ~= ns.L.TRACK_UNNAMED
            if legacy and saved.name:lower() == name:lower() then
                record = saved
                break
            end
        end
    end
    if not record then
        if #list >= Constants.SAVED_PLAYLIST_LIMIT then
            return nil, "full"
        end
        record = { id = highest + 1 }
        list[#list + 1] = record
    end
    record.name = freeName(list, name, record)
    record.tracks = tracks
    record.source = source or record.source
    self:RebuildPlaylists()
    ns.Events:Publish("LIBRARY_CHANGED")
    return self.playlistById[record.id]
end

--- Deletes a playlist the player saved. Its tracks stay in the song list.
--- Returns whether there was one.
function Library:RemovePlaylist(id)
    local list = savedPlaylists()
    if not list or not Library.IsSavedPlaylistId(id) then
        return false
    end
    for index, saved in ipairs(list) do
        if saved.id == id then
            table.remove(list, index)
            self:RebuildPlaylists()
            ns.Events:Publish("LIBRARY_CHANGED")
            return true
        end
    end
    return false
end

function Library:LoadShipped()
    local data = ns.LibraryData
    if type(data) ~= "table" or type(data.tracks) ~= "table" then
        return
    end
    self.revision = Util.IsCount(data.revision) and data.revision or 0
    if Util.IsFiniteNumber(data.partLength) and data.partLength >= 1 and data.partLength <= 600 then
        self.partLength = data.partLength
    end
    for _, track in ipairs(data.tracks) do
        if validTrack(track) and not self.byId[track.id] then
            local entry = {
                id = track.id,
                file = track.file,
                title = track.title,
                artist = type(track.artist) == "string" and track.artist or "",
                duration = track.duration,
                -- The length other clients schedule with: whole seconds.
                seconds = math.ceil(track.duration),
                parts = 0,
                index = #self.list + 1,
            }
            if self.partLength > 0 and Util.IsCount(track.parts) then
                -- A join point is only one if some of the song follows it.
                local most = math.max(0, math.ceil(track.duration / self.partLength) - 1)
                entry.parts = math.min(track.parts, most)
            end
            self.list[entry.index] = entry
            self.byId[entry.id] = entry
        else
            self.skipped = self.skipped + 1
        end
    end
    if type(data.playlists) == "table" then
        for _, playlist in ipairs(data.playlists) do
            self.shippedPlaylists[#self.shippedPlaylists + 1] = playlist
        end
    end
end

--- Takes a playlist from the song list: a named group of songs, by number,
--- in playing order. Songs this copy does not have are left out.
function Library:AddPlaylist(playlist)
    local usable = type(playlist) == "table"
        and Util.IsCount(playlist.id)
        and playlist.id >= 1
        and type(playlist.name) == "string"
        and type(playlist.tracks) == "table"
        and not self.playlistById[playlist.id]
    local name = usable and Util.SanitizeText(playlist.name, 40) or ""
    if name == "" then
        return
    end
    local entry = { id = playlist.id, name = name, tracks = {}, position = {} }
    for _, id in ipairs(playlist.tracks) do
        local track = self.byId[id]
        if track and not entry.position[id] then
            entry.tracks[#entry.tracks + 1] = track
            entry.position[id] = #entry.tracks
        end
    end
    if #entry.tracks == 0 then
        return -- nothing to play from
    end
    self.playlists[#self.playlists + 1] = entry
    self.playlistById[entry.id] = entry
end

--- The saved playlist that came from `source` (see SavePlaylist), or nil.
function Library:PlaylistFrom(source)
    for _, saved in ipairs(savedPlaylists() or {}) do
        if saved.source == source then
            return self.playlistById[saved.id]
        end
    end
    return nil
end

--- The playlists, in the order the song list gives them.
function Library:GetPlaylists()
    return self.playlists
end

function Library:GetPlaylist(id)
    return self.playlistById[id]
end

--- The songs of playlist number "playlistId" in playing order, or every
--- song for 0 and for a playlist that does not exist (any more). Callers
--- must not change the list.
function Library:ListFor(playlistId)
    local playlist = playlistId and self.playlistById[playlistId]
    if playlist then
        return playlist.tracks
    end
    return self.list
end

--- Whether a song is among those ListFor gives for that playlist.
function Library:InPlaylist(id, playlistId)
    local playlist = playlistId and self.playlistById[playlistId]
    if playlist then
        return playlist.position[id] ~= nil
    end
    return self.byId[id] ~= nil
end

function Library:Count()
    return #self.list
end

--- How many of the songs ship with the addon (the rest are SoundCloud
--- tracks the player saved).
function Library:ShippedCount()
    return self.shipped
end

--- Saves a SoundCloud track to play from, or brings what is known about a
--- saved one up to date. `duration` is in whole seconds. Returns its entry,
--- or nil and why not: "invalid" or "full".
function Library:AddRemote(scId, title, artist, duration, video)
    local list = crate()
    local valid = list
        and Util.IsCount(scId)
        and scId >= 1
        and scId <= Constants.MAX_REMOTE_ID
        and Util.IsCount(duration)
        and duration >= 1
        and duration <= Constants.MAX_DURATION
    -- A YouTube video is saved with its id, which has to be the number's.
    if valid and Library.IsYouTubeId(Library.RemoteId(scId)) then
        valid = Library.IsVideoOf(video, Library.RemoteId(scId))
    elseif valid then
        video = nil
    end
    if not valid then
        return nil, "invalid"
    end
    title = Util.SanitizeText(title, Constants.TITLE_MAX_LENGTH)
    artist = Util.SanitizeText(artist, Constants.ARTIST_MAX_LENGTH)
    local id = Library.RemoteId(scId)
    local known = self.byId[id]
    if known then
        for _, saved in ipairs(list) do
            if saved.id == scId then
                saved.title, saved.artist, saved.duration = title, artist, duration
            end
        end
        known.title = title ~= "" and title or ns.L.TRACK_UNNAMED
        known.artist, known.duration, known.seconds = artist, duration, duration
        ns.Events:Publish("LIBRARY_CHANGED")
        return known
    end
    if #list >= Constants.CRATE_LIMIT then
        return nil, "full"
    end
    local saved = { id = scId, title = title, artist = artist, duration = duration, video = video }
    list[#list + 1] = saved
    local entry = remoteEntry(saved, #self.list + 1)
    self.list[entry.index] = entry
    self.byId[entry.id] = entry
    ns.Events:Publish("LIBRARY_CHANGED")
    return entry
end

--- Takes a saved SoundCloud track out again. Returns whether it was there.
function Library:RemoveRemote(id)
    local entry = self.byId[id]
    local list = crate()
    if not entry or not entry.remote or not list then
        return false
    end
    for index, saved in ipairs(list) do
        if saved.id == entry.scId then
            table.remove(list, index)
            break
        end
    end
    table.remove(self.list, entry.index)
    self.byId[id] = nil
    -- Where it began as fight music goes with it.
    local starts = fightStarts() or {}
    for index = #starts, 1, -1 do
        if starts[index].id == id then
            table.remove(starts, index)
        end
    end
    self.fightStart[id] = nil
    for index, track in ipairs(self.list) do
        track.index = index
    end
    -- Out of every saved playlist too; one left empty is no longer listed.
    for _, saved in ipairs(savedPlaylists() or {}) do
        for index = #saved.tracks, 1, -1 do
            if saved.tracks[index] == entry.scId then
                table.remove(saved.tracks, index)
            end
        end
    end
    self:RebuildPlaylists()
    ns.Events:Publish("LIBRARY_CHANGED")
    return true
end

--- Remembers what a DJ said a SoundCloud track is called, for this session.
function Library:NoteHeard(id, title, artist, video)
    if not Library.IsRemoteId(id) then
        return
    end
    title = Util.SanitizeText(title, Constants.TITLE_MAX_LENGTH)
    if title == "" then
        return
    end
    local before = self.heard[id]
    if not before then
        self.heardOrder[#self.heardOrder + 1] = id
        if #self.heardOrder > Constants.HEARD_LIMIT then
            self.heard[table.remove(self.heardOrder, 1)] = nil
        end
    end
    -- A YouTube video's id, when it is this number's; one heard before is
    -- kept when this telling leaves it out (an older copy's).
    if not Library.IsVideoOf(video, id) then
        video = before and before.video or nil
    elseif not self.videos[id] then
        -- Kept longer than the title: a fight playlist's videos, or a queue
        -- taken over, are needed long after they were said.
        self.videos[id] = video
        self.videoOrder[#self.videoOrder + 1] = id
        if #self.videoOrder > Constants.VIDEO_LIMIT then
            self.videos[table.remove(self.videoOrder, 1)] = nil
        end
    end
    self.heard[id] = { title = title, artist = Util.SanitizeText(artist, Constants.ARTIST_MAX_LENGTH), video = video }
end

--- The id of the YouTube video the song number `id` stands for, when this
--- copy knows it (saved here, or said by a DJ this session). Without it the
--- companion app cannot be told what to play.
function Library:VideoOf(id)
    local entry = self.byId[id]
    if entry and entry.video then
        return entry.video
    end
    local heard = self.heard[id]
    return heard and heard.video or self.videos[id]
end

--- What to show for a song number: the song itself when this copy can play
--- it from its list, otherwise what is known about a SoundCloud track (a
--- table with `remote`, `title` and `artist` only), or nil.
function Library:Describe(id)
    local entry = self.byId[id]
    if entry then
        return entry
    end
    if not Library.IsRemoteId(id) then
        return nil
    end
    local heard = self.heard[id]
    return {
        id = id,
        remote = true,
        scId = Library.SoundCloudId(id),
        title = heard and heard.title or ns.L.TRACK_UNNAMED,
        artist = heard and heard.artist or "",
        video = heard and heard.video or self.videos[id],
    }
end

function Library:GetRevision()
    return self.revision
end

--- The songs in library order. Callers must not change the list.
function Library:List()
    return self.list
end

function Library:Get(id)
    return self.byId[id]
end

--- Path the client plays the song from.
function Library:Path(track)
    return Constants.MUSIC_FOLDER .. track.file
end

function Library:GetPartLength()
    return self.partLength
end

--- Path of the piece that holds the song from join point `part` on.
function Library:PartPath(track, part)
    return Constants.PARTS_FOLDER .. string.format("%03d-%04d.ogg", track.id, part)
end

--- The first join point at or after `position` seconds into the song (the
--- song continues from there at `part * GetPartLength()`), or nil when the
--- song has none left.
function Library:NextJoinPoint(track, position)
    if track.parts < 1 then
        return nil
    end
    local part = math.max(1, math.ceil(position / self.partLength))
    if part > track.parts then
        return nil
    end
    return part
end

--- The piece that starts exactly `position` seconds into the song, or nil.
function Library:PartAt(track, position)
    if track.parts < 1 or position <= 0 then
        return nil
    end
    local part = position / self.partLength
    if part % 1 ~= 0 or part > track.parts then
        return nil
    end
    return part
end

--- The spot nearest to `position` (seconds into the song) at which the song
--- can be begun for everyone: its start (0) or a join point. Nil when the
--- song has no join points.
function Library:SeekPoint(track, position)
    if track.remote then
        -- The companion app can begin a stream at any second.
        return math.max(0, math.min(track.seconds - 1, math.floor(position + 0.5)))
    end
    if track.parts < 1 or self.partLength % 1 ~= 0 then
        return nil
    end
    local part = math.floor(position / self.partLength + 0.5)
    part = math.max(0, math.min(track.parts, part))
    return part * self.partLength
end

-------------------------------------------------------------------------------
-- Where a song begins as fight music
--
-- A fight is short and a song's best part may be minutes in, so a DJ can
-- say of a song where it begins when it plays as fight music (see
-- Modules/Fight.lua). Played any other way, the song begins at its start.
-------------------------------------------------------------------------------

--- Where the song numbered `id` begins as fight music: whole seconds into
--- it, 0 for its start. A spot that the song no longer has (it became
--- shorter, or its join points changed) counts as its start.
function Library:FightStart(id)
    local at = self.fightStart[id]
    local track = at and self.byId[id]
    if not track or at >= track.seconds then
        return 0
    end
    if not track.remote and not self:PartAt(track, at) then
        return 0
    end
    return at
end

--- Says where the song numbered `id` begins as fight music: `position`
--- seconds into it, 0 for its start. A SoundCloud track or a YouTube video
--- begins at that second, a built-in song at the join point nearest to it
--- (which may be its start). Returns the spot kept, or nil and why not:
--- "unknown" (no such song here, or no such time), "past" (at or beyond the
--- song's end), "fixed" (a built-in song without join points) or "full".
function Library:SetFightStart(id, position)
    local list = fightStarts()
    local track = self.byId[id]
    if not list or not track or not Util.IsFiniteNumber(position) or position < 0 then
        return nil, "unknown"
    end
    if position >= track.seconds then
        return nil, "past"
    end
    local at = self:SeekPoint(track, position)
    if not at then
        return nil, "fixed"
    end
    local place
    for index, entry in ipairs(list) do
        if entry.id == id then
            place = index
        end
    end
    if at == 0 then
        if place then
            table.remove(list, place)
        end
    elseif place then
        list[place].at = at
    elseif #list >= Constants.FIGHT_STARTS_LIMIT then
        return nil, "full"
    else
        list[#list + 1] = { id = id, at = at }
    end
    if (self.fightStart[id] or 0) ~= at then
        self.fightStart[id] = at > 0 and at or nil
        ns.Events:Publish("LIBRARY_CHANGED")
    end
    return at
end

--- The song after `id` in playing order, wrapping around: within playlist
--- `playlistId`, or among all songs for 0. A song that is not in the list
--- (or none) is followed by the first one. Nil for an empty list.
function Library:NextAfter(id, playlistId)
    local playlist = playlistId and self.playlistById[playlistId]
    local list = playlist and playlist.tracks or self.list
    local count = #list
    if count == 0 then
        return nil
    end
    local place
    if playlist then
        place = id and playlist.position[id]
    else
        local current = id and self.byId[id]
        place = current and current.index
    end
    if not place then
        return list[1]
    end
    return list[place % count + 1]
end

--- Finds a song by its place in the list ("3") or by part of its title or
--- artist, ignoring case. Returns nil when nothing or more than one song
--- matches a text search; the second value says which ("none", "several").
function Library:Find(text)
    text = Util.Trim(type(text) == "string" and text or "")
    if text == "" then
        return nil, "none"
    end
    local index = tonumber(text)
    if index then
        local track = self.list[index]
        if track then
            return track
        end
        return nil, "none"
    end
    local needle = text:lower()
    for _, track in ipairs(self.list) do
        if track.title:lower() == needle then
            return track
        end
    end
    local found, several
    for _, track in ipairs(self.list) do
        local haystack = (track.title .. " " .. track.artist):lower()
        if haystack:find(needle, 1, true) then
            if found then
                several = true
            else
                found = track
            end
        end
    end
    if several then
        return nil, "several"
    end
    if found then
        return found
    end
    return nil, "none"
end
