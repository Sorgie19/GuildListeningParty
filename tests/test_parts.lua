-- Jumping into a song at the spot it has reached.
--
-- The client can only play a file from its beginning, so every song is also
-- stored in pieces that start every ten seconds. A listener who arrives
-- partway waits for the next piece and plays piece after piece from there.

local T = require("framework")
local H = require("helpers")

local DJ = { name = "Dee", realm = "Jay" } -- an officer

local function boot(options)
    local ctx = H.Boot(options)
    ctx.wow:AddGuildMember(DJ, 1)
    ctx:Module("Roster"):ScanRoster()
    return ctx
end

local function now(ctx)
    return math.floor(ctx.wow.time)
end

local function playing(ctx)
    local current = ctx:Module("Player"):GetCurrent()
    return current and current.trackId or nil
end

--- File names of everything the client was asked to play, in order.
local function played(ctx)
    local names = {}
    for index, record in ipairs(ctx.wow.played) do
        names[index] = (record.path:match("([^\\]+)$"))
    end
    return names
end

--- Announces song `track` as having started `into` seconds ago.
local function midSong(ctx, track, duration, into, extra)
    local t = now(ctx)
    local values = { session = t - into - 10, track = track, startAt = t - into, duration = duration }
    for key, value in pairs(extra or {}) do
        values[key] = value
    end
    ctx:AddonMessage(DJ, ctx:StateText(values))
    return t - into
end

-- Library used here: song 1 = 100.4 s with 9 join points, song 2 = 60 s
-- with 5, song 5 = 30.2 s with 2. Join points are ten seconds apart.

T.describe("Join pieces: the library", function()
    T.it("knows where each piece of a song is", function()
        local ctx = H.Boot({ login = false })
        local Library = ctx:Module("Library")
        T.equal(Library:GetPartLength(), 10)
        T.equal(Library:Get(1).parts, 9)
        T.equal(
            Library:PartPath(Library:Get(1), 4),
            "Interface\\AddOns\\GuildListeningParty\\Music\\parts\\001-0004.ogg"
        )
        T.equal(
            Library:PartPath({ id = 1234, parts = 400 }, 357),
            "Interface\\AddOns\\GuildListeningParty\\Music\\parts\\1234-0357.ogg"
        )
    end)

    T.it("finds the next join point from any spot in a song", function()
        local ctx = H.Boot({ login = false })
        local Library = ctx:Module("Library")
        local song = Library:Get(1)
        T.equal(Library:NextJoinPoint(song, 0.5), 1)
        T.equal(Library:NextJoinPoint(song, 10), 1, "exactly on a join point")
        T.equal(Library:NextJoinPoint(song, 10.01), 2)
        T.equal(Library:NextJoinPoint(song, 33), 4)
        T.equal(Library:NextJoinPoint(song, 90), 9)
        T.isNil(Library:NextJoinPoint(song, 90.5), "none left: the song is about to end")
        T.isNil(Library:NextJoinPoint(song, 500))
    end)

    T.it("treats a song list without pieces as one that cannot be jumped into", function()
        local ctx = H.Boot({
            login = false,
            library = { tracks = { { id = 1, file = "a.ogg", title = "Old", duration = 100, parts = 9 } } },
        })
        local Library = ctx:Module("Library")
        T.equal(Library:GetPartLength(), 0)
        T.equal(Library:Get(1).parts, 0)
        T.isNil(Library:NextJoinPoint(Library:Get(1), 33))
    end)

    T.it("does not believe a join point past the end of a song", function()
        local ctx = H.Boot({
            login = false,
            library = {
                partLength = 10,
                tracks = {
                    { id = 1, file = "a.ogg", title = "Lies", duration = 25, parts = 50 },
                    { id = 2, file = "b.ogg", title = "Junk", duration = 25, parts = -3 },
                    { id = 3, file = "c.ogg", title = "Text", duration = 25, parts = "many" },
                },
            },
        })
        local Library = ctx:Module("Library")
        T.equal(Library:Get(1).parts, 2)
        T.equal(Library:Get(2).parts, 0)
        T.equal(Library:Get(3).parts, 0)
        ctx:AssertNoErrors()
    end)
end)

