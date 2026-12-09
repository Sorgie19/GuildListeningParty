-- A set can be played for a party (or raid group) instead of the guild, and
-- the testing switch that lets every guild member DJ. Several copies of the
-- addon, some in the guild, some in a party, some in both, passing real
-- addon messages the way the game routes them: guild chat to the guild,
-- party chat to the party.

local T = require("framework")
local H = require("helpers")

local function playing(ctx)
    local current = ctx:Module("Player"):GetCurrent()
    return current and current.trackId or nil
end

--- Realm time at which a client last started a song.
local function startedAt(ctx)
    local record = ctx.wow.played[#ctx.wow.played]
    return record and record.time or nil
end

--- Four guild members (a guild master, an officer, two plain members) and
--- two characters that are in no guild.
local function world(options)
    local specs = {
        { name = "Gil", realm = "Master", rankIndex = 0 },
        { name = "Olive", realm = "Officer", rankIndex = 1 },
        { name = "Mo", realm = "Member", rankIndex = 3 },
        { name = "Pat", realm = "Plain", rankIndex = 3 },
        { name = "Stray", realm = "Loner", guildless = true },
        { name = "Wanda", realm = "Wanderer", guildless = true },
    }
    for _, spec in ipairs(specs) do
        for key, value in pairs(options or {}) do
            spec[key] = value
        end
    end
    return H.Network(specs)
end

local function goOnAir(net, ctx, room)
    T.equal(ctx:Module("Booth"):Request(room), "checking")
    net:Advance(4.5)
    T.truthy(ctx:Module("Booth"):IsOnAir(), ctx.wow.player.name .. " should be on air")
end

local function view(ctx)
    return ctx:Module("Station"):GetView()
end

--- The channels a client sent on, as a set.
local function channels(ctx)
    local seen = {}
    for _, message in ipairs(ctx.wow.sent) do
        seen[message.channel] = true
    end
    return seen
end

--- The sum of a table of counters.
local function total(counters)
    local sum = 0
    for _, count in pairs(counters) do
        sum = sum + count
    end
    return sum
end

local function listenerNames(ctx)
    local names = {}
    for index, listener in ipairs(ctx:Module("Audience"):GetView().listeners) do
        names[index] = listener.name
    end
    return names
end

-- Library used here: song 1 = 101 s, song 2 = 60 s, song 5 = 31 s.

T.describe("Party radio: a set for the party", function()
    T.it("somebody in no guild plays for their party, and the party hears it together", function()
        local net = world()
        net:Party({ "Wanda", "Stray", "Mo" })
        net:Advance(5)
        T.equal(net.Stray:Module("Booth"):GetRoom(), "party")
        goOnAir(net, net.Stray)
        net.Stray:Module("Booth"):Play(2)
        net:Advance(5)
        for _, name in ipairs({ "Stray", "Wanda", "Mo" }) do
            local ctx = net[name]
            T.equal(playing(ctx), 2, name)
            T.near(startedAt(ctx), startedAt(net.Stray), 0.001, name .. " started with the DJ")
            T.equal(view(ctx).djName, "Stray Loner", name)
            T.equal(view(ctx).room, "party", name)
        end
        T.truthy(net.Mo:Said("Stray Loner is on air"))
        T.truthy(net.Stray:Said("You are on air for your party"))
        net:AssertNoErrors()
    end)

    T.it("nobody outside the party hears it, and nothing is said in guild chat", function()
        local net = world()
        net:Party({ "Wanda", "Stray", "Mo" })
        net:Advance(5)
        local before = {}
        for _, ctx in ipairs(net.clients) do
            ctx:ClearSent()
            before[ctx] = total(ctx:Module("Comm").counters.received)
        end
        goOnAir(net, net.Stray)
        net.Stray:Module("Booth"):Play(2)
        net:Advance(20)
        for _, name in ipairs({ "Gil", "Olive", "Pat" }) do
            local ctx = net[name]
            T.isNil(playing(ctx), name)
            T.falsy(view(ctx).onAir, name)
            T.equal(total(ctx:Module("Comm").counters.received), before[ctx], name .. " received nothing")
        end
        T.same(channels(net.Stray), { PARTY = true })
        -- Mo is in the guild too, and still keeps the party's set to the party.
        T.same(channels(net.Mo), { PARTY = true })
        net:AssertNoErrors()
    end)

    T.it("a set for the guild is not heard by party members outside the guild", function()
        local net = world()
        net:Party({ "Olive", "Stray" })
        net:Advance(5)
        T.equal(net.Olive:Module("Booth"):GetRoom(), "guild")
        goOnAir(net, net.Olive)
        net.Olive:Module("Booth"):Play(2)
        net:Advance(6)
        for _, name in ipairs({ "Gil", "Olive", "Mo", "Pat" }) do
            T.equal(playing(net[name]), 2, name)
            T.equal(view(net[name]).room, "guild", name)
        end
        T.isNil(playing(net.Stray))
        T.falsy(view(net.Stray).onAir)
        net:AssertNoErrors()
    end)

    T.it("anyone in a party may DJ for it, whatever their guild rank", function()
        local net = world()
        net:Party({ "Pat", "Mo" })
        net:Advance(5)
        -- The decks are closed: Mo may not play for the guild, so a set of
        -- Mo's is for the party without Mo having to pick anything.
        local booth = net.Mo:Module("Booth"):GetView()
        T.truthy(booth.canDJ)
        T.equal(booth.room, "party")
        T.same(booth.rooms, { guild = false, party = true, global = false })
        goOnAir(net, net.Mo)
        net.Mo:Module("Booth"):Play(5)
        net:Advance(5)
        T.equal(playing(net.Pat), 5)
        T.isNil(playing(net.Gil))
        net:AssertNoErrors()
    end)

    T.it("somebody who could play for either picks who the set is for", function()
        local net = world()
        net:Party({ "Olive", "Stray" })
        net:Advance(5)
        local Booth = net.Olive:Module("Booth")
        T.same(Booth:GetView().rooms, { guild = true, party = true, global = false })
        T.equal(Booth:GetRoom(), "guild")
        net.Olive.ns.Settings:Set("djRoom", "party")
        T.equal(Booth:GetRoom(), "party")
        goOnAir(net, net.Olive)
        Booth:Play(2)
        net:Advance(5)
        T.equal(playing(net.Stray), 2)
        for _, name in ipairs({ "Gil", "Mo", "Pat" }) do
            T.isNil(playing(net[name]), name)
        end
        -- The choice holds for the set: changing it mid-set changes nothing.
        net.Olive.ns.Settings:Set("djRoom", "guild")
        T.equal(Booth:GetRoom(), "party")
        Booth:Play(5)
        net:Advance(5)
        T.equal(playing(net.Stray), 5)
        T.isNil(playing(net.Gil))
        net:AssertNoErrors()
    end)

    T.it("the commands say who to play for", function()
        local net = world()
        net:Party({ "Olive", "Stray" })
        net:Advance(5)
        net.Olive:Slash("dj party")
        net:Advance(4.5)
        T.truthy(net.Olive:Module("Booth"):IsOnAir())
        T.equal(net.Olive:Module("Booth"):GetRoom(), "party")
        T.equal(net.Olive.ns.Settings:Get("djRoom"), "party")
        net.Olive:Slash("dj")
        T.falsy(net.Olive:Module("Booth"):IsOnAir())
        net:Advance(2)
        net.Olive:Slash("dj guild")
        net:Advance(4.5)
        T.equal(net.Olive:Module("Booth"):GetRoom(), "guild")
        T.truthy(view(net.Gil).onAir)
        net.Olive:Slash("dj everybody")
        T.truthy(net.Olive:Said("Say who to play for"))
        net:AssertNoErrors()
    end)

    T.it("in no guild and in no party there is nobody to play for", function()
        local net = world()
        local Booth = net.Stray:Module("Booth")
        local allowed, why = Booth:CanDJ()
        T.falsy(allowed)
        T.equal(why, "noguild")
        T.equal(Booth:Request(), "noguild")
        T.equal(Booth:Request("party"), "nogroup")
        -- A guild member without the rank cannot play for a party they are not in.
        T.equal(net.Mo:Module("Booth"):Request(), "rank")
        T.equal(net.Mo:Module("Booth"):Request("party"), "nogroup")
    end)

    T.it("a raid group is spoken to as a whole", function()
        local net = world()
        net:Party({ "Wanda", "Stray", "Mo", "Pat" }, { raid = true })
        net:Advance(5)
        for _, ctx in ipairs(net.clients) do
            ctx:ClearSent()
        end
        T.equal(net.Stray:Module("Roster"):GetGroupKind(), "raid")
        goOnAir(net, net.Stray)
        net.Stray:Module("Booth"):Play(2)
        net:Advance(5)
        T.same(channels(net.Stray), { RAID = true })
        for _, name in ipairs({ "Wanda", "Mo", "Pat" }) do
            T.equal(playing(net[name]), 2, name)
        end
        T.isNil(playing(net.Gil))
        net:AssertNoErrors()
    end)

    T.it("the list of listeners belongs to the room the set is played for", function()
        local net = world()
        net:Party({ "Wanda", "Stray", "Mo" })
        net:Advance(5)
        goOnAir(net, net.Stray)
        net.Stray:Module("Booth"):Play(1)
        net:Advance(12)
        for _, name in ipairs({ "Stray", "Wanda", "Mo" }) do
            T.same(listenerNames(net[name]), { "Mo Member", "Wanda Wanderer" }, name)
        end
        T.falsy(net.Gil:Module("Audience"):GetView().onAir)
        T.same(net.Gil:Module("Audience").heard, {})
        net:AssertNoErrors()
    end)
end)

T.describe("Party radio: the guild and the party both on air", function()
    --- Olive plays song 1 for the guild; Stray plays song 2 for a party that
    --- Mo, a guild member, is in as well.
    local function both(prefer)
        local net = world()
        if prefer then
            net.Mo.ns.Settings:Set("preferRoom", prefer)
        end
        goOnAir(net, net.Olive)
        net.Olive:Module("Booth"):Play(1)
        net:Advance(6)
        T.equal(playing(net.Mo), 1)
        net:Party({ "Stray", "Mo" })
        net:Advance(5)
        goOnAir(net, net.Stray)
        net.Stray:Module("Booth"):Play(2)
        net:Advance(6)
        return net
    end

    T.it("somebody in both hears the party, and is told the guild is on too", function()
        local net = both()
        T.equal(playing(net.Mo), 2)
        T.equal(view(net.Mo).djName, "Stray Loner")
        T.equal(view(net.Mo).room, "party")
        T.same(view(net.Mo).elsewhere, { room = "guild", djName = "Olive Officer" })
        -- The guild's set goes on for everybody else in the guild.
        for _, name in ipairs({ "Gil", "Olive", "Pat" }) do
            T.equal(playing(net[name]), 1, name)
            T.isNil(view(net[name]).elsewhere, name)
        end
        T.truthy(net.Olive:Module("Booth"):IsOnAir())
        net.Mo:Slash("now")
        T.truthy(net.Mo:Said("That set is played for your party"))
        T.truthy(net.Mo:Said("Your guild's station is on air too (Olive Officer)"))
        net:AssertNoErrors()
    end)

    T.it("somebody who would rather hear the guild stays with the guild", function()
        local net = both("guild")
        T.equal(playing(net.Mo), 1)
        T.equal(view(net.Mo).djName, "Olive Officer")
        T.same(view(net.Mo).elsewhere, { room = "party", djName = "Stray Loner" })
        net:AssertNoErrors()
    end)

    T.it("changing the preference changes the station", function()
        local net = both()
        net.Mo:Slash("prefer guild")
        T.truthy(net.Mo:Said("you hear your guild"))
        net:Advance(15) -- the guild's song is under way: in at the next join point
        T.equal(playing(net.Mo), 1)
        T.equal(view(net.Mo).djName, "Olive Officer")
        T.equal(view(net.Mo).elsewhere.room, "party")
        net.Mo:Slash("prefer party")
        net:Advance(15)
        T.equal(playing(net.Mo), 2)
        T.equal(view(net.Mo).djName, "Stray Loner")
        net.Mo:Slash("prefer sideways")
        T.truthy(net.Mo:Said("Say which"))
        net:AssertNoErrors()
    end)

    T.it("when the party's set ends, the guild's is picked up again", function()
        local net = both()
        net.Stray:Module("Booth"):GoOffAir()
        net:Advance(15)
        T.equal(view(net.Mo).djName, "Olive Officer")
        T.equal(view(net.Mo).room, "guild")
        T.equal(playing(net.Mo), 1)
        T.isNil(view(net.Mo).elsewhere)
        net:AssertNoErrors()
    end)

    T.it("the two lists of listeners follow the listener from one set to the other", function()
        local net = world()
        goOnAir(net, net.Olive)
        net.Olive:Module("Booth"):Play(1)
        net:Advance(12)
        T.same(listenerNames(net.Olive), { "Gil Master", "Mo Member", "Pat Plain" })
        net:Party({ "Stray", "Mo" })
        net:Advance(5)
        goOnAir(net, net.Stray)
        net.Stray:Module("Booth"):Play(2)
        net:Advance(12)
        T.same(listenerNames(net.Olive), { "Gil Master", "Pat Plain" })
        T.same(listenerNames(net.Stray), { "Mo Member" })
        T.same(listenerNames(net.Mo), { "Mo Member" })
        net:AssertNoErrors()
    end)

    T.it("a DJ who is on air for the guild is not disturbed by a party's set, nor the party by the guild's", function()
        local net = world()
        net:Party({ "Stray", "Olive" })
        net:Advance(5)
        goOnAir(net, net.Olive)
        net.Olive:Module("Booth"):Play(1)
        net:Advance(6)
        -- The guild's air is taken, the party's is free.
        goOnAir(net, net.Stray)
        net.Stray:Module("Booth"):Play(2)
        net:Advance(6)
        T.truthy(net.Olive:Module("Booth"):IsOnAir())
        T.equal(playing(net.Olive), 1)
        T.same(view(net.Olive).elsewhere, { room = "party", djName = "Stray Loner" })
        T.equal(playing(net.Stray), 2)
        T.equal(playing(net.Gil), 1)
        -- Olive goes off air and, being in the party, hears the party's set.
        net.Olive:Module("Booth"):GoOffAir()
        net:Advance(8)
        T.equal(view(net.Olive).djName, "Stray Loner")
        T.falsy(view(net.Gil).onAir)
        net:AssertNoErrors()
    end)

    T.it("going on air for a room whose air is taken is refused although another set plays here", function()
        local net = both("guild")
        -- Mo follows the guild's set, yet the party's air is Stray's.
        T.equal(view(net.Mo).djName, "Olive Officer")
        local code, name = net.Mo:Module("Booth"):Request("party")
        T.equal(code, "taken")
        T.equal(name, "Stray Loner")
        net:AssertNoErrors()
    end)
end)

T.describe("Party radio: who leads", function()
    T.it("the party's leader takes the air from a member, after being asked", function()
        local net = world()
        net:Party({ "Wanda", "Stray" })
        net:Advance(5)
        T.equal(net.Wanda:Module("Booth"):GetTier(), 2)
        T.equal(net.Stray:Module("Booth"):GetTier(), 1)
        goOnAir(net, net.Stray)
        net.Stray:Module("Booth"):Play(1)
        net:Advance(6)
        local code, name = net.Wanda:Module("Booth"):Request()
        T.equal(code, "confirm")
        T.equal(name, "Stray Loner")
        T.truthy(net.Wanda:Module("Booth"):Takeover())
        net:Advance(3)
        T.falsy(net.Stray:Module("Booth"):IsOnAir())
        T.truthy(net.Stray:Said("Wanda Wanderer took over the station"))
        T.equal(view(net.Stray).djName, "Wanda Wanderer")
        net:AssertNoErrors()
    end)

    T.it("a member cannot take the air from another member", function()
        local net = world()
        net:Party({ "Wanda", "Stray", "Mo" })
        net:Advance(5)
        goOnAir(net, net.Stray)
        local code, name = net.Mo:Module("Booth"):Request()
        T.equal(code, "taken")
        T.equal(name, "Stray Loner")
        local ok, why = net.Mo:Module("Booth"):Takeover()
        T.falsy(ok)
        T.equal(why, "taken")
        net:AssertNoErrors()
    end)

    T.it("a new leader gains the say, and listeners know it", function()
        local net = world()
        local group = net:Party({ "Wanda", "Stray", "Mo" })
        net:Advance(5)
        goOnAir(net, net.Stray)
        net:Advance(2)
        T.equal(net.Mo:Module("Station"):GetSession().tier, 1)
        net:PromoteLeader(group, "Stray")
        net:Advance(2)
        T.equal(net.Stray:Module("Booth"):GetTier(), 2)
        T.equal(net.Wanda:Module("Booth"):GetTier(), 1)
        T.equal(net.Mo:Module("Station"):GetSession().tier, 2)
        T.equal(net.Wanda:Module("Booth"):Request(), "taken")
        net:AssertNoErrors()
    end)

    T.it("a guild rank means nothing in a party", function()
        local net = world()
        net:Party({ "Stray", "Gil" }) -- the guild master is an ordinary member here
        net:Advance(5)
        goOnAir(net, net.Stray)
        net.Gil.ns.Settings:Set("djRoom", "party")
        T.equal(net.Gil:Module("Booth"):GetTier("party"), 1)
        T.equal(net.Gil:Module("Booth"):Request(), "taken")
        net:AssertNoErrors()
    end)
end)

T.describe("Party radio: coming and going", function()
    T.it("somebody who joins the party mid-set hears it", function()
        local net = world()
        local group = net:Party({ "Wanda", "Stray" })
        net:Advance(5)
        goOnAir(net, net.Stray)
        net.Stray:Module("Booth"):Play(1)
        net:Advance(20)
        net:JoinParty(group, "Mo")
        net:Advance(16)
        T.equal(view(net.Mo).djName, "Stray Loner")
        T.equal(playing(net.Mo), 1)
        T.equal(view(net.Mo).status, "playing")
        T.falsy(view(net.Mo).behind, "in step with the others, by way of the join pieces")
        net:AssertNoErrors()
    end)

    T.it("leaving the party stops the party's set for the one who left", function()
        local net = world()
        local group = net:Party({ "Wanda", "Stray", "Mo" })
        net:Advance(5)
        goOnAir(net, net.Stray)
        net.Stray:Module("Booth"):Play(1)
        net:Advance(6)
        T.equal(playing(net.Mo), 1)
        net:LeaveParty(group, "Mo")
        net:Advance(3)
        T.isNil(playing(net.Mo))
        T.falsy(view(net.Mo).onAir)
        T.truthy(net.Mo:Said("You left the party, so you no longer hear Stray Loner"))
        -- The party plays on.
        T.equal(playing(net.Wanda), 1)
        T.truthy(net.Stray:Module("Booth"):IsOnAir())
        net:AssertNoErrors()
    end)

    T.it("a DJ who leaves the party is off air, and the party is not left listening to nobody", function()
        local net = world()
        local group = net:Party({ "Wanda", "Stray", "Mo" })
        net:Advance(5)
        goOnAir(net, net.Stray)
        net.Stray:Module("Booth"):Play(1)
        net:Advance(6)
        net:LeaveParty(group, "Stray")
        net:Advance(3)
        T.falsy(net.Stray:Module("Booth"):IsOnAir())
        T.truthy(net.Stray:Said("you are no longer in the party"))
        T.isNil(playing(net.Stray))
        for _, name in ipairs({ "Wanda", "Mo" }) do
            T.falsy(view(net[name]).onAir, name)
            T.isNil(playing(net[name]), name)
        end
        net:AssertNoErrors()
    end)

    T.it("a guild set is none of the party's business, and the other way round", function()
        local net = world()
        goOnAir(net, net.Olive)
        net.Olive:Module("Booth"):Play(1)
        net:Advance(6)
        local group = net:Party({ "Olive", "Mo", "Stray" })
        net:Advance(5)
        T.truthy(net.Olive:Module("Booth"):IsOnAir())
        T.equal(playing(net.Mo), 1)
        net:LeaveParty(group, "Mo")
        net:LeaveParty(group, "Olive")
        net:Advance(5)
        T.truthy(net.Olive:Module("Booth"):IsOnAir())
        T.equal(playing(net.Mo), 1)
        T.equal(#net.Mo.wow.played, 1, "the song was never interrupted")
        net:AssertNoErrors()
    end)

    T.it("asks every room what is on, and answers only for the room a set is for", function()
        local net = world()
        net:Party({ "Stray", "Mo" })
        net:Advance(5)
        goOnAir(net, net.Stray)
        net:Advance(5)
        for _, ctx in ipairs(net.clients) do
            ctx:ClearSent()
        end
        T.truthy(net.Mo:Module("Station"):Query(true))
        net:Advance(3)
        local asked = {}
        for _, message in ipairs(net.Mo:Sent("Q")) do
            asked[message.channel] = true
        end
        T.same(asked, { GUILD = true, PARTY = true })
        -- Stray answers the party. Pat asks the guild, where Stray is not.
        T.equal(#net.Stray:Sent("S"), 1)
        net.Stray:ClearSent()
        net.Pat:Module("Station"):Query(true)
        net:Advance(3)
        T.equal(#net.Stray:Sent("S"), 0)
        net:AssertNoErrors()
    end)
end)

T.describe("Party radio: the details", function()
    local STRAY = { name = "Stray", realm = "Loner" }

    local function partied(options)
        options = options or {}
        options.player = options.player or { name = "Mo", realm = "Member", rankIndex = 3 }
        local ctx = H.Boot(options)
        local group = { members = { STRAY, ctx.wow.player }, leader = STRAY, raid = options.raid or false }
        ctx:SetGroup(group)
        ctx.wow:Advance(5)
        ctx:ClearSent()
        return ctx, group
    end

    T.it("knows the party, its leader and its channel", function()
        local ctx = partied()
        local Roster = ctx:Module("Roster")
        T.truthy(Roster:InGroup())
        T.equal(Roster:GetGroupKind(), "party")
        T.equal(Roster:GetGroupCount(), 1)
        T.equal(Roster:GetChannel("party"), "PARTY")
        T.equal(Roster:GetChannel("guild"), "GUILD")
        T.equal(Roster:IsGroupMember("Stray-Loner"), true)
        T.equal(Roster:IsGroupMember("Nobody-Here"), false)
        T.equal(Roster:IsGroupLeader("Stray-Loner"), true)
        T.falsy(Roster:IsSelfGroupLeader())
        ctx:SetGroup(nil)
        ctx.wow:Advance(2)
        T.falsy(Roster:InGroup())
        T.isNil(Roster:GetChannel("party"))
        ctx:AssertNoErrors()
    end)

    T.it("reads a party on a client that names realms, too", function()
        local ctx = H.Boot({ surnames = false, player = { name = "Mo", realm = "Area 52", rankIndex = 3 } })
        local near, far = { name = "Stray", realm = "Area 52" }, { name = "Wanda", realm = "Burning Legion" }
        ctx:SetGroup({ members = { near, far, ctx.wow.player }, leader = far, raid = false })
        ctx.wow:Advance(2)
        local Roster = ctx:Module("Roster")
        T.equal(Roster:IsGroupMember("Stray-Area52"), true)
        T.equal(Roster:IsGroupLeader("Wanda-BurningLegion"), true)
        T.equal(Roster:KeyFor("Wanda-BurningLegion"), "Wanda-BurningLegion")
        ctx:AssertNoErrors()
    end)

    T.it("follows a set that reaches it through party chat, and none that reaches it any other way", function()
        local ctx = partied()
        local t = math.floor(ctx.wow.time)
        local text = ctx:StateText({ station = t, track = 2, startAt = t + 3, duration = 60 })
        ctx:AddonMessage(STRAY, text, "WHISPER")
        ctx:AddonMessage(STRAY, text, "INSTANCE_CHAT")
        T.isNil(ctx:Module("Station"):GetSession())
        ctx:AddonMessage(STRAY, text, "PARTY")
        local session = ctx:Module("Station"):GetSession()
        T.equal(session.room, "party")
        T.equal(session.tier, 2, "Stray leads the party")
        ctx.wow:Advance(4)
        T.equal(playing(ctx), 2)
        ctx:AssertNoErrors()
    end)

    T.it("the open decks setting never travels through a party", function()
        local ctx = partied()
        local t = math.floor(ctx.wow.time)
        ctx:AddonMessage(STRAY, "2;O;1;" .. t .. ";Stray-Loner", "PARTY")
        T.falsy(ctx:Module("Policy"):IsOpen())
        T.equal(ctx:Module("Comm").counters.rejected.wrong_channel, 1)
        ctx:AssertNoErrors()
    end)

    T.it("takes a party DJ at their word when the game hides who is who", function()
        local ctx = partied()
        ctx.wow.groupNamesSecret = true
        ctx.wow:Fire("GROUP_ROSTER_UPDATE")
        ctx.wow:Advance(2)
        local Roster = ctx:Module("Roster")
        T.truthy(Roster:InGroup())
        T.isNil(Roster:IsGroupMember("Stray-Loner"), "cannot tell")
        local t = math.floor(ctx.wow.time)
        ctx:AddonMessage(STRAY, ctx:StateText({ station = t, flags = 1 }), "PARTY")
        T.equal(ctx:Module("Station"):GetSession().tier, 2)
        -- A roster that cannot name the DJ must never end the set.
        ctx.wow:Fire("GROUP_ROSTER_UPDATE")
        ctx.wow:Advance(2)
        T.truthy(ctx:Module("Station"):GetSession())
        ctx:AssertNoErrors()
    end)

    T.it("finds the party on a client without the usual group functions", function()
        local ctx = partied({ groupApi = false })
        T.isNil(ctx.env.IsInGroup)
        T.equal(ctx:Module("Roster"):GetGroupKind(), "party")
        T.equal(ctx:Module("Roster"):IsGroupMember("Stray-Loner"), true)
        ctx:AssertNoErrors()
    end)

    T.it("drops what was waiting for a party the player has left, and still talks to the guild", function()
        local ctx = partied()
        local Comm = ctx:Module("Comm")
        ctx.wow.chatLockdown = true
        Comm:SendQuery("party")
        Comm:SendQuery("guild")
        T.equal(#ctx:Sent(), 0)
        ctx.wow.group = nil -- left while the game was not letting messages out
        ctx:Module("Roster"):RefreshGroup()
        ctx.wow.chatLockdown = false
        ctx.wow:Advance(10)
        local sent = ctx:Sent("Q")
        T.equal(#sent, 1)
        T.equal(sent[1].channel, "GUILD")
        ctx:AssertNoErrors()
    end)

    T.it("says goodbye to the party when a party DJ logs out", function()
        local ctx = partied({ player = { name = "Wanda", realm = "Wanderer" }, guild = false })
        T.equal(ctx:Module("Booth"):Request(), "checking")
        ctx.wow:Advance(4.5)
        T.truthy(ctx:Module("Booth"):IsOnAir())
        ctx:ClearSent()
        ctx.wow:Fire("PLAYER_LOGOUT")
        local sent = ctx:Sent("E")
        T.equal(#sent, 1)
        T.equal(sent[1].channel, "PARTY")
        ctx:AssertNoErrors()
    end)

    T.it("shows who a set is for in the window", function()
        local ctx = partied({ player = { name = "Olive", realm = "Officer", rankIndex = 1 } })
        ctx.ns.UI:ShowPage("dj")
        ctx.wow:Advance(0.2)
        local page = ctx.ns.UI.window.pages.dj
        -- An officer in a party could play for either: the choice is offered.
        T.truthy(page.booth.room:IsShown())
        T.equal(page.booth.room.button.label:GetText(), "My guild")
        T.contains(page.booth.next:GetText(), "for the guild")
        page.booth.room.button:Click()
        T.truthy(ctx.ns.UI.menu:IsShown(), "a click opens the list of choices")
        page.booth.room:Choose("party")
        ctx.wow:Advance(0.2)
        T.falsy(ctx.ns.UI.menu:IsShown())
        T.equal(ctx.ns.Settings:Get("djRoom"), "party")
        T.equal(page.booth.room.button.label:GetText(), "My party")
        T.contains(page.booth.next:GetText(), "for your party")
        T.equal(page.booth.air.label:GetText(), "Start my station", "the same button whoever it is for")
        page.booth.air:Click()
        ctx.wow:Advance(4.7)
        T.equal(page.band.status:GetText(), "On air: Olive's Station, 0 listening")
        T.falsy(page.booth.name:IsShown(), "a party's station keeps its default name")
        T.equal(page.booth.air.label:GetText(), "End my station")
        T.falsy(page.booth.room.button:IsEnabled(), "a set stays with the room it began in")
        T.equal(page.band.inviteParty.label:GetText(), "Invite party")
        T.truthy(page.band.inviteParty:IsEnabled())
        ctx.ns.UI:ShowPage("now")
        ctx.wow:Advance(0.2)
        T.equal(ctx.ns.UI.window.pages.now.now.status:GetText(), "On air for your party: Olive's Station (you)")
        -- Somebody with one room only is not asked.
        local member = partied()
        member.ns.UI:ShowPage("dj")
        member.wow:Advance(0.2)
        local other = member.ns.UI.window.pages.dj
        T.falsy(other.booth.room:IsShown())
        T.truthy(other.booth.air:IsShown(), "a plain guild member may DJ for the party")
        T.contains(other.booth.next:GetText(), "for your party")
        ctx:AssertNoErrors()
        member:AssertNoErrors()
    end)

    T.it("has a setting for which station plays when both are on air", function()
        local ctx = partied()
        ctx.ns.UI:ShowPage("settings")
        ctx.wow:Advance(0.2)
        T.equal(ctx.ns.Settings:Get("preferRoom"), "party")
        T.falsy(ctx.ns.Settings:Set("preferRoom", "everyone"))
        T.truthy(ctx.ns.Settings:Set("preferRoom", "guild"))
        ctx.wow:Advance(0.2)
        T.contains(ctx.ns.Diagnostics:BuildText(), "in a party or raid: party, others listed: 1")
        ctx:AssertNoErrors()
    end)
end)

T.describe("Testing switch: every guild member may DJ", function()
    T.it("lets a plain member play for the guild with the decks closed", function()
        local net = world({ everyoneMayDJ = true })
        T.falsy(net.Mo:Module("Policy"):Get().on, "the guild's own setting is untouched")
        T.truthy(net.Mo:Module("Policy"):IsOpen())
        T.truthy(net.Mo:Module("Policy"):IsForcedOpen())
        goOnAir(net, net.Mo)
        net.Mo:Module("Booth"):Play(2)
        net:Advance(6)
        for _, name in ipairs({ "Gil", "Olive", "Mo", "Pat" }) do
            T.equal(playing(net[name]), 2, name)
            T.equal(view(net[name]).djName, "Mo Member", name)
        end
        net:AssertNoErrors()
    end)

    -- Protocol 2: every guild DJ has a station of their own (it used to be:
    -- an officer took the air from a member, and members kept off each
    -- other's).
    T.it("lets every member start a station beside the others, and takes nobody's", function()
        local net = world({ everyoneMayDJ = true })
        goOnAir(net, net.Mo)
        goOnAir(net, net.Pat)
        goOnAir(net, net.Olive)
        net:Advance(3)
        for _, name in ipairs({ "Mo", "Pat", "Olive" }) do
            T.truthy(net[name]:Module("Booth"):IsOnAir(), name)
        end
        T.equal(net.Gil:Module("Station"):CountLive("guild"), 3)
        T.equal(view(net.Gil).djName, "Mo Member", "Gil stays with the station he heard first")
        net:AssertNoErrors()
    end)

    T.it("only works between copies that have the switch on", function()
        local net = H.Network({
            { name = "Mo", realm = "Member", rankIndex = 3, everyoneMayDJ = true },
            { name = "Pat", realm = "Plain", rankIndex = 3, everyoneMayDJ = true },
            { name = "Gil", realm = "Master", rankIndex = 0 }, -- a copy without it
        })
        goOnAir(net, net.Mo)
        net.Mo:Module("Booth"):Play(2)
        net:Advance(6)
        T.equal(playing(net.Pat), 2)
        T.isNil(playing(net.Gil))
        T.falsy(view(net.Gil).onAir)
        net:AssertNoErrors()
    end)

    T.it("says in the settings why the decks are open, and locks the checkbox", function()
        local ctx = H.Boot({ everyoneMayDJ = true, player = { name = "Olive", realm = "Officer", rankIndex = 1 } })
        ctx.ns.UI:ShowPage("settings")
        ctx.wow:Advance(0.2)
        local page = ctx.ns.UI.window.pages.settings
        T.truthy(page.decks.tick:IsShown())
        T.falsy(page.decks:IsEnabled())
        T.contains(page.decksHint:GetText(), "for testing")
        T.contains(ctx.ns.Diagnostics:BuildText(), "every member may DJ in this version: yes")
        ctx:AssertNoErrors()
    end)

    T.it("ships as a plain on or off value, and is off in every other test", function()
        local shipped = H.Boot({ everyoneMayDJ = "shipped" })
        T.equal(type(shipped.ns.EVERYONE_MAY_DJ), "boolean")
        T.equal(H.Boot().ns.EVERYONE_MAY_DJ, false)
    end)
end)
