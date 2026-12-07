-- Guild Listening Party: sound output.
--
-- Plays one song at a time from the addon's Music folder and knows nothing
-- about programmes: Modules/Station.lua decides what to play and when.
--
-- What the client allows shapes this file:
--   * A file can only be played from its beginning (there is no seeking).
--     To put a late listener at the right spot of a song anyway, the song
--     is also stored in overlapping pieces (Services/Library.lua) and
--     PlayFrom plays piece after piece, each started on time by a timer.
--   * A song has no loudness of its own; it follows the game volume slider
--     of the sound channel it plays on.
--   * A song played this way does not replace the game's own music, so the
--     addon switches that off while a song plays.
--   * The client kills every sound an addon started when the game window
--     loses focus, unless its "Sound in Background" option is on (seen in
--     the live game: the song does not come back when the window does). So
--     the addon switches that option on while the station is on air.
--
-- Those two are the only client settings the addon ever changes. Each is
-- only changed when it is at its usual value, a note in the saved data says
-- that it was the addon that changed it, and it is put back when no longer
-- needed, at logout, or at the next login if the game ended before that.

local _, ns = ...

local Compat = ns.Compat
local Constants = ns.Constants
local Events = ns.Events

local Player = ns:NewModule("Player")

local RELEASE_KEY = "player.release"
local PROBE_DELAY = 1.5
-- A song is not judged "cut off" in its first seconds (the client may not
-- report it as playing yet) or its last one (it is ending anyway).
local CUT_GUARD_START = 2
local CUT_GUARD_END = 1

function Player:Initialize()
    -- What is playing:
    --   trackId, key      the song, and what the caller plays it for
    --   handle, handleAt  the sound that is sounding, and when it was started
    --   fading            the piece before it, still fading out (pieces only)
    --   startedAt         when the song began, or would have begun for
    --                     somebody who joined partway (session clock)
    --   duration          the song's length
    --   willPlay          whether the client accepted the sound
    --   part, parts       the piece that is sounding and how many there are
    --                     (only when playing in pieces)
    self.current = nil
    self.generation = 0
    self.onAir = false -- a station is on air and the player is tuned in
    -- What the client answered so far, for `/glp status`.
    self.stats = { plays = 0, refused = 0, probeTrue = 0, probeFalse = 0, probeUnknown = 0, cut = 0 }
    -- True once the client has reported one of our songs as sounding, which
    -- proves its "is this still playing?" answer can be relied on.
    self.canProbe = false
end

local function settings()
    return ns.Settings
end

local function database()
    return ns.Database:Get()
end

--- True while a song is really sounding (started, and accepted by the client).
local function audible(self)
    return self.current ~= nil and self.current.willPlay == true
end

-------------------------------------------------------------------------------
-- Client settings held while they are needed
-------------------------------------------------------------------------------

-- flag    the note in the saved data: "the addon changed this, put it back"
-- cvar    the client setting
-- normal  the value it is only ever changed from, and is put back to
-- held    the value while the addon needs it
-- wanted  whether the addon needs it right now
local HOLDS = {
    {
        flag = "restoreMusic",
        cvar = Constants.CVAR_GAME_MUSIC,
        normal = "1",
        held = "0",
        wanted = function(self)
            if not audible(self) or not settings():Get("muteGameMusic") then
                return false
            end
            -- A SoundCloud track sounds outside the game, whatever channel
            -- the shipped songs are set to.
            return self.current.remote == true or settings():Get("channel") ~= "Music"
        end,
    },
    {
        flag = "restoreBackground",
        cvar = Constants.CVAR_BACKGROUND_SOUND,
        normal = "0",
        held = "1",
        wanted = function(self)
            return settings():Get("playInBackground") and (audible(self) or self.onAir)
        end,
    },
}

--- Changes a setting the addon needs, unless the player has it that way
--- already (then there is nothing to put back later).
local function take(entry)
    local db = database()
    if db[entry.flag] then
        return -- already changed by us
    end
    if Compat.GetCVar(entry.cvar) ~= entry.normal then
        return
    end
    if Compat.SetCVar(entry.cvar, entry.held) then
        db[entry.flag] = true
    end
end

--- Puts a setting back if (and only if) the addon was the one that changed
--- it. The note is only dropped once the setting really reads as before, so
--- a write the client refused is tried again later.
local function giveBack(entry)
    local db = database()
    if not db or not db[entry.flag] then
        return
    end
    if Compat.SetCVar(entry.cvar, entry.normal) then
        db[entry.flag] = false
    end
