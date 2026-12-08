-- Fight music (docs/STATIONS.md phase F): a DJ gives their station a fight
-- playlist for boss fights or any combat; each listener's own game plays it
-- while that listener fights (chat is locked then, so the DJ cannot start
-- it), and goes back to the station, which played on meanwhile.

local T = require("framework")
local H = require("helpers")
local App = require("mocks.app")

local BASE = 1000000000000

local function current(ctx)
    return ctx:Module("Player"):GetCurrent()
end

local function playing(ctx)
    local now = current(ctx)
    return now and now.trackId or nil
end

local function inFight(ctx)
    local now = current(ctx)
    return now ~= nil and now.key:sub(1, 6) == "fight:"
end

local function fight(ctx)
    return ctx:Module("Fight")
end

local function view(ctx)
    return ctx:Module("Station"):GetView()
end

--- Olive is on air playing song 1 (101 s) with fight music (`mode`, from
--- `playlist`: 3 is "Fight night", song 2; 1 is "Calm", songs 5 and 1). Mo
--- and Pat listen; both may DJ. `extra` adds to a player's options, by name.
local function station(mode, playlist, extra)
    local specs = {
        { name = "Olive", realm = "Officer", rankIndex = 1 },
        { name = "Mo", realm = "Member", rankIndex = 1 },
        { name = "Pat", realm = "Plain", rankIndex = 1 },
    }
    for _, spec in ipairs(specs) do
        for key, value in pairs((extra or {})[spec.name] or {}) do
            spec[key] = value
        end
    end
    local net = H.Network(specs)
    net:Advance(1)
    T.equal(net.Olive:Module("Booth"):Request(), "checking")
    net:Advance(4.5)
    net.Olive:Module("Booth"):Play(1)
    net.Olive.ns.Settings:Set("fightPlaylist", playlist or 3)
    net.Olive.ns.Settings:Set("fightMode", mode or "boss")
    net:Advance(8)
    return net
end

local function fire(net, event, ...)
    for _, name in ipairs({ ... }) do
        net[name].wow:Fire(event)
    end
end

T.describe("Fight music: the host's word", function()
    T.it("tells the room on a change, with heartbeats and in answers; only the host is believed", function()
        local net = station("boss", 1)
        local sent = net.Olive:LastSent("F")
        T.same({ sent.mode, sent.tracks }, { 1, "5:31,1:101" })
        local known = net.Mo:Module("Station"):GetSession().fight
        T.same(known, { mode = 1, songs = { { track = 5, duration = 31 }, { track = 1, duration = 101 } } })
        -- Somebody else's word about Olive's station is not taken.
        net.Pat
            :Module("Comm")
            :SendFight(net.Olive:Module("Booth").station, 2, { { track = 2, duration = 60 } }, "guild")
        net:Advance(1)
        T.equal(net.Mo:Module("Station"):GetSession().fight.mode, 1)
        -- Every fourth heartbeat repeats it.
        net.Olive:ClearSent()
        net:Advance(121)
        T.truthy(net.Olive:LastSent("F"), "repeated")
        -- And it answers a question.
        net.Olive:ClearSent()
        net.Pat:Module("Station"):Query(true)
        net:Advance(3)
        T.truthy(net.Olive:LastSent("F"))
        -- Switched off: the room hears so.
        net.Olive.ns.Settings:Set("fightMode", "off")
        net:Advance(2)
        T.same({ net.Olive:LastSent("F").mode, net.Olive:LastSent("F").tracks }, { 0, "" })
        T.equal(net.Mo:Module("Station"):GetSession().fight.mode, 0)
        net:AssertNoErrors()
    end)

    T.it("says nothing for a station that never had fight music", function()
        local net = station("off")
        net.Olive.ns.Settings:Set("fightPlaylist", 1)
        net:Advance(130)
        T.isNil(net.Olive:LastSent("F"))
        net:AssertNoErrors()
    end)

    T.it("is set with /glp fight and on the Settings page", function()
        local net = station("off", 0)
        local Settings = net.Olive.ns.Settings
        net.Olive:Slash("fight combat")
        T.truthy(net.Olive:Said("Pick a fight playlist too"))
        net.Olive:Slash("fight playlist fight night")
        T.same({ Settings:Get("fightMode"), Settings:Get("fightPlaylist") }, { "combat", 3 })
        T.truthy(net.Olive:Said("Fight music: Any combat, playlist: Fight night"))
        net.Olive:Slash("fight playlist nonsense")
        T.truthy(net.Olive:Said("No such playlist"))
        net.Olive:Slash("fight off")
        T.equal(Settings:Get("fightMode"), "off")
        net.Olive.ns.UI:ShowPage("settings")
        local page = net.Olive.ns.UI.window.pages.settings
        local options = page.fightPlaylist.button:GetOptions()
        T.same({ options[1].text, options[2].text, options[3].text }, { "None", "Calm", "Fight night" })
        page.fightPlaylist:Choose(1)
        page.fightMode:Choose("boss")
        T.same({ Settings:Get("fightMode"), Settings:Get("fightPlaylist") }, { "boss", 1 })
        net:AssertNoErrors()
    end)
end)

