-- Guild Listening Party: saved data and settings.
--
-- One account-wide table, GuildListeningPartyDB:
--   schema        format number of this table
--   settings      the player's choices (see SCHEMA below)
--   windows       saved window positions
--   guilds        per guild: the open decks setting as this copy last heard it
--   restoreMusic  true while the addon has switched the game's own music off
--   restoreBackground  true while the addon has switched "Sound in
--                 Background" on
--   welcomeShown  the first-login hint was printed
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
    djRoom = { default = "guild", valid = oneOf(Constants.ROOMS) },
    -- DJ: the playlist the booth plays from; 0 is every song.
    playlist = { default = 0, valid = wholeNumber(0, Constants.MAX_TRACK_ID) },
    -- DJ: seconds between picking a song and its start for everyone.
    leadTime = { default = Constants.LEAD_TIME, valid = wholeNumber(0, Constants.MAX_LEAD_TIME) },
    -- DJ: seconds of silence between two songs of a set.
    songGap = { default = Constants.TRACK_GAP, valid = wholeNumber(0, Constants.MAX_SONG_GAP) },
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
    db.restoreMusic = db.restoreMusic == true
    db.restoreBackground = db.restoreBackground == true
    db.welcomeShown = db.welcomeShown == true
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
