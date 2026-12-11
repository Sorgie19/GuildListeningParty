-- Guild Listening Party: the DJ booth.
--
-- When the local player is on air, this module owns the programme: which
-- song plays, when it started, and what follows. Every change is broadcast
-- to the guild as a whole programme (Services/Comm.lua) and handed to the
-- local station (Modules/Station.lua), so the DJ hears exactly what the
-- listeners hear.
--
-- Songs start a few seconds after the DJ picks them, at a whole realm
-- second, so the message reaches everyone before the song begins. The song
-- after the current one is announced ahead of time; listeners therefore
-- change songs on time even when a message is lost. Both waits are the DJ's
-- to set: "leadTime" before a picked song, "songGap" between two songs.
--
-- What follows a song is the head of the queue, else whatever "after each
-- song" says, within the playlist the DJ has picked (or all songs).
--
-- A song need not begin at its start. The DJ can begin it partway, or jump
-- to another spot while it plays: the programme then says where the song
-- begins ("offset"), and "startAt" is when its first second would have
-- been, so every other time in the programme is worked out as always.
--
-- A queued song may have a spot to begin at too (a pasted link with a time
-- in it, a request for one): the queue keeps it beside the song, and the
-- song is announced with it ("nextOffset") while it is the next one, so
-- that it begins there for everyone without a gap.
--
-- A station is played for one room: the DJ's guild, or the party (or raid
-- group) the DJ is in. A guild can have several stations at once (up to
-- Constants.STATION_LIMIT), each with a name, and nobody takes another's
-- air: the guild master, officers and station owners may DJ, other members
-- while the decks are open, and an officer may close a station. A party has
-- one station at a time: everybody in it may DJ while the air is free, and
-- its leader may take the air from anyone.

local _, ns = ...

local Compat = ns.Compat
local Constants = ns.Constants
local Events = ns.Events

local Booth = ns:NewModule("Booth")

local HEARTBEAT_KEY = "booth.heartbeat"
local REASSERT_KEY = "booth.reassert"
local VOTES_KEY = "booth.votes"

local function module(name)
    return ns:GetModule(name)
end

local function say(fmt, ...)
    ns.Logger:Print(fmt, ...)
end

-- The next song is kept as it will be heard: `nextStartAt` is when it
-- begins to sound, `nextDuration` how long it sounds from there, and
-- `nextOffset` how far into the song that is (0 for its start).
local function clearProgramme(self)
    self.track, self.startAt, self.duration, self.offset = 0, 0, 0, 0
    self.next, self.nextStartAt, self.nextDuration, self.nextFromQueue = 0, 0, 0, false
    self.nextOffset = 0
end

-------------------------------------------------------------------------------
-- The queue
--
-- `queue` holds song numbers, first one next. `queueOffsets` says where each
-- of them begins, place for place: 0 for a song's start.
-------------------------------------------------------------------------------

--- The queue's offsets, made as long as the queue first: the two lists can
--- then never be out of step, whoever filled the queue.
local function offsetsOf(self)
    local offsets = self.queueOffsets
    for index = #offsets + 1, #self.queue do
        offsets[index] = 0
    end
    for index = #offsets, #self.queue + 1, -1 do
        offsets[index] = nil
    end
    return offsets
end

--- Puts the song `trackId` at `place` of the queue, to begin `offset`
--- seconds in.
local function addQueued(self, place, trackId, offset)
    local offsets = offsetsOf(self)
    table.insert(self.queue, place, trackId)
    table.insert(offsets, place, offset or 0)
end

--- Takes the song at `place` out of the queue. Returns its number and where
--- it begins.
local function takeQueued(self, place)
    local offsets = offsetsOf(self)
    return table.remove(self.queue, place), table.remove(offsets, place) or 0
end

local function emptyQueue(self)
    self.queue, self.queueOffsets = {}, {}
end

--- Where `track` begins for a wish to begin it `position` seconds in: that
--- second of a stream, the nearest join point of a built-in song, and the
--- start of a song that cannot be begun partway (or when nothing is wished).
local function beginFor(track, position)
    if type(position) ~= "number" or position <= 0 then
        return 0
    end
    return module("Library"):SeekPoint(track, position) or 0
end

function Booth:Initialize()
    self.onAir = false
    self.checking = false -- asking the room what is on before going on air
    self.room = "guild" -- who the station is (or was last) played for
    self.station = 0 -- this station's number: the realm time it began
    self.rev = 0 -- counts the changes within the station
    clearProgramme(self)
    self.queue = {} -- song numbers waiting to play, first one next
    self.queueOffsets = {} -- where each of them begins, place for place
    self.history = {} -- song numbers played before the current one, latest last
    self.lastTrack = nil
    self.lastStation = 0
    self.lastAssertAt = nil
    self.generation = 0 -- cancels the "song is over" timer
    self.requestedBy = {} -- song number -> name of the listener who asked for it
    self.votes = { slot = nil, voters = {} } -- votes to skip the song that is on
    self.votesSent = 0 -- the count the listeners were last told
end

-------------------------------------------------------------------------------
-- Permission
-------------------------------------------------------------------------------

--- The local player's say over the air of `room`. In the guild: 2 leadership
--- or owner, 1 a member while the decks are open, 0 none. In a party: 2 its
--- leader, 1 everybody else in it, 0 when in no party.
local function tierIn(room)
    local Roster = module("Roster")
    if room == Constants.GLOBAL_ROOM then
        -- Anybody whose app carries the global room and who is signed in to
        -- SoundCloud; nobody has more say there than anybody else.
        return module("Global"):CanDJ() and 1 or 0
    end
    if room == "party" then
        if not Roster:InGroup() then
            return 0
        end
        return Roster:IsSelfGroupLeader() and 2 or 1
    end
    local standing = Roster:GetSelfStanding()
    if standing == "owner" or standing == "leader" then
        return 2
    end
    if standing == "member" and module("Policy"):IsOpen() then
        return 1
    end
    return 0
end

--- The room a set is for. On air (or about to be): the running set's.
--- Otherwise the one the player picked (setting "djRoom"), or the other one
--- when that is not open to them: somebody in a party but in no guild plays
--- for the party without having to pick anything.
function Booth:GetRoom()
    if self.onAir or self.checking then
        return self.room
    end
    local wanted = ns.Settings:Get("djRoom")
    if tierIn(wanted) > 0 then
        return wanted
    end
    if wanted == Constants.GLOBAL_ROOM and module("Global"):IsAvailable() then
        return wanted -- picked, but not signed in yet: the booth says so
    end
    for _, room in ipairs(Constants.ROOMS) do
        if tierIn(room) > 0 then
            return room
        end
    end
    return "guild"