T.describe("Fight music: in a fight", function()
    T.it("starts on a boss fight at the next whole realm second, the same for everyone, and goes back after", function()
        local net = station("boss")
        fire(net, "ENCOUNTER_START", "Mo", "Pat")
        local mo, pat = fight(net.Mo).active, fight(net.Pat).active
        T.truthy(mo and pat)
        T.equal(mo.startAt, pat.startAt, "lined up")
        T.equal(mo.startAt, math.floor(mo.startAt))
        T.truthy(mo.startAt > net.Mo:Module("Clock"):Now() and mo.startAt <= net.Mo:Module("Clock"):Now() + 1)
        net:Advance(1.25)
        for _, name in ipairs({ "Mo", "Pat" }) do
            T.equal(playing(net[name]), 2, name)
            T.truthy(inFight(net[name]), name)
        end
        T.equal(current(net.Mo).key, current(net.Pat).key)
        T.equal(playing(net.Olive), 1, "the DJ, not in the fight, hears the station")
        T.truthy(view(net.Mo).fight)
        T.equal(view(net.Mo).trackId, 2)
        fire(net, "ENCOUNTER_END", "Mo", "Pat")
        T.falsy(fight(net.Mo).active)
        net:Advance(11) -- in at the station's next join point
        for _, name in ipairs({ "Mo", "Pat" }) do
            T.equal(playing(net[name]), 1, name)
            T.falsy(inFight(net[name]), name)
        end
        T.falsy(view(net.Mo).fight)
        net:AssertNoErrors()
    end)

    T.it("never reads what the events carry", function()
        local net = station("boss")
        local secret = H.Secret("number")
        net.Mo.wow:Fire("ENCOUNTER_START", secret, H.Secret("string"), secret, secret)
        net:Advance(1.25)
        T.truthy(inFight(net.Mo))
        net.Mo.wow:Fire("PLAYER_REGEN_ENABLED", secret)
        net.Mo.wow:Fire("ENCOUNTER_END", secret, H.Secret("string"), secret, secret, secret)
        T.falsy(fight(net.Mo).active)
        local source = H.ReadFile(H.ADDON_DIR .. "/Core/Bootstrap.lua")
        local events = { "ENCOUNTER_START", "ENCOUNTER_END", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED" }
        for _, event in ipairs(events) do
            T.truthy(source:find("function handlers." .. event .. "()", 1, true), event .. " takes no arguments")
        end
        net:AssertNoErrors()
    end)

    T.it("on boss fights only, ignores other combat", function()
        local net = station("boss")
        fire(net, "PLAYER_REGEN_DISABLED", "Mo")
        net:Advance(20)
        T.falsy(fight(net.Mo).active)
        T.equal(playing(net.Mo), 1)
        net:AssertNoErrors()
    end)

    T.it("on any combat, starts after five seconds in combat, and stops ten seconds after it", function()
        local net = station("combat")
        fire(net, "PLAYER_REGEN_DISABLED", "Mo")
        net:Advance(3)
        fire(net, "PLAYER_REGEN_ENABLED", "Mo")
        net:Advance(5)
        T.falsy(fight(net.Mo).active, "too short")
        fire(net, "PLAYER_REGEN_DISABLED", "Mo")
        net:Advance(4.5)
        T.falsy(fight(net.Mo).active)
        net:Advance(1)
        T.truthy(fight(net.Mo).active)
        net:Advance(1)
        T.equal(playing(net.Mo), 2)
        fire(net, "PLAYER_REGEN_ENABLED", "Mo")
        net:Advance(6)
        fire(net, "PLAYER_REGEN_DISABLED", "Mo") -- the next pack
        net:Advance(3)
        fire(net, "PLAYER_REGEN_ENABLED", "Mo")
        net:Advance(9)
        T.truthy(fight(net.Mo).active, "ten seconds after the last combat")
        T.truthy(inFight(net.Mo))
        net:Advance(1.5)
        T.falsy(fight(net.Mo).active)
        -- A boss starts it at once, and out of combat while the boss is on
        -- it goes on.
        fire(net, "ENCOUNTER_START", "Mo")
        T.truthy(fight(net.Mo).active)
        fire(net, "PLAYER_REGEN_DISABLED", "Mo")
        net:Advance(2)
        fire(net, "PLAYER_REGEN_ENABLED", "Mo")
        net:Advance(15)
        T.truthy(fight(net.Mo).active, "the encounter is running")
        fire(net, "ENCOUNTER_END", "Mo")
        net:Advance(9)
        T.truthy(fight(net.Mo).active)
        net:Advance(1.5)
        T.falsy(fight(net.Mo).active)
        net:AssertNoErrors()
    end)

    T.it("plays the fight songs in order, over and over", function()
        local net = station("boss", 1) -- song 5 (31 s), then song 1 (101 s)
        fire(net, "ENCOUNTER_START", "Mo")
        local startAt = fight(net.Mo).active.startAt
        local function at(seconds)
            net:Advance(startAt + seconds - net.Mo:Module("Clock"):Now())
            return playing(net.Mo), current(net.Mo).key
        end
        T.same({ at(1) }, { 5, "fight:5:" .. startAt })
        T.same({ at(34) }, { 1, "fight:1:" .. (startAt + 32) })
        T.same({ at(135) }, { 5, "fight:5:" .. (startAt + 134) }, "and round again")
        T.truthy(view(net.Mo).fight)
        net:AssertNoErrors()
    end)

    T.it("plays the DJ's own fight music to the DJ, while the station goes on for the others", function()
        local net = station("boss")
        local booth = net.Olive:Module("Booth")
        fire(net, "ENCOUNTER_START", "Olive")
        net:Advance(1.25)
        T.equal(playing(net.Olive), 2)
        T.equal(booth.track, 1, "the station's programme is untouched")
        T.equal(playing(net.Mo), 1)
        net.Olive:ClearSent()
        net:Advance(31)
        T.truthy(net.Olive:LastSent("S"), "the heartbeat goes on")
        T.equal(view(net.Olive).stationName, "Olive's Station")
        net:AssertNoErrors()
    end)

    T.it("shows Fight music on Now Playing and in the mini player", function()
        local net = station("boss")
        net.Mo.ns.UI:ShowPage("now")
        fire(net, "ENCOUNTER_START", "Mo")
        net:Advance(1.5)
        local page = net.Mo.ns.UI.window.pages.now
        T.equal(page.now.status:GetText(), "Fight music: Olive's Station")
        T.equal(page.now.title:GetText(), "Song Two")
        T.contains(net.Mo.ns.UI.Mini.frame.song:GetText(), "Fight music")
        T.contains(net.Mo.ns.UI.Mini.frame.song:GetText(), "Song Two")
        fire(net, "ENCOUNTER_END", "Mo")
        net:Advance(0.5)
        T.equal(page.now.status:GetText(), "On air: Olive's Station (Olive Officer)")
        net:AssertNoErrors()
    end)
end)

T.describe("Fight music: SoundCloud and what cannot play", function()
    --- Olive's fight playlist is a saved SoundCloud playlist of one track.
    local function soundcloud(extra)
        local net = station("off", 0, extra)
        local Library = net.Olive:Module("Library")
        local track = assert(Library:AddRemote(111, "Boss Theme", "", 90))
        local playlist = assert(Library:SavePlaylist("Boss", { track }))
        net.Olive.ns.Settings:Set("fightPlaylist", playlist.id)
        net.Olive.ns.Settings:Set("fightMode", "boss")
        net:Advance(2)
        return net
    end

    T.it("hands SoundCloud fight songs to the companion app, then the station's again", function()
        local net = soundcloud({ Mo = { helpers = true } })
        local app = App.new(net.Mo.wow)
        app:Start()
        net:Advance(5)
        T.isNil(App.ReadState(assert(app:Last(0x03))).current, "a built-in song is on")
        fire(net, "ENCOUNTER_START", "Mo")
        local startAt = fight(net.Mo).active.startAt
        net:Advance(1.5)
        local state = App.ReadState(assert(app:Last(0x03)))
        T.same({ state.current.track, state.current.startAtMs }, { 111, startAt * 1000 })
        T.equal(state.next.track, 111, "round again after it")
        T.equal(state.next.startAtMs, (startAt + 91) * 1000)
        T.equal(playing(net.Mo), BASE + 111)
        fire(net, "ENCOUNTER_END", "Mo")
        net:Advance(1)
        T.isNil(App.ReadState(assert(app:Last(0x03))).current, "the station's built-in song again")
        net:AssertNoErrors()
    end)

    T.it("leaves SoundCloud songs out without the app, and keeps the station when nothing is left", function()
        local net = soundcloud()
        fire(net, "ENCOUNTER_START", "Pat")
        T.falsy(fight(net.Pat).active)
        T.equal(fight(net.Pat).counters.nothing, 1)
        net:Advance(2)
        T.equal(playing(net.Pat), 1)
        net:AssertNoErrors()
    end)

    T.it("lets a player keep the station in a fight", function()
        local net = station("boss")
        net.Mo.ns.Settings:Set("playFightMusic", false)
        fire(net, "ENCOUNTER_START", "Mo")
        T.falsy(fight(net.Mo).active)
        fire(net, "ENCOUNTER_END", "Mo")
        net.Mo.ns.Settings:Set("playFightMusic", true)
        fire(net, "ENCOUNTER_START", "Mo")
        net:Advance(1.5)
        T.truthy(inFight(net.Mo))
        net.Mo.ns.Settings:Set("playFightMusic", false)
        T.falsy(fight(net.Mo).active, "switched off mid-fight")
        net:Advance(11)
        T.equal(playing(net.Mo), 1)
        net:AssertNoErrors()
    end)
end)

T.describe("Fight music: when it ends otherwise", function()
    T.it("ends on tuning out, on going over to another station, and with the station", function()
        local net = station("boss")
        fire(net, "ENCOUNTER_START", "Mo", "Pat")
        net:Advance(1.5)
        net.Mo:Module("Station"):TuneOut()
        T.falsy(fight(net.Mo):IsActive())
        net.Mo:Module("Station"):TuneIn()
        net:Advance(11)
        T.equal(playing(net.Mo), 1, "the station, not the fight")

        -- Pat goes over to another station mid-fight.
        net.Mo:Module("Booth"):Request()
        net:Advance(4.5)
        net.Mo:Module("Booth"):Play(5)
        net:Advance(3)
        local other
        for _, entry in ipairs(net.Pat:Module("Station"):GetStations()) do
            if entry.djName == "Mo Member" then
                other = entry.key
            end
        end
        T.truthy(net.Pat:Module("Station"):TuneTo(other))
        net:Advance(1)
        T.falsy(fight(net.Pat):IsActive())
        T.falsy(view(net.Pat).fight)

        -- Back to Olive's station, in a fight again: the station ends.
        fire(net, "ENCOUNTER_START", "Pat")
        T.falsy(fight(net.Pat).active, "Mo's station has no fight music")
        net.Pat:Module("Station"):TuneTo(net.Olive:Module("Station"):GetSession().key)
        fire(net, "ENCOUNTER_END", "Pat")
        fire(net, "ENCOUNTER_START", "Pat")
        net:Advance(1.5)
        T.truthy(inFight(net.Pat))
        net.Olive:Module("Booth"):GoOffAir()
        net:Advance(1)
        T.falsy(fight(net.Pat):IsActive())
        T.falsy(inFight(net.Pat))
        net:AssertNoErrors()
    end)

    T.it("ends with a loading screen", function()
        local net = station("boss")
        fire(net, "ENCOUNTER_START", "Mo")
        net:Advance(1.5)
        fire(net, "LOADING_SCREEN_DISABLED", "Mo")
        T.falsy(fight(net.Mo).active)
        net:AssertNoErrors()
    end)
end)

T.describe("Fight music: a co-DJ takes over", function()
    T.it("keeps the old host's fight music until the new host says its own", function()
        local net = station("boss")
        T.truthy(net.Olive.ns.SlashCommands.SetCoDJ("Mo-Member"))
        net:Advance(1)
        local Send = net.Mo:Module("Fight").Send
        net.Mo:Module("Fight").Send = function() end -- not heard yet
        net.Olive:Module("Booth"):GoOffAir()
        net:Advance(3)
        T.equal(view(net.Pat).djName, "Mo Member")
        T.equal(net.Pat:Module("Station"):GetSession().fight.mode, 1, "kept")
        fire(net, "ENCOUNTER_START", "Pat")
        net:Advance(1.5)
        T.equal(playing(net.Pat), 2)
        fire(net, "ENCOUNTER_END", "Pat")
        -- Mo has none: says so.
        net.Mo:Module("Fight").Send = Send
        net.Mo:Module("Fight"):Send()
        net:Advance(1)
        T.equal(net.Pat:Module("Station"):GetSession().fight.mode, 0)
        fire(net, "ENCOUNTER_START", "Pat")
        T.falsy(fight(net.Pat).active)
        net:AssertNoErrors()
    end)

    T.it("has the new host send its own on taking over", function()
        local net = station("boss")
        T.truthy(net.Olive.ns.SlashCommands.SetCoDJ("Mo-Member"))
        net.Mo.ns.Settings:Set("fightPlaylist", 1)
        net.Mo.ns.Settings:Set("fightMode", "combat")
        net:Advance(1)
        net.Olive:Module("Booth"):GoOffAir()
        net:Advance(3)
        local fightOf = net.Pat:Module("Station"):GetSession().fight
        T.same({ fightOf.mode, #fightOf.songs }, { 2, 2 })
        net:AssertNoErrors()
    end)
end)
