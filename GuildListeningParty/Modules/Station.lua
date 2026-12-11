-- Guild Listening Party: the stations, as every listener's copy sees them.
--
-- A DJ's copy of the addon broadcasts its station's whole programme: which
-- song plays now, the realm time it started, and (when known) which song
-- follows and when. A guild can have several stations on air at once (up to
-- Constants.STATION_LIMIT), a party one. This module keeps every station it
-- hears, picks the one the player listens to (the "tuned" station), and
-- makes the sound output match its programme: start a song at its time,
-- stop it when the DJ stops.
--
-- Because the programme carries absolute times and the song after the
-- current one, a listener who misses a message still changes songs on time,
-- and one who arrives late knows exactly where the station is.
--
-- The client can only play a file from its beginning. A listener who
-- arrives partway through a song therefore jumps in at the next join point
-- (every song is also stored in ten-second pieces: at most ten seconds'
-- wait, then in step with everybody else). By the player's choice it can
-- instead start the song from the top, running behind the others until the
-- next song, or wait for the next song.
--
-- The same pieces let a DJ begin a song partway. A programme then says where
-- the song begins ("offset"); "startAt" stays the time of the song's first
-- second, which then lies in the past, and the sound begins at "beginAt".

local _, ns = ...

local Compat = ns.Compat
local Constants = ns.Constants
local Events = ns.Events
local Util = ns.Util

local Station = ns:NewModule("Station")

local PENDING_KEY = "station.pending"
local TICK_KEY = "station.tick"
local SETTLE_KEY = "station.settle"
local TICK_INTERVAL = 5
local QUERY_INTERVAL = 10
-- A song that is no longer on the programme is faded just before a new one
-- starts, when that is at most this many seconds away.
local HANDOVER_WINDOW = 5

function Station:Initialize()
    self.stations = {} -- key ("room:number") -> station (see newStation)
    self.closed = {} -- key -> true: stations an officer closed, never taken back
    self.voted = {} -- station key -> key of the song this player voted to skip
    self.session = nil -- the tuned station: one of self.stations, played here
    self.choice = nil -- key of the station the player picked; nil: automatic
    -- The player's pick, lost while this copy could not hear (chat lockdown):
    -- picked again if it answers once this copy can hear again.
    self.remembered = nil
    self.settleUntil = nil -- an automatic choice waits until then (uptime)
    self.generation = 0 -- bumped by every Refresh; cancels older timers
    self.pending = {} -- sender key -> { message, firstAt }: rank not known yet
    self.lastEnded = nil -- { name, reason, mine }: why the air went quiet
    self.notes = {} -- slot key -> "missing" / "refused"
    self.lastQueryAt = nil
    self.joining = nil -- { key, at }: waiting for a join point of that song
    self.cutLooks = 0 -- looks in a row at which the song seemed cut off
    self.counters = { adopted = 0, refused = 0, lost = 0, closed = 0 }
end

function Station:Enable()
    ns:GetModule("Scheduler"):StartTicker(TICK_KEY, TICK_INTERVAL, function()
        self:Tick()
    end)
    -- Just logged in: the stations answer the login greeting, each saying
    -- how many listen to it, before one is picked (see Greet). Heartbeats
    -- heard before the greeting are kept until then.
    self:Settle(Constants.GREETING_DELAY + Constants.STATION_SETTLE)
end

local function module(name)
    return ns:GetModule(name)
end

local function notice(fmt, ...)
    if ns.Settings:Get("chatNotices") then
        ns.Logger:Print(fmt, ...)
    end
end

-------------------------------------------------------------------------------
-- Programmes
-------------------------------------------------------------------------------

local function slotKey(track, startAt)
    return track .. ":" .. startAt
end

--- The songs of a programme, in order: the current one, then the next.
local function buildSlots(state)
    local slots = {}
    if state.track ~= 0 then
        slots[#slots + 1] = {
            track = state.track,
            startAt = state.startAt,
            duration = state.duration,
            offset = state.offset or 0,
            beginAt = state.startAt + (state.offset or 0),
            key = slotKey(state.track, state.startAt),
        }
    end
    if state.next ~= 0 then
        -- A next song that is begun partway ("nextOffset") is announced as
        -- it will be heard: when it sounds, and for how long. Its slot is
        -- the whole song, like any other: its first second would have been
        -- that much earlier, which is also what the programme says once the
        -- song is the current one (so the slot, and its key, stay the same).
        local offset = state.nextOffset or 0
        slots[#slots + 1] = {
            track = state.next,
            startAt = state.nextStartAt - offset,
            duration = state.nextDuration + offset,
            offset = offset,
            beginAt = state.nextStartAt,
            key = slotKey(state.next, state.nextStartAt - offset),
        }
    end
    return slots
end

-- A timer can fire a few milliseconds before the time it was set for,
-- because the clock estimate is refined while it waits. A song this close
-- to its start counts as started, so it is never started twice.
local START_EPSILON = 0.05

--- Splits a programme at realm time `now`: the song whose turn it is, and
--- the first song still to come.
local function locate(slots, now)
    local active, upcoming
    for _, slot in ipairs(slots) do
        if now + START_EPSILON < slot.beginAt then
            upcoming = upcoming or slot
        elseif now < slot.startAt + slot.duration then
            active = slot
        end
    end
    return active, upcoming
end

local function hasSlot(slots, key)
    for _, slot in ipairs(slots) do
        if slot.key == key then
            return true
        end
    end
    return false
end

--- Replaces a station's programme with a newer one.
local function updateProgramme(session, state)
    local playing = module("Player"):GetCurrent()
    local previous = session.slots
    session.rev = state.rev
    session.slots = buildSlots(state)
    session.runoutKey = nil
    if playing and #session.slots == 0 then
        -- The air went quiet because a song's turn was over, not because the
        -- DJ stopped it: somebody still hearing the end of that song (they
        -- started it late) may hear it out.
        local now = module("Clock"):Now()
        for _, slot in ipairs(previous) do
            if slot.key == playing.key and now >= slot.startAt + slot.duration - 1 then
                session.runoutKey = slot.key
            end
        end
    end
end

-------------------------------------------------------------------------------
-- Who may be followed
-------------------------------------------------------------------------------

--- How much say somebody has over the air of `room`. In the guild:
---   2  the guild master, an officer or a station owner
---   1  any other member, while the decks are open
---   0  not allowed to DJ
---   nil  not known yet (their rank has not been looked up)
--- In a party or raid group there are no ranks to keep to: everybody in it
--- may DJ (1), and its leader may take the air from anyone (2).
function Station:TierOf(key, flags, room)
    if room == Constants.GLOBAL_ROOM then
        -- The website checked who a global DJ is: anybody signed in to
        -- SoundCloud may DJ there, and nobody may take the air from anyone.
        return module("Global").IsKey(key) and 1 or 0
    end
    local Roster, Policy = module("Roster"), module("Policy")
    if room == "party" then
        if not Roster:InGroup() then
            return 0
        end
        local leader = Roster:IsGroupLeader(key)
        if leader == nil then
            -- The client did not show who that is. The channel only carries
            -- the group's own members, so their own word on leading it is
            -- all there is (see docs/PROTOCOL.md, "Trust").
            leader = flags ~= nil and flags % 2 >= Constants.FLAG_LEADER
        end
        return leader and 2 or 1
    end
    local standing = Roster:GetStanding(key)
    if standing == "owner" or standing == "leader" then
        return 2
    end
    if standing == "member" then
        return Policy:IsOpen() and 1 or 0
    end
    if Roster:GetReadiness() == "unavailable" then
        -- This client has no roster to check against, so the sender's own
        -- word is all there is (see docs/PROTOCOL.md, "Trust").
        if flags and flags % 2 >= Constants.FLAG_LEADER then
            return 2
        end
        return Policy:IsOpen() and 1 or 0
    end
    return nil
