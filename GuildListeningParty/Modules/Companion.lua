-- Guild Listening Party: the companion app, as the addon sees it.
--
-- SoundCloud tracks are not shipped with the addon and the game cannot play
-- a stream. A small program on the player's computer does: the companion
-- app. This module tells it what this player should be hearing, asks it
-- what a pasted link is, and keeps what it reports.
--
-- What it tells the app is never a command. It is the whole of what should
-- sound right now: the SoundCloud track whose turn it is, the one to come,
-- and how loud. The app works out the rest from the realm clock, which it
-- learns from the time stamps sent here. A lost or repeated message
-- therefore does no harm.
--
-- Services/Link.lua carries the messages; docs/BRIDGE.md, section 7, lists
-- them. Nothing about the character, the guild or the game is sent: only
-- song numbers, times, the volume, and the text of a link the player pasted.
--
-- It also carries the global room (docs/GLOBAL.md): station messages of the
-- player's own global station go to the app, and those of the global
-- station they follow come from it (Modules/Global.lua).

local _, ns = ...

local Compat = ns.Compat
local Constants = ns.Constants
local Events = ns.Events
local Util = ns.Util

local LINK = Constants.LINK
local MSG = Constants.LINK_MSG

local Companion = ns:NewModule("Companion")

local TICK_KEY = "companion.tick"
local TICK_INTERVAL = 5
local HELLO_KEY, STATE_KEY, PING_KEY = "hello", "state", "ping"
-- After the app says hello, the realm time is told a few times in a row so
-- that it has a good reading of the clock before the first song.
local FIRST_PINGS = 3
local FIRST_PING_GAP = 0.5

local char, byte = string.char, string.byte

local function link()
    return ns:GetModule("Link")
end

function Companion:Initialize()
    self.helloAt = nil -- when this app session said hello
    self.appVersion = nil
    self.mismatch = false -- the app speaks another version of the contract
    self.signedIn = false
    self.signInAvailable = false -- the app has a client ID and a sign-in server
    self.carriesGlobal = false -- the app can carry the global room
    self.playsYouTube = false -- the app plays YouTube videos (docs/YOUTUBE.md)
    self.videosTold = {} -- song number -> true: the app was told its video, this app session
    self.username = nil
    -- What the app last said about its player.
    self.player = { state = 0, track = 0, reason = 0, clock = false }
    self.requests = {} -- request number -> { callback, kind, items, title }
    self.lastRequest = 0
    self.lastState = nil -- the STATE last handed to the link
    self.lastPingAt = nil
    self.wasReady = false
    local Link = link()
    Link.onMessage = function(text)
        self:OnMessage(text)
    end
    Link.onSession = function()
        self:OnSession()
    end
end

function Companion:Enable()
    self.enabledAt = Compat.Uptime()
    if not link():IsAvailable() then
        return
    end
    ns:GetModule("Scheduler"):StartTicker(TICK_KEY, TICK_INTERVAL, function()
        self:Tick()
    end)
end

--- True while the app is running, has said hello and speaks our version.
function Companion:IsReady()
    return self.helloAt ~= nil and not self.mismatch and link():IsPeerAlive()
end

--- Tells everybody when the app came or went.
local function noteReadiness(self)
    local ready = self:IsReady()
    if ready ~= self.wasReady then
        self.wasReady = ready
        Events:Publish("COMPANION_CHANGED", true)
    end
end

-------------------------------------------------------------------------------
-- Sending
-------------------------------------------------------------------------------

local function versionBytes()
    local parsed = Util.ParseVersion(Compat.GetAddOnVersion())
    if not parsed then
        return char(0, 0, 0)
    end
    return char(math.min(255, parsed[1]), math.min(255, parsed[2]), math.min(255, parsed[3]))
end

local function clockFlag()
    return ns:GetModule("Clock"):IsCalibrated() and 1 or 0
end

--- A session began (ours, or a new app): say hello before anything else.
function Companion:OnSession()
    local Link = link()
    self.helloAt = nil
    self.lastState = nil
    self.videosTold = {} -- a new app session knows no video
    self.player = { state = 0, track = 0, reason = 0, clock = false }
    Link:Send(function()
        return char(MSG.HELLO, LINK.PROTOCOL) .. versionBytes() .. char(Link:SlotsLeft(), clockFlag())
    end, HELLO_KEY, true)
    noteReadiness(self)
