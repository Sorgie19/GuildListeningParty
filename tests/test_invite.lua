-- The invitation (Modules/Invite.lua): one line the player posts in guild
-- chat, or in the chat of the party or raid they are in, by clicking Invite
-- on My station or typing /glp invite. It is the only thing the addon ever
-- says in a chat channel.

local T = require("framework")
local H = require("helpers")

local STRAY = { name = "Stray", realm = "Elsewhere" }
local DJ = { name = "Dee", realm = "Jay" }

local function officer(options)
    options = options or {}
    options.player = options.player or { name = "Olive", realm = "Officer", rankIndex = 1 }
    return H.Boot(options)
end

--- Puts the player in a party (or a raid) led by somebody else.
local function group(ctx, raid)
    ctx:SetGroup({ members = { STRAY, ctx.wow.player }, leader = STRAY, raid = raid or false })
    ctx.wow:Advance(5)
end

local function onAir(ctx, room)
    ctx:Module("Booth"):Request(room)
    ctx.wow:Advance(5)
    T.truthy(ctx:Module("Booth"):IsOnAir())
end

local function invite(ctx)
    return ctx:Module("Invite")
end

T.describe("Invitation: what it says", function()
    T.it("names the player's own station and where to get the addon", function()
        local ctx = officer()
        ctx:Module("Booth"):SetStationName("Raid Night")
        onAir(ctx)
        T.equal(
            invite(ctx):Text(),
            "Come jam out with me! I am on air for the guild on Raid Night. "
                .. "Get the Guild Listening Party addon to listen along: guildlisteningparty.com"
        )
        ctx:AssertNoErrors()
    end)

    T.it("says a party's station is for the group", function()
        local ctx = officer()
        group(ctx)
        onAir(ctx, "party")
        T.equal(
            invite(ctx):Text(),
            "Come jam out with me! I am on air for our group. "
                .. "Get the Guild Listening Party addon to listen along: guildlisteningparty.com"
        )
        ctx:AssertNoErrors()
    end)

    T.it("invites to the station the player listens to, and to the addon alone when nothing is on", function()
        local ctx = officer()
        T.equal(
            invite(ctx):Text(),
            "Come jam out with me using the Guild Listening Party addon: "
                .. "one DJ, and everyone hears the same song. Get it at guildlisteningparty.com"
        )
        ctx.wow:AddGuildMember(DJ, 1)
        ctx:Module("Roster"):ScanRoster()
        local t = math.floor(ctx.wow.time)
        ctx:AddonMessage(
            DJ,
            ctx:StateText({ station = t, track = 1, startAt = t + 3, duration = 101, name = "Deep Cuts" })
        )
        ctx.wow:Advance(5)
        T.equal(
            invite(ctx):Text(),
            "Come listen with me! Deep Cuts is on air. "
                .. "Get the Guild Listening Party addon to listen along: guildlisteningparty.com"
        )
        ctx:AssertNoErrors()
    end)

    T.it("is plain text of one chat line, whatever the station is called", function()
        local ctx = officer()
        onAir(ctx)
        local Station = ctx:Module("Station")
        local view = Station.GetView
        for _, name in ipairs({ "Bad|cffff0000name|r", "Line\nbreak", string.rep("é", 200) }) do
            Station.GetView = function(self)
                local result = view(self)
                result.stationName = name
                return result
            end
            local text = invite(ctx):Text()
            T.falsy(text:find("[%c|]"), "no escape and no control character")
            T.truthy(#text <= 255, #text)
            -- Never cut in the middle of a character.
            local last = text:byte(#text)
            T.truthy(last < 128 or text:sub(-2) == "é", "ends on a whole character")
        end
        Station.GetView = view
        ctx:AssertNoErrors()
    end)

    T.it("uses the website's address from one place", function()
        local ctx = officer()
        local site = ctx.ns.Constants.WEBSITE:gsub("^%a+://", "")
        T.contains(invite(ctx):Text(), site)
        T.falsy(invite(ctx):Text():find("https://", 1, true), "the bare address: shorter to type")
    end)
end)

T.describe("Invitation: posting it", function()
    T.it("posts in guild chat when asked, and only then", function()
        local ctx = officer()
        onAir(ctx)
        ctx.wow:Advance(600)
        T.same(ctx.wow.said, {}, "an hour on air says nothing by itself")
        T.truthy(invite(ctx):Post("guild"))
        T.equal(#ctx.wow.said, 1)
        T.equal(ctx.wow.said[1].chat, "GUILD")
        T.equal(ctx.wow.said[1].text, invite(ctx):Text())
        ctx:AssertNoErrors()
    end)

    T.it("posts in the party's chat, or the raid's", function()
        local ctx = officer()
        group(ctx)
        T.equal(invite(ctx):ChatFor("party"), "PARTY")
        T.truthy(invite(ctx):Post("party"))
        T.equal(ctx.wow.said[1].chat, "PARTY")

        local raider = officer()
        group(raider, true)
        T.equal(invite(raider):ChatFor("party"), "RAID")
        T.truthy(invite(raider):Post("party"))
        T.equal(raider.wow.said[1].chat, "RAID")
        ctx:AssertNoErrors()
        raider:AssertNoErrors()
    end)

    T.it("waits a minute between two in the same chat", function()
        local ctx = officer()
        group(ctx)
        T.truthy(invite(ctx):Post("guild"))
        local ok, why, wait = invite(ctx):Post("guild")
        T.same({ ok, why }, { false, "wait" })
        T.truthy(wait > 50 and wait <= 60, wait)
        T.truthy(invite(ctx):Post("party"), "each chat has its own wait")
        ctx.wow:Advance(30)
        T.equal(invite(ctx):WaitFor("guild"), 30)
        ctx.wow:Advance(31)
        T.equal(invite(ctx):WaitFor("guild"), 0)
        T.truthy(invite(ctx):Post("guild"))
        T.equal(#ctx.wow.said, 3)
        ctx:AssertNoErrors()
    end)

    T.it("says why it cannot post", function()
        local alone = officer({ guild = false })
        T.same({ invite(alone):Post("guild") }, { false, "noguild" })
        T.same({ invite(alone):Post("party") }, { false, "nogroup" })
        T.same({ invite(alone):Post("everybody") }, { false, "noguild" })
        T.isNil(invite(alone):DefaultTarget())

        local ctx = officer()
        ctx.wow.chatLockdown = true
        T.same({ invite(ctx):Post("guild") }, { false, "lockdown" })
        ctx.wow.chatLockdown = false

        -- A client without the call.
        local send = ctx.env.C_ChatInfo.SendChatMessage
        ctx.env.C_ChatInfo.SendChatMessage = nil
        T.same({ invite(ctx):Post("guild") }, { false, "unsupported" })
        -- And one that refuses.
        ctx.env.C_ChatInfo.SendChatMessage = function()
            error("no")
        end
        T.same({ invite(ctx):Post("guild") }, { false, "failed" })
        T.equal(invite(ctx):WaitFor("guild"), 0, "nothing was posted, so there is nothing to wait for")
        ctx.env.C_ChatInfo.SendChatMessage = send
        T.truthy(invite(ctx):Post("guild"))
        T.same(alone.wow.said, {})
        alone:AssertNoErrors()
        ctx:AssertNoErrors()
    end)

    T.it("picks the chat of the room the player's station is for", function()
        local ctx = officer()
        group(ctx)
        T.equal(invite(ctx):DefaultTarget(), "guild")
        onAir(ctx, "party")
        T.equal(invite(ctx):DefaultTarget(), "party")
        local member = H.Boot({ guild = false })
        group(member)
        T.equal(invite(member):DefaultTarget(), "party")
    end)
end)

T.describe("Invitation: the command and the buttons", function()
    T.it("posts with /glp invite, and says how it went", function()
        local ctx = officer()
        group(ctx)
        ctx:Slash("invite")
        T.equal(ctx.wow.said[1].chat, "GUILD")
        T.truthy(ctx:Said("Invitation posted in guild chat."))
        ctx:Slash("invite party")
        T.equal(ctx.wow.said[2].chat, "PARTY")
        T.truthy(ctx:Said("Invitation posted in your group's chat."))
        ctx:Slash("invite guild")
        T.truthy(ctx:Said("You posted an invitation there a moment ago."))
        T.equal(#ctx.wow.said, 2)
        ctx:Slash("invite everyone")
        T.truthy(ctx:Said("/glp invite guild, or /glp invite party"))
        ctx.wow.chatLockdown = true
        ctx.wow:Advance(61)
        ctx:Slash("invite guild")
        T.truthy(ctx:Said("The game blocks addons from chat here"))
        ctx:AssertNoErrors()
    end)

    T.it("tells somebody with nobody to invite", function()
        local ctx = officer({ guild = false })
        ctx:Slash("invite")
        T.truthy(ctx:Said("there is nobody to invite"))
        ctx:Slash("invite guild")
        T.truthy(ctx:Said("You are not in a guild."))
        ctx:Slash("invite raid")
        T.truthy(ctx:Said("You are not in a party."))
        T.same(ctx.wow.said, {})
        ctx:AssertNoErrors()
    end)

    T.it("is listed in /glp help", function()
        local ctx = officer()
        ctx:Slash("help")
        T.truthy(ctx:Said("/glp invite"))
    end)

    T.it("has a button for each chat on My station, which shows the line before it is posted", function()
        local ctx = officer()
        onAir(ctx)
        ctx.ns.UI:ShowPage("dj")
        ctx.wow:Advance(0.2)
        local band = ctx.ns.UI.window.pages.dj.band
        T.equal(band.inviteGuild.label:GetText(), "Invite guild")
        T.truthy(band.inviteGuild:IsEnabled())
        T.falsy(band.inviteParty:IsEnabled(), "in no group: nobody to invite there")

        -- The tooltip is the very line.
        local lines = band.inviteGuild.tipText()
        T.contains(lines[2], "Come jam out with me! I am on air for the guild on Olive's Station.")
        T.equal(#lines, 2)
        band.inviteGuild:GetScript("OnEnter")(band.inviteGuild)
        band.inviteGuild:GetScript("OnLeave")(band.inviteGuild)

        band.inviteGuild:Click()
        T.equal(#ctx.wow.said, 1)
        T.equal(ctx.wow.said[1].chat, "GUILD")
        T.truthy(ctx:Said("Invitation posted in guild chat."))
        T.contains(band.inviteGuild.tipText()[3], "the next in")
        band.inviteGuild:Click()
        T.equal(#ctx.wow.said, 1, "a second click within the minute posts nothing")

        group(ctx, true)
        ctx.wow:Advance(0.5)
        T.equal(band.inviteParty.label:GetText(), "Invite raid")
        T.truthy(band.inviteParty:IsEnabled())
        band.inviteParty:Click()
        T.equal(ctx.wow.said[2].chat, "RAID")
        ctx:AssertNoErrors()
    end)

    T.it("shows in the status report whether the game lets it post", function()
        local ctx = officer()
        T.contains(ctx.ns.Diagnostics:BuildText(), "[Invitation]")
        T.contains(ctx.ns.Diagnostics:BuildText(), "the game lets addons post: yes")
    end)
end)
