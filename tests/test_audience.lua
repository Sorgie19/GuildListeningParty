-- Who is listening.
--
-- Every copy that follows a set and is tuned in says so to the guild (a
-- LISTEN message): a few seconds after it starts listening, then once a
-- minute, and again when somebody asks what is on. It says goodbye when the
-- player tunes out or logs out. From that, every copy keeps the same list.

local T = require("framework")
local H = require("helpers")

local DJ = { name = "Dee", realm = "Jay" } -- an officer
local RIVAL = { name = "Rita", realm = "Rival" } -- another officer
local ANA = { name = "Ana", realm = "Able" }
local BO = { name = "Bo", realm = "Baker" }

local function now(ctx)
    return math.floor(ctx.wow.time)
end

--- An ordinary member, Pat Plain, in a guild with two officers and two
--- other members.
local function listener(options)
    options = options or {}
    options.player = options.player or { name = "Pat", realm = "Plain", rankIndex = 3 }
    local ctx = H.Boot(options)
    ctx.wow:AddGuildMember(DJ, 1)
    ctx.wow:AddGuildMember(RIVAL, 1)
    ctx.wow:AddGuildMember(ANA, 3)
    ctx.wow:AddGuildMember(BO, 3)
    ctx:Module("Roster"):ScanRoster()
    return ctx
end

--- Dee goes on air (no song yet). Returns the set's number.
local function setStarts(ctx, by)
    local id = now(ctx) - 10
    ctx:AddonMessage(by or DJ, ctx:StateText({ station = id }))
    return id
end

--- Lets time pass with the DJ repeating the programme now and then, as a
--- live DJ's copy does (a silent DJ is given up after a while).
local function hold(ctx, id, seconds)
    local rest = seconds
    while rest > 0 do
        local step = math.min(30, rest)
        ctx.wow:Advance(step)
        rest = rest - step
        ctx:AddonMessage(DJ, ctx:StateText({ station = id }))
    end
end

--- A guild member says they are listening to set `session` (or, with `on`
--- false, that they have stopped).
local function says(ctx, who, session, on)
    local text = ctx:Module("Comm").Encode("L", { station = session, on = on ~= false, version = "0.1.0" })
    ctx:AddonMessage(who, assert(text))
end

--- The LISTEN messages this client sent, decoded.
local function said(ctx)
    local list = {}
    for index, message in ipairs(ctx:Sent("L")) do
        list[index] = assert(ctx:Module("Comm").Decode(message.text))
    end
    return list
end

--- The names on this client's list of listeners; its own is starred.
local function listed(ctx)
    local names = {}
    for index, entry in ipairs(ctx:Module("Audience"):GetView().listeners) do
        names[index] = entry.name .. (entry.me and "*" or "")
    end
    return names
end

T.describe("Listeners: the message", function()
    T.it("says which set, and whether listening or leaving", function()
        local Comm = H.Boot({ login = false }):Module("Comm")
        local text = Comm.Encode("L", { station = 1796000000, on = true, version = "0.1.0" })
        T.equal(text, "2;L;1796000000;1;0.1.0")
        T.same(Comm.Decode(text), { type = "L", station = 1796000000, on = true, version = "0.1.0" })
        T.equal(Comm.Decode("2;L;1796000000;0;0.1.0").on, false)
    end)

    T.it("is refused when it makes no sense", function()
        local Comm = H.Boot({ login = false }):Module("Comm")
        for text, reason in pairs({
            ["2;L;0;1;0.1.0"] = "bad_value", -- no set has number 0
            ["2;L;1796000000;2;0.1.0"] = "bad_value",
            ["2;L;1796000000;yes;0.1.0"] = "bad_value",
            ["2;L;soon;1;0.1.0"] = "bad_value",
            ["2;L;1796000000;1"] = "bad_schema",
            ["2;L"] = "bad_schema",
        }) do
            local message, why = Comm.Decode(text)
            T.isNil(message, text)
            T.equal(why, reason, text)
        end
    end)
end)

