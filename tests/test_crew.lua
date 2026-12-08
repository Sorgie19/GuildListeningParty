-- Co-DJs (docs/STATIONS.md phase E): a host names up to three of its
-- listeners co-DJs; they queue, skip and answer requests, and when the host
-- goes the first of them in line takes the station over.

local T = require("framework")
local H = require("helpers")
local App = require("mocks.app")

local BASE = 1000000000000
local Constants = { COLLISION_WINDOW = 15 }

local function playing(ctx)
    local current = ctx:Module("Player"):GetCurrent()
    return current and current.trackId or nil
end

local function view(ctx)
    return ctx:Module("Station"):GetView()
end

--- A guild with open decks: Olive is on air playing song 1 (101 s); Mo, Pat,
--- Gil and Lars listen. `extra` adds to a player's options, by name.
local function guild(extra)
    local specs = {
        { name = "Olive", realm = "Officer", rankIndex = 1 },
        { name = "Mo", realm = "Member", rankIndex = 3 },
        { name = "Pat", realm = "Plain", rankIndex = 3 },
        { name = "Gil", realm = "Master", rankIndex = 0 },
        { name = "Lars", realm = "Listener", rankIndex = 3 },
    }
    for _, spec in ipairs(specs) do
        for key, value in pairs((extra or {})[spec.name] or {}) do
            spec[key] = value
        end
    end
    local net = H.Network(specs)
    net.Gil:Module("Policy"):Set(true)
    net:Advance(1)
    T.equal(net.Olive:Module("Booth"):Request(), "checking")
    net:Advance(4.5)
    net.Olive:Module("Booth"):Play(1)
    net:Advance(8) -- everybody has said they listen
    return net
end

local function crew(net, ...)
    for _, name in ipairs({ ... }) do
        T.truthy(net.Olive.ns.SlashCommands.SetCoDJ(net[name]:Module("Roster"):GetPlayerKey()), name)
    end
    net:Advance(1)
end

local function keys(list)
    local out = {}
    for index, key in ipairs(list or {}) do
        out[index] = key
    end
    return out
end

local function stationKey(net)
    return "guild:" .. string.format("%.0f", net.Olive:Module("Booth").station)
end

