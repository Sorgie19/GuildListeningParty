-- Guild Listening Party: saved data and settings.
--
-- One account-wide table, GuildListeningPartyDB:
--   schema        format number of this table
--   settings      the player's choices (see SCHEMA below)
--   windows       saved window positions
--   guilds        per guild: the open decks setting as this copy last heard it
--   crate         SoundCloud tracks the player saved to play from: a list of
--                 { id, title, artist, duration }
--   scPlaylists   playlists saved from SoundCloud: a list of
--                 { id, name, tracks = { SoundCloud track numbers }, source }
--                 (source, from 0.4.4: where it came from, see
--                 Library.PlaylistSource)
--   fightStarts   where songs begin as fight music, for those that do not
--                 begin at their start: a list of { id (the song's number),
--                 at (seconds into it) }
--   restoreMusic  true while the addon has switched the game's own music off
--   restoreBackground  true while the addon has switched "Sound in
--                 Background" on
--   welcomeShown  the first-login hint was printed
--   onboarded     the first-run guide was shown
--
-- Everything read from disk is validated: a value of the wrong type or
-- outside its allowed set is replaced by the default.

local _, ns = ...

local Constants = ns.Constants
local Util = ns.Util

local Database = {}
ns.Database = Database

Database.SCHEMA_VERSION = 2

local function oneOf(list)
    local allowed = {}
    for _, entry in ipairs(list) do
        allowed[type(entry) == "table" and entry.value or entry] = true
    end
    return function(value)
        return allowed[value] == true
    end
end

local function isBoolean(value)
    return type(value) == "boolean"
end

local function wholeNumber(low, high)
    return function(value)
        return Util.IsCount(value) and value >= low and value <= high
    end
end

-- key -> { default, valid(value) }
local SCHEMA = {
    -- Hear the station whenever a DJ is on air.
    tunedIn = { default = true, valid = isBoolean },
    -- With nothing on air in the player's party and guild, the busiest
    -- global station is picked for them (Modules/Global.lua, Auto).
    autoGlobal = { default = true, valid = isBoolean },
    -- Let the guild see this player in the list of listeners.
    showListening = { default = true, valid = isBoolean },
    -- Sound channel the songs play on; its game volume slider sets loudness.
    channel = { default = "Dialog", valid = oneOf(Constants.CHANNELS) },
    -- Switch the game's own music off while a song plays.
    muteGameMusic = { default = true, valid = isBoolean },
    -- Keep the station sounding while the game window is in the background.
    playInBackground = { default = true, valid = isBoolean },
    -- Joining partway through a song: start it from the top, or wait.
    joinPolicy = { default = "jump", valid = oneOf(Constants.JOIN_POLICIES) },
    -- Chat lines when a DJ goes on or off air.
    chatNotices = { default = true, valid = isBoolean },
    -- What the booth plays when a song ends and the queue is empty.
    autoplay = { default = "order", valid = oneOf(Constants.AUTOPLAY_MODES) },
    -- Which station plays here when the party and the guild are both on air.
    preferRoom = { default = "party", valid = oneOf(Constants.ROOMS) },
    -- DJ: who a set is for when the player could play for either.
    djRoom = { default = "guild", valid = oneOf(Constants.DJ_ROOMS) },
    -- DJ: the playlist the booth plays from; 0 is every song.
    playlist = { default = 0, valid = wholeNumber(0, Constants.MAX_TRACK_ID) },
    -- DJ: seconds between picking a song and its start for everyone.
    leadTime = { default = Constants.LEAD_TIME, valid = wholeNumber(0, Constants.MAX_LEAD_TIME) },
    -- DJ: seconds of silence between two songs of a set.
    songGap = { default = Constants.TRACK_GAP, valid = wholeNumber(0, Constants.MAX_SONG_GAP) },
    -- DJ: seconds two SoundCloud tracks overlap, the one fading into the
    -- other (0: none, the pause between songs instead).
    crossfade = { default = 0, valid = wholeNumber(0, Constants.MAX_CROSSFADE) },
    -- DJ: listeners may ask for songs (song requests).
    takeRequests = { default = true, valid = isBoolean },
    -- DJ: listeners may vote to skip a song, and how many have to.
    skipVotes = { default = "off", valid = oneOf(Constants.SKIP_MODES) },
    -- DJ: fight music for the listeners' fights, and the playlist it is.
    fightMode = { default = "off", valid = oneOf(Constants.FIGHT_MODES) },
    fightPlaylist = { default = 0, valid = wholeNumber(0, Constants.MAX_TRACK_ID) },
    -- DJ: what the player's station is called; empty is "<Name>'s Station".
    -- Only a name that is already clean (see Util.CleanName) is kept.
    stationName = {
        default = "",
        valid = function(value)
            return type(value) == "string"
                and value == Util.CleanName(value, Constants.STATION_NAME_LENGTH, Constants.STATION_NAME_BYTES)
        end,
    },
    -- How loud the companion app plays SoundCloud tracks: 0 to 100.
    volume = { default = Constants.DEFAULT_VOLUME, valid = wholeNumber(0, 100) },
    muted = { default = false, valid = isBoolean },
    -- Hear the station's fight music in a fight, when its DJ has some.
    playFightMusic = { default = true, valid = isBoolean },
    -- Show the small player bar while somebody is on air.
    miniPlayer = { default = true, valid = isBoolean },
    minimapHide = { default = false, valid = isBoolean },
    minimapAngle = {
        default = 215,
        valid = function(value)
            return Util.IsFiniteNumber(value) and value >= 0 and value <= 360
        end,
    },
    debug = { default = false, valid = isBoolean },
}
Database.SCHEMA = SCHEMA

local function freshPolicy()
    return { on = false, at = 0, by = "" }
end

local function repairPolicy(policy)
    if type(policy) ~= "table" then
        return freshPolicy(), true
    end
    local valid = type(policy.on) == "boolean"
        and Util.IsCount(policy.at)
        and policy.at <= Constants.MAX_TIME
        and type(policy.by) == "string"
        and #policy.by <= Constants.NAME_MAX_LENGTH
    if not valid then
        return freshPolicy(), true
    end
    return policy, false
end

--- The saved SoundCloud tracks with everything unusable left out: a list of
--- { id (SoundCloud's number), title, artist, duration (whole seconds) }.
--- The second value counts what was dropped or mended.
local function repairCrate(crate)
    local list, repairs, seen = {}, 0, {}
    if type(crate) ~= "table" then
        return list, crate ~= nil and 1 or 0
    end
    for _, track in ipairs(crate) do
        local usable = type(track) == "table"
            and Util.IsCount(track.id)
            and track.id >= 1
            and track.id <= Constants.MAX_REMOTE_ID
            and not seen[track.id]
            and Util.IsCount(track.duration)
            and track.duration >= 1
            and track.duration <= Constants.MAX_DURATION
            and type(track.title) == "string"
            and #list < Constants.CRATE_LIMIT
        -- A YouTube video is kept with its id, and only when its number
        -- is that id's (docs/YOUTUBE.md); a SoundCloud track has none.
        local number = usable and Constants.REMOTE_BASE + track.id
        if usable and number >= Constants.YOUTUBE_BASE then
            usable = Util.YouTubeNumber(track.video) == number
        elseif usable then
            usable = track.video == nil
        end
        if usable then
            seen[track.id] = true
            local title = Util.SanitizeText(track.title, Constants.TITLE_MAX_LENGTH)
            local artist = Util.SanitizeText(track.artist, Constants.ARTIST_MAX_LENGTH)
            if title ~= track.title or artist ~= track.artist then
                repairs = repairs + 1
            end
            list[#list + 1] =
                { id = track.id, title = title, artist = artist, duration = track.duration, video = track.video }
        else
            repairs = repairs + 1
        end
    end
    return list, repairs
end

--- The saved playlists with everything unusable left out.
local function repairPlaylists(lists)
    local out, repairs, seenIds = {}, 0, {}
    if type(lists) ~= "table" then
        return out, lists ~= nil and 1 or 0
    end
    for _, saved in ipairs(lists) do
        local usable = type(saved) == "table"
            and Util.IsCount(saved.id)
            and saved.id > Constants.SAVED_PLAYLIST_BASE
            and saved.id <= Constants.SAVED_PLAYLIST_BASE + 100000
            and not seenIds[saved.id]
            and type(saved.name) == "string"
            and type(saved.tracks) == "table"
            and #out < Constants.SAVED_PLAYLIST_LIMIT
        if usable then
            seenIds[saved.id] = true
            local tracks = {}
            for _, scId in ipairs(saved.tracks) do
                if Util.IsCount(scId) and scId >= 1 and scId <= Constants.MAX_REMOTE_ID then
                    if #tracks < Constants.SAVED_PLAYLIST_TRACKS then
                        tracks[#tracks + 1] = scId
                    end
                else
                    repairs = repairs + 1
                end
            end
            local name = Util.SanitizeText(saved.name, Constants.PLAYLIST_NAME_LENGTH)
            local source = Util.SanitizeText(saved.source, Constants.PLAYLIST_SOURCE_LENGTH)
            out[#out + 1] = {
                id = saved.id,
                name = name ~= "" and name or "?",
                tracks = tracks,
                source = source ~= "" and source or nil,
            }
        else
            repairs = repairs + 1
        end
    end
    return out, repairs
end

--- Where songs begin as fight music, with everything unusable left out: a
--- list of { id (a song's number), at (whole seconds into it, 1 or more) }.
local function repairFightStarts(starts)
    local list, repairs, seen = {}, 0, {}
    if type(starts) ~= "table" then
        return list, starts ~= nil and 1 or 0
    end
    for _, entry in ipairs(starts) do
        local usable = type(entry) == "table"
            and Util.IsCount(entry.id)
            and entry.id >= 1
            and entry.id <= Constants.REMOTE_BASE + Constants.MAX_REMOTE_ID
            and (entry.id <= Constants.MAX_TRACK_ID or entry.id > Constants.REMOTE_BASE)
            and not seen[entry.id]
            and Util.IsCount(entry.at)
            and entry.at >= 1
            and entry.at < Constants.MAX_DURATION
            and #list < Constants.FIGHT_STARTS_LIMIT
        if usable then
            seen[entry.id] = true
            list[#list + 1] = { id = entry.id, at = entry.at }
        else
            repairs = repairs + 1
        end
    end
    return list, repairs
end

--- Validates saved data (or creates it). Returns the table to store back in
--- the SavedVariables global and a report { created, repairs }.
function Database:Load(saved)
    local report = { created = false, repairs = 0 }
    local db = saved
    if type(db) ~= "table" then
        db = {}
        report.created = true
    end
    if type(db.settings) ~= "table" then
        db.settings = {}
    end
    for key, rule in pairs(SCHEMA) do
        local value = db.settings[key]
        if value == nil then
            db.settings[key] = rule.default
        elseif not rule.valid(value) then
            db.settings[key] = rule.default
            report.repairs = report.repairs + 1
        end
    end
    for key in pairs(db.settings) do
        if not SCHEMA[key] then
            db.settings[key] = nil
        end
    end
    if type(db.windows) ~= "table" then
        db.windows = {}
    end
    if type(db.guilds) ~= "table" then
        db.guilds = {}
    end
    for guildKey, guild in pairs(db.guilds) do
        if type(guildKey) ~= "string" or type(guild) ~= "table" then
            db.guilds[guildKey] = nil
            report.repairs = report.repairs + 1
        else
            local policy, repaired = repairPolicy(guild.policy)
            guild.policy = policy
            if repaired then
                report.repairs = report.repairs + 1
            end
        end
    end
    -- Format 1 could not jump into a song, and wrote "restart" into every
    -- player's saved choices as the default. Nobody chose it against
    -- jumping in, so it becomes the new default.
    if type(db.schema) == "number" and db.schema < 2 and db.settings.joinPolicy == "restart" then
        db.settings.joinPolicy = "jump"
    end
    local crate, crateRepairs = repairCrate(db.crate)
    db.crate = crate
    report.repairs = report.repairs + crateRepairs
    local playlists, playlistRepairs = repairPlaylists(db.scPlaylists)
    db.scPlaylists = playlists
    report.repairs = report.repairs + playlistRepairs
    local fightStarts, startRepairs = repairFightStarts(db.fightStarts)
    db.fightStarts = fightStarts
    report.repairs = report.repairs + startRepairs
    db.restoreMusic = db.restoreMusic == true
    db.restoreBackground = db.restoreBackground == true
    db.welcomeShown = db.welcomeShown == true
    db.onboarded = db.onboarded == true
    db.schema = Database.SCHEMA_VERSION
    self.db = db
    return db, report
end

function Database:Get()
    return self.db
end

--- The saved record of a guild, created on first use.
function Database:GetGuild(guildKey)
    local guilds = self.db.guilds
    local guild = guilds[guildKey]
    if not guild then
        guild = { policy = freshPolicy() }
        guilds[guildKey] = guild
    end
    return guild
end

function Database:GetWindowLayout(key)
    local layout = self.db.windows[key]
    if type(layout) ~= "table" or type(layout.point) ~= "string" then
        return nil
    end
    if not Util.IsFiniteNumber(layout.x) or not Util.IsFiniteNumber(layout.y) then
        return nil
    end
    return layout
end

function Database:SetWindowLayout(key, layout)
    self.db.windows[key] = layout
end

function Database:ResetWindowLayouts()
    self.db.windows = {}
end

-------------------------------------------------------------------------------
-- Settings
-------------------------------------------------------------------------------

local Settings = {}
ns.Settings = Settings

function Settings:Get(key)
    local rule = SCHEMA[key]
    assert(rule, "unknown setting: " .. tostring(key))
    local db = Database.db
    if not db then
        return rule.default
    end
    return db.settings[key]
end

--- Stores a setting. Returns false (and changes nothing) for a value the
--- setting does not allow.
function Settings:Set(key, value)
    local rule = SCHEMA[key]
    assert(rule, "unknown setting: " .. tostring(key))
    if not rule.valid(value) then
        return false
    end
    local db = Database.db
    if db.settings[key] == value then
        return true
    end
    db.settings[key] = value
    ns.Events:Publish("SETTINGS_CHANGED", key, value)
    return true
end

function Settings:Toggle(key)
    return self:Set(key, not self:Get(key))
end

function Settings:GetDefault(key)
    return SCHEMA[key].default
end
