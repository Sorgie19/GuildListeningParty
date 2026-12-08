-- The companion app as the addon sees it (Modules/Companion.lua): what the
-- addon tells it, what it asks it, and what it makes of the answers. The app
-- is played by tests/mocks/app.lua.

local T = require("framework")
local H = require("helpers")
local App = require("mocks.app")

local BASE = 1000000000000

--- A client with the helper addons, an app that has said hello, and a saved
--- SoundCloud track to play.
local function setup(options)
    options = options or {}
    options.helpers = true
    if options.player == nil then
        options.player = { name = "Dj", realm = "Tester", rankIndex = 0 }
    end
    local ctx = H.Boot(options)
    local app = App.new(ctx.wow)
    if options.app ~= false then
        app:Start()
        ctx.wow:Advance(5)
    end
    return ctx, app, ctx:Module("Companion")
end

local function goOnAir(ctx)
    T.equal(ctx:Module("Booth"):Request(), "checking")
    ctx.wow:Advance(5)
    T.truthy(ctx:Module("Booth"):IsOnAir())
end

local function resolved(req, status, track, duration, title, artist)
    return string.char(0x83, req, status)
        .. App.Pack(track, 6)
        .. App.Pack(duration, 3)
        .. string.char(#title)
        .. title
        .. string.char(#artist)
        .. artist
end

T.describe("Companion: hello and readiness", function()
    T.it("is ready once the app has said hello, and tells the app the time", function()
        local ctx, app, Companion = setup()
        T.truthy(Companion:IsReady())
        local view = Companion:GetView()
        T.same({ view.status, view.appVersion, view.signedIn }, { "ready", "0.3.0", false })
        local pings = app:Received(0x02)
        T.truthy(#pings >= 3, "three time stamps right after the hello, got " .. #pings)
        -- The stamp is the realm time in milliseconds when it was written.
        local stamp = App.Unpack(pings[#pings], 3, 6)
        T.near(stamp / 1000, ctx.wow.time, 5)
        -- No frame has been drawn yet, so the clock knows whole seconds only,
        -- and says so; after a few frames it knows better.
        T.equal(pings[#pings]:byte(2), 0)
        ctx.wow:RunFrames(2)
        -- The stamp is the realm time when the frame carrying it is written,
        -- which is when the app sees it; not when it was queued.
        local seenAt
        app.onMessage = function(message)
            if message:byte(1) == 0x02 then
                seenAt = ctx.wow.time
            end
        end
        ctx:Module("Companion"):Ping()
        ctx.wow:Advance(3)
        local last = app:Last(0x02)
        T.equal(last:byte(2), 1, "calibrated")
        T.near(App.Unpack(last, 3, 6) / 1000, assert(seenAt), 0.05)
        ctx:AssertNoErrors()
    end)

    T.it("keeps telling the time: every 30 s when idle", function()
        local ctx, app = setup()
        local before = #app:Received(0x02)
        ctx.wow:Advance(120)
        T.near(#app:Received(0x02) - before, 4, 1)
    end)

    T.it("is not ready with an app that speaks another version", function()
        local ctx, app, Companion = setup({ app = false })
        app.hello = string.char(0x81, 2, 9, 9, 9, 0)
        app:Start()
        ctx.wow:Advance(5)
        T.falsy(Companion:IsReady())
        T.equal(Companion:GetView().status, "update")
        T.equal(#app:Received(0x03), 0, "and is told nothing to play")
    end)

    T.it("notices when the app goes away, and when it comes back", function()
        local ctx, app, Companion = setup()
        local changes = 0
        ctx.ns.Events:Subscribe("COMPANION_CHANGED", function(readyChanged)
            if readyChanged then
                changes = changes + 1
            end
        end)
        app:Stop()
        ctx.wow:Advance(100)
        T.falsy(Companion:IsReady())
        T.equal(Companion:GetView().status, "searching")
        T.equal(changes, 1)
        app:Restart()
        ctx.wow:Advance(10)
        T.truthy(Companion:IsReady())
        T.equal(changes, 2)
        ctx:AssertNoErrors()
    end)

    T.it("reads the account the app is signed in to", function()
        local ctx, app, Companion = setup()
        app:Send(string.char(0x85, 1, 6) .. "Sorgie")
        ctx.wow:Advance(3)
        local view = Companion:GetView()
        T.same({ view.signedIn, view.username }, { true, "Sorgie" })
        app:Send(string.char(0x85, 0, 0))
        ctx.wow:Advance(3)
        T.falsy(Companion:GetView().signedIn)
    end)

    T.it("strips the UI escape character from a name the app sends", function()
        local ctx, app, Companion = setup()
        local name = "|cffff0000Red|r;x"
        app:Send(string.char(0x85, 1, #name) .. name)
        ctx.wow:Advance(3)
        T.equal(Companion:GetView().username, "cffff0000Redrx")
    end)

    T.it("ignores messages it does not know, and ones that are cut short", function()
        local ctx, app, Companion = setup()
        for _, message in ipairs({ "\255what", "\129", "\130\2", "\131", "\131\1", "\133", "\134", "\134\1" }) do
            app:Send(message)
        end
        ctx.wow:Advance(10)
        T.truthy(Companion:IsReady())
        ctx:AssertNoErrors()
    end)
end)

T.describe("Companion: what the app is told to play", function()
    T.it("says silence while nothing is on", function()
        local _, app = setup()
        local state = App.ReadState(assert(app:Last(0x03)))
        T.same({ state.current, state.next, state.volume, state.muted }, { nil, nil, 70, false })
    end)

    T.it("lets the music play on through a reload until the station has heard from the DJ", function()
        local ctx = H.Boot({ helpers = true, settle = false })
        local app = App.new(ctx.wow)
        app:Start()
        while #ctx:Sent("Q") == 0 do -- the login greeting (8 s after login)
            ctx.wow:Advance(0.5)
        end
        T.equal(#app:Received(0x03), 0, "no silence while the station may still be finding the set")
        -- The DJ answers the greeting: the station is picked 3 s after the
        -- greeting, and the song said at once.
        local dj = { name = "Boss", realm = "Tester" }
        ctx.wow:AddGuildMember(dj, 0)
        ctx.wow:Fire("GUILD_ROSTER_UPDATE", false)
        local now = math.floor(ctx.wow.time)
        ctx:AddonMessage(dj, ctx:StateText({ track = BASE + 293, startAt = now - 60, duration = 213 }))
        ctx.wow:Advance(1)
        T.truthy(ctx:Module("Companion"):IsReady())
        T.equal(#app:Received(0x03), 0, "still no silence while the station is picked")
        ctx.wow:Advance(2.5)
        T.equal(App.ReadState(assert(app:Last(0x03))).current.track, 293)

        -- Nobody on air at all: silence, once the grace is over.
        local quiet = H.Boot({ helpers = true, settle = false })
        local quietApp = App.new(quiet.wow)
        quietApp:Start()
        quiet.wow:Advance(10)
        T.equal(#quietApp:Received(0x03), 0)
        quiet.wow:Advance(10)
        local state = App.ReadState(assert(quietApp:Last(0x03)))
        T.same({ state.current, state.next }, { nil, nil })
    end)

    T.it("announces a SoundCloud track ahead of its start, then as the one that is on", function()
        local ctx, app = setup()
        local Library, Booth = ctx:Module("Library"), ctx:Module("Booth")
        local track = assert(Library:AddRemote(293, "Flickermood", "Forss", 213))
        goOnAir(ctx)
        T.truthy(Booth:Play(track.id))
        ctx.wow:Advance(1)
        local snapshot = Booth:Snapshot()
        local state = App.ReadState(app:Last(0x03))
        T.isNil(state.current)
        T.same(state.next, { track = 293, startAtMs = snapshot.startAt * 1000, durationS = 213, offsetS = 0 })
        ctx.wow:Advance(4)
        state = App.ReadState(app:Last(0x03))
        T.same(state.current, { track = 293, startAtMs = snapshot.startAt * 1000, durationS = 213, offsetS = 0 })
        T.isNil(state.next)
        -- The game itself plays nothing for it.
        T.same(ctx:Hearing(), {})
        local view = ctx:Module("Station"):GetView()
        T.same({ view.status, view.remote, view.track.title }, { "playing", true, "Flickermood" })
        ctx:AssertNoErrors()
    end)

    T.it("tells the app where a song begun partway begins", function()
        local ctx, app = setup()
        local track = assert(ctx:Module("Library"):AddRemote(2012345678, "Two hour mix", "Sorgie", 7200))
        goOnAir(ctx)
        T.truthy(ctx:Module("Booth"):Play(track.id, 1800))
        ctx.wow:Advance(1)
        local snapshot = ctx:Module("Booth"):Snapshot()
        local state = App.ReadState(app:Last(0x03))
        T.same(state.next, {
            track = 2012345678,
            startAtMs = snapshot.startAt * 1000,
            durationS = 7200,
            offsetS = 1800,
        })
        T.equal(snapshot.offset, 1800)
        ctx.wow:Advance(5)
        T.same(App.ReadState(app:Last(0x03)).current.offsetS, 1800)
        T.near(ctx:Module("Station"):GetView().elapsed, 1802, 3)
    end)

    T.it("jumps to any second of a SoundCloud track, not only every tenth", function()
        local ctx, app = setup()
        local track = assert(ctx:Module("Library"):AddRemote(293, "Flickermood", "Forss", 213))
        goOnAir(ctx)
        ctx:Module("Booth"):Play(track.id)
        ctx.wow:Advance(10)
        T.truthy(ctx:Module("Booth"):Seek(97))
        ctx.wow:Advance(5)
        T.equal(App.ReadState(app:Last(0x03)).current.offsetS, 97)
        T.truthy(ctx:Module("Booth"):GetView().canSeek)
    end)

    T.it("announces the song that follows, and silence when the set stops", function()
        local ctx, app = setup()
        local Library, Booth = ctx:Module("Library"), ctx:Module("Booth")
        local first = assert(Library:AddRemote(111, "First", "A", 60))
        local second = assert(Library:AddRemote(222, "Second", "B", 60))
        goOnAir(ctx)
        Booth:Play(first.id)
        Booth:Enqueue(second.id)
        ctx.wow:Advance(10)
        local state = App.ReadState(app:Last(0x03))
        T.equal(state.current.track, 111)
        T.equal(state.next.track, 222)
        T.equal(state.next.startAtMs, state.current.startAtMs + 61000, "after the song and the pause between songs")
        ctx.wow:Advance(60)
        T.equal(App.ReadState(app:Last(0x03)).current.track, 222)
        Booth:Stop()
        ctx.wow:Advance(2)
        state = App.ReadState(app:Last(0x03))
        T.same({ state.current, state.next }, { nil, nil })
        ctx:AssertNoErrors()
    end)

    T.it("says silence when the player tunes out, and the song again when they tune back in", function()
        local ctx, app = setup()
        local track = assert(ctx:Module("Library"):AddRemote(293, "Flickermood", "Forss", 213))
        goOnAir(ctx)
        ctx:Module("Booth"):Play(track.id)
        ctx.wow:Advance(10)
        ctx:Module("Station"):TuneOut()
        ctx.wow:Advance(2)
        T.isNil(App.ReadState(app:Last(0x03)).current)
        ctx:Module("Station"):TuneIn()
        ctx.wow:Advance(2)
        T.equal(App.ReadState(app:Last(0x03)).current.track, 293)
    end)

    T.it("passes on the volume and mute, without touching the song", function()
        local ctx, app = setup()
        local track = assert(ctx:Module("Library"):AddRemote(293, "Flickermood", "Forss", 213))
        goOnAir(ctx)
        ctx:Module("Booth"):Play(track.id)
        ctx.wow:Advance(10)
        local before = App.ReadState(app:Last(0x03))
        ctx.ns.Settings:Set("volume", 35)
        ctx.ns.Settings:Set("muted", true)
        ctx.wow:Advance(2)
        local after = App.ReadState(app:Last(0x03))
        T.same({ after.volume, after.muted }, { 35, true })
        T.same(after.current, before.current)
        T.falsy(ctx.ns.Settings:Set("volume", 101))
        T.falsy(ctx.ns.Settings:Set("volume", 1.5))
    end)

    T.it("sends the same thing only once", function()
        local ctx, app = setup()
        local track = assert(ctx:Module("Library"):AddRemote(293, "Flickermood", "Forss", 213))
        goOnAir(ctx)
        ctx:Module("Booth"):Play(track.id)
        ctx.wow:Advance(10)
        local count = #app:Received(0x03)
        for _ = 1, 20 do
            ctx.ns.Events:Publish("STATION_CHANGED")
        end
        ctx.wow:Advance(60)
        T.equal(#app:Received(0x03), count)
    end)

    T.it("tells a restarted app everything again", function()
        local ctx, app = setup()
        local track = assert(ctx:Module("Library"):AddRemote(293, "Flickermood", "Forss", 213))
        goOnAir(ctx)
        ctx:Module("Booth"):Play(track.id)
        ctx.wow:Advance(10)
        app.received = {}
        app:Restart()
        ctx.wow:Advance(5)
        T.equal(app.received[1]:byte(1), 0x01)
        T.equal(App.ReadState(assert(app:Last(0x03))).current.track, 293)
    end)

    T.it("tells the time every 10 s while a SoundCloud track is on", function()
        local ctx, app = setup()
        local track = assert(ctx:Module("Library"):AddRemote(293, "Flickermood", "Forss", 213))
        goOnAir(ctx)
        ctx:Module("Booth"):Play(track.id)
        ctx.wow:Advance(10)
        local before = #app:Received(0x02)
        ctx.wow:Advance(100)
        T.near(#app:Received(0x02) - before, 10, 1)
    end)

    T.it("tells the app nothing about a shipped song", function()
        local ctx, app = setup()
        goOnAir(ctx)
        ctx:Module("Booth"):Play(1)
        ctx.wow:Advance(10)
        local state = App.ReadState(app:Last(0x03))
        T.same({ state.current, state.next }, { nil, nil })
        T.same(ctx:Hearing(), { "001-one.ogg" })
    end)

    T.it("keeps the game's own music out of the way of a SoundCloud track", function()
        local ctx = setup()
        local track = assert(ctx:Module("Library"):AddRemote(293, "Flickermood", "Forss", 30))
        ctx.ns.Settings:Set("autoplay", "off") -- nothing follows it
        goOnAir(ctx)
        ctx:Module("Booth"):Play(track.id)
        ctx.wow:Advance(10)
        T.equal(ctx.wow.cvars.Sound_EnableMusic, "0")
        ctx.wow:Advance(60)
        T.equal(ctx.wow.cvars.Sound_EnableMusic, "1")
    end)
end)

T.describe("Companion: no app, or a track that will not play", function()
    T.it("says the app is missing instead of pretending to play", function()
        local ctx, app = setup({ app = false })
        local track = assert(ctx:Module("Library"):AddRemote(293, "Flickermood", "Forss", 213))
        goOnAir(ctx)
        T.truthy(ctx:Module("Booth"):Play(track.id))
        ctx.wow:Advance(10)
        local view = ctx:Module("Station"):GetView()
        T.same({ view.status, view.note }, { "refused", "nocompanion" })
        T.equal(ctx.wow.cvars.Sound_EnableMusic, "1", "the game's music stays on when nothing sounds")
        -- The app starts mid-song: the song is on from then.
        app:Start()
        ctx.wow:Advance(5)
        view = ctx:Module("Station"):GetView()
        T.same({ view.status, view.note }, { "playing", nil })
        T.equal(App.ReadState(app:Last(0x03)).current.track, 293)
        T.equal(ctx.wow.cvars.Sound_EnableMusic, "0")
        ctx:AssertNoErrors()
    end)

    T.it("shows a track SoundCloud will not let play here", function()
        local ctx, app = setup()
        local track = assert(ctx:Module("Library"):AddRemote(293, "Flickermood", "Forss", 213))
        goOnAir(ctx)
        ctx:Module("Booth"):Play(track.id)
        ctx.wow:Advance(10)
        app:Send(string.char(0x82, 4) .. App.Pack(293, 6) .. string.char(2, 0))
        ctx.wow:Advance(3)
        local view = ctx:Module("Station"):GetView()
        T.same({ view.status, view.note }, { "refused", "unavailable" })
        T.equal(ctx:Module("Companion"):GetView().player.reason, 2)
        -- It says so about that track only.
        app:Send(string.char(0x82, 2) .. App.Pack(293, 6) .. string.char(0, 0))
        ctx.wow:Advance(3)
        T.equal(ctx:Module("Station"):GetView().status, "playing")
    end)
end)

T.describe("Companion: pasted links", function()
    local LINK = "https://soundcloud.com/forss/flickermood"

    T.it("asks the app what a link is and gets the track", function()
        local ctx, app, Companion = setup()
        local answer
        T.truthy(Companion:Resolve("  " .. LINK .. "  ", function(ok, result)
            answer = { ok, result }
        end))
        ctx.wow:Advance(2)
        local request = assert(app:Last(0x04))
        T.equal(request:sub(3), LINK)
        app:Send(resolved(request:byte(2), 0, 293, 213, "Flickermood", "Forss"))
        ctx.wow:Advance(5)
        T.truthy(answer and answer[1])
        T.same(answer[2], { kind = "track", scId = 293, duration = 213, title = "Flickermood", artist = "Forss" })
        ctx:AssertNoErrors()
    end)

    T.it("collects the tracks of a playlist, however many messages they come in", function()
        local ctx, app, Companion = setup()
        local answer
        Companion:Resolve(LINK .. "/sets/night", function(ok, result)
            answer = { ok, result }
        end)
        ctx.wow:Advance(2)
        local req = app:Last(0x04):byte(2)
        app:Send(resolved(req, 1, 0, 0, "Late night", ""))
        app:Send(string.char(0x86, req, 3) .. "T\t111\t60\t0\tOne\tA\nT\t222\t61\t1\tTwo\tB\n")
        app:Send(string.char(0x86, req, 0) .. "T\t333\t62\t2\tThree\t\nbroken line\nT\tx\t1\t0\tBad\t\n")
        ctx.wow:Advance(15)
        T.truthy(answer and answer[1])
        T.equal(answer[2].kind, "playlist")
        T.equal(answer[2].title, "Late night")
        T.same(answer[2].tracks, {
            { kind = "track", scId = 111, duration = 60, access = "playable", title = "One", artist = "A" },
            { kind = "track", scId = 222, duration = 61, access = "preview", title = "Two", artist = "B" },
            { kind = "track", scId = 333, duration = 62, access = "blocked", title = "Three", artist = "" },
        })
    end)

    T.it("takes a long list delivered the bulk way", function()
        local ctx, app, Companion = setup()
        local answer
        Companion:RequestList("likes", nil, function(ok, result)
            answer = { ok, result }
        end)
        ctx.wow:Advance(2)
        local request = assert(app:Last(0x12))
        T.same({ request:byte(3), App.Unpack(request, 4, 6) }, { 2, 0 })
        local lines = {}
        for index = 1, 300 do
            lines[index] = string.format("T\t%d\t%d\t0\tSong number %d\tSomebody", 1000 + index, 100 + index, index)
        end
        app:Bulk(string.char(0x86, request:byte(2), 0) .. table.concat(lines, "\n") .. "\n")
        ctx.wow:Advance(5)
        T.truthy(answer and answer[1])
        T.equal(#answer[2].items, 300)
        T.same(answer[2].items[300], {
            kind = "track",
            scId = 1300,
            duration = 400,
            access = "playable",
            title = "Song number 300",
            artist = "Somebody",
        })
        ctx:AssertNoErrors()
    end)

    T.it("asks for a playlist by its number, and reads playlists", function()
        local ctx, app, Companion = setup()
        local answer
        Companion:RequestList("playlists", nil, function(ok, result)
            answer = { ok, result }
        end)
        ctx.wow:Advance(2)
        local req = app:Last(0x12):byte(2)
        app:Send(string.char(0x86, req, 0) .. "P\t1212781357\t12\tLate night\n")
        ctx.wow:Advance(10)
        T.same(answer[2].items, { { kind = "playlist", scId = 1212781357, count = 12, title = "Late night" } })
        Companion:RequestList("playlist", 1212781357, function() end)
        ctx.wow:Advance(2)
        local request = app:Last(0x12)
        T.same({ request:byte(3), App.Unpack(request, 4, 6) }, { 4, 1212781357 })
    end)

    T.it("passes on why the app could not help", function()
        local reasons = { [2] = "notfound", [3] = "notlink", [4] = "failed", [5] = "unsupported", [9] = "failed" }
        for status, expected in pairs(reasons) do
            local ctx, app, Companion = setup()
            local answer
            Companion:Resolve(LINK, function(ok, why)
                answer = { ok, why }
            end)
            ctx.wow:Advance(2)
            app:Send(string.char(0x83, app:Last(0x04):byte(2), status))
            ctx.wow:Advance(5)
            T.same(answer, { false, expected }, "status " .. status)
        end
        local ctx, app, Companion = setup()
        local answer
        Companion:RequestList("likes", nil, function(ok, why)
            answer = { ok, why }
        end)
        ctx.wow:Advance(2)
        app:Send(string.char(0x86, app:Last(0x12):byte(2), 1))
        ctx.wow:Advance(5)
        T.same(answer, { false, "signedout" })
    end)

    T.it("refuses what is not a SoundCloud link without asking the app", function()
        local ctx, app, Companion = setup()
        local function try(text)
            local answer
            Companion:Resolve(text, function(ok, why)
                answer = { ok, why }
            end)
            return answer
        end
        T.same(try(""), { false, "notlink" })
        T.same(try(nil), { false, "notlink" })
        T.same(try("https://example.com/track"), { false, "notlink" })
        T.same(try("https://soundcloud.com/a\nb"), { false, "notlink" })
        T.same(try("https://soundcloud.com/" .. string.rep("a", 300)), { false, "toolong" })
        ctx.wow:Advance(3)
        T.equal(#app:Received(0x04), 0)
    end)

    T.it("says so when the app is not there, and when it never answers", function()
        local ctx, _, Companion = setup({ app = false })
        local answer
        Companion:Resolve(LINK, function(ok, why)
            answer = { ok, why }
        end)
        T.same(answer, { false, "nocompanion" })

        local ctx2, app2, Companion2 = setup()
        local late
        Companion2:Resolve(LINK, function(ok, why)
            late = { ok, why }
        end)
        ctx2.wow:Advance(10)
        T.isNil(late)
        ctx2.wow:Advance(10)
        T.same(late, { false, "timeout" })
        -- An answer after that goes nowhere, and breaks nothing.
        app2:Send(resolved(app2:Last(0x04):byte(2), 0, 293, 213, "Late", "Answer"))
        ctx2.wow:Advance(5)
        T.same(late, { false, "timeout" })
        ctx2:AssertNoErrors()
        ctx:AssertNoErrors()
    end)

    T.it("refuses an answer that makes no sense", function()
        local ctx, app, Companion = setup()
        local answers = {}
        local function ask()
            Companion:Resolve(LINK, function(ok, why)
                answers[#answers + 1] = { ok, why }
            end)
            ctx.wow:Advance(2)
            return app:Last(0x04):byte(2)
        end
        app:Send(resolved(ask(), 0, 0, 213, "No number", ""))
        ctx.wow:Advance(5)
        app:Send(resolved(ask(), 0, 293, 0, "No length", ""))
        ctx.wow:Advance(5)
        app:Send(resolved(ask(), 0, 293, 99999, "Too long", ""))
        ctx.wow:Advance(5)
        app:Send(string.char(0x83, ask(), 0, 1, 2))
        ctx.wow:Advance(5)
        T.same(answers, {
            { false, "unsupported" },
            { false, "unsupported" },
            { false, "unsupported" },
            { false, "failed" },
        })
        ctx:AssertNoErrors()
    end)

    T.it("asks the app to sign in, sign out, search and open a track's page", function()
        local ctx, app, Companion = setup()
        T.truthy(Companion:SignIn())
        ctx.wow:Advance(2)
        T.equal(app:Last(0x10), "\16")
        T.truthy(Companion:SignOut())
        ctx.wow:Advance(2)
        T.equal(app:Last(0x11), "\17")
        Companion:Search("  deep house ", function() end)
        ctx.wow:Advance(2)
        T.equal(app:Last(0x13):sub(3), "deep house")
        T.truthy(Companion:Open(BASE + 293))
        ctx.wow:Advance(2)
        T.equal(App.Unpack(app:Last(0x05), 2, 6), 293)
        T.falsy(Companion:Open(3), "a shipped song has no page")
    end)
end)

T.describe("Companion: what the app's version means", function()
    local function boot(major, minor, patch)
        local ctx = H.Boot({ helpers = true })
        local app = App.new(ctx.wow, { hello = string.char(0x81, 1, major, minor, patch, 2) })
        app:Start()
        ctx.wow:Advance(5)
        T.truthy(ctx:Module("Companion"):IsReady())
        return ctx
    end

    T.it("says nothing when the app matches the addon", function()
        local ctx = boot(0, 3, 0)
        T.falsy(ctx:Said("cannot update itself"))
        T.falsy(ctx:Said("still running"))
        ctx:AssertNoErrors()
    end)

    T.it("points to the new app when the old one cannot update itself", function()
        local ctx = boot(0, 2, 0)
        T.truthy(ctx:Said("Your companion app (0.2.0) is an old one that cannot update itself"))
        T.truthy(ctx:Said("type /glp app"))
        ctx:AssertNoErrors()
    end)

    T.it("says a newer addon is installed when the app is ahead, once", function()
        local ctx = boot(9, 9, 9)
        local text = "Guild Listening Party 9.9.9 is installed, but the game is still running " .. ctx.ns.VERSION
        T.truthy(ctx:Said(text))
        ctx.wow:Advance(120)
        local count = 0
        for _, line in ipairs(ctx.wow.chat) do
            if line:find("is installed, but the game is still running", 1, true) then
                count = count + 1
            end
        end
        T.equal(count, 1, "only once")
        ctx:AssertNoErrors()
    end)
end)
