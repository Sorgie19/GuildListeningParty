-- Crossfade (docs/STATIONS.md phase D): with the DJ's setting above 0, a
-- SoundCloud track that follows another starts that many seconds before the
-- other ends; the two overlap on the programme, and the listeners' companion
-- apps fade one into the other. Built-in songs keep the pause between songs.

local T = require("framework")
local H = require("helpers")
local App = require("mocks.app")

local BASE = 1000000000000
local DJ = { name = "Dee", realm = "Jay" }

local function now(ctx)
    return math.floor(ctx.wow.time)
end

--- An officer on air with a crossfade setting and two saved SoundCloud tracks:
--- A (213 s) and B (100 s), and a short one, C (8 s).
local function dj(crossfade)
    local ctx = H.Boot({ player = { name = "Olive", realm = "Officer", rankIndex = 1 } })
    ctx.ns.Settings:Set("crossfade", crossfade)
    local Library = ctx:Module("Library")
    local tracks = {
        a = assert(Library:AddRemote(111, "A", "", 213)),
        b = assert(Library:AddRemote(222, "B", "", 100)),
        c = assert(Library:AddRemote(333, "C", "", 8)),
    }
    ctx:Module("Booth"):Request()
    ctx.wow:Advance(5)
    return ctx, tracks
end

local function booth(ctx)
    return ctx:Module("Booth")
end

T.describe("Crossfade: the DJ's programme", function()
    T.it("starts a SoundCloud track that follows another one the crossfade before its end", function()
        local ctx, tracks = dj(6)
        booth(ctx):Play(tracks.a.id)
        booth(ctx):Enqueue(tracks.b.id)
        local state = booth(ctx):Snapshot()
        T.equal(state.next, tracks.b.id)
        T.equal(state.nextStartAt, state.startAt + 213 - 6, "six seconds of overlap")
        T.equal(state.crossfade, 6)
        T.truthy(ctx:Module("Comm").Decode(ctx:Module("Comm").Encode("S", state)), "listeners take it")
        ctx:AssertNoErrors()
    end)

    T.it("keeps the pause between songs when one of the two is a built-in song, or with no crossfade", function()
        local ctx, tracks = dj(6)
        booth(ctx):Play(tracks.a.id)
        booth(ctx):Enqueue(1)
        local state = booth(ctx):Snapshot()
        T.equal(state.nextStartAt, state.startAt + 213 + 1, "SoundCloud into a built-in song: the pause")
        booth(ctx):ClearQueue()
        booth(ctx):Play(1)
        booth(ctx):Enqueue(tracks.b.id)
        state = booth(ctx):Snapshot()
        T.equal(state.nextStartAt, state.startAt + 101 + 1, "a built-in song into SoundCloud: the pause")
        local off, offTracks = dj(0)
        booth(off):Play(offTracks.a.id)
        booth(off):Enqueue(offTracks.b.id)
        state = booth(off):Snapshot()
        T.equal(state.nextStartAt, state.startAt + 213 + 1)
        T.equal(state.crossfade, 0)
    end)

    T.it("never fades longer than half of either song, nor of the part of one begun partway", function()
        local ctx, tracks = dj(12)
        booth(ctx):Play(tracks.a.id)
        booth(ctx):Enqueue(tracks.c.id) -- 8 s: four at most
        local state = booth(ctx):Snapshot()
        T.equal(state.nextStartAt, state.startAt + 213 - 4)
        booth(ctx):ClearQueue()
        T.truthy(booth(ctx):Play(tracks.a.id, 200)) -- 13 s of it are heard: six at most
        booth(ctx):Enqueue(tracks.b.id)
        state = booth(ctx):Snapshot()
        T.equal(state.offset, 200)
        T.equal(state.nextStartAt, state.startAt + 213 - 6)
        ctx:AssertNoErrors()
    end)

    T.it("keeps both songs on the programme through the overlap, then moves on", function()
        local ctx, tracks = dj(6)
        booth(ctx):Play(tracks.c.id) -- 8 s, so the test is short; 4 s of overlap
        booth(ctx):Enqueue(tracks.b.id)
        local first = ctx:LastSent("S")
        local fadeAt = first.nextStartAt
        ctx.wow:Advance(fadeAt - now(ctx) + 1)
        local view = booth(ctx):GetView()
        T.equal(view.trackId, tracks.c.id, "the song fading out is still the current one")
        T.equal(view.next.id, tracks.b.id)
        ctx.wow:Advance(first.startAt + 8 - now(ctx) + 0.5) -- C is over
        local state = ctx:LastSent("S")
        T.equal(state.track, tracks.b.id)
        T.equal(state.startAt, fadeAt, "the same song, begun when it faded in")
        T.equal(booth(ctx):GetView().trackId, tracks.b.id)
        ctx:AssertNoErrors()
    end)

    T.it("skips, and jumps within, the song fading in during the overlap", function()
        local ctx, tracks = dj(6)
        booth(ctx):Play(tracks.c.id)
        booth(ctx):Enqueue(tracks.b.id)
        booth(ctx):Enqueue(tracks.a.id)
        local first = booth(ctx):Snapshot()
        ctx.wow:Advance(first.nextStartAt - now(ctx) + 1)
        T.truthy(booth(ctx):Skip())
        T.equal(booth(ctx):Snapshot().track, tracks.a.id, "B, fading in, was the one skipped")

        local other, more = dj(6)
        booth(other):Play(more.c.id)
        booth(other):Enqueue(more.b.id)
        local fading = booth(other):Snapshot()
        other.wow:Advance(fading.nextStartAt - now(other) + 1)
        T.truthy(booth(other):Seek(50))
        local state = booth(other):Snapshot()
        T.same({ state.track, state.offset }, { more.b.id, 50 }, "the jump is within B")
        ctx:AssertNoErrors()
        other:AssertNoErrors()
    end)

    T.it(
        "does not announce less overlap than the programme has when the setting is lowered at the last moment",
        function()
            local ctx, tracks = dj(6)
            booth(ctx):Play(tracks.c.id)
            booth(ctx):Enqueue(tracks.b.id)
            local first = ctx:LastSent("S")
            ctx.wow:Advance(first.nextStartAt - now(ctx) - 2) -- the next song is locked in
            ctx.ns.Settings:Set("crossfade", 0)
            ctx:ClearSent()
            booth(ctx):Reassert() -- somebody asks what is on
            local text = assert(ctx:Sent("S")[1], "the programme went out").text
            local state = assert(ctx:Module("Comm").Decode(text), "listeners still take it")
            T.truthy(state.crossfade >= 4)
            ctx:AssertNoErrors()
        end
    )

    T.it("is set in Settings and with /glp crossfade", function()
        local ctx = dj(0)
        ctx:Slash("crossfade 8")
        T.equal(ctx.ns.Settings:Get("crossfade"), 8)
        T.truthy(ctx:Said("Crossfade between SoundCloud tracks: 8 s"))
        ctx:Slash("crossfade 13")
        T.truthy(ctx:Said("Give a whole number from 0 to 12."))
        T.equal(ctx.ns.Settings:Get("crossfade"), 8)
        ctx.ns.UI:ShowPage("settings")
        ctx.wow:Advance(0.2)
        local found = false
        for _, control in ipairs(ctx.ns.UI.window.pages.settings.controls) do
            if control.label and control.label:GetText() == "Crossfade SoundCloud tracks:" then
                found = true
                control:Choose(4)
            end
        end
        T.truthy(found, "a choice under When you DJ")
        T.equal(ctx.ns.Settings:Get("crossfade"), 4)
        ctx:AssertNoErrors()
    end)
end)