end

function Booth:GetTier(room)
    return tierIn(room or self:GetRoom())
end

--- Whether the local player may DJ for `room` (the room a set would be for,
--- when not given) right now; when not, the reason: "noguild", "rank" or
--- "nogroup".
function Booth:CanDJ(room)
    room = room or self:GetRoom()
    if room == Constants.GLOBAL_ROOM then
        return module("Global"):CanDJ() -- or "noapp", "signin"
    end
    if tierIn(room) > 0 then
        return true
    end
    if room == "party" then
        return false, "nogroup"
    end
    if not module("Roster"):HasGuild() then
        return false, "noguild"
    end
    return false, "rank"
end

function Booth:IsOnAir()
    return self.onAir
end

-------------------------------------------------------------------------------
-- Broadcasting
-------------------------------------------------------------------------------

--- What the player's station is called: the name they gave it, or
--- "<Name>'s Station".
function Booth:GetStationName()
    -- A station taken over keeps its name, until its new host renames it.
    if self.inherited and self.inherited.id == self.station then
        return self.inherited.name
    end
    local name =
        ns.Util.CleanName(ns.Settings:Get("stationName"), Constants.STATION_NAME_LENGTH, Constants.STATION_NAME_BYTES)
    if name ~= "" then
        return name
    end
    return self:DefaultName()
end

--- What the player's station is called until they name it: "<Name>'s
--- Station", or for the global room "<SoundCloud name>'s Station" (no
--- character name leaves the game).
function Booth:DefaultName(room)
    if (room or self:GetRoom()) == Constants.GLOBAL_ROOM then
        return module("Global"):DefaultName()
    end
    return module("Station"):DefaultName(module("Roster"):GetPlayerKey() or "?")
end

-------------------------------------------------------------------------------
-- Crossfade
--
-- With the setting "crossfade" above 0, a SoundCloud track that follows
-- another SoundCloud track starts that many seconds before the other one
-- ends, instead of after the pause between songs: the two overlap, and the
-- listeners' companion apps fade one into the other across the overlap. The
-- game cannot fade its own sounds, so a built-in song, before or after, keeps
-- the pause. A crossfade is never longer than half of either song (the part
-- of the current one that is heard, from where it began).
--
-- During the overlap the programme still names the song fading out as the
-- current one and the one fading in as the next, so that both stay on it;
-- the next becomes the current one when the song fading out is over.
-------------------------------------------------------------------------------

--- How many seconds the song that is on and `track`, following it from
--- `offset` seconds in, overlap.
local function crossfadeInto(self, track, offset)
    local Library = module("Library")
    local setting = ns.Settings:Get("crossfade")
    if setting <= 0 or self.track == 0 or not track then
        return 0
    end
    if not Library.IsRemoteId(self.track) or not Library.IsRemoteId(track.id) then
        return 0
    end
    -- Nor into or out of a YouTube video: YouTube lets one player play at a
    -- time (docs/YOUTUBE.md), so there is nothing to fade across.
    if Library.IsYouTubeId(self.track) or Library.IsYouTubeId(track.id) then
        return 0
    end
    local heard = self.duration - self.offset
    local toCome = track.seconds - (offset or 0)
    return math.max(0, math.min(setting, math.floor(heard / 2), math.floor(toCome / 2)))
end

--- How many seconds the announced next song overlaps the one that is on.
local function overlapOf(self)
    if self.track == 0 or self.next == 0 then
        return 0
    end
    return math.max(0, self.startAt + self.duration - self.nextStartAt)
end

--- Whether the two songs are sounding together right now.
local function crossfading(self)
    return overlapOf(self) > 0 and module("Clock"):Now() >= self.nextStartAt
end

--- The vote to skip setting as the STATE's `skip`: 0 off, 1 more than
--- half, 2 two-thirds.
local function skipMode()
    for index, mode in ipairs(Constants.SKIP_MODES) do
        if mode == ns.Settings:Get("skipVotes") then
            return index - 1
        end
    end
    return 0
end

--- The key of the song that is on ("track:startAt", as listeners write
--- it), or nil.
local function currentSlot(self)
    if self.track == 0 then
        return nil
    end
    if crossfading(self) then
        -- The song fading in is the one on. Its key names when its first
        -- second would have been, as every song's does.
        return self.next .. ":" .. (self.nextStartAt - self.nextOffset)
    end
    return self.track .. ":" .. self.startAt
end

--- The votes to skip the song that is on, from players who still listen,
--- and how many listen.
local function tally(self)
    local Audience = module("Audience")
    local listeners = Audience:CountFor(self.room, self.station, false)
    local votes = 0
    if self.votes.slot ~= nil and self.votes.slot == currentSlot(self) then
        for key in pairs(self.votes.voters) do
            if Audience:Listens(key, self.room, self.station) then
                votes = votes + 1
            end
        end
    end
    return votes, listeners
end

--- The programme as a STATE message's fields.
function Booth:Snapshot()
    local votes = tally(self)
    local global = self.room == Constants.GLOBAL_ROOM
    return {
        station = self.station,
        name = self:GetStationName(),
        rev = self.rev,
        track = self.track,
        startAt = self.startAt,
        duration = self.duration,
        next = self.next,
        nextStartAt = self.nextStartAt,
        nextDuration = self.nextDuration,
        nextOffset = self.nextOffset,
        offset = self.offset,
        flags = (tierIn(self.room) == 2 and Constants.FLAG_LEADER or 0)
            + (ns.Settings:Get("takeRequests") and not global and Constants.FLAG_REQUESTS or 0)
            + (self:IsSilent() and Constants.FLAG_SILENT or 0),
        version = Compat.GetAddOnVersion(),
        -- Counted afresh for every message (heartbeats and answers to a
        -- QUERY included), so that a newcomer knows the busiest station
        -- from the answers alone.
        listeners = math.min(module("Audience"):CountFor(self.room, self.station, false), Constants.MAX_LISTENERS),
        -- A global station takes no requests and no votes (docs/GLOBAL.md).
        skip = global and 0 or skipMode(),
        votes = global and 0 or math.min(votes, Constants.MAX_VOTES),
        -- The setting, or the overlap already announced when that is more
        -- (the setting was lowered meanwhile): listeners check the one
        -- against the other.
        crossfade = math.min(Constants.MAX_CROSSFADE, math.max(ns.Settings:Get("crossfade"), overlapOf(self))),
    }
end