T.describe("Join pieces: jumping in", function()
    T.it("is what a late listener does by default", function()
        local ctx = boot()
        T.equal(ctx.ns.Settings:Get("joinPolicy"), "jump")
        midSong(ctx, 1, 101, 33)
        T.isNil(playing(ctx), "nothing yet: the next piece starts at 0:40")
        local view = ctx:Module("Station"):GetView()
        T.equal(view.status, "joining")
        T.near(view.joinIn, 7, 0.01)
        ctx.wow:Advance(6.9)
        T.isNil(playing(ctx))
        ctx.wow:Advance(0.2)
        T.equal(playing(ctx), 1)
        T.same(played(ctx), { "001-0004.ogg" })
        ctx:AssertNoErrors()
    end)

    T.it("puts the listener at the spot the song has reached, not behind", function()
        local ctx = boot()
        local startedAt = midSong(ctx, 1, 101, 33)
        ctx.wow:Advance(12)
        local view = ctx:Module("Station"):GetView()
        T.equal(view.status, "playing")
        T.falsy(view.behind)
        T.near(view.elapsed, ctx.wow.time - startedAt, 0.01, "the clock shows the song's own time")
        T.equal(view.track.title, "Song One")
    end)

    T.it("plays piece after piece, each on its tenth second, to the end of the song", function()
        local ctx = boot()
        local startedAt = midSong(ctx, 1, 101, 33)
        ctx.wow:Advance(70) -- past the end of the song
        T.same(
            played(ctx),
            { "001-0004.ogg", "001-0005.ogg", "001-0006.ogg", "001-0007.ogg", "001-0008.ogg", "001-0009.ogg" }
        )
        for index, record in ipairs(ctx.wow.played) do
            T.near(record.time, startedAt + (index + 3) * 10, 0.001, "piece " .. (index + 3))
            T.falsy(record.stopped, "a piece ends by itself; it is never cut off by the next one")
        end
        T.isNil(playing(ctx), "and the song is over when its length has passed")
        ctx:AssertNoErrors()
    end)

    T.it("jumps in at once when the listener arrives exactly on a join point", function()
        local ctx = boot()
        midSong(ctx, 1, 101, 50)
        ctx.wow:Advance(0.05)
        T.same(played(ctx), { "001-0005.ogg" })
    end)

    T.it("still takes a join point it is a blink late for, but not one it clearly missed", function()
        local blink = boot({ time = 1796000000.1 })
        -- The clock is calibrated, so the client knows it is 50.1 s in.
        blink.wow:RunFrames(3, 0.02)
        local t = now(blink) - 50
        blink:AddonMessage(DJ, blink:StateText({ session = t - 10, track = 1, startAt = t, duration = 101 }))
        blink.wow:RunFrames(0.1, 0.02)
        T.same(played(blink), { "001-0005.ogg" }, "a tenth of a second late: taken")

        local missed = boot({ time = 1796000000.4 })
        missed.wow:RunFrames(3, 0.02)
        t = now(missed) - 50
        missed:AddonMessage(DJ, missed:StateText({ session = t - 10, track = 1, startAt = t, duration = 101 }))
        missed.wow:RunFrames(0.1, 0.02)
        T.equal(#missed.wow.played, 0, "four tenths late: the next one, ten seconds on")
        missed.wow:RunFrames(10, 0.02)
        T.same(played(missed), { "001-0006.ogg" })
    end)

    T.it("jumps in at the next join point when only whole seconds are known", function()
        local ctx = boot({ time = 1796000000.95 })
        local t = now(ctx)
        -- The song began 49 s before this whole second; the client's clock
        -- still only knows whole seconds, so it sees itself 49 s in.
        ctx:AddonMessage(DJ, ctx:StateText({ session = t - 100, track = 1, startAt = t - 49, duration = 101 }))
        ctx.wow:Advance(1.1)
        T.same(played(ctx), { "001-0005.ogg" })
    end)

    T.it("waits for the next song when the current one has no join point left", function()
        local ctx = boot()
        local t = now(ctx)
        ctx:AddonMessage(
            DJ,
            ctx:StateText({
                session = t - 200,
                track = 1,
                startAt = t - 95,
                duration = 101,
                next = 2,
                nextStartAt = t + 7,
                nextDuration = 60,
            })
        )
        local view = ctx:Module("Station"):GetView()
        T.equal(view.status, "waiting")
        T.near(view.nextIn, 7, 0.01)
        ctx.wow:Advance(7.1)
        T.same(played(ctx), { "002-two.ogg" }, "the next song starts whole, on time")
    end)

    T.it("waits when this copy has no pieces for the song", function()
        local ctx = boot({
            library = { tracks = { { id = 1, file = "001-one.ogg", title = "Song One", duration = 100.4 } } },
        })
        midSong(ctx, 1, 101, 33)
        ctx.wow:Advance(30)
        T.equal(#ctx.wow.played, 0)
        T.equal(ctx:Module("Station"):GetView().status, "waiting")
    end)

    T.it("says so when this copy does not have the song at all", function()
        local ctx = boot()
        midSong(ctx, 77, 200, 33)
        ctx.wow:Advance(15)
        T.equal(#ctx.wow.played, 0)
        T.equal(ctx:Module("Station"):GetView().status, "missing")
    end)

    T.it("says so when the client refuses the piece", function()
        local ctx = boot()
        ctx.wow.playResult = false
        midSong(ctx, 1, 101, 33)
        ctx.wow:Advance(8)
        T.equal(ctx:Module("Station"):GetView().status, "refused")
    end)
end)

T.describe("Join pieces: leaving the song again", function()
    T.it("hands over to the next song, which starts whole and on time for everyone", function()
        local ctx = boot()
        local t = now(ctx)
        ctx:AddonMessage(
            DJ,
            ctx:StateText({
                session = t - 200,
                track = 2,
                startAt = t - 33,
                duration = 60,
                next = 5,
                nextStartAt = t + 28,
                nextDuration = 31,
            })
        )
        ctx.wow:Advance(28.1)
        T.same(played(ctx), { "002-0004.ogg", "002-0005.ogg", "005-five.ogg" })
        T.equal(playing(ctx), 5)
        T.near(ctx.wow.played[3].time, t + 28, 0.001)
        ctx.wow:Advance(40)
        T.equal(#ctx.wow.played, 3, "no stray piece of the old song afterwards")
    end)

    T.it("stops every piece when the DJ stops the music", function()
        local ctx = boot()
        local t = now(ctx)
        midSong(ctx, 1, 101, 33)
        ctx.wow:Advance(17.05) -- piece 4 is fading out under piece 5
        T.equal(#ctx.wow:Sounding(), 2)
        ctx:AddonMessage(DJ, ctx:StateText({ session = t - 43, rev = 2 }))
        T.equal(#ctx.wow:Sounding(), 0, "both the piece and the one fading under it")
        ctx.wow:Advance(60)
        T.equal(#ctx.wow.played, 2, "and no more pieces follow")
    end)

    T.it("stops when the listener tunes out, and jumps in again on tuning in", function()
        local ctx = boot()
        midSong(ctx, 1, 101, 33)
        ctx.wow:Advance(10)
        ctx:Module("Station"):TuneOut()
        T.equal(#ctx.wow:Sounding(), 0)
        ctx.wow:Advance(13)
        T.equal(#ctx.wow.played, 1)
        ctx:Module("Station"):TuneIn() -- 56 s in: the next piece starts at 1:00
        T.equal(ctx:Module("Station"):GetView().status, "joining")
        ctx.wow:Advance(4.1)
        T.same(played(ctx), { "001-0004.ogg", "001-0006.ogg" })
    end)

    T.it("drops the plan to jump in when the DJ changes course first", function()
        local ctx = boot()
        local t = now(ctx)
        midSong(ctx, 1, 101, 33)
        ctx.wow:Advance(3)
        ctx:AddonMessage(DJ, ctx:StateText({ session = t - 43, rev = 2, track = 2, startAt = t + 6, duration = 60 }))
        ctx.wow:Advance(20)
        T.same(played(ctx), { "002-two.ogg" }, "the new song, whole; never a piece of the old one")
    end)

    T.it("jumps back in after a loading screen cut the song off", function()
        local ctx = boot()
        local t = now(ctx)
        ctx:AddonMessage(DJ, ctx:StateText({ session = t, track = 1, startAt = t + 3, duration = 101 }))
        ctx.wow:Advance(30) -- 27 s into the song, playing the whole file
        ctx.wow:CutSounds()
        ctx.wow:Fire("LOADING_SCREEN_DISABLED")
        ctx.wow:Advance(1.5)
        T.equal(ctx:Module("Station"):GetView().status, "joining")
        ctx.wow:Advance(2)
        T.same(played(ctx), { "001-one.ogg", "001-0003.ogg" })
        T.falsy(ctx:Module("Station"):GetView().behind)
        ctx:AssertNoErrors()
    end)

    T.it("goes back to the whole file with the very next song", function()
        local ctx = boot()
        local t = now(ctx)
        midSong(ctx, 5, 31, 12, { next = 2, nextStartAt = t + 20, nextDuration = 60 })
        ctx.wow:Advance(25)
        T.same(played(ctx), { "005-0002.ogg", "002-two.ogg" })
        T.isNil(ctx:Module("Player"):GetCurrent().part, "playing a whole file again")
    end)
end)

T.describe("Join pieces: timing", function()
    T.it("times every piece from the song's start, so delays do not add up", function()
        local ctx = boot({ time = 1796000000.4 })
        ctx.wow:RunFrames(3, 0.02)
        midSong(ctx, 1, 101, 33)
        -- A slow client: a frame every 70 ms, so each piece starts a little
        -- late. The last piece must be no later than the first.
        ctx.wow:RunFrames(60, 0.07)
        T.equal(#ctx.wow.played, 6)
        local first = ctx.wow.played[1].time
        for index, record in ipairs(ctx.wow.played) do
            local late = record.time - (first + (index - 1) * 10)
            T.truthy(late > -0.075 and late < 0.075, "piece " .. index .. " is off by " .. late .. " s")
        end
    end)

    T.it("keeps a late joiner in step with a listener who was there from the start", function()
        local net = H.Network({
            { name = "Olive", realm = "Officer", rankIndex = 1 },
            { name = "Mo", realm = "Member", rankIndex = 3 },
        })
        net.Olive:Module("Booth"):Request()
        net:Advance(4.5)
        net.Olive:Module("Booth"):Play(1)
        net:Advance(30)
        local late = net:Join({ name = "Lena", realm = "Late", rankIndex = 3 })
        net:Advance(25)
        local Player = late:Module("Player")
        T.truthy(Player:GetCurrent() and Player:GetCurrent().part, "Lena is playing in pieces")
        T.near(Player:GetElapsed(), net.Mo:Module("Player"):GetElapsed(), 0.01, "at the same spot as Mo")
        T.isNil(net.Mo:Module("Player"):GetCurrent().part, "who still plays the whole file")
        -- The next song starts for both at the same moment.
        net:Advance(60)
        T.equal(playing(late), 2)
        T.near(late.wow.played[#late.wow.played].time, net.Mo.wow.played[#net.Mo.wow.played].time, 0.001)
        net:AssertNoErrors()
    end)
end)

T.describe("Join pieces: the window", function()
    T.it("counts down to the jump", function()
        local ctx = boot()
        ctx.ns.UI:ShowPage("station")
        midSong(ctx, 1, 101, 33)
        ctx.wow:Advance(1)
        local page = ctx.ns.UI.window.pages.station
        T.equal(page.now.hint:GetText(), "Jumping in at the current spot in 6 s")
        T.equal(page.now.title:GetText(), "Song One")
        ctx.wow:Advance(7)
        T.equal(page.now.hint:GetText(), "")
        T.equal(page.now.time:GetText(), "0:41 / 1:40")
        ctx:AssertNoErrors()
    end)

    T.it("offers all three ways of joining mid-song", function()
        local ctx = boot()
        ctx.ns.UI:ShowPage("settings")
        local Settings = ctx.ns.Settings
        local seen = { [Settings:Get("joinPolicy")] = true }
        for _, control in ipairs(ctx.ns.UI.window.pages.settings.controls) do
            if control.label and control.label:GetText() == "When I join mid-song:" then
                T.equal(control.button.label:GetText(), "Jump in where it is")
                control.button:Click()
                seen[Settings:Get("joinPolicy")] = true
                control.button:Click()
                seen[Settings:Get("joinPolicy")] = true
            end
        end
        T.same(seen, { jump = true, restart = true, wait = true })
    end)
end)
