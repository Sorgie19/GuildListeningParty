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
-- A set is played for one room: the DJ's guild, or the party (or raid group)
-- the DJ is in. One DJ is on air in a room at a time. In the guild, the
-- guild master, officers and station owners may take the air from anyone;
-- other members may only DJ while the decks are open and the air is free.
-- In a party everybody may DJ, and its leader may take the air from anyone.

local _, ns = ...

local Compat = ns.Compat
local Constants = ns.Constants
local Events = ns.Events

local Booth = ns:NewModule("Booth")

local HEARTBEAT_KEY = "booth.heartbeat"
local REASSERT_KEY = "booth.reassert"

local function module(name)
    return ns:GetModule(name)
end

local function say(fmt, ...)
    ns.Logger:Print(fmt, ...)
end

local function clearProgramme(self)
    self.track, self.startAt, self.duration, self.offset = 0, 0, 0, 0
    self.next, self.nextStartAt, self.nextDuration, self.nextFromQueue = 0, 0, 0, false
end

function Booth:Initialize()
    self.onAir = false
    self.checking = false -- asking the room whether the air is free
    self.room = "guild" -- who the set is (or was last) played for
    self.session = 0 -- this set's number: the realm time it began
    self.rev = 0 -- counts the changes within the set
    clearProgramme(self)
    self.queue = {} -- song numbers waiting to play, first one next
    self.lastTrack = nil
    self.lastSession = 0
    self.lastAssertAt = nil
    self.generation = 0 -- cancels the "song is over" timer
end

-------------------------------------------------------------------------------
-- Permission
-------------------------------------------------------------------------------

--- The local player's say over the air of `room`. In the guild: 2 leadership
--- or owner, 1 a member while the decks are open, 0 none. In a party: 2 its
--- leader, 1 everybody else in it, 0 when in no party.
local function tierIn(room)
    local Roster = module("Roster")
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

--- The programme as a STATE message's fields.
function Booth:Snapshot()
    return {
        session = self.session,
        rev = self.rev,
        track = self.track,
        startAt = self.startAt,
        duration = self.duration,
        next = self.next,
        nextStartAt = self.nextStartAt,
        nextDuration = self.nextDuration,
        offset = self.offset,
        flags = tierIn(self.room) == 2 and Constants.FLAG_LEADER or 0,
        version = Compat.GetAddOnVersion(),
    }
end

--- Arms the timer for the moment the current song's turn is over.
local function scheduleAdvance(self)
    self.generation = self.generation + 1
    local generation = self.generation
    if not self.onAir or self.track == 0 then
        return
    end
    local at = self.next ~= 0 and self.nextStartAt or (self.startAt + self.duration)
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
    if self.track == 0 or not Library.IsRemoteId(self.track) then
        return
    end
    local track = Library:Get(self.track)
    if track then
        module("Comm"):SendTrack(self.session, self.track, track.title, track.artist, self.room)
    end
end

--- Sends the programme, and the name of its song where the others need it.
local function announce(self)
    self.lastAssertAt = Compat.Uptime()
    module("Comm"):SendState(self:Snapshot(), self.room)
    sayTitle(self)
end

--- Tells the room and the local station about the programme as it is now.
local function broadcast(self)
    module("Station"):SetLocal(self:Snapshot(), self.room)
    announce(self)
    scheduleAdvance(self)
    Events:Publish("BOOTH_CHANGED")
end

--- Repeats the programme for somebody who asked what is on, or who tried to
--- go on air without knowing we are. At most once per REASSERT_INTERVAL, and
--- never later than that after being asked: the asker's air check
--- (AIR_CHECK) waits only so long, so further questions must not push the
--- answer back. With `room`, only when the set is played for that room: a
--- question asked in the guild is not about a party's set.
function Booth:Reassert(room)
    if not self.onAir or (room ~= nil and room ~= self.room) then
        return
    end
    local send = function()
        if self.onAir then
            announce(self)
        end
    end
    local now = Compat.Uptime()
    local due = (self.lastAssertAt or -Constants.REASSERT_INTERVAL) + Constants.REASSERT_INTERVAL
    if now >= due then
        send()
        return
    end
    local Scheduler = module("Scheduler")
    if not Scheduler:IsPending(REASSERT_KEY) then
        Scheduler:Debounce(REASSERT_KEY, due - now, send)
    end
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
--- autoplay setting says. Returns the song number (or nil) and whether it
--- came from the queue.
function Booth:PickNext()
    local Library = module("Library")
    while #self.queue > 0 do
        if Library:Get(self.queue[1]) then
            return self.queue[1], true
        end
        table.remove(self.queue, 1)
    end
    local mode = ns.Settings:Get("autoplay")
    local playlist = ns.Settings:Get("playlist")
    if mode == "order" then
        local track = Library:NextAfter(self.track ~= 0 and self.track or self.lastTrack, playlist)
        return track and track.id or nil, false
    elseif mode == "shuffle" then
        -- Keep a random choice that was already announced, as long as it is
        -- still in the playlist being played.
        if self.next ~= 0 and not self.nextFromQueue and Library:InPlaylist(self.next, playlist) then
            return self.next, false
        end
        return pickRandom(self), false
    end
    return nil, false
