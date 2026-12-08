local T = require("framework")
local H = require("helpers")

local GM = { name = "Gil", realm = "Master" }
local OFFICER = { name = "Olive", realm = "Officer" }
local VETERAN = { name = "Vera", realm = "Veteran" }
local MEMBER = { name = "Mo", realm = "Member" }

local function boot(options)
    local ctx = H.Boot(options)
    ctx.wow:AddGuildMember(GM, 0)
    ctx.wow:AddGuildMember(OFFICER, 1)
    ctx.wow:AddGuildMember(VETERAN, 2)
    ctx.wow:AddGuildMember(MEMBER, 3)
    ctx:Module("Roster"):ScanRoster()
    return ctx
end

T.describe("Roster: identity", function()
    T.it("keys the local player by first name and surname", function()
        local ctx = H.Boot()
        local Roster = ctx:Module("Roster")
        T.equal(Roster:GetPlayerKey(), "Tester-Mctest")
        T.equal(Roster:Display("Tester-Mctest"), "Tester Mctest")
        T.truthy(Roster:IsSelf(Roster:KeyFor("Tester Mctest")))
        T.truthy(Roster:IsSelf(Roster:KeyFor("Tester-Mctest")))
        T.falsy(Roster:IsSelf(Roster:KeyFor("Tester Other")))
    end)

    T.it("keys players by name and realm on clients with realms", function()
        local ctx = H.Boot({ surnames = false, player = { name = "Bob", realm = "Area 52" } })
        local Roster = ctx:Module("Roster")
        T.equal(Roster:GetPlayerKey(), "Bob-Area52")
        T.equal(Roster:KeyFor("Ann"), "Ann-Area52")
        T.equal(Roster:KeyFor("Ann-Stormrage"), "Ann-Stormrage")
        T.equal(Roster:Display("Ann-Area52"), "Ann")
        T.equal(Roster:Display("Ann-Stormrage"), "Ann-Stormrage")
    end)

    T.it("waits for a readable name", function()
        local ctx = H.Boot({ login = false })
        ctx.wow.playerNameSecret = true
        ctx.wow:Fire("PLAYER_LOGIN")
        T.falsy(ctx:Module("Roster"):IsReady())
        ctx.wow.playerNameSecret = false
        ctx.wow:Fire("PLAYER_ENTERING_WORLD", true, false)
        T.truthy(ctx:Module("Roster"):IsReady())
        ctx:AssertNoErrors()
    end)
end)

