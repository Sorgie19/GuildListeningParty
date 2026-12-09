-- Guild Listening Party: the global room (docs/GLOBAL.md).
--
-- Guild and party stations travel on the game's chat channels. A global
-- station, played for everybody who has the addon and the companion app,
-- travels through the app and the website instead. This module keeps that
-- room: whether the app carries it, the list of global stations (asked for
-- while the player looks at it), the one station the app follows for the
-- player, the names of the DJs heard, and how publishing the player's own
-- global station goes.
--
-- The station messages are the ordinary ones (docs/PROTOCOL.md):
-- Services/Comm.lua hands those for the room "global" to this module instead
-- of to a chat channel, and reads what comes back like any other message.
-- A global DJ is known by their SoundCloud account: their key is "@" and the
-- sender the app names ("@sc123456"), shown as their SoundCloud name.

local _, ns = ...

local Compat = ns.Compat
local Constants = ns.Constants
local Events = ns.Events
local Util = ns.Util

local Global = ns:NewModule("Global")

local ROOM = Constants.GLOBAL_ROOM
local LIST_KEY = "global.list"
local TUNE_KEY = "global.tune"
local AUTO_KEY = "global.auto"
-- A list younger than this is shown as it is when the player looks again.
local LIST_FRESH = 15
-- A station picked for the player that did not answer is passed over for
-- this long.
local AUTO_RETRY = 300

local function module(name)
    return ns:GetModule(name)
end

function Global:Initialize()
    self.list = {} -- the live global stations, as the app last listed them
    self.listAt = nil -- uptime of that list
    self.listState = "none" -- "none" (not asked), "loading", "ok", "failed"
    self.watching = false -- the player looks at the list: it is kept fresh
    self.following = nil -- the station the app was last told to follow (0: none)
    self.followHello = nil -- the app session it was told in
    self.pending = nil -- { id, key, at, auto }: picked (auto: for the player), its programme on its way
    self.unanswered = {} -- station number -> uptime: picked for the player, and silent
    self.names = {} -- DJ key -> SoundCloud name
    self.status = nil -- { station, result, listeners }: the player's own station
    self.counters = { received = 0, listed = 0 }
end

--- The key of the global DJ the app names `sender` ("sc123456").
function Global.KeyOf(sender)
    return Constants.GLOBAL_KEY_PREFIX .. sender
end

--- Whether `key` is a global DJ's (and so no character's).
function Global.IsKey(key)
    return type(key) == "string" and key:sub(1, 1) == Constants.GLOBAL_KEY_PREFIX
end

--- Whether the global room is there: the app runs and carries it.
function Global:IsAvailable()
    return module("Companion"):CarriesGlobal()
end

--- Whether the player may go on air for the global room: true, or false and
--- why: "noapp" (no app, or one too old to carry it) or "signin" (not
--- signed in to SoundCloud, which is who a global DJ is).
function Global:CanDJ()
    local Companion = module("Companion")
    if not Companion:CarriesGlobal() then
        return false, "noapp"
    end
    if not Companion.signedIn then
        return false, "signin"
    end
    return true
end

--- What the player's global station is called until they name it:
--- "<SoundCloud name>'s Station".
function Global:DefaultName()
    local name = module("Companion").username
    if not name or name == "" then
        name = "?"
    end
    return Util.CleanName(
        string.format(ns.L.STATION_DEFAULT_NAME, name),
        Constants.STATION_NAME_LENGTH,
        Constants.STATION_NAME_BYTES
    )
end

--- A global DJ's SoundCloud name, as last heard.
function Global:NameOf(key)
    local name = self.names[key]
    if name and name ~= "" then
        return name
    end
    return Global.IsKey(key) and key:sub(2) or tostring(key)
end

local function noteName(self, sender, dj)
    local name = Util.SanitizeText(dj, Constants.GLOBAL_DJ_MAX_LENGTH)
    if name ~= "" then
        self.names[Global.KeyOf(sender)] = name
    end
end

-------------------------------------------------------------------------------
-- Messages
-------------------------------------------------------------------------------

--- A station message for the global room (from Services/Comm.lua): to the
--- app. Returns whether it went.
function Global:Send(text)
    return module("Companion"):SendGlobal(text)
end

--- A message of the followed station arrived from the app.
function Global:OnReceive(sender, dj, text)
    noteName(self, sender, dj)
    self.counters.received = self.counters.received + 1
    module("Comm"):OnGlobalMessage(Global.KeyOf(sender), text)
end