--- Arms the timer for the moment the current song's turn is over: when the
--- next one starts, or, in a crossfade, when the one fading out is over.
local function scheduleAdvance(self)
    self.generation = self.generation + 1
    local generation = self.generation
    if not self.onAir or self.track == 0 then
        return
    end
    local at = self.startAt + self.duration
    if self.next ~= 0 and overlapOf(self) == 0 then
        at = self.nextStartAt
    end
    module("Scheduler"):After(at - module("Clock"):Now(), function()
        if self.generation == generation then
            self:Advance()
        end
    end)
end

--- Says what the SoundCloud track that is on is called. The programme only
--- carries its number, and the listeners' copies have no list to look it up
--- in.
local function sayTitle(self)
    local Library = module("Library")
    local function name(id, keepAll)
        local track = id ~= 0 and Library.IsRemoteId(id) and Library:Get(id)
        if track then
            module("Comm"):SendTrack(self.station, id, track.title, track.artist, self.room, track.video, keepAll)
        end
    end
    name(self.track)
    -- A YouTube video that is up next: the listeners' apps can only play
    -- what they were told the id of, so they are told before it starts.
    if self.next ~= self.track and Library.IsYouTubeId(self.next) then
        name(self.next, true)
    end
end

--- Sends the programme, and the name of its song where the others need it.
local function announce(self)
    self.lastAssertAt = Compat.Uptime()
    local snapshot = self:Snapshot()
    self.votesSent = snapshot.votes
    module("Comm"):SendState(snapshot, self.room)
    sayTitle(self)
end

--- Tells the room and the local station about the programme as it is now.
local function broadcast(self)
    module("Station"):SetLocal(self:Snapshot(), self.room)
    announce(self)
    scheduleAdvance(self)
    Events:Publish("BOOTH_CHANGED")
end

--- Repeats the programme for somebody who asked what is on (`spread`), or
--- who tried to take the air without knowing we are on it. At most once per
--- REASSERT_INTERVAL, and never later than that, or than QUERY_SPREAD, after
--- being asked: the asker's air check (AIR_CHECK) waits only so long, so
--- further questions must not push the answer back. An answer to a
--- question goes out at a random moment within QUERY_SPREAD, so that the
--- stations of a guild do not all answer in the same instant. With `room`,
--- only when the station is played for that room: a question asked in the
--- guild is not about a party's station.
function Booth:Reassert(room, spread)
    if not self.onAir or (room ~= nil and room ~= self.room) then
        return
    end
    local Scheduler = module("Scheduler")
    if Scheduler:IsPending(REASSERT_KEY) then
        return -- an answer is on its way already
    end
    local send = function()
        if self.onAir then
            announce(self)
            module("Crew"):Answer() -- the co-DJs, and what is queued for them
            module("Fight"):Answer() -- and the fight music
        end
    end
    local now = Compat.Uptime()
    local due = (self.lastAssertAt or -Constants.REASSERT_INTERVAL) + Constants.REASSERT_INTERVAL
    local wait = due - now
    if spread then
        wait = math.max(wait, Compat.Random() * Constants.QUERY_SPREAD)
    end
    if wait <= 0 then
        send()
        return
    end
    Scheduler:Debounce(REASSERT_KEY, wait, send)
end

-------------------------------------------------------------------------------
-- Choosing what plays next
-------------------------------------------------------------------------------

local function pickRandom(self)
    local playlist = ns.Settings:Get("playlist")
    local list = module("Library"):ListFor(playlist)
    local count = #list
    if count == 0 then
        return nil
    end
    if count == 1 then
        return list[1].id
    end
    local avoid = self.track ~= 0 and self.track or self.lastTrack
    for _ = 1, 8 do
        local track = list[math.floor(Compat.Random() * count) + 1] or list[1]
        if track.id ~= avoid then
            return track.id
        end
    end
    -- Bad luck eight times running: take the neighbour instead.
    return module("Library"):NextAfter(avoid, playlist).id
end

--- The song that should follow: the head of the queue, otherwise what the
--- autoplay setting says. Returns the song number (or nil), whether it
--- came from the queue, and where in the song it is to begin (a queued song
--- with a spot to begin at; 0 otherwise).
function Booth:PickNext()
    local Library = module("Library")
    while #self.queue > 0 do
        local track = Library:Get(self.queue[1])
        if track then
            -- Never past the song's end, should the song have changed since.
            return self.queue[1], true, math.min(offsetsOf(self)[1], math.max(0, track.seconds - 1))
        end
        takeQueued(self, 1)
    end
    local mode = ns.Settings:Get("autoplay")
    local playlist = ns.Settings:Get("playlist")
    if mode == "order" then
        local track = Library:NextAfter(self.track ~= 0 and self.track or self.lastTrack, playlist)
        return track and track.id or nil, false, 0
    elseif mode == "shuffle" then
        -- Keep a random choice that was already announced, as long as it is
        -- still in the playlist being played.
        if self.next ~= 0 and not self.nextFromQueue and Library:InPlaylist(self.next, playlist) then
            return self.next, false, 0
        end
        return pickRandom(self), false, 0
    end
    return nil, false, 0
end

--- Fills in the "next song" part of the programme. The next song starts when
--- the current one's turn and the pause after it are over, but never before
--- `earliest`: a pause the DJ shortens while it is already running must not
--- put the start in the past.
local function planNext(self, earliest)
    local id, fromQueue, offset = nil, false, 0
    if self.track ~= 0 then
        id, fromQueue, offset = self:PickNext()
    end
    local track = id and module("Library"):Get(id)
    if track then
        self.next, self.nextFromQueue = track.id, fromQueue
        self.nextOffset = offset or 0
        local fade = crossfadeInto(self, track, self.nextOffset)
        local start = fade > 0 and (self.startAt + self.duration - fade)
            or (self.startAt + self.duration + ns.Settings:Get("songGap"))
        self.nextStartAt = math.max(start, earliest or 0)
        -- As it will be heard: from its offset to its end.
        self.nextDuration = track.seconds - self.nextOffset
    else
        self.next, self.nextStartAt, self.nextDuration, self.nextFromQueue = 0, 0, 0, false
        self.nextOffset = 0
    end
end

--- The queue, the playlist, "after each song" or the pause between songs
--- changed: announce what follows afresh, unless it is about to start.
function Booth:Replan()
    if not self.onAir or self.track == 0 then
        Events:Publish("BOOTH_CHANGED")
        return
    end
    local now = module("Clock"):Now()
    local turnOver = self.next ~= 0 and self.nextStartAt or (self.startAt + self.duration + ns.Settings:Get("songGap"))
    if turnOver - now < Constants.NEXT_LOCK then
        -- Too close: listeners may already have acted on what was announced.
        -- The change is picked up when the song's turn is over.
        Events:Publish("BOOTH_CHANGED")
        return
    end
    local before, beforeAt, beforeOffset = self.next, self.nextStartAt, self.nextOffset
    planNext(self, math.ceil(now + Constants.NEXT_LOCK))
    if self.next ~= before or self.nextStartAt ~= beforeAt or self.nextOffset ~= beforeOffset then
        self.rev = self.rev + 1
        broadcast(self)
    else
        Events:Publish("BOOTH_CHANGED")
    end
