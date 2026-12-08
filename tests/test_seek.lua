-- Beginning a song partway, and jumping about in it.
--
-- The client can only play a file from its beginning, but every song is
-- also stored in ten-second pieces (see test_parts.lua). So a DJ can begin a
-- song at any ten-second mark: the programme then carries an "offset", its
-- "startAt" is when the song's first second would have been, and everybody
-- plays the piece at the offset when the song begins.

local T = require("framework")
local H = require("helpers")

local DJ = { name = "Dee", realm = "Jay" } -- an officer
local RIVAL = { name = "Rita", realm = "Rival" } -- another officer

-- Library used here: song 1 = 100.4 s (a 101 s turn) with 9 join points,
-- song 2 = 60 s with 5, song 5 = 30.2 s (31 s) with 2. Ten seconds apart.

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

--- A listener in a guild whose officer Dee is the DJ.
local function listener(options)
    local ctx = H.Boot(options)
    ctx.wow:AddGuildMember(DJ, 1)
    ctx:Module("Roster"):ScanRoster()
    return ctx
end

--- An officer who is on air, with a clock that knows the fraction of a
--- second (so times can be checked exactly).
local function onAir(options)
    options = options or {}
    options.player = options.player or { name = "Olive", realm = "Officer", rankIndex = 1 }
    local ctx = H.Boot(options)
    ctx.wow:AddGuildMember(RIVAL, 1)
    ctx:Module("Roster"):ScanRoster()
    T.equal(ctx:Module("Booth"):Request(), "checking")
    ctx.wow:RunFrames(5, 0.02)
    T.truthy(ctx:Module("Booth"):IsOnAir(), "should be on air after the air check")
    T.truthy(ctx:Module("Clock"):IsCalibrated())
    return ctx
end

T.describe("Seek: reading a time", function()
    T.it("understands seconds, minutes:seconds and hours:minutes:seconds", function()
        local Util = H.Boot({ login = false }).ns.Util
        T.equal(Util.ParseDuration("0"), 0)
        T.equal(Util.ParseDuration("187"), 187)
        T.equal(Util.ParseDuration("3:07"), 187)
        T.equal(Util.ParseDuration(" 30:00 "), 1800)
        T.equal(Util.ParseDuration("75:30"), 4530, "minutes may run past an hour")
        T.equal(Util.ParseDuration("1:02:05"), 3725)
        for _, bad in ipairs({
            "",
            "soon",
            "3:7",
            "3:70",
            "1:75:00",
            "-5",
            "1.5",
            "3:07:",
            ":30",
            "1:2:3:4",
            "9999999999",
        }) do
            T.isNil(Util.ParseDuration(bad), bad)
        end
        T.isNil(Util.ParseDuration(nil))
        T.isNil(Util.ParseDuration(90))
    end)
end)

T.describe("Seek: the message", function()
    local function state(ctx, overrides)
        local values = { station = 1796000000, track = 1, startAt = 1795999990, duration = 101 }
        for key, value in pairs(overrides or {}) do
            values[key] = value
        end
        return ctx:Module("Comm").Encode("S", {
            station = values.station,
            rev = 1,
            track = values.track,
            startAt = values.startAt,
            duration = values.duration,
            next = 0,
            nextStartAt = 0,
            nextDuration = 0,
            flags = 0,
            version = "0.1.0",
            offset = values.offset,
        })
    end

    T.it("carries where the song begins, after the version", function()
        local ctx = H.Boot({ login = false })
        local Comm = ctx:Module("Comm")
        local text = state(ctx, { offset = 40 })
        T.equal(text, "2;S;1796000000;1;1;1795999990;101;0;0;0;0;0.1.0;40;;0;0;0")
        T.equal(Comm.Decode(text).offset, 40)
        T.equal(Comm.Decode(state(ctx)).offset, 0, "left out by the caller: from the start")
    end)

    T.it("reads a programme from a copy that does not send the field", function()
        local Comm = H.Boot({ login = false }):Module("Comm")
        local message = assert(Comm.Decode("2;S;1796000000;1;1;1795999990;101;0;0;0;0;0.1.0"))
        T.equal(message.offset, 0)
        T.equal(message.track, 1)
    end)

    T.it("refuses a beginning that is not inside the song", function()
        local ctx = H.Boot({ login = false })
        local Comm = ctx:Module("Comm")
        T.truthy(Comm.Decode("2;S;1796000000;1;1;1795999990;101;0;0;0;0;0.1.0;100"))
        for _, text in ipairs({
            "2;S;1796000000;1;1;1795999990;101;0;0;0;0;0.1.0;101", -- at its very end
            "2;S;1796000000;1;1;1795999990;101;0;0;0;0;0.1.0;5000",
            "2;S;1796000000;1;1;1795999990;101;0;0;0;0;0.1.0;-10",
            "2;S;1796000000;1;1;1795999990;101;0;0;0;0;0.1.0;4.5",
            "2;S;1796000000;1;1;1795999990;101;0;0;0;0;0.1.0;soon",
            "2;S;1796000000;1;1;1795999990;101;0;0;0;0;0.1.0;",
            "2;S;1796000000;1;0;0;0;0;0;0;0;0.1.0;10", -- no song at all
        }) do
            local message, reason = Comm.Decode(text)
            T.isNil(message, text)
            T.equal(reason, "bad_value", text)
        end
    end)
end)

