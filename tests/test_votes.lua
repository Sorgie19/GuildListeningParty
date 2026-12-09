-- Vote to skip (docs/STATIONS.md phase C): with the DJ's setting on, the
-- listeners of a station vote against the song that is on; the DJ's copy
-- skips it once more than half (or two-thirds) of the listeners, and at
-- least two, have voted.

local T = require("framework")
local H = require("helpers")

local FANS = {}
for index = 1, 5 do
    FANS[index] = { name = "Fan" .. string.char(64 + index), realm = "Crowd" }
end

-- Library used here: song 1 = 101 s, song 2 = 60 s, song 5 = 31 s.

--- An officer on air, playing song 1 (song 2 follows), with `listeners`
--- guild members saying they listen. Returns the client and the song's key.
local function host(mode, listeners)
    local ctx = H.Boot({ player = { name = "Olive", realm = "Officer", rankIndex = 1 } })
    for _, fan in ipairs(FANS) do
        ctx.wow:AddGuildMember(fan, 3)
    end
    ctx:Module("Roster"):ScanRoster()
    ctx.ns.Settings:Set("skipVotes", mode)
    ctx:Module("Booth"):Request()
    ctx.wow:Advance(5)
    ctx:Module("Booth"):Play(1)
    ctx.wow:Advance(4)
    local state = ctx:LastSent("S")
    for index = 1, listeners do
        local text = ctx:Module("Comm").Encode("L", { station = state.station, on = true, version = "0.4.0" })
        ctx:AddonMessage(FANS[index], text)
    end
    return ctx, state.track .. ":" .. state.startAt, state.station
end

local function vote(ctx, who, slot, station)
    station = station or ctx:Module("Booth").station
    ctx:AddonMessage(who, assert(ctx:Module("Comm").Encode("V", { station = station, slot = slot })))
end

local function song(ctx)
    return ctx:Module("Booth"):GetView().trackId
end

T.describe("Vote to skip: the DJ's count", function()
    T.it("skips at more than half of the listeners, and not at half", function()
        local ctx, slot = host("half", 4)
        vote(ctx, FANS[1], slot)
        vote(ctx, FANS[2], slot)
        T.equal(song(ctx), 1, "two of four is half, not more")
        T.equal(ctx:Module("Booth"):GetView().votes, 2)
        vote(ctx, FANS[3], slot)
        T.equal(song(ctx), 2, "three of four: skipped to the next song")
        T.truthy(ctx:Said("Your listeners voted to skip the song (3 of 4)."))
        ctx:AssertNoErrors()
    end)

    T.it("skips at two-thirds of the listeners", function()
        local ctx, slot = host("twothirds", 3)
        vote(ctx, FANS[1], slot)
        T.equal(song(ctx), 1)
        vote(ctx, FANS[2], slot)
        T.equal(song(ctx), 2, "two of three")

        local four, slot4 = host("twothirds", 4)
        vote(four, FANS[1], slot4)
        vote(four, FANS[2], slot4)
        T.equal(song(four), 1, "two of four is less than two-thirds")
        vote(four, FANS[3], slot4)
        T.equal(song(four), 2)
    end)

    T.it("takes at least two votes, however few listen", function()
        local ctx, slot = host("half", 1)
        vote(ctx, FANS[1], slot)
        T.equal(song(ctx), 1, "one of one is not enough")
    end)

    T.it("counts a voter once, ignores votes about another song, and takes none while off", function()
        local ctx, slot = host("half", 3)
        vote(ctx, FANS[1], slot)
        vote(ctx, FANS[1], slot)
        vote(ctx, FANS[1], slot)
        T.equal(ctx:Module("Booth"):GetView().votes, 1)
        vote(ctx, FANS[2], "1:1796000000")
        vote(ctx, FANS[2], slot, ctx:Module("Booth").station - 5)
        T.equal(ctx:Module("Booth"):GetView().votes, 1, "an old song, another station")
        T.equal(song(ctx), 1)
        -- A vote from somebody who does not listen counts for nothing.
        vote(ctx, FANS[5], slot)
        T.equal(ctx:Module("Booth"):GetView().votes, 1)

        local off, offSlot = host("off", 3)
        vote(off, FANS[1], offSlot)
        vote(off, FANS[2], offSlot)
        vote(off, FANS[3], offSlot)
        T.equal(song(off), 1)
        T.equal(off:LastSent("S").skip, 0)
        ctx:AssertNoErrors()
    end)

    T.it("measures against the listeners of the moment: a listener leaving can tip it", function()
        local ctx, slot, station = host("half", 4)
        vote(ctx, FANS[1], slot)
        vote(ctx, FANS[2], slot)
        T.equal(song(ctx), 1)
        -- A listener who did not vote goes: two of three.
        ctx:AddonMessage(FANS[4], ctx:Module("Comm").Encode("L", { station = station, on = false, version = "0.4.0" }))
        T.equal(song(ctx), 2)

        local other, otherSlot, otherStation = host("half", 4)
        vote(other, FANS[1], otherSlot)
        vote(other, FANS[2], otherSlot)
        -- A voter goes: their vote goes with them (one of three).
        other:AddonMessage(
            FANS[2],
            other:Module("Comm").Encode("L", { station = otherStation, on = false, version = "0.4.0" })
        )
        T.equal(other:Module("Booth"):GetView().votes, 1)
        vote(other, FANS[3], otherSlot)
        T.equal(song(other), 2, "two of three")
    end)

    T.it("starts afresh with every song, and tells the listeners the count", function()
        local ctx, slot = host("half", 4)
        vote(ctx, FANS[1], slot)
        ctx.wow:Advance(1)
        T.equal(ctx:LastSent("S").votes, 1, "the count goes out")
        T.equal(ctx:LastSent("S").skip, 1)
        ctx:Module("Booth"):Skip()
        local state = ctx:LastSent("S")
        T.equal(state.votes, 0)
        local newSlot = state.track .. ":" .. state.startAt
        vote(ctx, FANS[1], slot)
        T.equal(ctx:Module("Booth"):GetView().votes, 0, "the old song's vote is gone")
        vote(ctx, FANS[1], newSlot)
        T.equal(ctx:Module("Booth"):GetView().votes, 1)
        ctx:AssertNoErrors()
    end)
end)

