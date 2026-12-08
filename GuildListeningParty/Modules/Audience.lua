-- Guild Listening Party: who is listening.
--
-- Every copy that hears a station and is tuned in says so to the room the
-- station is played for (the guild, or the party): once a few seconds after
-- it starts listening, then every LISTEN_BEAT seconds, and again when
-- somebody asks what is on. It says goodbye when the player tunes out, goes
-- over to another station, or logs out. From those messages every copy in
-- that room keeps the same lists of listeners, one per station: the window
-- shows the one of the station heard here, and how many each station has
-- (the busiest is the one a newcomer hears).
--
-- The list is what the room has said lately, not a guarantee:
--   * A listener inside a dungeon or raid cannot send (the game blocks
--     addon messages there). They drop off the list after LISTEN_TIMEOUT
--     although they still hear the songs that were already announced.
--   * A player can choose not to be listed (setting "showListening").
--   * The DJ is not a listener: the programme already says who that is.

local _, ns = ...

local Compat = ns.Compat
local Constants = ns.Constants
local Events = ns.Events

local Audience = ns:NewModule("Audience")

local ANNOUNCE_KEY = "audience.announce"
local BEAT_KEY = "audience.beat"
local SWEEP_KEY = "audience.sweep"
local SWEEP_INTERVAL = 30

local function module(name)
    return ns:GetModule(name)
end

function Audience:Initialize()
    self.heard = {} -- listener key -> { station, room, at }: what the rooms have said
    self.wanted = nil -- number of the station this copy listens to and may say so about
    self.wantedRoom = nil -- the room that station is played for
    self.said = false -- whether the guild has been told
    self.lastSaidAt = nil
    self.counters = { said = 0, left = 0, heard = 0 }
end

function Audience:Enable()
    module("Scheduler"):StartTicker(SWEEP_KEY, SWEEP_INTERVAL, function()
        self:Sweep()
    end)
    self:Sync()
end

-------------------------------------------------------------------------------
-- Telling the guild
-------------------------------------------------------------------------------

--- The number and the room of the set this copy is listening to and may be
--- listed for, or nil: tuned out, hidden by choice, off air, or the DJ of it.
local function listeningTo()
    local Settings = ns.Settings
    if not Settings:Get("tunedIn") or not Settings:Get("showListening") then
        return nil, nil
    end
    local session = module("Station"):GetSession()
    if not session or session.mine then
        return nil, nil
    end
    return session.id, session.room
end

--- A random short wait, so that a whole guild does not speak at once when a
--- DJ goes on air or somebody asks what is on.
local function jitter()
    local span = Constants.LISTEN_JITTER_MAX - Constants.LISTEN_JITTER_MIN
    return Constants.LISTEN_JITTER_MIN + Compat.Random() * span
end

--- Says "I am listening" and keeps saying it.
function Audience:Say()
    local id = self.wanted
    if not id then
        return
    end
    module("Comm"):SendListen(id, true, self.wantedRoom)
    self.said = true
    self.lastSaidAt = Compat.Uptime()
    self.counters.said = self.counters.said + 1
    local Scheduler = module("Scheduler")
    if not Scheduler:HasTicker(BEAT_KEY) then
        Scheduler:StartTicker(BEAT_KEY, Constants.LISTEN_BEAT, function()
            self:Say()
        end)
    end
end

--- Brings what the guild was told in line with what this copy is doing.
--- Safe to call at any time and as often as needed.
function Audience:Sync()
    local id, room = listeningTo()
    if id == self.wanted and room == self.wantedRoom then
        return
    end
    local Scheduler = module("Scheduler")
    local previous, previousRoom, wasSaid = self.wanted, self.wantedRoom, self.said
    self.wanted, self.wantedRoom, self.said = id, room, false
    Scheduler:CancelDebounce(ANNOUNCE_KEY)
    Scheduler:StopTicker(BEAT_KEY)
    if previous and wasSaid then
        -- Goodbye is only worth saying while that station is still on: when
        -- it has ended, every copy has dropped its list anyway. It is still
        -- on when this copy merely stopped listening, and when it went over
        -- to another station.
        if module("Station"):Knows(previousRoom, previous) then
            module("Comm"):SendListen(previous, false, previousRoom)
            self.counters.left = self.counters.left + 1
        end
    end
    if id then
        Scheduler:Debounce(ANNOUNCE_KEY, jitter(), function()
            self:Say()
        end)
    end
    Events:Publish("AUDIENCE_CHANGED")
end

--- Somebody asked what is on (they logged in, or came out of a dungeon):
--- say it again for them, a moment later and not too often.
function Audience:OnQuery(room)
    if not self.wanted or not self.said then
        return -- not listening, or about to say so anyway
    end
    if room ~= nil and room ~= self.wantedRoom then
        return -- asked in the other room, which this set is not played for
    end
    local Scheduler = module("Scheduler")
    if Scheduler:IsPending(ANNOUNCE_KEY) then
        return
    end
    local since = Compat.Uptime() - (self.lastSaidAt or 0)
    local wait = math.max(jitter(), Constants.LISTEN_REPLY_INTERVAL - since)
    Scheduler:Debounce(ANNOUNCE_KEY, wait, function()
        self:Say()
    end)
