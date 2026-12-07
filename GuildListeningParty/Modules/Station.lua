-- Guild Listening Party: the station, as every listener's copy sees it.
--
-- A DJ's copy of the addon broadcasts its whole programme: which song plays
-- now, the realm time it started, and (when known) which song follows and
-- when. This module decides whose programme to follow, and makes the sound
-- output match it: start a song at its time, stop it when the DJ stops.
--
-- Because the programme carries absolute times and the song after the
-- current one, a listener who misses a message still changes songs on time,
-- and one who arrives late knows exactly where the set is.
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

local Station = ns:NewModule("Station")

local PENDING_KEY = "station.pending"
local TICK_KEY = "station.tick"
local TICK_INTERVAL = 5
local QUERY_INTERVAL = 10
-- A song that is no longer on the programme is faded just before a new one
-- starts, when that is at most this many seconds away.
local HANDOVER_WINDOW = 5

function Station:Initialize()
    self.session = nil -- the programme being followed (see newSession)
    self.generation = 0 -- bumped by every Refresh; cancels older timers
    self.pending = {} -- sender key -> { message, firstAt }: rank not known yet
    -- room -> { djKey, djName, id, at }: a set heard in a room other than
    -- the one being followed (see "Two rooms" below)
    self.elsewhere = {}
    self.lastEnded = nil -- { name, reason }: why the air went quiet
    self.notes = {} -- slot key -> "missing" / "refused"
    self.lastQueryAt = nil
    self.joining = nil -- { key, at }: waiting for a join point of that song
    self.cutLooks = 0 -- looks in a row at which the song seemed cut off
    self.counters = { adopted = 0, refused = 0, lost = 0 }
end