end

--- True when a newer claim to a party's air wins over the one on it:
--- its leader before members, then the later start, then the name.
local function beats(newTier, newId, newKey, curTier, curId, curKey)
    if newTier ~= curTier then
        return newTier > curTier
    end
    if newId ~= curId then
        return newId > curId
    end
    return newKey < curKey
end

function Station:IsLive(session)
    return session.mine or not session.lost
end

local function currentTier(self, session)
    if session.mine then
        return module("Booth"):GetTier(session.room)
    end
    return self:TierOf(session.djKey, session.flags, session.room) or session.tier
end

-------------------------------------------------------------------------------
-- The stations heard
--
-- Every station heard in the player's rooms is kept, whether it is the one
-- heard here or not, under the key "room:number". A host has one station
-- per room: a newer one of theirs replaces the older. In the guild there can
-- be several; a party has one, and a new one there replaces the old one only
-- when it wins the air (its leader may take it from anyone).
-------------------------------------------------------------------------------

--- The key a station is kept under.
local function keyOf(room, id)
    return room .. ":" .. string.format("%.0f", id)
end
Station.KeyOf = keyOf

--- "<Name>'s Station": what a station is called until its DJ names it.
function Station:DefaultName(key)
    local first = Util.SplitName(key) or "?"
    if module("Global").IsKey(key) then
        first = module("Roster"):Display(key) -- a global DJ's SoundCloud name
    end
    return Util.CleanName(
        string.format(ns.L.STATION_DEFAULT_NAME, first),
        Constants.STATION_NAME_LENGTH,
        Constants.STATION_NAME_BYTES
    )
end

local function nameFor(self, name, djKey)
    if name and name ~= "" then
        return name
    end
    return self:DefaultName(djKey)
end

local function newStation(self, djKey, state, tier, mine, room)
    room = room or "guild" -- who the station is for: "guild" or "party"
    return {
        key = keyOf(room, state.station),
        djKey = djKey,
        djName = module("Roster"):Display(djKey),
        name = nameFor(self, state.name, djKey),
        mine = mine or false,
        room = room,
        id = state.station,
        rev = state.rev,
        flags = state.flags,
        tier = tier,
        reported = state.listeners or 0, -- how many listen, as its host says
        skip = state.skip or 0, -- vote to skip: 0 off, 1 half, 2 two-thirds
        votes = state.votes or 0, -- votes to skip the song that is on
        crew = {}, -- its co-DJs, in takeover order, as its host last said (CREW)
        upnext = {}, -- what is queued on it, as its host last said (UPNEXT)
        firstHeard = Compat.Uptime(),
        lastHeard = Compat.Uptime(),
        lost = false,
        slots = buildSlots(state),
    }
end

