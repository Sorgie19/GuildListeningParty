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
-- A list younger than this is shown as it is when the player looks again.
local LIST_FRESH = 15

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
    self.pending = nil -- { id, key, at }: picked, its programme on its way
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
--- Returns true, or false and why: "noapp", "onair" (the player is on air),
--- "unknown".
function Global:Tune(id)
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
    if not ns.Settings:Get("tunedIn") then
        ns.Settings:Set("tunedIn", true)
    end
    if Station:Knows(ROOM, id) then
        self.pending = nil
        return Station:TuneTo(key)
    end
    self.pending = { id = id, key = key, at = Compat.Uptime() }
    self:SyncFollow()
    module("Scheduler"):Debounce(TUNE_KEY, Constants.GLOBAL_TUNE_WAIT, function()
        if self.pending and self.pending.key == key then
            self.pending = nil
            ns.Logger:Print(ns.L.GLOBAL_MSG_NO_ANSWER)
            self:SyncFollow()
            Events:Publish("GLOBAL_CHANGED")
        end
    end)
    Events:Publish("GLOBAL_CHANGED")
    return true
end

--- Whether the player picked the station kept under `key` and waits for it
--- (Modules/Station.lua tunes in to it the moment its programme arrives).
function Global:Claims(key)
    return self.pending ~= nil and self.pending.key == key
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
end

--- For /glp status.
function Global:Describe()
    local status = self.status
    return {
        available = self:IsAvailable(),
        following = self.following,
        pending = self.pending and self.pending.id or nil,
        listed = #self.list,
        listState = self.listState,
        status = status
                and string.format("%d: result %d, %d listening", status.station, status.result, status.listeners)
            or nil,
        received = self.counters.received,
        lists = self.counters.listed,
    }
end