T.describe("Roster: guild", function()
    T.it("finds the guild and loads its members", function()
        local ctx = boot()
        local Roster = ctx:Module("Roster")
        T.equal(Roster:GetGuildKey(), "guild:Listening Party")
        T.equal(Roster:GetCount(), 5)
        T.equal(Roster:GetReadiness(), "ready")
    end)

    T.it("believes 'not in a guild' only once the world has loaded", function()
        local ctx = H.Boot({ guild = false, settle = false })
        local Roster = ctx:Module("Roster")
        T.falsy(Roster:HasGuild())
        T.equal(Roster:GetReadiness(), "unavailable")
        ctx.wow:Advance(30)
        T.falsy(Roster:HasGuild())
        T.isNil(Roster:GetSelfStanding())
        ctx:AssertNoErrors()
    end)

    T.it("waits for guild data that arrives late", function()
        local guild = { name = "Late Guild", members = {}, officerRanks = {}, flags = "full", pending = true }
        local ctx = H.Boot({ guild = guild, settle = false })
        local Roster = ctx:Module("Roster")
        T.falsy(Roster:HasGuild())
        guild.pending = nil
        ctx.wow:Fire("PLAYER_GUILD_UPDATE", "player")
        T.equal(Roster:GetGuildKey(), "guild:Late Guild")
    end)

    T.it("reports a roster that never arrives as unavailable", function()
        local guild = { name = "Hidden", members = {}, officerRanks = {}, flags = "full", rosterHidden = true }
        local ctx = H.Boot({ guild = guild, settle = false })
        local Roster = ctx:Module("Roster")
        T.equal(Roster:GetReadiness(), "loading")
        ctx.wow:Advance(25)
        T.equal(Roster:GetReadiness(), "unavailable")
    end)

    T.it("keeps the roster it has when the client answers with nothing", function()
        local ctx = boot()
        local Roster = ctx:Module("Roster")
        ctx.wow.guild.rosterHidden = true
        T.falsy(Roster:ScanRoster())
        T.equal(Roster:GetCount(), 5)
    end)

    T.it("coalesces bursts of roster updates", function()
        local ctx = boot()
        local scans = 0
        ctx.ns.Events:Subscribe("ROSTER_UPDATED", function()
            scans = scans + 1
        end)
        for _ = 1, 10 do
            ctx.wow:Fire("GUILD_ROSTER_UPDATE", false)
        end
        ctx.wow:Advance(6)
        T.equal(scans, 1)
    end)

    T.it("finds a new guild's name that arrives late, without another event", function()
        local ctx = boot()
        local Roster = ctx:Module("Roster")
        local old = Roster:GetGuildKey()
        -- Joined a new guild; the client knows that, but not its name yet.
        ctx.wow.guild = { name = "New Home", members = {}, officerRanks = {}, flags = "full", pending = true }
        ctx.wow:Fire("PLAYER_GUILD_UPDATE", "player")
        T.equal(Roster:GetGuildKey(), old, "nothing to go on yet")
        ctx.wow.guild.pending = nil
        ctx.wow:Advance(3)
        T.equal(Roster:GetGuildKey(), "guild:New Home", "it asked again by itself")
        ctx:AssertNoErrors()
    end)

    T.it("notices a change of guild from a roster update", function()
        local ctx = boot()
        local Roster = ctx:Module("Roster")
        -- The guild changed, but PLAYER_GUILD_UPDATE fired while the client
        -- still named the old one; the next roster update names the new one.
        ctx.wow.guild = { name = "New Home", members = {}, officerRanks = {}, flags = "full" }
        ctx.wow:Fire("GUILD_ROSTER_UPDATE", false)
        T.equal(Roster:GetGuildKey(), "guild:New Home")
        T.isNil(Roster:GetStanding(Roster:KeyFor("Gil Master")), "the old guild's members are forgotten")
        ctx:AssertNoErrors()
    end)

    T.it("does not take a roster update for leaving the guild", function()
        local ctx = boot()
        local Roster = ctx:Module("Roster")
        local guild = ctx.wow.guild
        ctx.wow.guild = nil -- the client briefly reporting no guild
        ctx.wow:Fire("GUILD_ROSTER_UPDATE", false)
        T.truthy(Roster:HasGuild())
        ctx.wow.guild = guild
        ctx:AssertNoErrors()
    end)

    T.it("forgets the old guild's members when the guild changes", function()
        local ctx = boot()
        local Roster = ctx:Module("Roster")
        ctx.wow.guild = { name = "New Home", members = {}, officerRanks = {}, flags = "full" }
        ctx.wow:Fire("PLAYER_GUILD_UPDATE", "player")
        T.equal(Roster:GetGuildKey(), "guild:New Home")
        T.equal(Roster:GetCount(), 0)
        T.isNil(Roster:GetStanding(Roster:KeyFor("Gil Master")))
    end)
end)