--- How publishing the player's own global station goes (GSTATUS).
function Global:OnStatus(station, result, listeners)
    self.status = { station = station, result = result, listeners = listeners }
    module("Booth"):OnGlobalStatus(station, result, listeners)
    Events:Publish("GLOBAL_CHANGED")
end

--- How many listen to the player's own global station `id`, as the
--- website counts them; nil when it has not said.
function Global:OwnListeners(id)
    local status = self.status
    if status and status.station == id then
        return status.listeners
    end
    return nil
end

-------------------------------------------------------------------------------
-- The list
-------------------------------------------------------------------------------

--- Asks the app for the list of global stations, unless it is younger than
--- `maxAge` seconds (nil: ask whatever its age). `done(ok)`, if given, is
--- called once the answer is in. Returns whether it asked.
function Global:Refresh(maxAge, done)
    if not self:IsAvailable() then
        self.list, self.listState = {}, "none"
        return false
    end
    if self.listState == "loading" then
        return false
    end
    if maxAge and self.listAt and Compat.Uptime() - self.listAt < maxAge and self.listState == "ok" then
        return false
    end
    self.listState = "loading"
    Events:Publish("GLOBAL_CHANGED")
    module("Companion"):RequestGlobalList(function(ok, result)
        self.listAt = Compat.Uptime()
        if ok then
            local list = {}
            for _, item in ipairs(result.items) do
                if #list < Constants.GLOBAL_LIST_LIMIT then
                    list[#list + 1] = item
                    noteName(self, item.sender, item.dj)
                end
            end
            self.list, self.listState = list, "ok"
            self.counters.listed = self.counters.listed + 1
        else
            self.listState = "failed"
        end
        Events:Publish("GLOBAL_CHANGED")
        -- Whoever asked: a player who hears nothing gets the busiest one.
        self:PickListed()
        if done then
            done(ok)
        end
    end)
    return true
end

--- The player looks at the list (`on`), or no longer: while they do, it is
--- asked for again every GLOBAL_LIST_REFRESH seconds.
function Global:Watch(on)
    on = on == true
    if on == self.watching then
        return
    end
    self.watching = on
    local Scheduler = module("Scheduler")
    if on then
        self:Refresh(LIST_FRESH)
        Scheduler:StartTicker(LIST_KEY, Constants.GLOBAL_LIST_REFRESH, function()
            self:Refresh()
        end)
    else
        Scheduler:StopTicker(LIST_KEY)
    end
end

--- The list as shown: each item of the app's list (station, listeners,
--- track, startAt, duration, sender, dj, name, title, artist) with
---   key      what the station is kept under ("global:<number>")
---   tuned    heard here      pending  picked, its programme on its way
---   mine     the player's own
--- The station heard here comes first when the list does not hold it yet.
function Global:GetList()
    local Station, Booth = module("Station"), module("Booth")
    local session = Station:GetSession()
    local own = Booth:IsOnAir() and Booth:GetRoom() == ROOM and Booth.station or nil
    local list, heardListed = {}, false
    for _, item in ipairs(self.list) do
        local entry = {}
        for field, value in pairs(item) do
            entry[field] = value
        end
        entry.key = Station.KeyOf(ROOM, item.station)
        entry.tuned = session ~= nil and not session.mine and session.key == entry.key
        entry.pending = self.pending ~= nil and self.pending.key == entry.key
        entry.mine = own == item.station
        heardListed = heardListed or entry.tuned
        list[#list + 1] = entry
    end
    if session and session.room == ROOM and not session.mine and not heardListed then
        local shown = Station:GetStations(true)
        for _, station in ipairs(shown) do
            if station.key == session.key then
                table.insert(list, 1, {
                    station = station.id,
                    key = station.key,
                    name = station.name,
                    dj = station.djName,
                    listeners = station.listeners,
                    track = station.trackId or 0,
                    title = station.track and station.track.title or "",
                    artist = station.track and station.track.artist or "",
                    tuned = true,
                })
            end
        end
    end
    return list
end

--- What to show about the list: "none" (no app to carry it), "loading",
--- "ok" or "failed", and the uptime it was listed at.
function Global:GetListState()
    if not self:IsAvailable() then
        return "none"
    end
    return self.listState, self.listAt
end

--- The global station a player means by `reference`: its place in the list
--- ("2"), or its name or its DJ's (whole, or the start, in any case).
--- Returns its number, or nil and "none" or "several".
function Global:Find(reference)
    local list = self:GetList()
    local wanted = Util.Trim(type(reference) == "string" and reference or ""):lower()
    if wanted == "" then
        return nil, "none"
    end
    if wanted:find("^%d+$") then
        local item = list[tonumber(wanted)]
        if item then
            return item.station
        end
        return nil, "none"
    end
    for _, exact in ipairs({ true, false }) do
        local found
        for _, item in ipairs(list) do
            local name, dj = (item.name or ""):lower(), (item.dj or ""):lower()
            local match
            if exact then
                match = name == wanted or dj == wanted
            else
                match = name:sub(1, #wanted) == wanted or dj:sub(1, #wanted) == wanted
            end
            if match then
                if found and found ~= item.station then
                    return nil, "several"
                end
                found = item.station
            end
        end
        if found then
            return found
        end
    end
    return nil, "none"
end

-------------------------------------------------------------------------------
-- Tuning in
-------------------------------------------------------------------------------

--- Tells the app which global station to follow: the one picked and on its
--- way, else the one heard here, else none. Global stations the player no
--- longer follows are forgotten (nothing would keep them current).
function Global:SyncFollow()
    local Station = module("Station")
    local session = Station:GetSession()
    local wanted = 0
    if self.pending then
        wanted = self.pending.id
    elseif session and session.room == ROOM and not session.mine then
        wanted = session.id
    end
    Station:ForgetGlobal(wanted)
    if not self:IsAvailable() then
        self.following, self.followHello = nil, nil
        return
    end
    -- A new app session follows nothing until told.
    local hello = module("Companion").helloAt
    if wanted ~= self.following or hello ~= self.followHello then
        self.following, self.followHello = wanted, hello
        module("Companion"):Follow(wanted)
    end
end

--- The player tunes in to the global station numbered `id`. Its programme
--- comes from the app a moment later, and it is heard as soon as it does.
--- With `automatic` it was picked for the player (see Auto): it is not
--- their pick, so a station of their party or guild takes over from it,
--- and when it does not answer nothing is said. Returns true, or false and
--- why: "noapp", "onair" (the player is on air), "unknown".
function Global:Tune(id, automatic)
    if not self:IsAvailable() then
        return false, "noapp"
    end
    if module("Booth"):IsOnAir() then
        return false, "onair"
    end
    if type(id) ~= "number" or id < 1 then
        return false, "unknown"
    end
    local Station = module("Station")
    local key = Station.KeyOf(ROOM, id)
    if not automatic and not ns.Settings:Get("tunedIn") then
        ns.Settings:Set("tunedIn", true)
    end
    if Station:Knows(ROOM, id) and not automatic then
        self.pending = nil
        return Station:TuneTo(key)
    end
    self.pending = { id = id, key = key, at = Compat.Uptime(), auto = automatic == true }
    self:SyncFollow()
    module("Scheduler"):Debounce(TUNE_KEY, Constants.GLOBAL_TUNE_WAIT, function()
        if self.pending and self.pending.key == key then
            self.pending = nil
            if automatic then
                -- Not the player's doing: passed over quietly for a while.
                self.unanswered[id] = Compat.Uptime()
            else
                ns.Logger:Print(ns.L.GLOBAL_MSG_NO_ANSWER)
            end
            self:SyncFollow()
            Events:Publish("GLOBAL_CHANGED")
        end
    end)
    Events:Publish("GLOBAL_CHANGED")
    return true
end

--- Whether the station kept under `key` is the one picked and waited for
--- (Modules/Station.lua tunes in to it the moment its programme arrives),
--- and whether it was picked for the player and not by them.
function Global:Claims(key)
    local pending = self.pending
    if pending and pending.key == key then
        return true, pending.auto
    end
    return false, false
end

--- The station picked for the player is not wanted after all (a station of
--- their own rooms came on first): it is let go.
function Global:Abandon(key)
    if self.pending and self.pending.key == key then
        self.pending = nil
        module("Scheduler"):CancelDebounce(TUNE_KEY)
        self:SyncFollow()
        Events:Publish("GLOBAL_CHANGED")
    end
end

-------------------------------------------------------------------------------
-- Picking for the player
--
-- A player who is tuned in hears the busiest station of their party and
-- guild (Modules/Station.lua). When neither has one on air, the same holds
-- for the global room: its busiest station is picked for them, unless they
-- switched that off (setting "autoGlobal"). The website lists the stations
-- busiest first, so it is the first of the list. Nothing tells a copy that
-- a global station has begun: the list is asked for when a choice is due
-- (Station:Choose) and then every GLOBAL_LIST_REFRESH seconds for as long
-- as the player hears nothing. A station picked this way is not the
-- player's pick: one of their own rooms takes over the moment it starts.
-------------------------------------------------------------------------------

--- Whether a global station should be picked for the player now: the app
--- carries the room, they are tuned in and want one picked, and they
--- neither hear a station nor are about to (on air, picking, settling).
function Global:WantsAuto()
    if not self:IsAvailable() or self.pending then
        return false
    end
    if not ns.Settings:Get("tunedIn") or not ns.Settings:Get("autoGlobal") then
        return false
    end
    local Booth, Station = module("Booth"), module("Station")
    if Booth:IsOnAir() or Booth.checking then
        return false
    end
    return Station:GetSession() == nil and not Station:IsSettling()
end

--- With a list in hand: the busiest station of it becomes the one heard,
--- for a player who wants one picked (see WantsAuto). Returns whether one
--- was picked.
function Global:PickListed()
    if self.listState ~= "ok" or not self:WantsAuto() then
        return false
    end
    local now = Compat.Uptime()
    for _, item in ipairs(self.list) do -- busiest first, as the website lists them
        local silentAt = self.unanswered[item.station]
        if not silentAt or now - silentAt >= AUTO_RETRY then
            self.unanswered[item.station] = nil
            return (self:Tune(item.station, true))
        end
    end
    return false
end

--- A choice is due and nothing of the player's own rooms is on air: the
--- list is asked for (unless it is fresh) and its busiest station picked.
--- Returns whether the player wants one picked.
function Global:Auto()
    if not self:WantsAuto() then
        return false
    end
    if not self:Refresh(LIST_FRESH) then
        self:PickListed() -- a fresh list, or one on its way (picked when it comes)
    end
    return true
end

function Global:Enable()
    module("Scheduler"):StartTicker(AUTO_KEY, Constants.GLOBAL_LIST_REFRESH, function()
        self:Auto()
    end)
end

function Global:OnSettingChanged(key, value)
    if key == "autoGlobal" then
        if value then
            self:Auto()
        else
            -- No station picked for them any more: not the one on its way,
            -- and not the one heard.
            if self.pending and self.pending.auto then
                self:Abandon(self.pending.key)
            end
            module("Station"):LeaveAutoGlobal()
        end
    end
end

--- Whether the global station kept under `key` is one this copy wants to
--- hear of: the one picked and on its way, or the one the app follows.
function Global:Wants(key)
    if self.pending and self.pending.key == key then
        return true
    end
    local following = self.following
    return following ~= nil and following ~= 0 and module("Station").KeyOf(ROOM, following) == key
end

--- A station is heard here now: when it was the one waited for, the wait
--- is over.
function Global:OnTuned(key)
    if self.pending and self.pending.key == key then
        self.pending = nil
        module("Scheduler"):CancelDebounce(TUNE_KEY)
        Events:Publish("GLOBAL_CHANGED")
    end
end

--- Reports a global station to the website's keepers: `reason` is one of
--- "name", "music", "spam", "other". Returns whether it went.
function Global:Report(id, reason)
    if not self:IsAvailable() then
        return false, "noapp"
    end
    if not Constants.REPORT_REASONS[reason] then
        reason = "other"
    end
    return module("Companion"):Report(id, reason)
end

-------------------------------------------------------------------------------
-- The app
-------------------------------------------------------------------------------

--- The app came, went or said something new.
function Global:OnCompanionChanged()
    if self:IsAvailable() then
        self:SyncFollow()
        if self.watching and self.listState == "none" then
            self:Refresh()
        end
        -- The app is here (now): a player who hears nothing may get the
        -- busiest global station.
        self:Auto()
    else
        -- No app to carry the room: what was heard of it is over.
        self.following, self.followHello, self.pending = nil, nil, nil
        self.list, self.listState = {}, "none"
        local Station = module("Station")
        if Station:HighestNumber(ROOM) > 0 then
            Station:DropRoom(ROOM, "lost")
        end
    end
    Events:Publish("GLOBAL_CHANGED")
end

function Global:Shutdown()
    module("Scheduler"):StopTicker(LIST_KEY)
    module("Scheduler"):StopTicker(AUTO_KEY)
end

--- For /glp status.
function Global:Describe()
    local status = self.status
    return {
        available = self:IsAvailable(),
        following = self.following,
        pending = self.pending and self.pending.id or nil,
        auto = ns.Settings:Get("autoGlobal"),
        listed = #self.list,
        listState = self.listState,
        status = status
                and string.format("%d: result %d, %d listening", status.station, status.result, status.listeners)
            or nil,
        received = self.counters.received,
        lists = self.counters.listed,
    }
end