end

--- Logout or reload: say goodbye directly, no timer will run again.
function Audience:OnLogout()
    if self.wanted and self.said then
        module("Comm"):SendListenNow(self.wanted, false, self.wantedRoom)
    end
    self.wanted, self.wantedRoom, self.said = nil, nil, false
end

function Audience:OnSettingChanged(key)
    if key == "tunedIn" or key == "showListening" then
        self:Sync()
    end
end

-------------------------------------------------------------------------------
-- Hearing the guild
-------------------------------------------------------------------------------

--- A LISTEN message arrived from somebody else in `room` (the guild when
--- not given).
function Audience:OnListen(senderKey, message, room)
    room = room or "guild"
    self.counters.heard = self.counters.heard + 1
    if message.on then
        -- Kept even when that station is not (yet) known here: its
        -- programme may simply arrive a moment after this.
        self.heard[senderKey] = { station = message.station, room = room, at = Compat.Uptime() }
    else
        local entry = self.heard[senderKey]
        if not entry or entry.station ~= message.station or entry.room ~= room then
            return
        end
        self.heard[senderKey] = nil
    end
    Events:Publish("AUDIENCE_CHANGED")
end

--- Whether `key` said lately that they listen to the station numbered `id`
--- in `room` (a vote to skip counts only from such a listener).
function Audience:Listens(key, room, id)
    local entry = self.heard[key]
    return entry ~= nil
        and entry.station == id
        and entry.room == room
        and Compat.Uptime() - entry.at <= Constants.LISTEN_TIMEOUT
end

--- How many listeners the station numbered `id` in `room` has: those heard
--- lately (never its host), and with `withSelf` this player too, when they
--- listen to it and are listed.
function Audience:CountFor(room, id, withSelf)
    if room == Constants.GLOBAL_ROOM then
        -- The player's own global station: the website counts its
        -- listeners, who are nobody this copy hears.
        local own = module("Global"):OwnListeners(id)
        if own then
            return own
        end
    end
    local now, count = Compat.Uptime(), 0
    local host = module("Station"):HostOf(room, id)
    for key, entry in pairs(self.heard) do
        local fresh = now - entry.at <= Constants.LISTEN_TIMEOUT
        if fresh and entry.station == id and entry.room == room and key ~= host then
            count = count + 1
        end
    end
    if withSelf and self.wanted == id and self.wantedRoom == room then
        count = count + 1
    end
    return count
end

--- Forgets listeners who have not been heard from for too long.
function Audience:Sweep()
    local now, changed = Compat.Uptime(), false
    for key, entry in pairs(self.heard) do
        if now - entry.at > Constants.LISTEN_TIMEOUT then
            self.heard[key] = nil
            changed = true
        end
    end
    if changed then
        Events:Publish("AUDIENCE_CHANGED")
    end
end

-------------------------------------------------------------------------------
-- What to show
-------------------------------------------------------------------------------

--- Who is on air and who is listening to the station heard here, for the
--- window and the commands:
---   onAir, djName, stationName, mine (the local player is the DJ),
---   listeners  a list of { key, name, me }, by name; the DJ is not in it
---   hidden     the local player listens but chose not to be listed
function Audience:GetView()
    local Roster = module("Roster")
    local session = module("Station"):GetSession()
    local view = { onAir = session ~= nil, listeners = {} }
    if not session then
        return view
    end
    view.djName = session.djName
    view.stationName = session.name
    view.mine = session.mine
    view.room = session.room

    local now = Compat.Uptime()
    local listeners = view.listeners
    for key, entry in pairs(self.heard) do
        local fresh = now - entry.at <= Constants.LISTEN_TIMEOUT
        local sameSet = entry.station == session.id and entry.room == session.room
        if fresh and sameSet and key ~= session.djKey then
            listeners[#listeners + 1] = { key = key, name = Roster:Display(key), me = false }
        end
    end
    if self.wanted == session.id and self.wantedRoom == session.room then
        local key = Roster:GetPlayerKey()
        listeners[#listeners + 1] = { key = key, name = Roster:Display(key), me = true }
    elseif not session.mine and ns.Settings:Get("tunedIn") then
        view.hidden = true
    end
    table.sort(listeners, function(a, b)
        local nameA, nameB = a.name:lower(), b.name:lower()
        if nameA ~= nameB then
            return nameA < nameB
        end
        return a.key < b.key
    end)
    return view
end

--- How many listeners are known for the station heard here (0 when off
--- air).
function Audience:GetCount()
    return #self:GetView().listeners
end

function Audience:Shutdown()
    local Scheduler = module("Scheduler")
    Scheduler:StopTicker(SWEEP_KEY)
    Scheduler:StopTicker(BEAT_KEY)
    Scheduler:CancelDebounce(ANNOUNCE_KEY)
end
