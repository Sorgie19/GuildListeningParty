-- The global room (docs/GLOBAL.md), as the addon sees it: the companion app
-- carries it. The addon lists the global stations, tunes in to one the
-- player picks, and plays the player's own through the app. The app is
-- played by tests/mocks/app.lua.

local T = require("framework")
local H = require("helpers")
local App = require("mocks.app")

local BASE = 1000000000000
-- App 0.6.0. Flags: signed in to SoundCloud (1), sign-in set up (2), carries
-- the global room (4).
local HELLO_GLOBAL = string.char(0x81, 1, 0, 6, 0, 7)
local HELLO_SIGNED_OUT = string.char(0x81, 1, 0, 6, 0, 6)
local HELLO_OLD = string.char(0x81, 1, 0, 5, 0, 3)

--- A player with the companion app. Unless `options.auto`, no global
--- station is picked for them (the setting "autoGlobal" is off), so that a
--- test says itself what is asked of the app.
local function setup(options)
    options = options or {}
    options.helpers = true
    if options.player == nil then
        options.player = { name = "Dj", realm = "Tester", rankIndex = 0 }
    end
    if not options.auto then
        options.saved = options.saved or { schema = 2 }
        options.saved.settings = options.saved.settings or {}
        options.saved.settings.autoGlobal = false
    end
    local ctx = H.Boot(options)
    local app = App.new(ctx.wow, { hello = options.hello or HELLO_GLOBAL })
    app:Start()
    ctx.wow:Advance(5)
    return ctx, app
end

