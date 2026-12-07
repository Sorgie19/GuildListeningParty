-- Guild Listening Party: slash commands (/glp, /listeningparty) and the
-- actions they share with the window's buttons.

local _, ns = ...

local Compat = ns.Compat
local Util = ns.Util

local SlashCommands = {}
ns.SlashCommands = SlashCommands

local commands = {}
local order = {}

local function define(name, help, handler)
    commands[name] = { help = help, handler = handler }
    order[#order + 1] = name
end

local function say(fmt, ...)
    ns.Logger:Print(fmt, ...)
end

local function module(name)
    return ns:GetModule(name)
end

-------------------------------------------------------------------------------
-- Shared actions
-------------------------------------------------------------------------------

--- Explains why a booth action did not happen. Returns `ok` unchanged.
function SlashCommands.BoothResult(ok, reason)
    local L = ns.L
    if ok then
        return true
    end
    if reason == "offair" then
        say(L.BOOTH_MSG_NOT_ON_AIR)
    elseif reason == "unknown" then
        say(L.BOOTH_MSG_UNKNOWN_SONG)
    elseif reason == "full" then
        say(L.BOOTH_MSG_QUEUE_FULL)
    elseif reason == "noseek" then
        say(L.BOOTH_MSG_NO_SEEK)
    elseif reason == "nosong" then
        say(L.BOOTH_MSG_NO_SONG)
    end
    return false
end

--- Jumps to `position` seconds into the song that is on, for everyone.
--- Shared by `/glp seek` and a click on the window's progress bar.
function SlashCommands.Seek(position)
    local Booth = module("Booth")
    if not SlashCommands.BoothResult(Booth:Seek(position)) then
        return false
    end
    say(ns.L.CMD_MSG_SEEK, Util.FormatDuration(Booth:GetView().offset))
    return true
end

--- Goes on air, or off air when already on. Shared by `/glp dj` and the
--- window's button. `room` ("guild" or "party") says who to play for; when
--- it is not given the booth picks (see Booth:GetRoom).
function SlashCommands.ToggleAir(room)
    local L = ns.L
    local Booth = module("Booth")
    if Booth:IsOnAir() then
        Booth:GoOffAir()
        return
    end
    local code, name = Booth:Request(room)
    if code == "checking" then
        say(L.BOOTH_MSG_CHECKING)
    elseif code == "confirm" then
        ns.UI.Confirm(string.format(L.BOOTH_CONFIRM_TAKEOVER, name), function()
            local ok, why = Booth:Takeover(room)
            if not ok and why == "lockdown" then
                say(L.BOOTH_MSG_LOCKDOWN)
            end
        end)
    elseif code == "taken" then
        say(L.BOOTH_MSG_TAKEN, name)
    elseif code == "noguild" then
        say(L.BOOTH_MSG_NOWHERE)
    elseif code == "nogroup" then
        say(L.BOOTH_MSG_NO_GROUP)
    elseif code == "rank" then
        say(L.BOOTH_MSG_NO_RANK)
    elseif code == "empty" then
        say(L.BOOTH_MSG_EMPTY)
    elseif code == "lockdown" then
        say(L.BOOTH_MSG_LOCKDOWN)
    end
end

--- Opens or closes the decks for the guild.
function SlashCommands.SetOpenDecks(on)
    local L = ns.L
    local ok, why = module("Policy"):Set(on)
    if ok then
        return true
    end
    say(why == "noguild" and L.BOOTH_MSG_NO_GUILD or L.DECKS_MSG_NO_RANK)
    return false
end

--- Plays ten seconds of the first song on this computer only, and says what
--- the game answered. For checking that sound works at all.
function SlashCommands.SoundTest()
    local L = ns.L
    local Player, Scheduler = module("Player"), module("Scheduler")
    local track = module("Library"):List()[1]
    if not track then
        say(L.TEST_MSG_EMPTY)
        return false
    end
    if module("Station"):GetSession() then
        say(L.TEST_MSG_ON_AIR)
        return false
    end
    local accepted = Player:Play(track, "test")
    local channel = ns.Settings:Get("channel")
    if not accepted then
        say(L.TEST_MSG_REFUSED, channel)
        Player:Stop(0)
        return false
    end
    say(L.TEST_MSG_STARTED, track.title, channel)
    Scheduler:After(3, function()
        local current = Player:GetCurrent()
        if not current or current.key ~= "test" then
            return
        end
        local answer = Compat.SoundIsPlaying(current.handle)
        if answer == true then
            say(L.TEST_MSG_PROBE_YES)
        elseif answer == false then
            say(L.TEST_MSG_PROBE_NO)
        else
            say(L.TEST_MSG_PROBE_UNKNOWN)
        end
    end)
    Scheduler:After(10, function()
        local current = Player:GetCurrent()
        if current and current.key == "test" then
            Player:Stop()
            ns.Events:Publish("STATION_CHANGED")
        end
    end)
    return true
end

local function describeStation()
    local L = ns.L
    local view = module("Station"):GetView()
    if not view.onAir then
        say(L.STATUS_OFF_AIR)
        return
    end
    local title = view.track and view.track.title or L.NOW_UNKNOWN_SONG
    if view.status == "idle" then
        say(L.CMD_MSG_ON_AIR_IDLE, view.djName)
    else
        say(L.CMD_MSG_ON_AIR_SONG, view.djName, title)
    end
    if view.room == "party" then
        say(L.CMD_MSG_ON_AIR_PARTY)
    end
    if view.elsewhere then
        local also = view.elsewhere.room == "party" and L.CMD_MSG_ELSEWHERE_PARTY or L.CMD_MSG_ELSEWHERE_GUILD
        say(also, view.elsewhere.djName)
    end
    if not view.tunedIn then
        say(L.CMD_MSG_TUNED_OUT)
    end
end

-------------------------------------------------------------------------------
-- Commands
-------------------------------------------------------------------------------

define("", "HELP_TOGGLE", function()
    ns.UI:Toggle()
end)

define("tune", "HELP_TUNE", function(argument)
    local Station = module("Station")
    local wanted
    if argument == "in" or argument == "on" then
        wanted = true
    elseif argument == "out" or argument == "off" then
        wanted = false
    else
        wanted = not Station:IsTunedIn()
    end
    if wanted then
        Station:TuneIn()
        say(ns.L.CMD_MSG_TUNED_IN)
    else
        Station:TuneOut()
        say(ns.L.CMD_MSG_TUNED_OUT)
    end
end)

define("now", "HELP_NOW", function()
    describeStation()
end)

define("who", "HELP_WHO", function()
    local L = ns.L
    local view = module("Audience"):GetView()
    if not view.onAir then
        say(L.STATUS_OFF_AIR)
        return
    end
    say(view.mine and L.WHO_ON_AIR_YOU or L.WHO_ON_AIR, view.djName)
    if #view.listeners == 0 then
        say(L.WHO_NOBODY)
        return
    end
    local names = {}
    for index, listener in ipairs(view.listeners) do
        names[index] = listener.me and string.format(L.WHO_YOU, listener.name) or listener.name
    end
    say(L.WHO_LISTENING, #names, table.concat(names, ", "))
end)

define("songs", "HELP_SONGS", function()
    local L = ns.L
    local list = module("Library"):List()
    if #list == 0 then
        say(L.LIBRARY_EMPTY)
        return
    end
    say(L.CMD_MSG_SONGS, #list)
    for index, track in ipairs(list) do
        local artist = track.artist ~= "" and (" - " .. track.artist) or ""
        Compat.Print(string.format("  %d. %s%s (%s)", index, track.title, artist, Util.FormatDuration(track.duration)))
    end
end)

define("dj", "HELP_DJ", function(argument)
    local room = argument:lower()
    if room == "" then
        SlashCommands.ToggleAir()
    elseif room == "party" or room == "guild" then
        -- The window's "Play for" follows what was asked for here.
        if not module("Booth"):IsOnAir() then
            ns.Settings:Set("djRoom", room)
        end
        SlashCommands.ToggleAir(room)
    else
        say(ns.L.CMD_MSG_DJ_USAGE)
    end
end)

define("prefer", "HELP_PREFER", function(argument)
    local L = ns.L
    local room = argument:lower()
    if room == "party" or room == "guild" then
        ns.Settings:Set("preferRoom", room)
    elseif room ~= "" then
        say(L.CMD_MSG_PREFER_USAGE)
        return
    end
    say(ns.Settings:Get("preferRoom") == "party" and L.CMD_MSG_PREFER_PARTY or L.CMD_MSG_PREFER_GUILD)
end)

local function findSong(argument)
    local L = ns.L
    local track, why = module("Library"):Find(argument)
    if not track then
        say(why == "several" and L.CMD_MSG_SONG_AMBIGUOUS or L.CMD_MSG_SONG_NOT_FOUND)
    end
    return track
end

define("play", "HELP_PLAY", function(argument)
    -- "play 7 30:00" begins song 7 thirty minutes in, unless a song is
    -- really called that.
    local name, at = argument:match("^(.-)%s+(%d[%d:]*:%d%d)$")
    local position = at and Util.ParseDuration(at)
    if position and name ~= "" and not module("Library"):Find(argument) then
        local track = findSong(name)
        if track then
            SlashCommands.BoothResult(module("Booth"):Play(track.id, position))
        end
        return
    end
    local track = findSong(argument)
    if track then
        SlashCommands.BoothResult(module("Booth"):Play(track.id))
    end
end)

define("seek", "HELP_SEEK", function(argument)
    local position = Util.ParseDuration(argument)
    if not position then
        say(ns.L.CMD_MSG_SEEK_USAGE)
        return
    end
    SlashCommands.Seek(position)
end)

define("queue", "HELP_QUEUE", function(argument)
    local Booth = module("Booth")
    if argument == "clear" then
        Booth:ClearQueue()
        say(ns.L.CMD_MSG_QUEUE_CLEARED)
        return
    end
    local track = findSong(argument)
    if track and SlashCommands.BoothResult(Booth:Enqueue(track.id)) then
        say(ns.L.CMD_MSG_QUEUED, track.title)
    end
end)

--- Picks the playlist the booth plays from. "reference" is its place in the
--- list of playlists, its name, or "all".
function SlashCommands.SelectPlaylist(reference)
    local L = ns.L
    local Library = module("Library")
    local wanted = Util.Trim(type(reference) == "string" and reference or ""):lower()
    if wanted == "all" or wanted == "0" then
        ns.Settings:Set("playlist", 0)
        say(L.CMD_MSG_PLAYLIST_SET, L.PLAYLIST_ALL)
        return true
    end
    for index, playlist in ipairs(Library:GetPlaylists()) do
        if wanted == tostring(index) or wanted == playlist.name:lower() then
            ns.Settings:Set("playlist", playlist.id)
            say(L.CMD_MSG_PLAYLIST_SET, playlist.name)
            return true
        end
    end
    say(L.CMD_MSG_PLAYLIST_UNKNOWN)
    return false
end

define("playlist", "HELP_PLAYLIST", function(argument)
    local L = ns.L
    local Library = module("Library")
    if argument ~= "" then
        SlashCommands.SelectPlaylist(argument)
        return
    end
    local playlists = Library:GetPlaylists()
    if #playlists == 0 then
        say(L.CMD_MSG_NO_PLAYLISTS)
        return
    end
    local current = Library:GetPlaylist(ns.Settings:Get("playlist"))
    say(L.CMD_MSG_PLAYLISTS, current and current.name or L.PLAYLIST_ALL)
    for index, playlist in ipairs(playlists) do
        Compat.Print(string.format("  %d. %s (%d)", index, playlist.name, #playlist.tracks))
    end
end)

--- Sets one of the DJ's two waits from a command such as "/glp gap 0".
local function setSeconds(key, argument, most, message)
    local L = ns.L
    local value = tonumber(argument)
    if not value or not ns.Settings:Set(key, value) then
        say(L.CMD_MSG_NUMBER_RANGE, 0, most)
        say(message, ns.Settings:Get(key))
        return
    end
    say(message, value)
end

define("gap", "HELP_GAP", function(argument)
    setSeconds("songGap", argument, ns.Constants.MAX_SONG_GAP, ns.L.CMD_MSG_GAP)
end)

define("lead", "HELP_LEAD", function(argument)
    setSeconds("leadTime", argument, ns.Constants.MAX_LEAD_TIME, ns.L.CMD_MSG_LEAD)
end)

define("skip", "HELP_SKIP", function()
    SlashCommands.BoothResult(module("Booth"):Skip())
end)

define("stop", "HELP_STOP", function()
    SlashCommands.BoothResult(module("Booth"):Stop())
end)

define("open", "HELP_OPEN", function(argument)
    local L = ns.L
    if argument == "on" then
        SlashCommands.SetOpenDecks(true)
    elseif argument == "off" then
        SlashCommands.SetOpenDecks(false)
    else
        say(module("Policy"):IsOpen() and L.MSG_DECKS_OPEN or L.MSG_DECKS_CLOSED)
    end
end)

define("test", "HELP_TEST", function()
    SlashCommands.SoundTest()
end)

define("status", "HELP_STATUS", function(argument)
    if argument == "copy" then
        ns.UI:ShowStatus()
        return
    end
    for _, line in ipairs(ns.Diagnostics:BuildReport()) do
        Compat.Print(line)
    end
    say(ns.L.MSG_STATUS_COPY_HINT)
end)

define("resetwindows", "HELP_RESETWINDOWS", function()
    ns.UI:ResetWindows()
    say(ns.L.MSG_WINDOWS_RESET)
end)

define("debug", "HELP_DEBUG", function()
    ns.Settings:Toggle("debug")
    say(ns.Settings:Get("debug") and ns.L.MSG_DEBUG_ON or ns.L.MSG_DEBUG_OFF)
end)

define("help", "HELP_HELP", function()
    local L = ns.L
    say(L.HELP_HEADER, Compat.GetAddOnVersion())
    for _, name in ipairs(order) do
        local label = name == "" and "/glp" or ("/glp " .. name)
        Compat.Print(string.format("  |cffffd100%s|r - %s", label, L[commands[name].help]))
    end
end)

--- Runs a slash command line. Returns true when a command handled it.
function SlashCommands:Handle(message)
    message = Util.Trim(type(message) == "string" and message or "")
    local name, argument = message:match("^(%S*)%s*(.-)$")
    name = (name or ""):lower()
    local command = commands[name]
    if not command then
        say(ns.L.MSG_UNKNOWN_COMMAND, name)
        return false
    end
    if not ns.Bootstrap.ready then
        say(ns.L.MSG_NOT_READY)
        return false
    end
    local ok, err = pcall(command.handler, argument or "")
    if not ok then
        ns.Logger:Error("command %s failed: %s", name, tostring(err))
        say(ns.L.MSG_COMMAND_FAILED)
        return false
    end
    return true
end

function SlashCommands:GetCommandNames()
    return order
end

function SlashCommands:Register()
    _G.SLASH_GUILDLISTENINGPARTY1 = "/glp"
    _G.SLASH_GUILDLISTENINGPARTY2 = "/listeningparty"
    _G.SlashCmdList.GUILDLISTENINGPARTY = function(message)
        self:Handle(message)
    end
end
