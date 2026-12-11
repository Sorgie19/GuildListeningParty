-- Songs that do not begin at their start.
--
-- A pasted link may have a time in it ("?t=754", "#t=12:34"): the track
-- then begins there, whether it is played at once, queued, lined up for a
-- station to come, asked for by a listener or sent by a co-DJ. A queued song
-- is announced with where it begins ("nextOffset", the last field of
-- STATE), so that everybody begins it there without a gap; a request
-- carries it ("offset", the last field of REQUEST), and so does the queue a
-- co-DJ is told of ("offsets", the last field of UPNEXT). All three fields
-- are left off when there is nothing to say: a message without them is what
-- it was before, and an older copy ignores them.
--
-- And the DJ's box for a time to jump to, on Now Playing.

local T = require("framework")
local H = require("helpers")
local App = require("mocks.app")

local BASE = 1000000000000

local function now(ctx)
    return math.floor(ctx.wow.time)
end

--- An officer on air with three saved streams: a set of two hours, and
--- tracks of 100 s and 8 s.
local function dj(options)
    options = options or {}
    options.player = options.player or { name = "Olive", realm = "Officer", rankIndex = 1 }
    local ctx = H.Boot(options)
    local Library = ctx:Module("Library")
    local tracks = {
        set = assert(Library:AddRemote(111, "Sydney Set", "Dom", 7200)),
        b = assert(Library:AddRemote(222, "B", "", 100)),
        c = assert(Library:AddRemote(333, "C", "", 8)),
    }
    if options.onAir ~= false then
        ctx:Module("Booth"):Request()
        ctx.wow:Advance(5)
        T.truthy(ctx:Module("Booth"):IsOnAir())
    end
    return ctx, tracks
end