end

local function releaseUnwanted(self)
    for _, entry in ipairs(HOLDS) do
        if not entry.wanted(self) then
            giveBack(entry)
        end
    end
end

--- Takes the settings that are needed now. Those no longer needed are put
--- back a few seconds later, so they do not flicker between two songs of a
--- set, or at once when `immediately` is set (the player changed their mind).
local function sync(self, immediately)
    local db = database()
    local leftover = false
    for _, entry in ipairs(HOLDS) do
        if entry.wanted(self) then
            take(entry)
        elseif db[entry.flag] then
            leftover = true
        end
    end
    if not leftover then
        return
    end
    if immediately then
        releaseUnwanted(self)
        return
    end
    ns:GetModule("Scheduler"):Debounce(RELEASE_KEY, Constants.SETTINGS_RESTORE_DELAY, function()
        releaseUnwanted(self)
    end)
end

--- Told by the station whether one is on air for this player (a set is
--- running and they are tuned in), whether or not a song is playing.
function Player:SetOnAir(onAir)
    onAir = onAir and true or false
    if self.onAir ~= onAir then
        self.onAir = onAir
        sync(self)
    end
end

-------------------------------------------------------------------------------
-- Playback
-------------------------------------------------------------------------------

--- Silences the current song without telling anyone. Returns true when
--- something was playing.
local function halt(self, fadeMs)
    local current = self.current
    if not current then
        return false
    end
    self.current = nil
    self.generation = self.generation + 1
    Compat.StopSound(current.handle, fadeMs or 0)
    if current.fading then
        Compat.StopSound(current.fading, fadeMs or 0)
    end
    return true
end

--- Starts a sound file for `track`. `songStart` is when the song began on
--- the session clock (now, unless joining partway); `part` is the piece
--- being played, if any. Returns whether the client accepted, and the
--- generation that later timers check to see they are still wanted.
local function begin(self, track, key, path, songStart, part)
    halt(self, Constants.FADE_SWITCH_MS)
    local now = Compat.Uptime()
    local willPlay, handle = Compat.PlayFile(path, settings():Get("channel"))
    self.generation = self.generation + 1
    local generation = self.generation
    self.current = {
        trackId = track.id,
        key = key,
        handle = handle,
        handleAt = now,
        startedAt = songStart or now,
        duration = track.duration,
        willPlay = willPlay,
        part = part,
        parts = part and track.parts or nil,
    }
    self.stats.plays = self.stats.plays + 1
    if not willPlay then
        self.stats.refused = self.stats.refused + 1
    end
    -- After the client has answered: a song it refused must not cost the
    -- player the game's own music as well.
    sync(self)
    local Scheduler = ns:GetModule("Scheduler")
    Scheduler:After(PROBE_DELAY, function()
        if self.generation == generation then
            self:Probe()
        end
    end)
    Scheduler:After(self.current.startedAt + track.duration + 0.5 - now, function()
        if self.generation == generation then
            self.current = nil
            self.generation = self.generation + 1
            sync(self)
            Events:Publish("STATION_CHANGED")
        end
    end)
    return willPlay, generation
end

--- Plays `track` (a library entry) from its beginning. `key` identifies
--- what the caller is playing it for. Returns whether the client accepted.
function Player:Play(track, key)
    if track.remote then
        return false -- a SoundCloud track is the companion app's to play
    end
    return (begin(self, track, key, ns:GetModule("Library"):Path(track)))
end

