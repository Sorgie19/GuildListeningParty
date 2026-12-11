-- Guild Listening Party: fight music.
--
-- A DJ may give their station fight music: one of their playlists (its
-- first FIGHT_LIMIT songs), for boss fights or for any combat. The host's
-- copy tells the room (FIGHT) on a change, with every fourth heartbeat and
-- in answer to QUERY. During an encounter, and in dungeons and raids, the
-- game lets no addon messages through, so the DJ cannot start it: each
-- listener's own game does, when that listener's fight begins (the boss
-- encounter starts, or they have been in combat for FIGHT_COMBAT_DELAY
-- seconds), and goes back to the station when it is over. The station plays
-- on meanwhile, and is rejoined where it has got to.
--
-- The fight programme is the fight songs in a random order, over and over,
-- from the next whole realm second after the fight began. Nobody can say
-- which order during a fight, so each listener's copy works it out from
-- what all of them know: the station's number and the half minute the fight
-- began in (fightOrder). Players in one raid see the same pull, so they
-- hear the same song at the same moment, and the next pull begins with
-- another. Built-in songs play through the game, SoundCloud songs through
-- the companion app; without the app those are left out, and with nothing
-- left to play the station plays on.
--
-- A fight playlist longer than FIGHT_LIMIT is not cut off at its first
-- songs: the host draws that many from all of it, anew for every station.
--
-- A fight is short, and a song's best part may be minutes in: the DJ can
-- say of a song where it begins as fight music (Library:FightStart). FIGHT
-- carries those spots with the songs (`offsets`), and a song with one takes
-- its turn from there to its end: the fight programme counts what is heard
-- of it, not its whole length.
--
-- Only that an event happened is used, never what it carries: the payloads
-- may be secret values.

local _, ns = ...

local Compat = ns.Compat
local Constants = ns.Constants

local Fight = ns:NewModule("Fight")

local SEND_KEY = "fight.send"

-- A timer can fire a few milliseconds early (see Station.lua): a song this
-- close to its start counts as started.
local START_EPSILON = 0.05

local function module(name)
    return ns:GetModule(name)
end

function Fight:Initialize()
    -- The host's side.
    self.beats = 0
    self.lastSent = nil -- what the room last heard: "<mode>;<songs>"
    self.draw = nil -- the songs drawn from a long fight playlist: { key, tracks }
    -- The player's own fights.
    self.encounter = false -- a boss encounter is running
    self.inCombat = false
    self.combatGen = 0 -- counts combat changes: cancels older timers
    -- The fight programme playing: { station (key), mode ("boss" or
    -- "combat"), songs, startAt (realm time), cycle (seconds) }, or nil.
    self.active = nil
    self.counters = { fights = 0, nothing = 0 }
end

local function modeNumber(name)
    for index, value in ipairs(Constants.FIGHT_MODES) do
        if value == name then
            return index - 1
        end
    end
    return 0
end

local function listText(mode, songs)
    local parts = {}
    for index, song in ipairs(songs) do
        parts[index] = string.format("%.0f:%.0f@%.0f", song.track, song.duration, song.offset or 0)
    end
    return mode .. ";" .. table.concat(parts, ",")
end

--- How long a fight song is heard: from where it begins to its end.
local function heard(song)
    return song.duration - (song.offset or 0)
end

-------------------------------------------------------------------------------
-- The host's side
-------------------------------------------------------------------------------