end

--- Fills in the "next song" part of the programme. The next song starts when
--- the current one's turn and the pause after it are over, but never before
--- `earliest`: a pause the DJ shortens while it is already running must not
--- put the start in the past.
local function planNext(self, earliest)
    local id, fromQueue = nil, false
    if self.track ~= 0 then
        id, fromQueue = self:PickNext()
    end
    local track = id and module("Library"):Get(id)
    if track then
        self.next, self.nextFromQueue = track.id, fromQueue
        self.nextStartAt = math.max(self.startAt + self.duration + ns.Settings:Get("songGap"), earliest or 0)
        self.nextDuration = track.seconds
    else
        self.next, self.nextStartAt, self.nextDuration, self.nextFromQueue = 0, 0, 0, false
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
    local before, beforeAt = self.next, self.nextStartAt
    planNext(self, math.ceil(now + Constants.NEXT_LOCK))
    if self.next ~= before or self.nextStartAt ~= beforeAt then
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
    self.queue = {}
    module("Scheduler"):StopTicker(HEARTBEAT_KEY)
    module("Scheduler"):CancelDebounce(REASSERT_KEY)
end

local function start(self, room)
    local Station = module("Station")
    -- A set's number is the realm time it began. It must be later than our
    -- own previous set and than the set being taken over.
    local id = math.max(Compat.ServerTime(), self.lastSession + 1)
    local other = Station:GetAirHolder(room)
    if other then
        id = math.max(id, other.id + 1)
    end
    self.lastSession = id
    self.onAir = true
    self.checking = false
    self.room = room
    self.session = id
    self.rev = 1
    clearProgramme(self)
    self.queue = {}
    module("Scheduler"):StartTicker(HEARTBEAT_KEY, Constants.HEARTBEAT, function()
        self:Heartbeat()
    end)
    say(room == "party" and ns.L.BOOTH_MSG_ON_AIR_PARTY or ns.L.BOOTH_MSG_ON_AIR)
    broadcast(self)
end

--- The player asked to go on air, for `room` or for the room GetRoom() says.
--- Returns a code and, for some, a name:
---   "checking"  asking the room whether the air is free; starts by itself
---   "confirm"   <name> is on air and may be taken over: ask, then Takeover()
---   "taken"     <name> is on air and may not be taken over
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
    if module("Comm"):IsBlocked() then
        return "lockdown"
    end
    -- A set in the other room is no obstacle: it goes on there.
    local other = module("Station"):GetAirHolder(room)
    if other then
        if tierIn(room) == 2 then
            self.askedRoom = room
            return "confirm", other.djName
        end
        return "taken", other.djName
    end

    -- Nobody is known to be on air, but we may simply not have heard yet.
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
        if not self:CanDJ(room) or module("Comm"):IsBlocked() then
            Events:Publish("BOOTH_CHANGED")
            return
        end
        start(self, room)
    end)
    return "checking"
end

--- Takes the air of a room from whoever has it. Only for those who lead it
--- (guild leadership and owners; a party's leader), and only after the
--- player confirmed. The room is the one Request() asked about.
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
--- player may no longer DJ) or "left" (the player left the party).
function Booth:GoOffAir(reason)
    if not self.onAir then
        return false
    end
    local session, rev, room = self.session, self.rev + 1, self.room
    reset(self)
    module("Comm"):SendEnd(session, rev, room)
    module("Station"):ClearLocal(reason or "ended")
    if reason == "revoked" then
        say(ns.L.BOOTH_MSG_REVOKED)
    elseif reason == "left" then
        say(ns.L.BOOTH_MSG_LEFT_PARTY)
    else
        say(ns.L.BOOTH_MSG_OFF_AIR)
    end
    Events:Publish("BOOTH_CHANGED")
    return true