--- The RESOLVED answer the app gives about a SoundCloud track.
local function resolved(req, track, duration, title, artist)
    return string.char(0x83, req, 0)
        .. App.Pack(track, 6)
        .. App.Pack(duration, 3)
        .. string.char(#title)
        .. title
        .. string.char(#artist)
        .. artist
end

--- The app answers the link it was last asked about with a track.
local function answer(app, scId, title, duration)
    local asked = assert(app:Last(0x04), "the app was asked about the link")
    app:Send(resolved(asked:byte(2), scId, duration or 7200, title, "Dom"))
end

T.describe("Start times: the time in a link", function()
    local function start(text)
        return H.Boot({ login = false }).ns.Util.LinkStart(text)
    end

    T.it("reads the ways YouTube writes one", function()
        local Util = H.Boot({ login = false }).ns.Util
        for link, seconds in pairs({
            ["https://www.youtube.com/watch?v=dQw4w9WgXcQ&t=754"] = 754,
            ["https://youtu.be/dQw4w9WgXcQ?t=754"] = 754,
            ["https://youtu.be/dQw4w9WgXcQ?si=abc123&t=754"] = 754,
            ["https://www.youtube.com/watch?v=dQw4w9WgXcQ&t=754s"] = 754,
            ["https://www.youtube.com/watch?v=dQw4w9WgXcQ&t=12m34s"] = 754,
            ["https://www.youtube.com/watch?v=dQw4w9WgXcQ&t=1h2m3s"] = 3723,
            ["https://www.youtube.com/watch?v=dQw4w9WgXcQ&t=1H2M3S"] = 3723,
            ["https://www.youtube.com/watch?v=dQw4w9WgXcQ&t=2m"] = 120,
            ["https://www.youtube.com/watch?v=dQw4w9WgXcQ&t=1h"] = 3600,
            ["https://www.youtube.com/watch?t=754&v=dQw4w9WgXcQ"] = 754,
            ["https://www.youtube.com/embed/dQw4w9WgXcQ?start=90"] = 90,
            ["https://www.youtube.com/watch?v=dQw4w9WgXcQ#t=1m30s"] = 90,
            ["https://www.youtube.com/watch?v=dQw4w9WgXcQ&time_continue=45"] = 45,
            ["https://www.youtube.com/watch?v=dQw4w9WgXcQ&t=754.6"] = 754,
            ["youtu.be/dQw4w9WgXcQ?t=42"] = 42,
        }) do
            T.equal(Util.LinkStart(link), seconds, link)
        end
    end)

    T.it("reads the way SoundCloud writes one", function()
        T.equal(start("https://soundcloud.com/domdolla/sydney#t=12:34"), 754)
        T.equal(start("https://soundcloud.com/domdolla/sydney#t=1:02:03"), 3723)
        T.equal(start("https://soundcloud.com/domdolla/sydney?in=someone/sets/sets#t=0:42"), 42)
        T.equal(start("https://soundcloud.com/domdolla/sydney#t=90"), 90)
    end)

    T.it("finds none where there is none, and none that no song is long enough for", function()
        for _, link in ipairs({
            "https://www.youtube.com/watch?v=dQw4w9WgXcQ",
            "https://www.youtube.com/watch?v=dQw4w9WgXcQ&t=0",
            "https://www.youtube.com/watch?v=dQw4w9WgXcQ&t=0s",
            "https://www.youtube.com/watch?v=dQw4w9WgXcQ&t=soon",
            "https://www.youtube.com/watch?v=dQw4w9WgXcQ&t=",
            "https://www.youtube.com/watch?v=dQw4w9WgXcQ&t=12m34", -- no unit after the 34
            "https://www.youtube.com/watch?v=dQw4w9WgXcQ&t=3s2m", -- units out of order
            "https://www.youtube.com/watch?v=dQw4w9WgXcQ&t=1:75",
            "https://www.youtube.com/watch?v=dQw4w9WgXcQ&t=43200", -- twelve hours: no song is longer
            "https://www.youtube.com/watch?v=dQw4w9WgXcQ&t=99999999999999",
            "https://www.youtube.com/watch?v=dQw4w9WgXcQ&list=PLt=5", -- not a parameter of its own
            "https://www.youtube.com/watch?v=dQw4w9WgXcQ&at=30",
            "https://www.youtube.com/watch?v=dQw4w9WgXcQ&start_radio=1",
            "https://soundcloud.com/domdolla/sydney",
            "https://soundcloud.com/domdolla/t=30",
            "",
        }) do
            T.isNil(start(link), link)
        end
        T.isNil(start(nil))
        T.isNil(start(754))
    end)
end)

T.describe("Start times: on the wire", function()
    local Comm = H.Boot({ login = false }):Module("Comm")
    local STATE = {
        station = 1796000000,
        rev = 3,
        track = 12,
        startAt = 1796000100,
        duration = 187,
        next = BASE + 111,
        nextStartAt = 1796000288,
        nextDuration = 4670,
        flags = 1,
        version = "0.9.0",
        offset = 0,
        name = "Raid Night",
        crossfade = 0,
        skip = 0,
        votes = 0,
        listeners = 5,
    }
    local PLAIN = "2;S;1796000000;3;12;1796000100;187;1000000000111;1796000288;4670;1;0.9.0;0;Raid Night;0;0;0;5"

    local function with(overrides)
        local values = {}
        for key, value in pairs(STATE) do
            values[key] = value
        end
        for key, value in pairs(overrides) do
            values[key] = value
        end
        return values
    end

    T.it("says where the next song begins in a last field of STATE, and nothing when that is its start", function()
        T.equal(Comm.Encode("S", STATE), PLAIN, "byte for byte what it was before")
        T.equal(Comm.Encode("S", with({ nextOffset = 0 })), PLAIN)
        T.equal(Comm.Encode("S", with({ nextOffset = 2530 })), PLAIN .. ";2530")
        T.equal(Comm.Decode(PLAIN).nextOffset, 0)
        T.equal(Comm.Decode(PLAIN .. ";2530").nextOffset, 2530)
        T.equal(Comm.Decode(PLAIN .. ";").nextOffset, 0, "empty is the start")
        T.equal(Comm.Decode(PLAIN .. ";2530;later").nextOffset, 2530, "what a later version adds is ignored")
    end)

    T.it("refuses a next song's beginning that makes no sense", function()
        local function refused(text)
            local message, why = Comm.Decode(text)
            T.isNil(message, text)
            T.equal(why, "bad_value", text)
        end
        refused(PLAIN .. ";soon")
        refused(PLAIN .. ";-5")
        refused(PLAIN .. ";43201")
        refused(PLAIN .. ";123456")
        -- With the 4670 s heard, more than a song may be long.
        refused(PLAIN .. ";38531")
        T.truthy(Comm.Decode(PLAIN .. ";38530"), "exactly twelve hours is a song")
        -- No next song, and a beginning for it.
        refused("2;S;1796000000;3;12;1796000100;187;0;0;0;1;0.9.0;0;Raid Night;0;0;0;5;30")
        -- Nothing on at all.
        refused("2;S;1796000000;3;0;0;0;0;0;0;1;0.9.0;0;Raid Night;0;0;0;5;30")
    end)

    T.it("says where a requested song should begin in a last field of REQUEST", function()
        local request = {
            station = 1796000000,
            req = 7,
            track = BASE + 111,
            duration = 7200,
            title = "Sydney Set",
            artist = "Dom",
        }
        local plain = "2;R;1796000000;7;1000000000111;7200;Sydney Set;Dom;0"
        T.equal(Comm.Encode("R", request), plain, "byte for byte what it was before")
        request.offset = 2530
        T.equal(Comm.Encode("R", request), plain .. ";;2530", "after the video's id, empty for a SoundCloud track")
        T.equal(Comm.Decode(plain).offset, 0)
        T.equal(Comm.Decode(plain .. ";;2530").offset, 2530)
        T.equal(Comm.Decode(plain .. ";;").offset, 0)
        -- A YouTube video: its id, then where it begins.
        local video = "2;R;1796000000;7;1965064667316;7200;Never;Rick;0;dQw4w9WgXcQ;754"
        local decoded = assert(Comm.Decode(video))
        T.same({ decoded.video, decoded.offset }, { "dQw4w9WgXcQ", 754 })
        T.equal(Comm.Encode("R", decoded), video)
        -- Not inside the song.
        T.isNil(Comm.Decode(plain .. ";;7200"))
        T.isNil(Comm.Decode(plain .. ";;99999"))
        T.isNil(Comm.Decode(plain .. ";;soon"))
        T.truthy(Comm.Decode(plain .. ";;7199"))
    end)

    T.it("says where queued songs begin in a last field of UPNEXT", function()
        local plain = "2;U;1796000000;4;1000000000111:7200,12:95"
        local queue = { station = 1796000000, rev = 4, tracks = "1000000000111:7200,12:95" }
        T.equal(Comm.Encode("U", queue), plain, "byte for byte what it was before")
        queue.offsets = "1:2530"
        T.equal(Comm.Encode("U", queue), plain .. ";1:2530")
        T.equal(Comm.Decode(plain).offsets, "")
        T.equal(Comm.Decode(plain .. ";1:2530").offsets, "1:2530")
        T.equal(Comm.Decode(plain .. ";1:2530,2:10").offsets, "1:2530,2:10")
        local bad = { "0:5", "9:5", "1:0", "1", "1:", ":5", "1:5,", ",1:5", "a:5", "1:b", "1:2:3", "1:43201" }
        for _, offsets in ipairs(bad) do
            T.isNil(Comm.Decode(plain .. ";" .. offsets), offsets)
        end
    end)
end)

T.describe("Start times: the DJ's queue", function()
    T.it("announces a queued song with where it begins, and begins it there without a gap", function()
        local ctx, tracks = dj()
        local Booth, Comm = ctx:Module("Booth"), ctx:Module("Comm")
        Booth:Play(tracks.c.id) -- eight seconds long
        T.truthy(Booth:Enqueue(tracks.set.id, 2530))
        local sent = ctx:Sent("S")
        local text = sent[#sent].text
        local state = assert(Comm.Decode(text))
        T.equal(state.next, tracks.set.id)
        T.equal(state.nextOffset, 2530)
        T.equal(state.nextStartAt, state.startAt + 8 + 1, "when it sounds: after the song and the pause")
        T.equal(state.nextDuration, 7200 - 2530, "and for how long")
        T.truthy(text:find(";2530$"), "the last field")
        -- A copy from before the field reads the same message without it,
        -- and takes the programme: the next song starts on time there too.
        local older = assert(Comm.Decode((text:gsub(";2530$", ""))))
        T.equal(older.nextStartAt, state.nextStartAt)

        ctx.wow:Advance(state.nextStartAt - now(ctx) + 0.5)
        local after = ctx:LastSent("S")
        T.equal(after.track, tracks.set.id)
        T.equal(after.offset, 2530)
        T.equal(after.duration, 7200, "its whole length, now that it is the current song")
        T.equal(after.startAt + after.offset, state.nextStartAt, "it sounds from the moment that was announced")
        T.equal(after.nextOffset, 0)
        local view = Booth:GetView()
        T.same({ view.trackId, view.offset, #view.queue }, { tracks.set.id, 2530, 0 })
        ctx:AssertNoErrors()
    end)

    T.it("keeps a listener's app on the same song from the announcement on", function()
        local net = H.Network({
            { name = "Olive", realm = "Officer", rankIndex = 1 },
            { name = "Mo", realm = "Member", rankIndex = 3, helpers = true },
        })
        local app = App.new(net.Mo.wow)
        app:Start()
        net:Advance(5)
        local Library, Booth = net.Olive:Module("Library"), net.Olive:Module("Booth")
        local set = assert(Library:AddRemote(111, "Sydney Set", "Dom", 7200))
        local c = assert(Library:AddRemote(333, "C", "", 20))
        T.equal(Booth:Request(), "checking")
        net:Advance(4.5)
        Booth:Play(c.id)
        Booth:Enqueue(set.id, 2530)
        net:Advance(6)
        local programme = Booth:Snapshot()
        local firstSecond = programme.nextStartAt - 2530
        local before = App.ReadState(assert(app:Last(0x03)))
        T.equal(before.current.track, 333)
        T.same(
            before.next,
            { track = 111, startAtMs = firstSecond * 1000, durationS = 7200, offsetS = 2530 },
            "the app is told the whole song, and where in it to begin"
        )
        local station = net.Mo:Module("Station"):GetView()
        T.equal(station.nextOffset, 2530, "and the window knows where the next song will begin")

        net:Advance(programme.nextStartAt - now(net.Olive) + 2)
        local after = App.ReadState(assert(app:Last(0x03)))
        T.same(after.current, before.next, "the very same slot: nothing for the app to start over")
        local playing = net.Mo:Module("Player"):GetCurrent()
        T.equal(playing.key, set.id .. ":" .. firstSecond)
        station = net.Mo:Module("Station"):GetView()
        T.same({ station.trackId, station.status }, { set.id, "playing" })
        T.near(station.elapsed, 2532, 3)
        net:AssertNoErrors()
    end)

    T.it("plays a song queued onto silence from where it begins, at once", function()
        local ctx, tracks = dj()
        T.truthy(ctx:Module("Booth"):Enqueue(tracks.set.id, 600))
        local state = ctx:LastSent("S")
        T.same({ state.track, state.offset, state.duration }, { tracks.set.id, 600, 7200 })
        T.truthy(ctx:Module("Booth"):Stop())
        T.truthy(ctx:Module("Booth"):PlayNext(tracks.b.id, 30))
        state = ctx:LastSent("S")
        T.same({ state.track, state.offset }, { tracks.b.id, 30 })
        ctx:AssertNoErrors()
    end)

    T.it("starts a station with a lined-up song where that song begins", function()
        local ctx, tracks = dj({ onAir = false })
        local Booth = ctx:Module("Booth")
        T.same({ Booth:Enqueue(tracks.b.id) }, { true, "waiting" })
        T.same({ Booth:PlayNext(tracks.set.id, 2530) }, { true, "waiting" })
        local view = Booth:GetView()
        T.same({ view.queue[1].id, view.queueOffsets[1], view.queueOffsets[2] }, { tracks.set.id, 2530, nil })
        Booth:Request()
        ctx.wow:Advance(5)
        local state = ctx:LastSent("S")
        T.same({ state.track, state.offset, state.next, state.nextOffset }, { tracks.set.id, 2530, tracks.b.id, 0 })
        ctx:AssertNoErrors()
    end)

    T.it("keeps each queued song's beginning with it when the queue is reordered", function()
        local ctx, tracks = dj()
        local Booth = ctx:Module("Booth")
        Booth:Play(tracks.b.id)
        Booth:Enqueue(tracks.c.id)
        Booth:Enqueue(tracks.set.id, 2530)
        Booth:Enqueue(tracks.b.id, 40)
        local function queue()
            local view, out = Booth:GetView(), {}
            for index, track in ipairs(view.queue) do
                out[index] = track.title .. "@" .. (view.queueOffsets[index] or 0)
            end
            return out
        end
        T.same(queue(), { "C@0", "Sydney Set@2530", "B@40" })
        T.equal(Booth:QueuedOffset(2), 2530)
        T.equal(Booth:QueuedOffset(9), 0)
        T.truthy(Booth:MoveQueued(2, -1))
        T.same(queue(), { "Sydney Set@2530", "C@0", "B@40" })
        T.equal(Booth:Snapshot().nextOffset, 2530, "now the next song: announced with it")
        T.truthy(Booth:MoveQueued(1, 1))
        T.same({ Booth:Snapshot().next, Booth:Snapshot().nextOffset }, { tracks.c.id, 0 })
        T.truthy(Booth:RemoveQueued(1))
        T.same(queue(), { "Sydney Set@2530", "B@40" })
        Booth:ClearQueue()
        T.same(queue(), {})
        T.truthy(Booth:Enqueue(tracks.c.id))
        T.same(queue(), { "C@0" }, "nothing left over from the songs that were there")
        ctx:AssertNoErrors()
    end)

    T.it("skips to a queued song at its beginning, and comes back to a song where it was begun", function()
        local ctx, tracks = dj()
        local Booth = ctx:Module("Booth")
        Booth:Play(tracks.b.id)
        Booth:Enqueue(tracks.set.id, 2530)
        ctx.wow:Advance(6)
        T.truthy(Booth:Skip())
        local state = ctx:LastSent("S")
        T.same({ state.track, state.offset }, { tracks.set.id, 2530 })
        ctx.wow:Advance(6)
        -- Back to B: the set waits at the head of the queue, where it began.
        T.truthy(Booth:Previous())
        local view = Booth:GetView()
        T.same({ view.trackId, view.queue[1].id, view.queueOffsets[1] }, { tracks.b.id, tracks.set.id, 2530 })
        ctx.wow:Advance(6)
        T.truthy(Booth:Skip())
        state = ctx:LastSent("S")
        T.same({ state.track, state.offset }, { tracks.set.id, 2530 })
        ctx:AssertNoErrors()
    end)

    T.it("picks a queued song up at its beginning when nothing was announced in time", function()
        local ctx, tracks = dj()
        local Booth = ctx:Module("Booth")
        ctx.ns.Settings:Set("autoplay", "off")
        Booth:Play(tracks.c.id) -- eight seconds
        local first = ctx:LastSent("S")
        -- Queued in the song's last seconds: too late to announce.
        ctx.wow:Advance(first.startAt + 8 - now(ctx) - 2)
        T.truthy(Booth:Enqueue(tracks.set.id, 2530))
        T.equal(Booth:Snapshot().next, 0, "not announced any more")
        ctx.wow:Advance(6)
        local state = ctx:LastSent("S")
        T.same({ state.track, state.offset }, { tracks.set.id, 2530 })
        ctx:AssertNoErrors()
    end)

    T.it("fades into a song begun partway over no more than half of what is heard of it", function()
        local ctx, tracks = dj()
        local Booth = ctx:Module("Booth")
        ctx.ns.Settings:Set("crossfade", 12)
        Booth:Play(tracks.set.id)
        Booth:Enqueue(tracks.b.id, 90) -- ten seconds of it are heard: five at most
        local state = Booth:Snapshot()
        T.same({ state.next, state.nextOffset, state.nextDuration }, { tracks.b.id, 90, 10 })
        T.equal(state.nextStartAt, state.startAt + 7200 - 5)
        T.truthy(ctx:Module("Comm").Decode(ctx:Module("Comm").Encode("S", state)), "listeners take it")
        ctx:AssertNoErrors()
    end)

    T.it("names the song fading in by when its first second would have been", function()
        local ctx, tracks = dj()
        local Booth = ctx:Module("Booth")
        ctx.ns.Settings:Set("crossfade", 4)
        ctx.ns.Settings:Set("skipVotes", "half")
        Booth:Play(tracks.c.id) -- 8 s: four of overlap
        Booth:Enqueue(tracks.set.id, 2530)
        local first = Booth:Snapshot()
        T.equal(first.nextStartAt, first.startAt + 8 - 4)
        ctx.wow:Advance(first.nextStartAt - now(ctx) + 1)
        -- Through the overlap the set is the song that is on: a vote names it
        -- as every listener's copy does.
        local key = tracks.set.id .. ":" .. (first.nextStartAt - 2530)
        Booth:OnVote("Mo-Member", { station = Booth.station, slot = key }, "guild")
        T.equal(Booth.votes.slot, key)
        ctx.wow:Advance(first.startAt + 8 - now(ctx) + 0.5)
        local state = ctx:LastSent("S")
        T.same({ state.track, state.startAt, state.offset }, { tracks.set.id, first.nextStartAt - 2530, 2530 })
        ctx:AssertNoErrors()
    end)

    T.it("begins a built-in song at its nearest join point, and one without any at its start", function()
        local data = H.TestLibrary()
        data.tracks[#data.tracks + 1] =
            { id = 9, file = "009-whole.ogg", title = "Whole", artist = "", duration = 120, parts = 0 }
        local ctx = dj({ library = data })
        local Booth = ctx:Module("Booth")
        Booth:Play(5)
        T.truthy(Booth:Enqueue(1, 43))
        T.truthy(Booth:Enqueue(9, 43))
        local view = Booth:GetView()
        T.same({ view.queueOffsets[1], view.queueOffsets[2] }, { 40, nil })
        T.equal(ctx:LastSent("S").nextOffset, 40)
        ctx:AssertNoErrors()
    end)

    T.it("never begins a song past its end", function()
        local ctx, tracks = dj()
        local Booth = ctx:Module("Booth")
        Booth:Play(tracks.b.id)
        T.truthy(Booth:Enqueue(tracks.c.id, 500)) -- eight seconds long
        local state = ctx:LastSent("S")
        T.same({ state.nextOffset, state.nextDuration }, { 7, 1 })
        T.truthy(Booth:Enqueue(tracks.b.id, -5))
        T.truthy(Booth:Enqueue(tracks.b.id, "soon"))
        local view = Booth:GetView()
        T.same({ view.queueOffsets[2], view.queueOffsets[3] }, { nil, nil })
        ctx:AssertNoErrors()
    end)
end)

T.describe("Start times: a copy from before the field", function()
    local DJ = { name = "Dee", realm = "Jay" }

    -- What a copy that does not read "nextOffset" makes of a programme is
    -- what this one makes of the same programme without the field.
    T.it("starts the next song at its beginning, then moves to where it begins when the DJ says it is on", function()
        local ctx = H.Boot()
        ctx.wow:AddGuildMember(DJ, 1)
        ctx:Module("Roster"):ScanRoster()
        local t = now(ctx)
        local station, begin = t - 50, t + 6
        -- Song 5 is on its last seconds; song 1 (101 s) follows, 40 s in:
        -- heard for 61 s from `begin`.
        ctx:AddonMessage(
            DJ,
            ctx:StateText({
                station = station,
                track = 5,
                startAt = begin - 32,
                duration = 31,
                next = 1,
                nextStartAt = begin,
                nextDuration = 61,
            })
        )
        ctx.wow:Advance(6.3)
        local playing = ctx:Module("Player"):GetCurrent()
        T.same({ playing.trackId, playing.key }, { 1, "1:" .. begin }, "on time, from the song's own beginning")
        T.equal(#ctx:Hearing(), 1)
        T.falsy(ctx:Hearing()[1]:find("%-0004"), "not the piece at 40 s: " .. ctx:Hearing()[1])
        -- The DJ's copy, a moment into the song: it is the current one, and
        -- it began 40 s in.
        ctx:AddonMessage(
            DJ,
            ctx:StateText({ station = station, rev = 2, track = 1, startAt = begin - 40, duration = 101, offset = 40 })
        )
        ctx.wow:Advance(0.5)
        playing = ctx:Module("Player"):GetCurrent()
        T.equal(playing.key, "1:" .. (begin - 40))
        T.same(ctx:Hearing(), { "001-0004.ogg" }, "where everybody else is")
        ctx:AssertNoErrors()
    end)
end)

T.describe("Start times: a pasted link", function()
    --- An officer with the companion app running.
    local function withApp(options)
        options = options or {}
        options.helpers = true
        local ctx, tracks = dj(options)
        local app = App.new(ctx.wow)
        app:Start()
        ctx.wow:Advance(5)
        return ctx, app, tracks
    end

    T.it("plays a link with a time in it from that time, and says so", function()
        local ctx, app = withApp()
        ctx:Slash("sc play https://soundcloud.com/domdolla/sydney#t=42:10")
        ctx.wow:Advance(2)
        answer(app, 293, "Sydney")
        ctx.wow:Advance(3)
        local state = ctx:LastSent("S")
        T.same({ state.track, state.offset, state.duration }, { BASE + 293, 2530, 7200 })
        T.truthy(ctx:Said("Playing Sydney from 42:10 for everyone."))
        -- The app is asked about the link as it was pasted.
        T.truthy(app:Last(0x04):find("#t=42:10", 1, true))
        ctx:AssertNoErrors()
    end)

    T.it("queues one to begin there", function()
        local ctx, app, tracks = withApp()
        ctx:Module("Booth"):Play(tracks.b.id)
        ctx:Slash("sc queue https://www.soundcloud.com/domdolla/sydney#t=1:02:30")
        ctx.wow:Advance(2)
        answer(app, 293, "Sydney")
        ctx.wow:Advance(3)
        T.truthy(ctx:Said("Queued: Sydney (starts at 1:02:30)"))
        local view = ctx:Module("Booth"):GetView()
        T.same({ view.queue[1].id, view.queueOffsets[1], view.nextOffset }, { BASE + 293, 3750, 3750 })
        T.equal(ctx:LastSent("S").nextOffset, 3750)
        ctx:AssertNoErrors()
    end)

    T.it("leaves a time past the end of the track out, and one in a playlist's link", function()
        local ctx, app = withApp()
        ctx:Slash("sc play https://soundcloud.com/domdolla/short#t=42:10")
        ctx.wow:Advance(2)
        answer(app, 294, "Short", 200)
        ctx.wow:Advance(3)
        local state = ctx:LastSent("S")
        T.same({ state.track, state.offset }, { BASE + 294, 0 })
        T.falsy(ctx:Said("Playing Short from"))
        ctx:AssertNoErrors()
    end)

    T.it("only saves on Save: the time belongs to the link, not to the saved track", function()
        local ctx, app = withApp()
        ctx:Slash("sc save https://soundcloud.com/domdolla/sydney#t=42:10")
        ctx.wow:Advance(2)
        answer(app, 293, "Sydney")
        ctx.wow:Advance(3)
        T.truthy(ctx:Said("Saved: Sydney"))
        T.truthy(ctx:Module("Booth"):Enqueue(BASE + 293))
        T.equal(ctx:LastSent("S").offset, 0, "played from the list, it begins at its start")
        ctx:AssertNoErrors()
    end)

    T.it("starts a station with one, after asking", function()
        local ctx, app = withApp({ onAir = false })
        ctx:Slash("sc play https://soundcloud.com/domdolla/sydney#t=42:10")
        ctx.wow:Advance(2)
        answer(app, 293, "Sydney")
        ctx.wow:Advance(3)
        T.contains(ctx.wow.popups[#ctx.wow.popups].text1, "and play Sydney (starts at 42:10)?")
        ctx.wow:AcceptPopup()
        ctx.wow:Advance(8)
        local state = ctx:LastSent("S")
        T.same({ state.track, state.offset }, { BASE + 293, 2530 })
        ctx:AssertNoErrors()
    end)
end)

T.describe("Start times: requests and co-DJs", function()
    --- A guild with open decks: Olive is on air playing song 1; Mo and Pat
    --- listen with the companion app.
    local function guild()
        local net = H.Network({
            { name = "Olive", realm = "Officer", rankIndex = 1 },
            { name = "Mo", realm = "Member", rankIndex = 3, helpers = true },
            { name = "Pat", realm = "Plain", rankIndex = 3, helpers = true },
            { name = "Gil", realm = "Master", rankIndex = 0 },
        })
        local apps = {}
        for _, name in ipairs({ "Mo", "Pat" }) do
            apps[name] = App.new(net[name].wow)
            apps[name]:Start()
        end
        net.Gil:Module("Policy"):Set(true)
        net:Advance(5)
        T.equal(net.Olive:Module("Booth"):Request(), "checking")
        net:Advance(4.5)
        net.Olive:Module("Booth"):Play(1)
        net:Advance(8)
        return net, apps
    end

    T.it("asks for a link from its time; the DJ sees it, and queues it to begin there", function()
        local net, apps = guild()
        net.Mo:Slash("request https://soundcloud.com/domdolla/sydney#t=42:10")
        net:Advance(2)
        answer(apps.Mo, 293, "Sydney")
        net:Advance(2)
        T.truthy(net.Mo:Said("Request sent: Sydney (starts at 42:10). Olive Officer will answer it."))
        T.equal(net.Mo:LastSent("R").offset, 2530)
        T.truthy(net.Olive:Said("Song request from Mo Member: Sydney (starts at 42:10)"))
        local request = net.Olive:Module("Requests"):GetPending()[1]
        T.same({ request.title, request.offset }, { "Sydney", 2530 })

        T.truthy(net.Olive.ns.SlashCommands.AnswerRequest("Mo-Member", "queued"))
        net:Advance(1)
        local booth = net.Olive:Module("Booth"):GetView()
        T.same({ booth.queue[1].id, booth.queueOffsets[1], booth.queueBy[1] }, { BASE + 293, 2530, "Mo Member" })
        T.equal(net.Olive:LastSent("S").nextOffset, 2530)
        T.equal(net.Pat:Module("Station"):GetView().nextOffset, 2530, "every listener knows where it will begin")
        net:AssertNoErrors()
    end)

    T.it("plays a request next from its time, and asks plainly for a link without one", function()
        local net, apps = guild()
        net.Olive:Module("Booth"):Enqueue(2)
        net.Mo:Slash("request https://soundcloud.com/domdolla/sydney#t=42:10")
        net:Advance(2)
        answer(apps.Mo, 293, "Sydney")
        net.Pat:Slash("request https://soundcloud.com/domdolla/other")
        net:Advance(2)
        answer(apps.Pat, 294, "Other")
        net:Advance(2)
        local plain = net.Pat:Sent("R")
        T.falsy(plain[#plain].text:find(";;"), "no field for a beginning: " .. plain[#plain].text)
        T.truthy(net.Olive.ns.SlashCommands.AnswerRequest("Mo-Member", "next"))
        T.truthy(net.Olive.ns.SlashCommands.AnswerRequest("Pat-Plain", "queued"))
        net:Advance(1)
        local booth = net.Olive:Module("Booth"):GetView()
        T.same(
            { booth.queue[1].id, booth.queueOffsets[1], booth.queue[3].id, booth.queueOffsets[3] },
            { BASE + 293, 2530, BASE + 294, nil }
        )
        net:AssertNoErrors()
    end)

    T.it("shows a request's time on My station, and the queued song's in the queue and Up next", function()
        local ctx = dj()
        local Comm = ctx:Module("Comm")
        ctx:Module("Booth"):Play(1)
        ctx.wow:AddGuildMember({ name = "Mo", realm = "Member" }, 3)
        ctx:Module("Roster"):ScanRoster()
        ctx.ns.UI:ShowPage("dj")
        ctx.wow:Advance(0.2)
        local box = ctx.ns.UI.window.pages.dj.upnext
        ctx:AddonMessage(
            { name = "Mo", realm = "Member" },
            Comm.Encode("R", {
                station = ctx:Module("Booth").station,
                req = 1,
                track = BASE + 293,
                duration = 7200,
                title = "Sydney",
                artist = "Dom",
                offset = 2530,
            })
        )
        ctx.wow:Advance(0.5)
        T.contains(box.requests.rows[1].title:GetText(), "starts at 42:10")
        T.contains(box.requests.rows[1].title:GetText(), "from Mo Member")
        box.requests.rows[1].add:Click()
        ctx.wow:Advance(0.5)
        T.contains(box.list.rows[1].title:GetText(), "starts at 42:10")
        T.contains(box.next:GetText(), "starts at 42:10")
        ctx.ns.UI:ShowPage("now")
        ctx.wow:Advance(0.2)
        T.contains(ctx.ns.UI.window.pages.now.upnext.next:GetText(), "starts at 42:10")
        ctx:AssertNoErrors()
    end)

    T.it("a co-DJ sends a link from its time; the host queues it there and tells the crew", function()
        local net, apps = guild()
        T.truthy(net.Olive.ns.SlashCommands.SetCoDJ("Mo-Member"))
        T.truthy(net.Olive.ns.SlashCommands.SetCoDJ("Pat-Plain"))
        net:Advance(1)
        net.Olive:Module("Booth"):Enqueue(2) -- announced next: the co-DJ's songs follow it
        net.Mo:Slash("sc queue https://soundcloud.com/domdolla/sydney#t=42:10")
        net:Advance(2)
        answer(apps.Mo, 293, "Sydney")
        net:Advance(3)
        T.truthy(net.Mo:Said("Sent to Olive Officer: Sydney (starts at 42:10)"))
        T.truthy(net.Olive:Said("Mo Member, a co-DJ, queued Sydney (starts at 42:10)."))
        local booth = net.Olive:Module("Booth"):GetView()
        T.same({ booth.queue[2].id, booth.queueOffsets[2] }, { BASE + 293, 2530 })
        -- The other co-DJ hears of it with the queue.
        local upnext = net.Pat:Module("Station"):GetSession().upnext
        T.same(upnext, { { track = BASE + 293, duration = 7200, offset = 2530 } })
        local sent = net.Olive:Sent("U")
        T.truthy(sent[#sent].text:find(";1:2530$"), sent[#sent].text)
        -- And sees it on My station.
        net.Pat.ns.UI:ShowPage("dj")
        net:Advance(0.5)
        T.contains(net.Pat.ns.UI.window.pages.dj.upnext.list.rows[1].title:GetText(), "starts at 42:10")
        net:AssertNoErrors()
    end)

    T.it("keeps every beginning through a takeover: the song announced and the queue behind it", function()
        local net = guild()
        local Library = net.Olive:Module("Library")
        local set = assert(Library:AddRemote(111, "Sydney Set", "Dom", 7200))
        local other = assert(Library:AddRemote(222, "Other Set", "Dom", 3600))
        T.truthy(net.Olive.ns.SlashCommands.SetCoDJ("Mo-Member"))
        net:Advance(1)
        local Booth = net.Olive:Module("Booth")
        Booth:Enqueue(set.id, 2530) -- announced next
        Booth:Enqueue(other.id, 600) -- queued behind it
        net:Advance(5)
        local before = Booth:Snapshot()
        T.same({ before.next, before.nextOffset }, { set.id, 2530 })
        Booth:GoOffAir()
        net:Advance(3)
        local Mine = net.Mo:Module("Booth")
        T.truthy(Mine:IsOnAir(), "Mo took it over")
        local after = Mine:Snapshot()
        T.same(
            { after.next, after.nextOffset, after.nextStartAt, after.nextDuration },
            { set.id, 2530, before.nextStartAt, before.nextDuration },
            "the song announced, as it was announced"
        )
        local view = Mine:GetView()
        T.same({ view.queue[1].id, view.queueOffsets[1] }, { other.id, 600 })
        -- The set begins where it was to begin, under its new host.
        net:Advance(after.nextStartAt - now(net.Mo) + 1)
        local state = net.Mo:LastSent("S")
        T.same({ state.track, state.offset, state.nextOffset }, { set.id, 2530, 600 })
        net:AssertNoErrors()
    end)

    T.it("an older host plays a request from its start: it does not read the field", function()
        local ctx = dj()
        ctx:Module("Booth"):Play(1)
        ctx.wow:AddGuildMember({ name = "Mo", realm = "Member" }, 3)
        ctx:Module("Roster"):ScanRoster()
        -- What a 0.8 copy makes of the longer message is what this one makes
        -- of the message without the field.
        local text = ctx:Module("Comm").Encode("R", {
            station = ctx:Module("Booth").station,
            req = 1,
            track = BASE + 293,
            duration = 7200,
            title = "Sydney",
            artist = "Dom",
            offset = 2530,
        })
        ctx:AddonMessage({ name = "Mo", realm = "Member" }, (text:gsub(";;2530$", "")))
        ctx.wow:Advance(0.5)
        T.truthy(ctx:Module("Requests"):Answer("Mo-Member", "queued"))
        T.isNil(ctx:Module("Booth"):GetView().queueOffsets[1])
        ctx:AssertNoErrors()
    end)
end)

T.describe("Start times: the Music page", function()
    local function open(ctx, page)
        ctx.ns.UI:ShowPage(page)
        ctx.wow:Advance(0.2)
        return ctx.ns.UI.window.pages[page]
    end

    T.it("says that it read the time in a link, and plays the link from there", function()
        local ctx, tracks = dj({ helpers = true })
        local app = App.new(ctx.wow)
        app:Start()
        ctx.wow:Advance(5)
        ctx:Module("Booth"):Play(tracks.b.id)
        local page = open(ctx, "music")
        page.find:SetText("https://soundcloud.com/domdolla/sydney")
        ctx.wow:Advance(0.2)
        T.falsy(page.strip.text:GetText():find("starts at", 1, true), "a link without a time says nothing of one")
        page.find:SetText("https://soundcloud.com/domdolla/sydney#t=42:10")
        ctx.wow:Advance(0.2)
        T.contains(page.strip.text:GetText(), "This link starts at")
        T.contains(page.strip.text:GetText(), "42:10")
        page.queue:Click()
        ctx.wow:Advance(2)
        answer(app, 293, "Sydney")
        ctx.wow:Advance(3)
        T.contains(page.strip.text:GetText(), "Queued: Sydney (starts at 42:10)")
        T.equal(ctx:Module("Booth"):GetView().queueOffsets[1], 2530)
        local station = open(ctx, "dj")
        T.contains(station.upnext.next:GetText(), "starts at 42:10")
        -- The box's tooltip says that links may carry a time.
        page.find:GetScript("OnEnter")(page.find)
        local lines = table.concat(ctx.env.GameTooltip.__lines, "\n")
        T.contains(lines, "begins at that time")
        page.find:GetScript("OnLeave")(page.find)
        ctx:AssertNoErrors()
    end)

    T.it("says what the app is missing first, when the link cannot be looked up", function()
        local ctx = dj()
        local page = open(ctx, "music")
        page.find:SetText("https://soundcloud.com/domdolla/sydney#t=42:10")
        ctx.wow:Advance(0.2)
        T.falsy(page.strip.text:GetText():find("starts at", 1, true))
        ctx:AssertNoErrors()
    end)
end)

T.describe("Start times: the DJ's box for a time to jump to", function()
    local function open(ctx)
        ctx.ns.UI:ShowPage("now")
        ctx.wow:Advance(0.2)
        return ctx.ns.UI.window.pages.now
    end

    local function enter(box, text)
        box:SetText(text)
        box:GetScript("OnEnterPressed")(box)
    end

    T.it("jumps to the time typed, to the second in a stream", function()
        local ctx, tracks = dj()
        local page = open(ctx)
        T.falsy(page.jump:IsShown(), "nothing is on yet")
        ctx:Module("Booth"):Play(tracks.set.id)
        ctx.wow:Advance(6)
        T.truthy(page.jump:IsShown())
        T.truthy(page.jump.go:IsShown())
        enter(page.jump.box, "42:10")
        T.equal(ctx:LastSent("S").offset, 2530)
        T.truthy(ctx:Said("Jumping to 42:10 for everyone."))
        T.equal(page.jump.box:GetText(), "", "the box empties when it worked")
        ctx.wow:Advance(6)
        enter(page.jump.box, "1:02:03")
        T.equal(ctx:LastSent("S").offset, 3723)
        ctx.wow:Advance(6)
        -- The button does the same as Enter.
        page.jump.box:SetText("95")
        page.jump.go:Click()
        T.equal(ctx:LastSent("S").offset, 95)
        ctx:AssertNoErrors()
    end)

    T.it("says what it could not read, and what is past the end, and changes nothing", function()
        local ctx, tracks = dj()
        local page = open(ctx)
        ctx:Module("Booth"):Play(tracks.b.id) -- 100 s
        ctx.wow:Advance(6)
        local sent = #ctx:Sent("S")
        enter(page.jump.box, "later")
        T.truthy(ctx:Said("Type a time like 42:10 or 1:02:30."))
        T.equal(page.jump.box:GetText(), "later", "left for the player to put right")
        enter(page.jump.box, "1:40")
        T.truthy(ctx:Said("That is past the end of the song, which is 1:40 long."))
        enter(page.jump.box, "5:00")
        T.equal(#ctx:Sent("S"), sent, "no programme went out")
        -- With nothing typed the button leads to the box.
        page.jump.box:SetText("")
        page.jump.go:Click()
        T.truthy(page.jump.box:HasFocus())
        T.equal(#ctx:Sent("S"), sent)
        enter(page.jump.box, "1:39")
        T.equal(ctx:LastSent("S").offset, 99)
        ctx:AssertNoErrors()
    end)

    T.it("jumps a built-in song to the nearest ten seconds, and says so in its tooltip", function()
        local ctx = dj()
        local page = open(ctx)
        ctx:Module("Booth"):Play(1)
        ctx.wow:Advance(6)
        enter(page.jump.box, "0:43")
        T.equal(ctx:LastSent("S").offset, 40)
        T.truthy(ctx:Said("Jumping to 0:40 for everyone."), "says where it really goes")
        page.jump.box:GetScript("OnEnter")(page.jump.box)
        local lines = table.concat(ctx.env.GameTooltip.__lines, "\n")
        T.contains(lines, "Jump to a time")
        T.contains(lines, "nearest ten seconds")
        page.jump.box:GetScript("OnLeave")(page.jump.box)
        page.jump.go:GetScript("OnEnter")(page.jump.go)
        T.contains(table.concat(ctx.env.GameTooltip.__lines, "\n"), "nearest ten seconds")
        page.jump.go:GetScript("OnLeave")(page.jump.go)
        ctx:AssertNoErrors()
    end)

    T.it("is the DJ's alone, goes when the music stops, and makes way for nothing else", function()
        local net = H.Network({
            { name = "Olive", realm = "Officer", rankIndex = 1 },
            { name = "Mo", realm = "Member", rankIndex = 3 },
        })
        T.equal(net.Olive:Module("Booth"):Request(), "checking")
        net:Advance(4.5)
        net.Olive:Module("Booth"):Play(1)
        net:Advance(8)
        local mine, theirs = open(net.Olive), open(net.Mo)
        T.truthy(mine.jump:IsShown())
        T.falsy(mine.vote:IsShown(), "a DJ has no vote to cast: the box stands in its place")
        T.falsy(theirs.jump:IsShown(), "a listener cannot move the song")
        mine.jump.box:SetText("0:3")
        net.Olive:Module("Booth"):Stop()
        net:Advance(1)
        T.falsy(mine.jump:IsShown())
        T.equal(mine.jump.box:GetText(), "", "what was typed goes with the song")
        net:AssertNoErrors()
    end)
end)
