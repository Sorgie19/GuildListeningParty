-- Guild Listening Party: messaging.
--
-- Copies of the addon in the same guild, or in the same party or raid group,
-- talk to each other through the game's addon-message channels. Each of the
-- two is a "room" with a channel of its own, and a message stays in the room
-- it was sent to. No audio is ever sent: a message only says which song
-- number plays at which realm time. docs/PROTOCOL.md describes the format;
-- this file is its reference implementation.
--
-- Nothing received is ever evaluated as code. Messages are split with plain
-- string operations and every field is checked against a fixed schema.

local _, ns = ...

local Compat = ns.Compat
local Constants = ns.Constants
local Events = ns.Events
local Util = ns.Util

local Comm = ns:NewModule("Comm")

local MSG = Constants.MSG
local SEP = Constants.COMM_SEPARATOR
local PREFIX = Constants.COMM_PREFIX

local RETRY_KEY = "comm.retry"
local FLUSH_KEY = "comm.flush"

-------------------------------------------------------------------------------
-- Wire format
-------------------------------------------------------------------------------

-- Each kind turns a field's text into a value, or returns nil to refuse it.
local kinds = {}

local function integer(text, maxDigits, maxValue)
    if not Util.IsDigits(text, maxDigits) then
        return nil
    end
    local value = tonumber(text)
    if not value or value > maxValue then
        return nil
    end
    return value
end

function kinds.time(text)
    return integer(text, 10, Constants.MAX_TIME)
end

function kinds.count(text)
    return integer(text, 7, 9999999)
end

