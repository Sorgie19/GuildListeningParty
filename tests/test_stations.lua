-- Several stations (protocol 2, docs/STATIONS.md phase A): a guild can have
-- up to eight on air at once, each with a name. Every copy keeps them all,
-- hears the busiest one unless the player picks another, and an officer can
-- close one. A party keeps its one station, as before.

local T = require("framework")
local H = require("helpers")
local App = require("mocks.app")

local BASE = 1000000000000

local DJ = { name = "Dee", realm = "Jay" } -- an officer
local RIVAL = { name = "Rita", realm = "Rival" } -- another officer
local OTTO = { name = "Otto", realm = "Other" } -- a third officer
local MEMBER = { name = "Mo", realm = "Member" } -- no officer rights
local ANA = { name = "Ana", realm = "Able" }
local BO = { name = "Bo", realm = "Baker" }
local CY = { name = "Cy", realm = "Crowd" }

local function now(ctx)
    return math.floor(ctx.wow.time)
end

local function playing(ctx)
    local current = ctx:Module("Player"):GetCurrent()
    return current and current.trackId or nil
end

local function view(ctx)
    return ctx:Module("Station"):GetView()
end

--- One client, an ordinary member (Pat Plain) unless `player` says
--- otherwise, in a guild with three officers and four other members.
local function listener(options)
    options = options or {}
    options.player = options.player or { name = "Pat", realm = "Plain", rankIndex = 3 }
    local ctx = H.Boot(options)
    for _, officer in ipairs({ DJ, RIVAL, OTTO }) do
        ctx.wow:AddGuildMember(officer, 1)
    end
    for _, member in ipairs({ MEMBER, ANA, BO, CY }) do
        ctx.wow:AddGuildMember(member, 3)
    end
    ctx:Module("Roster"):ScanRoster()
    return ctx
end

--- `who` says they listen to the station numbered `id` (or, with `on`
--- false, that they have stopped).
local function says(ctx, who, id, on)
    ctx:AddonMessage(who, assert(ctx:Module("Comm").Encode("L", { station = id, on = on ~= false, version = "0.4.0" })))
end

local function key(id)
    return "guild:" .. string.format("%.0f", id)
end