local function str(text)
    return string.char(#text) .. text
end

local function grecv(sender, dj, text)
    return string.char(0x87) .. str(sender) .. str(dj) .. text
end

local function gstatus(station, result, listeners)
    return string.char(0x88) .. App.Pack(station, 4) .. string.char(result) .. App.Pack(listeners, 2)
end

local function account(name)
    return string.char(0x85, 1) .. str(name)
end

--- The texts the app was handed for the global room (GSEND), of one type.
local function gsends(app, kind)
    local list = {}
    for _, message in ipairs(app:Received(0x14)) do
        local text = message:sub(2)
        if not kind or text:sub(3, 3) == kind then
            list[#list + 1] = text
        end
    end
    return list
end

--- The station the app was last told to follow.
local function following(app)
    local last = app:Last(0x15)
    return last and App.Unpack(last, 2, 4)
end

--- A global station's programme: a SoundCloud track that began 10 s ago.
local function programme(ctx, id, overrides)
    local now = math.floor(ctx.wow.time)
    local values = {
        station = id,
        track = BASE + 293,
        startAt = now - 10,
        duration = 200,
        name = "Late Night",
        version = "0.6.0",
        listeners = 4,
    }
    for key, value in pairs(overrides or {}) do
        values[key] = value
    end
    return ctx:StateText(values)
end

local function tuneIn(ctx, app, id)
    T.truthy(ctx:Module("Global"):Tune(id))
    ctx.wow:Advance(2)
    T.equal(following(app), id)
    app:Send(grecv("sc42", "Night Owl", programme(ctx, id)))
    app:Send(grecv("sc42", "Night Owl", "2;T;" .. id .. ";" .. (BASE + 293) .. ";Flickermood;Forss"))
    ctx.wow:Advance(5)
end

T.describe("Global stations: the app", function()
    T.it("carries the global room when its HELLO says so", function()
        local ctx = setup()
        T.truthy(ctx:Module("Global"):IsAvailable())
        T.truthy(ctx:Module("Roster"):HasRoom("global"))
        T.truthy(ctx:Module("Booth"):GetView().rooms.global)

        local old = setup({ hello = HELLO_OLD })
        local Global = old:Module("Global")
        T.falsy(Global:IsAvailable())
        T.falsy(old:Module("Booth"):GetView().rooms.global)
        T.same({ Global:Tune(1796000000) }, { false, "noapp" })
        T.equal(Global:GetListState(), "none")
    end)

    T.it("without the app there is no global room, and nothing is sent anywhere for it", function()
        local ctx = H.Boot({ helpers = true, player = { name = "Dj", realm = "Tester", rankIndex = 0 } })
        local Global = ctx:Module("Global")
        T.falsy(Global:IsAvailable())
        T.falsy(ctx:Module("Comm"):SendState({
            station = 1,
            rev = 1,
            track = 0,
            startAt = 0,
            duration = 0,
            next = 0,
            nextStartAt = 0,
            nextDuration = 0,
            flags = 0,
            version = "0.6.0",
        }, "global"))
        T.equal(#ctx:Sent(), 0)
        ctx:AssertNoErrors()
    end)
end)

T.describe("Global stations: listening", function()
    T.it("a station picked is followed by the app and heard as soon as its programme comes", function()
        local ctx, app = setup()
        local id = math.floor(ctx.wow.time) - 100
        tuneIn(ctx, app, id)
        local view = ctx:Module("Station"):GetView()
        T.same({ view.room, view.stationName, view.djName }, { "global", "Late Night", "Night Owl" })
        T.equal(view.track and view.track.title, "Flickermood")
        T.equal(ctx:Module("Roster"):Display("@sc42"), "Night Owl")
        -- The app plays it, at its time.
        local state = App.ReadState(app:Last(0x03))
        T.equal(state.current and state.current.track, 293)
        -- Listening is said to the app, not to the guild.
        ctx.wow:Advance(10)
        local listens = gsends(app, "L")
        T.truthy(#listens >= 1)
        T.truthy(listens[#listens]:find("^2;L;" .. id .. ";1;"))
        T.equal(#ctx:Sent("L"), 0)
        -- It counts as many listeners as the website says.
        local stations = ctx:Module("Station"):GetStations(true)
        T.equal(stations[1].listeners, 4)
        -- The guild's own list leaves it out: it has a page of its own.
        T.equal(#ctx:Module("Station"):GetStations(), 0)
        ctx:AssertNoErrors()
    end)

    T.it("a station keeps being heard while its DJ's programme keeps coming, and ends with its END", function()
        local ctx, app = setup()
        local id = math.floor(ctx.wow.time) - 100
        tuneIn(ctx, app, id)
        for _ = 1, 4 do
            app:Send(grecv("sc42", "Night Owl", programme(ctx, id)))
            ctx.wow:Advance(25)
        end
        T.equal(ctx:Module("Station"):GetView().room, "global")
        app:Send(grecv("sc42", "Night Owl", "2;E;" .. id .. ";2;off"))
        ctx.wow:Advance(3)
        T.falsy(ctx:Module("Station"):GetView().onAir)
        T.equal(following(app), 0)
        T.falsy(ctx:Module("Station"):Knows("global", id))
        ctx:AssertNoErrors()
    end)

    T.it("a global station nobody picked is neither heard nor kept", function()
        local ctx, app = setup()
        local id = math.floor(ctx.wow.time) - 50
        app:Send(grecv("sc7", "Stranger", programme(ctx, id)))
        ctx.wow:Advance(5)
        T.isNil(ctx:Module("Station"):GetSession())
        T.falsy(ctx:Module("Station"):Knows("global", id))
    end)

    T.it("a station that does not answer is given up, and the player is told", function()
        local ctx, app = setup()
        local Global = ctx:Module("Global")
        local id = math.floor(ctx.wow.time) - 100
        T.truthy(Global:Tune(id))
        ctx.wow:Advance(25)
        T.isNil(Global.pending)
        T.equal(following(app), 0)
        T.truthy(ctx:Said(ctx.ns.L.GLOBAL_MSG_NO_ANSWER))
    end)

    T.it("picking a guild station afterwards stops the following", function()
        local ctx, app = setup()
        local id = math.floor(ctx.wow.time) - 100
        tuneIn(ctx, app, id)
        local officer = { name = "Dee", realm = "Jay" }
        ctx.wow:AddGuildMember(officer, 1) -- an officer
        ctx:Module("Roster"):ScanRoster()
        ctx:AddonMessage(
            officer,
            ctx:StateText({
                station = math.floor(ctx.wow.time),
                track = 1,
                startAt = math.floor(ctx.wow.time) + 2,
                duration = 100,
            })
        )
        ctx.wow:Advance(5)
        local Station = ctx:Module("Station")
        local guildStation
        for _, station in ipairs(Station:GetStations()) do
            guildStation = station.key
        end
        T.truthy(guildStation)
        T.truthy(Station:TuneTo(guildStation))
        ctx.wow:Advance(2)
        T.equal(Station:GetView().room, "guild")
        T.equal(following(app), 0)
        T.falsy(Station:Knows("global", id))
        ctx:AssertNoErrors()
    end)

    T.it("only programmes, track names, the queue, fight music and END come from the global room", function()
        local ctx, app = setup()
        local id = math.floor(ctx.wow.time) - 100
        tuneIn(ctx, app, id)
        local Comm = ctx:Module("Comm")
        local before = Comm.counters.rejected.wrong_channel or 0
        app:Send(grecv("sc42", "Night Owl", "2;V;" .. id .. ";1:2"))
        app:Send(grecv("sc42", "Night Owl", "2;O;1;1796000000;Someone"))
        app:Send(grecv("sc42", "Night Owl", "2;Q;0.6.0"))
        ctx.wow:Advance(5)
        T.equal((Comm.counters.rejected.wrong_channel or 0) - before, 3)
        ctx:AssertNoErrors()
    end)

    T.it("the app going away ends the global room", function()
        local ctx, app = setup()
        local id = math.floor(ctx.wow.time) - 100
        tuneIn(ctx, app, id)
        app:Stop()
        ctx.wow:Advance(90)
        T.falsy(ctx:Module("Global"):IsAvailable())
        T.falsy(ctx:Module("Station"):Knows("global", id))
        ctx:AssertNoErrors()
    end)
end)

T.describe("Global stations: the list", function()
    local function answerList(ctx, app, body)
        local ask = app:Last(0x16)
        T.truthy(ask, "the list was asked for")
        app:Send(string.char(0x86, ask:byte(2), 0) .. body)
        ctx.wow:Advance(3)
    end

    local function line(id, listeners, dj, name, title)
        return table.concat({ "G", id, listeners, BASE + 293, 1796000000, 200, "sc" .. id, dj, name, title, "" }, "\t")
            .. "\n"
    end

    T.it("is asked of the app and kept, with what is heard here marked", function()
        local ctx, app = setup()
        local Global = ctx:Module("Global")
        T.truthy(Global:Refresh())
        ctx.wow:Advance(2)
        T.equal(Global:GetListState(), "loading")
        answerList(
            ctx,
            app,
            line(500, 9, "Night Owl", "Late Night", "Flickermood") .. line(400, 2, "Early Bird", "Morning", "")
        )
        T.equal(Global:GetListState(), "ok")
        local list = Global:GetList()
        T.equal(#list, 2)
        T.same(
            { list[1].name, list[1].dj, list[1].listeners, list[1].title },
            { "Late Night", "Night Owl", 9, "Flickermood" }
        )
        T.equal(list[2].key, "global:400")
        -- Found by number, by name and by DJ.
        T.equal(Global:Find("2"), 400)
        T.equal(Global:Find("late"), 500)
        T.equal(Global:Find("early bird"), 400)
        T.same({ Global:Find("nobody") }, { nil, "none" })
        ctx:AssertNoErrors()
    end)

    T.it("lines that are not stations are left out", function()
        local ctx, app = setup()
        local Global = ctx:Module("Global")
        Global:Refresh()
        ctx.wow:Advance(2)
        answerList(
            ctx,
            app,
            "G\tx\t1\t0\t0\t0\tsc1\ta\tb\tc\td\n"
                .. "G\t5\t1\t0\t0\t0\tAdannim-Lifebane\ta\tb\tc\td\n"
                .. "T\t293\t213\t0\tSong\tArtist\n"
                .. line(7, 1, "Fine", "Fine", "")
        )
        local list = Global:GetList()
        T.equal(#list, 1)
        T.equal(list[1].station, 7)
    end)

    T.it("/glp global lists them, tunes in by number and reports", function()
        local ctx, app = setup()
        ctx:Slash("global")
        ctx.wow:Advance(2)
        answerList(ctx, app, line(500, 9, "Night Owl", "Late Night", "Flickermood"))
        T.truthy(ctx:Said("Late Night"))
        ctx:Slash("global 1")
        ctx.wow:Advance(2)
        T.equal(following(app), 500)
        T.truthy(ctx:Said(ctx.ns.L.GLOBAL_MSG_TUNING))
        ctx:Slash("global report 1")
        ctx.wow:Advance(2)
        local report = app:Last(0x17)
        T.equal(App.Unpack(report, 2, 4), 500)
        T.equal(report:byte(6), 4)
        T.truthy(ctx:Said(ctx.ns.L.GLOBAL_MSG_REPORTED))
        ctx:AssertNoErrors()
    end)

    T.it("is kept fresh while the Stations page is open", function()
        local ctx, app = setup()
        local UI = ctx.ns.UI
        UI:ShowPage("stations")
        ctx.wow:Advance(2)
        local asked = #app:Received(0x16)
        T.truthy(asked >= 1)
        answerList(ctx, app, line(500, 9, "Night Owl", "Late Night", "Flickermood"))
        local page = UI:GetWindow().pages.stations
        T.equal(#page.stations.items, 1)
        ctx.wow:Advance(61)
        T.truthy(#app:Received(0x16) > asked)
        UI:GetWindow():Hide()
        local now = #app:Received(0x16)
        ctx.wow:Advance(130)
        T.equal(#app:Received(0x16), now)
        ctx:AssertNoErrors()
    end)
end)

T.describe("Global stations: picked for the player", function()
    local function line(id, listeners, dj, name)
        return table.concat({ "G", id, listeners, BASE + 293, 1796000000, 200, "sc" .. id, dj, name, "", "" }, "\t")
            .. "\n"
    end

    --- Answers the list the app was last asked for.
    local function answerList(ctx, app, body)
        local ask = assert(app:Last(0x16), "the list was asked for")
        app:Send(string.char(0x86, ask:byte(2), 0) .. body)
        ctx.wow:Advance(3)
    end

    --- The station numbered `id` says its programme.
    local function speak(ctx, app, id, name)
        app:Send(grecv("sc" .. id, "Night Owl", programme(ctx, id, { name = name or "Late Night" })))
        ctx.wow:Advance(3)
    end

    --- Lets time pass until the app is asked for the list again (the
    --- addon asks once a minute while the player hears nothing).
    local function untilAsked(ctx, app)
        local asked = #app:Received(0x16)
        for _ = 1, 70 do
            if #app:Received(0x16) > asked then
                return
            end
            ctx.wow:Advance(1)
        end
        error("the list was not asked for again", 2)
    end

    local function guildStation(ctx)
        local officer = { name = "Dee", realm = "Jay" }
        ctx.wow:AddGuildMember(officer, 1)
        ctx:Module("Roster"):ScanRoster()
        local id = math.floor(ctx.wow.time)
        ctx:AddonMessage(officer, ctx:StateText({ station = id, track = 1, startAt = id + 2, duration = 100 }))
        ctx.wow:Advance(3)
        return id
    end

    T.it("the busiest global station is heard when nothing is on air in the player's own rooms", function()
        local ctx, app = setup({ auto = true })
        T.truthy(app:Last(0x16), "the list is asked for without the player doing anything")
        answerList(ctx, app, line(500, 9, "Night Owl", "Late Night") .. line(400, 2, "Early Bird", "Morning"))
        T.equal(following(app), 500, "the first of the list: the website lists the busiest first")
        speak(ctx, app, 500)
        local Station = ctx:Module("Station")
        local view = Station:GetView()
        T.same({ view.room, view.stationName, view.status }, { "global", "Late Night", "playing" })
        T.falsy(view.chosen, "picked for the player, not by them")
        T.truthy(ctx:Said("Night Owl is on air"))
        -- While it plays, nothing else is asked for or picked.
        local asked = #app:Received(0x16)
        app:Send(grecv("sc500", "Night Owl", programme(ctx, 500)))
        ctx.wow:Advance(130)
        T.equal(#app:Received(0x16), asked)
        ctx:AssertNoErrors()
    end)

    T.it("a station of the player's guild takes over from it, and it comes back after", function()
        local ctx, app = setup({ auto = true })
        answerList(ctx, app, line(500, 9, "Night Owl", "Late Night"))
        speak(ctx, app, 500)
        local Station = ctx:Module("Station")
        T.equal(Station:GetView().room, "global")
        local id = guildStation(ctx)
        T.equal(Station:GetView().room, "guild", "the player's own rooms come first")
        T.equal(following(app), 0)
        T.falsy(Station:Knows("global", 500))
        -- The guild's station ends: back to the busiest global station.
        ctx:AddonMessage({ name = "Dee", realm = "Jay" }, ctx:Module("Comm").Encode("E", { station = id, rev = 9 }))
        ctx.wow:Advance(3)
        T.equal(following(app), 500)
        speak(ctx, app, 500)
        T.equal(Station:GetView().room, "global")
        -- And when that ends, with a list too old to go by, it is asked for anew.
        ctx.wow:Advance(20)
        local asked = #app:Received(0x16)
        app:Send(grecv("sc500", "Night Owl", "2;E;500;9;off"))
        ctx.wow:Advance(3)
        T.isNil(Station:GetSession())
        T.equal(#app:Received(0x16), asked + 1)
        ctx:AssertNoErrors()
    end)

    T.it("a global station the player picked themselves stays when their guild goes on air", function()
        local ctx, app = setup({ auto = true })
        answerList(ctx, app, line(500, 9, "Night Owl", "Late Night") .. line(400, 2, "Early Bird", "Morning"))
        speak(ctx, app, 500)
        T.truthy(ctx:Module("Global"):Tune(400))
        ctx.wow:Advance(2)
        speak(ctx, app, 400, "Morning")
        local Station = ctx:Module("Station")
        T.same({ Station:GetView().stationName, Station:GetView().chosen }, { "Morning", true })
        guildStation(ctx)
        T.equal(Station:GetView().stationName, "Morning", "a pick holds until that station ends")
        ctx:AssertNoErrors()
    end)

    T.it("a guild station that is on air already is heard instead", function()
        local ctx, app = setup({ auto = true })
        answerList(ctx, app, "")
        guildStation(ctx)
        local asked = #app:Received(0x16)
        ctx.wow:Advance(130)
        T.equal(ctx:Module("Station"):GetView().room, "guild")
        T.equal(#app:Received(0x16), asked, "the list is not asked for while a station is heard")
        ctx:AssertNoErrors()
    end)

    T.it("a guild station that comes on while the global one is on its way wins", function()
        local ctx, app = setup({ auto = true })
        answerList(ctx, app, line(500, 9, "Night Owl", "Late Night"))
        T.equal(following(app), 500)
        guildStation(ctx)
        speak(ctx, app, 500)
        local Station = ctx:Module("Station")
        T.equal(Station:GetView().room, "guild")
        T.equal(following(app), 0)
        T.falsy(Station:Knows("global", 500))
        ctx:AssertNoErrors()
    end)

    T.it("asks again every minute while nothing is heard, and passes over a station that stays silent", function()
        local ctx, app = setup({ auto = true })
        answerList(ctx, app, "")
        T.equal(following(app) or 0, 0, "an empty list: nothing to hear")
        untilAsked(ctx, app)
        answerList(ctx, app, line(500, 9, "Night Owl", "Late Night") .. line(400, 2, "Early Bird", "Morning"))
        T.equal(following(app), 500)
        ctx.wow:Advance(25) -- it never says its programme
        T.falsy(ctx:Said("did not answer"), "nothing the player did: nothing is said")
        T.equal(following(app), 0)
        untilAsked(ctx, app)
        answerList(ctx, app, line(500, 9, "Night Owl", "Late Night") .. line(400, 2, "Early Bird", "Morning"))
        T.equal(following(app), 400, "the next busiest")
        speak(ctx, app, 400, "Morning")
        T.equal(ctx:Module("Station"):GetView().stationName, "Morning")
        ctx:AssertNoErrors()
    end)

    T.it("picks nothing for somebody tuned out, on air, or who switched it off", function()
        local ctx, app = setup({ auto = true })
        answerList(ctx, app, "")
        local asked = #app:Received(0x16)
        ctx.ns.Settings:Set("tunedIn", false)
        ctx.wow:Advance(130)
        T.equal(#app:Received(0x16), asked, "tuned out")
        ctx.ns.Settings:Set("autoGlobal", false)
        ctx.ns.Settings:Set("tunedIn", true)
        ctx.wow:Advance(130)
        T.equal(#app:Received(0x16), asked, "switched off")
        ctx.ns.Settings:Set("autoGlobal", true)
        ctx.wow:Advance(2)
        T.equal(#app:Received(0x16), asked + 1, "switched on: asked at once")
        answerList(ctx, app, "")
        T.equal(ctx:Module("Booth"):Request(), "checking")
        ctx.wow:Advance(5)
        T.truthy(ctx:Module("Booth"):IsOnAir())
        asked = #app:Received(0x16)
        ctx.wow:Advance(130)
        T.equal(#app:Received(0x16), asked, "on air: the player hears their own station")
        ctx:AssertNoErrors()
    end)

    T.it("switching it off leaves the station that was picked for the player", function()
        local ctx, app = setup({ auto = true })
        answerList(ctx, app, line(500, 9, "Night Owl", "Late Night"))
        speak(ctx, app, 500)
        local Station = ctx:Module("Station")
        T.equal(Station:GetView().room, "global")
        ctx:Slash("global auto off")
        T.truthy(ctx:Said("No global station is picked for you any more"))
        ctx.wow:Advance(2)
        T.isNil(Station:GetSession())
        T.equal(following(app), 0)
        local asked = #app:Received(0x16)
        ctx.wow:Advance(130)
        T.equal(#app:Received(0x16), asked)
        -- One they picked themselves is theirs to keep.
        T.truthy(ctx:Module("Global"):Tune(500))
        ctx.wow:Advance(2)
        speak(ctx, app, 500)
        T.equal(Station:GetView().room, "global")
        ctx:Slash("global auto on")
        T.truthy(ctx:Said("the busiest global station is picked for you"))
        ctx:Slash("global auto off")
        T.equal(Station:GetView().room, "global", "a station the player picked stays")
        ctx:Slash("global auto")
        T.truthy(ctx:Said("/glp global auto on"))
        ctx:AssertNoErrors()
    end)

    T.it("has its switch under Settings, Listening", function()
        local ctx = setup({ auto = true })
        ctx.ns.UI:ShowPage("settings")
        ctx.wow:Advance(0.2)
        local page = ctx.ns.UI.window.pages.settings
        local found
        for _, entry in ipairs(page.controls) do
            if entry.label and entry.label:GetText() == "Pick the busiest global station for me" then
                found = entry
            end
        end
        T.truthy(found and found:IsVisible())
        found:GetScript("OnEnter")(found)
        found:GetScript("OnLeave")(found)
        found:Click()
        T.equal(ctx.ns.Settings:Get("autoGlobal"), false)
        ctx:AssertNoErrors()
    end)
end)

T.describe("Global stations: the DJ", function()
    local function onAirGlobal(ctx, app)
        app:Send(account("NightOwl"))
        ctx.wow:Advance(3)
        ctx.ns.Settings:Set("djRoom", "global")
        local Booth = ctx:Module("Booth")
        T.equal(Booth:GetRoom(), "global")
        T.equal(Booth:Request(), "started")
        ctx.wow:Advance(3)
        return Booth
    end

    T.it("goes on air at once, through the app, under their SoundCloud name", function()
        local ctx, app = setup()
        local Booth = onAirGlobal(ctx, app)
        T.truthy(Booth:IsOnAir())
        local states = gsends(app, "S")
        T.truthy(#states >= 1)
        local message = ctx:Module("Comm").Decode(states[#states])
        T.equal(message.name, "NightOwl's Station")
        T.equal(message.skip, 0)
        T.falsy(math.floor(message.flags / 2) % 2 == 1, "a global station takes no requests")
        T.equal(#ctx:Sent("S"), 0, "nothing on the guild channel")
        T.truthy(ctx:Said("NightOwl's Station"))

        local track = assert(ctx:Module("Library"):AddRemote(293, "Flickermood", "Forss", 213))
        Booth:Play(track.id)
        ctx.wow:Advance(5)
        local titles = gsends(app, "T")
        T.truthy(#titles >= 1)
        T.truthy(titles[#titles]:find("Flickermood", 1, true))

        -- The website counts the listeners.
        app:Send(gstatus(Booth.station, 0, 12))
        ctx.wow:Advance(3)
        T.equal(Booth:GetView().listeners, 12)
        T.equal(Booth:Snapshot().listeners, 12)

        -- Ending it: an END through the app.
        Booth:GoOffAir()
        ctx.wow:Advance(3)
        local ends = gsends(app, "E")
        T.truthy(#ends >= 1)
        ctx:AssertNoErrors()
    end)

    T.it("a number another DJ has is given up for a new one", function()
        local ctx, app = setup()
        local Booth = onAirGlobal(ctx, app)
        local before = Booth.station
        ctx.wow:Advance(2)
        app:Send(gstatus(before, 3, 0))
        ctx.wow:Advance(3)
        T.truthy(Booth.station > before)
        local states = gsends(app, "S")
        T.equal(ctx:Module("Comm").Decode(states[#states]).station, Booth.station)
    end)

    T.it("signed out, banned, ended by the website or no room left: off air, and told why", function()
        local L
        for _, case in ipairs({
            { 1, "BOOTH_MSG_GLOBAL_SIGNIN" },
            { 4, "BOOTH_MSG_GLOBAL_BANNED" },
            { 6, "BOOTH_MSG_GLOBAL_REMOVED" },
            { 8, "BOOTH_MSG_GLOBAL_FULL" },
        }) do
            local ctx, app = setup()
            L = ctx.ns.L
            local Booth = onAirGlobal(ctx, app)
            app:Send(gstatus(Booth.station, case[1], 0))
            ctx.wow:Advance(3)
            T.falsy(Booth:IsOnAir(), case[2])
            T.truthy(ctx:Said(L[case[2]]), case[2])
        end
    end)

    T.it("a name the website refuses gives way to the default name", function()
        local ctx, app = setup()
        ctx.ns.Settings:Set("stationName", "Something rude")
        local Booth = onAirGlobal(ctx, app)
        app:Send(gstatus(Booth.station, 2, 0))
        ctx.wow:Advance(3)
        T.truthy(Booth:IsOnAir())
        T.equal(ctx.ns.Settings:Get("stationName"), "")
        T.equal(Booth:GetStationName(), "NightOwl's Station")
        local states = gsends(app, "S")
        T.equal(ctx:Module("Comm").Decode(states[#states]).name, "NightOwl's Station")
        -- Not even that: off air.
        app:Send(gstatus(Booth.station, 2, 0))
        ctx.wow:Advance(3)
        T.falsy(Booth:IsOnAir())
        T.truthy(ctx:Said(ctx.ns.L.BOOTH_MSG_GLOBAL_NAME_OFF))
    end)

    T.it("a website out of reach is said once, and its return too", function()
        local ctx, app = setup()
        local Booth = onAirGlobal(ctx, app)
        app:Send(gstatus(Booth.station, 5, 0))
        ctx.wow:Advance(3)
        app:Send(gstatus(Booth.station, 7, 0))
        ctx.wow:Advance(3)
        app:Send(gstatus(Booth.station, 5, 0))
        ctx.wow:Advance(3)
        local said = 0
        for _, chatLine in ipairs(ctx.wow.chat) do
            if chatLine:find(ctx.ns.L.BOOTH_MSG_GLOBAL_OFFLINE, 1, true) then
                said = said + 1
            end
        end
        T.equal(said, 1)
        app:Send(gstatus(Booth.station, 0, 3))
        ctx.wow:Advance(3)
        T.truthy(ctx:Said(ctx.ns.L.BOOTH_MSG_GLOBAL_BACK))
        T.truthy(Booth:IsOnAir())
    end)

    T.it("needs the SoundCloud sign-in, and says so", function()
        local ctx = setup({ hello = HELLO_SIGNED_OUT })
        ctx.ns.Settings:Set("djRoom", "global")
        local Booth = ctx:Module("Booth")
        T.equal(Booth:GetRoom(), "global")
        local view = Booth:GetView()
        T.falsy(view.canDJ)
        T.equal(view.reason, "signin")
        T.equal(Booth:Request(), "signin")
        T.falsy(Booth:IsOnAir())
    end)

    T.it("the app going away takes the station off air", function()
        local ctx, app = setup()
        local Booth = onAirGlobal(ctx, app)
        app:Stop()
        ctx.wow:Advance(90)
        T.falsy(Booth:IsOnAir())
        T.truthy(ctx:Said(ctx.ns.L.BOOTH_MSG_GLOBAL_NOAPP))
        ctx:AssertNoErrors()
    end)
end)

T.describe("Global stations: the contract's bytes", function()
    local function unhex(text)
        return (text:gsub("%x%x", function(pair)
            return string.char(tonumber(pair, 16))
        end))
    end

    local function hex(text)
        return (
            text:gsub(".", function(character)
                return string.format("%02x", character:byte())
            end)
        )
    end

    local function vectors()
        local content = assert(H.ReadFile(H.ROOT .. "/tests/fixtures/bridge_vectors.txt"))
        local map = {}
        for line in content:gmatch("[^\r\n]+") do
            local name, value = line:match("^([%a%.]+)=(%x*)$")
            if name then
                map[name] = value
            end
        end
        return map
    end

    T.it("the addon sends the shared vectors' bytes", function()
        local expected = vectors()
        local ctx, app = setup()
        local Global, Companion = ctx:Module("Global"), ctx:Module("Companion")
        T.truthy(Global:Tune(1796000000))
        Companion:SendGlobal("2;L;1796000000;1;0.6.0")
        Global:Report(1796000000, "spam")
        Companion.lastRequest = 8 -- the next request is number 9
        Global:Refresh()
        ctx.wow:Advance(3)
        T.equal(hex(app:Last(0x15)), expected["msg.up.gfollow"])
        T.equal(hex(app:Last(0x14)), expected["msg.up.gsend"])
        T.equal(hex(app:Last(0x17)), expected["msg.up.greport"])
        T.equal(hex(app:Last(0x16)), expected["msg.up.glist"])
    end)

    T.it("the addon reads the shared vectors' bytes", function()
        local expected = vectors()
        local ctx, app = setup({ hello = unhex(expected["msg.down.hello.global"]) })
        local Global, Companion = ctx:Module("Global"), ctx:Module("Companion")
        T.truthy(Companion.carriesGlobal)
        T.truthy(Companion.signedIn)
        T.equal(Companion:GetView().appVersion, "0.6.0")

        Companion.lastRequest = 8
        Global:Refresh()
        ctx.wow:Advance(2)
        app:Send(unhex(expected["msg.down.items.global"]))
        ctx.wow:Advance(3)
        local item = Global:GetList()[1]
        T.same({
            item.station,
            item.listeners,
            item.track,
            item.startAt,
            item.duration,
            item.sender,
            item.dj,
            item.name,
            item.title,
            item.artist,
        }, {
            1796000000,
            4,
            1000000000293,
            1796000100,
            187,
            "sc42",
            "Night Owl",
            "Late Night",
            "Flickermood",
            "Forss",
        })

        app:Send(unhex(expected["msg.down.gstatus"]))
        ctx.wow:Advance(3)
        T.same(Global.status, { station = 1796000000, result = 3, listeners = 12 })

        -- Tuned in to 1796000000, the END of the vector ends it.
        local id = 1796000000
        T.truthy(Global:Tune(id))
        ctx.wow:Advance(2)
        app:Send(grecv("sc42", "Night Owl", programme(ctx, id)))
        ctx.wow:Advance(3)
        T.equal(ctx:Module("Station"):GetView().room, "global")
        app:Send(unhex(expected["msg.down.grecv"]))
        ctx.wow:Advance(3)
        T.falsy(ctx:Module("Station"):Knows("global", id))
        ctx:AssertNoErrors()
    end)
end)

T.describe("Global stations: the window", function()
    T.it("the Stations page lists the guild's and the global stations together, each with its room", function()
        local ctx, app = setup()
        local L = ctx.ns.L
        local officer = { name = "Dee", realm = "Jay" }
        ctx.wow:AddGuildMember(officer, 1)
        ctx:Module("Roster"):ScanRoster()
        local t = math.floor(ctx.wow.time)
        ctx:AddonMessage(officer, ctx:StateText({ station = t - 100, track = 1, startAt = t - 5, duration = 101 }))
        local UI = ctx.ns.UI
        UI:ShowPage("stations")
        local window = UI:GetWindow()
        T.isNil(window.tabs.global, "no Global tab any more")
        T.isNil(window.pages.global)
        ctx.wow:Advance(2)
        local ask = app:Last(0x16)
        local body = table.concat(
            { "G", 500, 9, BASE + 293, 1796000000, 200, "sc500", "Night Owl", "Late Night", "Flickermood", "" },
            "\t"
        ) .. "\n"
        app:Send(string.char(0x86, ask:byte(2), 0) .. body)
        ctx.wow:Advance(3)
        local page = window.pages.stations
        T.equal(page.stationsHeader:GetText(), string.format(L.STATIONS_HEADER, 2))
        local guild, global = page.stations.rows[1], page.stations.rows[2]
        T.same({ guild.room.label:GetText(), guild.dj:GetText() }, { L.ROOM_TAG_GUILD, "Dee Jay" })
        T.same({
            global.room.label:GetText(),
            global.name:GetText(),
            global.dj:GetText(),
            global.song:GetText(),
            global.count:GetText(),
        }, { L.ROOM_TAG_GLOBAL, "Late Night", "Night Owl", "Flickermood", "9 listening" })
        T.truthy(global.report:IsShown(), "a global station can be reported")
        T.falsy(guild.report:IsShown())
        T.truthy(global.tune:IsShown())

        -- The Global button shows the global ones only; Guild the guild's.
        page.filters.global:Click()
        ctx.wow:Advance(0.5)
        T.equal(#page.stations.items, 1)
        T.equal(page.stations.items[1].room, "global")
        page.filters.guild:Click()
        ctx.wow:Advance(0.5)
        T.equal(#page.stations.items, 1)
        T.equal(page.stations.items[1].room, "guild")
        page.filters.party:Click()
        ctx.wow:Advance(0.5)
        T.equal(#page.stations.items, 0)
        T.equal(page.stationsEmpty:GetText(), L.STATIONS_EMPTY_NO_PARTY)

        -- Tune in on a global row: the app follows it.
        page.filters.all:Click()
        ctx.wow:Advance(0.5)
        page.stations.rows[2].tune:Click()
        ctx.wow:Advance(2)
        T.equal(following(app), 500)
        T.equal(page.stations.rows[2].marker.label:GetText(), L.GLOBAL_TUNING)
        ctx:AssertNoErrors()
    end)

    T.it("the Global button says what is missing", function()
        local ctx, app = setup()
        local UI = ctx.ns.UI
        UI:ShowPage("stations")
        local page = UI:GetWindow().pages.stations
        page.filters.global:Click()
        ctx.wow:Advance(2)
        local ask = app:Last(0x16)
        app:Send(string.char(0x86, ask:byte(2), 0)) -- nothing on air
        ctx.wow:Advance(3)
        T.equal(page.stationsEmpty:GetText(), ctx.ns.L.GLOBAL_EMPTY)

        local old = setup({ hello = HELLO_OLD })
        old.ns.UI:ShowPage("stations")
        local oldPage = old.ns.UI:GetWindow().pages.stations
        oldPage.filters.global:Click()
        old.wow:Advance(1)
        T.equal(oldPage.stationsEmpty:GetText(), old.ns.L.GLOBAL_EMPTY_OLD_APP)
        ctx:AssertNoErrors()
    end)

    T.it("an empty list offers the button that fills it", function()
        -- Nothing on the global list: start one, with everyone already chosen.
        local ctx, app = setup()
        local UI = ctx.ns.UI
        UI:ShowPage("stations")
        local page = UI:GetWindow().pages.stations
        T.equal(page.stationsEmpty:GetText(), "No station is on air.")
        T.equal(page.action.label:GetText(), "Start a station")
        page.filters.global:Click()
        ctx.wow:Advance(2)
        T.falsy(page.action:IsShown(), "nothing to click while the list is on its way")
        local ask = app:Last(0x16)
        app:Send(string.char(0x86, ask:byte(2), 0))
        ctx.wow:Advance(3)
        T.truthy(page.action:IsShown())
        T.equal(page.action.label:GetText(), "Start a station")
        T.contains(page.hint:GetText(), "Global stations are for everybody")
        T.falsy(page.signIn:IsShown())
        page.action:GetScript("OnEnter")(page.action)
        page.action:GetScript("OnLeave")(page.action)
        page.action:Click()
        ctx.wow:Advance(0.5)
        local station = UI:GetWindow().pages.dj
        T.truthy(station:IsShown())
        T.equal(ctx.ns.Settings:Get("djRoom"), "global")
        T.equal(station.booth.room.button.label:GetText(), "Everyone (global)")

        -- The website does not answer: try again.
        UI:ShowPage("stations")
        ctx.wow:Advance(20)
        page.filters.global:Click()
        ctx.wow:Advance(1)
        local again = app:Last(0x16)
        app:Send(string.char(0x86, again:byte(2), 5))
        ctx.wow:Advance(3)
        T.equal(page.stationsEmpty:GetText(), ctx.ns.L.GLOBAL_EMPTY_FAILED)
        T.equal(page.action.label:GetText(), "Try again")
        local asked = #app:Received(0x16)
        page.action:Click()
        ctx.wow:Advance(2)
        T.equal(#app:Received(0x16), asked + 1)

        -- No app at all: get it. And nothing to offer a member who may not
        -- DJ under an empty guild list.
        local plain = H.Boot()
        plain.ns.UI:ShowPage("stations")
        local plainPage = plain.ns.UI:GetWindow().pages.stations
        T.falsy(plainPage.action:IsShown())
        plainPage.filters.global:Click()
        plain.wow:Advance(1)
        T.equal(plainPage.stationsEmpty:GetText(), plain.ns.L.GLOBAL_EMPTY_NO_APP)
        T.equal(plainPage.action.label:GetText(), "Get the app")
        plainPage.action:Click()
        T.truthy(plain.ns.UI.linkWindow:IsShown())
        plainPage.filters.guild:Click()
        plain.wow:Advance(0.5)
        T.falsy(plainPage.action:IsShown())
        ctx:AssertNoErrors()
        plain:AssertNoErrors()
    end)

    T.it("somebody signed out is given the Sign in button where they are told to sign in", function()
        local ctx, app = setup({ hello = HELLO_SIGNED_OUT })
        local UI = ctx.ns.UI
        -- On the Stations page, under Global.
        UI:ShowPage("stations")
        local stations = UI:GetWindow().pages.stations
        stations.filters.global:Click()
        ctx.wow:Advance(1)
        T.truthy(stations.signIn:IsShown())
        T.equal(stations.hint:GetText(), "To play your own global station, sign in to SoundCloud first.")
        stations.signIn:Click()
        ctx.wow:Advance(2)
        T.equal(#app:Received(0x10), 1, "the app was asked to open the sign-in page")
        T.truthy(ctx:Said("Finish signing in in your browser"))

        -- On My station, with the global room picked.
        ctx.ns.Settings:Set("djRoom", "global")
        UI:ShowPage("dj")
        ctx.wow:Advance(0.5)
        local booth = UI:GetWindow().pages.dj.booth
        T.falsy(booth.air:IsShown())
        T.truthy(booth.fix:IsShown())
        T.equal(booth.fix.label:GetText(), "Sign in to SoundCloud")
        T.contains(booth.hint:GetText(), "sign in to SoundCloud")
        T.falsy(booth.hint:GetText():find("Settings", 1, true), "the button is here: no directions")
        T.truthy(booth.room:IsShown(), "and another room can be picked")
        booth.fix:GetScript("OnEnter")(booth.fix)
        booth.fix:GetScript("OnLeave")(booth.fix)
        booth.fix:Click()
        ctx.wow:Advance(2)
        T.equal(#app:Received(0x10), 2)
        -- Signed in: the station can start.
        app:Send(account("NightOwl"))
        ctx.wow:Advance(3)
        T.falsy(booth.fix:IsShown())
        T.truthy(booth.air:IsShown())
        T.equal(booth.air.label:GetText(), "Start my station")
        T.falsy(booth.skipVotes:IsShown(), "a global station takes no votes")
        T.truthy(booth.fightMode:IsShown(), "but it has fight music")
        ctx:AssertNoErrors()
    end)

    T.it("says when the player's own app volume is why it is quiet", function()
        local ctx, app = setup()
        tuneIn(ctx, app, 500)
        local UI = ctx.ns.UI
        UI:ShowPage("now")
        ctx.wow:Advance(0.5)
        local card = UI:GetWindow().pages.now.now
        T.falsy(card.fix:IsShown())
        ctx.ns.Settings:Set("muted", true)
        ctx.wow:Advance(0.5)
        T.equal(card.hint:GetText(), "You muted the companion app's sound, so you hear nothing.")
        T.equal(card.fix.label:GetText(), "Unmute")
        card.fix:Click()
        ctx.wow:Advance(0.5)
        T.falsy(ctx.ns.Settings:Get("muted"))
        T.falsy(card.fix:IsShown())
        ctx.ns.Settings:Set("volume", 0)
        ctx.wow:Advance(0.5)
        T.equal(card.hint:GetText(), "Your app volume is at 0, so you hear nothing.")
        T.equal(card.fix.label:GetText(), "Turn it up")
        card.fix:GetScript("OnEnter")(card.fix)
        card.fix:GetScript("OnLeave")(card.fix)
        card.fix:Click()
        ctx.wow:Advance(0.5)
        T.equal(ctx.ns.Settings:Get("volume"), ctx.ns.Constants.DEFAULT_VOLUME)
        T.falsy(card.fix:IsShown())
        -- The listeners of a global station are counted, not named: no
        -- row is drawn over the line that says so, not even the player's own.
        local page = UI:GetWindow().pages.now
        T.equal(page.listHeader:GetText(), "Listening to Late Night (4)")
        T.equal(page.empty:GetText(), ctx.ns.L.LISTENERS_GLOBAL)
        T.truthy(#ctx:Module("Audience"):GetView().listeners > 0, "the player themselves would be on the list")
        T.equal(#page.list.items, 0)
        for _, row in ipairs(page.list.rows) do
            T.falsy(row:IsShown())
        end
        ctx:AssertNoErrors()
    end)

    T.it("My station offers the global room, and its station's name and label", function()
        local ctx, app = setup()
        app:Send(account("NightOwl"))
        ctx.wow:Advance(3)
        ctx.ns.Settings:Set("djRoom", "global")
        local UI = ctx.ns.UI
        UI:ShowPage("dj")
        ctx.wow:Advance(1)
        local booth = UI:GetWindow().pages.dj.booth
        T.equal(booth.room.button.label:GetText(), "Everyone (global)")
        T.equal(booth.name.box.hint:GetText(), "NightOwl's Station")
        T.contains(booth.next:GetText(), "Anybody with the addon and the app can listen")
        local view = ctx:Module("Booth"):GetView()
        T.truthy(view.global)
        T.equal(view.defaultName, "NightOwl's Station")
        T.equal(
            ctx.ns.UI.OnAirText({ onAir = true, room = "global", stationName = "Late Night", djName = "Night Owl" }),
            string.format(ctx.ns.L.NOW_ON_AIR_GLOBAL, "Late Night", "Night Owl")
        )
        ctx:AssertNoErrors()
    end)

    T.it("the status report has the global room", function()
        local ctx = setup()
        T.truthy(ctx.ns.Diagnostics:BuildText():find("[Global room]", 1, true))
    end)
end)
