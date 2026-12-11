-- Guild Listening Party: song requests.
--
-- A listener of a station that takes requests pastes a SoundCloud link and
-- asks for it. Their companion app looks the link up (only a track will
-- do), and their copy sends a REQUEST to the station's room. The station's
-- DJ sees it on Now Playing and answers: Add to queue, Play next or
-- Decline. The answer (DECISION) goes to the room; the listener who asked
-- is told in chat, and the DJ's queue and Up next show who asked for a
-- song.
--
--   * One request per listener and station waits at a time: a new one
--     replaces the one before.
--   * A request is dropped after REQUEST_TTL, when the station ends, or when
--     the DJ stops taking requests (the STATE's flag), without an answer.
--   * The DJ takes a request from anybody heard in the station's room (the
--     channel proves that); flooding is held back by the messaging limits,
--     and at most REQUEST_LIMIT requests wait.
--   * Who asked is kept by the DJ's copy (and told to the one who asked);
--     the other listeners are not told.

local _, ns = ...

local Compat = ns.Compat
local Constants = ns.Constants
local Events = ns.Events
local Util = ns.Util

local Requests = ns:NewModule("Requests")

local SWEEP_KEY = "requests.sweep"
local SWEEP_INTERVAL = 30

local function module(name)
    return ns:GetModule(name)
end

local function say(fmt, ...)
    ns.Logger:Print(fmt, ...)
end

function Requests:Initialize()
    -- The DJ's side: requester key -> { req, track, duration, title, artist,
    -- name, at }, the requests waiting for an answer.
    self.pending = {}
    -- The listener's side: station key -> { req, track, title, at }, the
    -- request this player has made and not had an answer to.
    self.asked = {}
    -- A co-DJ's side: station key -> requester key -> request, the requests
    -- made of the station they help with, for them to answer.
    self.seen = {}
    self.lastReq = 0
    self.lastNoticeAt = nil
    self.counters = { received = 0, refused = 0, answered = 0, asked = 0 }
end

function Requests:Enable()
    module("Scheduler"):StartTicker(SWEEP_KEY, SWEEP_INTERVAL, function()
        self:Sweep()
    end)
end

-------------------------------------------------------------------------------
-- Asking (the listener)
-------------------------------------------------------------------------------

--- Whether a station's DJ takes requests (bit 2 of the STATE's flags).
function Requests.IsOpen(flags)
    return flags ~= nil and math.floor(flags / Constants.FLAG_REQUESTS) % 2 == 1
end

--- The station this player could ask for a song, or nil and why: "onair"
--- (they DJ themselves), "nostation" (nothing heard, or tuned out),
--- "closed" (its DJ takes no requests).
function Requests:Target()
    local station = module("Station"):GetSession()
    if station and station.mine then
        return nil, "onair"
    end
    if not station or station.lost or not ns.Settings:Get("tunedIn") then
        return nil, "nostation"
    end
    if not Requests.IsOpen(station.flags) then
        return nil, "closed"
    end
    return station
end

--- Asks the DJ of the station heard here to play the SoundCloud track at
--- the link `text`. `done(true, station, asked)` is called once it is sent,
--- `done(false, why)` when it failed; why is one of the Target reasons, the
--- companion app's (SlashCommands.SoundCloudError) or "notatrack" (a
--- playlist or a profile). Returns false when it failed at once.
function Requests:Ask(text, done)
    done = done or function() end
    local _, why = self:Target()
    if why then
        done(false, why)
        return false
    end
    return module("Companion"):Resolve(text, function(ok, result)
        if not ok then
            done(false, result)
            return
        end
        if result.kind ~= "track" then
            done(false, "notatrack")
            return
        end
        -- The app took a moment: is the station still there to ask?
        done(self:AskTrack(result))
    end)
end

