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
    elseif reason == "noprevious" then
        say(L.BOOTH_MSG_NO_PREVIOUS)
    end
    return false
end

--- The DJ's back button: starts the song that is on again from its
--- beginning, for everyone.
function SlashCommands.Restart()
    return SlashCommands.BoothResult(module("Booth"):Seek(0))
end

--- The DJ's back button, pressed twice: the song played before this one.
function SlashCommands.Previous()
    return SlashCommands.BoothResult(module("Booth"):Previous())
end

--- A song's title for a chat line, with where it begins when that is not
--- its start: "Title (starts at 42:10)".
function SlashCommands.TitleFrom(title, position)
    if type(position) == "number" and position > 0 then
        return title .. " " .. string.format(ns.L.STARTS_AT_SUFFIX, Util.FormatDuration(position))
    end
    return title
end

--- Plays a song now (the DJ), or asks the host to play it next (a co-DJ of
--- the station heard here). With `position` it begins that many seconds in.
--- Returns whether it was done or sent.
function SlashCommands.PlaySong(trackId, position)
    local Booth, Crew = module("Booth"), module("Crew")
    if not Booth:IsOnAir() and Crew:IsCoDJ() then
        return SlashCommands.CrewAsk(trackId, true, position)
    end
    return SlashCommands.BoothResult(Booth:Play(trackId, position))
end

--- Queues a song (the DJ), or asks the host to queue it (a co-DJ). Off
--- air, somebody who may DJ lines it up: it waits for their station to
--- start. With `position` it begins that many seconds in when its turn
--- comes.
function SlashCommands.QueueSong(trackId, position)
    local Booth, Crew = module("Booth"), module("Crew")
    if not Booth:IsOnAir() and Crew:IsCoDJ() then
        return SlashCommands.CrewAsk(trackId, false, position)
    end
    local track = module("Library"):Get(trackId)
    local ok, how = Booth:Enqueue(trackId, position)
    if SlashCommands.BoothResult(ok, how) then
        local title = SlashCommands.TitleFrom(track and track.title or "?", position)
        say(how == "waiting" and ns.L.CMD_MSG_LINED_UP or ns.L.CMD_MSG_QUEUED, title)
        return true
    end
    return false
end

--- Who a station would be played for, in words ("My guild").
local function roomName(room)
    if room == ns.Constants.GLOBAL_ROOM then
        return ns.L.ROOM_GLOBAL
    end
    return room == "party" and ns.L.ROOM_PARTY or ns.L.ROOM_GUILD
end

--- Play, for somebody off air who may DJ: asks whether to start their
--- station with the song `trackId` and, on a yes, does. The song waits
--- at the head of the queue and goes on when the station begins. With
--- `playlistId` (0 for all songs) the station plays on from that
--- playlist; the songs of `rest` are queued behind. On air it simply
--- plays. With `position` the song begins that many seconds in. Returns
--- whether it played or asked.
function SlashCommands.StartWith(trackId, playlistId, rest, position)
    local Booth = module("Booth")
    local track = module("Library"):Get(trackId)
    if not track then
        return SlashCommands.BoothResult(false, "unknown")
    end
    local function go()
        if playlistId then
            ns.Settings:Set("playlist", playlistId)
            -- "Stop after each song" would end a playlist after its first.
            if ns.Settings:Get("autoplay") == "off" then
                ns.Settings:Set("autoplay", "order")
            end
        end
        local live = Booth:IsOnAir()
        local ok
        if live then
            ok = SlashCommands.BoothResult(Booth:Play(trackId, position))
        else
            ok = SlashCommands.BoothResult(Booth:PlayNext(trackId, position))
        end
        if ok and rest and #rest > 0 then
            SlashCommands.QueueAll(rest, not live)
        end
        if ok and not live then
            SlashCommands.ToggleAir()
        end
        return ok
    end
    local view = Booth:GetView()
    if view.onAir then
        return go()
    end
    if not view.canDJ then
        return SlashCommands.BoothResult(false, "offair")
    end
    local title = SlashCommands.TitleFrom(track.title, position)
    ns.UI.Confirm(string.format(ns.L.BOOTH_CONFIRM_START_WITH, roomName(view.room), title), go)
    return true
end