T.describe("Co-DJs: the crew", function()
    T.it("names up to three co-DJs from the station's listeners, in order, and tells the room", function()
        local net = guild()
        crew(net, "Mo", "Pat", "Lars")
        T.same(net.Olive:Module("Crew"):GetList(), { "Mo-Member", "Pat-Plain", "Lars-Listener" })
        local ok, why = net.Olive:Module("Crew"):Add("Gil-Master")
        T.falsy(ok)
        T.equal(why, "full")
        for _, name in ipairs({ "Mo", "Pat", "Gil", "Lars" }) do
            local station = net[name]:Module("Station"):GetSession()
            T.same(keys(station.crew), { "Mo-Member", "Pat-Plain", "Lars-Listener" }, name)
        end
        T.truthy(net.Mo:Said("Olive Officer made you a co-DJ of Olive's Station"))
        T.truthy(net.Mo:Module("Crew"):IsCoDJ())
        T.falsy(net.Gil:Module("Crew"):IsCoDJ())
        -- Taken off again.
        net.Olive:Slash("codj remove pat")
        net:Advance(3)
        T.same(keys(net.Gil:Module("Station"):GetSession().crew), { "Mo-Member", "Lars-Listener" })
        T.truthy(net.Pat:Said("You are no longer a co-DJ of Olive's Station."))
        net.Olive.wow.chat = {}
        net.Olive:Slash("codj")
        T.truthy(net.Olive:Said("Co-DJs, in the order they would take over: Mo Member, Lars Listener"))
        net:AssertNoErrors()
    end)

    T.it("takes only a listener of the station who may DJ there", function()
        local net = guild()
        net.Pat:Module("Station"):TuneOut()
        net:Advance(1)
        T.same({ net.Olive:Module("Crew"):Add("Pat-Plain") }, { false, "listener" })
        net.Olive:Slash("codj pat")
        T.truthy(net.Olive:Said("Nobody listening to your station matches that."))
        T.same({ net.Olive:Module("Crew"):Add(net.Olive:Module("Roster"):GetPlayerKey()) }, { false, "self" })
        net.Gil:Module("Policy"):Set(false) -- the decks close: members may not DJ
        net:Advance(1)
        T.same({ net.Olive:Module("Crew"):Add("Mo-Member") }, { false, "rank" })
        T.truthy(net.Olive:Module("Crew"):Add("Gil-Master"), "the guild master may")
        T.same({ net.Mo:Module("Crew"):Add("Gil-Master") }, { false, "offair" })
        net:AssertNoErrors()
    end)

    T.it("tells the co-DJs what is queued, and a newcomer who the crew is", function()
        local net = guild()
        crew(net, "Mo")
        net.Olive:Module("Booth"):Enqueue(2)
        net.Olive:Module("Booth"):Enqueue(5)
        net:Advance(2)
        local station = net.Mo:Module("Station"):GetSession()
        -- Song 2 is announced next already: the queue after it is song 5.
        T.equal(#station.upnext, 1)
        T.same({ station.upnext[1].track, station.upnext[1].duration }, { 5, 31 })
        local late = net:Join({ name = "Lena", realm = "Late", rankIndex = 3 })
        net:Advance(15)
        T.same(keys(late:Module("Station"):GetSession().crew), { "Mo-Member" }, "from the answer to the greeting")
        net:AssertNoErrors()
    end)
end)

T.describe("Co-DJs: what they may do", function()
    T.it("queues, plays next and skips; the host carries it out", function()
        local net = guild()
        crew(net, "Mo")
        net.Mo:Slash("queue song two")
        net:Advance(1)
        local booth = net.Olive:Module("Booth"):GetView()
        T.equal(booth.queue[1].id, 2)
        T.equal(booth.queueBy[1], "Mo Member")
        T.truthy(net.Olive:Said("Mo Member, a co-DJ, queued Song Two."))
        T.truthy(net.Mo:Said("Sent to Olive Officer: Song Two"))
        T.truthy(net.Mo:Said("added your request to the queue: Song Two"))
        net.Mo:Slash("play song five")
        net:Advance(1)
        booth = net.Olive:Module("Booth"):GetView()
        T.equal(booth.queue[1].id, 5, "next, before the rest")
        -- Pat is no co-DJ: a skip is only a vote, and votes are off.
        T.same({ net.Pat:Module("Station"):Vote() }, { false, "off" })
        net.Mo:Slash("skip")
        net:Advance(5)
        T.truthy(net.Olive:Said("Mo Member, a co-DJ, skipped the song."))
        for _, name in ipairs({ "Olive", "Pat", "Gil" }) do
            T.equal(playing(net[name]), 5, name)
        end
        net:AssertNoErrors()
    end)

    T.it("answers the listeners' requests; the host carries the answer out", function()
        local net = guild()
        crew(net, "Mo")
        local id = net.Olive:Module("Booth").station
        -- Pat asks for a SoundCloud track (the app's part is left out here).
        local key = stationKey(net)
        net.Pat:Module("Requests").asked[key] =
            { req = 4, track = BASE + 293, title = "Flickermood", at = net.Pat.wow.uptime }
        net.Pat:Module("Comm"):SendRequest(
            { station = id, req = 4, track = BASE + 293, duration = 213, title = "Flickermood", artist = "Forss" },
            "guild"
        )
        net:Advance(1)
        local seen = net.Mo:Module("Requests"):GetPending()
        T.equal(#seen, 1, "the co-DJ sees it")
        T.same({ seen[1].title, seen[1].name }, { "Flickermood", "Pat Plain" })
        T.equal(#net.Gil:Module("Requests"):GetPending(), 0, "a plain listener does not")
        T.truthy(net.Mo.ns.SlashCommands.AnswerRequest("Pat-Plain", "next"))
        net:Advance(1)
        T.equal(net.Olive:Module("Booth"):GetView().queue[1].id, BASE + 293)
        T.truthy(net.Pat:Said("Olive Officer plays your request next: Flickermood"))
        T.equal(#net.Olive:Module("Requests"):GetPending(), 0)
        T.equal(#net.Mo:Module("Requests"):GetPending(), 0)
        net:AssertNoErrors()
    end)

    T.it("cannot rename the station, change its settings or its crew", function()
        local net = guild()
        crew(net, "Mo")
        net.Mo:Slash("station name Mine Now")
        net.Mo:Slash("codj pat")
        net:Advance(1)
        T.equal(view(net.Gil).stationName, "Olive's Station")
        T.same(keys(net.Gil:Module("Station"):GetSession().crew), { "Mo-Member" })
        net:AssertNoErrors()
    end)
end)

T.describe("Co-DJs: taking over", function()
    T.it("hands the station to the first co-DJ when the host goes off air: the same station plays on", function()
        local net = guild()
        crew(net, "Mo", "Pat")
        net.Olive:Module("Booth"):Enqueue(5) -- announced next at once
        net.Olive:Module("Booth"):Enqueue(2) -- the queue after it
        net:Advance(2)
        local key, plays, moPlays = stationKey(net), #net.Gil.wow.played, #net.Mo.wow.played
        net.Olive:Module("Booth"):GoOffAir()
        T.truthy(net.Olive:Said("Your co-DJs carry the station on."))
        T.equal(net.Olive:LastSent("E").reason, "handover")
        net:Advance(3)
        local Booth = net.Mo:Module("Booth")
        T.truthy(Booth:IsOnAir(), "Mo took it over")
        T.equal("guild:" .. string.format("%.0f", Booth.station), key, "the same station")
        T.equal(Booth:GetStationName(), "Olive's Station", "and its name")
        T.truthy(net.Mo:Said("You took over Olive's Station"))
        T.falsy(net.Pat:Module("Booth"):IsOnAir(), "Pat is next in line, and stays a co-DJ")
        for _, name in ipairs({ "Pat", "Gil", "Lars", "Olive" }) do
            T.equal(view(net[name]).djName, "Mo Member", name)
            T.equal(view(net[name]).key, key, name)
        end
        T.truthy(net.Gil:Said("Mo Member took over Olive's Station."))
        T.equal(#net.Gil.wow.played, plays, "the song was not interrupted")
        T.equal(#net.Mo.wow.played, moPlays, "not for the new host either")
        T.equal(playing(net.Mo), 1)
        T.equal(playing(net.Gil), 1)
        T.equal(Booth.next, 5, "the programme carried on")
        T.same(Booth.queue, { 2 }, "and the queue")
        net:Advance(2)
        T.same(keys(net.Gil:Module("Station"):GetSession().crew), { "Pat-Plain" }, "the crew moved up")
        T.truthy(net.Pat:Module("Crew"):IsCoDJ())
        net:AssertNoErrors()
    end)

    T.it("carries SoundCloud songs over, and the companion app plays on without a gap", function()
        local net = guild({ Gil = { helpers = true } })
        local app = App.new(net.Gil.wow)
        app:Start()
        local Library = net.Olive:Module("Library")
        local a = assert(Library:AddRemote(111, "Alpha", "", 213))
        local b = assert(Library:AddRemote(222, "Beta", "", 100))
        local c = assert(Library:AddRemote(333, "Gamma", "", 90))
        crew(net, "Mo")
        net.Olive:Module("Booth"):Play(a.id)
        net.Olive:Module("Booth"):Enqueue(b.id) -- next
        net.Olive:Module("Booth"):Enqueue(c.id) -- queued after it
        net:Advance(5)
        T.same(net.Mo:Module("Station"):GetSession().upnext, { { track = c.id, duration = 90 } })
        local before = App.ReadState(assert(app:Last(0x03)))
        T.same({ before.current.track, before.next.track }, { 111, 222 })
        net.Olive:Module("Booth"):GoOffAir()
        net:Advance(3)
        local Booth = net.Mo:Module("Booth")
        T.truthy(Booth:IsOnAir())
        T.same({ Booth.track, Booth.next }, { a.id, b.id })
        T.same(Booth.queue, { c.id }, "saved to the new host's songs")
        T.truthy(net.Mo:Module("Library"):Get(c.id))
        T.equal(view(net.Gil).djName, "Mo Member")
        local after = App.ReadState(assert(app:Last(0x03)))
        T.same(
            { after.current.track, after.current.startAtMs, after.next.track, after.next.startAtMs },
            { 111, before.current.startAtMs, 222, before.next.startAtMs },
            "the same songs at the same times"
        )
        net:AssertNoErrors()
    end)

    T.it("hands over when the host logs out", function()
        local net = guild()
        crew(net, "Mo")
        net.Olive.wow:Fire("PLAYER_LOGOUT")
        T.equal(net.Olive:LastSent("E").reason, "handover", "said at once, on the way out")
        net.Olive.offline = true
        net:Advance(3)
        T.truthy(net.Mo:Module("Booth"):IsOnAir())
        T.equal(view(net.Gil).djName, "Mo Member")
        net:AssertNoErrors()
    end)

    T.it("takes over a host gone silent", function()
        local net = guild()
        crew(net, "Mo")
        net.Olive.offline = true -- pulled the plug: no goodbye
        net:Advance(70)
        T.falsy(net.Mo:Module("Booth"):IsOnAir(), "not yet")
        net:Advance(15)
        T.truthy(net.Mo:Module("Booth"):IsOnAir())
        T.equal(view(net.Gil).djName, "Mo Member")
        T.falsy(view(net.Gil).lost)
        -- The old host comes back, still on air in its own copy: it steps down.
        net.Olive.offline = false
        net:Advance(35)
        T.falsy(net.Olive:Module("Booth"):IsOnAir())
        T.equal(view(net.Olive).djName, "Mo Member")
        T.equal(view(net.Gil).djName, "Mo Member")
        net:AssertNoErrors()
    end)

    -- Both ways round: the line decides, never whose name sorts first.
    for _, pair in ipairs({ { "Mo", "Pat" }, { "Pat", "Mo" } }) do
        local first, second = pair[1], pair[2]
        T.it("waits by place in line, and the one earlier in line keeps the station: " .. first, function()
            local net = guild()
            crew(net, first, second)
            local Roster = net.Olive:Module("Roster")
            local firstName = Roster:Display(net[first]:Module("Roster"):GetPlayerKey())
            local secondName = Roster:Display(net[second]:Module("Roster"):GetPlayerKey())
            net.Olive:Module("Booth"):GoOffAir()
            net:Advance(0.25) -- everybody hears the handover
            net[first].wow.chatLockdown = true -- takes over, but nobody hears it
            net:Advance(4)
            T.truthy(net[first]:Module("Booth"):IsOnAir())
            T.falsy(net[second]:Module("Booth"):IsOnAir(), "the second waits: the first seemed to be about")
            net:Advance(12)
            T.truthy(net[second]:Module("Booth"):IsOnAir(), "then claims it")
            T.equal(view(net.Gil).djName, secondName)
            -- The first is heard again: earlier in line, it keeps the station.
            net[first].wow.chatLockdown = false
            net[first].wow:Fire("ADDON_RESTRICTION_STATE_CHANGED", 5, 0)
            net:Advance(3)
            T.truthy(net[first]:Module("Booth"):IsOnAir())
            T.falsy(net[second]:Module("Booth"):IsOnAir(), "the second stood down")
            for _, name in ipairs({ second, "Gil", "Lars", "Olive" }) do
                T.equal(view(net[name]).djName, firstName, name)
            end
            net:Advance(10)
            T.truthy(net[first]:Module("Booth"):IsOnAir(), "and stays on")
            T.equal(view(net.Gil).djName, firstName)
            net:AssertNoErrors()
        end)
    end

    T.it("lets nobody off the crew take a station over, or claim its number", function()
        local net = guild()
        crew(net, "Mo")
        -- Past the first seconds, when two hosts may have picked one number
        -- by chance (that clash is settled by name, see test_stations).
        net:Advance(Constants.COLLISION_WINDOW)
        local snapshot = net.Olive:Module("Booth"):Snapshot()
        snapshot.rev = snapshot.rev + 10
        net.Lars:Module("Comm"):SendState(snapshot, "guild")
        net:Advance(1)
        T.equal(view(net.Gil).djName, "Olive Officer", "a stranger's programme under its number")
        net.Olive:Module("Booth"):GoOffAir()
        net:Advance(0.25)
        net.Lars:Module("Comm"):SendState(snapshot, "guild")
        net:Advance(3)
        T.equal(view(net.Gil).djName, "Mo Member", "only the crew")
        net:AssertNoErrors()
    end)

    T.it("passes over a co-DJ who stopped listening", function()
        local net = guild()
        crew(net, "Mo", "Pat")
        net.Mo:Module("Station"):TuneOut()
        net:Advance(2)
        net.Olive:Module("Booth"):GoOffAir()
        net:Advance(4)
        T.falsy(net.Mo:Module("Booth"):IsOnAir())
        T.truthy(net.Pat:Module("Booth"):IsOnAir(), "the next in line, without the longer wait")
        T.equal(view(net.Gil).djName, "Pat Plain")
        net:AssertNoErrors()
    end)

    T.it("ends a handed-over station when no co-DJ takes it", function()
        local net = guild()
        crew(net, "Mo")
        net.Mo.offline = true
        net.Olive:Module("Booth"):GoOffAir()
        net:Advance(40)
        T.falsy(view(net.Gil).onAir)
        net:AssertNoErrors()
    end)

    T.it("can still be closed by an officer under its new host", function()
        local net = guild()
        crew(net, "Mo")
        net.Olive:Module("Booth"):GoOffAir()
        net:Advance(3)
        T.truthy(net.Gil:Module("Station"):Close(stationKey(net)))
        net:Advance(1)
        T.falsy(net.Mo:Module("Booth"):IsOnAir())
        T.falsy(view(net.Lars).onAir)
        net:AssertNoErrors()
    end)

    T.it("works for a party's station too, and its leader can still take the air", function()
        local net = H.Network({
            { name = "Wanda", realm = "Wanderer", guildless = true },
            { name = "Stray", realm = "Loner", guildless = true },
            { name = "Mo", realm = "Member", rankIndex = 3 },
        })
        net:Party({ "Wanda", "Stray", "Mo" })
        net:Advance(5)
        T.equal(net.Stray:Module("Booth"):Request("party"), "checking")
        net:Advance(4.5)
        net.Stray:Module("Booth"):Play(2)
        net:Advance(8)
        T.truthy(net.Stray.ns.SlashCommands.SetCoDJ("Mo-Member"))
        net:Advance(1)
        net.Stray:Module("Booth"):GoOffAir()
        net:Advance(3)
        T.truthy(net.Mo:Module("Booth"):IsOnAir())
        T.equal(net.Mo:Module("Booth"):GetRoom(), "party")
        T.equal(view(net.Wanda).djName, "Mo Member")
        T.equal(net.Wanda:Module("Booth"):Request(), "confirm", "the leader may still take it")
        net:AssertNoErrors()
    end)
end)

T.describe("Co-DJs: the window", function()
    T.it("lets the host make listeners co-DJs on the Stations page, and shows a co-DJ what they can do", function()
        local net = guild()
        net.Olive.ns.UI:ShowPage("stations")
        net:Advance(0.5)
        local page = net.Olive.ns.UI.window.pages.stations
        local row
        for _, candidate in ipairs(page.list.rows) do
            if candidate:IsShown() and candidate.item and candidate.item.key == "Mo-Member" then
                row = candidate
            end
        end
        T.truthy(row and row.codj:IsShown(), "a Co-DJ button for the host")
        T.equal(row.codj.label:GetText(), "Co-DJ")
        row.codj:Click()
        net:Advance(1)
        T.equal(row.codj.label:GetText(), "Remove")
        T.contains(row.name:GetText(), "co-DJ 1")
        row.codj:GetScript("OnEnter")(row.codj)
        row.codj:GetScript("OnLeave")(row.codj)

        net.Mo.ns.UI:ShowPage("stations")
        net:Advance(0.5)
        local mine = net.Mo.ns.UI.window.pages.stations
        T.contains(mine.stations.rows[1].name:GetText(), "(co-DJ)")
        T.falsy(mine.list.rows[1].codj:IsShown(), "only the host names co-DJs")
        net.Olive:Module("Booth"):Enqueue(2)
        net.Olive:Module("Booth"):Enqueue(5)
        net.Mo.ns.UI:ShowPage("now")
        net:Advance(2)
        local now = net.Mo.ns.UI.window.pages.now
        T.truthy(now.vote:IsShown())
        T.equal(now.vote.label:GetText(), "Skip (co-DJ)")
        T.equal(now.tuneHint:GetText(), "You are a co-DJ here: queue songs on Music, skip, answer requests.")
        T.truthy(now.upnext.list:IsShown())
        T.equal(now.upnext.queueHeader:GetText(), "The station's queue (1)")
        T.contains(now.upnext.list.rows[1].title:GetText(), "Song Five")
        T.falsy(now.upnext.list.rows[1].up:IsShown(), "only the host reorders it")
        T.truthy(now.upnext.requestsHeader:IsShown())
        net.Mo.ns.UI:ShowPage("music")
        net:Advance(0.5)
        local music = net.Mo.ns.UI.window.pages.music
        T.truthy(music.play:IsShown(), "Play and Queue, as for the DJ")
        T.falsy(music.request:IsShown())
        net:AssertNoErrors()
    end)
end)