--- The songs of the fight playlist that the station shares: all of them,
--- or FIGHT_LIMIT drawn at random when it has more. The draw holds while
--- the playlist stays as it is and the station is on air, so that the room
--- is not told another list with every heartbeat.
local function drawn(self, playlist)
    local tracks = playlist.tracks
    if #tracks <= Constants.FIGHT_LIMIT then
        return tracks
    end
    local ids = {}
    for index, track in ipairs(tracks) do
        ids[index] = track.id
    end
    local key = playlist.id .. ":" .. table.concat(ids, ",")
    if not self.draw or self.draw.key ~= key then
        local pool, picked = {}, {}
        for index, track in ipairs(tracks) do
            pool[index] = track
        end
        for _ = 1, Constants.FIGHT_LIMIT do
            local place = math.min(#pool, math.floor(Compat.Random() * #pool) + 1)
            picked[#picked + 1] = table.remove(pool, place)
        end
        self.draw = { key = key, tracks = picked }
    end
    return self.draw.tracks
end

--- The player's own fight music, as their station announces it: the mode
--- (0 off, 1 boss fights, 2 any combat) and the songs, a list of { track,
--- duration, offset (where it begins, for a song that does not begin at
--- its start) }. Off when the fight playlist is gone or empty.
function Fight:Own()
    local Library = module("Library")
    local mode = modeNumber(ns.Settings:Get("fightMode"))
    local playlist = Library:GetPlaylist(ns.Settings:Get("fightPlaylist"))
    local songs = {}
    if mode > 0 and playlist then
        for _, track in ipairs(drawn(self, playlist)) do
            local offset = Library:FightStart(track.id)
            songs[#songs + 1] = { track = track.id, duration = track.seconds, offset = offset > 0 and offset or nil }
        end
    end
    if #songs == 0 then
        mode = 0
    end
    return mode, songs
end

--- Tells the room the station's fight music (off, too).
function Fight:Send()
    local Booth = module("Booth")
    if not Booth:IsOnAir() then
        return
    end
    local mode, songs = self:Own()
    self.lastSent = listText(mode, songs)
    module("Comm"):SendFight(Booth.station, mode, songs, Booth:GetRoom())
    -- FIGHT carries numbers only, and nothing can be said during a fight:
    -- the fight music's YouTube videos are named now (docs/YOUTUBE.md).
    local ids = {}
    for index, song in ipairs(songs) do
        ids[index] = song.track
    end
    module("Crew"):SayVideos(ids, "fight")
end

--- With every heartbeat of the host's: every fourth one repeats the fight
--- music, for whoever missed it.
function Fight:Heartbeat()
    self.beats = self.beats + 1
    if self.beats % 4 == 0 and self:Own() > 0 then
        self:Send()
    end
end

--- With every answer to a QUERY, and when the station begins.
function Fight:Answer()
    if self:Own() > 0 then
        self:Send()
    end
end

--- The DJ's fight music may have changed (a setting, or the playlist):
--- the room hears of it a moment later. A station that never had any says
--- nothing about having none.
function Fight:OnOwnChanged()
    if not module("Booth"):IsOnAir() then
        return
    end
    local mode, songs = self:Own()
    local text = listText(mode, songs)
    if text ~= self.lastSent and (self.lastSent or mode > 0) then
        module("Scheduler"):Debounce(SEND_KEY, 1, function()
            self:Send()
        end)
    end
end

--- The player's station ended.
function Fight:Reset()
    self.beats = 0
    self.lastSent = nil
    self.draw = nil -- the next station draws from a long playlist anew
    module("Scheduler"):CancelDebounce(SEND_KEY)
end

-------------------------------------------------------------------------------
-- The listeners' side
-------------------------------------------------------------------------------

--- A FIGHT arrived: a station's fight music. Only its host is believed. A
--- co-DJ who takes a station over keeps it until they send their own.
function Fight:OnFight(senderKey, message, room)
    local Station = module("Station")
    local station = Station.stations[Station.KeyOf(room, message.station)]
    if not station or station.mine or station.djKey ~= senderKey then
        return
    end
    local songs = {}
    for track, duration in message.tracks:gmatch("(%d+):(%d+)") do
        songs[#songs + 1] = { track = tonumber(track), duration = tonumber(duration) }
    end
    -- Where those of them begin that do not begin at their start: a spot
    -- that is not inside its song is left out, and the song begins there.
    for place, seconds in (message.offsets or ""):gmatch("(%d+):(%d+)") do
        local song, offset = songs[tonumber(place)], tonumber(seconds)
        if song and offset >= 1 and offset < song.duration then
            song.offset = offset
        end
    end
    station.fight = { mode = #songs > 0 and message.mode or 0, songs = songs }
end

--- The fight music of `station`: its mode number and songs.
function Fight:Of(station)
    if station.mine then
        return self:Own()
    end
    local fight = station.fight
    if not fight then
        return 0, {}
    end
    return fight.mode, fight.songs
end

--- The songs of a fight list this copy can play: built-in songs it has,
--- and SoundCloud tracks while the companion app is there.
local function playable(songs)
    local Library, Companion = module("Library"), module("Companion")
    local appReady = Companion:IsReady()
    local out = {}
    for _, song in ipairs(songs) do
        if Library.IsYouTubeId(song.track) then
            -- A video needs an app that plays them, and its id: one the
            -- host never named to this copy cannot be played.
            if appReady and Companion.playsYouTube and Library:VideoOf(song.track) then
                out[#out + 1] = song
            end
        elseif Library.IsRemoteId(song.track) then
            if appReady then
                out[#out + 1] = song
            end
        elseif Library:Get(song.track) then
            out[#out + 1] = song
        end
    end
    return out
end

-- The game's own random numbers would give every listener another order,
-- so a fight's order comes from two small sums that give the same on every
-- computer (their products stay inside what a number holds exactly).
local SCRAMBLE_PRIME = 67108859 -- the largest prime below 2^26

--- A number from 0 to SCRAMBLE_PRIME - 1 that has nothing visibly to do
--- with `value`: squared and added to, four times over. Two values next
--- to each other (one half minute and the next) come out far apart.
local function scramble(value)
    local x = value % SCRAMBLE_PRIME
    for round = 1, 4 do
        x = (x * x + 2654435 + round) % SCRAMBLE_PRIME
    end
    return x
end

--- The next number of a sequence (Lehmer's generator, modulus 2^31 - 1).
local function follow(state)
    return (state * 48271) % 2147483647
end

--- `songs` in the order of the fight that began at realm time
--- `startAt` on the station numbered `stationId`: shuffled, and the
--- same way by every copy that is given the same three (docs/PROTOCOL.md,
--- Fight music).
local function fightOrder(songs, stationId, startAt)
    local order = {}
    for index, song in ipairs(songs) do
        order[index] = song
    end
    if #order < 2 then
        return order
    end
    local window = math.floor(startAt / Constants.FIGHT_SHUFFLE_WINDOW)
    local state = scramble(stationId * 31 + window) + 1
    for index = #order, 2, -1 do
        state = follow(state)
        local pick = state % index + 1
        order[index], order[pick] = order[pick], order[index]
    end
    return order
end

--- A fight of the kind `kind` began ("boss": an encounter; "combat": a
--- while in combat): the fight music of the station heard here starts, when
--- it has some for that kind of fight that this copy can play.
local function begin(self, kind)
    if self.active or not ns.Settings:Get("playFightMusic") or not ns.Settings:Get("tunedIn") then
        return false
    end
    local session = module("Station"):GetSession()
    if not session then
        return false
    end
    local mode, songs = self:Of(session)
    local wanted = Constants.FIGHT_MODES[mode + 1]
    if wanted == "off" or (kind == "combat" and wanted ~= "combat") then
        return false
    end
    -- The next whole realm second: the same for everyone in the pull.
    local startAt = math.floor(module("Clock"):Now()) + 1
    -- Shuffled before what cannot play here is left out, so that copies
    -- with and without the companion app keep to the same order.
    songs = playable(fightOrder(songs, session.id, startAt))
    if #songs == 0 then
        self.counters.nothing = self.counters.nothing + 1
        return false -- nothing this copy can play: the station plays on
    end
    local cycle = 0
    for _, song in ipairs(songs) do
        cycle = cycle + heard(song) + Constants.FIGHT_GAP
    end
    self.active = {
        station = session.key,
        mode = wanted,
        songs = songs,
        startAt = startAt,
        cycle = cycle,
    }
    self.counters.fights = self.counters.fights + 1
    module("Station"):Refresh()
    return true
end

--- Back to the station, where it has got to.
function Fight:Stop()
    if not self.active then
        return
    end
    self.active = nil
    module("Station"):Refresh()
end

--- Whether fight music plays here now.
function Fight:IsActive()
    local active = self.active
    local session = module("Station"):GetSession()
    return active ~= nil and session ~= nil and session.key == active.station and ns.Settings:Get("tunedIn")
end

--- The fight song `song`, sounding from realm time `beginAt`. As in the
--- station's programme (Station.lua), `startAt` is the moment of the song's
--- first second: for a song begun partway that lies before the fight.
local function slot(song, beginAt)
    local offset = song.offset or 0
    return {
        track = song.track,
        startAt = beginAt - offset,
        duration = song.duration,
        offset = offset,
        beginAt = beginAt,
        key = "fight:" .. song.track .. ":" .. beginAt,
        fight = true,
    }
end

--- The fight programme around realm time `now`, for the station module:
--- the song whose turn it is (or which has just ended) and the one after
--- it, as slots. Nil when no fight music plays for `session`; fight music
--- for another station (the player went over to it, or it ended) is over.
function Fight:Slots(session, now)
    local active = self.active
    if not active then
        return nil
    end
    if not session or session.key ~= active.station then
        self.active = nil
        return nil
    end
    local songs = active.songs
    if now + START_EPSILON < active.startAt then
        return { slot(songs[1], active.startAt) }
    end
    local loops = math.floor((now - active.startAt) / active.cycle)
    local at = active.startAt + loops * active.cycle
    local index = 1
    -- Within one round of the list: the song whose turn it is.
    for _ = 1, #songs do
        local following = at + heard(songs[index]) + Constants.FIGHT_GAP
        if now + START_EPSILON < following then
            break
        end
        at = following
        index = index % #songs + 1
    end
    local after = index % #songs + 1
    return { slot(songs[index], at), slot(songs[after], at + heard(songs[index]) + Constants.FIGHT_GAP) }
end

-------------------------------------------------------------------------------
-- The player's fights (game events; their payloads are never read)
-------------------------------------------------------------------------------

--- Out of combat (and no encounter running): back to the station a little
--- later, unless the fight picks up again.
local function afterCombat(self)
    local generation = self.combatGen
    module("Scheduler"):After(Constants.FIGHT_AFTER_COMBAT, function()
        if self.combatGen == generation and not self.inCombat and not self.encounter then
            self:Stop()
        end
    end)
end

function Fight:OnEncounterStart()
    self.encounter = true
    self.combatGen = self.combatGen + 1
    begin(self, "boss")
end

function Fight:OnEncounterEnd()
    self.encounter = false
    local active = self.active
    if not active then
        return
    end
    if active.mode == "boss" then
        self:Stop()
    elseif not self.inCombat then
        afterCombat(self)
    end
end

function Fight:OnCombatStart()
    self.inCombat = true
    self.combatGen = self.combatGen + 1
    if self.active then
        return
    end
    local generation = self.combatGen
    module("Scheduler"):After(Constants.FIGHT_COMBAT_DELAY, function()
        if self.combatGen == generation and self.inCombat then
            begin(self, "combat")
        end
    end)
end

function Fight:OnCombatEnd()
    self.inCombat = false
    self.combatGen = self.combatGen + 1
    local active = self.active
    if active and active.mode == "combat" and not self.encounter then
        afterCombat(self)
    end
end

--- A loading screen: whatever fight there was is over.
function Fight:OnLoadingScreen()
    self.encounter = false
    self.inCombat = false
    self.combatGen = self.combatGen + 1
    self:Stop()
end

function Fight:OnSettingChanged(key, value)
    if (key == "tunedIn" or key == "playFightMusic") and value == false then
        self:Stop()
    elseif key == "fightMode" or key == "fightPlaylist" then
        self:OnOwnChanged()
    end
end

--- What `/glp status` says about fight music.
function Fight:Describe()
    local active = self.active
    return {
        mode = ns.Settings:Get("fightMode"),
        playlist = ns.Settings:Get("fightPlaylist"),
        active = self:IsActive() and active.mode or "no",
        encounter = self.encounter,
        inCombat = self.inCombat,
        fights = self.counters.fights,
        nothing = self.counters.nothing,
    }
end