T.describe("Seek: the library", function()
    T.it("finds the spot nearest to where the DJ pointed", function()
        local Library = H.Boot({ login = false }):Module("Library")
        local song = Library:Get(1) -- join points at 10, 20 ... 90
        T.equal(Library:SeekPoint(song, 0), 0)
        T.equal(Library:SeekPoint(song, 4.9), 0, "the start counts as a spot")
        T.equal(Library:SeekPoint(song, 5), 10)
        T.equal(Library:SeekPoint(song, 43), 40)
        T.equal(Library:SeekPoint(song, 46), 50)
        T.equal(Library:SeekPoint(song, 99), 90, "never past the last join point")
        T.equal(Library:SeekPoint(song, 5000), 90)
        T.equal(Library:SeekPoint(song, -3), 0)
    end)

    T.it("knows the piece that starts at a spot, if one does", function()
        local Library = H.Boot({ login = false }):Module("Library")
        local song = Library:Get(1)
        T.equal(Library:PartAt(song, 40), 4)
        T.equal(Library:PartAt(song, 90), 9)
        T.isNil(Library:PartAt(song, 0), "the start is the whole file, not a piece")
        T.isNil(Library:PartAt(song, 45))
        T.isNil(Library:PartAt(song, 100), "past the last piece")
    end)

    T.it("has no spots in a song without pieces", function()
        local ctx = H.Boot({
            login = false,
            library = { tracks = { { id = 1, file = "001-one.ogg", title = "Song One", duration = 100.4 } } },
        })
        local Library = ctx:Module("Library")
        T.isNil(Library:SeekPoint(Library:Get(1), 40))
        T.isNil(Library:SeekPoint(Library:Get(1), 0))
        T.isNil(Library:PartAt(Library:Get(1), 40))
    end)
end)

