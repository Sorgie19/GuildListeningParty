-- The whole thing end to end: several copies of the addon in one guild,
-- passing real addon messages to each other.

local T = require("framework")
local H = require("helpers")

local function playing(ctx)
    local current = ctx:Module("Player"):GetCurrent()
    return current and current.trackId or nil
end

--- How far into its song a client is, in seconds.
local function position(ctx)
    return ctx:Module("Player"):GetElapsed()
end

--- Realm time at which a client last started a song.
local function startedAt(ctx)
    local record = ctx.wow.played[#ctx.wow.played]
    return record and record.time or nil
end

local function guild()
    return H.Network({
        { name = "Gil", realm = "Master", rankIndex = 0 },
        { name = "Olive", realm = "Officer", rankIndex = 1 },
        { name = "Mo", realm = "Member", rankIndex = 3 },
        { name = "Pat", realm = "Plain", rankIndex = 3 },
    })
end

local function goOnAir(net, ctx)
    T.equal(ctx:Module("Booth"):Request(), "checking")
    net:Advance(4.5)
    T.truthy(ctx:Module("Booth"):IsOnAir(), ctx.wow.player.name .. " should be on air")
end

-- Library used here: song 1 = 101 s, song 2 = 60 s, song 5 = 31 s.

T.describe("Guild radio: a set from start to finish", function()
    T.it("everyone hears the same song start at the same moment", function()
        local net = guild()
        goOnAir(net, net.Olive)
        for _, ctx in ipairs(net.clients) do
            local view = ctx:Module("Station"):GetView()
            T.truthy(view.onAir, ctx.wow.player.name .. " knows the station is on air")
            T.equal(view.djName, "Olive Officer")
        end
        T.truthy(net.Mo:Said("Olive Officer is on air"))

        net.Olive:Module("Booth"):Play(2)
        net:Advance(5)
        local reference = startedAt(net.Olive)
        for _, ctx in ipairs(net.clients) do
            T.equal(playing(ctx), 2, ctx.wow.player.name)
            T.near(startedAt(ctx), reference, 0.001, ctx.wow.player.name .. " started with the DJ")
        end
        net:AssertNoErrors()
    end)

    T.it("everyone changes songs together, song after song", function()
        local net = guild()
        goOnAir(net, net.Gil)
        net.Gil:Module("Booth"):Play(5) -- 31 s, then 1 (101 s), then 2 ...
        net:Advance(40)
        for _, ctx in ipairs(net.clients) do
            T.equal(playing(ctx), 1, ctx.wow.player.name)
            T.near(startedAt(ctx), startedAt(net.Gil), 0.001)
        end
        net:Advance(105)
        for _, ctx in ipairs(net.clients) do
            T.equal(playing(ctx), 2, ctx.wow.player.name)
            T.near(startedAt(ctx), startedAt(net.Gil), 0.001)
            T.equal(#ctx.wow.played, 3, ctx.wow.player.name .. " started each song exactly once")
        end
        net:AssertNoErrors()
    end)

    T.it("everyone goes quiet when the DJ stops, and when the DJ leaves", function()
        local net = guild()
        goOnAir(net, net.Olive)
        net.Olive:Module("Booth"):Play(1)
        net:Advance(20)
        net.Olive:Module("Booth"):Stop()
        net:Advance(1)
        for _, ctx in ipairs(net.clients) do
            T.isNil(playing(ctx), ctx.wow.player.name)
            T.truthy(ctx:Module("Station"):GetView().onAir)
        end
        net.Olive:Module("Booth"):Play(2)
        net:Advance(10)
        net.Olive:Module("Booth"):GoOffAir()
        net:Advance(1)
        for _, ctx in ipairs(net.clients) do
            T.isNil(playing(ctx), ctx.wow.player.name)
            T.falsy(ctx:Module("Station"):GetView().onAir, ctx.wow.player.name)
        end
        T.truthy(net.Pat:Said("Olive Officer went off air"))
        net:AssertNoErrors()
    end)

    T.it("uses very few messages", function()
        local net = guild()
        goOnAir(net, net.Olive)
        net.Olive:Module("Booth"):Play(1)
        for _, ctx in ipairs(net.clients) do
            ctx:ClearSent()
        end
        net:Advance(600) -- ten minutes of an unattended set
        T.truthy(#net.Olive:Sent() <= 30, "the DJ sent " .. #net.Olive:Sent())
        -- A listener only says "I am listening" once a minute, for the list
        -- of listeners.
        for _, ctx in ipairs({ net.Mo, net.Gil }) do
            local name = ctx.wow.player.name
            T.truthy(#ctx:Sent() <= 11, name .. " sent " .. #ctx:Sent())
            T.equal(#ctx:Sent("L"), #ctx:Sent(), name .. " sent something other than that")
        end
    end)
end)

T.describe("Guild radio: arriving late", function()
    T.it("a member who logs in mid-set is told what is on within seconds", function()
        local net = guild()
        goOnAir(net, net.Olive)
        net.Olive:Module("Booth"):Play(1)
        net:Advance(40)

        -- A fifth member logs in. Their copy greets the guild 8 s later and
        -- picks a station once the answers are in, 10 s after that.
        local late = net:Join({ name = "Lena", realm = "Late", rankIndex = 3 })
        net:Advance(12)
        T.equal(#late:Module("Station"):GetStations(), 1, "heard the DJ's answer to the login greeting")
        T.truthy(late:Module("Station"):GetView().choosing)
        net:Advance(8)
        local view = late:Module("Station"):GetView()
        T.truthy(view.onAir, "picked the station")
        T.equal(view.djName, "Olive Officer")
        net:Advance(10) -- at most ten seconds to the next join point
        T.equal(playing(late), 1)
        T.falsy(late:Module("Station"):GetView().behind)
        T.near(position(late), position(net.Olive), 0.01, "at the same spot of the song as the DJ")
        -- The next song starts for everyone at once.
        net:Advance(70)
        T.equal(playing(late), 2)
        T.near(startedAt(late), startedAt(net.Olive), 0.001)
        T.falsy(late:Module("Station"):GetView().behind)
        net:AssertNoErrors()
    end)

    T.it("a member who was tuned out joins the current song", function()
        local net = guild()
        net.Pat:Module("Station"):TuneOut()
        goOnAir(net, net.Gil)
        net.Gil:Module("Booth"):Play(1)
        net:Advance(30)
        T.isNil(playing(net.Pat))
        T.equal(net.Pat:Module("Station"):GetView().status, "tunedout")
        net.Pat:Module("Station"):TuneIn()
        T.equal(net.Pat:Module("Station"):GetView().status, "joining")
        net:Advance(10)
        T.equal(playing(net.Pat), 1)
        T.near(position(net.Pat), position(net.Gil), 0.01, "at the same spot of the song as the DJ")
    end)
end)

T.describe("Guild radio: who is on air", function()
    T.it("a member cannot go on air while the decks are closed", function()
        local net = guild()
        T.equal(net.Mo:Module("Booth"):Request(), "rank")
        net:Advance(5)
        for _, ctx in ipairs(net.clients) do
            T.falsy(ctx:Module("Station"):GetView().onAir)
        end
    end)

    T.it("an officer opens the decks and a member plays for the guild", function()
        local net = guild()
        T.truthy(net.Olive:Module("Policy"):Set(true))
        net:Advance(1)
        for _, ctx in ipairs(net.clients) do
            T.truthy(ctx:Module("Policy"):IsOpen(), ctx.wow.player.name)
        end
        goOnAir(net, net.Mo)
        net.Mo:Module("Booth"):Play(2)
        net:Advance(6)
        for _, ctx in ipairs(net.clients) do
            T.equal(playing(ctx), 2, ctx.wow.player.name)
            T.equal(ctx:Module("Station"):GetView().djName, "Mo Member")
        end
        net:AssertNoErrors()
    end)

    T.it("closing the decks takes a member off the air everywhere", function()
        local net = guild()
        net.Olive:Module("Policy"):Set(true)
        net:Advance(1)
        goOnAir(net, net.Mo)
        net.Mo:Module("Booth"):Play(1)
        net:Advance(10)
        net.Gil:Module("Policy"):Set(false)
        net:Advance(2)
        T.falsy(net.Mo:Module("Booth"):IsOnAir())
        T.truthy(net.Mo:Said("you may no longer DJ"))
        for _, ctx in ipairs(net.clients) do
            T.isNil(playing(ctx), ctx.wow.player.name)
            T.falsy(ctx:Module("Station"):GetView().onAir, ctx.wow.player.name)
        end
        net:AssertNoErrors()
    end)

    -- Protocol 2: several guild stations at once, and no takeover in the
    -- guild. These replace "a second member cannot cut in on the first", the
    -- two takeover tests and "... end up with one DJ".
    T.it("a second member starts a second station beside the first", function()
        local net = guild()
        net.Gil:Module("Policy"):Set(true)
        net:Advance(1)
        goOnAir(net, net.Mo)
        goOnAir(net, net.Pat)
        net:Advance(2)
        T.truthy(net.Mo:Module("Booth"):IsOnAir(), "nobody's air is taken")
        for _, ctx in ipairs(net.clients) do
            T.equal(ctx:Module("Station"):CountLive("guild"), 2, ctx.wow.player.name)
        end
        T.equal(net.Gil:Module("Station"):GetView().djName, "Mo Member", "Gil stays with the first")
        net:AssertNoErrors()
    end)

    T.it("an officer starts a station beside a member's, and the member's listeners stay", function()
        local net = guild()
        net.Gil:Module("Policy"):Set(true)
        net:Advance(1)
        goOnAir(net, net.Mo)
        net.Mo:Module("Booth"):Play(1)
        net:Advance(10)
        T.equal(net.Olive:Module("Booth"):Request(), "checking", "no takeover to confirm")
        net:Advance(4.5)
        T.truthy(net.Olive:Module("Booth"):IsOnAir())
        T.truthy(net.Mo:Module("Booth"):IsOnAir())
        T.falsy(net.Mo:Said("took over"))
        for _, name in ipairs({ "Gil", "Pat" }) do
            T.equal(net[name]:Module("Station"):GetView().djName, "Mo Member", name)
            T.equal(playing(net[name]), 1, name)
        end
        net.Olive:Module("Booth"):Play(2)
        net:Advance(6)
        T.equal(playing(net.Olive), 2, "the officer hears her own")
        T.equal(playing(net.Pat), 1)
        net:AssertNoErrors()
    end)

    T.it("two officers who go on air in the same moment end up with two stations, known to all", function()
        local net = guild()
        T.equal(net.Gil:Module("Booth"):Request(), "checking")
        T.equal(net.Olive:Module("Booth"):Request(), "checking")
        net:Advance(10)
        T.truthy(net.Gil:Module("Booth"):IsOnAir())
        T.truthy(net.Olive:Module("Booth"):IsOnAir())
        local gil, olive = net.Gil:Module("Booth").station, net.Olive:Module("Booth").station
        T.truthy(gil ~= olive, "two numbers, though they began in the same second")
        for _, ctx in ipairs(net.clients) do
            local keys = {}
            for index, station in ipairs(ctx:Module("Station"):GetStations()) do
                keys[index] = station.djName
            end
            table.sort(keys)
            T.same(keys, { "Gil Master", "Olive Officer" }, ctx.wow.player.name .. " knows both")
        end
        T.equal(net.Mo:Module("Station"):GetView().djName, net.Pat:Module("Station"):GetView().djName)
        net:AssertNoErrors()
    end)

    T.it("two members who go on air in the same moment end up with two stations", function()
        local net = guild()
        net.Gil:Module("Policy"):Set(true)
        net:Advance(1)
        net.Mo:Module("Booth"):Request()
        net.Pat:Module("Booth"):Request()
        net:Advance(40)
        T.truthy(net.Mo:Module("Booth"):IsOnAir())
        T.truthy(net.Pat:Module("Booth"):IsOnAir())
        for _, ctx in ipairs(net.clients) do
            T.equal(ctx:Module("Station"):CountLive("guild"), 2, ctx.wow.player.name)
        end
        net:AssertNoErrors()
    end)

    T.it("the station owner may DJ as an ordinary member, beside the others", function()
        local net = H.Network({
            { name = "Gil", realm = "Master", rankIndex = 0, owners = { "Pat-Plain" } },
            { name = "Mo", realm = "Member", rankIndex = 3, owners = { "Pat-Plain" } },
            { name = "Pat", realm = "Plain", rankIndex = 3, owners = { "Pat-Plain" } },
        })
        goOnAir(net, net.Gil)
        goOnAir(net, net.Pat)
        net.Pat:Module("Booth"):Play(5)
        net:Advance(6)
        T.truthy(net.Gil:Module("Booth"):IsOnAir())
        T.equal(playing(net.Pat), 5)
        T.truthy(net.Mo:Module("Station"):TuneTo(net.Pat:Module("Station"):GetSession().key))
        net:Advance(6)
        T.equal(net.Mo:Module("Station"):GetView().djName, "Pat Plain")
        T.falsy(net.Pat:Module("Policy"):Set(true), "but the owner's pass does not open the decks")
        net:AssertNoErrors()
    end)
end)

T.describe("Guild radio: things going wrong", function()
    T.it("a DJ who vanishes frees the air after a while", function()
        local net = guild()
        goOnAir(net, net.Olive)
        net.Olive:Module("Booth"):Play(5)
        net:Advance(10)
        net.Olive.offline = true -- pulled the plug: no goodbye
        net:Advance(60)
        T.truthy(net.Mo:Module("Station"):GetView().onAir, "not given up on yet")
        net:Advance(30)
        T.truthy(net.Mo:Module("Station"):GetView().lost)
        -- Another officer can simply go on air now; no takeover needed.
        T.equal(net.Gil:Module("Booth"):Request(), "checking")
        net:Advance(4.5)
        T.truthy(net.Gil:Module("Booth"):IsOnAir())
        T.equal(net.Mo:Module("Station"):GetView().djName, "Gil Master")
    end)

    T.it("a listener in a dungeon keeps the announced songs and catches up on leaving", function()
        local net = guild()
        goOnAir(net, net.Olive)
        net.Olive:Module("Booth"):Play(5) -- 31 s, then song 1 is announced
        net:Advance(10)
        net.Mo.wow.chatLockdown = true -- zones into a dungeon: no more messages
        net:Advance(30)
        T.equal(playing(net.Mo), 1, "the announced next song still started on time")
        T.near(startedAt(net.Mo), startedAt(net.Pat), 0.001)
        net.Olive:Module("Booth"):Play(2) -- the DJ changes course; Mo cannot hear that
        net:Advance(10)
        T.equal(playing(net.Pat), 2)
        T.equal(playing(net.Mo), 1)
        net.Mo.wow.chatLockdown = false
        net.Mo.wow:Fire("ADDON_RESTRICTION_STATE_CHANGED", 5, 0)
        net:Advance(6)
        T.equal(playing(net.Mo), 2, "caught up after asking what is on")
        net:AssertNoErrors()
    end)

    T.it("a listener whose copy lacks a song stays in step for the next one", function()
        local net = H.Network({
            { name = "Olive", realm = "Officer", rankIndex = 1 },
            {
                name = "Old",
                realm = "Version",
                rankIndex = 3,
                library = { tracks = { { id = 2, file = "002-two.ogg", title = "Song Two", duration = 60 } } },
            },
        })
        goOnAir(net, net.Olive)
        net.Olive:Module("Booth"):Play(5) -- Old does not have song 5
        net:Advance(10)
        T.isNil(playing(net.Old))
        T.equal(net.Old:Module("Station"):GetView().status, "missing")
        net.Olive:Module("Booth"):Play(2)
        net:Advance(6)
        T.equal(playing(net.Old), 2)
        T.near(startedAt(net.Old), startedAt(net.Olive), 0.001)
        net:AssertNoErrors()
    end)

    T.it("works the same on a client with realm names", function()
        local net = H.Network({
            { name = "Olive", realm = "Stormrage", rankIndex = 1 },
            { name = "Mo", realm = "Stormrage", rankIndex = 3 },
        }, { surnames = false })
        goOnAir(net, net.Olive)
        net.Olive:Module("Booth"):Play(2)
        net:Advance(6)
        T.equal(playing(net.Mo), 2)
        T.equal(net.Mo:Module("Station"):GetView().djName, "Olive")
        net:AssertNoErrors()
    end)
end)