function Station:Enable()
    ns:GetModule("Scheduler"):StartTicker(TICK_KEY, TICK_INTERVAL, function()
        self:Tick()
    end)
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
        slots[#slots + 1] = {
            track = state.next,
            startAt = state.nextStartAt,
            duration = state.nextDuration,
            offset = 0,
            beginAt = state.nextStartAt,
            key = slotKey(state.next, state.nextStartAt),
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

--- Replaces a session's programme with a newer one.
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

--- True when a newer claim to the air wins over the one being followed:
--- leadership before members, then the later start, then the name.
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
-- Two rooms
--
-- A player can be in a guild and in a party at once, and each can have a set
-- on air. One plays here at a time: the player's own set when they DJ,
-- otherwise the set of the room they prefer (setting "preferRoom"). The
-- other set is only remembered, so that the window can say it is there and
-- so that it is picked up when the first one ends.
-------------------------------------------------------------------------------

local function noteElsewhere(self, room, djKey, djName, id)
    local known = self.elsewhere[room]
    local isNew = not known or known.djKey ~= djKey
    self.elsewhere[room] = { djKey = djKey, djName = djName, id = id, at = Compat.Uptime() }
    if isNew then
        Events:Publish("STATION_CHANGED")
    end
end

--- The set heard lately in `room` while another one is followed: { djKey,
--- djName, id }, or nil.
function Station:GetElsewhere(room)
    local known = self.elsewhere[room]
    if not known then
        return nil
    end
    if Compat.Uptime() - known.at > Constants.SESSION_TIMEOUT or not module("Roster"):HasRoom(room) then
        self.elsewhere[room] = nil
        return nil
    end
    return known
end

--- Somebody else's live set in `room`, whether it is the one followed here
--- or not: { djName, id }, or nil. The booth asks before going on air.
function Station:GetAirHolder(room)
    local session = self:GetOtherSession()
    if session and session.room == room then
        return session
    end
    return self:GetElsewhere(room)
end

--- The set that was followed is over: when another room has one, ask for it.
local function followElsewhere(self)
    for _, room in ipairs(Constants.ROOMS) do
        if self:GetElsewhere(room) then
            self:Query(true, room)
        end
    end
end

--- The live programme of somebody else, or nil.
function Station:GetOtherSession()
    local session = self.session
    if session and not session.mine and self:IsLive(session) then
        return session
    end
    return nil
end

function Station:GetSession()
    return self.session
end

-------------------------------------------------------------------------------
-- Messages
-------------------------------------------------------------------------------

local function newSession(djKey, state, tier, mine, room)
    return {
        djKey = djKey,
        djName = module("Roster"):Display(djKey),
        mine = mine or false,
        room = room or "guild", -- who the set is for: "guild" or "party"
        id = state.session,
        rev = state.rev,
        flags = state.flags,
        tier = tier,
        lastHeard = Compat.Uptime(),
        lost = false,
        slots = buildSlots(state),
    }
end

--- Acts on a programme from `senderKey`, sent to `room`, whose say over that
--- room's air is `tier`.
function Station:Accept(senderKey, state, tier, room)
    room = room or "guild"
    local current = self.session
    if tier == 0 then
        self.counters.refused = self.counters.refused + 1
        if current and not current.mine and current.djKey == senderKey then
            self:EndSession("revoked")
        end
        -- Their copy believes they may DJ. Say what we know (the open decks
        -- setting, and our own programme if we are on air) so that the copy
        -- that is out of date, theirs or ours, can put itself right.
        if room == "guild" then
            module("Policy"):OnQuery()
        end
        current = self.session
        if current and current.mine then
            module("Booth"):Reassert(room)
        end
        return
    end

    if current and not current.mine and current.djKey == senderKey then
        if state.session < current.id then
            return -- left over from an earlier set
        end
        if state.session == current.id then
            local wasLost = current.lost
            current.lastHeard, current.tier, current.flags, current.lost = Compat.Uptime(), tier, state.flags, false
            if state.rev > current.rev then
                updateProgramme(current, state)
                self:Refresh()
            elseif wasLost then
                self:Refresh()
            end
            return
        end
        -- A new set by the same DJ replaces the old one below.
    elseif current and self:IsLive(current) and current.room ~= room then
        -- A set in the other room. Our own set stays, and so does the set of
        -- the room this player would rather hear; the other one goes on for
        -- its own room without us.
        if current.mine or ns.Settings:Get("preferRoom") ~= room then
            noteElsewhere(self, room, senderKey, module("Roster"):Display(senderKey), state.session)
            return
        end
        noteElsewhere(self, current.room, current.djKey, current.djName, current.id)
    elseif current and self:IsLive(current) then
        local won = beats(tier, state.session, senderKey, currentTier(self, current), current.id, current.djKey)
        if not won then
            if current.mine then
                -- They did not know we are on air: tell them.
                module("Booth"):Reassert(room)
            end
            return
        end
        if current.mine then
            module("Booth"):StepDown(senderKey)
        end
    end

    local sameDJ = current ~= nil and current.djKey == senderKey
    self.session = newSession(senderKey, state, tier, false, room)
    -- Whether the party's roster shows this DJ (see Reevaluate).
    self.session.seenInGroup = room == "party" and module("Roster"):IsGroupMember(senderKey) == true
    self.elsewhere[room] = nil
    self.lastEnded = nil
    self.notes = {}
    self.counters.adopted = self.counters.adopted + 1
    if not sameDJ then
        notice(ns.L.MSG_ON_AIR, self.session.djName)
    end
    self:Refresh()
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
    if state.session > Compat.ServerTime() + Constants.SESSION_FUTURE_LIMIT then
        -- A set's number is the realm time it began. One from the far future
        -- is not a set anybody started, and could never be taken over.
        self.counters.refused = self.counters.refused + 1
        return
    end
    local tier = self:TierOf(senderKey, state.flags, room)
    local current = self.session
    if tier == nil and current and not current.mine and current.djKey == senderKey then
        tier = current.tier -- already vetted when the set began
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

--- An END message arrived: that DJ went off air.
function Station:OnEnd(senderKey, message, room)
    room = room or "guild"
    self.pending[senderKey] = nil
    local known = self.elsewhere[room]
    if known and known.djKey == senderKey then
        self.elsewhere[room] = nil
        Events:Publish("STATION_CHANGED")
    end
    local current = self.session
    if current and not current.mine and current.djKey == senderKey and message.session == current.id then
        self:EndSession("ended")
    end
end

--- A TRACK message arrived: what a SoundCloud track of the set is called.
--- Only the DJ being followed is believed, and only about their own set.
function Station:OnTrackInfo(senderKey, message, room)
    local current = self.session
    if not current or current.mine or current.djKey ~= senderKey then
        return
    end
    if current.id ~= message.session or current.room ~= (room or "guild") then
        return
    end
    module("Library"):NoteHeard(message.track, message.title, message.artist)
    Events:Publish("STATION_CHANGED")
end

--- Stops following the current programme. `reason` is "ended" (the DJ said
--- so), "revoked" (they may no longer DJ), "lost" (they went silent) or
--- "left" (the local player left the party the set was played for).
function Station:EndSession(reason)
    local current = self.session
    if not current then
        return
    end
    self.session = nil
    self.lastEnded = { name = current.djName, reason = reason }
    self.notes = {}
    if reason == "lost" then
        notice(ns.L.MSG_SIGNAL_LOST, current.djName)
    elseif reason == "left" then
        notice(ns.L.MSG_LEFT_PARTY, current.djName)
    else
        notice(ns.L.MSG_OFF_AIR, current.djName)
    end
    self:Refresh()
    followElsewhere(self)
end

-------------------------------------------------------------------------------
-- The local DJ booth
-------------------------------------------------------------------------------

--- The local player is on air for `room`: follow their own programme.
--- `snapshot` holds the same fields as a STATE message.
function Station:SetLocal(snapshot, room)
    room = room or "guild"
    local Roster = module("Roster")
    local current = self.session
    if not (current and current.mine and current.id == snapshot.session) then
        if current and not current.mine and current.room ~= room and self:IsLive(current) then
            -- The set that was followed goes on in its own room.
            noteElsewhere(self, current.room, current.djKey, current.djName, current.id)
        end
        current = newSession(Roster:GetPlayerKey(), snapshot, module("Booth"):GetTier(room), true, room)
        current.rev = -1
        current.slots = {}
        self.session = current
        self.elsewhere[room] = nil
        self.lastEnded = nil
        self.notes = {}
    end
    if snapshot.rev > current.rev then
        updateProgramme(current, snapshot)
    end
    self:Refresh()
end

--- The local player went off air.
function Station:ClearLocal(reason)
    local current = self.session
    if current and current.mine then
        self.session = nil
        self.lastEnded = { name = current.djName, reason = reason or "ended", mine = true }
        self.notes = {}
        self:Refresh()
        followElsewhere(self)
    end
end

-------------------------------------------------------------------------------
-- Making the sound match the programme
-------------------------------------------------------------------------------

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
    local active, upcoming = locate(session.slots, now)

    if playing and playing.key ~= session.runoutKey and not hasSlot(session.slots, playing.key) then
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
    if not session or not ns.Settings:Get("tunedIn") or not hasSlot(session.slots, slot.key) then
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
    if not session or not ns.Settings:Get("tunedIn") or not hasSlot(session.slots, slot.key) then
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
--- come (each a slot, or nil). Nothing when tuned out or off air.
function Station:GetRemoteProgramme()
    local session = self.session
    if not session or not ns.Settings:Get("tunedIn") then
        return nil, nil
    end
    local Library = module("Library")
    local active, upcoming = locate(session.slots, module("Clock"):Now())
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

--- Every few seconds: notice a song the client has cut off, and a DJ who has
--- gone silent.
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

    local session = self.session
    if not session or session.mine then
        return
    end
    local uptime = Compat.Uptime()
    if not session.lost then
        if uptime - session.lastHeard > Constants.SESSION_TIMEOUT then
            session.lost = true
            session.lostAt = uptime
            self.counters.lost = self.counters.lost + 1
            Events:Publish("STATION_CHANGED")
        end
        return
    end
    -- Lost: what was announced still plays out; after that, let go.
    local now = module("Clock"):Now()
    local lastEnd = 0
    for _, slot in ipairs(session.slots) do
        lastEnd = math.max(lastEnd, slot.startAt + slot.duration)
    end
    if now > lastEnd and uptime - session.lostAt > Constants.SESSION_FORGET then
        self:EndSession("lost")
    end
end

--- After a loading screen the client may have cut the song off.
function Station:OnLoadingScreenEnd()
    if module("Player"):WasCutOff() then
        self:Refresh()
    end
end

--- The roster, the party or the open decks setting changed: senders that
--- were waiting can be judged, and the DJ being followed may have lost the
--- right, or left.
function Station:Reevaluate()
    self:Reconsider()
    local session = self.session
    if not session or session.mine then
        return
    end
    if session.room == "party" then
        local Roster = module("Roster")
        if not Roster:InGroup() then
            self:EndSession("left")
            return
        end
        -- A DJ who leaves the party cannot say goodbye to it. Their going is
        -- only believed from a roster that has shown them before: a name the
        -- roster writes differently must never end a set.
        local present = Roster:IsGroupMember(session.djKey)
        if present then
            session.seenInGroup = true
        elseif present == false and session.seenInGroup then
            self:EndSession("ended")
            return
        end
    end
    local tier = self:TierOf(session.djKey, session.flags, session.room)
    if tier == 0 then
        self:EndSession("revoked")
    elseif tier then
        session.tier = tier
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

function Station:TuneIn()
    ns.Settings:Set("tunedIn", true)
end

function Station:TuneOut()
    ns.Settings:Set("tunedIn", false)
end

function Station:IsTunedIn()
    return ns.Settings:Get("tunedIn")
end

function Station:OnSettingChanged(key, value)
    if key == "tunedIn" then
        self:Refresh()
        if value and not self.session then
            self:Query()
        end
    elseif key == "preferRoom" then
        -- The other room's set, if it has one, answers and takes over here.
        if self.session and not self.session.mine and self.session.room ~= value then
            self:Query(true, value)
        end
    end
end

-------------------------------------------------------------------------------
-- What to show
-------------------------------------------------------------------------------

--- A description of the station for the window and the commands:
---   tunedIn, status, onAir, djName, mine, lost, lastEnded,
---   trackId, track (library entry or nil), duration, elapsed,
---   behind (hearing a late-started copy), nextIn, startsIn, note,
---   startsAt (where in the song it will begin, when not at its start)
--- status is one of: "offair", "idle", "starting", "playing", "refused",
--- "joining" (about to jump in; joinIn seconds to go), "waiting", "missing",
--- "tunedout".
function Station:GetView()
    local view = { tunedIn = ns.Settings:Get("tunedIn"), status = "offair", onAir = false }
    local session = self.session
    if not session then
        view.lastEnded = self.lastEnded
        return view
    end
    view.onAir = true
    view.djName = session.djName
    view.mine = session.mine
    view.lost = session.lost
    view.room = session.room
    -- A set in the other room, which is not the one playing here.
    for _, room in ipairs(Constants.ROOMS) do
        local known = room ~= session.room and self:GetElsewhere(room)
        if known then
            view.elsewhere = { room = room, djName = known.djName }
        end
    end

    local Library, Player = module("Library"), module("Player")
    local now = module("Clock"):Now()
    local active, upcoming = locate(session.slots, now)
    local playing = Player:GetCurrent()

    local heard -- the slot of the song actually sounding here
    if playing then
        for _, slot in ipairs(session.slots) do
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
            sounding = Companion:IsReady()
            if not sounding then
                view.note = "nocompanion"
            elseif Companion:HasFailed(playing.trackId) then
                sounding = false
                view.note = "unavailable"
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
