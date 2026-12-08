-- The station as a listener's copy sees it: one client, with programmes
-- arriving as addon messages from other guild members.

local T = require("framework")
local H = require("helpers")

local DJ = { name = "Dee", realm = "Jay" } -- an officer
local RIVAL = { name = "Rita", realm = "Rival" } -- another officer
local MEMBER = { name = "Mo", realm = "Member" } -- no officer rights
local OTHER = { name = "Otto", realm = "Other" } -- no officer rights

local function boot(options)
    local ctx = H.Boot(options)
    ctx.wow:AddGuildMember(DJ, 1)
    ctx.wow:AddGuildMember(RIVAL, 1)
    ctx.wow:AddGuildMember(MEMBER, 3)
    ctx.wow:AddGuildMember(OTHER, 3)
    ctx:Module("Roster"):ScanRoster()
    return ctx
end

local function now(ctx)
    return math.floor(ctx.wow.time)
end

--- Song number the sound output is playing, or nil.
local function playing(ctx)
    local current = ctx:Module("Player"):GetCurrent()
    return current and current.trackId or nil
end

local function status(ctx)
    return ctx:Module("Station"):GetView().status
end

local function openDecks(ctx, on)
    local policy = ctx:Module("Policy"):Get()
    policy.on, policy.at, policy.by = on, now(ctx), "Dee-Jay"
    ctx.ns.Events:Publish("POLICY_CHANGED", on)
end

-- Library used here: song 1 = 101 s, song 2 = 60 s, song 5 = 31 s.