T.describe("Crossfade: the listener", function()
    --- A listener with the companion app, and a DJ's programme in which
    --- SoundCloud track 111 (110 s, 100 s in) fades into 222 over 6 s.
    local function listener()
        local ctx = H.Boot({ helpers = true })
        ctx.wow:AddGuildMember(DJ, 1)
        ctx:Module("Roster"):ScanRoster()
        local app = App.new(ctx.wow)
        app:Start()
        ctx.wow:Advance(5)
        local t = now(ctx)
        ctx:AddonMessage(
            DJ,
            ctx:StateText({
                station = t - 200,
                track = BASE + 111,
                startAt = t - 100,
                duration = 110,
                next = BASE + 222,
                nextStartAt = t + 4,
                nextDuration = 200,
                crossfade = 6,
            })
        )
        return ctx, app, t
    end

    T.it("takes an overlap up to the crossfade, and refuses more", function()
        local Comm = H.Boot({ login = false }):Module("Comm")
        local base = "2;S;1796000000;1;1000000000111;1796000100;110;1000000000222;"
        T.truthy(Comm.Decode(base .. "1796000204;200;0;0.4.0;0;;6"), "six seconds of overlap, crossfade 6")
        T.equal(select(2, Comm.Decode(base .. "1796000203;200;0;0.4.0;0;;6")), "bad_value", "seven")
        T.equal(select(2, Comm.Decode(base .. "1796000204;200;0;0.4.0;0;;0")), "bad_value", "no crossfade")
        T.equal(select(2, Comm.Decode(base .. "1796000100;200;0;0.4.0;0;;12")), "bad_value", "before the first began")
    end)

    T.it("hands both songs to the companion app through the overlap, the one fading out as the current one", function()
        local ctx, app, t = listener()
        ctx.wow:Advance(1)
        local state = App.ReadState(assert(app:Last(0x03)))
        T.same({ state.current.track, state.next.track }, { 111, 222 }, "before the overlap")
        ctx.wow:Advance(t + 6 - ctx.wow.time) -- two seconds into the overlap
        local active, upcoming = ctx:Module("Station"):GetRemoteProgramme()
        T.same({ active.track, upcoming.track }, { BASE + 111, BASE + 222 })
        state = App.ReadState(assert(app:Last(0x03)))
        T.same({ state.current.track, state.next.track }, { 111, 222 }, "during the overlap")
        T.equal(state.next.startAtMs, (t + 4) * 1000)
        T.equal(ctx:Module("Station"):GetView().trackId, BASE + 222, "the window shows the song fading in")
        ctx.wow:Advance(5) -- 111 is over
        active, upcoming = ctx:Module("Station"):GetRemoteProgramme()
        T.equal(active.track, BASE + 222)
        T.isNil(upcoming)
        ctx:AssertNoErrors()
    end)
end)
