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

function Library:Initialize()
    self.list = {}
    self.byId = {}
    self.revision = 0
    self.skipped = 0
    self.partLength = 0 -- seconds between two join points; 0 = no pieces
    self.playlists = {} -- { id, name, tracks = { entries }, position = { [song id] = place } }
    self.playlistById = {}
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
            self:AddPlaylist(playlist)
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
    if track.parts < 1 or self.partLength % 1 ~= 0 then
        return nil
    end
    local part = math.floor(position / self.partLength + 0.5)
    part = math.max(0, math.min(track.parts, part))
    return part * self.partLength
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