T.describe("Station: following a DJ", function()
    T.it("starts the song at the announced time, not when the message arrives", function()
        local ctx = boot()
        local t = now(ctx)
        ctx:AddonMessage(DJ, ctx:StateText({ station = t, track = 1, startAt = t + 3, duration = 101 }))
        T.isNil(playing(ctx))
        T.equal(status(ctx), "starting")
        ctx.wow:Advance(2.9)
        T.isNil(playing(ctx))
        ctx.wow:Advance(0.2)
        T.equal(playing(ctx), 1)
        T.same(ctx:Hearing(), { "001-one.ogg" })
        T.equal(status(ctx), "playing")
        T.equal(#ctx.wow.played, 1, "started exactly once")
        ctx:AssertNoErrors()
    end)

    T.it("says who is on air", function()
        local ctx = boot()
        local t = now(ctx)
        ctx:AddonMessage(DJ, ctx:StateText({ station = t }))
        T.truthy(ctx:Said("Dee Jay is on air"))
        local view = ctx:Module("Station"):GetView()
        T.truthy(view.onAir)
        T.equal(view.djName, "Dee Jay")
        T.equal(view.status, "idle")
        T.falsy(view.mine)
    end)

    T.it("stays quiet in chat when the player asked it to", function()
        local ctx = boot()
        ctx.ns.Settings:Set("chatNotices", false)
        ctx:AddonMessage(DJ, ctx:StateText({ station = now(ctx) }))
        T.falsy(ctx:Said("is on air"))
        T.truthy(ctx:Module("Station"):GetSession())
    end)

    T.it("changes to the announced next song on time without another message", function()
        local ctx = boot()
        local t = now(ctx)
        ctx:AddonMessage(
            DJ,
            ctx:StateText({
                station = t,
                track = 2,
                startAt = t + 3,
                duration = 60,
                next = 5,
                nextStartAt = t + 64,
                nextDuration = 31,
            })
        )
        ctx.wow:Advance(62.9)
        T.equal(playing(ctx), 2)
        ctx.wow:Advance(1) -- song 2 has run its 60 s; a second of silence follows
        T.isNil(playing(ctx))
        ctx.wow:Advance(0.2)
        T.equal(playing(ctx), 5)
        T.equal(#ctx.wow.played, 2)
        T.near(ctx.wow.played[2].time, t + 64, 0.001)
        ctx:AssertNoErrors()
    end)

    T.it("keeps playing when the DJ confirms what was already scheduled", function()
        local ctx = boot()
        local t = now(ctx)
        ctx:AddonMessage(
            DJ,
            ctx:StateText({
                station = t,
                track = 2,
                startAt = t + 3,
                duration = 60,
                next = 5,
                nextStartAt = t + 64,
                nextDuration = 31,
            })
        )
        ctx.wow:Advance(64.5)
        -- The DJ's copy now reports song 5 as the current one.
        ctx:AddonMessage(DJ, ctx:StateText({ station = t, rev = 2, track = 5, startAt = t + 64, duration = 31 }))
        ctx.wow:Advance(5)
        T.equal(playing(ctx), 5)
        T.equal(#ctx.wow.played, 2, "song 5 was not started a second time")
    end)

    T.it("ignores a repeat and an out-of-date programme", function()
        local ctx = boot()
        local t = now(ctx)
        ctx:AddonMessage(DJ, ctx:StateText({ station = t, rev = 5, track = 1, startAt = t + 3, duration = 101 }))
        ctx.wow:Advance(4)
        ctx:AddonMessage(DJ, ctx:StateText({ station = t, rev = 5, track = 1, startAt = t + 3, duration = 101 }))
        ctx:AddonMessage(DJ, ctx:StateText({ station = t, rev = 4, track = 2, startAt = t + 1, duration = 60 }))
        ctx:AddonMessage(DJ, ctx:StateText({ station = t - 500, rev = 9, track = 2, startAt = t + 1, duration = 60 }))
        ctx.wow:Advance(2)
        T.equal(playing(ctx), 1)
        T.equal(#ctx.wow.played, 1)
    end)

    T.it("cuts over when the DJ picks another song", function()
        local ctx = boot()
        local t = now(ctx)
        ctx:AddonMessage(DJ, ctx:StateText({ station = t, track = 1, startAt = t + 3, duration = 101 }))
        ctx.wow:Advance(20)
        local t2 = now(ctx)
        ctx:AddonMessage(DJ, ctx:StateText({ station = t, rev = 2, track = 2, startAt = t2 + 3, duration = 60 }))
        ctx.wow:Advance(1.5)
        T.equal(playing(ctx), 1, "the old song plays on until just before the new one")
        ctx.wow:Advance(1)
        T.isNil(playing(ctx), "faded out a second ahead")
        T.equal(ctx.wow.played[1].fade, 1000)
        ctx.wow:Advance(0.6)
        T.equal(playing(ctx), 2)
        ctx:AssertNoErrors()
    end)

    T.it("fades out when the DJ stops the music", function()
        local ctx = boot()
        local t = now(ctx)
        ctx:AddonMessage(DJ, ctx:StateText({ station = t, track = 1, startAt = t + 3, duration = 101 }))
        ctx.wow:Advance(20)
        ctx:AddonMessage(DJ, ctx:StateText({ station = t, rev = 2 }))
        T.isNil(playing(ctx))
        T.equal(ctx.wow.played[1].fade, 1500)
        T.equal(status(ctx), "idle")
    end)

    T.it("fades out when the DJ goes off air", function()
        local ctx = boot()
        local t = now(ctx)
        ctx:AddonMessage(DJ, ctx:StateText({ station = t, track = 1, startAt = t + 3, duration = 101 }))
        ctx.wow:Advance(20)
        ctx:AddonMessage(DJ, "2;E;" .. t .. ";2")
        T.isNil(playing(ctx))
        T.isNil(ctx:Module("Station"):GetSession())
        T.equal(status(ctx), "offair")
        T.truthy(ctx:Said("Dee Jay went off air"))
        T.equal(ctx:Module("Station"):GetView().lastEnded.name, "Dee Jay")
    end)

    T.it("ignores an off-air message about some other set", function()
        local ctx = boot()
        local t = now(ctx)
        ctx:AddonMessage(DJ, ctx:StateText({ station = t, track = 1, startAt = t + 3, duration = 101 }))
        ctx.wow:Advance(5)
        ctx:AddonMessage(DJ, "2;E;" .. (t - 900) .. ";2")
        ctx:AddonMessage(RIVAL, "2;E;" .. t .. ";2")
        T.equal(playing(ctx), 1)
    end)

    T.it("follows a new set by the same DJ", function()
        local ctx = boot()
        local t = now(ctx)
        ctx:AddonMessage(DJ, ctx:StateText({ station = t, rev = 40, track = 1, startAt = t + 3, duration = 101 }))
        ctx.wow:Advance(10)
        local t2 = now(ctx)
        ctx:AddonMessage(DJ, ctx:StateText({ station = t2, rev = 1, track = 2, startAt = t2 + 3, duration = 60 }))
        ctx.wow:Advance(4)
        T.equal(playing(ctx), 2)
        T.equal(ctx:Module("Station"):GetSession().id, t2)
    end)
end)

T.describe("Station: joining late", function()
    local function midSong(ctx, into, overrides)
        local t = now(ctx)
        local values = { station = t - into - 10, track = 1, startAt = t - into, duration = 101 }
        for key, value in pairs(overrides or {}) do
            values[key] = value
        end
        ctx:AddonMessage(DJ, ctx:StateText(values))
        return t
    end

    -- Jumping in at the current spot, the default, is covered in test_parts.lua.

    T.it("plays the song from the top when the player prefers that, and says they run behind", function()
        local ctx = boot()
        ctx.ns.Settings:Set("joinPolicy", "restart")
        midSong(ctx, 30)
        T.equal(playing(ctx), 1)
        local view = ctx:Module("Station"):GetView()
        T.equal(view.status, "playing")
        T.truthy(view.behind)
        T.near(view.elapsed, 0, 0.01)
    end)

    T.it("waits for the next song when the player prefers that", function()
        local ctx = boot()
        ctx.ns.Settings:Set("joinPolicy", "wait")
        midSong(ctx, 30)
        T.isNil(playing(ctx))
        T.equal(status(ctx), "waiting")
        T.equal(#ctx.wow.played, 0)
    end)

    T.it("joins the next song on time after waiting", function()
        local ctx = boot()
        ctx.ns.Settings:Set("joinPolicy", "wait")
        local t = now(ctx)
        ctx:AddonMessage(
            DJ,
            ctx:StateText({
                station = t - 100,
                track = 1,
                startAt = t - 30,
                duration = 101,
                next = 2,
                nextStartAt = t + 72,
                nextDuration = 60,
            })
        )
        local view = ctx:Module("Station"):GetView()
        T.equal(view.status, "waiting")
        T.near(view.nextIn, 72, 0.01)
        ctx.wow:Advance(71.9)
        T.isNil(playing(ctx))
        ctx.wow:Advance(0.2)
        T.equal(playing(ctx), 2)
        T.falsy(ctx:Module("Station"):GetView().behind)
    end)

    T.it("treats a couple of seconds late as on time", function()
        local ctx = boot()
        ctx.ns.Settings:Set("joinPolicy", "wait")
        midSong(ctx, 2)
        T.equal(playing(ctx), 1)
        T.falsy(ctx:Module("Station"):GetView().behind)
    end)

    T.it("does not restart a song that is nearly over", function()
        local ctx = boot()
        ctx.ns.Settings:Set("joinPolicy", "restart")
        midSong(ctx, 90) -- 11 s left of 101
        T.isNil(playing(ctx))
        T.equal(status(ctx), "waiting")
    end)

    T.it("replaces a late-started copy when the next song starts for everyone", function()
        local ctx = boot()
        ctx.ns.Settings:Set("joinPolicy", "restart")
        local t = now(ctx)
        ctx:AddonMessage(
            DJ,
            ctx:StateText({
                station = t - 100,
                track = 1,
                startAt = t - 60,
                duration = 101,
                next = 5,
                nextStartAt = t + 42,
                nextDuration = 31,
            })
        )
        T.equal(playing(ctx), 1)
        ctx.wow:Advance(42.1)
        T.equal(playing(ctx), 5)
        T.same(ctx:Hearing(), { "005-five.ogg" })
    end)

    T.it("lets a late-started copy finish when the set simply runs out", function()
        local ctx = boot()
        ctx.ns.Settings:Set("joinPolicy", "restart")
        local t = now(ctx)
        ctx:AddonMessage(DJ, ctx:StateText({ station = t - 100, track = 2, startAt = t - 30, duration = 60 }))
        T.equal(playing(ctx), 2)
        ctx.wow:Advance(30) -- the song's turn is over; the DJ's copy says so
        ctx:AddonMessage(DJ, ctx:StateText({ station = t - 100, rev = 2 }))
        T.equal(playing(ctx), 2, "still hearing the end of it")
        ctx.wow:Advance(31)
        T.isNil(playing(ctx))
    end)

    T.it("but stops it when the DJ stops the music", function()
        local ctx = boot()
        ctx.ns.Settings:Set("joinPolicy", "restart")
        local t = now(ctx)
        ctx:AddonMessage(DJ, ctx:StateText({ station = t - 100, track = 1, startAt = t - 30, duration = 101 }))
        T.equal(playing(ctx), 1)
        ctx.wow:Advance(5)
        ctx:AddonMessage(DJ, ctx:StateText({ station = t - 100, rev = 2 }))
        T.isNil(playing(ctx))
    end)

    T.it("ignores a song whose turn is already over", function()
        local ctx = boot()
        local t = now(ctx)
        ctx:AddonMessage(DJ, ctx:StateText({ station = t - 500, track = 2, startAt = t - 200, duration = 60 }))
        T.isNil(playing(ctx))
        T.equal(status(ctx), "idle")
    end)
end)

T.describe("Station: the listener's own choices", function()
    T.it("plays nothing while tuned out, and shows what is on", function()
        local ctx = boot()
        ctx:Module("Station"):TuneOut()
        local t = now(ctx)
        ctx:AddonMessage(DJ, ctx:StateText({ station = t, track = 1, startAt = t + 3, duration = 101 }))
        ctx.wow:Advance(10)
        T.equal(#ctx.wow.played, 0)
        local view = ctx:Module("Station"):GetView()
        T.equal(view.status, "tunedout")
        T.equal(view.track.title, "Song One")
        T.near(view.elapsed, 7, 0.01)
    end)

    T.it("stops at once when tuning out and rejoins when tuning in", function()
        local ctx = boot()
        ctx.ns.Settings:Set("joinPolicy", "restart")
        local t = now(ctx)
        ctx:AddonMessage(DJ, ctx:StateText({ station = t, track = 1, startAt = t + 3, duration = 101 }))
        ctx.wow:Advance(30)
        ctx:Module("Station"):TuneOut()
        T.isNil(playing(ctx))
        ctx.wow:Advance(5)
        ctx:Module("Station"):TuneIn()
        T.equal(playing(ctx), 1)
        T.truthy(ctx:Module("Station"):GetView().behind)
    end)

    T.it("asks the guild what is on when tuning in to silence", function()
        local ctx = boot()
        ctx:Module("Station"):TuneOut()
        ctx.wow:Advance(60)
        ctx:ClearSent()
        ctx:Module("Station"):TuneIn()
        T.equal(#ctx:Sent("Q"), 1)
        ctx:Module("Station"):TuneOut()
        ctx:Module("Station"):TuneIn()
        T.equal(#ctx:Sent("Q"), 1, "but does not pester the guild")
    end)

    T.it("says so when this copy does not have the song", function()
        local ctx = boot()
        local t = now(ctx)
        ctx:AddonMessage(DJ, ctx:StateText({ station = t, track = 77, startAt = t + 3, duration = 200 }))
        ctx.wow:Advance(5)
        T.equal(#ctx.wow.played, 0)
        local view = ctx:Module("Station"):GetView()
        T.equal(view.status, "missing")
        T.isNil(view.track)
        T.equal(view.trackId, 77)
        T.equal(view.duration, 200, "the DJ's length still drives the progress bar")
        ctx:AssertNoErrors()
    end)

    T.it("picks up again with the next song it does have", function()
        local ctx = boot()
        local t = now(ctx)
        ctx:AddonMessage(
            DJ,
            ctx:StateText({
                station = t,
                track = 77,
                startAt = t + 3,
                duration = 20,
                next = 2,
                nextStartAt = t + 24,
                nextDuration = 60,
            })
        )
        ctx.wow:Advance(24.1)
        T.equal(playing(ctx), 2)
    end)

    T.it("says so when the client refuses to play", function()
        local ctx = boot()
        ctx.wow.playResult = false
        local t = now(ctx)
        ctx:AddonMessage(DJ, ctx:StateText({ station = t, track = 1, startAt = t + 3, duration = 101 }))
        ctx.wow:Advance(10)
        T.equal(status(ctx), "refused")
        T.equal(#ctx.wow.played, 1, "and does not hammer the client with retries")
    end)
end)

T.describe("Station: who may be followed", function()
    T.it("refuses an ordinary member while the decks are closed", function()
        local ctx = boot()
        local t = now(ctx)
        ctx:AddonMessage(MEMBER, ctx:StateText({ station = t, track = 1, startAt = t + 3, duration = 101 }))
        ctx.wow:Advance(10)
        T.isNil(ctx:Module("Station"):GetSession())
        T.equal(#ctx.wow.played, 0)
        T.equal(ctx:Module("Station").counters.refused, 1)
    end)

    T.it("ignores a member's own claim to be leadership when the roster says otherwise", function()
        local ctx = boot()
        local t = now(ctx)
        ctx:AddonMessage(MEMBER, ctx:StateText({ station = t, track = 1, startAt = t + 3, duration = 101, flags = 1 }))
        T.isNil(ctx:Module("Station"):GetSession())
    end)

    T.it("follows an ordinary member while the decks are open", function()
        local ctx = boot()
        openDecks(ctx, true)
        local t = now(ctx)
        ctx:AddonMessage(MEMBER, ctx:StateText({ station = t, track = 1, startAt = t + 3, duration = 101 }))
        ctx.wow:Advance(4)
        T.equal(playing(ctx), 1)
        T.equal(ctx:Module("Station"):GetSession().tier, 1)
    end)

    T.it("drops a member's set when the decks close", function()
        local ctx = boot()
        openDecks(ctx, true)
        local t = now(ctx)
        ctx:AddonMessage(MEMBER, ctx:StateText({ station = t, track = 1, startAt = t + 3, duration = 101 }))
        ctx.wow:Advance(10)
        openDecks(ctx, false)
        T.isNil(ctx:Module("Station"):GetSession())
        T.isNil(playing(ctx))
        -- And their next heartbeat does not bring it back.
        ctx:AddonMessage(MEMBER, ctx:StateText({ station = t, track = 1, startAt = t + 3, duration = 101 }))
        T.isNil(ctx:Module("Station"):GetSession())
    end)

    -- Protocol 2: several guild stations at once, and nobody takes another's
    -- air in the guild (it used to be: an officer took it from a member).
    T.it("keeps listening to a member's station when an officer starts one beside it", function()
        local ctx = boot()
        openDecks(ctx, true)
        local t = now(ctx)
        ctx:AddonMessage(MEMBER, ctx:StateText({ station = t, track = 1, startAt = t + 3, duration = 101 }))
        ctx.wow:Advance(10)
        ctx:AddonMessage(DJ, ctx:StateText({ station = t - 50, track = 2, startAt = now(ctx) + 3, duration = 60 }))
        ctx.wow:Advance(4)
        T.equal(ctx:Module("Station"):GetSession().djName, "Mo Member")
        T.equal(playing(ctx), 1)
        T.equal(#ctx:Module("Station"):GetStations(), 2, "both are on air")
        T.truthy(ctx:Said("Dee Jay started a station: Dee's Station"))
    end)

    T.it("does not let a member take the air from an officer", function()
        local ctx = boot()
        openDecks(ctx, true)
        local t = now(ctx)
        ctx:AddonMessage(DJ, ctx:StateText({ station = t, track = 1, startAt = t + 3, duration = 101 }))
        ctx.wow:Advance(10)
        ctx:AddonMessage(
            MEMBER,
            ctx:StateText({ station = now(ctx), track = 2, startAt = now(ctx) + 3, duration = 60 })
        )
        ctx.wow:Advance(5)
        T.equal(ctx:Module("Station"):GetSession().djName, "Dee Jay")
        T.equal(playing(ctx), 1)
    end)

    T.it("does not hop to a station that starts later while one plays", function()
        local ctx = boot()
        local t = now(ctx)
        ctx:AddonMessage(DJ, ctx:StateText({ station = t, track = 1, startAt = t + 3, duration = 101 }))
        ctx.wow:Advance(10)
        ctx:AddonMessage(RIVAL, ctx:StateText({ station = t + 10, track = 2, startAt = t + 13, duration = 60 }))
        ctx.wow:Advance(4)
        T.equal(ctx:Module("Station"):GetSession().djName, "Dee Jay")
        T.equal(playing(ctx), 1)
        ctx:AddonMessage(DJ, ctx:StateText({ station = t, track = 1, startAt = t + 3, duration = 101 }))
        T.equal(ctx:Module("Station"):GetSession().djName, "Dee Jay")
    end)

    T.it("settles two guild stations with one number the same way on every client", function()
        local first, second = boot(), boot()
        local t = now(first)
        local dee = first:StateText({ station = t, track = 1, startAt = t + 3, duration = 101 })
        local rita = first:StateText({ station = t, track = 2, startAt = t + 3, duration = 60 })
        first:AddonMessage(DJ, dee)
        first:AddonMessage(RIVAL, rita)
        second:AddonMessage(RIVAL, rita)
        second:AddonMessage(DJ, dee)
        -- The host whose name sorts first keeps the number; the other's
        -- copy starts again under a new one.
        for _, ctx in ipairs({ first, second }) do
            T.equal(ctx:Module("Station"):GetSession().djName, "Dee Jay")
            T.equal(#ctx:Module("Station"):GetStations(), 1)
        end
    end)

    T.it("keeps the stations of several members, and a newer one of the same member replaces the older", function()
        local ctx = boot()
        openDecks(ctx, true)
        local t = now(ctx)
        ctx:AddonMessage(MEMBER, ctx:StateText({ station = t, track = 1, startAt = t + 3, duration = 101 }))
        ctx:AddonMessage(OTHER, ctx:StateText({ station = t + 1, track = 2, startAt = t + 4, duration = 60 }))
        T.equal(ctx:Module("Station"):GetSession().djName, "Mo Member")
        T.equal(#ctx:Module("Station"):GetStations(), 2)
        -- Otto starts a new station: it replaces his old one.
        ctx:AddonMessage(OTHER, ctx:StateText({ station = t + 5, track = 2, startAt = t + 8, duration = 60 }))
        local stations = ctx:Module("Station"):GetStations()
        T.equal(#stations, 2)
        T.equal(stations[2].id, t + 5)
        -- And a stale heartbeat of his old one is ignored.
        ctx:AddonMessage(OTHER, ctx:StateText({ station = t + 1, track = 2, startAt = t + 4, duration = 60 }))
        T.equal(#ctx:Module("Station"):GetStations(), 2)
    end)

    T.it("follows a station owner whatever their rank", function()
        local ctx = boot({ owners = { "Mo-Member" } })
        local t = now(ctx)
        ctx:AddonMessage(MEMBER, ctx:StateText({ station = t, track = 1, startAt = t + 3, duration = 101 }))
        ctx.wow:Advance(4)
        T.equal(playing(ctx), 1)
        T.equal(ctx:Module("Station"):GetSession().tier, 2)
    end)
end)

T.describe("Station: senders whose rank is not known yet", function()
    local NEWCOMER = { name = "Nia", realm = "Newcomer" }

    T.it("waits for the roster, then follows an officer", function()
        local ctx = boot()
        local t = now(ctx)
        ctx:AddonMessage(NEWCOMER, ctx:StateText({ station = t, track = 1, startAt = t + 10, duration = 101 }))
        T.isNil(ctx:Module("Station"):GetSession())
        T.truthy(ctx.wow.rosterRequests > 0, "asks the game for a fresh roster")
        ctx.wow:AddGuildMember(NEWCOMER, 1)
        ctx.wow:Advance(1)
        -- The game answers; the roster is read at once because somebody waits.
        ctx.wow:Fire("GUILD_ROSTER_UPDATE", false)
        T.equal(ctx:Module("Station"):GetSession().djName, "Nia Newcomer")
        ctx.wow:Advance(9.1)
        T.equal(playing(ctx), 1)
    end)

    T.it("treats a sender the roster never lists as an ordinary member", function()
        local ctx = boot()
        local t = now(ctx)
        ctx:AddonMessage(
            NEWCOMER,
            ctx:StateText({ station = t, track = 1, startAt = t + 3, duration = 101, flags = 1 })
        )
        ctx.wow:Advance(10)
        T.isNil(ctx:Module("Station"):GetSession(), "closed decks: refused, whatever they claim")
        T.equal(ctx:Module("Station").counters.refused, 1)

        local open = boot()
        openDecks(open, true)
        open:AddonMessage(
            NEWCOMER,
            open:StateText({ station = t, track = 1, startAt = now(open) + 20, duration = 101 })
        )
        open.wow:Advance(10)
        T.equal(open:Module("Station"):GetSession().tier, 1)
    end)

    T.it("takes the sender's word only on a client that has no roster at all", function()
        local ctx = H.Boot({ rosterApi = false })
        T.equal(ctx:Module("Roster"):GetReadiness(), "unavailable")
        local t = now(ctx)
        ctx:AddonMessage(MEMBER, ctx:StateText({ station = t, track = 1, startAt = t + 3, duration = 101 }))
        T.isNil(ctx:Module("Station"):GetSession(), "no claim, closed decks: refused")
        ctx:AddonMessage(DJ, ctx:StateText({ station = t, track = 1, startAt = t + 3, duration = 101, flags = 1 }))
        T.equal(ctx:Module("Station"):GetSession().tier, 2)
        ctx:AssertNoErrors()
    end)

    T.it("holds a programme while the roster is still loading", function()
        local guild =
            { name = "Slow", members = {}, officerRanks = { [1] = true }, flags = "full", rosterHidden = true }
        local ctx = H.Boot({ guild = guild, settle = false })
        ctx.wow:AddGuildMember(DJ, 1)
        ctx.wow:Advance(2)
        local t = now(ctx)
        ctx:AddonMessage(DJ, ctx:StateText({ station = t, track = 1, startAt = t + 25, duration = 101 }))
        ctx.wow:Advance(8)
        T.isNil(ctx:Module("Station"):GetSession(), "still loading: neither followed nor refused")
        T.equal(#ctx:Module("Station"):GetStations(), 0)
        guild.rosterHidden = nil
        ctx.wow:Fire("GUILD_ROSTER_UPDATE", false)
        ctx.wow:Advance(1)
        T.equal(#ctx:Module("Station"):GetStations(), 1, "known as soon as the roster is in")
        -- Picked once the login greeting has been answered (18 s after login).
        ctx.wow:Advance(8)
        T.equal(ctx:Module("Station"):GetSession().djName, "Dee Jay")
        ctx.wow:Advance(8)
        T.equal(playing(ctx), 1)
    end)
end)

T.describe("Station: a DJ who goes silent", function()
    T.it("lets the announced songs play out, then goes off air", function()
        local ctx = boot()
        local t = now(ctx)
        ctx:AddonMessage(
            DJ,
            ctx:StateText({
                station = t,
                track = 2,
                startAt = t + 3,
                duration = 60,
                next = 5,
                nextStartAt = t + 64,
                nextDuration = 31,
            })
        )
        ctx.wow:Advance(70)
        T.equal(playing(ctx), 5, "the next song still started on time")
        T.falsy(ctx:Module("Station"):GetView().lost)
        ctx.wow:Advance(12) -- 82 s since the last word from the DJ
        T.truthy(ctx:Module("Station"):GetView().lost)
        T.equal(playing(ctx), 5, "the song is not cut off")
        ctx.wow:Advance(150)
        T.isNil(ctx:Module("Station"):GetSession())
        T.truthy(ctx:Said("Lost contact with Dee Jay"))
        T.equal(ctx:Module("Station"):GetView().lastEnded.reason, "lost")
        ctx:AssertNoErrors()
    end)

    T.it("stays live as long as heartbeats arrive", function()
        local ctx = boot()
        local t = now(ctx)
        local text = ctx:StateText({ station = t, track = 1, startAt = t + 3, duration = 101 })
        ctx:AddonMessage(DJ, text)
        for _ = 1, 5 do
            ctx.wow:Advance(30)
            ctx:AddonMessage(DJ, text)
        end
        T.falsy(ctx:Module("Station"):GetView().lost)
    end)

    T.it("picks the set up again when the DJ is heard once more", function()
        local ctx = boot()
        local t = now(ctx)
        ctx:AddonMessage(DJ, ctx:StateText({ station = t, track = 1, startAt = t + 3, duration = 101 }))
        ctx.wow:Advance(80)
        T.truthy(ctx:Module("Station"):GetView().lost)
        local t2 = now(ctx)
        ctx:AddonMessage(DJ, ctx:StateText({ station = t, rev = 2, track = 2, startAt = t2 + 3, duration = 60 }))
        T.falsy(ctx:Module("Station"):GetView().lost)
        ctx.wow:Advance(4)
        T.equal(playing(ctx), 2)
    end)

    T.it("frees the air for another DJ", function()
        local ctx = boot()
        openDecks(ctx, true)
        local t = now(ctx)
        ctx:AddonMessage(DJ, ctx:StateText({ station = t, track = 1, startAt = t + 3, duration = 101 }))
        ctx.wow:Advance(80)
        T.isNil(ctx:Module("Station"):GetOtherSession(), "nobody is live")
        ctx:AddonMessage(
            MEMBER,
            ctx:StateText({ station = now(ctx), track = 2, startAt = now(ctx) + 3, duration = 60 })
        )
        T.equal(ctx:Module("Station"):GetSession().djName, "Mo Member")
    end)
end)

T.describe("Station: loading screens and restrictions", function()
    T.it("rejoins the song after a loading screen cut it off", function()
        local ctx = boot()
        ctx.ns.Settings:Set("joinPolicy", "restart")
        local t = now(ctx)
        ctx:AddonMessage(DJ, ctx:StateText({ station = t, track = 1, startAt = t + 3, duration = 101 }))
        ctx.wow:Advance(30)
        ctx.wow:CutSounds()
        ctx.wow:Fire("LOADING_SCREEN_DISABLED")
        ctx.wow:Advance(1.5)
        T.equal(#ctx.wow.played, 2, "started again from the top")
        T.equal(playing(ctx), 1)
        T.truthy(ctx:Module("Station"):GetView().behind)
    end)

    T.it("waits instead, when that is the player's choice", function()
        local ctx = boot()
        ctx.ns.Settings:Set("joinPolicy", "wait")
        local t = now(ctx)
        ctx:AddonMessage(DJ, ctx:StateText({ station = t, track = 1, startAt = t + 3, duration = 101 }))
        ctx.wow:Advance(30)
        ctx.wow:CutSounds()
        ctx.wow:Fire("LOADING_SCREEN_DISABLED")
        ctx.wow:Advance(1.5)
        T.equal(#ctx.wow.played, 1)
        T.equal(status(ctx), "waiting")
    end)

    T.it("leaves a song alone that survived the loading screen", function()
        local ctx = boot()
        local t = now(ctx)
        ctx:AddonMessage(DJ, ctx:StateText({ station = t, track = 1, startAt = t + 3, duration = 101 }))
        ctx.wow:Advance(30)
        ctx.wow:Fire("LOADING_SCREEN_DISABLED")
        ctx.wow:Advance(1.5)
        T.equal(#ctx.wow.played, 1)
        T.equal(playing(ctx), 1)
    end)

    T.it("never restarts a song on a client that cannot say whether it still plays", function()
        local ctx = boot({ isPlayingMode = "never" })
        local t = now(ctx)
        ctx:AddonMessage(DJ, ctx:StateText({ station = t, track = 1, startAt = t + 3, duration = 101 }))
        ctx.wow:Advance(30)
        ctx.wow:Fire("LOADING_SCREEN_DISABLED")
        ctx.wow:Advance(1.5)
        T.equal(#ctx.wow.played, 1)
    end)

    T.it("asks what is on after leaving a restricted area", function()
        local ctx = boot()
        ctx.wow.chatLockdown = true
        ctx.wow:Fire("ADDON_RESTRICTION_STATE_CHANGED", 5, 1)
        ctx.wow:Advance(120)
        ctx:ClearSent()
        ctx.wow.chatLockdown = false
        ctx.wow:Fire("ADDON_RESTRICTION_STATE_CHANGED", 5, 0)
        ctx.wow:Advance(2)
        T.equal(#ctx:Sent("Q"), 1)
        ctx:AssertNoErrors()
    end)

    T.it("drops the station when the player leaves the guild", function()
        local ctx = boot()
        local t = now(ctx)
        ctx:AddonMessage(DJ, ctx:StateText({ station = t, track = 1, startAt = t + 3, duration = 101 }))
        ctx.wow:Advance(10)
        ctx.wow.guild = nil
        ctx.wow:Fire("PLAYER_GUILD_UPDATE", "player")
        T.isNil(ctx:Module("Station"):GetSession())
        T.isNil(playing(ctx))
        ctx:AssertNoErrors()
    end)
end)

T.describe("Station: precise timing", function()
    T.it("starts within a frame of the announced second once the clock is calibrated", function()
        local ctx = boot({ time = 1796000000.37 })
        ctx.wow:RunFrames(3, 0.02)
        local t = now(ctx)
        ctx:AddonMessage(DJ, ctx:StateText({ station = t, track = 1, startAt = t + 3, duration = 101 }))
        ctx.wow:RunFrames(4, 0.02)
        T.equal(#ctx.wow.played, 1)
        local late = ctx.wow.played[1].time - (t + 3)
        T.truthy(late >= 0 and late <= 0.045, "started " .. tostring(late) .. " s after the announced second")
    end)

    T.it("two listeners with different clocks-within-the-second start together", function()
        local first = boot({ time = 1796000000.10 })
        local second = boot({ time = 1796000000.10, uptime = 5432.71 })
        first.wow:RunFrames(3, 0.02)
        second.wow:RunFrames(3, 0.025)
        local t = now(first)
        local text = first:StateText({ station = t, track = 2, startAt = t + 4, duration = 60 })
        first:AddonMessage(DJ, text)
        second:AddonMessage(DJ, text)
        first.wow:RunFrames(5, 0.02)
        second.wow:RunFrames(5, 0.025)
        local gap = math.abs(first.wow.played[1].time - second.wow.played[1].time)
        T.truthy(gap <= 0.06, "started " .. tostring(gap) .. " s apart")
    end)

    T.it("never starts a song twice when a timer fires a hair early", function()
        local ctx = boot({ time = 1796000000.5 })
        ctx.wow:RunFrames(3, 0.02)
        local t = now(ctx)
        ctx:AddonMessage(
            DJ,
            ctx:StateText({
                station = t,
                track = 5,
                startAt = t + 3,
                duration = 31,
                next = 2,
                nextStartAt = t + 35,
                nextDuration = 60,
            })
        )
        -- Coarser frames from here on: the clock estimate drifts while timers wait.
        ctx.wow:RunFrames(40, 0.07)
        T.equal(#ctx.wow.played, 2)
        T.equal(playing(ctx), 2)
        ctx:AssertNoErrors()
    end)
end)