end

--- Tells the app the realm time. The stamp is taken when the message goes
--- into the frame, not now: the app measures from the moment it sees it.
function Companion:Ping()
    self.lastPingAt = Compat.Uptime()
    link():Send(function()
        local now = ns:GetModule("Clock"):Now()
        return char(MSG.PING, clockFlag()) .. link().Pack(math.floor(now * 1000 + 0.5), 6)
    end, PING_KEY)
end

local function slotBytes(slot)
    local Library, Link = ns:GetModule("Library"), link()
    return Link.Pack(Library.SoundCloudId(slot.track), 6)
        .. Link.Pack(slot.startAt * 1000, 6)
        .. Link.Pack(slot.duration, 3)
        .. Link.Pack(slot.offset or 0, 3)
end

--- The app can only play a YouTube video it was told the id of: says so
--- (VIDEO) once per app session, before the song number is named to it.
--- Returns whether the app knows the video now; false for a video this copy
--- was not told the id of itself (a listener whose DJ has not said it yet).
local function tellVideo(self, id)
    local Library = ns:GetModule("Library")
    if not Library.IsYouTubeId(id) then
        return true
    end
    local video = Library:VideoOf(id)
    if not video then
        return false
    end
    if not self.videosTold[id] then
        self.videosTold[id] = true
        local Link = link()
        Link:Send(char(MSG.VIDEO) .. Link.Pack(Library.SoundCloudId(id), 6) .. char(#video) .. video, "video:" .. id)
    end
    return true
end

--- A SoundCloud track is on, and this player has no app to hear it: says
--- once per session where to get it.
local function hintMissingApp(self)
    if self.hinted or self:IsReady() then
        return
    end
    local active, upcoming = ns:GetModule("Station"):GetRemoteProgramme()
    if active or upcoming then
        self.hinted = true
        ns.Logger:Print(ns.L.MSG_APP_NEEDED)
    end
end

--- Tells the app what this player should be hearing, when that has changed.
function Companion:Sync(force)
    hintMissingApp(self)
    if not self.helloAt or self.mismatch then
        return
    end
    local active, upcoming = ns:GetModule("Station"):GetRemoteProgramme()
    local sinceLogin = self.enabledAt and Compat.Uptime() - self.enabledAt
    if
        not active
        and not upcoming
        and self.lastState == nil
        and sinceLogin
        and sinceLogin < Constants.SILENCE_GRACE
    then
        -- Just logged in or reloaded: the app may be playing the set this
        -- player was hearing a moment ago, which the station has not heard
        -- about again yet. Silence is only said once there was time to.
        ns:GetModule("Scheduler"):Debounce("companion.silence", Constants.SILENCE_GRACE - sinceLogin, function()
            self:Sync()
        end)
        return
    end
    -- A YouTube video the app cannot be told the id of yet is left out: it
    -- comes into the STATE when its DJ has said it (the TRACK message).
    if active and not tellVideo(self, active.track) then
        active = nil
    end
    if upcoming and not tellVideo(self, upcoming.track) then
        upcoming = nil
    end
    local settings = ns.Settings
    local flags = (active and 1 or 0) + (upcoming and 2 or 0) + (settings:Get("muted") and 4 or 0)
    local state = char(MSG.STATE, flags, settings:Get("volume"))
        .. (active and slotBytes(active) or "")
        .. (upcoming and slotBytes(upcoming) or "")
    if state == self.lastState and not force then
        return
    end
    self.lastState = state
    link():Send(state, STATE_KEY)
end

--- Whether a SoundCloud track is on the programme right now, or about to be.
local function hasProgramme()
    local active, upcoming = ns:GetModule("Station"):GetRemoteProgramme()
    return active ~= nil or upcoming ~= nil
end

function Companion:Tick()
    noteReadiness(self)
    if not self:IsReady() then
        return
    end
    local every = hasProgramme() and Constants.PING_PLAYING or Constants.PING_IDLE
    if not self.lastPingAt or Compat.Uptime() - self.lastPingAt >= every then
        self:Ping()
    end
end

function Companion:OnSettingChanged(key)
    if key == "volume" or key == "muted" then
        self:Sync()
    end
end

-------------------------------------------------------------------------------
-- Asking the app
-------------------------------------------------------------------------------

local function newRequest(self, kind, callback)
    local number = self.lastRequest % 255 + 1
    self.lastRequest = number
    local request = { kind = kind, callback = callback, items = {}, heardAt = Compat.Uptime() }
    self.requests[number] = request
    -- Given up when the app has said nothing about it for RESOLVE_TIMEOUT:
    -- a long list comes in parts, and each part is a sign of life.
    local function check()
        if self.requests[number] ~= request then
            return
        end
        local left = request.heardAt + Constants.RESOLVE_TIMEOUT - Compat.Uptime()
        if left > 0.05 then
            ns:GetModule("Scheduler"):After(left, check)
        else
            self.requests[number] = nil
            callback(false, "timeout")
        end
    end
    ns:GetModule("Scheduler"):After(Constants.RESOLVE_TIMEOUT, check)
    link():Wake()
    return number
end

local function finish(self, number, ok, result)
    local request = self.requests[number]
    if not request then
        return
    end
    self.requests[number] = nil
    local fine, err = pcall(request.callback, ok, result)
    if not fine then
        ns.Logger:Error("an answer from the companion app failed: %s", tostring(err))
    end
end

--- Whether `text` names YouTube: a link the app can only read when it
--- plays videos.
local function namesYouTube(text)
    local lower = text:lower()
    return lower:find("youtube.com", 1, true) ~= nil or lower:find("youtu.be", 1, true) ~= nil
end

--- Asks the app what a pasted SoundCloud link is. `callback(true, result)`
--- gets { kind = "track", scId, duration, title, artist } or { kind =
--- "playlist", title, tracks = { the same per track, plus access } } or,
--- for a link to somebody's profile, the same with kind = "likes" and their
--- name as the title;
--- `callback(false, why)` otherwise, with why one of: "nocompanion",
--- "notlink", "toolong", "timeout", "notfound", "unsupported", "failed".
--- A link to one track or video with a time in it ("?t=754", "#t=12:34")
--- gives the track an `offset`: the second it should begin at. This copy
--- reads that from the text itself; the app is asked what the link is, as
--- for any other.
function Companion:Resolve(text, callback, progress)
    text = Util.Trim(type(text) == "string" and text or "")
    local youtube = namesYouTube(text)
    if text == "" or text:find("%c") or not (youtube or text:lower():find("soundcloud.com", 1, true)) then
        callback(false, "notlink")
        return false
    end
    if #text > Constants.URL_MAX_BYTES then
        callback(false, "toolong")
        return false
    end
    if not self:IsReady() then
        callback(false, "nocompanion")
        return false
    end
    if youtube and not self.playsYouTube then
        callback(false, "noyoutube") -- an app from before it played videos
        return false
    end
    local offset = Util.LinkStart(text)
    local answer = callback
    if offset then
        answer = function(ok, result)
            -- Only inside the song: a time past its end says nothing.
            if ok and type(result) == "table" and result.kind == "track" and offset < result.duration then
                result.offset = offset
            end
            callback(ok, result)
        end
    end
    local number = newRequest(self, "resolve", answer)
    -- `progress(count)`, if given, hears how many of a list have come so far.
    self.requests[number].progress = progress
    link():Send(char(MSG.RESOLVE, number) .. text)
    return true
end

--- Asks for one of the signed-in player's SoundCloud lists: `kind` is
--- "playlists", "likes", "uploads", "following" or "playlist" (then
--- `playlist` is its number). `callback(true, { items })` or
--- `callback(false, why)`, with why "nocompanion", "signedout", "timeout" or
--- "failed".
local LIST_KINDS = { playlists = 1, likes = 2, uploads = 3, playlist = 4, following = 5 }

function Companion:RequestList(kind, playlist, callback)
    local code = LIST_KINDS[kind]
    if not code then
        callback(false, "failed")
        return false
    end
    if not self:IsReady() then
        callback(false, "nocompanion")
        return false
    end
    local number = newRequest(self, "list", callback)
    link():Send(char(MSG.LIST, number, code) .. link().Pack(code == 4 and playlist or 0, 6))
    return true
end

--- Searches SoundCloud for tracks. Answers as RequestList does.
function Companion:Search(query, callback)
    query = Util.Trim(type(query) == "string" and query or ""):gsub("%c", "")
    if query == "" then
        callback(false, "failed")
        return false
    end
    if not self:IsReady() then
        callback(false, "nocompanion")
        return false
    end
    local number = newRequest(self, "list", callback)
    link():Send(char(MSG.SEARCH, number) .. query:sub(1, 80))
    return true
end

--- Has the app open SoundCloud's sign-in page in the player's browser.
--- Returns true when asked, or false and why not: "nocompanion" or
--- "unavailable" (sign-in is not set up in this copy of the app).
function Companion:SignIn()
    if not self:IsReady() then
        return false, "nocompanion"
    end
    if not self.signInAvailable then
        return false, "unavailable"
    end
    return link():Send(char(MSG.SIGNIN), "account")
end

function Companion:SignOut()
    return self:IsReady() and link():Send(char(MSG.SIGNOUT), "account")
end

-------------------------------------------------------------------------------
-- The global room (docs/GLOBAL.md)
-------------------------------------------------------------------------------

--- Whether the app is there and carries the global room.
function Companion:CarriesGlobal()
    return self:IsReady() and self.carriesGlobal
end

-- A waiting message of these types is replaced by a newer one: only the
-- newest programme, queue, fight music and "listening" matter.
local GLOBAL_KEYS = { S = "gS", U = "gU", F = "gF", L = "gL", Q = "gQ" }

--- Hands the app one station-protocol message for the global room.
function Companion:SendGlobal(text)
    if not self:CarriesGlobal() or type(text) ~= "string" or #text < 1 or #text > Constants.MAX_MESSAGE_BYTES then
        return false
    end
    return link():Send(char(MSG.GSEND) .. text, GLOBAL_KEYS[text:sub(3, 3)])
end

--- Tells the app which global station to follow (0: none).
function Companion:Follow(id)
    if not self:CarriesGlobal() then
        return false
    end
    return link():Send(char(MSG.GFOLLOW) .. link().Pack(id or 0, 4), "gfollow")
end

--- Asks for the list of global stations: `callback(true, { items })`, each
--- item { station, listeners, track, startAt, duration, sender, dj, name,
--- title, artist }; or `callback(false, why)`, why "nocompanion",
--- "timeout" or "failed".
function Companion:RequestGlobalList(callback)
    if not self:CarriesGlobal() then
        callback(false, "nocompanion")
        return false
    end
    local number = newRequest(self, "glist", callback)
    link():Send(char(MSG.GLIST, number))
    return true
end

--- Reports a global station; `reason` is a key of Constants.REPORT_REASONS.
function Companion:Report(id, reason)
    local code = Constants.REPORT_REASONS[reason]
    if not self:CarriesGlobal() or not code then
        return false
    end
    return link():Send(char(MSG.GREPORT) .. link().Pack(id, 4) .. char(code))
end

--- Has the app show a track's SoundCloud page, or a video's YouTube page,
--- in the player's browser.
function Companion:Open(id)
    local Library = ns:GetModule("Library")
    if not self:IsReady() or not Library.IsRemoteId(id) then
        return false
    end
    if not tellVideo(self, id) then
        return false -- a video this copy does not know the id of
    end
    return link():Send(char(MSG.OPEN) .. link().Pack(Library.SoundCloudId(id), 6), "open")
end

-------------------------------------------------------------------------------
-- What the app says
-------------------------------------------------------------------------------

--- A length byte and that many bytes, from `position`. Returns the text and
--- the position after it, or nil when the message is cut short.
local function readText(message, position)
    local length = byte(message, position)
    if not length or #message < position + length then
        return nil
    end
    return message:sub(position + 1, position + length), position + length + 1
end

local RESOLVE_FAILURES = { [2] = "notfound", [3] = "notlink", [4] = "failed", [5] = "unsupported", [8] = "unplayable" }
local ITEM_FAILURES = { [1] = "signedout", [2] = "failed" }

local function wholeNumber(text, digits, max)
    local value = Util.IsDigits(text, digits) and tonumber(text) or nil
    if not value or value > max then
        return nil
    end
    return value
end

--- A G line: one global station of the list (docs/GLOBAL.md, section 2).
local function readStation(fields)
    local station = wholeNumber(fields[2], 10, 4294967295)
    local sender = fields[7]
    if not station or station < 1 or not sender:find("^sc%d+$") or #sender > 24 then
        return nil
    end
    return {
        kind = "station",
        station = station,
        listeners = wholeNumber(fields[3], 4, Constants.MAX_LISTENERS) or 0,
        track = wholeNumber(fields[4], 13, 9999999999999) or 0,
        startAt = wholeNumber(fields[5], 10, 4294967295) or 0,
        duration = wholeNumber(fields[6], 6, Constants.MAX_DURATION) or 0,
        sender = sender,
        dj = Util.SanitizeText(fields[8], Constants.GLOBAL_DJ_MAX_LENGTH),
        name = Util.CleanName(fields[9], Constants.STATION_NAME_LENGTH, Constants.STATION_NAME_BYTES),
        title = Util.SanitizeText(fields[10], Constants.TITLE_MAX_LENGTH),
        artist = Util.SanitizeText(fields[11], Constants.ARTIST_MAX_LENGTH),
    }
end

--- One line of an ITEMS list, as a table, or nil for a line that is not one.
local function readItem(line)
    local fields = {}
    for field in (line .. "\t"):gmatch("(.-)\t") do
        fields[#fields + 1] = field
    end
    if fields[1] == "G" then
        return #fields >= 11 and readStation(fields) or nil
    end
    if fields[1] == "Y" then
        -- A video of a YouTube playlist: its id, from which its number
        -- follows (docs/YOUTUBE.md). One that cannot be played has no
        -- length worth the name.
        local number = #fields >= 5 and Util.YouTubeNumber(fields[2])
        local duration = Util.IsDigits(fields[3], 5) and tonumber(fields[3]) or nil
        if not number or not duration or duration < 1 or duration > Constants.MAX_DURATION then
            return nil
        end
        return {
            kind = "track",
            scId = number - Constants.REMOTE_BASE,
            video = fields[2],
            duration = duration,
            access = fields[4] == "0" and "playable" or "blocked",
            title = Util.SanitizeText(fields[5], Constants.TITLE_MAX_LENGTH),
            artist = Util.SanitizeText(fields[6], Constants.ARTIST_MAX_LENGTH),
        }
    end
    local id = Util.IsDigits(fields[2], 12) and tonumber(fields[2]) or nil
    if not id or id < 1 or id > Constants.MAX_REMOTE_ID then
        return nil
    end
    if fields[1] == "T" and #fields >= 5 then
        local duration = Util.IsDigits(fields[3], 5) and tonumber(fields[3]) or nil
        if not duration or duration < 1 or duration > Constants.MAX_DURATION then
            return nil
        end
        return {
            kind = "track",
            scId = id,
            duration = duration,
            access = fields[4] == "1" and "preview" or fields[4] == "2" and "blocked" or "playable",
            title = Util.SanitizeText(fields[5], Constants.TITLE_MAX_LENGTH),
            artist = Util.SanitizeText(fields[6], Constants.ARTIST_MAX_LENGTH),
        }
    elseif fields[1] == "P" and #fields >= 4 then
        return {
            kind = "playlist",
            scId = id,
            count = Util.IsDigits(fields[3], 5) and tonumber(fields[3]) or 0,
            title = Util.SanitizeText(fields[4], Constants.TITLE_MAX_LENGTH),
        }
    end
    return nil
end

-- From 0.3.0 on, the app and the addon share one version number, and the
-- app installs the addon it carries into the game folder. So an app newer
-- than this copy means a newer addon is waiting on disk (the game only
-- loads it after a restart), and an app older than 0.3.0 is one that cannot
-- update itself.
local SELF_UPDATING_APP = "0.3.0"

--- Says once per session what the app's version means for this player.
local function noteAppVersion(self)
    if self.versionNoted or not self.appVersion then
        return
    end
    self.versionNoted = true
    local old = Util.CompareVersions(self.appVersion, SELF_UPDATING_APP)
    local ahead = Util.CompareVersions(self.appVersion, ns.VERSION)
    if old and old < 0 then
        ns.Logger:Print(ns.L.MSG_APP_OLD, self.appVersion)
    elseif ahead and ahead > 0 then
        ns.Logger:Print(ns.L.MSG_ADDON_WAITING, self.appVersion, ns.VERSION)
    end
end

local handlers = {}

handlers[MSG.APP_HELLO] = function(self, message)
    local protocol = byte(message, 2)
    if not protocol or #message < 6 then
        return
    end
    self.mismatch = protocol ~= LINK.PROTOCOL
    self.appVersion = string.format("%d.%d.%d", byte(message, 3, 5))
    self.signedIn = byte(message, 6) % 2 == 1
    self.signInAvailable = byte(message, 6) % 4 >= 2
    self.carriesGlobal = byte(message, 6) % 8 >= 4
    self.playsYouTube = byte(message, 6) % 16 >= 8
    self.videosTold = {} -- this app session has been told no video yet
    self.helloAt = Compat.Uptime()
    noteReadiness(self)
    noteAppVersion(self)
    if self.mismatch then
        Events:Publish("COMPANION_CHANGED", false)
        return
    end
    self:Ping()
    local Scheduler = ns:GetModule("Scheduler")
    for index = 1, FIRST_PINGS - 1 do
        Scheduler:After(index * FIRST_PING_GAP, function()
            if self:IsReady() then
                self:Ping()
            end
        end)
    end
    self:Sync(true)
    Events:Publish("COMPANION_CHANGED", false)
end

handlers[MSG.APP_STATUS] = function(self, message)
    local link_ = link()
    local state, track, reason, flags =
        byte(message, 2), link_.Unpack(message, 3, 6), byte(message, 9), byte(message, 10)
    if not state or not track or not reason or not flags then
        return
    end
    self.player = { state = state, track = track, reason = reason, clock = flags % 4 >= 2 }
    self.signedIn = flags % 2 == 1
    Events:Publish("COMPANION_CHANGED", false)
end

handlers[MSG.APP_RESOLVED] = function(self, message)
    local link_ = link()
    local number, status = byte(message, 2), byte(message, 3)
    local request = number and self.requests[number]
    if not request or request.kind ~= "resolve" or not status then
        return
    end
    if status ~= 0 and status ~= 1 and status ~= 6 and status ~= 7 and status ~= 9 then
        finish(self, number, false, RESOLVE_FAILURES[status] or "failed")
        return
    end
    request.heardAt = Compat.Uptime()
    local scId, duration = link_.Unpack(message, 4, 6), link_.Unpack(message, 10, 3)
    if not scId or not duration then
        finish(self, number, false, "failed")
        return
    end
    local title, position = readText(message, 13)
    local artist = position and readText(message, position)
    title = Util.SanitizeText(title, Constants.TITLE_MAX_LENGTH)
    artist = Util.SanitizeText(artist, Constants.ARTIST_MAX_LENGTH)
    if status == 7 then
        -- A YouTube video: its id follows the names, and the number has to
        -- be that id's (docs/YOUTUBE.md). `artist` is its channel.
        local after = position and select(2, readText(message, position))
        local video = after and readText(message, after)
        local Library = ns:GetModule("Library")
        local valid = Library.IsVideoOf(video, Library.RemoteId(scId)) and duration >= 1
        if not valid or duration > Constants.MAX_DURATION then
            finish(self, number, false, valid and "unsupported" or "failed")
            return
        end
        finish(self, number, true, {
            kind = "track",
            scId = scId,
            duration = duration,
            title = title,
            artist = artist,
            video = video,
        })
    elseif status == 0 then
        local valid = scId >= 1 and scId <= Constants.MAX_REMOTE_ID and duration >= 1
        if not valid or duration > Constants.MAX_DURATION then
            finish(self, number, false, "unsupported")
            return
        end
        finish(self, number, true, { kind = "track", scId = scId, duration = duration, title = title, artist = artist })
    elseif status == 9 then
        -- A YouTube playlist: its videos follow in ITEMS messages (Y lines).
        -- Its own id follows the names, and is what a saved copy of it is
        -- known by, so that saving it again brings that one up to date.
        local after = position and select(2, readText(message, position))
        local list = after and readText(message, after)
        if type(list) ~= "string" or #list < 2 or #list > 64 or list:find("[^A-Za-z0-9_%-]") then
            finish(self, number, false, "failed")
            return
        end
        request.title = title
        request.likes = false
        request.source = "youtube:" .. list
    else
        -- A playlist (1), or a person's likes (6, `title` is their name):
        -- the tracks follow in ITEMS messages with this number. From 0.4.4
        -- the track field holds the playlist's or the person's own number
        -- on SoundCloud (0 when the app does not know it).
        request.title = title
        request.likes = status == 6
        request.listId = (scId >= 1 and scId <= Constants.MAX_REMOTE_ID) and scId or nil
    end
end

handlers[MSG.APP_ITEMS] = function(self, message)
    local number, status = byte(message, 2), byte(message, 3)
    local request = number and self.requests[number]
    if not request or not status then
        return
    end
    if status ~= 0 and status ~= 3 then
        finish(self, number, false, ITEM_FAILURES[status] or "failed")
        return
    end
    request.heardAt = Compat.Uptime() -- the app is still at it
    for line in message:sub(4):gmatch("[^\n]+") do
        local item = readItem(line)
        -- A list of stations holds stations, and a list of songs songs.
        local fits = item and (item.kind == "station") == (request.kind == "glist")
        if fits and #request.items < Constants.CRATE_LIMIT then
            request.items[#request.items + 1] = item
        end
    end
    if status == 3 then
        -- More of the list follows: whoever asked hears how far it has got.
        if request.progress then
            pcall(request.progress, #request.items)
        end
        return
    end
    if request.kind == "resolve" then
        local kind = request.likes and "likes" or "playlist"
        finish(self, number, true, {
            kind = kind,
            title = request.title or "",
            id = request.listId,
            source = request.source, -- a YouTube playlist is known by its id
            tracks = request.items,
        })
    else
        finish(self, number, true, { items = request.items })
    end
end

handlers[MSG.APP_ACCOUNT] = function(self, message)
    local signedIn = byte(message, 2)
    if not signedIn then
        return
    end
    self.signedIn = signedIn == 1
    self.username = Util.SanitizeText((readText(message, 3)), Constants.NAME_MAX_LENGTH)
    Events:Publish("COMPANION_CHANGED", false)
end

-- One message of the global station followed, from its DJ: `sender` is
-- their SoundCloud key ("sc123456"), `dj` their SoundCloud name.
handlers[MSG.APP_GRECV] = function(_, message)
    local sender, position = readText(message, 2)
    local dj, rest
    if position then
        dj, rest = readText(message, position)
    end
    if not sender or not dj or not sender:find("^sc%d+$") or #sender > 24 then
        return
    end
    ns:GetModule("Global"):OnReceive(sender, dj, message:sub(rest))
end

-- How publishing the player's own global station goes.
handlers[MSG.APP_GSTATUS] = function(_, message)
    local Link = link()
    local station, result, listeners = Link.Unpack(message, 2, 4), byte(message, 6), Link.Unpack(message, 7, 2)
    if not station or not result or not listeners then
        return
    end
    ns:GetModule("Global"):OnStatus(station, result, listeners)
end

--- A message from the app arrived (Services/Link.lua). Unknown types are
--- ignored: a newer app may say more than this version understands.
function Companion:OnMessage(message)
    local handler = handlers[byte(message, 1)]
    if handler then
        handler(self, message)
    end
end

--- True when the app reported that it could not play this song.
function Companion:HasFailed(id)
    local player = self.player
    local failed = player.state == 4 and ns:GetModule("Library").RemoteId(player.track) == id
    -- And why, as the app says it (docs/BRIDGE.md, STATUS: 5 is a player
    -- that could not start, or a video window the listener closed).
    return failed, failed and player.reason or nil
end

-------------------------------------------------------------------------------
-- What to show
-------------------------------------------------------------------------------

--- A description of the app for the window and for /glp status:
---   status    "ready", "searching" (helpers installed, app not seen),
---             "update" (the app speaks another version), "helpers" (the
---             helper addons are not installed) or "client" (this game
---             client cannot run the bridge)
---   appVersion, signedIn, username
---   player    what the app last said: { state, track, reason, clock }
function Companion:GetView()
    local Link = link()
    local status
    if not Link:IsAvailable() then
        status = Link:GetReason() == "client" and "client" or "helpers"
    elseif self.mismatch then
        status = "update"
    elseif self:IsReady() then
        status = "ready"
    else
        status = "searching"
    end
    return {
        status = status,
        appVersion = self.appVersion,
        signedIn = self.signedIn,
        signInAvailable = self.signInAvailable,
        carriesGlobal = self.carriesGlobal,
        playsYouTube = self.playsYouTube,
        username = self.username,
        player = self.player,
    }
end