end

-------------------------------------------------------------------------------
-- Going on and off air
-------------------------------------------------------------------------------

local function reset(self)
    self.onAir = false
    self.checking = false
    self.generation = self.generation + 1
    clearProgramme(self)
    emptyQueue(self)
    self.history = {}
    self.requestedBy = {}
    self.votes = { slot = nil, voters = {} }
    module("Scheduler"):StopTicker(HEARTBEAT_KEY)
    module("Scheduler"):CancelDebounce(REASSERT_KEY)
    module("Scheduler"):CancelDebounce(VOTES_KEY)
    self.inherited = nil
    module("Crew"):Reset()
    module("Fight"):Reset()
    -- The requests that waited for this station are void.
    module("Requests"):ClearPending()
end

--- A number for a new station in `room`: the realm time it begins, but later
--- than our own previous station and than every station known there (in a
--- party, the one being taken over).
local function newNumber(self, room)
    local highest = module("Station"):HighestNumber(room)
    local id = math.max(Compat.ServerTime(), self.lastStation + 1, highest + 1)
    self.lastStation = id
    return id
end

local function start(self, room)
    -- A DJ hears their own station: going on air tunes them in.
    if not ns.Settings:Get("tunedIn") then
        ns.Settings:Set("tunedIn", true)
    end
    self.onAir = true
    self.checking = false
    self.room = room
    self.station = newNumber(self, room)
    self.rev = 1
    self.onAirAt, self.lastBeatAt, self.stalledAt = Compat.Uptime(), Compat.Uptime(), nil
    clearProgramme(self)
    self.history = {}
    module("Scheduler"):StartTicker(HEARTBEAT_KEY, Constants.HEARTBEAT, function()
        self:Heartbeat()
    end)
    if room == "party" then
        say(ns.L.BOOTH_MSG_ON_AIR_PARTY)
    elseif room == Constants.GLOBAL_ROOM then
        self.globalNoted = nil
        say(ns.L.BOOTH_MSG_ON_AIR_GLOBAL, self:GetStationName())
    else
        say(ns.L.BOOTH_MSG_ON_AIR, self:GetStationName())
    end
    broadcast(self)
    module("Fight"):Answer()
    -- The songs lined up before the station began (see lineUp): the first
    -- goes on, the rest stay queued behind it.
    while #self.queue > 0 do
        local first, offset = takeQueued(self, 1)
        if module("Library"):Get(first) then
            self:Play(first, offset)
            break
        end
    end
end

--- Whether the guild has as many stations on air as it may.
local function guildFull()
    return module("Station"):CountLive("guild") >= Constants.STATION_LIMIT
end

--- The player asked to go on air, for `room` or for the room GetRoom() says:
--- in the guild that starts a station of their own, in a party it takes the
--- party's air. Returns a code and, for some, a name:
---   "checking"  asking the room what is on; starts by itself
---   "confirm"   <name> is on the party's air and may be taken over: ask,
---               then Takeover()
---   "taken"     <name> is on the party's air and may not be taken over
---   "full"      the guild has as many stations on air as it may
---   "onair"     already on air
---   "noguild", "rank", "nogroup", "empty", "lockdown"   not possible, and why
function Booth:Request(room)
    if self.onAir then
        return "onair"
    end
    if self.checking then
        return "checking"
    end
    room = room or self:GetRoom()
    local allowed, why = self:CanDJ(room)
    if not allowed then
        return why
    end
    if module("Library"):Count() == 0 then
        return "empty"
    end
    if room == Constants.GLOBAL_ROOM then
        -- Nobody holds the global air and nothing has to be asked first:
        -- the website keeps the numbers apart (GSTATUS "taken" renumbers).
        start(self, room)
        return "started"
    end
    if module("Comm"):IsBlocked() then
        return "lockdown"
    end
    -- A station in the other room is no obstacle: it goes on there.
    if room == "party" then
        local other = module("Station"):GetAirHolder(room)
        if other then
            if tierIn(room) == 2 then
                self.askedRoom = room
                return "confirm", other.djName
            end
            return "taken", other.djName
        end
    elseif guildFull() then
        return "full"
    end

    -- Ask what is on: in a party somebody may be on air whom we simply have
    -- not heard yet, and in the guild the stations we have not heard count
    -- too (and the new number must be higher than theirs).
    self.checking = true
    self.room = room
    module("Station"):Query(true, room)
    Events:Publish("BOOTH_CHANGED")
    module("Scheduler"):After(Constants.AIR_CHECK, function()
        if not self.checking then
            return
        end
        self.checking = false
        local found = module("Station"):GetAirHolder(room)
        if found then
            say(tierIn(room) == 2 and ns.L.BOOTH_MSG_TAKEN_LEADER or ns.L.BOOTH_MSG_TAKEN, found.djName)
            Events:Publish("BOOTH_CHANGED")
            return
        end
        if room == "guild" and guildFull() then
            say(ns.L.BOOTH_MSG_FULL, Constants.STATION_LIMIT)
            Events:Publish("BOOTH_CHANGED")
            return
        end
        if not self:CanDJ(room) or module("Comm"):IsBlocked() then
            Events:Publish("BOOTH_CHANGED")
            return
        end
        start(self, room)
    end)
    return "checking"
end