T.describe("Listeners: telling the guild", function()
    T.it("says so a few seconds after a set starts, not at once", function()
        local ctx = listener()
        local id = setStarts(ctx)
        T.equal(#said(ctx), 0)
        ctx.wow:Advance(3.4)
        T.equal(#said(ctx), 0)
        ctx.wow:Advance(0.2)
        T.same(said(ctx), { { type = "L", station = id, on = true, version = "0.1.0" } })
        ctx:AssertNoErrors()
    end)

    T.it("waits a random moment, so a whole guild does not speak at once", function()
        local early = listener()
        early.wow.randomValue = 0
        setStarts(early)
        early.wow:Advance(0.9)
        T.equal(#said(early), 0)
        early.wow:Advance(0.2)
        T.equal(#said(early), 1)

        local late = listener()
        late.wow.randomValue = 0.999
        setStarts(late)
        late.wow:Advance(5.9)
        T.equal(#said(late), 0)
        late.wow:Advance(0.2)
        T.equal(#said(late), 1)
    end)

    T.it("says it again once a minute for as long as it listens", function()
        local ctx = listener()
        setStarts(ctx)
        ctx.wow:Advance(185) -- at 3.5 s, then 63.5, 123.5 and 183.5
        T.equal(#said(ctx), 4)
        for _, message in ipairs(said(ctx)) do
            T.truthy(message.on)
        end
    end)

    T.it("says goodbye at once on tuning out, and hello again on tuning in", function()
        local ctx = listener()
        local id = setStarts(ctx)
        ctx.wow:Advance(10)
        ctx:ClearSent()
        ctx:Module("Station"):TuneOut()
        T.same(said(ctx), { { type = "L", station = id, on = false, version = "0.1.0" } })
        hold(ctx, id, 200)
        T.equal(#said(ctx), 1, "and then keeps quiet")
        ctx:Module("Station"):TuneIn()
        ctx.wow:Advance(4)
        T.equal(#said(ctx), 2)
        T.truthy(said(ctx)[2].on)
        ctx:AssertNoErrors()
    end)

    T.it("says nothing when the player tuned out before it had spoken", function()
        local ctx = listener()
        setStarts(ctx)
        ctx.wow:Advance(1)
        ctx:Module("Station"):TuneOut()
        ctx.wow:Advance(200)
        T.equal(#said(ctx), 0)
    end)

    T.it("says nothing for a player who is not tuned in", function()
        local ctx = listener({ saved = { schema = 2, settings = { tunedIn = false } } })
        setStarts(ctx)
        ctx.wow:Advance(200)
        T.equal(#said(ctx), 0)
    end)

    T.it("stops when the DJ goes off air, without a goodbye", function()
        local ctx = listener()
        local id = setStarts(ctx)
        ctx.wow:Advance(10)
        ctx:ClearSent()
        ctx:AddonMessage(DJ, ctx:Module("Comm").Encode("E", { station = id, rev = 2 }))
        ctx.wow:Advance(200)
        T.equal(#said(ctx), 0, "every copy dropped its list when the set ended")
    end)

    T.it("starts afresh for the DJ's new station", function()
        local ctx = listener()
        setStarts(ctx)
        ctx.wow:Advance(10)
        ctx:ClearSent()
        local second = now(ctx) -- the DJ went off air and on again; the end was lost
        ctx:AddonMessage(DJ, ctx:StateText({ station = second }))
        T.equal(#said(ctx), 0, "no goodbye for a station that is over")
        ctx.wow:Advance(4)
        T.same(said(ctx), { { type = "L", station = second, on = true, version = "0.1.0" } })
        ctx.wow:Advance(60)
        T.equal(#said(ctx), 2, "one a minute, not two")
    end)

    T.it("says goodbye to the station it leaves for another, and hello to the other", function()
        local ctx = listener()
        local first = setStarts(ctx)
        ctx.wow:Advance(10)
        local second = now(ctx)
        ctx:AddonMessage(RIVAL, ctx:StateText({ station = second }))
        ctx.wow:Advance(1)
        ctx:ClearSent()
        T.truthy(ctx:Module("Station"):TuneTo("guild:" .. second))
        T.same(said(ctx), { { type = "L", station = first, on = false, version = "0.1.0" } })
        ctx.wow:Advance(4)
        T.same(said(ctx)[2], { type = "L", station = second, on = true, version = "0.1.0" })
        ctx:AssertNoErrors()
    end)

    T.it("says it again for somebody who asks what is on, but not over and over", function()
        local ctx = listener()
        setStarts(ctx)
        ctx.wow:Advance(30) -- said hello at 3.5 s
        ctx:ClearSent()
        ctx:AddonMessage(ANA, "2;Q;0.1.0") -- Ana just logged in
        T.equal(#said(ctx), 0, "not at once")
        ctx.wow:Advance(3.6)
        T.equal(#said(ctx), 1)
        -- Three more people log in right after.
        ctx:AddonMessage(BO, "2;Q;0.1.0")
        ctx:AddonMessage(RIVAL, "2;Q;0.1.0")
        ctx:AddonMessage(ANA, "2;Q;0.1.0")
        ctx.wow:Advance(14.8)
        T.equal(#said(ctx), 1, "at most once in fifteen seconds")
        ctx.wow:Advance(0.4)
        T.equal(#said(ctx), 2, "one answer serves them all")
        ctx:AssertNoErrors()
    end)

    T.it("does not answer a question while not listening", function()
        local ctx = listener()
        ctx:AddonMessage(ANA, "2;Q;0.1.0")
        ctx.wow:Advance(30)
        T.equal(#said(ctx), 0, "off air")
        setStarts(ctx)
        ctx.wow:Advance(10)
        ctx:Module("Station"):TuneOut()
        ctx:ClearSent()
        ctx:AddonMessage(ANA, "2;Q;0.1.0")
        ctx.wow:Advance(30)
        T.equal(#said(ctx), 0, "tuned out")
    end)

    T.it("never lists the DJ as a listener of their own set", function()
        local ctx = listener({ player = { name = "Olive", realm = "Officer", rankIndex = 1 } })
        ctx:Module("Booth"):Request()
        ctx.wow:Advance(5)
        T.truthy(ctx:Module("Booth"):IsOnAir())
        ctx:Module("Booth"):Play(1)
        ctx.wow:Advance(200)
        T.equal(#said(ctx), 0)
        local view = ctx:Module("Audience"):GetView()
        T.truthy(view.mine)
        T.same(view.listeners, {})
        T.falsy(view.hidden)
    end)

    T.it("says goodbye when the player logs out", function()
        local ctx = listener()
        local id = setStarts(ctx)
        ctx.wow:Advance(10)
        ctx:ClearSent()
        ctx.wow:Fire("PLAYER_LOGOUT")
        T.same(said(ctx), { { type = "L", station = id, on = false, version = "0.1.0" } })
        ctx:AssertNoErrors()
    end)

    T.it("has no goodbye to say when it never said hello", function()
        local ctx = listener()
        setStarts(ctx)
        ctx.wow:Advance(1)
        ctx.wow:Fire("PLAYER_LOGOUT")
        T.equal(#said(ctx), 0)
        local idle = listener()
        idle.wow:Fire("PLAYER_LOGOUT")
        T.equal(#said(idle), 0)
    end)

    T.it("catches up after a dungeon, where the game blocks addon messages", function()
        local ctx = listener()
        ctx.wow.chatLockdown = true
        ctx.wow:Fire("ADDON_RESTRICTION_STATE_CHANGED", 5, 1)
        local id = now(ctx) - 10
        -- They were following the set before they went in.
        ctx:Module("Station"):Accept(ctx:Module("Roster"):KeyFor(ctx.wow:SenderName(DJ)), {
            station = id,
            rev = 1,
            track = 0,
            startAt = 0,
            duration = 0,
            next = 0,
            nextStartAt = 0,
            nextDuration = 0,
            flags = 0,
            offset = 0,
        }, 2)
        ctx.wow:Advance(30)
        T.equal(#said(ctx), 0, "nothing can be sent in there")
        ctx.wow.chatLockdown = false
        ctx.wow:Fire("ADDON_RESTRICTION_STATE_CHANGED", 5, 0)
        ctx.wow:Advance(70)
        T.truthy(#said(ctx) >= 1, "out again, it says so")
        T.equal(said(ctx)[1].station, id)
        ctx:AssertNoErrors()
    end)
end)

T.describe("Listeners: staying off the list", function()
    T.it("says nothing for a player who chose not to be listed", function()
        local ctx = listener({ saved = { schema = 2, settings = { showListening = false } } })
        setStarts(ctx)
        ctx.wow:Advance(200)
        T.equal(#said(ctx), 0)
        local view = ctx:Module("Audience"):GetView()
        T.same(view.listeners, {})
        T.truthy(view.hidden, "and tells them why they are not on their own list")
        ctx:AddonMessage(ANA, "2;Q;0.1.0")
        ctx.wow:Advance(30)
        T.equal(#said(ctx), 0)
    end)

    T.it("takes them off the list when they switch it off mid-set, and back on again", function()
        local ctx = listener()
        local id = setStarts(ctx)
        ctx.wow:Advance(10)
        T.same(listed(ctx), { "Pat Plain*" })
        ctx:ClearSent()
        ctx.ns.Settings:Set("showListening", false)
        T.same(said(ctx), { { type = "L", station = id, on = false, version = "0.1.0" } })
        T.same(listed(ctx), {})
        T.truthy(ctx:Module("Station"):GetView().onAir, "they still hear the station")
        ctx.ns.Settings:Set("showListening", true)
        ctx.wow:Advance(4)
        T.truthy(said(ctx)[2].on)
        T.same(listed(ctx), { "Pat Plain*" })
    end)

    T.it("is listed by default", function()
        T.equal(listener({ login = false }).ns.Settings:Get("showListening"), true)
    end)
end)

T.describe("Listeners: the list", function()
    T.it("is empty while nobody is on air", function()
        local ctx = listener()
        local view = ctx:Module("Audience"):GetView()
        T.falsy(view.onAir)
        T.same(view.listeners, {})
        T.isNil(view.djName)
        T.equal(ctx:Module("Audience"):GetCount(), 0)
    end)

    T.it("names the DJ, and the listeners in alphabetical order with the player among them", function()
        local ctx = listener()
        local id = setStarts(ctx)
        says(ctx, BO, id)
        says(ctx, ANA, id)
        local view = ctx:Module("Audience"):GetView()
        T.truthy(view.onAir)
        T.equal(view.djName, "Dee Jay")
        T.falsy(view.mine)
        T.same(listed(ctx), { "Ana Able", "Bo Baker", "Pat Plain*" })
        T.equal(ctx:Module("Audience"):GetCount(), 3)
        ctx:AssertNoErrors()
    end)

    T.it("does not list the DJ, whatever their copy says", function()
        local ctx = listener()
        local id = setStarts(ctx)
        says(ctx, DJ, id)
        T.same(listed(ctx), { "Pat Plain*" })
    end)

    T.it("takes somebody off when they say goodbye", function()
        local ctx = listener()
        local id = setStarts(ctx)
        says(ctx, ANA, id)
        says(ctx, BO, id)
        says(ctx, ANA, id, false)
        T.same(listed(ctx), { "Bo Baker", "Pat Plain*" })
        says(ctx, BO, id - 500, false) -- goodbye to some other set
        T.same(listed(ctx), { "Bo Baker", "Pat Plain*" })
    end)

    T.it("forgets somebody who has not been heard from for a while", function()
        local ctx = listener()
        local id = setStarts(ctx)
        says(ctx, ANA, id)
        says(ctx, BO, id)
        hold(ctx, id, 100)
        says(ctx, BO, id) -- Bo's copy repeats itself; Ana's has gone quiet
        hold(ctx, id, 49)
        T.same(listed(ctx), { "Ana Able", "Bo Baker", "Pat Plain*" }, "149 s: still there")
        hold(ctx, id, 2)
        T.same(listed(ctx), { "Bo Baker", "Pat Plain*" }, "past 150 s: gone")
        hold(ctx, id, 160)
        T.same(listed(ctx), { "Pat Plain*" })
        T.equal(next(ctx:Module("Audience").heard), nil, "and nothing is kept about them")
        ctx:AssertNoErrors()
    end)

    T.it("only shows listeners of the set that is on", function()
        local ctx = listener()
        local id = setStarts(ctx)
        says(ctx, ANA, id - 500) -- an older set
        says(ctx, BO, id + 500) -- one this copy knows nothing of
        T.same(listed(ctx), { "Pat Plain*" })
    end)

    T.it("shows somebody who spoke before the programme itself arrived", function()
        local ctx = listener()
        local id = now(ctx) - 10
        says(ctx, ANA, id)
        T.same(listed(ctx), {}, "off air as far as this copy knows")
        ctx:AddonMessage(DJ, ctx:StateText({ station = id }))
        T.same(listed(ctx), { "Ana Able", "Pat Plain*" })
    end)

    T.it("empties when the set ends, and a new set starts with an empty list", function()
        local ctx = listener()
        local id = setStarts(ctx)
        says(ctx, ANA, id)
        ctx:AddonMessage(DJ, ctx:Module("Comm").Encode("E", { station = id, rev = 2 }))
        T.same(listed(ctx), {})
        ctx.wow:Advance(5)
        ctx:AddonMessage(DJ, ctx:StateText({ station = now(ctx) }))
        T.same(listed(ctx), { "Pat Plain*" }, "Ana has not said she listens to this one")
    end)

    -- Protocol 2: one list per station (it used to be one for the guild's
    -- one set, which moved to the new DJ on a takeover).
    T.it("keeps a list per station, and shows the one of the station heard here", function()
        local ctx = listener()
        local first = setStarts(ctx)
        says(ctx, ANA, first)
        local second = now(ctx)
        ctx:AddonMessage(RIVAL, ctx:StateText({ station = second }))
        says(ctx, BO, second)
        says(ctx, DJ, second) -- Dee listens to Rita's station
        T.equal(ctx:Module("Audience"):GetView().djName, "Dee Jay", "no hopping")
        T.same(listed(ctx), { "Ana Able", "Pat Plain*" })
        local Audience = ctx:Module("Audience")
        T.equal(Audience:CountFor("guild", first, false), 1)
        T.equal(Audience:CountFor("guild", second, false), 2)
        T.truthy(ctx:Module("Station"):TuneTo("guild:" .. second))
        T.same(listed(ctx), { "Bo Baker", "Dee Jay", "Pat Plain*" })
        -- The host is never one of their own station's listeners.
        says(ctx, RIVAL, second)
        T.equal(Audience:CountFor("guild", second, false), 2)
    end)

    T.it("is not grown without end by a noisy copy", function()
        local ctx = listener()
        local id = setStarts(ctx)
        for round = 1, 40 do
            says(ctx, ANA, id + round)
        end
        local count = 0
        for _ in pairs(ctx:Module("Audience").heard) do
            count = count + 1
        end
        T.equal(count, 1, "one entry per guild member, however often they speak")
        ctx:AssertNoErrors()
    end)
end)

T.describe("Listeners: a guild", function()
    local function guild()
        local net = H.Network({
            { name = "Gil", realm = "Master", rankIndex = 0 },
            { name = "Olive", realm = "Officer", rankIndex = 1 },
            { name = "Mo", realm = "Member", rankIndex = 3 },
            { name = "Pat", realm = "Plain", rankIndex = 3 },
        })
        T.equal(net.Olive:Module("Booth"):Request(), "checking")
        net:Advance(4.5)
        T.truthy(net.Olive:Module("Booth"):IsOnAir())
        return net
    end

    --- Checks that every online copy shows the same listeners (given without
    --- the star each copy puts on its own name).
    local function everyoneSees(net, expected, why)
        for _, ctx in ipairs(net.clients) do
            if not ctx.offline then
                local names = {}
                for index, entry in ipairs(ctx:Module("Audience"):GetView().listeners) do
                    names[index] = entry.name
                end
                T.same(names, expected, (why or "") .. " (as " .. ctx.wow.player.name .. " sees it)")
            end
        end
    end

    T.it("shows every copy the same list a few seconds after the DJ goes on air", function()
        local net = guild()
        -- Nobody has spoken yet: each copy knows of its own player only.
        T.same(listed(net.Mo), { "Mo Member*" })
        T.same(listed(net.Olive), {})
        net:Advance(7)
        everyoneSees(net, { "Gil Master", "Mo Member", "Pat Plain" })
        for _, ctx in ipairs(net.clients) do
            T.equal(ctx:Module("Audience"):GetView().djName, "Olive Officer")
        end
        T.same(listed(net.Mo), { "Gil Master", "Mo Member*", "Pat Plain" }, "each marks its own player")
        T.truthy(net.Olive:Module("Audience"):GetView().mine)
        net:AssertNoErrors()
    end)

    T.it("drops somebody who tunes out within a second, and brings them back", function()
        local net = guild()
        net:Advance(7)
        net.Pat:Module("Station"):TuneOut()
        net:Advance(0.5)
        everyoneSees(net, { "Gil Master", "Mo Member" })
        net.Pat:Module("Station"):TuneIn()
        net:Advance(7)
        everyoneSees(net, { "Gil Master", "Mo Member", "Pat Plain" })
    end)

    T.it("stays right through a long set", function()
        local net = guild()
        net.Olive:Module("Booth"):Play(1)
        net:Advance(600)
        everyoneSees(net, { "Gil Master", "Mo Member", "Pat Plain" })
        net:AssertNoErrors()
    end)

    T.it("shows a member who logs in mid-set who is there, and shows them to the others", function()
        local net = guild()
        net.Olive:Module("Booth"):Play(1)
        net:Advance(30)
        local late = net:Join({ name = "Lena", realm = "Late", rankIndex = 3 })
        net:Advance(20)
        T.same(listed(late), { "Gil Master", "Lena Late*", "Mo Member", "Pat Plain" })
        everyoneSees(net, { "Gil Master", "Lena Late", "Mo Member", "Pat Plain" })
        net:AssertNoErrors()
    end)

    T.it("drops somebody who logs out at once", function()
        local net = guild()
        net:Advance(7)
        net.Mo.wow:Fire("PLAYER_LOGOUT")
        net.Mo.offline = true
        net:Advance(0.5)
        everyoneSees(net, { "Gil Master", "Pat Plain" })
    end)

    T.it("drops somebody whose game simply vanished, after a while", function()
        local net = guild()
        net:Advance(7)
        net.Mo.offline = true -- pulled the plug: no goodbye
        net:Advance(100)
        everyoneSees(net, { "Gil Master", "Mo Member", "Pat Plain" }, "not yet")
        net:Advance(100)
        everyoneSees(net, { "Gil Master", "Pat Plain" })
    end)

    T.it("leaves out a member who chose not to be listed, though they hear the set", function()
        local net = guild()
        net.Pat.ns.Settings:Set("showListening", false)
        net.Olive:Module("Booth"):Play(1)
        net:Advance(10)
        everyoneSees(net, { "Gil Master", "Mo Member" })
        T.truthy(net.Pat:Module("Player"):GetCurrent(), "Pat hears the song")
        T.truthy(net.Pat:Module("Audience"):GetView().hidden)
    end)

    -- Protocol 2: no takeover in the guild (it used to make the old DJ a
    -- listener of the new one); a listener who starts a station leaves the
    -- list of the one they heard.
    T.it("drops a listener who starts a station of their own, which then has its own list", function()
        local net = guild()
        net:Advance(7)
        T.equal(net.Gil:Module("Booth"):Request(), "checking")
        net:Advance(8)
        T.truthy(net.Gil:Module("Booth"):IsOnAir())
        for _, name in ipairs({ "Olive", "Mo", "Pat" }) do
            local view = net[name]:Module("Audience"):GetView()
            T.equal(view.djName, "Olive Officer", name .. " stays with Olive's station")
            local names = {}
            for index, entry in ipairs(view.listeners) do
                names[index] = entry.name
            end
            T.same(names, { "Mo Member", "Pat Plain" }, name)
        end
        T.same(listed(net.Gil), {}, "nobody listens to Gil's yet")
        T.equal(net.Gil:Module("Audience"):GetView().djName, "Gil Master")
        net:AssertNoErrors()
    end)

    T.it("empties everywhere when the DJ goes off air", function()
        local net = guild()
        net:Advance(7)
        net.Olive:Module("Booth"):GoOffAir()
        net:Advance(1)
        everyoneSees(net, {})
        for _, ctx in ipairs(net.clients) do
            ctx:ClearSent()
        end
        net:Advance(200)
        for _, ctx in ipairs(net.clients) do
            T.equal(#ctx:Sent("L"), 0, ctx.wow.player.name .. " keeps quiet off air")
        end
    end)
end)

T.describe("Listeners: slash command", function()
    T.it("says who is on air and who is listening", function()
        local ctx = listener()
        ctx:Slash("who")
        T.truthy(ctx:Said("Off air"))
        local id = setStarts(ctx)
        ctx.wow.chat = {}
        ctx:Slash("who")
        T.truthy(ctx:Said("On air: Dee Jay"))
        T.truthy(ctx:Said("Listening (1): Pat Plain (you)"))
        says(ctx, ANA, id)
        ctx:Slash("who")
        T.truthy(ctx:Said("Listening (2): Ana Able, Pat Plain (you)"))
        ctx:AssertNoErrors()
    end)

    T.it("says so when nobody is listening", function()
        local ctx = listener()
        setStarts(ctx)
        ctx:Module("Station"):TuneOut()
        ctx:Slash("who")
        T.truthy(ctx:Said("Nobody else is tuned in yet."))
    end)

    T.it("tells the DJ it is them, and appears in the help", function()
        local ctx = listener({ player = { name = "Olive", realm = "Officer", rankIndex = 1 } })
        ctx:Module("Booth"):Request()
        ctx.wow:Advance(5)
        ctx:Slash("who")
        T.truthy(ctx:Said("On air: Olive Officer (you)"))
        ctx:Slash("help")
        T.truthy(ctx:Said("/glp who"))
    end)
end)

-- Protocol 2: the Listeners tab became the Stations tab. The listeners of
-- the station heard here are shown under the list of stations.
T.describe("Listeners: the window", function()
    --- Opens Now Playing, where the listeners are (or another page).
    --- Returns the window and the page that shows.
    local function open(ctx, page)
        ctx.ns.UI:ShowPage(page or "now")
        ctx.wow:Advance(0.2)
        return ctx.ns.UI.window, ctx.ns.UI.window.pages[ctx.ns.UI.page]
    end

    T.it("is on Now Playing, also under its old name, beside a page of stations", function()
        local ctx = listener()
        local window, page = open(ctx, "listeners")
        T.truthy(page:IsShown())
        T.equal(page, window.pages.now)
        T.falsy(window.pages.stations:IsShown())
        T.falsy(window.pages.settings:IsShown())
        T.equal(window.tabs.stations.label:GetText(), "Stations")
        T.equal(window.tabs.stations.badge:GetText(), "", "no count while nobody is on air")
        window.tabs.stations:Click()
        T.truthy(window.pages.stations:IsShown())
        window.tabs.now:Click()
        T.truthy(page:IsShown())
        ctx:AssertNoErrors()
    end)

    T.it("says nobody is on air", function()
        local ctx = listener()
        local _, page = open(ctx)
        T.equal(page.listHeader:GetText(), "Listening (0)")
        T.equal(page.empty:GetText(), "Tune in to a station to see who listens to it.")
        local _, stations = open(ctx, "stations")
        T.equal(stations.stationsHeader:GetText(), "On air (0)")
        T.truthy(stations.stationsEmpty:IsShown())
        ctx:AssertNoErrors()
    end)

    T.it("shows the station and its listeners, and keeps up as they come and go", function()
        local ctx = listener()
        local window, page = open(ctx)
        local id = setStarts(ctx)
        says(ctx, ANA, id)
        ctx.wow:Advance(0.5)
        local _, stations = open(ctx, "stations")
        T.equal(stations.stations.rows[1].name:GetText(), "Dee's Station")
        T.equal(stations.stations.rows[1].dj:GetText(), "Dee Jay")
        T.falsy(stations.stationsEmpty:IsShown())
        open(ctx)
        T.equal(page.listHeader:GetText(), "Listening to Dee's Station (2)")
        T.equal(page.list.rows[1].name:GetText(), "Ana Able")
        T.equal(page.list.rows[2].name:GetText(), "Pat Plain (you)")
        T.equal(page.empty:GetText(), "")
        T.equal(window.tabs.stations.badge:GetText(), "1")

        says(ctx, BO, id)
        ctx.wow:Advance(0.5)
        T.equal(page.listHeader:GetText(), "Listening to Dee's Station (3)")
        T.equal(page.list.rows[2].name:GetText(), "Bo Baker")
        open(ctx, "stations")
        T.equal(stations.stations.rows[1].count:GetText(), "3 listening")
        open(ctx)

        says(ctx, ANA, id, false)
        ctx.wow:Advance(0.5)
        T.equal(page.list.rows[1].name:GetText(), "Bo Baker")
        ctx:AssertNoErrors()
    end)

    T.it("shows the number of stations on the tab while another page is open", function()
        local ctx = listener()
        local window = open(ctx, "now")
        local id = setStarts(ctx)
        ctx:AddonMessage(RIVAL, ctx:StateText({ station = now(ctx) }))
        ctx.wow:Advance(0.5)
        T.equal(window.tabs.stations.badge:GetText(), "2")
        ctx:AddonMessage(DJ, ctx:Module("Comm").Encode("E", { station = id, rev = 2 }))
        ctx.wow:Advance(0.5)
        T.equal(window.tabs.stations.badge:GetText(), "1")
    end)

    T.it("tells the DJ the station is theirs, and when nobody has tuned in", function()
        local ctx = listener({ player = { name = "Olive", realm = "Officer", rankIndex = 1 } })
        ctx:Module("Booth"):Request()
        ctx.wow:Advance(5)
        local _, page = open(ctx)
        T.equal(page.empty:GetText(), "Nobody else is tuned in yet.")
        local _, stations = open(ctx, "stations")
        T.equal(stations.stations.rows[1].name:GetText(), "Olive's Station (yours)")
        T.falsy(stations.stations.rows[1].tune:IsShown())
        T.contains(stations.hint:GetText(), "You are on air, so you hear your own station")
        ctx:AssertNoErrors()
    end)

    T.it("scrolls a long list", function()
        local ctx = listener()
        local members = {}
        for index = 1, 60 do
            members[index] = { name = string.format("Member%02d", index), realm = "Crowd" }
            ctx.wow:AddGuildMember(members[index], 3)
        end
        ctx:Module("Roster"):ScanRoster()
        local _, page = open(ctx)
        local id = setStarts(ctx)
        for _, member in ipairs(members) do
            says(ctx, member, id)
        end
        ctx.wow:Advance(0.5)
        T.equal(page.listHeader:GetText(), "Listening to Dee's Station (61)")
        T.equal(page.list.rows[1].name:GetText(), "Member01 Crowd")
        page.list:GetScript("OnMouseWheel")(page.list, -5)
        T.equal(page.list.rows[1].name:GetText(), "Member16 Crowd")
        ctx:AssertNoErrors()
    end)

    T.it("explains to a hidden listener why they are not on the list, with the switch in Settings", function()
        local ctx = listener()
        local window, page = open(ctx)
        setStarts(ctx)
        ctx.wow:Advance(0.5)
        T.truthy(page.hint:GetText():find("dungeon or raid", 1, true))

        ctx.ns.UI:ShowSettings("listening")
        local found = false
        for _, control in ipairs(window.pages.settings.controls) do
            if control.label and control.label:GetText() == "Show me in the list of listeners" then
                found = true
                control:Click()
            end
        end
        T.truthy(found, "the checkbox is on the settings page")
        T.equal(ctx.ns.Settings:Get("showListening"), false)

        ctx.ns.UI:ShowPage("listeners")
        ctx.wow:Advance(0.5)
        T.truthy(page.hint:GetText():find("not on this list", 1, true))
        T.equal(page.listHeader:GetText(), "Listening to Dee's Station (0)")
        ctx:AssertNoErrors()
    end)
end)
