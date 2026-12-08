-- The guild's open decks setting.

local T = require("framework")
local H = require("helpers")

local OFFICER = { name = "Olive", realm = "Officer" }
local MEMBER = { name = "Mo", realm = "Member" }

local function boot(options)
    local ctx = H.Boot(options)
    ctx.wow:AddGuildMember(OFFICER, 1)
    ctx.wow:AddGuildMember(MEMBER, 3)
    ctx:Module("Roster"):ScanRoster()
    return ctx
end

local function now(ctx)
    return math.floor(ctx.wow.time)
end

local function officer(options)
    options = options or {}
    options.player = { name = "Gil", realm = "Master", rankIndex = 0 }
    return boot(options)
end

T.describe("Open decks: changing it", function()
    T.it("is closed until somebody opens it", function()
        local ctx = boot()
        T.falsy(ctx:Module("Policy"):IsOpen())
        T.same(ctx:Module("Policy"):Get(), { on = false, at = 0, by = "" })
    end)

    T.it("lets leadership open and close the decks, and tells the guild", function()
        local ctx = officer()
        local Policy = ctx:Module("Policy")
        T.truthy(Policy:CanChange())
        T.truthy(Policy:Set(true))
        T.truthy(Policy:IsOpen())
        local sent = ctx:LastSent("O")
        T.same(sent, { type = "O", on = true, at = now(ctx), by = "Gil-Master" })
        T.truthy(ctx:Said("The decks are open"))
        ctx.wow:Advance(5)
        T.truthy(Policy:Set(false))
        T.falsy(Policy:IsOpen())
        T.truthy(ctx:LastSent("O").at > sent.at)
        T.truthy(ctx:Said("The decks are closed"))
        ctx:AssertNoErrors()
    end)

    T.it("stamps every change later than the one before, even within one second", function()
        local ctx = officer()
        local Policy = ctx:Module("Policy")
        Policy:Set(true)
        local first = Policy:Get().at
        Policy:Set(false)
        Policy:Set(true)
        T.equal(Policy:Get().at, first + 2)
    end)

    T.it("does not let an ordinary member change it", function()
        local ctx = boot()
        local ok, why = ctx:Module("Policy"):Set(true)
        T.falsy(ok)
        T.equal(why, "rank")
        T.falsy(ctx:Module("Policy"):IsOpen())
        T.equal(#ctx:Sent("O"), 0)
    end)

    T.it("does not let a station owner change it without the rank", function()
        local ctx = boot({ owners = { "Tester-Mctest" } })
        T.equal(ctx:Module("Roster"):GetSelfStanding(), "owner")
        T.falsy(ctx:Module("Policy"):CanChange())
        T.falsy(ctx:Module("Policy"):Set(true))
    end)

    T.it("needs a guild", function()
        local ctx = H.Boot({ guild = false })
        local ok, why = ctx:Module("Policy"):Set(true)
        T.falsy(ok)
        T.equal(why, "noguild")
        T.falsy(ctx:Module("Policy"):IsOpen())
    end)

    T.it("is remembered across sessions, per guild", function()
        local ctx = officer()
        ctx:Module("Policy"):Set(true)
        local again = boot({ saved = ctx:DB() })
        T.truthy(again:Module("Policy"):IsOpen())
        local elsewhere = H.Boot({
            saved = ctx:DB(),
            guild = { name = "Another Guild", members = {}, officerRanks = {}, flags = "full" },
        })
        T.falsy(elsewhere:Module("Policy"):IsOpen())
    end)
end)

T.describe("Open decks: hearing about it", function()
    T.it("adopts a change made by an officer", function()
        local ctx = boot()
        ctx:AddonMessage(OFFICER, "2;O;1;" .. now(ctx) .. ";Olive-Officer")
        T.truthy(ctx:Module("Policy"):IsOpen())
        T.equal(ctx:Module("Policy"):Get().by, "Olive-Officer")
        T.truthy(ctx:Said("The decks are open"))
    end)

    T.it("refuses a change made by somebody without the rank", function()
        local ctx = boot()
        ctx:AddonMessage(MEMBER, "2;O;1;" .. now(ctx) .. ";Mo-Member")
        T.falsy(ctx:Module("Policy"):IsOpen())
        T.equal(ctx:Module("Policy").counters.refused, 1)
    end)

    T.it("refuses a non-officer's own change even when it is dressed up as old", function()
        local ctx = boot()
        -- Stamped just now by its sender: that is a change, and needs the rank.
        ctx:AddonMessage(MEMBER, "2;O;1;" .. (now(ctx) - 200) .. ";Mo-Member")
        T.falsy(ctx:Module("Policy"):IsOpen())
    end)

    T.it("takes a record whose author has since been demoted", function()
        -- Olive opened the decks an hour ago and lost her rank afterwards.
        local ctx = boot()
        ctx.wow.guild.members[2].rankIndex = 3
        ctx:Module("Roster"):ScanRoster()
        T.equal(ctx:Module("Roster"):IsLeader("Olive-Officer"), false)
        ctx:AddonMessage(MEMBER, "2;O;1;" .. (now(ctx) - 3600) .. ";Olive-Officer")
        T.truthy(ctx:Module("Policy"):IsOpen(), "history is not rewritten by a later demotion")
        -- Even when she passes her own old record on herself.
        local other = boot()
        other.wow.guild.members[2].rankIndex = 3
        other:Module("Roster"):ScanRoster()
        other:AddonMessage(OFFICER, "2;O;1;" .. (now(other) - 3600) .. ";Olive-Officer")
        T.truthy(other:Module("Policy"):IsOpen())
    end)

    T.it("but a demoted officer can no longer change it", function()
        local ctx = boot()
        ctx.wow.guild.members[2].rankIndex = 3
        ctx:Module("Roster"):ScanRoster()
        ctx:AddonMessage(OFFICER, "2;O;1;" .. now(ctx) .. ";Olive-Officer")
        T.falsy(ctx:Module("Policy"):IsOpen())
    end)

    T.it("accepts an officer's change passed on by a member", function()
        local ctx = boot()
        ctx:AddonMessage(MEMBER, "2;O;1;" .. (now(ctx) - 5000) .. ";Olive-Officer")
        T.truthy(ctx:Module("Policy"):IsOpen())
    end)

    T.it("keeps the newest choice", function()
        local ctx = boot()
        local t = now(ctx)
        ctx:AddonMessage(OFFICER, "2;O;1;" .. t .. ";Olive-Officer")
        ctx:AddonMessage(OFFICER, "2;O;0;" .. (t - 60) .. ";Olive-Officer")
        T.truthy(ctx:Module("Policy"):IsOpen(), "an older choice does not undo a newer one")
        ctx:AddonMessage(OFFICER, "2;O;0;" .. (t + 1) .. ";Olive-Officer")
        T.falsy(ctx:Module("Policy"):IsOpen())
    end)

    T.it("closed wins when two choices carry the same stamp", function()
        local first, second = boot(), boot()
        local t = now(first)
        first:AddonMessage(OFFICER, "2;O;1;" .. t .. ";Olive-Officer")
        first:AddonMessage(OFFICER, "2;O;0;" .. t .. ";Olive-Officer")
        second:AddonMessage(OFFICER, "2;O;0;" .. t .. ";Olive-Officer")
        second:AddonMessage(OFFICER, "2;O;1;" .. t .. ";Olive-Officer")
        T.falsy(first:Module("Policy"):IsOpen())
        T.falsy(second:Module("Policy"):IsOpen())
    end)

    T.it("refuses a choice stamped in the future", function()
        local ctx = boot()
        ctx:AddonMessage(OFFICER, "2;O;1;" .. (now(ctx) + 3600) .. ";Olive-Officer")
        T.falsy(ctx:Module("Policy"):IsOpen())
        ctx:AddonMessage(OFFICER, "2;O;1;" .. (now(ctx) + 60) .. ";Olive-Officer")
        T.truthy(ctx:Module("Policy"):IsOpen(), "a clock that is a little ahead is tolerated")
    end)

    T.it("waits for the roster before judging a change", function()
        local guild =
            { name = "Slow", members = {}, officerRanks = { [1] = true }, flags = "full", rosterHidden = true }
        local ctx = H.Boot({ guild = guild, settle = false })
        ctx.wow:AddGuildMember(OFFICER, 1)
        ctx.wow:AddGuildMember(MEMBER, 3)
        ctx.wow:Advance(2)
        ctx:AddonMessage(MEMBER, "2;O;1;" .. now(ctx) .. ";Mo-Member")
        T.falsy(ctx:Module("Policy"):IsOpen())
        guild.rosterHidden = nil
        ctx.wow:Fire("GUILD_ROSTER_UPDATE", false)
        T.falsy(ctx:Module("Policy"):IsOpen(), "the roster says they have no such right")

        ctx:AddonMessage(OFFICER, "2;O;1;" .. now(ctx) .. ";Olive-Officer")
        T.truthy(ctx:Module("Policy"):IsOpen())
    end)

    T.it("judges a waiting change once the roster arrives", function()
        local guild =
            { name = "Slow", members = {}, officerRanks = { [1] = true }, flags = "full", rosterHidden = true }
        local ctx = H.Boot({ guild = guild, settle = false })
        ctx.wow:AddGuildMember(OFFICER, 1)
        ctx.wow:Advance(2)
        ctx:AddonMessage(OFFICER, "2;O;1;" .. now(ctx) .. ";Olive-Officer")
        T.falsy(ctx:Module("Policy"):IsOpen(), "not yet")
        guild.rosterHidden = nil
        ctx.wow:Fire("GUILD_ROSTER_UPDATE", false)
        T.truthy(ctx:Module("Policy"):IsOpen())
    end)
end)

T.describe("Open decks: passing it on", function()
    T.it("tells a member who just logged in, after a short random wait", function()
        local ctx = boot()
        local t = now(ctx)
        ctx:AddonMessage(OFFICER, "2;O;1;" .. t .. ";Olive-Officer")
        ctx.wow:Advance(30)
        ctx:ClearSent()
        ctx:AddonMessage(MEMBER, "2;Q;0.1.0")
        T.equal(#ctx:Sent("O"), 0, "not instantly")
        ctx.wow:Advance(7)
        T.equal(#ctx:Sent("O"), 1)
        T.same(ctx:LastSent("O"), { type = "O", on = true, at = t, by = "Olive-Officer" })
    end)

    T.it("stays silent when somebody else answered first", function()
        local ctx = boot()
        local t = now(ctx)
        ctx:AddonMessage(OFFICER, "2;O;1;" .. t .. ";Olive-Officer")
        ctx.wow:Advance(30)
        ctx:ClearSent()
        ctx:AddonMessage(MEMBER, "2;Q;0.1.0")
        ctx.wow:Advance(1)
        ctx:AddonMessage(OFFICER, "2;O;1;" .. t .. ";Olive-Officer") -- the officer's copy answers
        ctx.wow:Advance(10)
        T.equal(#ctx:Sent("O"), 0)
    end)

    T.it("has nothing to pass on when the setting was never touched", function()
        local ctx = boot()
        ctx:AddonMessage(MEMBER, "2;Q;0.1.0")
        ctx.wow:Advance(10)
        T.equal(#ctx:Sent("O"), 0)
    end)

    T.it("answers a crowd of logins once", function()
        local ctx = boot()
        ctx:AddonMessage(OFFICER, "2;O;1;" .. now(ctx) .. ";Olive-Officer")
        ctx.wow:Advance(30)
        ctx:ClearSent()
        for _ = 1, 10 do
            ctx:AddonMessage(MEMBER, "2;Q;0.1.0")
            ctx.wow:Advance(1)
        end
        ctx.wow:Advance(10)
        T.equal(#ctx:Sent("O"), 1)
    end)

    T.it("puts right a member who is behind", function()
        local ctx = boot()
        local t = now(ctx)
        ctx:AddonMessage(OFFICER, "2;O;0;" .. t .. ";Olive-Officer")
        ctx.wow:Advance(30)
        ctx:ClearSent()
        -- Somebody still believes the decks are open, from an older choice.
        ctx:AddonMessage(MEMBER, "2;O;1;" .. (t - 900) .. ";Olive-Officer")
        ctx.wow:Advance(7)
        T.same(ctx:LastSent("O"), { type = "O", on = false, at = t, by = "Olive-Officer" })
    end)

    T.it("puts right a member who DJs believing the decks are open", function()
        local ctx = boot()
        local t = now(ctx)
        ctx:AddonMessage(OFFICER, "2;O;0;" .. t .. ";Olive-Officer")
        ctx.wow:Advance(30)
        ctx:ClearSent()
        ctx:AddonMessage(MEMBER, ctx:StateText({ station = now(ctx) }))
        T.isNil(ctx:Module("Station"):GetSession())
        ctx.wow:Advance(7)
        T.equal(#ctx:Sent("O"), 1)
    end)
end)
