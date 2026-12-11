-- Guild Listening Party: co-DJs.
--
-- The host of a station can name up to CREW_LIMIT of its listeners co-DJs,
-- in takeover order. The host's copy tells the room (CREW) who they are,
-- and, while there are any, what is queued (UPNEXT). A co-DJ can queue songs
-- and have one played next (a REQUEST the host takes without asking), skip
-- the song that is on (a VOTE that decides at once), and answer the
-- listeners' requests (a DECISION the host carries out). A co-DJ cannot
-- rename the station, change its settings or its crew.
--
-- When the host goes off air with a crew, or logs out, it says so (END
-- "handover"); a host not heard for SESSION_TIMEOUT is gone too, unless the
-- co-DJ's own copy could not hear meanwhile (chat lockdown): then it asks
-- first. The first co-DJ still about takes the station over: the same
-- number and name, the programme as it stands, the queue from the last
-- UPNEXT, and the crew behind them. Each co-DJ waits HANDOVER_STAGGER
-- seconds per place in line, so that two do not claim it at once; should
-- two end up on air under one number anyway (two claims, or a host back
-- from a silence), every copy settles it the same way (see "Two on air
-- under one number" below).
--
-- Who may take a station over is decided by every listener's copy for
-- itself: only a co-DJ on the crew the host last named, and only once the
-- host is gone.

local _, ns = ...

local Compat = ns.Compat
local Constants = ns.Constants
local Events = ns.Events
local Util = ns.Util

local Crew = ns:NewModule("Crew")

local UPNEXT_KEY = "crew.upnext"

local function module(name)
    return ns:GetModule(name)
end

local function say(fmt, ...)
    ns.Logger:Print(fmt, ...)
end

function Crew:Initialize()
    -- The host's side: the co-DJs of the player's station, in takeover
    -- order, and how often that list has changed.
    self.list = {}
    self.rev = 0
    self.upRev = 0
    self.beats = 0
    self.lastUp = nil -- the text of the queue last sent
    -- After taking a station over: the crew as it was then, which settles a
    -- second claim (the one earlier in it keeps the station).
    self.succession = nil
    -- How many of the list were ahead of the player in that line: they may
    -- claim the station back (a co-DJ out of touch for a while).
    self.ahead = 0
    -- The hosts the station had before the player took it over, oldest
    -- first: each ranks before the player (see contest).
    self.formerHosts = {}
    self.waiting = {}
    -- station key -> uptime this copy asked what is on, before believing
    -- that the host is gone (see hostSurelyGone)
    self.asked = {} -- station key -> true while this co-DJ waits to take over
    self.counters = { added = 0, takeovers = 0 }
end

local function indexOf(list, key)
    for index, value in ipairs(list or {}) do
        if value == key then
            return index
        end
    end
    return nil
end

local function copy(list)
    local out = {}
    for index, value in ipairs(list or {}) do
        out[index] = value
    end
    return out
end

local function without(list, key)
    local out = {}
    for _, value in ipairs(list or {}) do
        if value ~= key then
            out[#out + 1] = value
        end
    end
    return out
end

-------------------------------------------------------------------------------
-- The host's side
-------------------------------------------------------------------------------

--- The player's co-DJs (keys, in takeover order). Callers must not change it.
function Crew:GetList()
    return self.list
end

function Crew:HasCrew()
    return #self.list > 0
end

--- Whether `key` is one of the player's co-DJs.
function Crew:IsMember(key)
    return indexOf(self.list, key) ~= nil
end

--- The queue as UPNEXT carries it: what follows the song announced next
--- (that one is on the programme already), at most UPNEXT_LIMIT.
local function upnext()
    local Booth, Library = module("Booth"), module("Library")
    local entries = {}
    for index, id in ipairs(Booth.queue) do
        local skip = index == 1 and Booth.nextFromQueue and Booth.next == id
        local track = Library:Get(id)
        if not skip and track and #entries < Constants.UPNEXT_LIMIT then
            -- `offset`: where in the song it begins, when not at its start.
            entries[#entries + 1] = { track = id, duration = track.seconds, offset = Booth:QueuedOffset(index) }
        end
    end
    return entries
end

--- The queue in a few characters, to tell whether it changed.
local function upnextText(entries)
    local parts = {}
    for index, entry in ipairs(entries) do
        parts[index] = entry.track .. ":" .. entry.duration .. ":" .. (entry.offset or 0)
    end
    return table.concat(parts, ",")
end

--- Tells the room who the co-DJs are.
function Crew:SendCrew()
    local Booth = module("Booth")
    if Booth:IsOnAir() then
        module("Comm"):SendCrew(Booth.station, self.rev, self.list, Booth:GetRoom(), self.ahead)
    end
end

--- Tells the room what is queued, for the co-DJs.
function Crew:SendUpnext()
    local Booth = module("Booth")
    if not Booth:IsOnAir() then
        return
    end
    local entries = upnext()
    self.lastUp = upnextText(entries)
    self.upRev = self.upRev + 1
    module("Comm"):SendUpnext(Booth.station, self.upRev, entries, Booth:GetRoom())
    -- UPNEXT carries numbers only: a co-DJ who takes the station over can
    -- only play the queued videos it was told the id of.
    local ids = {}
    for index, entry in ipairs(entries) do
        ids[index] = entry.track
    end
    self:SayVideos(ids, "upnext")
end

--- The host names the YouTube videos among the songs `ids` (TRACK, with
--- the video's id): those of its fight music, or of its queue (`what`).
--- The same videos are not named again within VIDEO_REPEAT seconds, however
--- often FIGHT and UPNEXT go out.
function Crew:SayVideos(ids, what)
    local Booth, Library = module("Booth"), module("Library")
    if not Booth:IsOnAir() then
        return
    end
    local videos, names = {}, {}
    for _, id in ipairs(ids) do
        local track = Library.IsYouTubeId(id) and Library:Get(id)
        if track and track.video then
            videos[#videos + 1] = track
            names[#names + 1] = track.video
        end
    end
    if #videos == 0 then
        return
    end
    self.videosSaid = self.videosSaid or {}
    local said = self.videosSaid[what]
    local text = table.concat(names, ",")
    local now = Compat.Uptime()
    if said and said.text == text and said.station == Booth.station and now - said.at < Constants.VIDEO_REPEAT then
        return
    end
    self.videosSaid[what] = { text = text, station = Booth.station, at = now }
    for _, track in ipairs(videos) do
        module("Comm"):SendTrack(Booth.station, track.id, track.title, track.artist, Booth:GetRoom(), track.video, true)
    end
end

--- The booth changed: when the queue did, the co-DJs hear of it a moment
--- later (a burst of changes goes out as one message).
function Crew:OnBoothChanged()
    if not module("Booth"):IsOnAir() or #self.list == 0 then
        return
    end
    if upnextText(upnext()) ~= self.lastUp then
        module("Scheduler"):Debounce(UPNEXT_KEY, 1, function()
            self:SendUpnext()
        end)
    end
end

--- With every heartbeat of the host's: every fourth one repeats the crew and
--- the queue, for whoever missed them.
function Crew:Heartbeat()
    self.beats = self.beats + 1
    if #self.list > 0 and self.beats % 4 == 0 then
        self:SendCrew()
        self:SendUpnext()
    end
end

--- With every answer to a QUERY.
function Crew:Answer()
    if #self.list > 0 then
        self:SendCrew()
        self:SendUpnext()
    end
end

--- Names `key` a co-DJ, behind the others. Returns true, or false and why:
--- "offair", "self", "listener" (not listening to the station), "rank" (may
--- not DJ in the room), "already", "full".
function Crew:Add(key)
    local Booth, Roster = module("Booth"), module("Roster")
    if not Booth:IsOnAir() then
        return false, "offair"
    end
    if not key or Roster:IsSelf(key) then
        return false, "self"
    end
    if indexOf(self.list, key) then
        return false, "already"
    end
    if #self.list >= Constants.CREW_LIMIT then
        return false, "full"
    end
    local room = Booth:GetRoom()
    if not module("Audience"):Listens(key, room, Booth.station) then
        return false, "listener"
    end
    if (module("Station"):TierOf(key, nil, room) or 0) < 1 then
        return false, "rank"
    end
    self.list[#self.list + 1] = key
    self.rev = self.rev + 1
    self.counters.added = self.counters.added + 1
    self:SendCrew()
    self:SendUpnext()
    Events:Publish("BOOTH_CHANGED")
    return true
end

--- Takes `key` off the crew. Returns whether they were on it.
function Crew:Remove(key)
    local place = indexOf(self.list, key)
    if not place then
        return false
    end
    if place <= self.ahead then
        self.ahead = self.ahead - 1
    end
    self.list = without(self.list, key)
    self.rev = self.rev + 1
    self:SendCrew()
    Events:Publish("BOOTH_CHANGED")
    return true
end

--- The player a host means by `name`: a co-DJ, or one of the station's
--- listeners (whole name, or the start of one, in any case). Returns their
--- key, or nil and "none" or "several".
function Crew:Find(name)
    local wanted = Util.Trim(name or ""):lower()
    if wanted == "" then
        return nil, "none"
    end
    local Roster = module("Roster")
    local candidates = {}
    for _, key in ipairs(self.list) do
        candidates[#candidates + 1] = { key = key, name = Roster:Display(key) }
    end
    for _, listener in ipairs(module("Audience"):GetView().listeners) do
        if not listener.me and not indexOf(self.list, listener.key) then
            candidates[#candidates + 1] = listener
        end
    end
    for _, exact in ipairs({ true, false }) do
        local found
        for _, candidate in ipairs(candidates) do
            local lower = candidate.name:lower()
            if (exact and lower == wanted) or (not exact and lower:sub(1, #wanted) == wanted) then
                if found then
                    return nil, "several"
                end
                found = candidate.key
            end
        end
        if found then
            return found
        end
    end
    return nil, "none"
end

--- The player's station ended (or was handed over): the crew goes with it.
function Crew:Reset()
    self.list = {}
    self.succession = nil
    self.ahead = 0
    self.formerHosts = {}
    self.beats = 0
    self.lastUp = nil
    module("Scheduler"):CancelDebounce(UPNEXT_KEY)
end

-------------------------------------------------------------------------------
-- The listeners' side
-------------------------------------------------------------------------------

--- A CREW arrived: who the co-DJs of a station are. Only its host is
--- believed.
function Crew:OnCrew(senderKey, message, room)
    local Station, Roster = module("Station"), module("Roster")
    local station = Station.stations[Station.KeyOf(room, message.station)]
    if not station or station.mine or station.djKey ~= senderKey then
        return
    end
    if message.rev < (station.crewRev or -1) then
        return
    end
    local list = {}
    for name in message.codjs:gmatch("[^,]+") do
        list[#list + 1] = Roster:KeyFor(name)
    end
    local me = Roster:GetPlayerKey()
    local was = indexOf(station.crew, me) ~= nil
    station.crew, station.crewRev = list, message.rev
    station.ahead = math.min(message.ahead or 0, #list)
    local now = indexOf(list, me) ~= nil
    if now and not was then
        say(ns.L.CREW_MSG_MADE, station.djName, station.name)
    elseif was and not now then
        say(ns.L.CREW_MSG_REMOVED, station.name)
    end
    Events:Publish("STATION_CHANGED")
end

--- An UPNEXT arrived: what is queued on a station. Only its host is
--- believed.
function Crew:OnUpnext(senderKey, message, room)
    local Station = module("Station")
    local station = Station.stations[Station.KeyOf(room, message.station)]
    if not station or station.mine or station.djKey ~= senderKey then
        return
    end
    if message.rev < (station.upRev or -1) then
        return
    end
    local entries = {}
    for track, duration in message.tracks:gmatch("(%d+):(%d+)") do
        entries[#entries + 1] = { track = tonumber(track), duration = tonumber(duration) }
    end
    -- Where those of them begin that do not begin at their start: by their
    -- place in the list. One that is not inside its song says nothing.
    for place, seconds in (message.offsets or ""):gmatch("(%d+):(%d+)") do
        local entry = entries[tonumber(place)]
        local offset = tonumber(seconds)
        if entry and offset < entry.duration then
            entry.offset = offset
        end
    end
    station.upnext, station.upRev = entries, message.rev
    Events:Publish("STATION_CHANGED")
end

--- Whether the player is a co-DJ of `station` (the station heard here when
--- not given).
function Crew:IsCoDJ(station)
    station = station or module("Station"):GetSession()
    if not station or station.mine then
        return false
    end
    return indexOf(station.crew, module("Roster"):GetPlayerKey()) ~= nil
end

--- A co-DJ puts a song on the station heard here: at the end of its queue,
--- or (`playNext`) to be played next; with `position`, to begin that many
--- seconds into it. Returns true, or false and why: "notcrew", "unknown".
function Crew:Ask(trackId, playNext, position)
    local station = module("Station"):GetSession()
    if not self:IsCoDJ(station) then
        return false, "notcrew"
    end
    local track = module("Library"):Get(trackId)
    if not track then
        return false, "unknown"
    end
    local offset = 0
    if type(position) == "number" and position > 0 then
        offset = module("Library"):SeekPoint(track, position) or 0
    end
    local Requests = module("Requests")
    Requests.lastReq = Requests.lastReq % 9999999 + 1
    -- The host answers it like a request (always yes, unless it cannot play
    -- the song): the co-DJ is told the same way.
    Requests.asked[station.key] =
        { req = Requests.lastReq, track = track.id, title = track.title, at = Compat.Uptime() }
    module("Comm"):SendRequest({
        station = station.id,
        req = Requests.lastReq,
        track = track.id,
        duration = track.seconds,
        title = track.title,
        artist = track.artist or "",
        playNext = playNext == true,
        video = track.video, -- a YouTube video goes with its id
        offset = offset,
    }, station.room, true)
    return true
end

-------------------------------------------------------------------------------
-- Taking a station over
-------------------------------------------------------------------------------

--- Whether `key` seems to be about to take `station` over: somebody heard
--- saying they listen to it lately.
local function about(key, station)
    local entry = module("Audience").heard[key]
    return entry ~= nil
        and entry.station == station.id
        and entry.room == station.room
        and Compat.Uptime() - entry.at <= Constants.LISTEN_TIMEOUT
end

--- Whether this copy may believe that the host of `station` is gone. One
--- that could not hear for a while (chat lockdown) since it last heard the
--- host knows nothing of the sort, as the host may have gone on all along:
--- once it can hear again it asks what is on, and believes it only if the
--- host is still unheard CLAIM_RECHECK seconds later.
local function hostSurelyGone(self, station)
    local Comm = module("Comm")
    if Comm:IsBlocked() then
        return false
    end
    local blockedAt = Comm:LastBlockedAt()
    local heardAt = math.max(station.lastHeard or 0, station.handoverAt or 0)
    if not blockedAt or blockedAt < heardAt then
        return true
    end
    local asked = self.asked[station.key]
    if not asked or asked <= blockedAt then
        self.asked[station.key] = Compat.Uptime()
        module("Station"):Query(true, station.room)
        return false
    end
    return Compat.Uptime() - asked >= Constants.CLAIM_RECHECK
end

--- Takes the station over now, unless somebody else has, it ended, or the
--- player cannot.
function Crew:TakeOver(key)
    self.waiting[key] = nil
    local Station, Booth = module("Station"), module("Booth")
    local station = Station.stations[key]
    if not station or station.mine or not (station.handover or station.lost) then
        return false
    end
    if not self:IsCoDJ(station) or Booth:IsOnAir() or Booth.checking or not Booth:CanDJ(station.room) then
        return false
    end
    if not hostSurelyGone(self, station) then
        return false -- tried again with the station module's next look
    end
    self.counters.takeovers = self.counters.takeovers + 1
    local me = module("Roster"):GetPlayerKey()
    self.list = without(station.crew, me)
    self.ahead = (indexOf(station.crew, me) or 1) - 1
    self.succession = copy(station.crew)
    self.formerHosts = without(station.formerHosts, me)
    self.formerHosts[#self.formerHosts + 1] = station.djKey
    self.rev = (station.crewRev or 0) + 1
    return Booth:Inherit(station)
end

--- The host of `station` is gone (it handed over, or went silent): when the
--- player is on its crew, take it over in a moment, by their place in line.
--- Called again with every look the station module takes while it is so.
function Crew:OnHostGone(station)
    if station.mine or self.waiting[station.key] or not self:IsCoDJ(station) then
        return
    end
    -- Only a co-DJ who is listening to it: one who tuned out, or went over
    -- to another station, has chosen not to carry it on.
    if module("Station"):GetSession() ~= station or not ns.Settings:Get("tunedIn") then
        return
    end
    if module("Booth"):IsOnAir() or not hostSurelyGone(self, station) then
        return
    end
    local me = module("Roster"):GetPlayerKey()
    local place = indexOf(station.crew, me)
    local delay = (place - 1) * Constants.HANDOVER_STAGGER
    for index = 1, place - 1 do
        if about(station.crew[index], station) then
            -- Somebody ahead seems to be about: give them the time to.
            delay = delay + Constants.HANDOVER_BACKUP
            break
        end
    end
    self.waiting[station.key] = true
    local key = station.key
    -- Never at once: this is called while the station module looks through
    -- its stations.
    module("Scheduler"):After(math.max(delay, 0.1), function()
        self:TakeOver(key)
    end)
end

-------------------------------------------------------------------------------
-- Two on air under one number
--
-- A host who went silent may come back still on air after a co-DJ took its
-- station over; two of the crew may both have claimed it. Every copy (each
-- of the two, and every listener) settles it the same way, from what both
-- say in their STATE:
--
-- 1. One whose messages could not get through lately (FLAG_SILENT: a chat
--    lockdown, or the game stood still) gives way to one whose could: the
--    room went on with the one it heard.
-- 2. Between two alike, the one first in the line keeps it: a host before
--    those who took the station over from it, an earlier co-DJ before a
--    later one.
--
-- The one who gives way steps down without a word, the other repeats its
-- programme so that the first hears it. Anybody outside the line is no part
-- of this: their STATE under the number is not believed.
-------------------------------------------------------------------------------

local function silent(flags)
    return flags ~= nil and math.floor(flags / Constants.FLAG_SILENT) % 2 == 1
end

--- Whether the challenger takes the station from the incumbent.
local function contest(incumbentSilent, challengerSilent, challengerFirst)
    if incumbentSilent ~= challengerSilent then
        return incumbentSilent
    end
    return challengerFirst
end

--- Whether `key` comes before the player in the line of their own station.
local function beforeMe(self, key)
    if indexOf(self.formerHosts, key) then
        return true
    end
    local place = indexOf(self.list, key)
    if place and place <= self.ahead then
        return true
    end
    local theirs, mine = indexOf(self.succession, key), indexOf(self.succession, module("Roster"):GetPlayerKey())
    return theirs ~= nil and mine ~= nil and theirs < mine
end

--- Whether `key` comes before the host of `station` in its line.
local function beforeHost(station, key)
    if indexOf(station.formerHosts, key) then
        return true
    end
    local place = indexOf(station.crew, key)
    if place and place <= (station.ahead or 0) then
        return true
    end
    local theirs, current = indexOf(station.succession, key), indexOf(station.succession, station.djKey)
    return theirs ~= nil and current ~= nil and theirs < current
end

--- Whether `senderKey` is in the line of `station`: on its crew, on it when
--- it was last taken over, or one of its former hosts. Their claim to it is
--- settled by Succeeds, never by the rule for two stations that picked one
--- number by chance.
function Crew:InLine(station, senderKey)
    if station.mine then
        return indexOf(self.list, senderKey) ~= nil
            or indexOf(self.succession, senderKey) ~= nil
            or indexOf(self.formerHosts, senderKey) ~= nil
    end
    return indexOf(station.crew, senderKey) ~= nil
        or indexOf(station.succession, senderKey) ~= nil
        or indexOf(station.formerHosts, senderKey) ~= nil
end

--- Whether `senderKey`'s programme (with `flags`) for the known `station`
--- takes it over. For the player's own station: whether they step down.
function Crew:Succeeds(station, senderKey, flags)
    if not self:InLine(station, senderKey) then
        return false
    end
    if station.mine then
        return contest(module("Booth"):IsSilent(), silent(flags), beforeMe(self, senderKey))
    end
    if (station.handover or station.lost) and indexOf(station.crew, senderKey) then
        return true -- its host is gone: the crew carries it on
    end
    return contest(silent(station.flags), silent(flags), beforeHost(station, senderKey))
end

--- A listener's copy follows a station's new host: who it is, the crew that
--- is left, and the line, for a second claim. When the host was gone, the
--- line is the crew as it stood, and the host joins the former hosts.
function Crew:Follow(station, senderKey)
    if station.handover or station.lost then
        station.succession = copy(station.crew)
        station.formerHosts = copy(station.formerHosts)
        station.formerHosts[#station.formerHosts + 1] = station.djKey
    elseif not station.succession then
        station.succession = copy(station.crew)
    end
    station.formerHosts = without(station.formerHosts, senderKey)
    station.crew = without(station.succession, senderKey)
    -- Those before the new host in the line (until it says, with CREW).
    station.ahead = (indexOf(station.succession, senderKey) or 1) - 1
    station.crewRev = -1 -- the new host counts afresh
    station.upRev = -1
    station.handover, station.handoverAt = false, nil
    self.waiting[station.key] = nil
end

--- What `/glp status` says about co-DJs.
function Crew:Describe()
    local station = module("Station"):GetSession()
    return {
        hostCrew = #self.list,
        coDJ = self:IsCoDJ(station),
        added = self.counters.added,
        takeovers = self.counters.takeovers,
    }
end