end

--- Somebody with the right to took the air. The station is already
--- following them; nothing is sent.
function Booth:StepDown(byKey)
    if not self.onAir then
        return
    end
    reset(self)
    say(ns.L.BOOTH_MSG_TAKEN_OVER, module("Roster"):Display(byKey))
    Events:Publish("BOOTH_CHANGED")
end

--- Logout while on air: say goodbye directly, no timer will run again.
function Booth:OnLogout()
    if self.onAir then
        module("Comm"):SendEndNow(self.session, self.rev + 1, self.room)
        self.onAir = false
    end
end

--- The DJ may no longer play for the room the set is for: off air.
local function stepOut(self)
    self:GoOffAir(self.room == "party" and "left" or "revoked")
end

--- Every HEARTBEAT seconds while on air.
function Booth:Heartbeat()
    if not self.onAir then
        return
    end
    if not self:CanDJ(self.room) then
        stepOut(self)
        return
    end
    announce(self)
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
    local id, fromQueue = self.next, self.nextFromQueue
    if id == 0 then
        id, fromQueue = self:PickNext()
    end
    if not id then
        return self:Stop()
    end
    if fromQueue and self.queue[1] == id then
        table.remove(self.queue, 1)
    end
    return self:Play(id)
end

--- Adds a song to the end of the queue. With nothing playing, the queue
--- starts right away.
function Booth:Enqueue(trackId)
    if not self.onAir then
        return false, "offair"
    end
    if not module("Library"):Get(trackId) then
        return false, "unknown"
    end
    if #self.queue >= Constants.QUEUE_LIMIT then
        return false, "full"
    end
    self.queue[#self.queue + 1] = trackId
    if self.track == 0 then
        return self:Play(table.remove(self.queue, 1))
    end
    self:Replan()
    return true
end

function Booth:ClearQueue()
    self.queue = {}
    self:Replan()
end

--- Moves the song at place `index` of the queue up (-1) or down (1).
function Booth:MoveQueued(index, delta)
    local target = index + delta
    if not self.queue[index] or not self.queue[target] then
        return false
    end
    self.queue[index], self.queue[target] = self.queue[target], self.queue[index]
    self:Replan()
    return true
end

--- Takes the song at place `index` out of the queue.
function Booth:RemoveQueued(index)
    if not self.queue[index] then
        return false
    end
    table.remove(self.queue, index)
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
            table.remove(self.queue, 1)
        end
        self.track, self.startAt, self.duration = self.next, self.nextStartAt, self.nextDuration
        self.offset = 0
        self.lastTrack = self.track
        self.next, self.nextFromQueue = 0, false
        planNext(self)
        self.rev = self.rev + 1
        broadcast(self)
        return
    end
    -- Nothing was announced. Something may have been queued since.
    local id, fromQueue = self:PickNext()
    if id then
        if fromQueue then
            table.remove(self.queue, 1)
        end
        self:Play(id)
        return
    end
    clearProgramme(self)
    self.rev = self.rev + 1
    broadcast(self)
end

function Booth:OnSettingChanged(key)
    if key == "autoplay" or key == "playlist" or key == "songGap" then
        self:Replan()
    elseif key == "djRoom" then
        Events:Publish("BOOTH_CHANGED")
    end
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
        rooms = { guild = tierIn("guild") > 0, party = tierIn("party") > 0 },
        autoplay = ns.Settings:Get("autoplay"),
        playlist = Library:GetPlaylist(ns.Settings:Get("playlist")),
        trackId = self.track,
        offset = self.offset,
        queue = {},
    }
    -- Jumping about in a song needs its join pieces.
    local current = self.track ~= 0 and Library:Get(self.track)
    view.canSeek = self.onAir and current and Library:SeekPoint(current, 0) ~= nil or false
    for index, id in ipairs(self.queue) do
        view.queue[index] = Library:Get(id)
    end
    if self.next ~= 0 then
        view.next = Library:Get(self.next)
        view.nextFromQueue = self.nextFromQueue
    end
    return view
end