--- Notes that a SoundCloud track is on: the companion app plays it, in step
--- with the programme, and this only keeps the books (what is on, since
--- when, and the game's own music out of its way). `songStart` is when the
--- song's first second was on the session clock, `duration` its length.
--- Returns whether the app is there to play it.
function Player:PlayRemote(trackId, key, songStart, duration)
    halt(self, Constants.FADE_SWITCH_MS)
    local now = Compat.Uptime()
    local ready = ns:GetModule("Companion"):IsReady()
    self.generation = self.generation + 1
    local generation = self.generation
    self.current = {
        trackId = trackId,
        key = key,
        remote = true,
        handleAt = now,
        startedAt = songStart,
        duration = duration,
        willPlay = ready,
    }
    self.stats.plays = self.stats.plays + 1
    sync(self)
    ns:GetModule("Scheduler"):After(songStart + duration + 0.5 - now, function()
        if self.generation == generation then
            self.current = nil
            self.generation = self.generation + 1
            sync(self)
            Events:Publish("STATION_CHANGED")
        end
    end)
    return ready
end

--- The companion app came or went: a SoundCloud track that is on sounds, or
--- no longer does.
function Player:RefreshRemote()
    local current = self.current
    if current and current.remote then
        local ready = ns:GetModule("Companion"):IsReady()
        if current.willPlay ~= ready then
            current.willPlay = ready
            sync(self)
        end
    end
end

--- Arms the timer that starts the piece after the one sounding. Every piece
--- is timed from the same moment (the song's start), not from the piece
--- before it, so small delays do not add up.
local function chain(self, track, generation)
    local current = self.current
    if not current or current.part >= current.parts then
        return -- the last piece runs to the end of the song
    end
    local Library = ns:GetModule("Library")
    local due = current.startedAt + (current.part + 1) * Library:GetPartLength()
    ns:GetModule("Scheduler"):After(due - Compat.Uptime(), function()
        if self.generation ~= generation then
            return
        end
        local playing = self.current
        playing.part = playing.part + 1
        local willPlay, handle = Compat.PlayFile(Library:PartPath(track, playing.part), settings():Get("channel"))
        -- The piece before fades out underneath this one and ends by itself.
        playing.fading = playing.handle
        playing.handle, playing.handleAt = handle, Compat.Uptime()
        if not willPlay then
            self.stats.refused = self.stats.refused + 1
        end
        chain(self, track, generation)
    end)
end

--- Plays `track` from join point `part` on, piece after piece: the way in
--- for a listener who arrives partway through the song. The song is then at
--- `part * Library:GetPartLength()` seconds. Returns whether the client
--- accepted the first piece.
function Player:PlayFrom(track, key, part)
    local Library = ns:GetModule("Library")
    local songStart = Compat.Uptime() - part * Library:GetPartLength()
    local willPlay, generation = begin(self, track, key, Library:PartPath(track, part), songStart, part)
    chain(self, track, generation)
    return willPlay
end

--- Asks the client whether the current song is sounding and remembers what
--- kind of answer came back.
function Player:Probe()
    local current = self.current
    if not current or current.remote then
        return nil
    end
    local answer = Compat.SoundIsPlaying(current.handle)
    if answer == true then
        self.stats.probeTrue = self.stats.probeTrue + 1
        self.canProbe = true
    elseif answer == false then
        self.stats.probeFalse = self.stats.probeFalse + 1
    else
        self.stats.probeUnknown = self.stats.probeUnknown + 1
    end
    return answer
end

--- Stops the current song, fading it out over `fadeMs` milliseconds.
function Player:Stop(fadeMs)
    if halt(self, fadeMs or Constants.FADE_STOP_MS) then
        sync(self)
    end
end

--- What is playing (see Initialize for its fields), or nil. Callers must
--- not change it.
function Player:GetCurrent()
    return self.current
end

--- How far into the current song the sound is, in seconds, or nil.
function Player:GetElapsed()
    local current = self.current
    if not current then
        return nil
    end
    return Compat.Uptime() - current.startedAt
end

--- True when the client says the current song is no longer sounding although
--- it should be: a loading screen or the game window losing focus cut it
--- off. Always false on a client whose answer has never once been "yes",
--- because there "no" proves nothing.
function Player:LooksCutOff()
    local current = self.current
    if not current or current.remote or not current.willPlay or not self.canProbe then
        return false
    end
    local now = Compat.Uptime()
    if now - current.handleAt < CUT_GUARD_START or now - current.startedAt > current.duration - CUT_GUARD_END then
        return false
    end
    return Compat.SoundIsPlaying(current.handle) == false
end

--- Like LooksCutOff, and when true forgets the dead song, so the caller can
--- decide what to play instead.
function Player:WasCutOff()
    if not self:LooksCutOff() then
        return false
    end
    self.stats.cut = self.stats.cut + 1
    halt(self, 0)
    -- Whether or not the caller starts it again, nothing may stay changed
    -- behind a song that is gone.
    sync(self)
    return true
end

function Player:OnSettingChanged(key)
    if key == "muteGameMusic" or key == "channel" or key == "playInBackground" then
        sync(self, true)
    end
end

--- Login: put back whatever an earlier session changed and could not put
--- back itself (a crash, a forced quit).
function Player:OnLogin()
    releaseUnwanted(self)
end

--- Logout or reload: silence, and leave the client as we found it.
function Player:Shutdown()
    halt(self, 0)
    self.onAir = false
    ns:GetModule("Scheduler"):CancelDebounce(RELEASE_KEY)
    releaseUnwanted(self)
end