--- The station `djKey` hosts in `room` (not the player's own), or nil.
local function hostedBy(self, room, djKey)
    for _, station in pairs(self.stations) do
        if station.room == room and station.djKey == djKey and not station.mine then
            return station
        end
    end
    return nil
end

--- The player's own station, or nil.
local function own(self)
    for _, station in pairs(self.stations) do
        if station.mine then
            return station
        end
    end
    return nil
end

--- The live station on a party's air other than `except`, or nil.
local function partyAir(self, except)
    for _, station in pairs(self.stations) do
        if station.room == "party" and station ~= except and self:IsLive(station) then
            return station
        end
    end
    return nil
end

--- How many listeners a station has: the more of what its host said in its
--- latest STATE and what the room has said to this copy lately (a copy that
--- has just logged in has heard few listeners itself; the host has heard
--- them all).
local function audienceOf(station, withSelf)
    local heard = module("Audience"):CountFor(station.room, station.id, withSelf)
    if station.mine then
        return heard
    end
    return math.max(station.reported or 0, heard)
end

--- The station an automatic choice lands on: of the live stations of the
--- room the player prefers (the other room when it has none), the busiest;
--- with as many listeners, the oldest. Nil when none is on air.
local function busiest(self)
    local Roster = module("Roster")
    local prefer = ns.Settings:Get("preferRoom")
    local best, bestRank, bestCount
    for _, station in pairs(self.stations) do
        -- The player's own rooms come first. A global station is heard
        -- when the player picks it, or when the global room picks its
        -- busiest because nothing is on air here (Global:Auto).
        local global = station.room == Constants.GLOBAL_ROOM
        if not station.mine and not station.lost and not global and Roster:HasRoom(station.room) then
            local rank = station.room == prefer and 1 or 2
            local count = audienceOf(station, false)
            local better = not best
                or rank < bestRank
                or (rank == bestRank and count > bestCount)
                or (rank == bestRank and count == bestCount and station.id < best.id)
                or (rank == bestRank and count == bestCount and station.id == best.id and station.key < best.key)
            if better then
                best, bestRank, bestCount = station, rank, count
            end
        end
    end
    return best
end

local function settling(self)
    return self.settleUntil ~= nil and Compat.Uptime() < self.settleUntil
end

--- Makes `station` the one heard here. `sameDJ` keeps quiet in chat about
--- a DJ whose station was already heard (a new one of theirs).
local function tune(self, station, sameDJ)
    self.session = station
    if station then
        module("Global"):OnTuned(station.key)
    end
    self.lastEnded = nil
    self.notes = {}
    if station and not station.mine and not sameDJ then
        notice(ns.L.MSG_ON_AIR, station.djName, station.name)
    end
    self:Refresh()
end

--- Forgets a station without a word: it was replaced. Returns whether it
--- was the one heard here.
local function forget(self, station)
    self.stations[station.key] = nil
    self.voted[station.key] = nil
    if self.session == station then
        self.session = nil
        return true
    end
    return false
end

--- A station is over: forgets it, and when it was the one heard here, says
--- so and picks another. `reason` is "ended" (its DJ said so), "closed" (an
--- officer closed it), "revoked" (its DJ may no longer DJ), "lost" (its DJ
--- went silent) or "left" (the player left the room it is played for).
local function finish(self, station, reason)
    local wasTuned = forget(self, station)
    if self.choice == station.key then
        -- The player's pick holds until that station ends; one lost while
        -- this copy could not hear (chat lockdown) may well be on still, and
        -- is picked again if it answers once this copy can hear again.
        local blockedAt = module("Comm"):LastBlockedAt()
        if reason == "lost" and blockedAt ~= nil and blockedAt >= station.lastHeard then
            self.remembered = station.key
        end
        self.choice = nil
    end
    if not wasTuned then
        Events:Publish("STATION_CHANGED")
        return
    end
    self.lastEnded = { name = station.djName, station = station.name, reason = reason }
    self.notes = {}
    if reason == "lost" then
        notice(ns.L.MSG_SIGNAL_LOST, station.djName)
    elseif reason == "left" then
        notice(ns.L.MSG_LEFT_PARTY, station.djName)
    elseif reason == "closed" then
        notice(ns.L.MSG_STATION_CLOSED, station.name)
    else
        notice(ns.L.MSG_OFF_AIR, station.djName)
    end
    self:Refresh()
    self:Choose()
end

--- Picks the station heard here automatically: the busiest (see busiest),
--- unless the player is on air or picked one. Only ever called at the
--- moments a choice is due, never while a station plays for the player:
--- the end of the settle time, the end of the station heard here (or its
--- DJ gone silent and its songs over), the end of the player's own station,
--- and when a station appears while none is heard (or one in the room the
--- player prefers, while another room's is).
function Station:Choose()
    local current = self.session
    if current and current.mine then
        return
    end
    local chosen = self.choice and self.stations[self.choice]
    if chosen then
        if chosen ~= current and not chosen.lost then
            tune(self, chosen) -- picked before, and heard again
        end
        return
    end
    self.choice = nil
    local best = busiest(self)
    if best and best ~= current then
        tune(self, best)
    elseif not best and not current then
        -- Nothing on air in the player's party and guild: the busiest
        -- global station, when they want one picked for them.
        module("Global"):Auto()
    end
end

--- Whether an automatic choice is being held back while the stations answer.
function Station:IsSettling()
    return settling(self)
end

--- Holds back an automatic choice while the stations answer, then makes it:
--- after `quick` seconds when a station has been heard by then (each
--- answer says how many listen to it), otherwise after `seconds` (nothing
--- answered in time: a restricted area, or nobody on air).
function Station:Settle(seconds, quick)
    self.settleUntil = Compat.Uptime() + seconds
    local Scheduler = module("Scheduler")
    local function choose()
        self.settleUntil = nil
        local chosen = self.choice and self.stations[self.choice]
        if not self.session or (chosen and chosen ~= self.session) then
            self:Choose()
        end
    end
    if not quick or quick >= seconds then
        Scheduler:Debounce(SETTLE_KEY, seconds, choose)
        return
    end
    Scheduler:Debounce(SETTLE_KEY, quick, function()
        if next(self.stations) then
            choose()
        else
            Scheduler:Debounce(SETTLE_KEY, seconds - quick, choose)
        end
    end)
end

--- How long ago `station` began, by its number (the realm time it began)
--- and by when this copy first heard it, whichever says older: a copy that
--- has just logged in has known every station a short while.
local function age(station)
    local byNumber = module("Clock"):Now() - station.id
    return math.max(byNumber, Compat.Uptime() - (station.firstHeard or 0))
end

--- A new station was heard: is it the one to hear?
local function offer(self, station)
    local claimed, picked = module("Global"):Claims(station.key)
    local current = self.session
    if claimed and not picked then
        -- The global station the player picked: heard the moment it comes.
        self.choice, self.remembered = station.key, nil
        tune(self, station)
        return
    elseif claimed then
        -- The busiest global station, picked for a player who heard
        -- nothing: heard too, unless a station of their own rooms came on
        -- meanwhile.
        if current or busiest(self) then
            module("Global"):Abandon(station.key)
        else
            tune(self, station)
        end
        return
    end
    if not current then
        if not settling(self) then
            self:Choose()
        end
        return
    end
    local automatic = not current.mine and not (self.choice and self.stations[self.choice])
    local prefer = ns.Settings:Get("preferRoom")
    -- A global station picked for the player gives way to their own rooms.
    local home = current.room == Constants.GLOBAL_ROOM and station.room ~= Constants.GLOBAL_ROOM
    if automatic and (current.lost or home or (current.room ~= prefer and station.room == prefer)) then
        -- The station heard here lost its DJ, or the room the player would
        -- rather hear has a station, which takes over from the other room's.
        self:Choose()
        return
    end
    if not settling(self) then
        notice(ns.L.MSG_STATION_STARTED, station.djName, station.name)
    end
    Events:Publish("STATION_CHANGED")
end

--- Somebody else's live station in a party, whether it is heard here or
--- not: { djName, id }, or nil. The booth asks before going on air there
--- (in the guild there is no holding the air: see CountLive).
function Station:GetAirHolder(room)
    if room ~= "party" then
        return nil
    end
    local station = partyAir(self)
    if station and not station.mine then
        return station
    end
    return nil
end

--- How many live stations `room` has, the player's own included.
function Station:CountLive(room)
    local count = 0
    for _, station in pairs(self.stations) do
        if station.room == room and self:IsLive(station) then
            count = count + 1
        end
    end
    return count
end

--- The highest station number known in `room` (0 for none): a new station
--- there takes a higher one.
function Station:HighestNumber(room)
    local highest = 0
    for _, station in pairs(self.stations) do
        if station.room == room then
            highest = math.max(highest, station.id)
        end
    end
    return highest
end

--- Whether the station numbered `id` in `room` is still known here.
function Station:Knows(room, id)
    return self.stations[keyOf(room, id)] ~= nil
end

--- The key of the player who hosts the station numbered `id` in `room`, or
--- nil when it is not known.
function Station:HostOf(room, id)
    local station = self.stations[keyOf(room, id)]
    return station and station.djKey or nil
end

--- The live station heard here, when somebody else's, or nil.
function Station:GetOtherSession()
    local session = self.session
    if session and not session.mine and self:IsLive(session) then
        return session
    end
    return nil
end

--- The station heard here (the player's own while on air), or nil.
function Station:GetSession()
    return self.session
end

-------------------------------------------------------------------------------
-- Messages
-------------------------------------------------------------------------------

--- A co-DJ took `station` over: the same station (number, listeners, the
--- player's pick of it), with a new host and the programme they sent.
local function succeed(self, station, senderKey, state, tier)
    module("Crew"):Follow(station, senderKey)
    station.djKey = senderKey
    station.djName = module("Roster"):Display(senderKey)
    station.tier, station.flags = tier, state.flags
    station.lastHeard, station.lost, station.lostAt = Compat.Uptime(), false, nil
    station.name = nameFor(self, state.name, senderKey)
    station.reported = state.listeners or 0
    station.skip, station.votes = state.skip or 0, state.votes or 0
    station.seenInGroup = station.room == "party" and module("Roster"):IsGroupMember(senderKey) == true
    station.rev = -1
    updateProgramme(station, state)
    self.pending[senderKey] = nil
    if station == self.session then
        notice(ns.L.MSG_TOOK_OVER, station.djName, station.name)
        self:Refresh()
    else
        Events:Publish("STATION_CHANGED")
    end
end

--- Acts on a programme from `senderKey`, sent to `room`, whose say over that
--- room's air is `tier`.
function Station:Accept(senderKey, state, tier, room)
    room = room or "guild"
    local Booth = module("Booth")
    if tier == 0 then
        self.counters.refused = self.counters.refused + 1
        local held = hostedBy(self, room, senderKey)
        if held then
            finish(self, held, "revoked")
        end
        -- Their copy believes they may DJ. Say what we know (the open decks
        -- setting, and our own programme if we are on air) so that the copy
        -- that is out of date, theirs or ours, can put itself right.
        if room == "guild" then
            module("Policy"):OnQuery()
        end
        local mine = own(self)
        if mine and mine.room == room then
            Booth:Reassert(room)
        end
        return
    end

    local key = keyOf(room, state.station)
    if self.closed[key] then
        -- An officer closed it. A host whose copy did not go off air is not
        -- followed again; a new station of theirs has a new number.
        return
    end
    local known = self.stations[key]
    local previous = hostedBy(self, room, senderKey)
    if previous and previous ~= known and state.station < previous.id then
        return -- left over from an earlier station of theirs
    end
    local rival -- a party station under the same number, settled below
    local handedOver -- the player's own station, which a co-DJ carries on
    if known and known.djKey ~= senderKey then
        if module("Crew"):Succeeds(known, senderKey, state.flags) then
            -- A co-DJ took the station over (see Modules/Crew.lua).
            if not known.mine then
                succeed(self, known, senderKey, state, tier)
                return
            end
            handedOver = known
        elseif module("Crew"):InLine(known, senderKey) then
            -- One of its crew claims it while its host is on, or after one
            -- earlier in line took it: not believed. When that host is the
            -- player, they hear so and step down.
            self.counters.refused = self.counters.refused + 1
            if known.mine then
                Booth:Reassert(room)
            end
            return
        elseif room == Constants.GLOBAL_ROOM then
            -- The website gives a number to one DJ at a time: whoever it
            -- names now has it.
            forget(self, known)
        elseif room == "party" then
            rival = known
        elseif age(known) > Constants.COLLISION_WINDOW then
            -- Somebody else's programme under the number of a station that
            -- has been on for a while: not a collision, and not believed.
            self.counters.refused = self.counters.refused + 1
            return
        elseif senderKey > known.djKey then
            -- Two guild stations with one number: they began in the same
            -- second without having heard each other. The one whose host's
            -- name sorts first keeps it; the other host starts again under a
            -- new number.
            if known.mine then
                Booth:Reassert(room)
            end
            return
        elseif known.mine then
            Booth:Renumber()
        else
            forget(self, known)
        end
        known = nil
    end

    if known then
        local wasLost = known.lost
        known.lastHeard, known.tier, known.flags, known.lost = Compat.Uptime(), tier, state.flags, false
        known.name = nameFor(self, state.name, senderKey)
        known.reported = state.listeners or 0
        -- The vote count can change without a new programme (rev).
        local counted = known.skip ~= (state.skip or 0) or known.votes ~= (state.votes or 0)
        known.skip, known.votes = state.skip or 0, state.votes or 0
        local changed = state.rev > known.rev
        if changed then
            updateProgramme(known, state)
        end
        if known == self.session and (changed or wasLost) then
            self:Refresh()
        elseif changed or wasLost or counted then
            Events:Publish("STATION_CHANGED")
        end
        return
    end

    if room == Constants.GLOBAL_ROOM and not module("Global"):Wants(key) then
        -- A global station the player did not pick: none of this copy's
        -- business (the app hands on only the one it follows).
        return
    end

    -- A new station. What it replaces: an earlier one of this host's, and
    -- in a party whatever is on air there, if this one wins the air.
    local replaced = {}
    if previous then
        replaced[#replaced + 1] = previous
    end
    if handedOver then
        replaced[#replaced + 1] = handedOver
    end
    if room == "party" and not handedOver then
        local current = partyAir(self, previous)
        if current then
            if not beats(tier, state.station, senderKey, currentTier(self, current), current.id, current.djKey) then
                if current.mine then
                    -- They did not know we are on air: tell them.
                    Booth:Reassert(room)
                end
                return
            end
            replaced[#replaced + 1] = current
        end
        if rival and rival ~= current then
            replaced[#replaced + 1] = rival -- lost, and under this very number
        end
    end
    local station = newStation(self, senderKey, state, tier, false, room)
    -- Whether the party's roster shows this DJ (see Reevaluate).
    station.seenInGroup = room == "party" and module("Roster"):IsGroupMember(senderKey) == true
    local followed, sameDJ = false, false
    for _, old in ipairs(replaced) do
        if old.mine then
            Booth:StepDown(senderKey)
        end
        if self.choice == old.key then
            self.choice = station.key -- the pick goes with the station's air
        end
        if forget(self, old) then
            followed, sameDJ = true, old.djKey == senderKey
        end
    end
    self.stations[station.key] = station
    self.counters.adopted = self.counters.adopted + 1
    if followed then
        -- Who heard the station it replaces hears this one.
        tune(self, station, sameDJ)
    else
        offer(self, station)
    end
end

--- Looks again at senders whose rank was not known when they were heard.
function Station:Reconsider()
    local Roster, Policy = module("Roster"), module("Policy")
    local ready = {}
    for key, entry in pairs(self.pending) do
        -- Only a guild member's rank ever has to be waited for.
        local tier = self:TierOf(key, entry.message.flags, "guild")
        if tier == nil and Roster:GetReadiness() ~= "loading" then
            -- The roster is in and does not list them: an ordinary member.
            if Compat.Uptime() - entry.firstAt >= Constants.STANDING_WAIT then
                tier = Policy:IsOpen() and 1 or 0
            end
        end
        if tier ~= nil then
            ready[#ready + 1] = { key = key, message = entry.message, tier = tier }
        end
    end
    for _, item in ipairs(ready) do
        self.pending[item.key] = nil
        self:Accept(item.key, item.message, item.tier, "guild")
    end
    if next(self.pending) then
        module("Scheduler"):Debounce(PENDING_KEY, 2, function()
            self:Reconsider()
        end)
    end
end

--- A STATE message arrived from somebody else in `room` (the guild when not
--- given).
function Station:OnState(senderKey, state, room)
    room = room or "guild"
    if state.station > Compat.ServerTime() + Constants.SESSION_FUTURE_LIMIT then
        -- A station's number is the realm time it began. One from the far
        -- future is not a station anybody started.
        self.counters.refused = self.counters.refused + 1
        return
    end
    local tier = self:TierOf(senderKey, state.flags, room)
    local held = hostedBy(self, room, senderKey)
    if tier == nil and held then
        tier = held.tier -- already vetted when the station began
    end
    if tier == nil then
        local entry = self.pending[senderKey]
        self.pending[senderKey] = { message = state, firstAt = entry and entry.firstAt or Compat.Uptime() }
        module("Roster"):RequestRoster(true)
        module("Scheduler"):Debounce(PENDING_KEY, 2, function()
            self:Reconsider()
        end)
        return
    end
    self.pending[senderKey] = nil
    self:Accept(senderKey, state, tier, room)
end

--- An END message arrived: that DJ's station is over.
function Station:OnEnd(senderKey, message, room)
    room = room or "guild"
    self.pending[senderKey] = nil
    local station = self.stations[keyOf(room, message.station)]
    if station and not station.mine and station.djKey == senderKey then
        if message.reason == "handover" and #station.crew > 0 then
            -- Its co-DJs carry it on: what was announced plays on meanwhile,
            -- and the first of them in line takes it over (Modules/Crew.lua).
            station.handover, station.handoverAt = true, Compat.Uptime()
            station.rev = math.max(station.rev, message.rev)
            Events:Publish("STATION_CHANGED")
            module("Crew"):OnHostGone(station)
            return
        end
        finish(self, station, message.reason == "closed" and "closed" or "ended")
    end
end

--- A CLOSE message arrived: an officer ends a guild station. The host is
--- expected to go off air; every listener drops the station as well, so a
--- host that ignores it is not followed. Only a sender who is an officer by
--- this copy's own roster is believed.
function Station:OnClose(senderKey, message)
    if self:TierOf(senderKey, nil, "guild") ~= 2 then
        self.counters.refused = self.counters.refused + 1
        return
    end
    local key = keyOf("guild", message.station)
    local station = self.stations[key]
    if not station or station.djKey ~= module("Roster"):KeyFor(message.host) then
        return
    end
    self.counters.closed = self.counters.closed + 1
    if station.mine then
        module("Booth"):OnClosed(senderKey)
        return
    end
    self.closed[key] = true
    finish(self, station, "closed")
end

--- A TRACK message arrived: what a SoundCloud track of a station is called.
--- Only a station's own host is believed, and only about that station.
function Station:OnTrackInfo(senderKey, message, room)
    local station = self.stations[keyOf(room or "guild", message.station)]
    if not station or station.mine or station.djKey ~= senderKey then
        return
    end
    -- With a YouTube video's id, which this player's app needs to play it.
    module("Library"):NoteHeard(message.track, message.title, message.artist, message.video)
    Events:Publish("STATION_CHANGED")
end

--- The player is no longer in `room` (or it is another guild now): its
--- stations are none of theirs any more.
function Station:DropRoom(room, reason)
    for key in pairs(self.closed) do
        if key:sub(1, #room + 1) == room .. ":" then
            self.closed[key] = nil
        end
    end
    local tuned
    for _, station in pairs(self.stations) do
        if station.room == room and not station.mine then
            if station == self.session then
                tuned = station
            else
                self.stations[station.key] = nil
            end
        end
    end
    if tuned then
        finish(self, tuned, reason)
    else
        Events:Publish("STATION_CHANGED")
    end
end

--- The global station heard here because it was picked for the player (not
--- by them) is left, without a word: they no longer want one picked.
--- Returns whether there was one.
function Station:LeaveAutoGlobal()
    local current = self.session
    if not current or current.mine or current.room ~= Constants.GLOBAL_ROOM or self.choice == current.key then
        return false
    end
    forget(self, current)
    self.notes = {}
    self:Refresh()
    return true
end

--- Forgets, without a word, the global stations other than the one
--- numbered `keep` (the one the app follows for the player): nothing keeps
--- them current. The one heard here and the player's own stay.
function Station:ForgetGlobal(keep)
    for _, station in pairs(self.stations) do
        local global = station.room == Constants.GLOBAL_ROOM
        if global and not station.mine and station.id ~= keep and station ~= self.session then
            forget(self, station)
        end
    end
end

-------------------------------------------------------------------------------
-- The local DJ booth
-------------------------------------------------------------------------------

--- The local player is on air for `room`: their own station, which they
--- hear. `snapshot` holds the same fields as a STATE message.
function Station:SetLocal(snapshot, room)
    room = room or "guild"
    local key = keyOf(room, snapshot.station)
    local current = self.stations[key]
    if not (current and current.mine) then
        -- A new station, or the old one under a new number.
        for oldKey, station in pairs(self.stations) do
            if station.mine then
                self.stations[oldKey] = nil
            end
        end
        current = newStation(self, module("Roster"):GetPlayerKey(), snapshot, module("Booth"):GetTier(room), true, room)
        current.rev = -1
        current.slots = {}
        self.stations[key] = current
        self.session = current
        self.choice = nil
        self.lastEnded = nil
        self.notes = {}
    end
    current.name = nameFor(self, snapshot.name, current.djKey)
    if snapshot.rev > current.rev then
        updateProgramme(current, snapshot)
    end
    self:Refresh()
end

--- The local player went off air: back to the other stations.
function Station:ClearLocal(reason)
    local mine = own(self)
    if not mine then
        return
    end
    self.stations[mine.key] = nil
    if self.session == mine then
        self.session = nil
        self.lastEnded = { name = mine.djName, station = mine.name, reason = reason or "ended", mine = true }
        self.notes = {}
        self:Refresh()
        self:Choose()
    end
end

-------------------------------------------------------------------------------
-- Making the sound match the programme
-------------------------------------------------------------------------------

--- What plays here for `session` around realm time `now`: its programme, or
--- while the player is in a fight, the fight music (see Modules/Fight.lua).
local function programme(session, now)
    return module("Fight"):Slots(session, now) or session.slots
end

local function schedule(self, generation, delay, callback)
    module("Scheduler"):After(delay, function()
        if self.generation == generation then
            callback()
        end
    end)
end

--- Starts a song of the programme where the programme begins it: at its
--- start, or with the piece at the slot's offset. Returns true when it is
--- sounding, false (and notes why) when this copy does not have the song or
--- the client refused, and nil when this copy has no piece that starts there.
local function playSlot(self, slot)
    local Library, Player = module("Library"), module("Player")
    if Library.IsRemoteId(slot.track) then
        -- A SoundCloud track: the companion app plays it at the right spot
        -- whenever it is told, so there is nothing to wait for or to cut.
        -- Whether the app is there is looked up when it is shown (GetView).
        local songStart = Compat.Uptime() - (module("Clock"):Now() - slot.startAt)
        Player:PlayRemote(slot.track, slot.key, songStart, slot.duration)
        self.notes[slot.key] = nil
        return true
    end
    local track = Library:Get(slot.track)
    if not track then
        self.notes[slot.key] = "missing"
        return false
    end
    local accepted
    if slot.offset > 0 then
        local part = Library:PartAt(track, slot.offset)
        if not part then
            return nil
        end
        accepted = Player:PlayFrom(track, slot.key, part)
    else
        accepted = Player:Play(track, slot.key)
    end
    if not accepted then
        self.notes[slot.key] = "refused"
        return false
    end
    self.notes[slot.key] = nil
    return true
end

--- A song's turn has already begun and we are not playing it.
local function join(self, slot, now, generation)
    local onTime = now - slot.beginAt <= Constants.LATE_GRACE
    if onTime and playSlot(self, slot) ~= nil then
        return
    end
    local Library = module("Library")
    if Library.IsRemoteId(slot.track) then
        -- However late: a stream can be joined at the very spot it is at.
        playSlot(self, slot)
        return
    end
    local track = Library:Get(slot.track)
    if not track then
        self.notes[slot.key] = "missing"
        return
    end
    local policy = ns.Settings:Get("joinPolicy")
    -- On time, but this copy cannot begin where the DJ did: the next join
    -- point is the only way in, whatever the player's choice for being late.
    if policy == "jump" or onTime then
        -- In at the next join point; when the song has none left (it is
        -- about to end), the next song is the way in.
        local part = Library:NextJoinPoint(track, now - slot.startAt - Constants.JOIN_SLACK)
        if part then
            local at = slot.startAt + part * Library:GetPartLength()
            self.joining = { key = slot.key, at = at }
            schedule(self, generation, math.max(0, at - now), function()
                self:JoinAt(slot, part)
            end)
        end
        return
    end
    local remaining = slot.startAt + slot.duration - now
    if policy == "restart" and remaining >= Constants.MIN_REMAINING then
        playSlot(self, slot)
    end
end

--- Brings the sound in line with the programme and schedules what comes
--- next. Safe to call at any time and as often as needed.
function Station:Refresh()
    self.generation = self.generation + 1
    self.joining = nil
    local generation = self.generation
    local Player = module("Player")
    local session = self.session
    local playing = Player:GetCurrent()

    if not session or not ns.Settings:Get("tunedIn") then
        Player:SetOnAir(false)
        if playing then
            Player:Stop(Constants.FADE_STOP_MS)
        end
        Events:Publish("STATION_CHANGED")
        return
    end
    Player:SetOnAir(true)

    local now = module("Clock"):Now()
    local slots = programme(session, now)
    local active, upcoming = locate(slots, now)

    if playing and playing.key ~= session.runoutKey and not hasSlot(slots, playing.key) then
        -- What we play is no longer on the programme.
        local wait = upcoming and (upcoming.beginAt - now) or nil
        if active then
            Player:Stop(Constants.FADE_SWITCH_MS)
        elseif wait and wait <= HANDOVER_WINDOW then
            local stale = playing.key
            schedule(self, generation, math.max(0, wait - Constants.FADE_CUT_MS / 1000), function()
                local still = Player:GetCurrent()
                if still and still.key == stale then
                    Player:Stop(Constants.FADE_CUT_MS)
                end
            end)
        else
            Player:Stop(Constants.FADE_STOP_MS)
        end
        playing = Player:GetCurrent()
    end

    if active and not (playing and playing.key == active.key) then
        join(self, active, now, generation)
    end

    if upcoming then
        schedule(self, generation, math.max(0, upcoming.beginAt - now), function()
            self:StartSlot(upcoming)
        end)
    elseif active then
        -- Nothing follows: redraw when this song's turn is over.
        schedule(self, generation, active.startAt + active.duration - now + 0.1, function()
            Events:Publish("STATION_CHANGED")
        end)
    end
    Events:Publish("STATION_CHANGED")
end

--- A scheduled song's time has come.
function Station:StartSlot(slot)
    local session = self.session
    if not session or not ns.Settings:Get("tunedIn") then
        return
    end
    if not hasSlot(programme(session, module("Clock"):Now()), slot.key) then
        return
    end
    local playing = module("Player"):GetCurrent()
    if not (playing and playing.key == slot.key) then
        -- The timer normally fires on time. After a freeze (a loading
        -- screen) it can fire long after the song's turn began, or ended:
        -- then this is a late arrival like any other, which Refresh handles.
        local late = module("Clock"):Now() - slot.beginAt
        if late <= Constants.LATE_GRACE then
            playSlot(self, slot)
        end
    end
    self:Refresh()
end

--- A join point's time has come: play the song from there, in pieces.
function Station:JoinAt(slot, part)
    local session = self.session
    if not session or not ns.Settings:Get("tunedIn") then
        return
    end
    if not hasSlot(programme(session, module("Clock"):Now()), slot.key) then
        return
    end
    local Player = module("Player")
    local playing = Player:GetCurrent()
    local track = module("Library"):Get(slot.track)
    if track and not (playing and playing.key == slot.key) then
        if Player:PlayFrom(track, slot.key, part) then
            self.notes[slot.key] = nil
        else
            self.notes[slot.key] = "refused"
        end
    end
    self:Refresh()
end

--- The SoundCloud tracks of the programme that the companion app should be
--- playing for this player: the one whose turn it is and the one still to
--- come (each a slot, or nil), of the station heard here. Nothing when
--- tuned out or off air.
function Station:GetRemoteProgramme()
    local session = self.session
    if not session or not ns.Settings:Get("tunedIn") then
        return nil, nil
    end
    local Library = module("Library")
    local now = module("Clock"):Now()
    -- In a fight: the fight music's songs (the station's come back after).
    local slots = programme(session, now)
    local active, upcoming = locate(slots, now)
    -- A crossfade: the song after has begun while the one before is not
    -- over. Both go to the app, the one fading out as the current one.
    local before = slots[1]
    if before and active and before ~= active and now < before.startAt + before.duration then
        active, upcoming = before, active
    end
    if active and not Library.IsRemoteId(active.track) then
        active = nil
    end
    if upcoming and not Library.IsRemoteId(upcoming.track) then
        upcoming = nil
    end
    return active, upcoming
end

--- The companion app came or went: what is sounding has changed.
function Station:OnCompanionChanged()
    module("Player"):RefreshRemote()
    Events:Publish("STATION_CHANGED")
end

--- Every few seconds: notice a song the client has cut off, and DJs who
--- have gone silent.
function Station:Tick()
    -- The client kills an addon's sound when the game window loses focus
    -- (unless sound in the background is on) and after some loading screens,
    -- and the song does not come back by itself. Two looks in a row have to
    -- agree before the song is given up and joined afresh.
    local Player = module("Player")
    if Player:LooksCutOff() then
        self.cutLooks = self.cutLooks + 1
        if self.cutLooks >= 2 and Player:WasCutOff() then
            self.cutLooks = 0
            self:Refresh()
        end
    else
        self.cutLooks = 0
    end

    -- Notes a chat lockdown even when nothing is sent or heard meanwhile.
    module("Comm"):IsBlocked()
    local uptime = Compat.Uptime()
    local now = module("Clock"):Now()
    local changed, over = false, {}
    for _, station in pairs(self.stations) do
        local lastEnd = 0
        for _, slot in ipairs(station.slots) do
            lastEnd = math.max(lastEnd, slot.startAt + slot.duration)
        end
        station.ranOut = now > lastEnd
        if station.handover and uptime - station.handoverAt > Constants.HANDOVER_WAIT then
            -- Handed over, and none of its co-DJs took it: it has ended.
            station.overReason = "ended"
            over[#over + 1] = station
        elseif station.mine or not station.lost then
            if not station.mine and uptime - station.lastHeard > Constants.SESSION_TIMEOUT then
                station.lost = true
                station.lostAt = uptime
                self.counters.lost = self.counters.lost + 1
                changed = true
            end
        elseif station.ranOut and uptime - station.lostAt > Constants.SESSION_FORGET then
            -- Lost: what was announced still plays out; after that, let go.
            over[#over + 1] = station
        end
    end
    -- The one heard here last, so that a new choice sees the others gone.
    table.sort(over, function(a, b)
        return a ~= self.session and b == self.session
    end)
    for _, station in ipairs(over) do
        finish(self, station, station.overReason or "lost")
    end
    -- A station whose host is gone: its co-DJs take it over (or, when this
    -- copy could not hear meanwhile, find out first; see Modules/Crew.lua).
    local Crew = module("Crew")
    for _, station in pairs(self.stations) do
        if not station.mine and (station.lost or station.handover) and #station.crew > 0 then
            Crew:OnHostGone(station)
        end
    end
    local current = self.session
    if current and current.lost and current.ranOut then
        -- Its DJ went silent and nothing of it plays any more: another
        -- station that is on air may be heard meanwhile.
        self:Choose()
    end
    if changed and #over == 0 then
        Events:Publish("STATION_CHANGED")
    end
end

--- The game lets messages through again after blocking them for a while:
--- asks what is on, and picks as at login once the stations have answered
--- (the player's own pick again, when it answers).
function Station:OnUnblocked()
    if self.remembered and not self.choice then
        self.choice = self.remembered
    end
    self.remembered = nil
    if not self.session or self.choice then
        self:Settle(Constants.STATION_SETTLE, Constants.STATION_PICK)
    end
    self:Query(true)
end

--- After a loading screen the client may have cut the song off.
function Station:OnLoadingScreenEnd()
    if module("Player"):WasCutOff() then
        self:Refresh()
    end
end

--- Whether the station may still be followed, now that the roster, the
--- party or the open decks setting changed: nil when it may, otherwise why
--- it is over.
local function verdict(self, station)
    local Roster = module("Roster")
    if not Roster:HasRoom(station.room) then
        if station.room == Constants.GLOBAL_ROOM then
            return "lost" -- the app that carried it is gone
        end
        return station.room == "party" and "left" or "ended"
    end
    if station.room == "party" then
        -- A DJ who leaves the party cannot say goodbye to it. Their going is
        -- only believed from a roster that has shown them before: a name the
        -- roster writes differently must never end a station.
        local present = Roster:IsGroupMember(station.djKey)
        if present then
            station.seenInGroup = true
        elseif present == false and station.seenInGroup then
            return "ended"
        end
    end
    local tier = self:TierOf(station.djKey, station.flags, station.room)
    if tier == 0 then
        return "revoked"
    elseif tier then
        station.tier = tier
    end
    return nil
end

--- The roster, the party or the open decks setting changed: senders that
--- were waiting can be judged, and the DJs of the stations may have lost the
--- right, or left.
function Station:Reevaluate()
    self:Reconsider()
    local over = {}
    for _, station in pairs(self.stations) do
        if not station.mine then
            local reason = verdict(self, station)
            if reason then
                over[#over + 1] = { station = station, reason = reason }
            end
        end
    end
    table.sort(over, function(a, b)
        return a.station ~= self.session and b.station == self.session
    end)
    for _, item in ipairs(over) do
        finish(self, item.station, item.reason)
    end
end

-------------------------------------------------------------------------------
-- Listener controls
-------------------------------------------------------------------------------

--- Asks what is on: in `room`, or in every room the player is in (at most
--- once per QUERY_INTERVAL unless forced).
function Station:Query(force, room)
    local Roster = module("Roster")
    local rooms = {}
    for _, name in ipairs(Constants.ROOMS) do
        if (room == nil or room == name) and Roster:HasRoom(name) then
            rooms[#rooms + 1] = name
        end
    end
    if #rooms == 0 then
        return false
    end
    local now = Compat.Uptime()
    if not force and self.lastQueryAt and now - self.lastQueryAt < QUERY_INTERVAL then
        return false
    end
    self.lastQueryAt = now
    local sent = false
    for _, name in ipairs(rooms) do
        sent = module("Comm"):SendQuery(name) or sent
    end
    return sent
end

--- Says hello to a room the player has just come into (logged in, joined a
--- guild or a group): asks it what is on, and asks copies of 0.3 and older
--- in their own protocol too, so that they tell their players to update.
--- In the guild, the choice of station waits for the answers (Settle).
function Station:Greet(room)
    local Roster, Comm = module("Roster"), module("Comm")
    if room ~= "party" then
        self:Settle(Constants.STATION_SETTLE, Constants.STATION_PICK)
    end
    local asked = self:Query(true, room)
    for _, name in ipairs(Constants.ROOMS) do
        if (room == nil or room == name) and Roster:HasRoom(name) then
            Comm:SendLegacyQuery(name)
        end
    end
    return asked
end

function Station:TuneIn()
    ns.Settings:Set("tunedIn", true)
end

function Station:TuneOut()
    ns.Settings:Set("tunedIn", false)
end

function Station:IsTunedIn()
    return ns.Settings:Get("tunedIn")
end

--- The player picks the station kept under `key`: it is heard here (tuned
--- in, if they were not) until it ends. Returns true, or false and why:
--- "unknown" (no such station), "onair" (the player hears their own).
function Station:TuneTo(key)
    local station = self.stations[key]
    if not station then
        return false, "unknown"
    end
    local mine = own(self)
    if mine then
        return false, "onair"
    end
    self.choice, self.remembered = key, nil
    if station ~= self.session then
        tune(self, station)
    end
    if not ns.Settings:Get("tunedIn") then
        ns.Settings:Set("tunedIn", true)
    end
    Events:Publish("STATION_CHANGED")
    return true
end

--- Votes to skip the song that is on, on the station heard here. Returns
--- true, or false and why: "onair" (the player's own station: Next song),
--- "tunedout", "off" (its DJ takes no votes), "nosong", "voted" (once a
--- song).
function Station:Vote()
    local session = self.session
    if not session then
        return false, "tunedout"
    end
    if session.mine then
        return false, "onair"
    end
    if not ns.Settings:Get("tunedIn") then
        return false, "tunedout"
    end
    local view = self:GetView()
    if view.skipMode == 0 and not view.crew then
        return false, "off"
    end
    if not view.voteSlot then
        return false, "nosong"
    end
    if view.voted then
        return false, "voted"
    end
    self.voted[session.key] = view.voteSlot
    module("Comm"):SendVote(session.id, view.voteSlot, session.room)
    Events:Publish("STATION_CHANGED")
    return true
end

--- An officer ends somebody else's guild station: it is closed for everyone
--- (CLOSE), and its host is expected to go off air. Returns true, or false
--- and why: "unknown", "rank" (not an officer), "mine" (their own station:
--- go off air instead), "party" (a party's station is not the guild's).
function Station:Close(key)
    local station = self.stations[key]
    if not station then
        return false, "unknown"
    end
    if station.mine then
        return false, "mine"
    end
    if station.room ~= "guild" then
        return false, "party"
    end
    if module("Booth"):GetTier("guild") ~= 2 then
        return false, "rank"
    end
    module("Comm"):SendClose(station.id, station.djKey)
    self.closed[key] = true
    finish(self, station, "closed")
    return true
end

function Station:OnSettingChanged(key, value)
    if key == "tunedIn" then
        self:Refresh()
        if value and not self.session then
            -- Tuned in to silence: ask, and listen a moment before picking.
            if self:Query() then
                self:Settle(Constants.STATION_SETTLE, Constants.STATION_PICK)
            else
                self:Choose()
            end
        end
    elseif key == "preferRoom" then
        -- The player said which room they would rather hear: when it has a
        -- station, it is heard (their own pick in the other room included).
        local current = self.session
        if current and not current.mine and current.room ~= value then
            self.choice = nil
            self:Choose()
            if self.session == current then
                self:Query(true, value)
            end
        end
    end
end

-------------------------------------------------------------------------------
-- What to show
-------------------------------------------------------------------------------

--- Every station known, for the Stations page and the commands, in a fixed
--- order (the party's first, then the guild's, oldest first). Each:
---   key, room, id, name, djName, mine, lost, tuned (heard here), chosen
---   (the player's pick), listeners (how many), trackId, track, remote
--- Global stations only with `withGlobal` (they have a page of their own).
function Station:GetStations(withGlobal)
    local Library = module("Library")
    local now = module("Clock"):Now()
    local list = {}
    for key, station in pairs(self.stations) do
        if withGlobal or station.room ~= Constants.GLOBAL_ROOM then
            local active, upcoming = locate(station.slots, now)
            local shown = active or upcoming
            list[#list + 1] = {
                key = key,
                room = station.room,
                id = station.id,
                name = station.name,
                djName = station.djName,
                mine = station.mine,
                lost = station.lost,
                tuned = station == self.session,
                chosen = self.choice == key,
                crewMine = module("Crew"):IsCoDJ(station),
                listeners = audienceOf(station, true),
                trackId = shown and shown.track or nil,
                track = shown and Library:Describe(shown.track) or nil,
                remote = shown and Library.IsRemoteId(shown.track) or false,
            }
        end
    end
    table.sort(list, function(a, b)
        if a.room ~= b.room then
            return a.room == "party"
        end
        if a.id ~= b.id then
            return a.id < b.id
        end
        return a.key < b.key
    end)
    return list
end

--- The station a player means by `reference`: its place in GetStations
--- ("2"), or its name or its DJ's (whole, or the start of one, in any case).
--- Returns its key, or nil and "none" or "several".
function Station:Find(reference)
    local list = self:GetStations()
    local wanted = Util.Trim(type(reference) == "string" and reference or ""):lower()
    if wanted == "" then
        return nil, "none"
    end
    local index = tonumber(wanted)
    if index and list[index] and wanted:find("^%d+$") then
        return list[index].key
    end
    for _, exact in ipairs({ true, false }) do
        local found
        for _, station in ipairs(list) do
            local name, dj = station.name:lower(), station.djName:lower()
            local match
            if exact then
                match = name == wanted or dj == wanted
            else
                match = name:sub(1, #wanted) == wanted or dj:sub(1, #wanted) == wanted
            end
            if match then
                if found then
                    return nil, "several"
                end
                found = station.key
            end
        end
        if found then
            return found
        end
    end
    return nil, "none"
end

--- A description of the station heard here, for the window and the
--- commands:
---   tunedIn, status, onAir, djName, stationName, key, mine, lost, chosen,
---   room, lastEnded, trackId, track (library entry or nil), duration,
---   elapsed, behind (hearing a late-started copy), nextIn, startsIn, note,
---   startsAt (where in the song it will begin, when not at its start),
---   elsewhere ({ room, djName }: another room has a station too),
---   choosing (nothing heard yet, while the stations are being heard out)
--- status is one of: "offair", "idle", "starting", "playing", "refused",
--- "joining" (about to jump in; joinIn seconds to go), "waiting", "missing",
--- "tunedout".
function Station:GetView()
    local view = { tunedIn = ns.Settings:Get("tunedIn"), status = "offair", onAir = false }
    local session = self.session
    if not session then
        view.lastEnded = self.lastEnded
        view.choosing = settling(self) and next(self.stations) ~= nil
        return view
    end
    view.onAir = true
    view.djName = session.djName
    view.stationName = session.name
    view.key = session.key
    view.mine = session.mine
    view.lost = session.lost
    view.room = session.room
    view.chosen = self.choice == session.key
    -- How many listen to it: the player too, when they do; never its host.
    view.listeners = audienceOf(session, not session.mine)
    -- A station in the other room, which is not the one playing here.
    local Roster = module("Roster")
    for _, station in pairs(self.stations) do
        local other = station.room ~= session.room and not station.mine and not station.lost
        if other and station.room ~= Constants.GLOBAL_ROOM and Roster:HasRoom(station.room) then
            if not view.elsewhere or station.id < view.elsewhere.id then
                view.elsewhere = { room = station.room, djName = station.djName, id = station.id }
            end
        end
    end
    if view.elsewhere then
        view.elsewhere.id = nil
    end

    local Library, Player = module("Library"), module("Player")
    local now = module("Clock"):Now()
    local onAir = locate(session.slots, now) -- the station's song, fight or not
    -- In a fight the window shows the fight music, which is what is heard.
    local slots = programme(session, now)
    view.fight = slots ~= session.slots
    local active, upcoming = locate(slots, now)
    local playing = Player:GetCurrent()

    -- Vote to skip: for a listener of somebody else's station that allows it,
    -- while a song is on. voteSlot is that song's key.
    view.skipMode = session.skip or 0
    -- A co-DJ of this station: they skip outright (a vote that decides).
    view.crew = module("Crew"):IsCoDJ(session)
    view.handover = session.handover
    view.upnext = session.upnext -- what the host has queued (for its co-DJs)
    if not session.mine and (view.skipMode > 0 or view.crew) and onAir and not view.fight then
        view.voteSlot = onAir.key
        view.votes = session.votes or 0
        view.voteOf = audienceOf(session, true)
        view.voted = self.voted[session.key] == onAir.key
    end

    local heard -- the slot of the song actually sounding here
    if playing then
        for _, slot in ipairs(slots) do
            if slot.key == playing.key then
                heard = slot
            end
        end
        if not heard and playing.key == session.runoutKey then
            heard = {
                track = playing.trackId,
                startAt = now,
                beginAt = now,
                offset = 0,
                duration = playing.duration,
                key = playing.key,
            }
        end
    end

    local shown = heard or active or upcoming
    if upcoming and upcoming ~= shown then
        -- What follows the song that is on, for the window's "Up next".
        view.nextTrack = Library:Describe(upcoming.track)
        -- Where in it the song will begin, when not at its start.
        view.nextOffset = (upcoming.offset or 0) > 0 and upcoming.offset or nil
        view.nextIn = view.nextIn or (upcoming.beginAt - now)
    end
    if shown then
        view.trackId = shown.track
        -- A SoundCloud track this copy has not saved still has a name to
        -- show, when the DJ said it.
        view.track = Library:Describe(shown.track)
        view.remote = Library.IsRemoteId(shown.track)
        view.duration = view.track and view.track.duration or shown.duration
        view.note = self.notes[shown.key]
    end

    if not view.tunedIn then
        view.status = "tunedout"
        if active then
            view.elapsed = now - active.startAt
        end
    elseif heard then
        local sounding = playing.willPlay
        if playing.remote then
            -- The companion app plays it: no app, no sound; and the app may
            -- have found that SoundCloud will not let this track play here.
            local Companion = module("Companion")
            local youtube = Library.IsYouTubeId(playing.trackId)
            local failed, why = Companion:HasFailed(playing.trackId)
            view.youtube = youtube
            sounding = Companion:IsReady()
            if not sounding then
                view.note = "nocompanion"
            elseif youtube and not Companion.playsYouTube then
                sounding = false
                view.note = "oldapp" -- an app from before it played videos
            elseif youtube and not Library:VideoOf(playing.trackId) then
                -- The DJ's copy has not said which video this number is (a
                -- copy from before videos never will): nothing to play.
                sounding = false
                view.note = "novideo"
            elseif failed then
                sounding = false
                -- A video window the listener closed is theirs to know of.
                view.note = (youtube and why == 5) and "closed" or "unavailable"
            end
        end
        view.status = sounding and "playing" or "refused"
        view.elapsed = Compat.Uptime() - playing.startedAt
        view.behind = (now - heard.startAt) - view.elapsed > Constants.LATE_GRACE
    elseif active then
        local joining = self.joining
        if joining and joining.key == active.key then
            view.status = "joining"
            view.joinIn = math.max(0, joining.at - now)
        else
            view.status = view.track and "waiting" or "missing"
        end
        view.elapsed = now - active.startAt
        if upcoming then
            view.nextIn = upcoming.beginAt - now
        end
    elseif upcoming then
        view.status = "starting"
        view.startsIn = upcoming.beginAt - now
        if upcoming.offset > 0 then
            view.startsAt = upcoming.offset
            view.elapsed = upcoming.offset
        end
    else
        view.status = "idle"
    end
    return view
end