T.describe("Seek: the DJ begins a song partway", function()
    T.it("announces where it begins, and when its first second would have been", function()
        local ctx = onAir()
        local t = ctx.wow.time
        T.truthy(ctx:Module("Booth"):Play(1, 43))
        local state = ctx:LastSent("S")
        T.equal(state.track, 1)
        T.equal(state.offset, 40, "the nearest ten seconds")
        local beginAt = state.startAt + state.offset
        T.truthy(beginAt - t >= 3 and beginAt - t <= 4.01, "it begins after the usual wait: " .. (beginAt - t))
        T.equal(state.duration, 101, "the song is as long as ever")
        T.equal(state.next, 2)
        T.equal(state.nextStartAt, beginAt + 61 + 1, "and ends when its remaining 61 s are over")
        ctx:AssertNoErrors()
    end)

    T.it("plays the piece at that spot, then piece after piece", function()
        local ctx = onAir()
        ctx:Module("Booth"):Play(1, 40)
        local state = ctx:LastSent("S")
        local beginAt = state.startAt + 40
        ctx.wow:Advance(beginAt - ctx.wow.time - 0.1)
        T.isNil(playing(ctx), "the DJ waits like everybody else")
        ctx.wow:Advance(0.2)
        T.same(played(ctx), { "001-0004.ogg" })
        T.near(ctx.wow.played[1].time, beginAt, 0.05)
        local view = ctx:Module("Station"):GetView()
        T.equal(view.status, "playing")
        T.falsy(view.behind)
        T.near(view.elapsed, 40.1, 0.05, "the clock shows the song's own time")
        ctx.wow:Advance(25)
        T.same(played(ctx), { "001-0004.ogg", "001-0005.ogg", "001-0006.ogg" })
        T.near(ctx.wow.played[3].time, beginAt + 20, 0.05)
        ctx:AssertNoErrors()
    end)

    T.it("moves on to the next song on time, which plays whole from its start", function()
        local ctx = onAir()
        ctx:Module("Booth"):Play(1, 70)
        local state = ctx:LastSent("S")
        ctx.wow:Advance(state.nextStartAt - ctx.wow.time + 0.2)
        T.equal(playing(ctx), 2)
        local after = ctx:LastSent("S")
        T.equal(after.track, 2)
        T.equal(after.startAt, state.nextStartAt)
        T.equal(after.offset, 0)
        T.same(played(ctx), { "001-0007.ogg", "001-0008.ogg", "001-0009.ogg", "002-two.ogg" })
        T.isNil(ctx:Module("Player"):GetCurrent().part)
        ctx:AssertNoErrors()
    end)

    T.it("plays the whole file when the spot is the start", function()
        local ctx = onAir()
        T.truthy(ctx:Module("Booth"):Play(1, 3))
        local state = ctx:LastSent("S")
        T.equal(state.offset, 0)
        ctx.wow:Advance(5)
        T.same(played(ctx), { "001-one.ogg" })
    end)

    T.it("goes no further than the song's last join point", function()
        local ctx = onAir()
        T.truthy(ctx:Module("Booth"):Play(1, 5000))
        T.equal(ctx:LastSent("S").offset, 90)
    end)

    T.it("refuses for a song that has no pieces, and says why", function()
        local ctx = onAir({
            library = {
                tracks = {
                    { id = 1, file = "001-one.ogg", title = "Song One", duration = 100.4 },
                    { id = 2, file = "002-two.ogg", title = "Song Two", duration = 60 },
                },
            },
        })
        ctx:ClearSent()
        local ok, why = ctx:Module("Booth"):Play(1, 40)
        T.falsy(ok)
        T.equal(why, "noseek")
        T.equal(#ctx:Sent("S"), 0)
        T.truthy(ctx:Module("Booth"):Play(1), "from its start it plays as always")
        ctx:Slash("seek 0:40")
        T.truthy(ctx:Said("can only be played from its start"))
        ctx:AssertNoErrors()
    end)
end)

T.describe("Seek: the DJ jumps about in the song that is on", function()
    T.it("needs to be on air, with a song on", function()
        local ctx = onAir()
        local ok, why = ctx:Module("Booth"):Seek(40)
        T.falsy(ok)
        T.equal(why, "nosong")
        ctx:Module("Booth"):GoOffAir()
        ok, why = ctx:Module("Booth"):Seek(40)
        T.falsy(ok)
        T.equal(why, "offair")
    end)

    T.it("jumps forward: the song carries on until the jump, then plays from the new spot", function()
        local ctx = onAir()
        ctx:Module("Booth"):Play(1)
        local first = ctx:LastSent("S")
        ctx.wow:Advance(first.startAt - ctx.wow.time + 12)
        T.same(played(ctx), { "001-one.ogg" })
        T.truthy(ctx:Module("Booth"):Seek(72))
        local state = ctx:LastSent("S")
        T.equal(state.track, 1)
        T.equal(state.offset, 70)
        T.equal(state.rev, first.rev + 1)
        local beginAt = state.startAt + 70
        ctx.wow:Advance(1.5)
        T.equal(#ctx.wow:Sounding(), 1, "still the old spot, no silence before the jump")
        local view = ctx:Module("Station"):GetView()
        T.equal(view.status, "starting")
        T.equal(view.startsAt, 70)
        ctx.wow:Advance(beginAt - ctx.wow.time + 0.1)
        T.same(played(ctx), { "001-one.ogg", "001-0007.ogg" })
        T.truthy(ctx.wow.played[1].stopped, "the whole file was faded out")
        T.near(ctx:Module("Station"):GetView().elapsed, 70.1, 0.05)
        ctx:AssertNoErrors()
    end)

    T.it("jumps back, and back to the very start", function()
        local ctx = onAir()
        ctx:Module("Booth"):Play(1, 80)
        ctx.wow:Advance(6)
        T.truthy(ctx:Module("Booth"):Seek(20))
        T.equal(ctx:LastSent("S").offset, 20)
        ctx.wow:Advance(6)
        T.equal(ctx:Module("Player"):GetCurrent().part, 2)
        T.truthy(ctx:Module("Booth"):Seek(0))
        local state = ctx:LastSent("S")
        T.equal(state.offset, 0)
        ctx.wow:Advance(6)
        T.same(played(ctx), { "001-0008.ogg", "001-0002.ogg", "001-one.ogg" })
        T.isNil(ctx:Module("Player"):GetCurrent().part, "the whole file again")
        ctx:AssertNoErrors()
    end)

    T.it("keeps what was announced to follow, and moves its start", function()
        local ctx = onAir()
        ctx.ns.Settings:Set("autoplay", "shuffle")
        ctx.wow.randomValue = 0.99 -- the dice pick song 5
        ctx:Module("Booth"):Play(1)
        local first = ctx:LastSent("S")
        T.equal(first.next, 5)
        ctx.wow.randomValue = 0.4 -- they would now pick song 2
        ctx.wow:Advance(10)
        ctx:Module("Booth"):Seek(50)
        local state = ctx:LastSent("S")
        T.equal(state.next, 5, "not rolled again")
        T.equal(state.nextStartAt, state.startAt + 101 + 1)
        T.truthy(state.nextStartAt < first.nextStartAt, "the song now ends sooner")
    end)

    T.it("keeps a queued song next in line", function()
        local ctx = onAir()
        ctx:Module("Booth"):Play(1)
        ctx:Module("Booth"):Enqueue(5)
        ctx.wow:Advance(10)
        ctx:Module("Booth"):Seek(80)
        local state = ctx:LastSent("S")
        T.equal(state.next, 5)
        ctx.wow:Advance(state.nextStartAt - ctx.wow.time + 0.2)
        T.equal(playing(ctx), 5)
        T.equal(#ctx:Module("Booth"):GetView().queue, 0, "and it left the queue when it started")
    end)

    T.it("says in the booth's view whether jumping is possible", function()
        local ctx = onAir()
        T.falsy(ctx:Module("Booth"):GetView().canSeek, "nothing is on")
        ctx:Module("Booth"):Play(1, 40)
        local view = ctx:Module("Booth"):GetView()
        T.truthy(view.canSeek)
        T.equal(view.offset, 40)
        ctx:Module("Booth"):Stop()
        T.falsy(ctx:Module("Booth"):GetView().canSeek)
    end)
end)

T.describe("Seek: listeners", function()
    --- Announces song 1 as beginning `offset` seconds in, `wait` seconds from now.
    local function announce(ctx, offset, wait, extra)
        local t = now(ctx)
        local values = { station = t - 50, track = 1, startAt = t + wait - offset, duration = 101, offset = offset }
        for key, value in pairs(extra or {}) do
            values[key] = value
        end
        ctx:AddonMessage(DJ, ctx:StateText(values))
        return t + wait
    end

    T.it("begin at the announced spot, at the announced time", function()
        local ctx = listener()
        local beginAt = announce(ctx, 40, 3)
        local view = ctx:Module("Station"):GetView()
        T.equal(view.status, "starting")
        T.near(view.startsIn, 3, 0.01)
        T.equal(view.startsAt, 40)
        T.equal(view.track.title, "Song One")
        ctx.wow:Advance(2.9)
        T.equal(#ctx.wow.played, 0, "never early")
        ctx.wow:Advance(1.2) -- this client only knows whole seconds yet
        T.same(played(ctx), { "001-0004.ogg" })
        view = ctx:Module("Station"):GetView()
        T.equal(view.status, "playing")
        T.falsy(view.behind)
        T.near(view.elapsed, ctx.wow.time - beginAt + 40, 1.01)
        ctx:AssertNoErrors()
    end)

    T.it("do so whatever they chose for joining late: they are not late", function()
        for _, policy in ipairs({ "jump", "restart", "wait" }) do
            local ctx = listener()
            ctx.ns.Settings:Set("joinPolicy", policy)
            announce(ctx, 40, 3)
            ctx.wow:Advance(4.1)
            T.same(played(ctx), { "001-0004.ogg" }, policy)
            T.falsy(ctx:Module("Station"):GetView().behind, policy)
        end
    end)

    T.it("play on in pieces to the end of the song, then the next song whole", function()
        local ctx = listener()
        local t = now(ctx)
        announce(ctx, 70, 3, { next = 2, nextStartAt = t + 3 + 31 + 1, nextDuration = 60 })
        ctx.wow:Advance(40)
        T.same(played(ctx), { "001-0007.ogg", "001-0008.ogg", "001-0009.ogg", "002-two.ogg" })
        ctx:AssertNoErrors()
    end)

    T.it("who hear of it a moment late begin at once", function()
        local ctx = listener()
        announce(ctx, 40, -1) -- it began a second ago
        ctx.wow:Advance(0.1)
        T.same(played(ctx), { "001-0004.ogg" })
        T.falsy(ctx:Module("Station"):GetView().behind)
    end)

    T.it("who arrive later jump in at the spot the song has reached", function()
        local ctx = listener()
        local beginAt = announce(ctx, 40, -23) -- begun at 0:40, now at 1:03
        T.equal(ctx:Module("Station"):GetView().status, "joining")
        ctx.wow:Advance(7.2)
        T.same(played(ctx), { "001-0007.ogg" })
        T.near(ctx.wow.played[1].time, beginAt + 30, 1.01)
        T.falsy(ctx:Module("Station"):GetView().behind)
    end)

    T.it("who arrive later and prefer 'from the top' get it from where the DJ began it", function()
        local ctx = listener()
        ctx.ns.Settings:Set("joinPolicy", "restart")
        announce(ctx, 40, -23)
        ctx.wow:Advance(0.1)
        T.same(played(ctx), { "001-0004.ogg" }, "not from 0:00, which nobody heard")
        T.truthy(ctx:Module("Station"):GetView().behind)
    end)

    T.it("who arrive later and prefer to wait, wait", function()
        local ctx = listener()
        ctx.ns.Settings:Set("joinPolicy", "wait")
        announce(ctx, 40, -23)
        ctx.wow:Advance(30)
        T.equal(#ctx.wow.played, 0)
        T.equal(ctx:Module("Station"):GetView().status, "waiting")
    end)

    T.it("keep the old spot sounding until the jump", function()
        local ctx = listener()
        local t = now(ctx)
        ctx:AddonMessage(DJ, ctx:StateText({ station = t - 50, track = 1, startAt = t + 1, duration = 101 }))
        ctx.wow:Advance(12)
        T.same(played(ctx), { "001-one.ogg" })
        t = now(ctx)
        ctx:AddonMessage(
            DJ,
            ctx:StateText({ station = t - 62, rev = 2, track = 1, startAt = t + 3 - 80, duration = 101, offset = 80 })
        )
        ctx.wow:Advance(1.5)
        T.equal(#ctx.wow:Sounding(), 1, "no hole before the jump")
        ctx.wow:Advance(2.6)
        T.same(played(ctx), { "001-one.ogg", "001-0008.ogg" })
        ctx.wow:Advance(1.5)
        T.same(ctx:Hearing(), { "001-0008.ogg" }, "and only the new spot after it")
        ctx:AssertNoErrors()
    end)

    T.it("are not disturbed by a jump to the spot the song is at anyway", function()
        local ctx = listener()
        local t = now(ctx)
        ctx:AddonMessage(DJ, ctx:StateText({ station = t - 50, track = 1, startAt = t + 1, duration = 101 }))
        ctx.wow:Advance(17)
        -- "Begin at 0:20, three seconds from now": exactly where the song will be.
        ctx:AddonMessage(
            DJ,
            ctx:StateText({ station = t - 50, rev = 2, track = 1, startAt = t + 1, duration = 101, offset = 20 })
        )
        ctx.wow:Advance(10)
        T.same(played(ctx), { "001-one.ogg" }, "the whole file plays on")
        T.falsy(ctx.wow.played[1].stopped)
        T.equal(ctx:Module("Station"):GetView().status, "playing")
        ctx:AssertNoErrors()
    end)

    T.it("without pieces for the song wait for the next one", function()
        local ctx = listener({
            library = { tracks = { { id = 1, file = "001-one.ogg", title = "Song One", duration = 100.4 } } },
        })
        announce(ctx, 40, 3)
        ctx.wow:Advance(30)
        T.equal(#ctx.wow.played, 0)
        T.equal(ctx:Module("Station"):GetView().status, "waiting")
        ctx:AssertNoErrors()
    end)

    T.it("whose pieces are cut elsewhere join at their own next join point", function()
        local ctx = listener({
            library = {
                partLength = 15,
                tracks = { { id = 1, file = "001-one.ogg", title = "Song One", duration = 100.4, parts = 6 } },
            },
        })
        ctx.ns.Settings:Set("joinPolicy", "wait") -- they are on time: the choice for latecomers is not asked
        local beginAt = announce(ctx, 40, 3)
        ctx.wow:Advance(4.1)
        T.equal(#ctx.wow.played, 0, "no piece of theirs starts at 0:40")
        T.equal(ctx:Module("Station"):GetView().status, "joining")
        ctx.wow:Advance(5)
        T.same(played(ctx), { "001-0003.ogg" }, "their piece at 0:45")
        T.near(ctx.wow.played[1].time, beginAt + 5, 1.01)
        ctx:AssertNoErrors()
    end)

    T.it("still follow a DJ whose copy knows nothing of beginning partway", function()
        local ctx = listener()
        local t = now(ctx)
        ctx:AddonMessage(DJ, string.format("2;S;%d;1;1;%d;101;0;0;0;0;0.1.0", t - 50, t + 3))
        ctx.wow:Advance(4.1)
        T.same(played(ctx), { "001-one.ogg" })
        ctx:AssertNoErrors()
    end)
end)

T.describe("Seek: a guild", function()
    local function guild()
        local net = H.Network({
            { name = "Olive", realm = "Officer", rankIndex = 1 },
            { name = "Mo", realm = "Member", rankIndex = 3 },
        })
        net.Olive:Module("Booth"):Request()
        net:Advance(4.5)
        return net
    end

    local function position(ctx)
        return ctx:Module("Player"):GetElapsed()
    end

    T.it("hears the jump together, and stays together to the end of the song", function()
        local net = guild()
        net.Olive:Module("Booth"):Play(1)
        net:Advance(20)
        net.Olive:Module("Booth"):Seek(50)
        net:Advance(6)
        local dj, member = net.Olive.wow.played, net.Mo.wow.played
        T.equal(dj[#dj].path:match("([^\\]+)$"), "001-0005.ogg")
        T.equal(member[#member].path:match("([^\\]+)$"), "001-0005.ogg")
        T.near(member[#member].time, dj[#dj].time, 0.001, "at the same moment")
        T.near(position(net.Mo), position(net.Olive), 0.01)

        -- Somebody logs in after the jump: they land at the same spot too
        -- (once their copy has heard the stations, 18 s after login).
        local late = net:Join({ name = "Lena", realm = "Late", rankIndex = 3 })
        net:Advance(30)
        T.truthy(late:Module("Player"):GetCurrent(), "Lena is listening")
        T.near(position(late), position(net.Olive), 0.01)
        T.near(position(net.Mo), position(net.Olive), 0.01)

        -- The next song starts for all three at once, as one file.
        net:Advance(30)
        T.equal(playing(net.Olive), 2)
        local times = {}
        for index, ctx in ipairs({ net.Olive, net.Mo, late }) do
            local last = ctx.wow.played[#ctx.wow.played]
            T.equal(last.path:match("([^\\]+)$"), "002-two.ogg")
            times[index] = last.time
        end
        T.near(times[2], times[1], 0.001)
        T.near(times[3], times[1], 0.001)
        net:AssertNoErrors()
    end)

    T.it("can begin a set partway through a long song", function()
        local net = guild()
        net.Olive:Slash("play 1 1:10")
        net:Advance(5)
        T.same(net.Olive:Hearing(), { "001-0007.ogg" })
        T.same(net.Mo:Hearing(), { "001-0007.ogg" })
        T.near(position(net.Mo), position(net.Olive), 0.01)
        net:AssertNoErrors()
    end)

    T.it("jumps at once when the DJ has the wait switched off", function()
        local net = guild()
        net.Olive.ns.Settings:Set("leadTime", 0)
        net.Olive:Module("Booth"):Play(1)
        net:Advance(8, 0.05)
        net.Olive:Module("Booth"):Seek(60)
        net:Advance(1.5, 0.05)
        T.same(net.Olive:Hearing(), { "001-0006.ogg" })
        T.same(net.Mo:Hearing(), { "001-0006.ogg" })
        local dj, member = net.Olive.wow.played, net.Mo.wow.played
        T.truthy(member[#member].time - dj[#dj].time < 0.3, "the listener is a moment behind at most")
        T.falsy(net.Mo:Module("Station"):GetView().behind)
        net:AssertNoErrors()
    end)
end)

T.describe("Seek: slash commands", function()
    T.it("jumps to a time given as minutes:seconds or as seconds", function()
        local ctx = onAir()
        ctx:Slash("play 1")
        ctx.wow:Advance(6)
        ctx:Slash("seek 1:00")
        T.equal(ctx:LastSent("S").offset, 60)
        T.truthy(ctx:Said("Jumping to 1:00 for everyone."))
        ctx.wow:Advance(2)
        ctx:Slash("seek 43")
        T.equal(ctx:LastSent("S").offset, 40)
        T.truthy(ctx:Said("Jumping to 0:40 for everyone."), "says where it really goes")
        ctx:AssertNoErrors()
    end)

    T.it("explains itself when the time makes no sense, or nothing is on", function()
        local ctx = onAir()
        ctx:Slash("seek")
        T.truthy(ctx:Said("/glp seek 30:00"))
        ctx.wow.chat = {}
        ctx:Slash("seek later")
        T.truthy(ctx:Said("/glp seek 30:00"))
        ctx:Slash("seek 0:30")
        T.truthy(ctx:Said("No song is on."))
        ctx:Slash("dj")
        ctx:Slash("seek 0:30")
        T.truthy(ctx:Said("Go on air first"))
        ctx:AssertNoErrors()
    end)

    T.it("begins a song partway with a time after its number or title", function()
        local ctx = onAir()
        ctx:Slash("play 1 0:50")
        local state = ctx:LastSent("S")
        T.equal(state.track, 1)
        T.equal(state.offset, 50)
        ctx.wow:Advance(2)
        ctx:Slash("play song two 0:22")
        state = ctx:LastSent("S")
        T.equal(state.track, 2)
        T.equal(state.offset, 20)
        ctx:AssertNoErrors()
    end)

    T.it("still plays a song whose title ends in a time", function()
        local data = H.TestLibrary()
        data.tracks[#data.tracks + 1] =
            { id = 9, file = "009-take.ogg", title = "Take 5:00", artist = "", duration = 120, parts = 11 }
        local ctx = onAir({ library = data })
        ctx:Slash("play take 5:00")
        local state = ctx:LastSent("S")
        T.equal(state.track, 9)
        T.equal(state.offset, 0)
        ctx.wow:Advance(2)
        ctx:Slash("play take 5:00 1:00")
        state = ctx:LastSent("S")
        T.equal(state.track, 9)
        T.equal(state.offset, 60)
    end)

    T.it("lists the command in the help", function()
        local ctx = onAir()
        ctx:Slash("help")
        T.truthy(ctx:Said("/glp seek"))
    end)
end)

T.describe("Seek: the window", function()
    local function open(ctx)
        ctx.ns.UI:ShowPage("now")
        ctx.wow:Advance(0.2)
        return ctx.ns.UI.window.pages.now
    end

    --- Puts the mouse at `fraction` of the bar's width (the mock's widgets
    --- all have their left edge at 100, and no width: the bar's own fallback
    --- width is used).
    local function pointAt(ctx, fraction)
        local width = ctx.ns.UI:GetWindow().pages.now.now.bar.fallbackWidth
        ctx.env.GetCursorPosition = function()
            return 100 + width * fraction, 300
        end
    end

    T.it("lets the DJ click on the bar to jump there", function()
        local ctx = onAir()
        local page = open(ctx)
        T.falsy(page.now.seek:IsShown(), "nothing is on yet")
        ctx:Module("Booth"):Play(1)
        ctx.wow:Advance(6)
        T.truthy(page.now.seek:IsShown())
        T.equal(page.now.hint:GetText(), "DJ: click the bar to jump to another spot")

        pointAt(ctx, 0.5) -- half of 100.4 s is 50.2 s
        page.now.seek:Click()
        local state = ctx:LastSent("S")
        T.equal(state.offset, 50)
        ctx.wow:Advance(0.6)
        T.truthy(page.now.hint:GetText():find("^Starts at 0:50 in %d s$"), page.now.hint:GetText())
        T.equal(page.now.time:GetText(), "0:50 / 1:40")
        ctx.wow:Advance(5)
        T.same(ctx:Hearing(), { "001-0005.ogg" })
        T.truthy(page.now.time:GetText():find("^0:5%d / 1:40$"), page.now.time:GetText())
        ctx:AssertNoErrors()
    end)

    T.it("takes a click at either end of the bar", function()
        local ctx = onAir()
        local page = open(ctx)
        ctx:Module("Booth"):Play(1)
        ctx.wow:Advance(6)
        pointAt(ctx, 1.4) -- past the right end
        page.now.seek:Click()
        T.equal(ctx:LastSent("S").offset, 90, "the last join point")
        ctx.wow:Advance(2)
        pointAt(ctx, -0.5)
        page.now.seek:Click()
        T.equal(ctx:LastSent("S").offset, 0, "the start")
        ctx:AssertNoErrors()
    end)

    T.it("can be clicked while the song is still about to start", function()
        local ctx = onAir()
        local page = open(ctx)
        ctx:Module("Booth"):Play(1)
        ctx.wow:Advance(0.6)
        T.truthy(page.now.seek:IsShown())
        pointAt(ctx, 0.7)
        page.now.seek:Click()
        T.equal(ctx:LastSent("S").offset, 70)
        ctx.wow:Advance(5)
        T.same(played(ctx), { "001-0007.ogg" }, "the start of the song was never played")
        ctx:AssertNoErrors()
    end)

    T.it("explains the bar in a tooltip", function()
        local ctx = onAir()
        local page = open(ctx)
        ctx:Module("Booth"):Play(1)
        ctx.wow:Advance(6)
        page.now.seek:GetScript("OnEnter")(page.now.seek)
        page.now.seek:GetScript("OnLeave")(page.now.seek)
        ctx:AssertNoErrors()
    end)

    T.it("gives a listener nothing to click", function()
        local ctx = listener()
        local page = open(ctx)
        local t = now(ctx)
        ctx:AddonMessage(DJ, ctx:StateText({ station = t - 50, track = 1, startAt = t + 1, duration = 101 }))
        ctx.wow:Advance(6)
        T.falsy(page.now.seek:IsShown())
        T.equal(page.now.hint:GetText(), "")
        pointAt(ctx, 0.5)
        page.now.seek:Click() -- a hidden button does nothing
        T.equal(#ctx:Sent("S"), 0)
        ctx:AssertNoErrors()
    end)

    T.it("shows a listener where a song will begin", function()
        local ctx = listener()
        local page = open(ctx)
        local t = now(ctx)
        ctx:AddonMessage(
            DJ,
            ctx:StateText({ station = t - 50, track = 1, startAt = t + 3 - 40, duration = 101, offset = 40 })
        )
        ctx.wow:Advance(0.6)
        T.truthy(page.now.hint:GetText():find("^Starts at 0:40 in %d s$"), page.now.hint:GetText())
        T.equal(page.now.time:GetText(), "0:40 / 1:40")
        ctx:AssertNoErrors()
    end)

    T.it("does not offer the bar for a song without pieces", function()
        local ctx = onAir({
            library = { tracks = { { id = 1, file = "001-one.ogg", title = "Song One", duration = 100.4 } } },
        })
        local page = open(ctx)
        ctx:Module("Booth"):Play(1)
        ctx.wow:Advance(6)
        T.falsy(page.now.seek:IsShown())
        T.equal(page.now.hint:GetText(), "")
    end)
end)
