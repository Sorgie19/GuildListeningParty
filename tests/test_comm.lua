local T = require("framework")
local H = require("helpers")

local OFFICER = { name = "Olive", realm = "Officer" }

local function boot(options)
    local ctx = H.Boot(options)
    ctx.wow:AddGuildMember(OFFICER, 1)
    ctx:Module("Roster"):ScanRoster()
    return ctx
end

T.describe("Guild messages: sending", function()
    T.it("registers its prefix and greets the guild after login", function()
        local ctx = H.Boot({ settle = false })
        T.truthy(ctx.wow.prefixes[H.PREFIX])
        T.equal(#ctx:Sent(), 0, "nothing is sent the instant the player logs in")
        ctx.wow:Advance(30)
        local sent = ctx:Sent()
        -- Its own protocol's QUERY, and one in the old protocol, which copies
        -- of 0.3 and older answer by telling their player to update.
        T.equal(#sent, 2)
        T.equal(sent[1].text, "2;Q;0.1.0")
        T.equal(sent[2].text, "1;Q;0.1.0")
        for _, message in ipairs(sent) do
            T.equal(message.channel, "GUILD")
            T.equal(message.prefix, H.PREFIX)
            T.isNil(message.target)
        end
        T.equal(ctx:Module("Comm").counters.sent.Q1, 1)
    end)

    T.it("greets a party in both protocols on joining it, and asks nothing old on tuning in", function()
        local ctx = H.Boot()
        local stray = { name = "Stray", realm = "Loner" }
        ctx:SetGroup({ members = { stray, ctx.wow.player }, leader = stray, raid = false })
        ctx.wow:Advance(5)
        local party = {}
        for _, message in ipairs(ctx:Sent()) do
            if message.channel == "PARTY" then
                party[#party + 1] = message.text
            end
        end
        T.same(party, { "2;Q;0.1.0", "1;Q;0.1.0" })
        ctx:ClearSent()
        ctx:Module("Station"):TuneOut()
        ctx.wow:Advance(20)
        ctx:Module("Station"):TuneIn()
        ctx.wow:Advance(1)
        T.equal(#ctx:Sent("Q"), 2, "this protocol's QUERY, to the guild and the party")
        for _, message in ipairs(ctx:Sent("Q")) do
            T.equal(message.text, "2;Q;0.1.0")
        end
        ctx:AssertNoErrors()
    end)

    T.it("sends nothing at all without a guild", function()
        local ctx = H.Boot({ guild = false })
        ctx:Module("Comm"):SendQuery()
        ctx.wow:Advance(60)
        T.equal(#ctx:Sent(), 0)
        T.equal(ctx:Module("Comm"):GetState(), "noguild")
        ctx:AssertNoErrors()
    end)

    T.it("only ever sends on the guild channel", function()
        local ctx = boot({ player = { name = "Olive", realm = "Officer", rankIndex = 1 } })
        ctx:Slash("dj")
        ctx.wow:Advance(5)
        ctx:Slash("play 1")
        ctx:Slash("open on")
        ctx.wow:Advance(40)
        ctx:Slash("dj")
        ctx.wow:Advance(5)
        T.truthy(#ctx:Sent() >= 5)
        for _, message in ipairs(ctx:Sent()) do
            T.equal(message.channel, "GUILD")
            T.equal(message.prefix, H.PREFIX)
            T.isNil(message.target)
            T.truthy(#message.text <= 255)
        end
        ctx:AssertNoErrors()
    end)

    T.it("stays inside the client's rate limit", function()
        local ctx = boot()
        local Comm = ctx:Module("Comm")
        -- Twelve different things to say at once (types are made up so that
        -- nothing is merged).
        for index = 1, 12 do
            Comm:Queue("T" .. index, "2;Q;0.0." .. index)
        end
        T.equal(#ctx:Sent(), 5, "a burst of five")
        ctx.wow:Advance(1.4)
        T.equal(#ctx:Sent(), 6, "then one per 1.25 s")
        ctx.wow:Advance(20)
        T.equal(#ctx:Sent(), 12, "everything goes out in the end")
        -- Never more than the client's own allowance of ten in any second.
        local sent = ctx:Sent()
        for index = 11, #sent do
            T.truthy(sent[index].at - sent[index - 10].at >= 1)
        end
    end)

    T.it("replaces a waiting message with a newer one of the same type", function()
        local ctx = boot()
        local Comm = ctx:Module("Comm")
        ctx.wow.chatLockdown = true
        Comm:Queue("S", "2;S;old")
        Comm:Queue("Q", "2;Q;0.1.0")
        Comm:Queue("S", "2;S;new")
        T.equal(#ctx:Sent(), 0)
        ctx.wow.chatLockdown = false
        ctx.wow:Advance(10)
        local sent = ctx:Sent()
        T.equal(#sent, 2)
        T.equal(sent[1].text, "2;S;new")
        T.equal(sent[2].text, "2;Q;0.1.0")
    end)

    T.it("waits out chat lockdown and then delivers", function()
        local ctx = boot()
        local Comm = ctx:Module("Comm")
        ctx.wow.chatLockdown = true
        Comm:SendQuery()
        ctx.wow:Advance(60)
        T.equal(#ctx:Sent(), 0)
        T.equal(Comm:GetState(), "lockdown")
        T.truthy(Comm:IsBlocked())
        ctx.wow.chatLockdown = false
        ctx.wow:Advance(61)
        T.equal(#ctx:Sent("Q"), 1)
        T.equal(Comm:GetState(), "ok")
        ctx:AssertNoErrors()
    end)

    T.it("sends at once again after a lockdown has ended", function()
        local ctx = boot()
        local Comm = ctx:Module("Comm")
        ctx.wow.chatLockdown = true
        Comm:Queue("A", "2;Q;0.0.1")
        ctx.wow:Advance(40) -- several failed retries; the next one is far off
        ctx.wow.chatLockdown = false
        ctx.wow:Fire("ADDON_RESTRICTION_STATE_CHANGED", 5, 0)
        ctx.wow:Advance(1)
        T.equal(#ctx:Sent(), 2, "the waiting message, and the question what is on")
        ctx:ClearSent()
        Comm:Queue("B", "2;Q;0.0.2")
        T.equal(#ctx:Sent(), 1, "nothing waits behind a retry that is no longer needed")
        ctx:AssertNoErrors()
    end)

    T.it("retries when the client says it is throttled", function()
        local ctx = boot()
        local Comm = ctx:Module("Comm")
        ctx.wow.sendResult = ctx.env.Enum.SendAddonMessageResult.AddonMessageThrottle
        Comm:SendQuery()
        T.equal(Comm:GetState(), "throttled")
        ctx.wow.sendResult = nil
        ctx.wow:Advance(6)
        T.equal(#ctx:Sent("Q"), 1)
    end)

    T.it("drops a message the client refuses outright, and carries on", function()
        local ctx = boot()
        local Comm = ctx:Module("Comm")
        ctx.wow.sendResult = ctx.env.Enum.SendAddonMessageResult.InvalidMessage
        Comm:Queue("A", "2;Q;0.0.1")
        T.equal(Comm.counters.dropped, 1)
        ctx.wow.sendResult = nil
        Comm:Queue("B", "2;Q;0.0.2")
        T.equal(#ctx:Sent(), 1)
        ctx:AssertNoErrors()
    end)

    T.it("never sends a message it could not encode", function()
        local ctx = boot()
        local Comm = ctx:Module("Comm")
        T.falsy(Comm:SendPolicy("yes", 5, "X"))
        T.equal(#ctx:Sent(), 0)
        T.equal(#ctx:Errors(), 1)
    end)

    T.it("copes with a client that has no addon messaging", function()
        local ctx = H.Boot({ login = false })
        ctx.env.C_ChatInfo.SendAddonMessage = nil
        ctx.env.C_ChatInfo.RegisterAddonMessagePrefix = nil
        ctx.wow:Fire("PLAYER_LOGIN")
        ctx.wow:Fire("PLAYER_ENTERING_WORLD", true, false)
        ctx.wow:Advance(30)
        T.equal(ctx:Module("Comm"):GetState(), "unavailable")
        T.truthy(ctx:Module("Comm"):IsBlocked())
        ctx:AssertNoErrors()
    end)

    T.it("sends the programme ahead of a backlog of answers, and keeps that backlog short", function()
        local net = H.Network({
            { name = "Olive", realm = "Officer", rankIndex = 1 },
            { name = "Gil", realm = "Master", rankIndex = 0 },
        })
        net:Advance(1)
        net.Olive:Module("Booth"):Request()
        net:Advance(4.5)
        local Booth, Comm = net.Olive:Module("Booth"), net.Olive:Module("Comm")
        Booth:Play(1)
        net:Advance(20)
        for req = 1, 25 do
            Comm:SendDecision(
                { station = Booth.station, req = req, requester = "Gil-Master", outcome = "queued" },
                "guild"
            )
        end
        local kept = 0
        for _, entry in ipairs(Comm.queue) do
            kept = kept + (entry.type == "D" and 1 or 0)
        end
        T.equal(kept, 20, "the oldest answers went")
        Booth:Play(2)
        local session = net.Gil:Module("Station"):GetSession()
        net:Advance(1.5) -- well within the lead time (3 s)
        T.equal(session.slots[1].track, 2, "the listener has the new song in time")
        -- Heartbeats do not wait behind the answers either.
        Comm:SendDecision({ station = Booth.station, req = 99, requester = "Gil-Master", outcome = "queued" }, "guild")
        net.Olive:ClearSent()
        net:Advance(30)
        T.truthy(net.Olive:LastSent("S"))
        net:AssertNoErrors()
    end)
end)

T.describe("Guild messages: receiving", function()
    local function received(ctx)
        local total = 0
        for _, count in pairs(ctx:Module("Comm").counters.received) do
            total = total + count
        end
        return total
    end

    T.it("accepts a message from a guild member", function()
        local ctx = boot()
        ctx:AddonMessage(OFFICER, "2;Q;0.1.0")
        T.equal(ctx:Module("Comm").counters.received.Q, 1)
    end)

    T.it("ignores its own echo", function()
        local ctx = boot()
        ctx:AddonMessage(ctx.wow.player, "2;Q;0.1.0")
        T.equal(received(ctx), 0)
        T.same(ctx:Module("Comm").counters.rejected, {})
    end)

    T.it("ignores other addons' messages", function()
        local ctx = boot()
        ctx:AddonMessage(OFFICER, "2;Q;0.1.0", "GUILD", "SomeOtherAddon")
        T.equal(received(ctx), 0)
        T.same(ctx:Module("Comm").counters.rejected, {})
    end)

    T.it("rejects anything that did not come through guild chat or the player's own party", function()
        local ctx = boot()
        for _, channel in ipairs({ "WHISPER", "PARTY", "RAID", "SAY", "CHANNEL", "INSTANCE_CHAT", "OFFICER" }) do
            ctx:AddonMessage(OFFICER, ctx:StateText({ track = 1, startAt = 1796000100, duration = 101 }), channel)
        end
        T.equal(received(ctx), 0)
        -- Party and raid chat are rooms of their own, but this player is in
        -- no party: whatever claims to come from one is refused.
        T.equal(ctx:Module("Comm").counters.rejected.wrong_channel, 5)
        T.equal(ctx:Module("Comm").counters.rejected.no_group, 2)
        T.isNil(ctx:Module("Station"):GetSession())
    end)

    T.it("does not touch secret payloads", function()
        local ctx = boot()
        ctx.wow:Fire("CHAT_MSG_ADDON", H.PREFIX, H.Secret("string"), "GUILD", H.Secret("string"), "", 0, 0, "", 0)
        ctx.wow:Fire("CHAT_MSG_ADDON", H.PREFIX, "2;Q;0.1.0", "GUILD", H.Secret("string"), "", 0, 0, "", 0)
        ctx.wow:Fire("CHAT_MSG_ADDON", H.Secret("string"), "2;Q;0.1.0", "GUILD", "Olive Officer", "", 0, 0, "", 0)
        T.equal(received(ctx), 0)
        T.equal(ctx:Module("Comm").counters.rejected.restricted, 2)
        ctx:AssertNoErrors()
    end)

    T.it("counts why a message was refused", function()
        local ctx = boot()
        ctx:AddonMessage(OFFICER, "gibberish")
        ctx:AddonMessage(OFFICER, "9;Q;0.1.0")
        ctx:AddonMessage(OFFICER, "2;Z;1")
        ctx:AddonMessage(OFFICER, "2;E;abc;1")
        local rejected = ctx:Module("Comm").counters.rejected
        T.equal(rejected.malformed, 1)
        T.equal(rejected.newer_protocol, 1)
        T.equal(rejected.unknown_type, 1)
        T.equal(rejected.bad_value, 1)
        ctx:AssertNoErrors()
    end)

    T.it("stops listening to a member who floods", function()
        local ctx = boot()
        for _ = 1, 30 do
            ctx:AddonMessage(OFFICER, "2;Q;0.1.0")
        end
        T.equal(ctx:Module("Comm").counters.received.Q, 20)
        T.equal(ctx:Module("Comm").counters.rejected.flood, 10)
        ctx.wow:Advance(11)
        ctx:AddonMessage(OFFICER, "2;Q;0.1.0")
        T.equal(ctx:Module("Comm").counters.received.Q, 21, "and listens again later")
    end)

    T.it("ignores messages while guildless", function()
        local ctx = H.Boot({ guild = false })
        ctx:AddonMessage(OFFICER, "2;Q;0.1.0")
        T.equal(ctx:Module("Comm").counters.rejected.no_guild, 1)
    end)

    T.it("tells the player once when a guild member runs a newer version", function()
        local ctx = boot()
        ctx:AddonMessage(OFFICER, "2;Q;0.1.0")
        T.falsy(ctx:Said("Update the addon"))
        ctx:AddonMessage(OFFICER, "2;Q;0.2.0")
        T.truthy(ctx:Said("A guild member runs version 0.2.0; you have 0.1.0"))
        local lines = #ctx.wow.chat
        ctx:AddonMessage(OFFICER, "2;Q;0.3.0")
        T.equal(#ctx.wow.chat, lines, "one reminder per session")
        T.equal(ctx:Module("Updates"):GetNewest(), "0.3.0")
        ctx:AddonMessage(OFFICER, "2;Q;0.2.5")
        T.equal(ctx:Module("Updates"):GetNewest(), "0.3.0")
    end)

    T.it("works with realm names instead of surnames", function()
        local ctx = H.Boot({ surnames = false, player = { name = "Bob", realm = "Area 52" } })
        ctx.wow:AddGuildMember("Ann-Area52", 1)
        ctx:Module("Roster"):ScanRoster()
        ctx:AddonMessage("Ann-Area52", "2;Q;0.1.0")
        ctx:AddonMessage("Bob-Area52", "2;Q;0.1.0") -- our own echo
        T.equal(ctx:Module("Comm").counters.received.Q, 1)
        T.equal(ctx:Module("Roster"):GetStanding("Ann-Area52"), "leader")
    end)
end)