T.describe("Roster: standing", function()
    T.it("treats the guild master and officer ranks as leadership", function()
        local ctx = boot()
        local Roster = ctx:Module("Roster")
        T.equal(Roster:GetStanding(Roster:KeyFor("Gil Master")), "leader")
        T.equal(Roster:GetStanding(Roster:KeyFor("Olive Officer")), "leader")
        T.equal(Roster:GetStanding(Roster:KeyFor("Vera Veteran")), "member")
        T.equal(Roster:GetStanding(Roster:KeyFor("Mo Member")), "member")
        T.isNil(Roster:GetStanding(Roster:KeyFor("Nobody Here")))
        T.equal(Roster.rankSource, "flags")
    end)

    T.it("reads officer rights from the rank's permissions, wherever the rank sits", function()
        local ctx = boot()
        ctx.wow.guild.officerRanks = { [2] = true } -- rank 1 is honorary, rank 2 runs the guild
        local Roster = ctx:Module("Roster")
        Roster:ScanRoster()
        T.equal(Roster:GetStanding(Roster:KeyFor("Olive Officer")), "member")
        T.equal(Roster:GetStanding(Roster:KeyFor("Vera Veteran")), "leader")
        T.equal(Roster:GetSelfStanding(), "leader") -- the test player is rank 2
    end)

    T.it("accepts officer chat rights where the client has no officer flag", function()
        local ctx = boot()
        ctx.wow.guild.flags = "chat"
        local Roster = ctx:Module("Roster")
        Roster:ScanRoster()
        T.equal(Roster:GetStanding(Roster:KeyFor("Olive Officer")), "leader")
        T.equal(Roster:GetStanding(Roster:KeyFor("Vera Veteran")), "member")
    end)

    T.it("falls back on the top two ranks when permissions cannot be read", function()
        local ctx = boot()
        ctx.wow.guild.flags = "none"
        ctx.wow.guild.officerRanks = { [3] = true } -- unknowable without flags
        local Roster = ctx:Module("Roster")
        Roster:ScanRoster()
        T.equal(Roster:GetStanding(Roster:KeyFor("Gil Master")), "leader")
        T.equal(Roster:GetStanding(Roster:KeyFor("Olive Officer")), "leader")
        T.equal(Roster:GetStanding(Roster:KeyFor("Vera Veteran")), "member")
        T.equal(Roster:GetStanding(Roster:KeyFor("Mo Member")), "member")
        T.equal(Roster.rankSource, "fallback")
    end)

    T.it("notices when a rank's rights change", function()
        local ctx = boot()
        local Roster = ctx:Module("Roster")
        T.equal(Roster:GetStanding(Roster:KeyFor("Vera Veteran")), "member")
        ctx.wow.guild.officerRanks[2] = true
        Roster:ScanRoster()
        T.equal(Roster:GetStanding(Roster:KeyFor("Vera Veteran")), "leader")
    end)

    T.it("matches roster names written with a dash", function()
        local guild =
            { name = "Dashed", members = {}, officerRanks = { [1] = true }, flags = "full", rosterNameStyle = "dash" }
        local ctx = H.Boot({ guild = guild })
        ctx.wow:AddGuildMember(OFFICER, 1)
        local Roster = ctx:Module("Roster")
        Roster:ScanRoster()
        T.equal(Roster.nameShape, "w-w")
        T.equal(Roster:GetStanding(Roster:KeyFor("Olive Officer")), "leader")
        T.equal(Roster:GetSelfStanding(), "member")
    end)

    T.it("matches a roster that only lists first names, unless two members share one", function()
        local guild =
            { name = "Firsts", members = {}, officerRanks = { [1] = true }, flags = "full", rosterNameStyle = "first" }
        local ctx = H.Boot({ guild = guild })
        ctx.wow:AddGuildMember(OFFICER, 1)
        ctx.wow:AddGuildMember({ name = "Sam", realm = "One" }, 1)
        ctx.wow:AddGuildMember({ name = "Sam", realm = "Two" }, 3)
        local Roster = ctx:Module("Roster")
        Roster:ScanRoster()
        T.equal(Roster:GetStanding(Roster:KeyFor("Olive Officer")), "leader")
        T.isNil(Roster:GetStanding(Roster:KeyFor("Sam One")), "an ambiguous first name proves nothing")
    end)

    T.it("uses the game's own answer for the player until the roster lists them", function()
        local guild =
            { name = "Hidden", members = {}, officerRanks = { [1] = true }, flags = "full", rosterHidden = true }
        local ctx = H.Boot({ guild = guild, player = { name = "Olive", realm = "Officer", rankIndex = 1 } })
        local Roster = ctx:Module("Roster")
        T.equal(Roster:GetCount(), 0)
        T.truthy(Roster:IsSelfLeader())
        T.equal(Roster:GetSelfStanding(), "leader")

        local plain = H.Boot({
            guild = {
                name = "Hidden",
                members = {},
                officerRanks = { [1] = true },
                flags = "full",
                rosterHidden = true,
            },
        })
        T.equal(plain:Module("Roster"):GetSelfStanding(), "member")
    end)
end)

T.describe("Roster: station owners", function()
    T.it("gives a listed character the owner's pass whatever its rank", function()
        local ctx = boot({ owners = { "Mo-Member" } })
        local Roster = ctx:Module("Roster")
        T.equal(Roster:GetStanding(Roster:KeyFor("Mo Member")), "owner")
        T.truthy(Roster:IsOwner(Roster:KeyFor("mo member")), "case does not matter")
        T.equal(Roster:IsLeader(Roster:KeyFor("Mo Member")), false, "an owner is not leadership by that alone")
        T.equal(Roster:GetStanding(Roster:KeyFor("Vera Veteran")), "member")
    end)

    T.it("recognises the local player as an owner", function()
        local ctx = H.Boot({ owners = { "Tester Mctest" } })
        local Roster = ctx:Module("Roster")
        T.equal(Roster:GetSelfStanding(), "owner")
        T.falsy(Roster:IsSelfLeader())
    end)

    T.it("ships a well-formed owner list", function()
        local ctx = H.Boot({ login = false })
        local owners = ctx.ns.STATION_OWNERS
        T.equal(type(owners), "table")
        for _, name in ipairs(owners) do
            T.truthy(
                type(name) == "string" and name:match("^[^%s%-]+[%s%-][^%s%-]+$"),
                "owner entry: " .. tostring(name)
            )
        end
    end)

    T.it("survives a missing owner list", function()
        local ctx = boot({ owners = {} })
        T.falsy(ctx:Module("Roster"):IsOwner("Anyone-Atall"))
        T.falsy(ctx:Module("Roster"):IsOwner(nil))
    end)
end)