-- A song number: a shipped song, or a SoundCloud track (Constants.REMOTE_BASE
-- plus SoundCloud's number for it). Nothing in between is a song.
function kinds.track(text)
    local value = integer(text, 13, Constants.REMOTE_BASE + Constants.MAX_REMOTE_ID)
    if value and value > Constants.MAX_TRACK_ID and value <= Constants.REMOTE_BASE then
        return nil
    end
    return value
end

function kinds.duration(text)
    return integer(text, 5, Constants.MAX_DURATION)
end

-- Where in a song it is to begin, in whole seconds. Empty is its start (and
-- 0 is written as empty), so that a message without one is byte for byte
-- what it was before there were any.
function kinds.start(text)
    if text == "" then
        return 0
    end
    return integer(text, 5, Constants.MAX_DURATION)
end

-- Text one player says to the others, shown and never run: no control
-- characters, no separator, and not the character that starts a UI escape.
local function words(text, maxLength, mayBeEmpty)
    if #text > maxLength or text:find("[%c|;]") or (text == "" and not mayBeEmpty) then
        return nil
    end
    return text
end

function kinds.title(text)
    return words(text, Constants.TITLE_MAX_LENGTH, false)
end

function kinds.artist(text)
    return words(text, Constants.ARTIST_MAX_LENGTH, true)
end

function kinds.bit(text)
    if text == "1" then
        return true
    elseif text == "0" then
        return false
    end
    return nil
end

function kinds.version(text)
    if #text < 1 or #text > Constants.VERSION_MAX_LENGTH or text:find("[^%w%.%-]") then
        return nil
    end
    return text
end

function kinds.name(text)
    if #text < 1 or #text > Constants.NAME_MAX_LENGTH or text:find("[%c|]") then
        return nil
    end
    return text
end

-- What the DJ called the station. Empty means "not named", which the
-- listener shows as "<Name>'s Station".
function kinds.stationName(text)
    if not words(text, Constants.STATION_NAME_BYTES, true) then
        return nil
    end
    if Util.CountChars(text) > Constants.STATION_NAME_LENGTH then
        return nil
    end
    return text
end

-- Why a station ended. A word this version does not know (a later one may
-- add some) counts as plain "off".
function kinds.reason(text)
    if #text < 1 or #text > 16 or text:find("[^%l]") then
        return nil
    end
    return Constants.END_REASONS[text] and text or "off"
end

function kinds.crossfade(text)
    return integer(text, 2, Constants.MAX_CROSSFADE)
end

function kinds.skip(text)
    return integer(text, 1, Constants.MAX_SKIP_MODE)
end

-- Fight music: 0 off, 1 boss fights, 2 any combat.
function kinds.fightMode(text)
    return integer(text, 1, #Constants.FIGHT_MODES - 1)
end

function kinds.votes(text)
    return integer(text, 3, Constants.MAX_VOTES)
end

function kinds.listeners(text)
    return integer(text, 4, Constants.MAX_LISTENERS)
end

-- How many of the co-DJs listed come before the host in the line: those
-- ahead of a co-DJ who took a station over (0 to CREW_LIMIT).
function kinds.ahead(text)
    return integer(text, 1, Constants.CREW_LIMIT)
end

-- A station's co-DJs: up to CREW_LIMIT player keys, separated by ",", in
-- takeover order; empty for none.
function kinds.crew(text)
    if text == "" then
        return text
    end
    if text:find("[%c|;]") then
        return nil
    end
    local count = 0
    for name in (text .. ","):gmatch("([^,]*),") do
        count = count + 1
        if #name < 1 or #name > Constants.NAME_MAX_LENGTH or count > Constants.CREW_LIMIT then
            return nil
        end
    end
    return text
end

-- A YouTube video's id (docs/YOUTUBE.md): its eleven characters, or empty
-- for a song that is none.
function kinds.video(text)
    if text == "" or Util.IsVideoId(text) then
        return text
    end
    return nil
end

-- The songs queued on a station: up to UPNEXT_LIMIT "<track>:<duration>",
-- separated by ","; empty for none.
function kinds.upnext(text)
    if text == "" then
        return text
    end
    local count = 0
    for track, duration, rest in (text .. ","):gmatch("([^,:]*):([^,]*)(,)") do
        count = count + 1
        local valid = (kinds.track(track) or 0) >= 1 and (kinds.duration(duration) or 0) >= 1
        if not rest or count > Constants.UPNEXT_LIMIT or not valid then
            return nil
        end
    end
    -- Everything has to have been read as pairs.
    local _, commas = text:gsub(",", "")
    if count ~= commas + 1 then
        return nil
    end
    return text
end

-- Where the queued songs of an UPNEXT begin, for those that do not begin at
-- their start: "<place>:<seconds>" separated by ",", the place counted from
-- 1 in the list; empty when every one begins at its start.
function kinds.starts(text)
    if text == "" then
        return text
    end
    local count = 0
    for place, seconds in (text .. ","):gmatch("([^,:]*):([^,]*),") do
        count = count + 1
        local at = integer(place, 1, Constants.UPNEXT_LIMIT) or 0
        local valid = at >= 1 and (integer(seconds, 5, Constants.MAX_DURATION) or 0) >= 1
        if count > Constants.UPNEXT_LIMIT or not valid then
            return nil
        end
    end
    -- Everything has to have been read as pairs.
    local _, commas = text:gsub(",", "")
    if count ~= commas + 1 then
        return nil
    end
    return text
end

-- A song of a programme: "<track>:<startAt>", what a vote to skip names.
function kinds.slot(text)
    if #text > Constants.SLOT_KEY_LENGTH or not text:find("^%d+:%d+$") then
        return nil
    end
    return text
end

-- The DJ's answer to a request. A word this version does not know (a later
-- one may add some) is read, and then left alone.
function kinds.outcome(text)
    if #text < 1 or #text > 16 or text:find("[^%l]") then
        return nil
    end
    return text
end

local SCHEMAS = {
    [MSG.STATE] = {
        { "station", "time" },
        { "rev", "count" },
        { "track", "track" },
        { "startAt", "time" },
        { "duration", "duration" },
        { "next", "track" },
        { "nextStartAt", "time" },
        { "nextDuration", "duration" },
        { "flags", "count" },
        { "version", "version" },
        -- Where in the song the DJ began it; a third entry is what a field
        -- counts as when a message ends before it.
        { "offset", "duration", 0 },
        { "name", "stationName", "" },
        -- Room kept for later phases (crossfade, vote to skip): always sent,
        -- 0 until then, so that those phases append nothing.
        { "crossfade", "crossfade", 0 },
        { "skip", "skip", 0 },
        { "votes", "votes", 0 },
        -- How many listen to the station, as its host counts them: what a
        -- newcomer picks the busiest station by, before the listeners have
        -- spoken to it themselves.
        { "listeners", "listeners", 0 },
        -- Where in the next song it will begin, when not at its start (a
        -- queued song with a time to begin at). With it, `nextStartAt` is
        -- when the song begins to sound and `nextDuration` how long it is
        -- heard from there: both true for a copy that does not read this
        -- field, which plays the song's opening until it is the current one.
        { "nextOffset", "start", 0 },
    },
    [MSG.END] = {
        { "station", "time" },
        { "rev", "count" },
        { "reason", "reason", "off" },
    },
    [MSG.QUERY] = {
        { "version", "version" },
    },
    [MSG.POLICY] = {
        { "on", "bit" },
        { "at", "time" },
        { "by", "name" },
    },
    [MSG.LISTEN] = {
        { "station", "time" },
        { "on", "bit" },
        { "version", "version" },
    },
    [MSG.TRACK] = {
        { "station", "time" },
        { "track", "track" },
        { "title", "title" },
        { "artist", "artist" },
        -- A YouTube video's id: what the listeners' apps need to play it.
        { "video", "video", "" },
    },
    [MSG.CLOSE] = {
        { "station", "time" },
        { "host", "name" },
    },
    [MSG.REQUEST] = {
        { "station", "time" },
        { "req", "count" }, -- the requester's own number for it
        { "track", "track" },
        { "duration", "duration" },
        { "title", "title" },
        { "artist", "artist" },
        -- From a co-DJ: play it next rather than at the end of the queue.
        { "playNext", "bit", false },
        -- The id of a YouTube video that is asked for.
        { "video", "video", "" },
        -- Where in the song it should begin (a link with a time in it).
        { "offset", "start", 0 },
    },
    [MSG.DECISION] = {
        { "station", "time" },
        { "req", "count" },
        { "requester", "name" },
        { "outcome", "outcome" },
    },
    [MSG.VOTE] = {
        { "station", "time" },
        { "slot", "slot" }, -- the song voted against
    },
    [MSG.CREW] = {
        { "station", "time" },
        { "rev", "count" }, -- counts changes to the crew
        { "codjs", "crew" },
        -- After a takeover: the first this many of them were ahead of the
        -- new host in the line, and may claim the station back from it.
        { "ahead", "ahead", 0 },
    },
    [MSG.UPNEXT] = {
        { "station", "time" },
        { "rev", "count" },
        { "tracks", "upnext" },
        -- Where those of them begin that do not begin at their start.
        { "offsets", "starts", "" },
    },
    [MSG.FIGHT] = {
        { "station", "time" },
        { "mode", "fightMode" },
        -- The fight playlist, in playing order (as UPNEXT, at most 8).
        { "tracks", "upnext" },
        -- Where those of them begin that do not begin at their start.
        { "offsets", "starts", "" },
    },
}

-- Where a protocol-1 message carries its sender's version: the field's
-- place after the protocol number and the type.
local LEGACY_VERSION_FIELD = { [MSG.STATE] = 10, [MSG.QUERY] = 1, [MSG.LISTEN] = 3 }

local function split(text)
    local fields = {}
    local position = 1
    while true do
        local found = text:find(SEP, position, true)
        if not found then
            fields[#fields + 1] = text:sub(position)
            break
        end
        fields[#fields + 1] = text:sub(position, found - 1)
        position = found + 1
    end
    return fields
end

local function write(kind, value)
    if kind == "bit" then
        if type(value) ~= "boolean" then
            return nil
        end
        return value and "1" or "0"
    elseif
        kind == "version"
        or kind == "name"
        or kind == "title"
        or kind == "artist"
        or kind == "stationName"
        or kind == "reason"
        or kind == "outcome"
        or kind == "slot"
        or kind == "crew"
        or kind == "upnext"
        or kind == "starts"
        or kind == "video"
    then
        if type(value) ~= "string" then
            return nil
        end
        return value
    end
    if kind == "start" and value == 0 then
        return "" -- a song's start says nothing (see kinds.start)
    end
    if not Util.IsCount(value) then
        return nil
    end
    -- "%d" overflows above 2^31 on some builds of Lua 5.1; "%.0f" is exact
    -- for every whole number a message can carry.
    return string.format("%.0f", value)
end

-- A programme has to make sense as a whole, not only field by field.
local function programmeIsSane(message)
    if message.station < 1 then
        return false
    end
    if message.track == 0 then
        return message.startAt == 0
            and message.duration == 0
            and message.next == 0
            and message.offset == 0
            and message.nextOffset == 0
    end
    if message.startAt < 1 or message.duration < 1 or message.offset >= message.duration then
        return false
    end
    if message.next == 0 then
        return message.nextStartAt == 0 and message.nextDuration == 0 and message.nextOffset == 0
    end
    -- The next song starts after the current one is over, or overlaps its
    -- end by at most the crossfade (and never before it has begun). Begun
    -- partway, it is still no longer than a song may be.
    return message.nextDuration >= 1
        and message.nextStartAt >= message.startAt + message.duration - message.crossfade
        and message.nextStartAt > message.startAt + message.offset
        and message.nextOffset + message.nextDuration <= Constants.MAX_DURATION
end

--- Builds the text of a message from a table of field values. Returns nil
--- when a value does not fit its field (a bug in the caller, never sent).
function Comm.Encode(messageType, values)
    local schema = SCHEMAS[messageType]
    if not schema then
        return nil
    end
    local parts = { tostring(Constants.PROTOCOL_VERSION), messageType }
    for _, field in ipairs(schema) do
        local name, kind = field[1], field[2]
        local value = values[name]
        if value == nil then
            value = field[3]
        end
        if value == nil then
            return nil
        end
        local text = write(kind, value)
        if text == nil or kinds[kind](text) == nil then
            return nil
        end
        parts[#parts + 1] = text
    end
    -- An empty field at the very end that a reader may do without (it has
    -- a value to fall back on) says nothing: left off, a message without it
    -- is byte for byte what it always was.
    for index = #schema, 1, -1 do
        if schema[index][3] == nil or parts[index + 2] ~= "" then
            break
        end
        parts[index + 2] = nil
    end
    local text = table.concat(parts, SEP)
    if #text > Constants.MAX_MESSAGE_BYTES then
        return nil
    end
    return text
end

--- Parses a received message. Returns a table of field values plus `type`,
--- or nil and the reason it was refused.
function Comm.Decode(text)
    if type(text) ~= "string" or text == "" then
        return nil, "malformed"
    end
    if #text > Constants.MAX_MESSAGE_BYTES then
        return nil, "oversized"
    end
    if text:find("%c") then
        return nil, "malformed"
    end
    local fields = split(text)
    if #fields < 2 or not Util.IsDigits(fields[1], 3) then
        return nil, "malformed"
    end
    local protocol = tonumber(fields[1])
    if protocol > Constants.PROTOCOL_VERSION then
        return nil, "newer_protocol"
    elseif protocol < Constants.PROTOCOL_VERSION then
        return nil, "older_protocol"
    end
    local messageType = fields[2]
    local schema = SCHEMAS[messageType]
    if not schema then
        return nil, "unknown_type"
    end
    local required = 0
    for _, field in ipairs(schema) do
        if field[3] == nil then
            required = required + 1
        end
    end
    if #fields < required + 2 then
        return nil, "bad_schema"
    end
    local message = { type = messageType }
    for index, field in ipairs(schema) do
        local raw = fields[index + 2]
        local value
        if raw == nil then
            value = field[3] -- a trailing field an older copy does not send
        else
            value = kinds[field[2]](raw)
        end
        if value == nil then
            return nil, "bad_value"
        end
        message[field[1]] = value
    end
    if messageType == MSG.STATE and not programmeIsSane(message) then
        return nil, "bad_value"
    end
    if messageType ~= MSG.STATE and message.station and message.station < 1 then
        return nil, "bad_value" -- no station has number 0
    end
    if messageType == MSG.TRACK and message.track <= Constants.REMOTE_BASE then
        return nil, "bad_value" -- only a SoundCloud track or a video needs naming
    end
    if message.video and message.video ~= "" and Util.YouTubeNumber(message.video) ~= message.track then
        return nil, "bad_value" -- a number stands for its own video and no other
    end
    if messageType == MSG.REQUEST and (message.track < 1 or message.duration < 1) then
        -- A song: a listener's request is for a SoundCloud track (the DJ
        -- checks that); a co-DJ may queue a built-in song as well.
        return nil, "bad_value"
    end
    if messageType == MSG.REQUEST and message.offset >= message.duration then
        return nil, "bad_value" -- a beginning that is not inside the song
    end
    return message
end

--- The sender's version in a message of protocol 1 (a copy of 0.3 or
--- older), or nil: STATE, QUERY and LISTEN carry it. Nothing else of such a
--- message is read.
function Comm.LegacyVersion(text)
    if type(text) ~= "string" or #text > Constants.MAX_MESSAGE_BYTES or text:find("%c") then
        return nil
    end
    local fields = split(text)
    if fields[1] ~= tostring(Constants.LEGACY_PROTOCOL) then
        return nil
    end
    local place = LEGACY_VERSION_FIELD[fields[2]]
    local raw = place and fields[place + 2]
    return raw and kinds.version(raw) or nil
end

-------------------------------------------------------------------------------
-- Lifecycle
-------------------------------------------------------------------------------

function Comm:Initialize()
    self.queue = {} -- { type, text, room } waiting to be sent, oldest first
    self.tokens = Constants.SEND_BURST
    self.lastRefill = nil
    self.retryDelay = nil
    self.prefixRegistered = false
    self.blockedSeen = false -- the game blocked addon messages at some point
    self.blockedAt = nil -- uptime the game was last seen blocking them
    self.state = "idle"
    self.lastFailure = nil
    self.counters = { sent = {}, received = {}, rejected = {}, dropped = 0 }
    self.flood = {} -- sender key -> { count, since }
    -- sender key -> { version, at }: copies heard speaking protocol 1, which
    -- cannot hear this version's stations
    self.oldCopies = {}
end

function Comm:Enable()
    self.prefixRegistered = Compat.RegisterAddonPrefix(PREFIX)
    if not self.prefixRegistered then
        self:SetState("unavailable")
    end
end

function Comm:SetState(state)
    if self.state ~= state then
        self.state = state
        Events:Publish("COMM_STATE_CHANGED", state)
    end
end

function Comm:GetState()
    return self.state
end

local function bump(map, key)
    map[key] = (map[key] or 0) + 1
end

-------------------------------------------------------------------------------
-- Sending
-------------------------------------------------------------------------------

local function refill(self)
    local now = Compat.Uptime()
    if self.lastRefill then
        local gained = (now - self.lastRefill) / Constants.SEND_REFILL
        self.tokens = math.min(Constants.SEND_BURST, self.tokens + gained)
    end
    self.lastRefill = now
end

local function retryLater(self)
    local delay = self.retryDelay and math.min(self.retryDelay * 2, Constants.SEND_RETRY_MAX)
        or Constants.SEND_RETRY_MIN
    self.retryDelay = delay
    ns:GetModule("Scheduler"):Debounce(RETRY_KEY, delay, function()
        self:Flush()
    end)
end

local function isRetryable(code)
    return code ~= nil
        and (
            code == Compat.GetSendResultCode("AddOnMessageLockdown")
            or code == Compat.GetSendResultCode("AddonMessageThrottle")
            or code == Compat.GetSendResultCode("ChannelThrottle")
        )
end

--- Takes every waiting message for `room` out of the queue.
local function dropRoom(self, room)
    for index = #self.queue, 1, -1 do
        if self.queue[index].room == room then
            table.remove(self.queue, index)
        end
    end
end

--- What the service is in when a room's messages cannot go out because the
--- player is not in that room.
local function missingState(room)
    return room == "party" and "nogroup" or "noguild"
end

--- Notes that the game is blocking addon messages right now.
local function noteBlocked(self)
    self.blockedSeen = true
    self.blockedAt = Compat.Uptime()
end

-- Sent before anything else that waits: a programme and the end of one.
-- Everything else goes in the order it was queued.
local FIRST = { [MSG.STATE] = true, [MSG.END] = true }

--- The place in the queue of the message to send next.
local function nextIndex(queue)
    for index, entry in ipairs(queue) do
        if FIRST[entry.type] then
            return index
        end
    end
    return 1
end

--- Sends as much of the queue as the rate limit allows.
function Comm:Flush()
    if #self.queue == 0 then
        return
    end
    if not self.prefixRegistered or not Compat.CanMessage() then
        self.queue = {}
        self:SetState("unavailable")
        return
    end
    local Roster = ns:GetModule("Roster")
    -- A message for a room the player is not in (any more) has nowhere to go.
    local missing
    for index = #self.queue, 1, -1 do
        local room = self.queue[index].room
        if not Roster:GetChannel(room) then
            missing = room
            table.remove(self.queue, index)
        end
    end
    if #self.queue == 0 then
        self:SetState(missingState(missing))
        return
    end
    if Compat.InChatLockdown() then
        noteBlocked(self)
        self:SetState("lockdown")
        retryLater(self)
        return
    end
    local Scheduler = ns:GetModule("Scheduler")
    refill(self)
    while #self.queue > 0 do
        if self.tokens < 1 then
            -- Out of allowance: come back when the next message is due. An
            -- appointment already made is kept, not pushed back.
            if not Scheduler:IsPending(FLUSH_KEY) then
                local wait = (1 - self.tokens) * Constants.SEND_REFILL
                Scheduler:Debounce(FLUSH_KEY, wait + 0.05, function()
                    self:Flush()
                end)
            end
            return
        end
        local index = nextIndex(self.queue)
        local entry = self.queue[index]
        local channel = Roster:GetChannel(entry.room)
        local ok, code = Compat.SendAddonMessage(PREFIX, entry.text, channel)
        if ok then
            table.remove(self.queue, index)
            self.tokens = self.tokens - 1
            -- The way is clear again: a retry that was waiting is not needed.
            self.retryDelay = nil
            Scheduler:CancelDebounce(RETRY_KEY)
            bump(self.counters.sent, entry.type)
            self:SetState("ok")
        elseif isRetryable(code) then
            self.lastFailure = Compat.GetSendResultName(code)
            if code == Compat.GetSendResultCode("AddOnMessageLockdown") then
                noteBlocked(self)
            end
            self:SetState(code == Compat.GetSendResultCode("AddOnMessageLockdown") and "lockdown" or "throttled")
            retryLater(self)
            return
        elseif
            code ~= nil
            and (code == Compat.GetSendResultCode("NotInGuild") or code == Compat.GetSendResultCode("NotInGroup"))
        then
            -- The game says the player is not in that room: nothing waiting
            -- for it can be sent. What waits for the other room still can.
            dropRoom(self, entry.room)
            self:SetState(missingState(entry.room))
        else
            -- Nothing a retry would fix: drop this one and carry on.
            table.remove(self.queue, index)
            self.lastFailure = Compat.GetSendResultName(code)
            self.counters.dropped = self.counters.dropped + 1
        end
    end
end

--- Makes room for one more message kept whole: at most KEEP_ALL_LIMIT wait,
--- and the oldest answer to a request goes first (a listener who does not
--- hear it simply asks again), then the oldest of the rest.
local function makeRoom(self)
    local kept, oldestAnswer, oldest = 0, nil, nil
    for index, entry in ipairs(self.queue) do
        if entry.keepAll then
            kept = kept + 1
            oldest = oldest or index
            if entry.type == MSG.DECISION then
                oldestAnswer = oldestAnswer or index
            end
        end
    end
    if kept >= Constants.KEEP_ALL_LIMIT then
        table.remove(self.queue, oldestAnswer or oldest)
        self.counters.dropped = self.counters.dropped + 1
    end
end

--- Queues a message for `room` ("guild" when not given). Only the newest
--- message of each type matters in a room (a newer programme replaces an
--- older one), so a waiting one is overwritten; with `keepAll` (answers to
--- several requests, each of which matters) it is not, up to a limit.
--- STATE and END go out before anything else that waits.
function Comm:Queue(messageType, text, room, keepAll)
    if not text then
        ns.Logger:Error("refused to send a malformed %s message", tostring(messageType))
        return false
    end
    room = room or "guild"
    if room == Constants.GLOBAL_ROOM then
        -- The global room has no chat channel: the companion app carries it
        -- (docs/GLOBAL.md), at once and outside the game's limit.
        local sent = ns:GetModule("Global"):Send(text)
        if sent then
            bump(self.counters.sent, messageType)
        end
        return sent
    end
    local replaced = false
    for _, entry in ipairs(keepAll and {} or self.queue) do
        if entry.type == messageType and entry.room == room and not entry.keepAll then
            entry.text = text
            replaced = true
            break
        end
    end
    if not replaced then
        if keepAll then
            makeRoom(self)
        end
        self.queue[#self.queue + 1] = { type = messageType, text = text, room = room, keepAll = keepAll or nil }
    end
    -- While a retry is already waiting (chat lockdown, throttling) the new
    -- message simply rides along with it; trying again on every call would
    -- only push the retry further out.
    if not ns:GetModule("Scheduler"):IsPending(RETRY_KEY) then
        self:Flush()
    end
    return true
end

--- The DJ's programme, for the room the set is played for. `snapshot` holds
--- the STATE fields.
function Comm:SendState(snapshot, room)
    return self:Queue(MSG.STATE, Comm.Encode(MSG.STATE, snapshot), room)
end

--- The station ended: `reason` is "off" (its DJ went off air, the default)
--- or "closed" (an officer closed it).
function Comm:SendEnd(station, rev, room, reason)
    room = room or "guild"
    -- A programme still waiting to go out is void once the station has ended.
    for index = #self.queue, 1, -1 do
        local entry = self.queue[index]
        if entry.type == MSG.STATE and entry.room == room then
            table.remove(self.queue, index)
        end
    end
    local values = { station = station, rev = rev, reason = reason or "off" }
    return self:Queue(MSG.END, Comm.Encode(MSG.END, values), room)
end

--- "What is on?", asked of one room.
function Comm:SendQuery(room)
    return self:Queue(MSG.QUERY, Comm.Encode(MSG.QUERY, { version = Compat.GetAddOnVersion() }), room)
end

--- "What is on?" in protocol 1, for copies of 0.3 and older: they answer it
--- by telling their player that a newer version is about. Its own place in
--- the queue, so that it does not replace this protocol's QUERY.
function Comm:SendLegacyQuery(room)
    local text = table.concat({ tostring(Constants.LEGACY_PROTOCOL), MSG.QUERY, Compat.GetAddOnVersion() }, SEP)
    return self:Queue(MSG.QUERY .. Constants.LEGACY_PROTOCOL, text, room)
end

--- An officer ends somebody's guild station: `station` is its number,
--- `host` the key of the player whose station it is.
function Comm:SendClose(station, host)
    return self:Queue(MSG.CLOSE, Comm.Encode(MSG.CLOSE, { station = station, host = host }), "guild")
end

--- A listener asks the DJ of a station to play a SoundCloud track. `values`
--- holds the REQUEST fields; the text is cut to what a message may carry.
--- With `keepAll` (a co-DJ queueing several songs) none replaces another.
function Comm:SendRequest(values, room, keepAll)
    local fields = {}
    for key, value in pairs(values) do
        fields[key] = value
    end
    fields.title = Util.SanitizeText(values.title, Constants.TITLE_MAX_LENGTH)
    fields.artist = Util.SanitizeText(values.artist, Constants.ARTIST_MAX_LENGTH)
    if fields.title == "" then
        fields.title = ns.L.TRACK_UNNAMED
    end
    return self:Queue(MSG.REQUEST, Comm.Encode(MSG.REQUEST, fields), room, keepAll)
end

--- The DJ's answer to a request: `values` holds the DECISION fields.
function Comm:SendDecision(values, room)
    return self:Queue(MSG.DECISION, Comm.Encode(MSG.DECISION, values), room, true)
end

--- A listener's vote to skip the song `slot` of the station `station`.
function Comm:SendVote(station, slot, room)
    return self:Queue(MSG.VOTE, Comm.Encode(MSG.VOTE, { station = station, slot = slot }), room)
end

--- The co-DJs of the host's station, `keys` in takeover order.
function Comm:SendCrew(station, rev, keys, room, ahead)
    local values = { station = station, rev = rev, codjs = table.concat(keys, ","), ahead = ahead or 0 }
    return self:Queue(MSG.CREW, Comm.Encode(MSG.CREW, values), room)
end

--- The songs queued on the host's station: a list of { track, duration,
--- offset }, the last for a song that does not begin at its start.
function Comm:SendUpnext(station, rev, entries, room)
    local parts, offsets = {}, {}
    for index, entry in ipairs(entries) do
        parts[index] = string.format("%.0f:%.0f", entry.track, entry.duration)
        if (entry.offset or 0) > 0 then
            offsets[#offsets + 1] = string.format("%d:%.0f", index, entry.offset)
        end
    end
    local values = {
        station = station,
        rev = rev,
        tracks = table.concat(parts, ","),
        offsets = table.concat(offsets, ","),
    }
    return self:Queue(MSG.UPNEXT, Comm.Encode(MSG.UPNEXT, values), room)
end

--- The host's fight music: `mode` (0 off, 1 boss fights, 2 any combat) and
--- the songs, a list of { track, duration, offset } in playing order
--- (`offset`: where the song begins, for one that does not begin at its
--- start).
function Comm:SendFight(station, mode, entries, room)
    local parts, offsets = {}, {}
    for index, entry in ipairs(entries) do
        parts[index] = string.format("%.0f:%.0f", entry.track, entry.duration)
        if (entry.offset or 0) > 0 then
            offsets[#offsets + 1] = string.format("%d:%.0f", index, entry.offset)
        end
    end
    local values = {
        station = station,
        mode = mode,
        tracks = table.concat(parts, ","),
        offsets = table.concat(offsets, ","),
    }
    return self:Queue(MSG.FIGHT, Comm.Encode(MSG.FIGHT, values), room)
end

--- The open decks setting. It is the guild's, so it only ever goes there.
function Comm:SendPolicy(on, at, by)
    return self:Queue(MSG.POLICY, Comm.Encode(MSG.POLICY, { on = on, at = at, by = by }), "guild")
end

--- "I am listening to this station" (`on`), or "I have stopped", said in
--- the room the station is played for.
function Comm:SendListen(station, on, room)
    local values = { station = station, on = on, version = Compat.GetAddOnVersion() }
    return self:Queue(MSG.LISTEN, Comm.Encode(MSG.LISTEN, values), room)
end

--- What a SoundCloud track of the station is called, for the listeners'
--- windows. The text is cut to what a message may carry.
--- Says what a SoundCloud track or a YouTube video is called, and for a
--- video its id (`video`). With `keepAll` it does not take the place
--- of a TRACK that still waits to go out (the song on and the song after).
function Comm:SendTrack(station, track, title, artist, room, video, keepAll)
    local values = {
        station = station,
        track = track,
        title = Util.SanitizeText(title, Constants.TITLE_MAX_LENGTH),
        artist = Util.SanitizeText(artist, Constants.ARTIST_MAX_LENGTH),
        video = video or "",
    }
    if values.title == "" then
        return false
    end
    return self:Queue(MSG.TRACK, Comm.Encode(MSG.TRACK, values), room, keepAll)
end

--- Logout: one last message, straight out, because no timer will run again.
local function sendNow(self, text, room)
    if room == Constants.GLOBAL_ROOM then
        return text ~= nil and ns:GetModule("Global"):Send(text)
    end
    local channel = ns:GetModule("Roster"):GetChannel(room or "guild")
    if not text or not channel or not self.prefixRegistered or Compat.InChatLockdown() then
        return false
    end
    dropRoom(self, room or "guild")
    return (Compat.SendAddonMessage(PREFIX, text, channel))
end

function Comm:SendEndNow(station, rev, room, reason)
    return sendNow(self, Comm.Encode(MSG.END, { station = station, rev = rev, reason = reason or "off" }), room)
end

function Comm:SendListenNow(station, on, room)
    local values = { station = station, on = on, version = Compat.GetAddOnVersion() }
    return sendNow(self, Comm.Encode(MSG.LISTEN, values), room)
end

--- Takes a waiting message of `messageType` for `room` out of the queue
--- (the player's programme, once they are off air).
function Comm:Withdraw(messageType, room)
    for index = #self.queue, 1, -1 do
        local entry = self.queue[index]
        if entry.type == messageType and entry.room == room then
            table.remove(self.queue, index)
        end
    end
end

--- True when a message could not go out right now.
function Comm:IsBlocked()
    if not self.prefixRegistered or not Compat.CanMessage() then
        return true
    end
    if Compat.InChatLockdown() then
        noteBlocked(self)
        return true
    end
    return false
end

--- The last moment (uptime) this copy could neither send nor read addon
--- messages: now while it cannot, otherwise nil when it never was blocked.
--- What it missed meanwhile, it does not know.
function Comm:LastBlockedAt()
    if self:IsBlocked() then
        return Compat.Uptime()
    end
    return self.blockedAt
end

--- True once after the game has blocked addon messages (seen when sending,
--- when receiving, or when asked), which means programme changes may have
--- been missed. Asking clears it.
function Comm:WasBlocked()
    local seen = self.blockedSeen
    self.blockedSeen = false
    return seen
end

-------------------------------------------------------------------------------
-- Receiving
-------------------------------------------------------------------------------

local function flooding(self, senderKey)
    local now = Compat.Uptime()
    local record = self.flood[senderKey]
    if not record or now - record.since > Constants.FLOOD_WINDOW then
        self.flood[senderKey] = { count = 1, since = now }
        return false
    end
    record.count = record.count + 1
    return record.count > Constants.FLOOD_LIMIT
end

--- Handles CHAT_MSG_ADDON. The arguments come straight from the client and
--- may be secret; they are read through the compatibility layer first.
function Comm:OnAddonMessage(prefix, text, channel, sender)
    prefix = Compat.ReadString(prefix)
    if prefix ~= PREFIX then
        return
    end
    local rejected = self.counters.rejected
    text, channel, sender = Compat.ReadString(text), Compat.ReadString(channel), Compat.ReadString(sender)
    if not text or not channel or not sender then
        -- A payload we may not read: we are in chat lockdown.
        noteBlocked(self)
        bump(rejected, "restricted")
        return
    end
    local Roster = ns:GetModule("Roster")
    -- The channel says which room the message is for: the game only delivers
    -- guild chat to the guild and party or raid chat to the group.
    local room = Roster:RoomOfChannel(channel)
    if not room then
        bump(rejected, "wrong_channel")
        return
    end
    if room == "party" and Roster:IsReady() and not Roster:InGroup() then
        -- The game may deliver a group's first message before it has told
        -- us about the group: look for ourselves.
        Roster:RefreshGroup()
    end
    if not Roster:IsReady() or not Roster:HasRoom(room) then
        bump(rejected, room == "party" and "no_group" or "no_guild")
        return
    end
    local senderKey = Roster:KeyFor(sender)
    if not senderKey then
        bump(rejected, "malformed")
        return
    end
    if Roster:IsSelf(senderKey) then
        return -- the game echoes our own messages back to us
    end
    if flooding(self, senderKey) then
        bump(rejected, "flood")
        return
    end
    local message, reason = Comm.Decode(text)
    if not message then
        bump(rejected, reason)
        if reason == "older_protocol" then
            -- A copy of 0.3 or older: it cannot hear this version's
            -- stations. Note who and which version, for /glp status.
            local version = Comm.LegacyVersion(text)
            if version then
                self.oldCopies[senderKey] = { version = version, at = Compat.Uptime() }
            end
        end
        return
    end
    if (message.type == MSG.POLICY or message.type == MSG.CLOSE) and room ~= "guild" then
        -- The open decks setting belongs to a guild and travels only there;
        -- so does closing a station, which only a guild's officers may do.
        bump(rejected, "wrong_channel")
        return
    end
    bump(self.counters.received, message.type)
    self:Dispatch(senderKey, message, room)
end

-- What the global room carries to this copy: the messages of the station
-- it follows. Requests, votes, co-DJs and the guild's own messages do not
-- exist there (docs/GLOBAL.md).
local GLOBAL_TYPES = {
    [MSG.STATE] = true,
    [MSG.END] = true,
    [MSG.TRACK] = true,
    [MSG.UPNEXT] = true,
    [MSG.FIGHT] = true,
}

--- A message of the global station this copy follows, which the companion
--- app passed on (Modules/Global.lua). `senderKey` is its DJ's global key
--- ("@sc123456"): the website vouched for who that is.
function Comm:OnGlobalMessage(senderKey, text)
    local rejected = self.counters.rejected
    if type(text) ~= "string" or text:find("%c") then
        bump(rejected, "malformed")
        return
    end
    if flooding(self, senderKey) then
        bump(rejected, "flood")
        return
    end
    local message, reason = Comm.Decode(text)
    if not message then
        bump(rejected, reason)
        return
    end
    if not GLOBAL_TYPES[message.type] then
        bump(rejected, "wrong_channel")
        return
    end
    bump(self.counters.received, message.type)
    self:Dispatch(senderKey, message, Constants.GLOBAL_ROOM)
end

--- Hands a message that passed every check to the module it is for.
function Comm:Dispatch(senderKey, message, room)
    if message.type == MSG.STATE then
        ns:GetModule("Updates"):Note(message.version)
        ns:GetModule("Station"):OnState(senderKey, message, room)
    elseif message.type == MSG.END then
        ns:GetModule("Station"):OnEnd(senderKey, message, room)
    elseif message.type == MSG.QUERY then
        ns:GetModule("Updates"):Note(message.version)
        -- Every station of the room answers; each at its own random moment.
        ns:GetModule("Booth"):Reassert(room, true)
        if room == "guild" then
            ns:GetModule("Policy"):OnQuery()
        end
        ns:GetModule("Audience"):OnQuery(room)
    elseif message.type == MSG.POLICY then
        ns:GetModule("Policy"):OnPolicy(senderKey, message)
    elseif message.type == MSG.LISTEN then
        ns:GetModule("Updates"):Note(message.version)
        ns:GetModule("Audience"):OnListen(senderKey, message, room)
    elseif message.type == MSG.TRACK then
        ns:GetModule("Station"):OnTrackInfo(senderKey, message, room)
    elseif message.type == MSG.CLOSE then
        ns:GetModule("Station"):OnClose(senderKey, message)
    elseif message.type == MSG.REQUEST then
        ns:GetModule("Requests"):OnRequest(senderKey, message, room)
    elseif message.type == MSG.DECISION then
        ns:GetModule("Requests"):OnDecision(senderKey, message, room)
    elseif message.type == MSG.VOTE then
        ns:GetModule("Booth"):OnVote(senderKey, message, room)
    elseif message.type == MSG.CREW then
        ns:GetModule("Crew"):OnCrew(senderKey, message, room)
    elseif message.type == MSG.UPNEXT then
        ns:GetModule("Crew"):OnUpnext(senderKey, message, room)
    elseif message.type == MSG.FIGHT then
        ns:GetModule("Fight"):OnFight(senderKey, message, room)
    end
end

--- The copies heard speaking protocol 1 (0.3 and older), which cannot hear
--- this version's stations: a list of { key, name, version }, by name.
function Comm:GetOldCopies()
    local Roster = ns:GetModule("Roster")
    local list = {}
    for key, entry in pairs(self.oldCopies) do
        list[#list + 1] = { key = key, name = Roster:Display(key), version = entry.version }
    end
    table.sort(list, function(a, b)
        return a.key < b.key
    end)
    return list
end