--- Asks the DJ of the station heard here for a SoundCloud track that is
--- already known: `track` has scId, title, artist and duration (a row of
--- a SoundCloud list, a saved track, or what a link turned out to be), and
--- `offset` when the link had a time in it: where the song should begin.
--- Returns true, the station and what was asked, or false and why not:
--- "onair", "nostation", "closed" or "notatrack".
function Requests:AskTrack(track)
    local station, why = self:Target()
    if not station then
        return false, why
    end
    local Library = module("Library")
    local id = type(track) == "table" and Util.IsCount(track.scId) and Library.RemoteId(track.scId) or nil
    if not id or not Library.IsRemoteId(id) or not Util.IsCount(track.duration) or track.duration < 1 then
        return false, "notatrack"
    end
    -- A YouTube video goes with its id, or the DJ's copy could not play it.
    local video = Library.IsYouTubeId(id) and track.video or nil
    if Library.IsYouTubeId(id) and not Library.IsVideoOf(video, id) then
        return false, "notatrack"
    end
    local title, artist = track.title or "", track.artist or ""
    -- Where it should begin: a whole second inside the song, or its start.
    local offset = Util.IsCount(track.offset) and track.offset < track.duration and track.offset or 0
    self.lastReq = self.lastReq % 9999999 + 1
    local asked = {
        req = self.lastReq,
        track = id,
        title = title ~= "" and title or ns.L.TRACK_UNNAMED,
        offset = offset > 0 and offset or nil,
        at = Compat.Uptime(),
    }
    self.asked[station.key] = asked
    self.counters.asked = self.counters.asked + 1
    Library:NoteHeard(id, title, artist, video)
    module("Comm"):SendRequest({
        station = station.id,
        req = self.lastReq,
        track = id,
        duration = track.duration,
        title = title,
        artist = artist,
        video = video,
        offset = offset,
    }, station.room)
    Events:Publish("REQUESTS_CHANGED")
    return true, station, asked
end

--- The request this player made of the station heard here, waiting for an
--- answer: { req, track, title, at }, or nil.
function Requests:GetAsked()
    local station = module("Station"):GetSession()
    local asked = station and self.asked[station.key]
    if asked and Compat.Uptime() - asked.at > Constants.REQUEST_TTL then
        self.asked[station.key] = nil
        return nil
    end
    return asked
end

--- A DECISION arrived: the DJ's answer to somebody's request. Only the
--- station's own host is believed, and only the player who asked is told.
function Requests:OnDecision(senderKey, message, room)
    local Station, Roster, Booth = module("Station"), module("Roster"), module("Booth")
    local requester = Roster:KeyFor(message.requester)
    if Booth:IsOnAir() and Booth:GetRoom() == room and Booth.station == message.station then
        -- The host: a co-DJ answered a request waiting here; carry it out
        -- (and tell the one who asked, as for any answer).
        local request = requester and self.pending[requester]
        if module("Crew"):IsMember(senderKey) and request and request.req == message.req then
            local ok, why = self:Answer(requester, message.outcome)
            if not ok then
                ns.SlashCommands.BoothResult(false, why)
            end
        end
        return
    end
    if Station:HostOf(room, message.station) ~= senderKey then
        return
    end
    local key = Station.KeyOf(room, message.station)
    -- A co-DJ: the request is answered, whoever answered it.
    local seen = self.seen[key]
    if seen and requester and seen[requester] and seen[requester].req == message.req then
        seen[requester] = nil
        Events:Publish("REQUESTS_CHANGED")
    end
    if requester ~= Roster:GetPlayerKey() then
        return
    end
    local asked = self.asked[key]
    if not asked or asked.req ~= message.req or not Constants.REQUEST_OUTCOMES[message.outcome] then
        return -- an answer to a request this player has replaced, or forgotten
    end
    self.asked[key] = nil
    local dj = Roster:Display(senderKey)
    if message.outcome == "queued" then
        say(ns.L.REQUEST_MSG_QUEUED, dj, asked.title)
    elseif message.outcome == "next" then
        say(ns.L.REQUEST_MSG_NEXT, dj, asked.title)
    else
        say(ns.L.REQUEST_MSG_DECLINED, dj, asked.title)
    end
    Events:Publish("REQUESTS_CHANGED")
end

-------------------------------------------------------------------------------
-- Answering (the DJ)
-------------------------------------------------------------------------------

--- Whether the local player's station takes requests right now.
function Requests:IsTaking()
    return module("Booth"):IsOnAir() and ns.Settings:Get("takeRequests")
end