--- Takes a party's air from whoever has it. Only for its leader, and only
--- after the player confirmed. The room is the one Request() asked about.
--- (In the guild nobody takes another's air: each DJ has a station.)
function Booth:Takeover(room)
    if self.onAir then
        return false, "onair"
    end
    room = room or self.askedRoom or self:GetRoom()
    self.askedRoom = nil
    local allowed, why = self:CanDJ(room)
    if not allowed then
        return false, why
    end
    if room ~= "party" then
        return false, "guild"
    end
    if tierIn(room) ~= 2 and module("Station"):GetAirHolder(room) then
        return false, "taken"
    end
    if module("Comm"):IsBlocked() then
        return false, "lockdown"
    end
    self.checking = false
    start(self, room)
    return true
end

--- Goes off air. `reason` is "ended" (the player chose to), "revoked" (the
--- player may no longer DJ), "left" (the player left the party) or
--- "closed" (an officer, `byKey`, closed the station).
function Booth:GoOffAir(reason, byKey)
    if not self.onAir then
        return false
    end
    local station, rev, room = self.station, self.rev + 1, self.room
    -- Going off air by choice with co-DJs: they carry the station on.
    local handover = (reason == nil or reason == "ended") and module("Crew"):HasCrew()
    reset(self)
    local word = handover and "handover" or (reason == "closed" and "closed" or "off")
    module("Comm"):SendEnd(station, rev, room, word)
    module("Station"):ClearLocal(reason or "ended")
    if reason == "revoked" then
        say(ns.L.BOOTH_MSG_REVOKED)
    elseif reason == "left" then
        say(ns.L.BOOTH_MSG_LEFT_PARTY)
    elseif reason == "closed" then
        say(ns.L.BOOTH_MSG_CLOSED, module("Roster"):Display(byKey or "?"))
    elseif reason == "signin" then
        say(ns.L.BOOTH_MSG_GLOBAL_SIGNIN)
    elseif reason == "noapp" then
        say(ns.L.BOOTH_MSG_GLOBAL_NOAPP)
    elseif reason == "banned" then
        say(ns.L.BOOTH_MSG_GLOBAL_BANNED)
    elseif reason == "removed" then
        say(ns.L.BOOTH_MSG_GLOBAL_REMOVED)
    elseif reason == "full" then
        say(ns.L.BOOTH_MSG_GLOBAL_FULL)
    elseif reason == "name" then
        say(ns.L.BOOTH_MSG_GLOBAL_NAME_OFF)
    elseif handover then
        say(ns.L.BOOTH_MSG_HANDED_OVER)
    else
        say(ns.L.BOOTH_MSG_OFF_AIR)
    end
    Events:Publish("BOOTH_CHANGED")
    return true
end

--- An officer closed this station (the station module checked who): off
--- air, and everyone is told why.
function Booth:OnClosed(byKey)
    if self.onAir and self.room == "guild" then
        self:GoOffAir("closed", byKey)
    end
end

--- A party's leader took its air. The station is already following them;
--- nothing is sent.
function Booth:StepDown(byKey)
    if not self.onAir then
        return
    end
    -- Nothing more of it goes out: a programme still waiting is withdrawn.
    module("Comm"):Withdraw(Constants.MSG.STATE, self.room)
    reset(self)
    say(ns.L.BOOTH_MSG_TAKEN_OVER, module("Roster"):Display(byKey))
    Events:Publish("BOOTH_CHANGED")
end

--- Another guild station began in the same second under the same number,
--- and keeps it (its host's name sorts first): ours goes on under a new
--- number, which listeners see as a new station. The programme stays.
function Booth:Renumber()
    if not self.onAir then
        return
    end
    self.station = newNumber(self, self.room)
    self.rev = 1
    broadcast(self)
end

--- A song a station taken over had queued: this copy's own entry for it,
--- saved first when it is a SoundCloud track this copy does not have yet
--- (named as heard, or "SoundCloud track"). Nil for a built-in song this
--- copy lacks.
local function adopt(entry)
    local Library = module("Library")
    local known = Library:Get(entry.track)
    if known or not Library.IsRemoteId(entry.track) then
        return known
    end
    local heard = Library:Describe(entry.track)
    local title = heard and heard.title or ns.L.TRACK_UNNAMED
    -- A YouTube video this copy was never told the id of cannot be saved
    -- (AddRemote refuses it), and so is left out of what is taken over.
    return Library:AddRemote(
        Library.SoundCloudId(entry.track),
        title,
        heard and heard.artist or "",
        entry.duration,
        heard and heard.video
    )
end

--- A co-DJ takes `station` (a listener's entry of it) over: the same number
--- and name, the programme as it stands (so nothing is interrupted), then
--- the songs its host had queued, then this player's own playlist. The crew
--- is set by the crew module. Returns whether it went on air.
function Booth:Inherit(station)
    if self.onAir then
        return false
    end
    local Clock = module("Clock")
    self.onAir = true
    self.checking = false
    self.room = station.room
    self.station = station.id
    self.lastStation = math.max(self.lastStation, station.id)
    self.rev = math.max(station.rev, 0) + 1
    self.onAirAt, self.lastBeatAt, self.stalledAt = Compat.Uptime(), Compat.Uptime(), nil
    self.inherited = { id = station.id, name = station.name }
    clearProgramme(self)
    emptyQueue(self)
    self.history = {}
    self.requestedBy = {}
    self.votes = { slot = nil, voters = {} }
    -- The programme as the old host left it.
    local now = Clock:Now()
    local first, second = station.slots[1], station.slots[2]
    if first and now >= first.startAt + first.duration then
        first, second = second, nil
    end
    if first then
        self.track, self.startAt, self.duration, self.offset = first.track, first.startAt, first.duration, first.offset
        self.lastTrack = first.track
    end
    if second then
        -- A listener's slot says when the song's first second would have
        -- been; the booth keeps the next song as it will be heard.
        local offset = second.offset or 0
        self.next, self.nextOffset = second.track, offset
        self.nextStartAt, self.nextDuration = second.startAt + offset, second.duration - offset
    end
    -- The SoundCloud tracks and videos the programme names are kept, as the
    -- queue's are below: this copy has to say what they are called (and for
    -- a video, which one it is) to whoever tunes in from now on.
    for _, slot in ipairs({ first, second }) do
        adopt(slot)
    end
    for _, entry in ipairs(station.upnext or {}) do
        local track = adopt(entry)
        if track and #self.queue < Constants.QUEUE_LIMIT then
            addQueued(self, #self.queue + 1, track.id, beginFor(track, entry.offset))
        end
    end
    module("Scheduler"):StartTicker(HEARTBEAT_KEY, Constants.HEARTBEAT, function()
        self:Heartbeat()
    end)
    say(ns.L.CREW_MSG_YOU_TOOK_OVER, station.name)
    broadcast(self)
    module("Crew"):SendCrew()
    module("Crew"):SendUpnext()
    -- The station's fight music is now this player's (none, said so).
    module("Fight"):Send()
    if self.track == 0 and #self.queue > 0 then
        self:Play(takeQueued(self, 1))
    elseif self.track ~= 0 and self.next == 0 then
        self:Replan()
    end
    return true
end

--- The game lets messages through again after blocking them: the room hears
--- the programme as it is now (saying whether the station was silent), not
--- one that waited.
function Booth:OnUnblocked()
    if self.onAir then
        announce(self)
    end
end

--- Logout while on air: say goodbye directly, no timer will run again.
function Booth:OnLogout()
    if self.onAir then
        local word = module("Crew"):HasCrew() and "handover" or "off"
        module("Comm"):SendEndNow(self.station, self.rev + 1, self.room, word)
        self.onAir = false
    end
end

--- The DJ may no longer play for the room the set is for: off air.
local function stepOut(self)
    if self.room == Constants.GLOBAL_ROOM then
        local _, why = self:CanDJ(self.room)
        self:GoOffAir(why == "signin" and "signin" or "noapp")
        return
    end
    self:GoOffAir(self.room == "party" and "left" or "revoked")
end

--- What the website said about the player's global station (GSTATUS, see
--- docs/GLOBAL.md): on the list, or why not.
function Booth:OnGlobalStatus(station, result)
    if not self.onAir or self.room ~= Constants.GLOBAL_ROOM or station ~= self.station then
        return
    end
    local RESULT = Constants.GLOBAL_RESULT
    if result == RESULT.TAKEN then
        -- Somebody else's station has that number: ours takes a new one.
        self:Renumber()
    elseif result == RESULT.SIGNIN then
        self:GoOffAir("signin")
    elseif result == RESULT.BANNED then
        self:GoOffAir("banned")
    elseif result == RESULT.ENDED then
        self:GoOffAir("removed")
    elseif result == RESULT.FULL then
        -- As many global stations are on air as the website lets be.
        self:GoOffAir("full")
    elseif result == RESULT.NAME then
        if ns.Settings:Get("stationName") == "" then
            -- Not even the default name: nothing to fall back on.
            self:GoOffAir("name")
            return
        end
        -- The website would not list that name: the station goes on under
        -- the default one.
        ns.Settings:Set("stationName", "")
        say(ns.L.BOOTH_MSG_GLOBAL_NAME, self:GetStationName())
    elseif result == RESULT.OFFLINE then
        if not self.globalNoted then
            self.globalNoted = true
            say(ns.L.BOOTH_MSG_GLOBAL_OFFLINE)
        end
    elseif result == RESULT.LISTED then
        if self.globalNoted then
            self.globalNoted = nil
            say(ns.L.BOOTH_MSG_GLOBAL_BACK)
        end
        Events:Publish("BOOTH_CHANGED")
    end
end

--- Every HEARTBEAT seconds while on air.
--- Whether the room may lately have stopped hearing this station: its
--- messages were blocked while it was on air (chat lockdown), or the game
--- stood still (a heartbeat long overdue). Every STATE says so (FLAG_SILENT),
--- and a contest under one number is settled by it first (Modules/Crew.lua).
function Booth:IsSilent()
    if not self.onAir then
        return false
    end
    local now = Compat.Uptime()
    local window = Constants.SILENT_WINDOW
    local blockedAt = module("Comm"):LastBlockedAt()
    if blockedAt and blockedAt >= (self.onAirAt or 0) and now - blockedAt <= window then
        return true
    end
    local overdue = Constants.HEARTBEAT + Constants.STALL_GRACE
    if self.lastBeatAt and now - self.lastBeatAt > overdue then
        return true -- standing still right now: no heartbeat for that long
    end
    return self.stalledAt ~= nil and now - self.stalledAt <= window
end

function Booth:Heartbeat()
    if not self.onAir then
        return
    end
    local now = Compat.Uptime()
    if self.lastBeatAt and now - self.lastBeatAt > Constants.HEARTBEAT + Constants.STALL_GRACE then
        self.stalledAt = now
    end
    self.lastBeatAt = now
    if not self:CanDJ(self.room) then
        stepOut(self)
        return
    end
    announce(self)
    module("Crew"):Heartbeat()
    module("Fight"):Heartbeat()
end

--- The roster, the party or the open decks setting changed under a DJ.
function Booth:Reevaluate()
    if self.onAir and not self:CanDJ(self.room) then
        stepOut(self)
    else
        Events:Publish("BOOTH_CHANGED")
    end
end

-------------------------------------------------------------------------------
-- The DJ's controls
-------------------------------------------------------------------------------

--- Notes that the song `trackId` was played, for "previous song".
local function remember(self, trackId)
    if not trackId or trackId == 0 then
        return
    end
    self.history[#self.history + 1] = trackId
    if #self.history > Constants.HISTORY_LIMIT then
        table.remove(self.history, 1)
    end
end

--- Puts a song on: for everyone at once, "leadTime" seconds from now, from
--- `offset` seconds into it (0, or one of its join points).
local function putOn(self, track, offset, keepNext)
    local Clock = module("Clock")
    local beginAt = math.ceil(Clock:Now() + ns.Settings:Get("leadTime"))
    if not Clock:IsCalibrated() then
        -- Only whole seconds are known yet: the real time may be almost a
        -- second later, so allow for it and never cut the lead short.
        beginAt = beginAt + 1
    end
    -- Another song replaces the one on (not a jump within it, and not a
    -- step back, which takes its song off the history instead).
    if not keepNext and not self.goingBack and self.track ~= track.id then
        remember(self, self.track)
    end
    self.track = track.id
    self.startAt = beginAt - offset
    self.offset = offset
    self.duration = track.seconds
    self.lastTrack = track.id
    if not keepNext then
        self.next, self.nextFromQueue = 0, false
    end
    planNext(self)
    self.rev = self.rev + 1
    broadcast(self)
end

--- Plays a song now: for everyone at once, "leadTime" seconds from now. With
--- `position` (seconds into the song) it begins there, at the nearest join
--- point, instead of at its start.
function Booth:Play(trackId, position)
    if not self.onAir then
        return false, "offair"
    end
    local Library = module("Library")
    local track = Library:Get(trackId)
    if not track then
        return false, "unknown"
    end
    local offset = 0
    if position and position > 0 then
        offset = Library:SeekPoint(track, position)
        if not offset then
            return false, "noseek"
        end
    end
    putOn(self, track, offset, false)
    return true
end

--- Jumps to `position` seconds into the song that is on, for everyone: to
--- the nearest join point, or to the song's start. What was announced to
--- follow still follows.
function Booth:Seek(position)
    if not self.onAir then
        return false, "offair"
    end
    if crossfading(self) then
        self:Advance() -- the song that is on is the one fading in
    end
    local Library = module("Library")
    local track = self.track ~= 0 and Library:Get(self.track)
    if not track then
        return false, "nosong"
    end
    local offset = Library:SeekPoint(track, math.max(0, position or 0))
    if not offset then
        return false, "noseek"
    end
    putOn(self, track, offset, true)
    return true
end

--- Goes back to the song played before this one, for everyone, as the back
--- button of any player does: the song that was on comes next (at the head
--- of the queue), so that skipping returns to it.
function Booth:Previous()
    if not self.onAir then
        return false, "offair"
    end
    if crossfading(self) then
        self:Advance() -- the song that is on is the one fading in
    end
    local Library = module("Library")
    local previous
    while not previous and #self.history > 0 do
        local id = table.remove(self.history)
        if Library:Get(id) and id ~= self.track then
            previous = id
        end
    end
    if not previous then
        return false, "noprevious"
    end
    if self.track ~= 0 and #self.queue < Constants.QUEUE_LIMIT then
        -- From where it was begun (or last jumped to), not from its start:
        -- a long set begun partway comes back at that spot.
        addQueued(self, 1, self.track, self.offset)
    end
    self.goingBack = true
    local ok, why = self:Play(previous)
    self.goingBack = nil
    return ok, why
end

--- Whether there is a song to go back to.
function Booth:HasPrevious()
    return self.onAir and #self.history > 0
end

--- Stops the music but stays on air.
function Booth:Stop()
    if not self.onAir then
        return false, "offair"
    end
    clearProgramme(self)
    self.rev = self.rev + 1
    broadcast(self)
    return true
end

--- Cuts to the next song (the queue first, then autoplay). Stops the music
--- when there is nothing to cut to.
function Booth:Skip()
    if not self.onAir then
        return false, "offair"
    end
    if crossfading(self) then
        -- The song fading in is the one on: it is the one to skip.
        self:Advance()
    end
    local id, fromQueue, offset = self.next, self.nextFromQueue, self.nextOffset
    if id == 0 then
        id, fromQueue, offset = self:PickNext()
    end
    if not id then
        return self:Stop()
    end
    if fromQueue and self.queue[1] == id then
        takeQueued(self, 1)
    end
    return self:Play(id, offset)
end

-------------------------------------------------------------------------------
-- Vote to skip
--
-- With the setting "skipVotes" on, listeners may vote to skip the song that
-- is on (VOTE, naming the song). The DJ's copy counts the voters among the
-- station's listeners of the moment (fresh LISTEN messages naming it): a
-- vote from somebody who stopped listening no longer counts, and the
-- listeners who are left are what the votes are measured against. It skips
-- when the votes are more than half of the listeners ("half"), or at least
-- two-thirds of them ("twothirds"), and at least SKIP_MIN_VOTES. The STATE
-- carries the count, so that listeners see "2 of 5". Votes are for one
-- song: a vote naming another is ignored.
-------------------------------------------------------------------------------

--- Whether `votes` of `listeners` are enough under `mode` (1 half, 2
--- two-thirds).
local function enough(mode, votes, listeners)
    if votes < Constants.SKIP_MIN_VOTES then
        return false
    elseif mode == 1 then
        return votes * 2 > listeners
    elseif mode == 2 then
        return votes * 3 >= listeners * 2
    end
    return false
end

--- A VOTE arrived from `senderKey` in `room`.
function Booth:OnVote(senderKey, message, room)
    if not self.onAir or room ~= self.room or message.station ~= self.station then
        return
    end
    local slot = currentSlot(self)
    if not slot or message.slot ~= slot then
        return -- a vote about a song that is over, or not yet on
    end
    if module("Crew"):IsMember(senderKey) then
        -- A co-DJ's vote decides: the song is skipped.
        say(ns.L.CREW_MSG_SKIPPED, module("Roster"):Display(senderKey))
        self.votes = { slot = nil, voters = {} }
        self:Skip()
        return
    end
    if skipMode() == 0 then
        return
    end
    if self.votes.slot ~= slot then
        self.votes = { slot = slot, voters = {} }
    end
    self.votes.voters[senderKey] = true
    self:CheckVotes()
end

--- Skips when the votes are enough; otherwise tells the listeners the count
--- when it changed (a vote came, or a voter or listener went).
function Booth:CheckVotes()
    local mode = skipMode()
    if not self.onAir or mode == 0 or not currentSlot(self) then
        return
    end
    local votes, listeners = tally(self)
    if enough(mode, votes, listeners) then
        self.votes = { slot = nil, voters = {} }
        say(ns.L.BOOTH_MSG_VOTED_SKIP, votes, listeners)
        self:Skip()
        return
    end
    if votes ~= self.votesSent then
        -- A moment later, so that a burst of votes goes out as one message.
        module("Scheduler"):Debounce(VOTES_KEY, 0.5, function()
            if self.onAir then
                announce(self)
                Events:Publish("BOOTH_CHANGED")
            end
        end)
    end
end

--- Off air, somebody who may DJ lines songs up for the station they are
--- about to start: they wait in the queue, and when the station begins the
--- first one goes on (see start). `first` puts the song at the head, and
--- `position` is where in the song it is to begin (see Enqueue).
--- Returns true and "waiting", or false and why not.
local function lineUp(self, trackId, first, position)
    if not self:CanDJ(self:GetRoom()) then
        return false, "offair"
    end
    local track = module("Library"):Get(trackId)
    if not track then
        return false, "unknown"
    end
    if #self.queue >= Constants.QUEUE_LIMIT then
        return false, "full"
    end
    addQueued(self, first and 1 or #self.queue + 1, trackId, beginFor(track, position))
    Events:Publish("BOOTH_CHANGED")
    return true, "waiting"
end

--- Adds a song to the end of the queue. With nothing playing, the queue
--- starts right away. Off air, the song waits for the station to start
--- (true and "waiting"). With `position` (seconds into the song) it begins
--- there when its turn comes: at that second of a stream, at the nearest
--- join point of a built-in song.
function Booth:Enqueue(trackId, position)
    if not self.onAir then
        return lineUp(self, trackId, false, position)
    end
    local track = module("Library"):Get(trackId)
    if not track then
        return false, "unknown"
    end
    if #self.queue >= Constants.QUEUE_LIMIT then
        return false, "full"
    end
    addQueued(self, #self.queue + 1, trackId, beginFor(track, position))
    if self.track == 0 then
        return self:Play(takeQueued(self, 1))
    end
    self:Replan()
    return true
end

function Booth:ClearQueue()
    emptyQueue(self)
    self:Replan()
end

--- Puts a song at the head of the queue, so that it plays next (a request
--- the DJ answered with Play next). With nothing playing it starts at once.
--- Off air, it is the song the station starts with. `position` as for
--- Enqueue.
function Booth:PlayNext(trackId, position)
    if not self.onAir then
        return lineUp(self, trackId, true, position)
    end
    local track = module("Library"):Get(trackId)
    if not track then
        return false, "unknown"
    end
    if #self.queue >= Constants.QUEUE_LIMIT then
        return false, "full"
    end
    addQueued(self, 1, trackId, beginFor(track, position))
    if self.track == 0 then
        return self:Play(takeQueued(self, 1))
    end
    self:Replan()
    return true
end

--- Where the song at place `index` of the queue begins, in seconds into it
--- (0 for its start).
function Booth:QueuedOffset(index)
    return offsetsOf(self)[index] or 0
end

--- A listener asked for the song `trackId`, and the DJ took it: their
--- name goes with it in the queue and in Up next.
function Booth:NoteRequested(trackId, name)
    self.requestedBy[trackId] = name
    Events:Publish("BOOTH_CHANGED")
end

--- Moves the song at place `index` of the queue up (-1) or down (1).
function Booth:MoveQueued(index, delta)
    local target = index + delta
    if not self.queue[index] or not self.queue[target] then
        return false
    end
    local offsets = offsetsOf(self)
    self.queue[index], self.queue[target] = self.queue[target], self.queue[index]
    offsets[index], offsets[target] = offsets[target], offsets[index]
    self:Replan()
    return true
end

--- Takes the song at place `index` out of the queue.
function Booth:RemoveQueued(index)
    if not self.queue[index] then
        return false
    end
    takeQueued(self, index)
    self:Replan()
    return true
end

--- The current song's turn is over.
function Booth:Advance()
    if not self.onAir then
        return
    end
    if self.next ~= 0 then
        -- The announced song has started everywhere; make it the current one.
        if self.nextFromQueue and self.queue[1] == self.next then
            takeQueued(self, 1)
        end
        remember(self, self.track)
        -- Begun partway, the song's first second would have been that much
        -- before it began to sound: the same song (and the same key) that
        -- the listeners worked out from "nextOffset".
        local offset = self.nextOffset
        self.track, self.startAt, self.duration = self.next, self.nextStartAt - offset, self.nextDuration + offset
        self.offset = offset
        self.lastTrack = self.track
        self.next, self.nextFromQueue, self.nextOffset = 0, false, 0
        -- After a crossfade this comes when the song fading in is already
        -- some way in: what follows it is never announced too late.
        planNext(self, math.ceil(module("Clock"):Now() + Constants.NEXT_LOCK))
        self.rev = self.rev + 1
        broadcast(self)
        return
    end
    -- Nothing was announced. Something may have been queued since.
    local id, fromQueue, offset = self:PickNext()
    if id then
        if fromQueue then
            takeQueued(self, 1)
        end
        self:Play(id, offset)
        return
    end
    clearProgramme(self)
    self.rev = self.rev + 1
    broadcast(self)
end

function Booth:OnSettingChanged(key)
    if key == "autoplay" or key == "playlist" or key == "songGap" or key == "crossfade" then
        self:Replan()
    elseif key == "stationName" then
        self.inherited = nil -- a name of the new host's own
        -- Renamed on air: everyone sees the new name with a new programme.
        if self.onAir then
            self.rev = self.rev + 1
            broadcast(self)
        else
            Events:Publish("BOOTH_CHANGED")
        end
    elseif key == "skipVotes" then
        -- Listeners see at once whether they may vote, and how many must.
        self.votes = { slot = nil, voters = {} }
        if self.onAir then
            self.rev = self.rev + 1
            broadcast(self)
        else
            Events:Publish("BOOTH_CHANGED")
        end
    elseif key == "takeRequests" then
        -- Listeners see at once whether they may ask for songs.
        if not ns.Settings:Get("takeRequests") then
            module("Requests"):ClearPending()
        end
        if self.onAir then
            self.rev = self.rev + 1
            broadcast(self)
        else
            Events:Publish("BOOTH_CHANGED")
        end
    elseif key == "djRoom" then
        Events:Publish("BOOTH_CHANGED")
    end
end

--- Names the player's station (empty: "<Name>'s Station"). The text is
--- cleaned first: no control characters or ";", at most
--- STATION_NAME_LENGTH characters. Returns the name the station now has.
function Booth:SetStationName(text)
    local name = ns.Util.CleanName(text, Constants.STATION_NAME_LENGTH, Constants.STATION_NAME_BYTES)
    ns.Settings:Set("stationName", name)
    return self:GetStationName()
end

-------------------------------------------------------------------------------
-- What to show
-------------------------------------------------------------------------------

--- A description of the booth for the window and the commands.
function Booth:GetView()
    local Library = module("Library")
    local room = self:GetRoom()
    local allowed, reason = self:CanDJ(room)
    local view = {
        onAir = self.onAir,
        checking = self.checking,
        canDJ = allowed,
        reason = reason,
        tier = tierIn(room),
        -- Who a set is, or would be, played for, and which rooms the player
        -- could play for at all.
        room = room,
        -- The global room is offered whenever the app carries it, also to a
        -- player not signed in yet (who is then told to sign in).
        rooms = {
            guild = tierIn("guild") > 0,
            party = tierIn("party") > 0,
            global = module("Global"):IsAvailable(),
        },
        stationName = self:GetStationName(),
        defaultName = self:DefaultName(room),
        global = room == Constants.GLOBAL_ROOM,
        listeners = self.onAir and module("Audience"):CountFor(self.room, self.station, false) or 0,
        -- The guild has as many stations as it may (and none is ours).
        full = not self.onAir and room == "guild" and guildFull(),
        autoplay = ns.Settings:Get("autoplay"),
        playlist = Library:GetPlaylist(ns.Settings:Get("playlist")),
        trackId = self.track,
        offset = self.offset,
        queue = {},
    }
    -- Jumping about in a song needs its join pieces.
    local current = self.track ~= 0 and Library:Get(self.track)
    view.canSeek = self.onAir and current and Library:SeekPoint(current, 0) ~= nil or false
    -- Who asked for a song, beside the queue (queueBy) and Up next (nextBy).
    view.queueBy, view.takeRequests = {}, ns.Settings:Get("takeRequests")
    -- Votes to skip the song that is on, of how many listening.
    view.skipVotes = ns.Settings:Get("skipVotes")
    if self.onAir and skipMode() > 0 then
        view.votes, view.voteOf = tally(self)
    end
    -- Where a queued song begins, when not at its start (queueOffsets, by
    -- place, and nextOffset for the song announced).
    view.queueOffsets = {}
    local offsets = offsetsOf(self)
    for index, id in ipairs(self.queue) do
        view.queue[index] = Library:Get(id)
        view.queueBy[index] = self.requestedBy[id]
        view.queueOffsets[index] = offsets[index] > 0 and offsets[index] or nil
    end
    if self.next ~= 0 then
        view.next = Library:Get(self.next)
        view.nextFromQueue = self.nextFromQueue
        view.nextBy = self.requestedBy[self.next]
        view.nextOffset = self.nextOffset > 0 and self.nextOffset or nil
    end
    return view
end