T.describe("Vote to skip: a guild", function()
    local function guild()
        local net = H.Network({
            { name = "Olive", realm = "Officer", rankIndex = 1 },
            { name = "Mo", realm = "Member", rankIndex = 3 },
            { name = "Pat", realm = "Plain", rankIndex = 3 },
            { name = "Gil", realm = "Master", rankIndex = 0 },
            { name = "Lars", realm = "Listener", rankIndex = 3 },
        })
        T.equal(net.Olive:Module("Booth"):Request(), "checking")
        net:Advance(4.5)
        net.Olive:Module("Booth"):Play(1)
        net:Advance(8)
        return net
    end

    local function playing(ctx)
        local current = ctx:Module("Player"):GetCurrent()
        return current and current.trackId or nil
    end

    T.it("shows Vote to skip only when the DJ allows it, and skips for everyone once enough vote", function()
        local net = guild()
        T.isNil(net.Mo:Module("Station"):GetView().voteSlot, "off by default")
        net.Mo:Slash("vote")
        T.truthy(net.Mo:Said("This station takes no votes to skip."))
        net.Olive.ns.Settings:Set("skipVotes", "half")
        net:Advance(1)
        local view = net.Mo:Module("Station"):GetView()
        T.equal(view.skipMode, 1)
        T.truthy(view.voteSlot)
        T.same({ view.votes, view.voteOf }, { 0, 4 })

        net.Mo:Slash("vote")
        T.truthy(net.Mo:Said("You voted to skip this song (1 of 4 listening)."))
        net.Mo:Slash("vote")
        T.truthy(net.Mo:Said("You already voted to skip this song."))
        net:Advance(1)
        T.equal(net.Pat:Module("Station"):GetView().votes, 1, "everybody sees the count")
        net.Pat:Slash("vote")
        net:Advance(1)
        T.equal(playing(net.Gil), 1, "two of four: not yet")
        net.Gil:Slash("vote")
        net:Advance(5)
        for _, ctx in ipairs(net.clients) do
            T.equal(playing(ctx), 2, ctx.wow.player.name .. " hears the next song")
        end
        T.truthy(net.Olive:Said("Your listeners voted to skip the song (3 of 4)."))
        -- A new song: everybody may vote again.
        view = net.Mo:Module("Station"):GetView()
        T.falsy(view.voted)
        T.equal(view.votes, 0)
        net.Olive:Slash("vote")
        T.truthy(net.Olive:Said("It is your station: use Next song."))
        net:AssertNoErrors()
    end)

    T.it("offers the vote on Now Playing and in the mini player, and the setting on My station", function()
        local net = guild()
        net.Olive.ns.UI:ShowPage("dj")
        net.Mo.ns.UI:ShowPage("now")
        net:Advance(0.5)
        local booth = net.Olive.ns.UI.window.pages.dj.booth
        T.truthy(booth.skipVotes:IsShown())
        booth.skipVotes:Choose("twothirds")
        net:Advance(1)
        T.equal(net.Olive.ns.Settings:Get("skipVotes"), "twothirds")
        T.equal(net.Olive:LastSent("S").skip, 2)
        local page = net.Mo.ns.UI.window.pages.now
        T.truthy(page.vote:IsShown())
        T.equal(page.vote.label:GetText(), "Vote to skip (0 of 4)")
        page.vote:Click()
        net:Advance(1)
        T.equal(page.vote.label:GetText(), "Voted (1 of 4)")
        T.falsy(page.vote:IsEnabled())
        local mini = net.Mo.ns.UI.Mini.frame
        T.truthy(mini.vote:IsShown())
        T.equal(mini.vote.label:GetText(), "Voted 1/4")
        T.contains(booth.next:GetText(), "Votes to skip this song: 1 of 4 listening.")
        page.vote:GetScript("OnEnter")(page.vote)
        page.vote:GetScript("OnLeave")(page.vote)
        -- The DJ sees no vote button of their own.
        net.Olive.ns.UI:ShowPage("now")
        net:Advance(0.5)
        T.falsy(net.Olive.ns.UI.window.pages.now.vote:IsShown())
        net.Mo:Module("Station"):TuneOut()
        net:Advance(0.5)
        T.falsy(page.vote:IsShown(), "nothing to vote while tuned out")
        net:AssertNoErrors()
    end)
end)
