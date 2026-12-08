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
        local station, late = self:Target()
        if not station then
            done(false, late)
            return
        end
        self.lastReq = self.lastReq % 9999999 + 1
        local track = module("Library").RemoteId(result.scId)
        local asked = {
            req = self.lastReq,
            track = track,
            title = result.title ~= "" and result.title or ns.L.TRACK_UNNAMED,
            at = Compat.Uptime(),
        }
        self.asked[station.key] = asked
        self.counters.asked = self.counters.asked + 1
        module("Library"):NoteHeard(track, result.title, result.artist)
        module("Comm"):SendRequest({
            station = station.id,
            req = self.lastReq,
            track = track,
            duration = result.duration,
            title = result.title,
            artist = result.artist,
        }, station.room)
        Events:Publish("REQUESTS_CHANGED")
        done(true, station, asked)
    end)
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
    local Station, Roster = module("Station"), module("Roster")
    if Station:HostOf(room, message.station) ~= senderKey then
        return
    end
    if Roster:KeyFor(message.requester) ~= Roster:GetPlayerKey() then
        return
    end
    local key = room .. ":" .. string.format("%.0f", message.station)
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

--- A REQUEST arrived from `senderKey` in `room`.
function Requests:OnRequest(senderKey, message, room)
    local Booth = module("Booth")
    if not self:IsTaking() or Booth:GetRoom() ~= room or Booth.station ~= message.station then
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
        say(ns.L.REQUEST_MSG_ARRIVED, name, message.title)
    end
    Events:Publish("REQUESTS_CHANGED")
end

--- The requests waiting for the DJ's answer, newest first: a list of
--- { key (the requester's), req, track, duration, title, artist, name, at }.
function Requests:GetPending()
    local list = {}
    for _, request in pairs(self.pending) do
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

--- The DJ answers the request of `requesterKey`: `outcome` is "queued" (to
--- the end of the queue), "next" (to the head of it) or "declined". The
--- track is saved to the DJ's song list to be played. Returns true, or
--- false and why: "unknown" (no such request), "offair", "full" (the
--- queue), "cratefull" (the DJ's song list).
function Requests:Answer(requesterKey, outcome)
    local request = self.pending[requesterKey]
    if not request or not Constants.REQUEST_OUTCOMES[outcome] then
        return false, "unknown"
    end
    local Booth = module("Booth")
    if not Booth:IsOnAir() then
        return false, "offair"
    end
    if outcome ~= "declined" then
        local Library = module("Library")
        local entry, why =
            Library:AddRemote(Library.SoundCloudId(request.track), request.title, request.artist, request.duration)
        if not entry then
            return false, why == "full" and "cratefull" or "unknown"
        end
        local ok, refused
        if outcome == "next" then
            ok, refused = Booth:PlayNext(entry.id)
        else
            ok, refused = Booth:Enqueue(entry.id)
        end
        if not ok then
            return false, refused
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
    if changed then
        Events:Publish("REQUESTS_CHANGED")
    end
end

function Requests:Shutdown()
    module("Scheduler"):StopTicker(SWEEP_KEY)
end