--- A co-DJ put a song on the player's station: it is queued (or played
--- next) without asking, and the co-DJ is told like any requester.
--- Puts a requested song on the DJ's station: queued, or (`playNext`) next.
--- A SoundCloud track the DJ has not saved is saved first, and taken out
--- again when it could not go on; one the DJ has is left as the DJ saved it.
--- With `offset` the song begins that many seconds in when its turn comes.
--- Returns its entry, or nil and why not ("cratefull", "unknown", or the
--- queue's reason).
local function putOn(track, title, artist, duration, playNext, video, offset)
    local Booth, Library = module("Booth"), module("Library")
    local entry = Library:Get(track)
    local saved = false
    if not entry then
        if not Library.IsRemoteId(track) then
            return nil, "unknown" -- a built-in song this copy does not have
        end
        local why
        -- A YouTube video asked for without its id (by an older copy)
        -- cannot be saved, and so cannot be played: "unknown".
        entry, why = Library:AddRemote(Library.SoundCloudId(track), title, artist, duration, video)
        if not entry then
            return nil, why == "full" and "cratefull" or "unknown"
        end
        saved = true
    end
    local ok, refused
    if playNext then
        ok, refused = Booth:PlayNext(entry.id, offset)
    else
        ok, refused = Booth:Enqueue(entry.id, offset)
    end
    if not ok then
        if saved then
            Library:RemoveRemote(entry.id)
        end
        return nil, refused
    end
    return entry
end

local function fromCrew(self, senderKey, message)
    local Booth = module("Booth")
    local name = module("Roster"):Display(senderKey)
    local entry = putOn(
        message.track,
        message.title,
        message.artist,
        message.duration,
        message.playNext,
        message.video,
        message.offset
    )
    if not entry then
        -- Not a song this copy has, or the queue is full. No answer: a
        -- co-DJ sending song after song would only fill the channel with
        -- refusals; the station's queue (UPNEXT) shows what went on.
        self.counters.refused = self.counters.refused + 1
        return
    end
    Booth:NoteRequested(entry.id, name)
    say(ns.L.CREW_MSG_QUEUED, name, ns.SlashCommands.TitleFrom(entry.title, message.offset))
    local outcome = message.playNext and "next" or "queued"
    module("Comm"):SendDecision({
        station = Booth.station,
        req = message.req,
        requester = senderKey,
        outcome = outcome,
    }, Booth:GetRoom())
end

--- Whether `key` is on the crew of `station`.
local function onCrew(station, key)
    for _, member in ipairs(station.crew or {}) do
        if member == key then
            return true
        end
    end
    return false
end

--- A REQUEST arrived from `senderKey` in `room`.
function Requests:OnRequest(senderKey, message, room)
    local Booth, Crew, Library = module("Booth"), module("Crew"), module("Library")
    local mine = Booth:IsOnAir() and Booth:GetRoom() == room and Booth.station == message.station
    if mine and Crew:IsMember(senderKey) then
        fromCrew(self, senderKey, message)
        return
    end
    if not mine then
        -- A co-DJ keeps the requests made of the station they help with,
        -- to answer them (the host carries the answer out).
        local Station = module("Station")
        local station = Station.stations[Station.KeyOf(room, message.station)]
        local listener = station and senderKey ~= station.djKey and not onCrew(station, senderKey)
        if listener and Crew:IsCoDJ(station) and Library.IsRemoteId(message.track) then
            self.seen[station.key] = self.seen[station.key] or {}
            self.seen[station.key][senderKey] = {
                key = senderKey,
                req = message.req,
                track = message.track,
                duration = message.duration,
                title = message.title,
                artist = message.artist,
                video = message.video ~= "" and message.video or nil,
                offset = (message.offset or 0) > 0 and message.offset or nil,
                name = module("Roster"):Display(senderKey),
                at = Compat.Uptime(),
            }
            Library:NoteHeard(message.track, message.title, message.artist)
            Events:Publish("REQUESTS_CHANGED")
        end
        return
    end
    if not ns.Settings:Get("takeRequests") or not Library.IsRemoteId(message.track) then
        self.counters.refused = self.counters.refused + 1
        return
    end
    self.counters.received = self.counters.received + 1
    local name = module("Roster"):Display(senderKey)
    -- One per listener: a new one replaces the one before.
    self.pending[senderKey] = {
        key = senderKey,
        req = message.req,
        track = message.track,
        duration = message.duration,
        title = message.title,
        artist = message.artist,
        video = message.video ~= "" and message.video or nil,
        -- Where the listener asked for it to begin (a link with a time).
        offset = (message.offset or 0) > 0 and message.offset or nil,
        name = name,
        at = Compat.Uptime(),
    }
    -- Within bounds, whoever asks: the oldest goes first.
    local list = self:GetPending()
    for index = Constants.REQUEST_LIMIT + 1, #list do
        self.pending[list[index].key] = nil
    end
    module("Library"):NoteHeard(message.track, message.title, message.artist)
    local now = Compat.Uptime()
    if not self.lastNoticeAt or now - self.lastNoticeAt >= Constants.REQUEST_NOTICE_INTERVAL then
        self.lastNoticeAt = now
        say(ns.L.REQUEST_MSG_ARRIVED, name, ns.SlashCommands.TitleFrom(message.title, message.offset))
    end
    Events:Publish("REQUESTS_CHANGED")
end

local function sorted(map)
    local list = {}
    for _, request in pairs(map or {}) do
        list[#list + 1] = request
    end
    table.sort(list, function(a, b)
        if a.at ~= b.at then
            return a.at > b.at
        end
        return a.key < b.key
    end)
    return list
end

--- The requests waiting for an answer, newest first: a list of
--- { key (the requester's), req, track, duration, title, artist, name, at }.
--- The host's, or, for a co-DJ of the station heard here, that station's.
function Requests:GetPending()
    if module("Booth"):IsOnAir() then
        return sorted(self.pending)
    end
    local station = module("Station"):GetSession()
    if station and module("Crew"):IsCoDJ(station) then
        return sorted(self.seen[station.key])
    end
    return {}
end

--- The DJ answers the request of `requesterKey`: `outcome` is "queued" (to
--- the end of the queue), "next" (to the head of it) or "declined". The
--- track is saved to the DJ's song list to be played. Returns true, or
--- false and why: "unknown" (no such request), "offair", "full" (the
--- queue), "cratefull" (the DJ's song list).
function Requests:Answer(requesterKey, outcome)
    local Booth = module("Booth")
    if not Booth:IsOnAir() then
        -- A co-DJ answers for the host, who carries the answer out.
        local station = module("Station"):GetSession()
        local seen = station and module("Crew"):IsCoDJ(station) and self.seen[station.key]
        local request = seen and seen[requesterKey]
        if not request or not Constants.REQUEST_OUTCOMES[outcome] then
            return false, seen and "unknown" or "offair"
        end
        seen[requesterKey] = nil
        module("Comm"):SendDecision({
            station = station.id,
            req = request.req,
            requester = requesterKey,
            outcome = outcome,
        }, station.room)
        Events:Publish("REQUESTS_CHANGED")
        return true
    end
    local request = self.pending[requesterKey]
    if not request or not Constants.REQUEST_OUTCOMES[outcome] then
        return false, "unknown"
    end
    if outcome ~= "declined" then
        local entry, why = putOn(
            request.track,
            request.title,
            request.artist,
            request.duration,
            outcome == "next",
            request.video,
            request.offset
        )
        if not entry then
            return false, why
        end
        Booth:NoteRequested(entry.id, request.name)
    end
    self.pending[requesterKey] = nil
    self.counters.answered = self.counters.answered + 1
    module("Comm"):SendDecision({
        station = Booth.station,
        req = request.req,
        requester = requesterKey,
        outcome = outcome,
    }, Booth:GetRoom())
    Events:Publish("REQUESTS_CHANGED")
    return true
end

--- The DJ's station ended or stopped taking requests: what waited is void.
function Requests:ClearPending()
    if next(self.pending) then
        self.pending = {}
        Events:Publish("REQUESTS_CHANGED")
    end
end

--- Every half minute: requests that waited too long are dropped, on both
--- sides, and so are this player's requests to stations that have ended.
function Requests:Sweep()
    local now, changed = Compat.Uptime(), false
    for key, request in pairs(self.pending) do
        if now - request.at > Constants.REQUEST_TTL then
            self.pending[key] = nil
            changed = true
        end
    end
    local Station = module("Station")
    for key, asked in pairs(self.asked) do
        local room, id = key:match("^(%a+):(%d+)$")
        if now - asked.at > Constants.REQUEST_TTL or not Station:Knows(room, tonumber(id)) then
            self.asked[key] = nil
            changed = true
        end
    end
    for key, requests in pairs(self.seen) do
        local room, id = key:match("^(%a+):(%d+)$")
        if not Station:Knows(room, tonumber(id)) then
            self.seen[key] = nil
            changed = true
        else
            for requester, request in pairs(requests) do
                if now - request.at > Constants.REQUEST_TTL then
                    requests[requester] = nil
                    changed = true
                end
            end
        end
    end
    if changed then
        Events:Publish("REQUESTS_CHANGED")
    end
end

function Requests:Shutdown()
    module("Scheduler"):StopTicker(SWEEP_KEY)
end