--- A guild of six copies: three officers, three members.
local function guild(extra)
    local specs = {
        { name = "Gil", realm = "Master", rankIndex = 0 },
        { name = "Olive", realm = "Officer", rankIndex = 1 },
        { name = "Otto", realm = "Other", rankIndex = 1 },
        { name = "Mo", realm = "Member", rankIndex = 3 },
        { name = "Pat", realm = "Plain", rankIndex = 3 },
        { name = "Lars", realm = "Listener", rankIndex = 3 },
    }
    for _, spec in ipairs(extra or {}) do
        specs[#specs + 1] = spec
    end
    return H.Network(specs)
end

local function goOnAir(net, ctx, room)
    T.equal(ctx:Module("Booth"):Request(room), "checking")
    net:Advance(4.5)
    T.truthy(ctx:Module("Booth"):IsOnAir(), ctx.wow.player.name .. " should be on air")
end

--- The key of the station `ctx` hosts.
local function stationOf(ctx)
    return ctx:Module("Station"):GetSession().key
end

local function listenerNames(ctx)
    local names = {}
    for index, entry in ipairs(ctx:Module("Audience"):GetView().listeners) do
        names[index] = entry.name
    end
    return names
end

-- Library used here: song 1 = 101 s, song 2 = 60 s, song 5 = 31 s.

T.describe("Stations: several at once", function()
    T.it("plays two and three guild stations side by side, and listeners spread over them", function()
        local net = guild()
        goOnAir(net, net.Gil)
        net.Gil:Module("Booth"):Play(1)
        goOnAir(net, net.Olive)
        net.Olive:Module("Booth"):Play(2)
        net:Advance(1)
        for _, ctx in ipairs(net.clients) do
            T.equal(ctx:Module("Station"):CountLive("guild"), 2, ctx.wow.player.name)
        end
        goOnAir(net, net.Otto)
        net.Otto:Module("Booth"):Play(5)
        net:Advance(2)
        for _, ctx in ipairs(net.clients) do
            T.equal(ctx:Module("Station"):CountLive("guild"), 3, ctx.wow.player.name)
        end
        -- Every DJ hears their own; the others heard Gil's, the only one when
        -- they had to pick, and stay with it.
        T.equal(playing(net.Gil), 1)
        T.equal(playing(net.Olive), 2)
        for _, name in ipairs({ "Mo", "Pat", "Lars" }) do
            T.equal(view(net[name]).djName, "Gil Master", name)
            T.equal(playing(net[name]), 1, name)
        end

        -- Two of them go over to the other stations.
        T.truthy(net.Pat:Module("Station"):TuneTo(stationOf(net.Olive)))
        T.truthy(net.Lars:Module("Station"):TuneTo(stationOf(net.Otto)))
        net:Advance(12)
        T.equal(playing(net.Pat), 2, "Pat jumped in to Olive's song")
        T.equal(playing(net.Lars), 5, "Lars jumped in to Otto's")
        T.same(listenerNames(net.Gil), { "Mo Member" })
        T.same(listenerNames(net.Olive), { "Pat Plain" })
        T.same(listenerNames(net.Otto), { "Lars Listener" })
        -- Every copy counts the same listeners for each station, once each
        -- host has said its count again with its next heartbeat.
        net:Advance(30)
        for _, ctx in ipairs(net.clients) do
            local counts = {}
            for _, station in ipairs(ctx:Module("Station"):GetStations()) do
                counts[#counts + 1] = station.djName .. "=" .. station.listeners
            end
            T.same(counts, { "Gil Master=1", "Olive Officer=1", "Otto Other=1" }, ctx.wow.player.name)
        end
        net:AssertNoErrors()
    end)

    T.it("refuses a ninth guild station with 'full', before and after the air check", function()
        local officers = {}
        for index = 1, 8 do
            officers[index] = { name = "Dj" .. string.char(64 + index), realm = "Deck" }
        end
        local ctx = listener({ player = { name = "Olive", realm = "Officer", rankIndex = 1 } })
        for _, officer in ipairs(officers) do
            ctx.wow:AddGuildMember(officer, 1)
        end
        ctx:Module("Roster"):ScanRoster()
        local t = now(ctx)
        for index = 1, 7 do
            ctx:AddonMessage(officers[index], ctx:StateText({ station = t - 100 + index }))
        end
        -- Seven are on: the check goes ahead, and an eighth starts meanwhile.
        T.equal(ctx:Module("Booth"):Request(), "checking")
        ctx.wow:Advance(1)
        ctx:AddonMessage(officers[8], ctx:StateText({ station = t + 1 }))
        ctx.wow:Advance(4)
        T.falsy(ctx:Module("Booth"):IsOnAir())
        T.truthy(ctx:Said("The guild already has 8 stations on air"))
        -- Eight are on: refused at once.
        T.equal(ctx:Module("Booth"):Request(), "full")
        ctx.wow.chat = {}
        ctx:Slash("dj")
        T.truthy(ctx:Said("The guild already has 8 stations on air"))
        ctx.ns.UI:ShowPage("dj")
        ctx.wow:Advance(0.2)
        local booth = ctx.ns.UI.window.pages.dj.booth
        T.falsy(booth.air:IsEnabled(), "the button cannot start a ninth")
        T.contains(booth.next:GetText(), "as many stations on air as it may")
        -- One ends: there is room again.
        ctx:AddonMessage(officers[3], ctx:Module("Comm").Encode("E", { station = t - 97, rev = 2 }))
        T.equal(ctx:Module("Booth"):Request(), "checking")
        ctx.wow:Advance(5)
        T.truthy(ctx:Module("Booth"):IsOnAir())
        T.equal(ctx:Module("Station"):CountLive("guild"), 8)
        ctx:AssertNoErrors()
    end)

    T.it("keeps a party to one station, beside the guild's", function()
        local net = guild({
            { name = "Stray", realm = "Loner", guildless = true },
            { name = "Wanda", realm = "Wanderer", guildless = true },
        })
        goOnAir(net, net.Gil)
        goOnAir(net, net.Olive)
        net:Party({ "Mo", "Stray", "Wanda" })
        net:Advance(5)
        -- Two party members go on air in the same moment: one keeps the air.
        T.equal(net.Stray:Module("Booth"):Request(), "checking")
        T.equal(net.Wanda:Module("Booth"):Request(), "checking")
        net:Advance(10)
        local djs = 0
        for _, name in ipairs({ "Stray", "Wanda" }) do
            if net[name]:Module("Booth"):IsOnAir() then
                djs = djs + 1
            end
        end
        T.equal(djs, 1, "one DJ in a party")
        for _, name in ipairs({ "Mo", "Stray", "Wanda" }) do
            T.equal(net[name]:Module("Station"):CountLive("party"), 1, name)
        end
        -- Mo, in both, hears the party's station (as before) and knows the
        -- guild's two.
        T.equal(view(net.Mo).room, "party")
        T.equal(net.Mo:Module("Station"):CountLive("guild"), 2)
        T.equal(net.Mo:Module("Station"):GetStations()[1].room, "party", "the party's station is listed first")
        -- A party member cannot simply start a second one.
        local other = net.Stray:Module("Booth"):IsOnAir() and net.Wanda or net.Stray
        T.equal(other:Module("Booth"):Request("party"), "taken")
        net:AssertNoErrors()
    end)
end)

T.describe("Stations: which one is heard", function()
    --- Lets a client that has just logged in (settle = false) run until its
    --- login greeting has gone out; returns the moment it did (uptime).
    local function untilGreeted(ctx)
        for _ = 1, 60 do
            if #ctx:Sent("Q") > 0 then
                return ctx:Sent("Q")[1].at
            end
            ctx.wow:Advance(0.25)
        end
        error("no greeting")
    end

    --- A STATE as a host of protocol 2 sends it, saying how many listen.
    local function hosted(ctx, id, listeners)
        return ctx:StateText({ station = id, listeners = listeners })
    end

    T.it("picks the busiest by what the hosts say, 3 s after asking", function()
        local ctx = listener({ settle = false })
        local asked = untilGreeted(ctx)
        local t = now(ctx)
        -- The answers to the greeting: nobody has said to this copy yet that
        -- they listen, but the hosts know their listeners.
        ctx:AddonMessage(DJ, hosted(ctx, t - 100, 1))
        ctx:AddonMessage(RIVAL, hosted(ctx, t - 50, 4))
        ctx.wow:Advance(asked + 2.9 - ctx.wow.uptime)
        T.isNil(ctx:Module("Station"):GetSession(), "the other answers may still be coming")
        T.truthy(view(ctx).choosing)
        T.equal(ctx.ns.UI.OnAirText(view(ctx)), "Finding the busiest station...")
        local counts = {}
        for index, station in ipairs(ctx:Module("Station"):GetStations()) do
            counts[index] = station.listeners
        end
        T.same(counts, { 1, 4 }, "the Stations page shows the hosts' counts at once")
        ctx.wow:Advance(0.2)
        T.equal(view(ctx).djName, "Rita Rival", "four listeners against one")
        T.truthy(ctx:Said("Rita Rival is on air (Rita's Station)"))
        T.falsy(view(ctx).chosen, "picked by the addon")
        ctx:AssertNoErrors()
    end)

    T.it("counts a station's listeners as the more of what its host says and what this copy heard", function()
        local ctx = listener({ settle = false })
        ctx.wow:Advance(1)
        local t = now(ctx)
        local dee, rita = t - 100, t - 50
        -- Dee's last programme went out before two of these three tuned in.
        ctx:AddonMessage(DJ, hosted(ctx, dee, 1))
        ctx:AddonMessage(RIVAL, hosted(ctx, rita, 2))
        says(ctx, ANA, dee)
        says(ctx, BO, dee)
        says(ctx, CY, dee)
        local counts = {}
        for index, station in ipairs(ctx:Module("Station"):GetStations()) do
            counts[index] = station.listeners
        end
        T.same(counts, { 3, 2 })
        untilGreeted(ctx)
        ctx.wow:Advance(3.5)
        T.equal(view(ctx).djName, "Dee Jay", "three heard here against two said by the host")
        ctx:AssertNoErrors()
    end)

    T.it("waits up to 10 s when no station has answered within 3 s, and reads a missing count as 0", function()
        local ctx = listener({ settle = false })
        local asked = untilGreeted(ctx)
        ctx.wow:Advance(asked + 4 - ctx.wow.uptime)
        T.isNil(ctx:Module("Station"):GetSession())
        -- A late answer, from a copy that does not say how many listen.
        local t = now(ctx)
        ctx:AddonMessage(RIVAL, "2;S;" .. (t - 50) .. ";1;0;0;0;0;0;0;1;0.4.0")
        ctx:AddonMessage(DJ, hosted(ctx, t - 100, 0))
        T.equal(ctx:Module("Station"):GetStations()[2].listeners, 0)
        ctx.wow:Advance(asked + 9.9 - ctx.wow.uptime)
        T.isNil(ctx:Module("Station"):GetSession(), "still within the 10 s")
        ctx.wow:Advance(0.2)
        T.equal(view(ctx).djName, "Dee Jay", "as many listeners: the oldest")
        ctx:AssertNoErrors()
    end)

    T.it("says in every programme how many listen to it, answers to a question included", function()
        local ctx = listener({ player = { name = "Olive", realm = "Officer", rankIndex = 1 } })
        ctx.wow.randomValue = 0 -- answers without a random wait
        ctx:Module("Booth"):Request()
        ctx.wow:Advance(5)
        local id = ctx:LastSent("S").station
        T.equal(ctx:LastSent("S").listeners, 0)
        says(ctx, ANA, id)
        says(ctx, BO, id)
        says(ctx, CY, id + 1) -- another station's
        ctx.wow:Advance(2)
        ctx:ClearSent()
        ctx:AddonMessage(MEMBER, "2;Q;0.4.0")
        ctx.wow:Advance(0.1)
        T.equal(#ctx:Sent("S"), 1)
        T.equal(ctx:LastSent("S").listeners, 2)
        says(ctx, ANA, id, false)
        ctx.wow:Advance(30)
        T.equal(ctx:LastSent("S").listeners, 1, "and with every heartbeat")
        ctx:AssertNoErrors()
    end)

    T.it("with as many listeners each, picks the oldest station", function()
        local ctx = listener({ settle = false })
        ctx.wow:Advance(2)
        local t = now(ctx)
        ctx:AddonMessage(RIVAL, ctx:StateText({ station = t - 50 }))
        ctx:AddonMessage(DJ, ctx:StateText({ station = t - 100 }))
        ctx.wow:Advance(17)
        T.equal(view(ctx).djName, "Dee Jay")
    end)

    T.it("does not hop while a station plays, however busy another becomes", function()
        local ctx = listener()
        local t = now(ctx)
        local dee, rita = t - 100, t - 50
        ctx:AddonMessage(DJ, ctx:StateText({ station = dee, track = 1, startAt = t + 3, duration = 101 }))
        ctx:AddonMessage(RIVAL, ctx:StateText({ station = rita, track = 2, startAt = t + 3, duration = 60 }))
        for _, who in ipairs({ ANA, BO, CY, MEMBER }) do
            says(ctx, who, rita)
        end
        for _ = 1, 3 do
            ctx.wow:Advance(25)
            ctx:AddonMessage(DJ, ctx:StateText({ station = dee, track = 1, startAt = t + 3, duration = 101 }))
            ctx:AddonMessage(RIVAL, ctx:StateText({ station = rita, track = 2, startAt = t + 3, duration = 60 }))
        end
        T.equal(view(ctx).djName, "Dee Jay")
        T.equal(playing(ctx), 1)
        -- Tuning out and in again keeps it too: the station is still on.
        ctx:Module("Station"):TuneOut()
        ctx:Module("Station"):TuneIn()
        T.equal(view(ctx).djName, "Dee Jay")
    end)

    T.it("keeps the player's pick until that station ends, then hears the busiest", function()
        local ctx = listener()
        local t = now(ctx)
        local dee, rita, otto = t - 100, t - 50, t - 20
        ctx:AddonMessage(DJ, ctx:StateText({ station = dee }))
        ctx:AddonMessage(RIVAL, ctx:StateText({ station = rita }))
        says(ctx, ANA, dee)
        says(ctx, BO, otto)
        says(ctx, CY, otto)
        T.equal(view(ctx).djName, "Dee Jay", "the first one heard, with nothing else to go by")
        T.truthy(ctx:Module("Station"):TuneTo(key(rita)))
        T.equal(view(ctx).djName, "Rita Rival")
        T.truthy(view(ctx).chosen)
        -- A busier station appears: the pick holds.
        ctx:AddonMessage(OTTO, ctx:StateText({ station = otto }))
        T.equal(view(ctx).djName, "Rita Rival")
        -- The picked station ends: the busiest is heard, by the addon's choice.
        ctx:AddonMessage(RIVAL, ctx:Module("Comm").Encode("E", { station = rita, rev = 2 }))
        T.equal(view(ctx).djName, "Otto Other")
        T.falsy(view(ctx).chosen)
        T.isNil(ctx:Module("Station").choice)
        -- And when that one ends too, the next busiest.
        ctx:AddonMessage(OTTO, ctx:Module("Comm").Encode("E", { station = otto, rev = 2 }))
        T.equal(view(ctx).djName, "Dee Jay")
        ctx:AssertNoErrors()
    end)

    T.it("hears the busiest station when the player's own ends", function()
        local ctx = listener({ player = { name = "Olive", realm = "Officer", rankIndex = 1 } })
        local t = now(ctx)
        ctx:AddonMessage(DJ, ctx:StateText({ station = t - 100 }))
        ctx:AddonMessage(RIVAL, ctx:StateText({ station = t - 50 }))
        says(ctx, ANA, t - 50)
        T.equal(ctx:Module("Booth"):Request(), "checking")
        ctx.wow:Advance(5)
        T.truthy(view(ctx).mine, "on air, the DJ hears their own")
        local ok, why = ctx:Module("Station"):TuneTo(key(t - 100))
        T.falsy(ok)
        T.equal(why, "onair")
        ctx:Module("Booth"):GoOffAir()
        T.equal(view(ctx).djName, "Rita Rival")
        ctx:AssertNoErrors()
    end)

    T.it("tunes in to a picked station when the player was tuned out", function()
        local ctx = listener()
        local t = now(ctx)
        ctx:AddonMessage(DJ, ctx:StateText({ station = t - 100 }))
        ctx:AddonMessage(RIVAL, ctx:StateText({ station = t - 50 }))
        ctx:Module("Station"):TuneOut()
        T.truthy(ctx:Module("Station"):TuneTo(key(t - 50)))
        T.truthy(ctx.ns.Settings:Get("tunedIn"))
        T.equal(view(ctx).djName, "Rita Rival")
        T.same({ ctx:Module("Station"):TuneTo("guild:42") }, { false, "unknown" })
    end)
end)

T.describe("Stations: back from a long chat lockdown", function()
    --- Olive's station, which everybody tuned in to, and Gil's, which began
    --- later and nobody hears. Lars is the one who goes into a dungeon.
    local function twoStations()
        local net = guild()
        goOnAir(net, net.Olive)
        net.Olive:Module("Booth"):Play(1)
        net:Advance(2)
        goOnAir(net, net.Gil)
        net.Gil:Module("Booth"):Play(2)
        net:Advance(10)
        return net
    end

    local function dungeon(net, seconds)
        net.Lars.wow.chatLockdown = true
        net:Advance(seconds)
        T.falsy(view(net.Lars).onAir, "everything was lost meanwhile")
        net.Lars.wow.chatLockdown = false
        net.Lars.wow:Fire("ADDON_RESTRICTION_STATE_CHANGED", 5, 0)
    end

    T.it("keeps the player's own pick across their lockdown", function()
        local net = twoStations()
        T.truthy(net.Lars:Module("Station"):TuneTo(stationOf(net.Gil)))
        net:Advance(5)
        -- Gil's station answers first, Olive's (the busier) last.
        net.Olive.wow.randomValue, net.Gil.wow.randomValue = 0.99, 0
        dungeon(net, 400)
        net:Advance(15)
        T.equal(view(net.Lars).djName, "Gil Master", "the pick again")
        T.truthy(view(net.Lars).chosen)
        net:AssertNoErrors()
    end)

    T.it("waits for the answers as at login, and picks the busiest", function()
        local net = twoStations()
        T.equal(view(net.Lars).djName, "Olive Officer")
        -- The quieter station answers first.
        net.Olive.wow.randomValue, net.Gil.wow.randomValue = 0.99, 0
        dungeon(net, 400)
        net:Advance(1.5)
        T.isNil(net.Lars:Module("Station"):GetSession(), "waits for the others")
        net:Advance(13.5)
        T.equal(view(net.Lars).djName, "Olive Officer", "the busiest")
        T.falsy(view(net.Lars).chosen)
        net:AssertNoErrors()
    end)
end)

T.describe("Stations: a station's age", function()
    T.it(
        "believes nobody else under the number of a station that has been on a while, even just after login",
        function()
            local net = guild()
            goOnAir(net, net.Olive)
            net.Olive:Module("Booth"):Play(1)
            net:Advance(40)
            local late = net:Join({ name = "Lena", realm = "Late", rankIndex = 3 })
            net:Advance(12)
            T.equal(view(late).djName, "Olive Officer")
            -- Lena has known the station a few seconds; it is 40 s old. (Gil's
            -- name sorts first: in two stations that began together, his would
            -- keep the number.)
            local snapshot = net.Olive:Module("Booth"):Snapshot()
            snapshot.rev = snapshot.rev + 10
            net.Gil:Module("Comm"):SendState(snapshot, "guild")
            net:Advance(1)
            T.equal(view(late).djName, "Olive Officer")
            T.equal(#late:Module("Station"):GetStations(), 1)
            net:AssertNoErrors()
        end
    )
end)

T.describe("Stations: names", function()
    T.it("calls a station after its DJ until it is named", function()
        local ctx = listener({ player = { name = "Olive", realm = "Officer", rankIndex = 1 } })
        T.equal(ctx:Module("Booth"):GetStationName(), "Olive's Station")
        ctx:Module("Booth"):Request()
        ctx.wow:Advance(5)
        T.equal(ctx:LastSent("S").name, "Olive's Station")
        T.equal(view(ctx).stationName, "Olive's Station")
        -- A copy that sends no name (or an empty one) is called after its DJ.
        ctx:AddonMessage(DJ, ctx:StateText({ station = now(ctx) - 30 }))
        T.equal(ctx:Module("Station"):GetStations()[1].name, "Dee's Station")
    end)

    T.it("sends a new name at once when the DJ renames the station on air", function()
        local net = guild()
        goOnAir(net, net.Olive)
        local rev = net.Olive:LastSent("S").rev
        net.Olive:ClearSent()
        net.Olive:Slash("station name Raid Night")
        T.truthy(net.Olive:Said("Your station is called: Raid Night"))
        local state = net.Olive:LastSent("S")
        T.equal(state.name, "Raid Night")
        T.equal(state.rev, rev + 1, "a change within the station")
        net:Advance(1)
        for _, ctx in ipairs(net.clients) do
            T.equal(view(ctx).stationName, "Raid Night", ctx.wow.player.name)
        end
        T.equal(net.Mo.ns.UI.OnAirText(view(net.Mo)), "On air: Raid Night (Olive Officer)")
        -- Without a name it is called after the DJ again.
        net.Olive:Slash("station name")
        net:Advance(1)
        T.equal(view(net.Mo).stationName, "Olive's Station")
        net:AssertNoErrors()
    end)

    T.it("keeps a name clean and short", function()
        local ctx = listener({ player = { name = "Olive", realm = "Officer", rankIndex = 1 } })
        local Booth, Settings = ctx:Module("Booth"), ctx.ns.Settings
        T.equal(Booth:SetStationName("  Late;Night|cffff0000\nRadio  "), "LateNightcffff0000Radio")
        T.equal(Booth:SetStationName(string.rep("x", 40)), string.rep("x", 32))
        T.equal(Booth:SetStationName(string.rep("é", 40)), string.rep("é", 32), "characters, not bytes")
        T.equal(Booth:SetStationName("   "), "Olive's Station")
        T.equal(Settings:Get("stationName"), "")
        T.falsy(Settings:Set("stationName", "Semi;colon"), "only a clean name is stored")
        T.falsy(Settings:Set("stationName", string.rep("x", 33)))
        T.truthy(Settings:Set("stationName", "Raid Night"))
        local saved = H.Boot({ saved = { schema = 2, settings = { stationName = "Bad|name" } } })
        T.equal(saved.ns.Settings:Get("stationName"), "", "repaired on load")
        ctx:AssertNoErrors()
    end)

    T.it("names the station in My station's box, on Now Playing, in the mini player and the minimap tooltip", function()
        local ctx = listener({ player = { name = "Olive", realm = "Officer", rankIndex = 1 } })
        ctx.ns.UI:ShowPage("dj")
        ctx.wow:Advance(0.2)
        local box = ctx.ns.UI.window.pages.dj.booth.name.box
        T.equal(box.hint:GetText(), "Olive's Station")
        box:SetText("Raid Night")
        box:GetScript("OnEnterPressed")(box)
        T.equal(ctx.ns.Settings:Get("stationName"), "Raid Night")
        box:GetScript("OnEnter")(box)
        box:GetScript("OnLeave")(box)

        ctx.ns.UI:ShowPage("now")
        local page = ctx.ns.UI.window.pages.now
        local t = now(ctx)
        ctx:AddonMessage(
            DJ,
            ctx:StateText({ station = t, track = 1, startAt = t + 3, duration = 101, name = "Deep Cuts" })
        )
        ctx.wow:Advance(5)
        T.equal(page.now.status:GetText(), "On air: Deep Cuts (Dee Jay)")
        T.contains(ctx.ns.UI.Mini.frame.sub:GetText(), "Deep Cuts")
        -- The minimap tooltip says it the same way.
        local button = ctx.ns.UI.minimapButton
        button:GetScript("OnEnter")(button)
        button:GetScript("OnLeave")(button)
        ctx:AssertNoErrors()
    end)
end)

T.describe("Stations: the booth's name box", function()
    local function booth(ctx)
        ctx.ns.UI:ShowPage("dj")
        ctx.wow:Advance(0.2)
        return ctx.ns.UI.window.pages.dj.booth
    end

    T.it("keeps a name typed and not confirmed when Start my station is clicked", function()
        local ctx = listener({ player = { name = "Olive", realm = "Officer", rankIndex = 1 } })
        local box = booth(ctx)
        local field = box.name.box
        field:SetFocus()
        field:SetText("Raid Mix") -- typed, no Enter
        ctx.wow:Advance(1) -- the window refreshes while the box has focus
        T.equal(field:GetText(), "Raid Mix", "what is being typed is left alone")
        box.air:Click()
        T.falsy(field:HasFocus())
        T.equal(ctx.ns.Settings:Get("stationName"), "Raid Mix")
        ctx.wow:Advance(6)
        T.truthy(ctx:Module("Booth"):IsOnAir())
        T.equal(ctx:Module("Booth"):GetStationName(), "Raid Mix")
        T.equal(field:GetText(), "Raid Mix", "and the box still shows it")
        ctx:AssertNoErrors()
    end)

    T.it("keeps a name when the player clicks elsewhere, and Escape puts the saved one back", function()
        local ctx = listener({ player = { name = "Olive", realm = "Officer", rankIndex = 1 } })
        local field = booth(ctx).name.box
        field:SetFocus()
        field:SetText("Deep Cuts")
        field:ClearFocus() -- clicked elsewhere
        T.equal(ctx.ns.Settings:Get("stationName"), "Deep Cuts")
        field:SetFocus()
        field:SetText("Oops")
        field:GetScript("OnEscapePressed")(field)
        T.equal(ctx.ns.Settings:Get("stationName"), "Deep Cuts")
        T.equal(field:GetText(), "Deep Cuts")
        ctx.wow:Advance(1)
        T.equal(field:GetText(), "Deep Cuts", "a refresh does not undo it")
        ctx:AssertNoErrors()
    end)

    T.it("renames a station on air from the box, and listeners see the new name", function()
        local net = H.Network({
            { name = "Olive", realm = "Officer", rankIndex = 1 },
            { name = "Pat", realm = "Listener", rankIndex = 3 },
        })
        net.Olive:Module("Booth"):Request()
        net:Advance(6)
        net.Olive:Module("Booth"):Play(1)
        net:Advance(20)
        T.equal(net.Pat:Module("Station"):GetView().stationName, "Olive's Station")
        local field = booth(net.Olive).name.box
        field:SetFocus()
        field:SetText("Night Shift")
        field:ClearFocus()
        net:Advance(3)
        T.equal(net.Pat:Module("Station"):GetView().stationName, "Night Shift")
        net:AssertNoErrors()
    end)
end)

T.describe("Stations: an officer closes one", function()
    T.it("ends a member's station: its DJ goes off air, and everybody drops it", function()
        local net = guild()
        net.Gil:Module("Policy"):Set(true)
        net:Advance(1)
        goOnAir(net, net.Mo)
        net.Mo:Module("Booth"):Play(1)
        goOnAir(net, net.Olive)
        net:Advance(6)
        T.equal(playing(net.Pat), 1)
        -- A member may not.
        local ok, why = net.Lars:Module("Station"):Close(stationOf(net.Mo))
        T.falsy(ok)
        T.equal(why, "rank")
        T.equal(#net.Lars:Sent("K"), 0)
        -- The guild master may.
        T.truthy(net.Gil:Module("Station"):Close(stationOf(net.Mo)))
        net:Advance(1)
        T.falsy(net.Mo:Module("Booth"):IsOnAir())
        T.truthy(net.Mo:Said("Gil Master closed your station"))
        T.equal(net.Mo:LastSent("E").reason, "closed")
        for _, ctx in ipairs(net.clients) do
            T.equal(ctx:Module("Station"):CountLive("guild"), 1, ctx.wow.player.name)
        end
        T.equal(view(net.Pat).djName, "Olive Officer", "Pat hears the station that is left")
        T.truthy(net.Pat:Said("An officer closed Mo's Station."))
        net:AssertNoErrors()
    end)

    T.it("drops a closed station even when its host's copy ignores it", function()
        local ctx = listener()
        local t = now(ctx)
        local policy = ctx:Module("Policy"):Get()
        policy.on, policy.at, policy.by = true, t, "Dee-Jay"
        ctx.ns.Events:Publish("POLICY_CHANGED", true)
        local text = ctx:StateText({ station = t, track = 1, startAt = t + 3, duration = 101 })
        ctx:AddonMessage(MEMBER, text)
        ctx.wow:Advance(5)
        T.equal(playing(ctx), 1)
        -- Not from a member, nor about somebody else's station, nor via a party.
        ctx:AddonMessage(ANA, "2;K;" .. t .. ";Mo-Member")
        ctx:AddonMessage(DJ, "2;K;" .. t .. ";Ana-Able")
        ctx:AddonMessage(DJ, "2;K;" .. t .. ";Mo-Member", "PARTY")
        T.equal(view(ctx).djName, "Mo Member")
        -- From an officer: dropped at once.
        ctx:AddonMessage(DJ, "2;K;" .. t .. ";Mo-Member")
        T.isNil(ctx:Module("Station"):GetSession())
        T.isNil(playing(ctx))
        T.equal(view(ctx).lastEnded.reason, "closed")
        T.equal(ctx.ns.UI.SongText(view(ctx)), "Nobody is on air")
        -- Its host keeps sending: it is not taken back.
        ctx.wow:Advance(30)
        ctx:AddonMessage(MEMBER, text)
        T.isNil(ctx:Module("Station"):GetSession())
        T.equal(#ctx:Module("Station"):GetStations(), 0)
        -- A new station of theirs is a new station.
        ctx:AddonMessage(MEMBER, ctx:StateText({ station = now(ctx) }))
        T.equal(view(ctx).djName, "Mo Member")
        ctx:AssertNoErrors()
    end)
end)

T.describe("Stations: copies of an older version", function()
    T.it("ignores their messages, but notes their versions for /glp status and /glp stations", function()
        local ctx = listener()
        local t = now(ctx)
        ctx:AddonMessage(RIVAL, "1;S;" .. t .. ";1;0;0;0;0;0;0;1;0.3.1;0")
        ctx:AddonMessage(ANA, "1;L;" .. t .. ";1;0.3.0")
        ctx:AddonMessage(BO, "1;E;" .. t .. ";2")
        ctx:AddonMessage(CY, "3;S;" .. t .. ";1;0;0;0;0;0;0;1;0.5.0;0")
        T.isNil(ctx:Module("Station"):GetSession())
        T.equal(#ctx:Module("Station"):GetStations(), 0)
        local Comm = ctx:Module("Comm")
        T.equal(Comm.counters.rejected.older_protocol, 3)
        T.equal(Comm.counters.rejected.newer_protocol, 1)
        T.same(Comm:GetOldCopies(), {
            { key = "Ana-Able", name = "Ana Able", version = "0.3.0" },
            { key = "Rita-Rival", name = "Rita Rival", version = "0.3.1" },
        })
        T.isNil(ctx:Module("Updates"):GetNewest(), "an older version is no news")
        local report = ctx.ns.Diagnostics:BuildText()
        T.contains(report, "on an old version (protocol 1, cannot hear the stations): 2 (0.3.0, 0.3.1)")
        T.contains(report, "protocol 2")
        T.falsy(report:find("Rita", 1, true), "the report keeps names out")
        ctx:Slash("stations")
        T.truthy(ctx:Said("cannot hear the stations: Ana Able (0.3.0), Rita Rival (0.3.1)"))
        ctx:AssertNoErrors()
    end)

    T.it("asks them in their own protocol when the player joins a guild, so they hear of the update", function()
        local ctx = H.Boot({ guild = false })
        ctx.wow.guild = { name = "New Friends", members = {}, officerRanks = { [1] = true }, flags = "full" }
        ctx.wow:Fire("PLAYER_GUILD_UPDATE", "player")
        ctx.wow:Advance(4)
        local texts = {}
        for _, message in ipairs(ctx:Sent("Q")) do
            texts[#texts + 1] = message.channel .. " " .. message.text
        end
        T.same(texts, { "GUILD 2;Q;0.1.0", "GUILD 1;Q;0.1.0" })
        ctx:AssertNoErrors()
    end)
end)

T.describe("Stations: the companion app", function()
    T.it("plays the SoundCloud track of the station heard here, and follows the player's pick", function()
        local ctx = listener({ helpers = true })
        local app = App.new(ctx.wow)
        app:Start()
        ctx.wow:Advance(5)
        local t = now(ctx)
        local dee = { station = t - 100, track = BASE + 111, startAt = t - 20, duration = 300 }
        local rita = { station = t - 50, track = BASE + 222, startAt = t - 10, duration = 300 }
        ctx:AddonMessage(DJ, ctx:StateText(dee))
        ctx:AddonMessage(RIVAL, ctx:StateText(rita))
        ctx.wow:Advance(1)
        T.equal(App.ReadState(assert(app:Last(0x03))).current.track, 111)
        T.equal(ctx:Module("Station"):GetRemoteProgramme().track, BASE + 111)
        T.truthy(ctx:Module("Station"):TuneTo(key(t - 50)))
        ctx.wow:Advance(1)
        T.equal(App.ReadState(assert(app:Last(0x03))).current.track, 222)
        T.equal(ctx:Module("Station"):GetRemoteProgramme().track, BASE + 222)
        ctx:AssertNoErrors()
    end)
end)

T.describe("Stations: the Stations page", function()
    local function open(ctx)
        ctx.ns.UI:ShowPage("stations")
        ctx.wow:Advance(0.2)
        return ctx.ns.UI.window.pages.stations
    end

    --- The heading of the listeners' list, which is on Now Playing; then
    --- back to the Stations page.
    local function listeners(ctx)
        ctx.ns.UI:ShowPage("now")
        ctx.wow:Advance(0.2)
        local heading = ctx.ns.UI.window.pages.now.listHeader:GetText()
        open(ctx)
        return heading
    end

    T.it("lists the stations with their DJ, song and listeners, and tunes in and ends them", function()
        local ctx = listener({ player = { name = "Olive", realm = "Officer", rankIndex = 1 } })
        local page = open(ctx)
        local t = now(ctx)
        ctx:AddonMessage(DJ, ctx:StateText({ station = t - 100, track = 1, startAt = t - 5, duration = 101 }))
        ctx:AddonMessage(RIVAL, ctx:StateText({ station = t - 50, name = "Late Show" }))
        says(ctx, ANA, t - 100)
        says(ctx, BO, t - 50)
        says(ctx, CY, t - 50)
        ctx.wow:Advance(0.5)
        local dee, rita = page.stations.rows[1], page.stations.rows[2]
        T.equal(page.stationsHeader:GetText(), "On air (2)")
        T.same(
            { dee.name:GetText(), dee.dj:GetText(), dee.song:GetText(), dee.count:GetText() },
            { "Dee's Station", "Dee Jay", "Song One", "2 listening" }
        )
        T.same({ rita.name:GetText(), rita.song:GetText(), rita.count:GetText() }, { "Late Show", "", "2 listening" })
        T.truthy(dee.marker:IsShown(), "the station heard here is marked")
        T.falsy(rita.marker:IsShown())
        T.falsy(dee.tune:IsShown(), "no Tune in for the one already heard")
        T.truthy(rita.tune:IsShown())
        T.truthy(dee.close:IsShown() and rita.close:IsShown(), "an officer may end them")
        T.equal(listeners(ctx), "Listening to Dee's Station (2)")
        T.contains(page.hint:GetText(), "You hear the busiest station")

        rita.tune:Click()
        ctx.wow:Advance(0.5)
        T.truthy(ctx:Said("Tuned in to Late Show (Rita Rival)."))
        T.truthy(page.stations.rows[2].marker:IsShown())
        T.equal(listeners(ctx), "Listening to Late Show (3)")

        ctx:ClearSent()
        page.stations.rows[1].close:Click()
        T.equal(ctx.wow.popups[1].text1, "End the station Dee's Station for everyone?")
        ctx.wow:AcceptPopup()
        ctx.wow:Advance(0.5)
        local close = ctx:LastSent("K")
        T.same({ close.station, close.host }, { t - 100, "Dee-Jay" })
        T.equal(page.stationsHeader:GetText(), "On air (1)")
        for _, row in ipairs({ dee, rita }) do
            for _, widget in ipairs({ row.tune, row.close }) do
                widget:GetScript("OnEnter")(widget)
                widget:GetScript("OnLeave")(widget)
            end
        end
        ctx:AssertNoErrors()
    end)

    T.it("offers no End to a member, and no Tune in while the player is on air", function()
        local member = listener()
        local page = open(member)
        local t = now(member)
        member:AddonMessage(DJ, member:StateText({ station = t - 100 }))
        member:AddonMessage(RIVAL, member:StateText({ station = t - 50 }))
        member.wow:Advance(0.5)
        T.falsy(page.stations.rows[1].close:IsShown())
        T.falsy(page.stations.rows[2].close:IsShown())

        local dj = listener({ player = { name = "Olive", realm = "Officer", rankIndex = 1 } })
        dj:AddonMessage(DJ, dj:StateText({ station = now(dj) - 100 }))
        dj:Module("Booth"):Request()
        dj.wow:Advance(5)
        local djPage = open(dj)
        local rows = djPage.stations.rows
        T.equal(rows[2].name:GetText(), "Olive's Station (yours)")
        T.falsy(rows[2].close:IsShown(), "an officer's own station ends with End my station")
        T.truthy(rows[1].tune:IsShown())
        T.falsy(rows[1].tune:IsEnabled(), "on air, the DJ hears their own")
        member:AssertNoErrors()
        dj:AssertNoErrors()
    end)
end)

T.describe("Stations: commands", function()
    T.it("lists the stations, tunes in by number or name, and names the player's own", function()
        local ctx = listener()
        ctx:Slash("stations")
        T.truthy(ctx:Said("No station is on air."))
        local t = now(ctx)
        ctx:AddonMessage(DJ, ctx:StateText({ station = t - 100, track = 2, startAt = t - 5, duration = 60 }))
        ctx:AddonMessage(RIVAL, ctx:StateText({ station = t - 50, name = "Late Show" }))
        says(ctx, ANA, t - 50)
        ctx.wow.chat = {}
        ctx:Slash("stations")
        T.truthy(ctx:Said("Stations on air (2):"))
        T.truthy(ctx:Said("1. Dee's Station, with Dee Jay, 1 listening: Song Two (you hear this one)"))
        T.truthy(ctx:Said("2. Late Show, with Rita Rival, 1 listening"))

        ctx:Slash("tune 2")
        T.equal(view(ctx).djName, "Rita Rival")
        T.truthy(ctx:Said("Tuned in to Late Show (Rita Rival)."))
        ctx:Slash("tune dee")
        T.equal(view(ctx).djName, "Dee Jay", "by the start of a name, the DJ's too")
        ctx:Slash("tune late show")
        T.equal(view(ctx).stationName, "Late Show")
        ctx.wow.chat = {}
        ctx:Slash("tune 7")
        T.truthy(ctx:Said("No station matches that"))
        ctx:Slash("tune zzz")
        T.truthy(ctx:Said("No station matches that"))
        -- The old meanings stay.
        ctx:Slash("tune out")
        T.falsy(ctx.ns.Settings:Get("tunedIn"))
        ctx:Slash("tune")
        T.truthy(ctx.ns.Settings:Get("tunedIn"))

        ctx:Slash("station")
        T.truthy(ctx:Said("Name your station: /glp station name"))
        T.truthy(ctx:Said("Your station is called: Pat's Station"))
        ctx:Slash("station name   The Lounge  ")
        T.equal(ctx.ns.Settings:Get("stationName"), "The Lounge")
        T.truthy(ctx:Said("Your station is called: The Lounge"))
        ctx:Slash("now")
        T.truthy(ctx:Said("Station: Late Show"))
        ctx:Slash("help")
        T.truthy(ctx:Said("/glp stations"))
        T.truthy(ctx:Said("name your station"))
        ctx:AssertNoErrors()
    end)

    T.it("says when two stations match a name", function()
        local ctx = listener()
        local t = now(ctx)
        ctx:AddonMessage(DJ, ctx:StateText({ station = t - 100, name = "Night A" }))
        ctx:AddonMessage(RIVAL, ctx:StateText({ station = t - 50, name = "Night B" }))
        ctx:Slash("tune night")
        T.truthy(ctx:Said("More than one station matches that"))
        ctx:Slash("tune night b")
        T.equal(view(ctx).djName, "Rita Rival")
    end)
end)