--- Queues every song of `entries` (library entries) behind what is
--- queued, as far as the queue has room, and says how many (unless
--- `quiet`). Off air they are lined up for the station to come.
function SlashCommands.QueueAll(entries, quiet)
    local L = ns.L
    local Booth = module("Booth")
    local queued, waiting = 0, false
    for _, entry in ipairs(entries) do
        local ok, how = Booth:Enqueue(entry.id)
        if not ok then
            if queued == 0 then
                return SlashCommands.BoothResult(false, how)
            end
            break
        end
        queued, waiting = queued + 1, how == "waiting"
    end
    if queued == 0 then
        return false
    end
    if not quiet then
        local message = waiting and L.CMD_MSG_LINED_UP_COUNT or L.SC_MSG_QUEUED_COUNT
        if queued < #entries then
            message = message .. " " .. L.BOOTH_MSG_QUEUE_FULL
        end
        say(message, queued)
    end
    return true
end

--- Plays a list of the library through: its first song now, the rest
--- after what is queued. A playlist (`playlistId`, 0 for all songs) is
--- not queued: it becomes the one the station plays from, however long it
--- is. Off air, the player is asked whether to start their station with it.
--- With `position` the first song begins that many seconds in.
function SlashCommands.PlayAll(entries, playlistId, position)
    if #entries == 0 then
        return false
    end
    local rest
    if not playlistId then
        rest = {}
        for index = 2, #entries do
            rest[#rest + 1] = entries[index]
        end
    end
    local live = module("Booth"):IsOnAir()
    if not SlashCommands.StartWith(entries[1].id, playlistId, rest, position) then
        return false
    end
    if live and playlistId then
        local playlist = module("Library"):GetPlaylist(playlistId)
        say(ns.L.SC_MSG_LIST_PLAYING, playlist and playlist.name or ns.L.PLAYLIST_ALL)
    end
    return true
end

--- A co-DJ sends a song to the host: queued, or (`playNext`) next; with
--- `position`, to begin that many seconds in.
function SlashCommands.CrewAsk(trackId, playNext, position)
    local ok, why = module("Crew"):Ask(trackId, playNext, position)
    if not ok then
        return SlashCommands.BoothResult(false, why)
    end
    local station = module("Station"):GetSession()
    local track = module("Library"):Get(trackId)
    say(ns.L.CREW_MSG_SENT, station.djName, SlashCommands.TitleFrom(track.title, position))
    return true
end

--- Why the companion app could not help, in words.
local SC_ERRORS = {
    nocompanion = "SC_ERR_NOCOMPANION",
    notlink = "SC_ERR_NOTLINK",
    toolong = "SC_ERR_TOOLONG",
    timeout = "SC_ERR_TIMEOUT",
    notfound = "SC_ERR_NOTFOUND",
    unsupported = "SC_ERR_UNSUPPORTED",
    signedout = "SC_ERR_SIGNEDOUT",
    failed = "SC_ERR_FAILED",
    noyoutube = "YT_ERR_OLD_APP",
    unplayable = "YT_ERR_UNPLAYABLE",
}

function SlashCommands.SoundCloudError(why)
    return ns.L[SC_ERRORS[why] or "SC_ERR_FAILED"]
end

--- Saves a SoundCloud track the app described (a RESOLVED or ITEMS entry)
--- to the player's song list. Returns its entry, or nil after saying why.
function SlashCommands.SaveTrack(item)
    local entry, why = module("Library"):AddRemote(item.scId, item.title, item.artist, item.duration, item.video)
    if not entry then
        say(why == "full" and ns.L.SC_MSG_FULL or ns.L.SC_ERR_UNSUPPORTED)
    end
    return entry
end

--- Plays, queues or only keeps SoundCloud tracks already saved, as `action`
--- says ("play", "queue" or "save"). Several are played as the first now
--- and the rest queued. Off air, they stay saved and the player is told.
--- With `position` (a link with a time in it) the first of them begins that
--- many seconds in.
function SlashCommands.UseTracks(entries, action, position)
    local Booth = module("Booth")
    if #entries == 0 or action == "save" then
        return true
    end
    if not Booth:IsOnAir() then
        if module("Crew"):IsCoDJ() then
            -- A co-DJ: to the host, the first next (to play), the rest queued.
            for index, entry in ipairs(entries) do
                local from = index == 1 and position or nil
                if not SlashCommands.CrewAsk(entry.id, action == "play" and index == 1, from) then
                    return false
                end
            end
            return true
        end
        if not Booth:GetView().canDJ then
            say(ns.L.SC_MSG_SAVED_OFF_AIR)
            return false
        end
        -- Somebody who may DJ: Queue lines them up for the station to
        -- come, Play asks whether to start it with the first.
        if action == "play" then
            return SlashCommands.PlayAll(entries, nil, position)
        end
        if #entries == 1 then
            return SlashCommands.QueueSong(entries[1].id, position)
        end
        return SlashCommands.QueueAll(entries)
    end
    local first = 1
    if action == "play" then
        if not SlashCommands.BoothResult(Booth:Play(entries[1].id, position)) then
            return false
        end
        if position and position > 0 then
            -- Said, because the song does not begin where songs usually do.
            say(ns.L.CMD_MSG_PLAY_FROM, entries[1].title, Util.FormatDuration(Booth:GetView().offset))
        end
        first = 2
    end
    for index = first, #entries do
        local from = index == 1 and position or nil
        if not SlashCommands.BoothResult(Booth:Enqueue(entries[index].id, from)) then
            return false
        end
    end
    if action == "queue" and #entries == 1 then
        say(ns.L.CMD_MSG_QUEUED, SlashCommands.TitleFrom(entries[1].title, position))
    end
    return true
end

--- A SoundCloud link a player pasted: has the companion app look it up,
--- saves what it is, and then plays, queues or only keeps it. `done(ok)` is
--- called when the app has answered, whatever the outcome.
function SlashCommands.UseLink(text, action, done, progress)
    local L = ns.L
    done = done or function() end
    -- `progress(count)`, if given, hears how many of a long list have come.
    return module("Companion"):Resolve(text, function(ok, result)
        if not ok then
            say(SlashCommands.SoundCloudError(result))
            done(false)
            return
        end
        local entries = {}
        if result.kind == "track" then
            local entry = SlashCommands.SaveTrack(result)
            if not entry then
                done(false)
                return
            end
            entries[1] = entry
            if action == "save" then
                say(L.SC_MSG_SAVED, entry.title)
            end
        else
            local skipped = 0
            for _, item in ipairs(result.tracks) do
                if item.access == "playable" then
                    local entry = SlashCommands.SaveTrack(item)
                    if not entry then
                        break
                    end
                    entries[#entries + 1] = entry
                else
                    skipped = skipped + 1
                end
            end
            if skipped > 0 then
                say(L.SC_MSG_SKIPPED, skipped)
            end
            -- A playlist link, or somebody's profile (what they liked): kept
            -- as a playlist, which the booth can then play through.
            -- Known again by where it came from, not by its name: two
            -- playlists of the same name are two playlists.
            local name
            if result.kind == "likes" then
                name = string.format(L.SC_LIKES_NAME, result.title ~= "" and result.title or L.SC_SOMEONE)
            else
                local unnamed = result.source and L.YT_PLAYLIST_UNNAMED or L.SC_PLAYLIST_UNNAMED
                name = result.title ~= "" and result.title or unnamed
            end
            local source = result.source or module("Library").PlaylistSource(result.kind, result.id, text)
            done(SlashCommands.UseList(name, entries, action, source))
            return
        end
        -- One track: it begins where the link said, when it said (`offset`).
        done(SlashCommands.UseTracks(entries, action, result.offset))
    end, progress)
end

--- Keeps saved SoundCloud tracks as a playlist called `name`, and then
--- plays it (it becomes the booth's playlist, and its first track plays),
--- queues its tracks, or only keeps it, as `action` says. `source` says
--- where the tracks came from (see Library:SavePlaylist).
function SlashCommands.UseList(name, entries, action, source)
    local L = ns.L
    local playlist, why = module("Library"):SavePlaylist(name, entries, source)
    if not playlist then
        say(why == "full" and L.SC_MSG_PLAYLISTS_FULL or L.SC_ERR_NOTFOUND)
        return false
    end
    say(L.SC_MSG_SAVED_LIST, #playlist.tracks, playlist.name)
    if action == "save" then
        return true
    end
    local Booth = module("Booth")
    if not Booth:IsOnAir() then
        if module("Crew"):IsCoDJ() then
            say(L.SC_MSG_LIST_CODJ)
            return false
        end
        if not Booth:GetView().canDJ then
            say(L.SC_MSG_LIST_OFF_AIR)
            return false
        end
    end
    -- On air it plays, or is queued. Off air, Queue lines its tracks up and
    -- Play asks whether to start the station with it.
    if action == "play" then
        return SlashCommands.PlayAll(playlist.tracks, playlist.id)
    end
    return SlashCommands.QueueAll(playlist.tracks)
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
    elseif code == "full" then
        say(L.BOOTH_MSG_FULL, ns.Constants.STATION_LIMIT)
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
    elseif code == "signin" then
        say(L.BOOTH_HINT_GLOBAL_SIGNIN)
    elseif code == "noapp" then
        say(L.BOOTH_HINT_GLOBAL_NOAPP)
    end
end

--- Tunes in to the global station numbered `id`, and says so. Shared by
--- `/glp global` and the Global page.
function SlashCommands.TuneGlobal(id)
    local L = ns.L
    local Global = module("Global")
    local ok, why = Global:Tune(id)
    if not ok then
        if why == "noapp" then
            say(L.GLOBAL_EMPTY_NO_APP)
        else
            say(why == "onair" and L.CMD_MSG_TUNE_ON_AIR or L.CMD_MSG_TUNE_UNKNOWN)
        end
        return false
    end
    if Global:Claims(module("Station").KeyOf(ns.Constants.GLOBAL_ROOM, id)) then
        say(L.GLOBAL_MSG_TUNING)
    else
        local view = module("Station"):GetView()
        say(L.CMD_MSG_TUNED_TO, view.stationName, view.djName)
    end
    return true
end

--- Reports a global station to the website's keepers, after asking.
function SlashCommands.ReportGlobal(id, name)
    local L = ns.L
    ns.UI.Confirm(string.format(L.GLOBAL_CONFIRM_REPORT, name or "?"), function()
        if module("Global"):Report(id, "other") then
            say(L.GLOBAL_MSG_REPORTED)
        else
            say(L.GLOBAL_EMPTY_NO_APP)
        end
    end)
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
    -- The first song is a shipped one whenever there is one; a SoundCloud
    -- track is not played by the game and tells nothing about its sound.
    local track = module("Library"):List()[1]
    if not track or track.remote then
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

--- Tunes in to the station a player means (see Station:Find), and says so.
--- Shared by `/glp tune <number or name>` and the Stations page.
function SlashCommands.TuneTo(key)
    local L = ns.L
    local Station = module("Station")
    local ok, why = Station:TuneTo(key)
    if not ok then
        say(why == "onair" and L.CMD_MSG_TUNE_ON_AIR or L.CMD_MSG_TUNE_UNKNOWN)
        return false
    end
    local view = Station:GetView()
    say(L.CMD_MSG_TUNED_TO, view.stationName, view.djName)
    return true
end

--- Why a request could not be made, in words.
local REQUEST_ERRORS = {
    onair = "REQUEST_ERR_ONAIR",
    nostation = "REQUEST_ERR_NOSTATION",
    closed = "REQUEST_ERR_CLOSED",
    notatrack = "REQUEST_ERR_NOTATRACK",
}

--- Asks the DJ of the station heard here for the SoundCloud track at the
--- link `text`, and says how it went. Shared by `/glp request` and the
--- Music page's Request button. `done(ok)` is called once it is sent or has
--- failed.
function SlashCommands.Request(text, done)
    local L = ns.L
    done = done or function() end
    return module("Requests"):Ask(text, function(ok, result, asked)
        if ok then
            say(L.REQUEST_MSG_SENT, SlashCommands.TitleFrom(asked.title, asked.offset), result.djName)
        elseif REQUEST_ERRORS[result] then
            say(L[REQUEST_ERRORS[result]])
        else
            say(SlashCommands.SoundCloudError(result))
        end
        done(ok)
    end)
end

--- Asks the DJ of the station heard here for a SoundCloud track that is
--- already known (a row of the Music page: see Requests:AskTrack), and
--- says how it went.
function SlashCommands.RequestTrack(track)
    local L = ns.L
    local ok, result, asked = module("Requests"):AskTrack(track)
    if ok then
        say(L.REQUEST_MSG_SENT, asked.title, result.djName)
    else
        say(L[REQUEST_ERRORS[result] or "REQUEST_ERR_NOTATRACK"])
    end
    return ok
end

--- Why a vote to skip could not be cast, in words.
local VOTE_ERRORS = {
    onair = "VOTE_ERR_ONAIR",
    tunedout = "REQUEST_ERR_NOSTATION",
    off = "VOTE_ERR_OFF",
    nosong = "VOTE_ERR_NOSONG",
    voted = "VOTE_ERR_VOTED",
}

--- Votes to skip the song that is on, and says how it went. Shared by
--- `/glp vote` and the Vote to skip buttons.
function SlashCommands.Vote()
    local Station = module("Station")
    local ok, why = Station:Vote()
    if not ok then
        say(ns.L[VOTE_ERRORS[why] or "VOTE_ERR_NOSONG"])
        return false
    end
    local view = Station:GetView()
    say(ns.L.CMD_MSG_VOTED, (view.votes or 0) + 1, math.max(view.voteOf or 0, 1))
    return true
end

--- The DJ answers a request (see Requests:Answer), and says why when that
--- did not work. Shared by the Requests list on Now Playing.
function SlashCommands.AnswerRequest(requesterKey, outcome)
    local ok, why = module("Requests"):Answer(requesterKey, outcome)
    if ok then
        return true
    end
    if why == "cratefull" then
        say(ns.L.SC_MSG_FULL)
        return false
    end
    return SlashCommands.BoothResult(false, why)
end

--- Closes somebody's guild station (officers), and says why when it could
--- not. Shared by the Stations page's End button.
function SlashCommands.CloseStation(key)
    local L = ns.L
    local ok, why = module("Station"):Close(key)
    if ok then
        return true
    end
    say(why == "rank" and L.CMD_MSG_CLOSE_RANK or L.CMD_MSG_TUNE_UNKNOWN)
    return false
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
    say(L.CMD_MSG_STATION_NAME, view.stationName)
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
    elseif argument ~= "" then
        -- A station: its number on the /glp stations list, or its name.
        local key, why = Station:Find(argument)
        if key then
            SlashCommands.TuneTo(key)
        else
            say(why == "several" and ns.L.CMD_MSG_TUNE_SEVERAL or ns.L.CMD_MSG_TUNE_UNKNOWN)
        end
        return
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

define("stations", "HELP_STATIONS", function()
    local L = ns.L
    local list = module("Station"):GetStations()
    if #list == 0 then
        say(L.CMD_MSG_NO_STATIONS)
    else
        say(L.CMD_MSG_STATIONS, #list)
        for index, station in ipairs(list) do
            local song = station.track and station.track.title or (station.trackId and L.NOW_UNKNOWN_SONG)
            local text = string.format(L.CMD_MSG_STATION_ROW, index, station.name, station.djName, station.listeners)
            if station.room == "party" then
                text = text .. L.CMD_MSG_STATION_PARTY
            end
            if song then
                text = text .. ": " .. song
            end
            if station.tuned then
                text = text .. L.CMD_MSG_STATION_HEARD
            end
            Compat.Print("  " .. text)
        end
        say(L.CMD_MSG_STATIONS_HINT)
    end
    -- Copies of 0.3 and older hear none of it: name them, so that a DJ knows
    -- who to tell about the update.
    local old = module("Comm"):GetOldCopies()
    if #old > 0 then
        local names = {}
        for index, copy in ipairs(old) do
            names[index] = string.format("%s (%s)", copy.name, copy.version)
        end
        say(L.CMD_MSG_OLD_COPIES, table.concat(names, ", "))
    end
end)

define("station", "HELP_STATION", function(argument)
    local L = ns.L
    local Booth = module("Booth")
    local first, rest = argument:match("^(%S*)%s*(.-)$")
    if (first or ""):lower() ~= "name" then
        say(L.CMD_MSG_STATION_USAGE)
        say(L.CMD_MSG_STATION_NAMED, Booth:GetStationName())
        return
    end
    say(L.CMD_MSG_STATION_NAMED, Booth:SetStationName(rest))
end)

define("request", "HELP_REQUEST", function(argument)
    if Util.Trim(argument) == "" then
        say(ns.L.CMD_MSG_REQUEST_USAGE)
        return
    end
    if SlashCommands.Request(argument) then
        say(ns.L.SC_MSG_WORKING)
    end
end)

--- Why a co-DJ could not be named, in words.
local CREW_ERRORS = {
    offair = "BOOTH_MSG_NOT_ON_AIR",
    self = "CREW_ERR_UNKNOWN",
    listener = "CREW_ERR_LISTENER",
    rank = "CREW_ERR_RANK",
    already = "CREW_ERR_ALREADY",
    full = "CREW_ERR_FULL",
}

--- Makes a listener a co-DJ, or (`remove`) no longer one, and says how it
--- went. Shared by `/glp codj` and the Stations page.
function SlashCommands.SetCoDJ(key, remove)
    local L = ns.L
    local Crew = module("Crew")
    local name = module("Roster"):Display(key)
    if remove then
        if Crew:Remove(key) then
            say(L.CMD_MSG_CODJ_REMOVED, name)
            return true
        end
        say(L.CREW_ERR_UNKNOWN)
        return false
    end
    local ok, why = Crew:Add(key)
    if ok then
        say(L.CMD_MSG_CODJ_ADDED, name, #Crew:GetList(), ns.Constants.CREW_LIMIT)
        return true
    end
    say(L[CREW_ERRORS[why] or "CREW_ERR_UNKNOWN"], ns.Constants.CREW_LIMIT)
    return false
end

define("codj", "HELP_CODJ", function(argument)
    local L = ns.L
    local Crew = module("Crew")
    local first, rest = argument:match("^(%S*)%s*(.-)$")
    local remove = (first or ""):lower() == "remove"
    local name = remove and rest or argument
    if Util.Trim(name) == "" then
        local list = Crew:GetList()
        if #list == 0 then
            say(L.CMD_MSG_CODJ_NONE)
            return
        end
        local names = {}
        for index, key in ipairs(list) do
            names[index] = module("Roster"):Display(key)
        end
        say(L.CMD_MSG_CODJ_LIST, table.concat(names, ", "))
        return
    end
    local key, why = Crew:Find(name)
    if not key then
        say(why == "several" and L.CREW_ERR_SEVERAL or L.CREW_ERR_UNKNOWN)
        return
    end
    SlashCommands.SetCoDJ(key, remove)
end)

define("vote", "HELP_VOTE", function()
    SlashCommands.Vote()
end)

define("requests", "HELP_REQUESTS", function(argument)
    local L = ns.L
    argument = argument:lower()
    if argument == "on" or argument == "off" then
        ns.Settings:Set("takeRequests", argument == "on")
        say(argument == "on" and L.CMD_MSG_REQUESTS_ON or L.CMD_MSG_REQUESTS_OFF)
        return
    end
    if module("Booth"):IsOnAir() or not module("Crew"):IsCoDJ() then
        -- A co-DJ answers the host's requests: their own setting is beside
        -- the point.
        say(ns.Settings:Get("takeRequests") and L.CMD_MSG_REQUESTS_ON or L.CMD_MSG_REQUESTS_OFF)
    end
    local list = module("Requests"):GetPending()
    if #list == 0 then
        say(L.CMD_MSG_REQUESTS_NONE)
        return
    end
    say(L.CMD_MSG_REQUESTS, #list)
    for index, request in ipairs(list) do
        Compat.Print(string.format("  %d. %s (%s)", index, request.title, request.name))
    end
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
    elseif room == "party" or room == "guild" or room == "global" then
        -- The window's "Play for" follows what was asked for here.
        if not module("Booth"):IsOnAir() then
            ns.Settings:Set("djRoom", room)
        end
        SlashCommands.ToggleAir(room)
    else
        say(ns.L.CMD_MSG_DJ_USAGE)
    end
end)

--- Asks the companion app to open SoundCloud's sign-in page, and says how
--- it went. Shared by `/glp sc signin` and every Sign in button. Returns
--- whether the app was asked.
function SlashCommands.SignIn()
    local L = ns.L
    local asked, why = module("Companion"):SignIn()
    if asked then
        say(L.SC_MSG_SIGNING_IN)
    else
        say(why == "unavailable" and L.SC_SIGNIN_UNAVAILABLE or L.SC_ERR_NOCOMPANION)
    end
    return asked
end

--- Posts the invitation to listen in the player's guild chat ("guild") or
--- their group's ("party"), and says how it went. With no target, the chat
--- of the room their station plays for, else the guild's, else the group's.
--- Shared by `/glp invite` and the My station page's buttons.
function SlashCommands.Invite(target)
    local L = ns.L
    local Invite = module("Invite")
    target = target or Invite:DefaultTarget()
    if not target then
        say(L.INVITE_ERR_NOWHERE)
        return false
    end
    local ok, why, wait = Invite:Post(target)
    if ok then
        say(target == "guild" and L.INVITE_MSG_POSTED_GUILD or L.INVITE_MSG_POSTED_PARTY)
        return true
    end
    if why == "noguild" then
        say(L.BOOTH_MSG_NO_GUILD)
    elseif why == "nogroup" then
        say(L.BOOTH_MSG_NO_GROUP)
    elseif why == "wait" then
        say(L.INVITE_ERR_WAIT, wait)
    elseif why == "lockdown" then
        say(L.INVITE_ERR_LOCKDOWN)
    else
        say(L.INVITE_ERR_FAILED)
    end
    return false
end

define("invite", "HELP_INVITE", function(argument)
    local target = argument:lower()
    if target == "" then
        SlashCommands.Invite()
    elseif target == "guild" or target == "party" or target == "raid" or target == "group" then
        SlashCommands.Invite(target == "guild" and "guild" or "party")
    else
        say(ns.L.CMD_MSG_INVITE_USAGE)
    end
end)

--- Prints the list of global stations.
local function sayGlobal()
    local L = ns.L
    local Global = module("Global")
    local state = Global:GetListState()
    if state == "none" then
        say(L.GLOBAL_EMPTY_NO_APP)
        return
    end
    local list = Global:GetList()
    if #list == 0 then
        say(state == "failed" and L.GLOBAL_EMPTY_FAILED or L.GLOBAL_EMPTY)
        return
    end
    say(L.CMD_MSG_GLOBAL, #list)
    for index, item in ipairs(list) do
        local text = string.format(L.CMD_MSG_STATION_ROW, index, item.name, item.dj or "?", item.listeners or 0)
        if item.title and item.title ~= "" then
            text = text .. ": " .. item.title
        end
        if item.tuned then
            text = text .. L.CMD_MSG_STATION_HEARD
        end
        Compat.Print("  " .. text)
    end
    say(L.CMD_MSG_GLOBAL_HINT)
end

define("global", "HELP_GLOBAL", function(argument)
    local L = ns.L
    local Global = module("Global")
    local first, rest = argument:match("^(%S*)%s*(.-)$")
    first = (first or ""):lower()
    if first == "" then
        if not Global:IsAvailable() then
            say(L.GLOBAL_EMPTY_NO_APP)
            return
        end
        if Global:Refresh(nil, sayGlobal) then
            say(L.GLOBAL_EMPTY_LOADING)
        else
            sayGlobal() -- a list is on its way already: what is known now
        end
        return
    end
    if first == "auto" then
        -- Whether the busiest global station is picked for the player when
        -- nothing is on air in their party and guild.
        local word = rest:lower()
        if word == "on" or word == "off" then
            ns.Settings:Set("autoGlobal", word == "on")
        end
        say(ns.Settings:Get("autoGlobal") and L.CMD_MSG_GLOBAL_AUTO_ON or L.CMD_MSG_GLOBAL_AUTO_OFF)
        if word ~= "on" and word ~= "off" then
            say(L.CMD_MSG_GLOBAL_AUTO_USAGE)
        end
        return
    end
    local reporting = first == "report"
    local id, why = Global:Find(reporting and rest or argument)
    if not id then
        say(why == "several" and L.CMD_MSG_GLOBAL_SEVERAL or L.CMD_MSG_GLOBAL_UNKNOWN)
        return
    end
    if reporting then
        if Global:Report(id, "other") then
            say(L.GLOBAL_MSG_REPORTED)
        end
        return
    end
    SlashCommands.TuneGlobal(id)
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
            SlashCommands.PlaySong(track.id, position)
        end
        return
    end
    local track = findSong(argument)
    if track then
        SlashCommands.PlaySong(track.id)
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
    if track then
        SlashCommands.QueueSong(track.id)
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
    if wanted == "likes" then
        -- The player's SoundCloud likes, through the companion app.
        return module("Likes"):Use()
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

local FIGHT_NAMES = { off = "FIGHT_OFF", boss = "FIGHT_BOSS", combat = "FIGHT_COMBAT" }

--- Says what the DJ's fight music is.
local function sayFight()
    local L = ns.L
    local playlist = module("Library"):GetPlaylist(ns.Settings:Get("fightPlaylist"))
    say(
        L.CMD_MSG_FIGHT,
        L[FIGHT_NAMES[ns.Settings:Get("fightMode")]],
        playlist and playlist.name or L.FIGHT_PLAYLIST_NONE
    )
end

define("fight", "HELP_FIGHT", function(argument)
    local L = ns.L
    local first, rest = argument:match("^(%S*)%s*(.-)$")
    first = (first or ""):lower()
    if first == "playlist" then
        local wanted = Util.Trim(rest):lower()
        for index, playlist in ipairs(module("Library"):GetPlaylists()) do
            if wanted == tostring(index) or wanted == playlist.name:lower() then
                ns.Settings:Set("fightPlaylist", playlist.id)
                sayFight()
                return
            end
        end
        if wanted == "none" or wanted == "0" then
            ns.Settings:Set("fightPlaylist", 0)
            sayFight()
            return
        end
        say(L.CMD_MSG_PLAYLIST_UNKNOWN)
        return
    end
    if FIGHT_NAMES[first] then
        ns.Settings:Set("fightMode", first)
    elseif first ~= "" then
        say(L.HELP_FIGHT)
        return
    end
    sayFight()
    if
        ns.Settings:Get("fightMode") ~= "off" and not module("Library"):GetPlaylist(ns.Settings:Get("fightPlaylist"))
    then
        say(L.CMD_MSG_FIGHT_NO_PLAYLIST)
    end
end)

define("gap", "HELP_GAP", function(argument)
    setSeconds("songGap", argument, ns.Constants.MAX_SONG_GAP, ns.L.CMD_MSG_GAP)
end)

define("lead", "HELP_LEAD", function(argument)
    setSeconds("leadTime", argument, ns.Constants.MAX_LEAD_TIME, ns.L.CMD_MSG_LEAD)
end)

define("crossfade", "HELP_CROSSFADE", function(argument)
    setSeconds("crossfade", argument, ns.Constants.MAX_CROSSFADE, ns.L.CMD_MSG_CROSSFADE)
end)

define("sc", "HELP_SC", function(argument)
    local L = ns.L
    local Companion = module("Companion")
    local first, rest = argument:match("^(%S*)%s*(.-)$")
    first = (first or ""):lower()
    if first == "signin" then
        SlashCommands.SignIn()
        return
    elseif first == "signout" then
        if not Companion:SignOut() then
            say(L.SC_ERR_NOCOMPANION)
        end
        return
    end
    local action, link = "play", argument
    if first == "queue" or first == "save" or first == "play" then
        action, link = first, rest
    end
    if Util.Trim(link) == "" then
        say(L.CMD_MSG_SC_USAGE)
        return
    end
    if SlashCommands.UseLink(link, action) then
        say(L.SC_MSG_WORKING)
    end
end)

define("app", "HELP_APP", function()
    ns.UI:ShowAppLink()
end)

define("setup", "HELP_SETUP", function()
    ns.UI:ShowWelcome()
end)

define("volume", "HELP_VOLUME", function(argument)
    local L = ns.L
    local Settings = ns.Settings
    argument = argument:lower()
    if argument == "mute" then
        Settings:Set("muted", true)
    elseif argument == "unmute" then
        Settings:Set("muted", false)
    elseif argument ~= "" then
        local value = Util.IsDigits(argument, 3) and tonumber(argument) or nil
        if not value or not Settings:Set("volume", value) then
            say(L.CMD_MSG_VOLUME_USAGE)
            return
        end
    end
    say(L.CMD_MSG_VOLUME, Settings:Get("volume"), Settings:Get("muted") and L.CMD_MSG_VOLUME_MUTED or "")
end)

define("skip", "HELP_SKIP", function()
    if not module("Booth"):IsOnAir() and module("Crew"):IsCoDJ() then
        SlashCommands.Vote() -- a co-DJ's skip: a vote that decides
        return
    end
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
