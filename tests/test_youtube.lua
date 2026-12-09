-- YouTube videos (docs/YOUTUBE.md), as the addon sees them: a video's song
-- number, its id travelling beside the number (to the app, and from the DJ to
-- the listeners), and the things a video is kept out of. The app is played
-- by tests/mocks/app.lua.

local T = require("framework")
local H = require("helpers")
local App = require("mocks.app")

local BASE = 1000000000000
local RICK = "dQw4w9WgXcQ" -- song number 1965064667316
local RICK_NUMBER = 1965064667316
local DEMO = "M7lc1UVf-VE" -- song number 1951376167577
local DEMO_NUMBER = 1951376167577
-- App 0.8.0. Flags: signed in (1), sign-in set up (2), carries the global
-- room (4), plays YouTube videos (8).
local HELLO_YOUTUBE = string.char(0x81, 1, 0, 8, 0, 15)
local HELLO_BEFORE = string.char(0x81, 1, 0, 7, 0, 7)

local function hex(text)
    return (text:gsub(".", function(c)
        return string.format("%02x", c:byte())
    end))
end

local function vectors()
    local content = assert(H.ReadFile(H.ROOT .. "/tests/fixtures/bridge_vectors.txt"))
    local map = {}
    for line in content:gmatch("[^\r\n]+") do
        local name, value = line:match("^([%a%.]+)=(%x*)$")
        if name then
            map[name] = value
        end
    end
    return map
end

local function unhex(text)
    return (text:gsub("%x%x", function(pair)
        return string.char(tonumber(pair, 16))
    end))
end

local function str(text)
    return string.char(#text) .. text
end

--- The app's answer about a pasted link: a YouTube video.
local function resolvedVideo(req, video, number, duration, title, channel)
    return string.char(0x83, req, 7)
        .. App.Pack(number - BASE, 6)
        .. App.Pack(duration, 3)
        .. str(title)
        .. str(channel)
        .. str(video)
end

--- An officer with a companion app that plays YouTube videos.
local function withApp(options)
    options = options or {}
    options.helpers = true
    options.player = options.player or { name = "Olive", realm = "Officer", rankIndex = 1 }
    local ctx = H.Boot(options)
    local app = App.new(ctx.wow, { hello = options.hello or HELLO_YOUTUBE })
    app:Start()
    ctx.wow:Advance(5)
    return ctx, app
end

--- A DJ and a listener, each with an app that plays videos.
local function party(fanHello)
    local net = H.Network({
        { name = "Dj", rankIndex = 0, helpers = true },
        { name = "Fan", helpers = true },
    })
    local apps = {
        Dj = App.new(net.Dj.wow, { hello = HELLO_YOUTUBE }),
        Fan = App.new(net.Fan.wow, { hello = fanHello or HELLO_YOUTUBE }),
    }
    apps.Dj:Start()
    apps.Fan:Start()
    net:Advance(5)
    return net, apps
end

--- The videos the app was told (VIDEO messages), as { [track] = video }.
local function told(app)
    local map, count = {}, 0
    for _, message in ipairs(app:Received(0x07)) do
        local track = App.Unpack(message, 2, 6)
        map[track] = message:sub(9, 8 + message:byte(8))
        count = count + 1
    end
    return map, count
end

T.describe("YouTube: a video's song number", function()
    T.it("is the contract's, video for video", function()
        local ctx = H.Boot({ login = false })
        local Util, Library = ctx.ns.Util, ctx:Module("Library")
        local expected = vectors()
        local videos = {
            rick = RICK,
            demo = DEMO,
            lowest = "AAAAAAAAAAA",
            highest = "___________",
            marks = "-_-_-_-_-_-",
            zoo = "jNQXAC9IVRw",
            wrap = "aaaaaaaaaab",
        }
        for name, video in pairs(videos) do
            local number = assert(Util.YouTubeNumber(video), video)
            T.equal(hex(App.Pack(number - BASE, 6)), expected["youtube.track." .. name], video)
            T.truthy(Library.IsYouTubeId(number), video)
            T.truthy(Library.IsRemoteId(number), "played by the app, as a SoundCloud track is")
            T.truthy(Library.IsVideoOf(video, number))
        end
        T.equal(Util.YouTubeNumber(RICK), RICK_NUMBER)
        T.equal(Library.YouTubeNumber(DEMO), DEMO_NUMBER)
        T.equal(Util.YouTubeNumber("AAAAAAAAAAA"), ctx.ns.Constants.YOUTUBE_BASE)
    end)

    T.it("is given to nothing but a video's id", function()
        local ctx = H.Boot({ login = false })
        local Util, Library = ctx.ns.Util, ctx:Module("Library")
        for _, bad in ipairs({
            "",
            "dQw4w9WgXc",
            "dQw4w9WgXcQQ",
            "dQw4w9WgXc!",
            "dQw4w9 gXcQ",
            "dQw4w9WgXc;",
            12345678901,
        }) do
            T.isNil(Util.YouTubeNumber(bad), tostring(bad))
            T.falsy(Util.IsVideoId(bad), tostring(bad))
        end
        T.isNil(Util.YouTubeNumber(nil))
        T.falsy(Library.IsYouTubeId(BASE + 293), "a SoundCloud track is no video")
        T.falsy(Library.IsYouTubeId(3))
        T.falsy(Library.IsVideoOf(RICK, DEMO_NUMBER), "a number stands for its own video only")
        T.falsy(Library.IsVideoOf(nil, RICK_NUMBER))
    end)
end)

T.describe("YouTube: saved videos", function()
    T.it("saves a video with its id, and keeps it between sessions", function()
        local ctx = H.Boot()
        local Library = ctx:Module("Library")
        local track = assert(Library:AddRemote(RICK_NUMBER - BASE, "Never Gonna Give You Up", "Rick Astley", 213, RICK))
        T.same(
            { track.id, track.remote, track.video, track.title, track.seconds },
            { RICK_NUMBER, true, RICK, "Never Gonna Give You Up", 213 }
        )
        T.equal(Library:VideoOf(RICK_NUMBER), RICK)
        T.same({ Library:AddRemote(RICK_NUMBER - BASE, "No id", "", 213) }, { nil, "invalid" })
        T.same({ Library:AddRemote(RICK_NUMBER - BASE, "Another's id", "", 213, DEMO) }, { nil, "invalid" })
        -- A SoundCloud track never gets one.
        local other = assert(Library:AddRemote(293, "Flickermood", "Forss", 213, RICK))
        T.isNil(other.video)
        local again = H.Boot({ saved = ctx:DB() })
        local list = again:Module("Library"):List()
        T.same({ list[4].video, list[4].title, list[5].video }, { RICK, "Never Gonna Give You Up", nil })
    end)

    T.it("drops a saved video whose id is not its number's", function()
        local ctx = H.Boot({
            saved = {
                schema = 2,
                crate = {
                    { id = RICK_NUMBER - BASE, title = "Good", artist = "", duration = 213, video = RICK },
                    { id = DEMO_NUMBER - BASE, title = "Wrong id", artist = "", duration = 100, video = RICK },
                    { id = DEMO_NUMBER - BASE + 1, title = "No id", artist = "", duration = 100 },
                    { id = 293, title = "SoundCloud", artist = "", duration = 100 },
                },
            },
        })
        local titles = {}
        for _, track in ipairs(ctx:Module("Library"):List()) do
            if track.remote then
                titles[#titles + 1] = track.title
            end
        end
        T.same(titles, { "Good", "SoundCloud" })
    end)
end)

T.describe("YouTube: the app", function()
    T.it("reads the contract's bytes, and sends them", function()
        local expected = vectors()
        local ctx, app = withApp({ hello = unhex(expected["msg.down.hello.youtube"]) })
        local Companion = ctx:Module("Companion")
        T.truthy(Companion:GetView().playsYouTube)
        -- RESOLVED, a video.
        local got
        T.truthy(Companion:Resolve("https://youtu.be/" .. RICK, function(ok, result)
            got = { ok, result }
        end))
        ctx.wow:Advance(2)
        local ask = assert(app:Last(0x04))
        T.equal(ask:sub(3), "https://youtu.be/" .. RICK)
        local answer = unhex(expected["msg.down.resolved.video"])
        app:Send(answer:sub(1, 1) .. ask:sub(2, 2) .. answer:sub(3))
        ctx.wow:Advance(3)
        T.truthy(got and got[1])
        T.same(
            { got[2].kind, got[2].scId, got[2].duration, got[2].title, got[2].artist, got[2].video },
            { "track", RICK_NUMBER - BASE, 213, "Never Gonna Give You Up", "Rick Astley", RICK }
        )
        -- RESOLVED, a video that cannot be played outside YouTube.
        got = nil
        Companion:Resolve("https://www.youtube.com/watch?v=" .. DEMO, function(ok, result)
            got = { ok, result }
        end)
        ctx.wow:Advance(2)
        local refusal = unhex(expected["msg.down.resolved.unplayable"])
        app:Send(refusal:sub(1, 1) .. app:Last(0x04):sub(2, 2) .. refusal:sub(3))
        ctx.wow:Advance(3)
        T.same(got, { false, "unplayable" })
        -- VIDEO, when the app is asked to show the video's page.
        ctx:Module("Library"):AddRemote(RICK_NUMBER - BASE, "Never Gonna Give You Up", "Rick Astley", 213, RICK)
        T.truthy(Companion:Open(RICK_NUMBER))
        ctx.wow:Advance(2)
        T.equal(hex(assert(app:Last(0x07))), expected["msg.up.video"])
        T.equal(App.Unpack(assert(app:Last(0x05)), 2, 6), RICK_NUMBER - BASE)
        -- RESOLVED, a playlist, and its videos (ITEMS, a Y line).
        got = nil
        Companion:Resolve(
            "https://www.youtube.com/playlist?list=PLx0sYbCqOb8TBPRdmBHs5Iftvv9TPboYG",
            function(ok, result)
                got = { ok, result }
            end
        )
        ctx.wow:Advance(2)
        local req = app:Last(0x04):sub(2, 2)
        local list, items = unhex(expected["msg.down.resolved.list"]), unhex(expected["msg.down.items.video"])
        app:Send(list:sub(1, 1) .. req .. list:sub(3))
        app:Send(items:sub(1, 1) .. req .. items:sub(3))
        ctx.wow:Advance(3)
        T.truthy(got and got[1])
        T.same(
            { got[2].kind, got[2].title, got[2].source, #got[2].tracks },
            { "playlist", "Boss fights", "youtube:PLx0sYbCqOb8TBPRdmBHs5Iftvv9TPboYG", 1 }
        )
        local video = got[2].tracks[1]
        T.same(
            { video.scId, video.video, video.duration, video.access, video.title, video.artist },
            { RICK_NUMBER - BASE, RICK, 213, "playable", "Never Gonna Give You Up", "Rick Astley" }
        )
        ctx:AssertNoErrors()
    end)

    T.it("believes a video only for its own number", function()
        local ctx, app = withApp()
        local got
        ctx:Module("Companion"):Resolve("https://youtu.be/" .. RICK, function(ok, result)
            got = { ok, result }
        end)
        ctx.wow:Advance(2)
        local req = app:Last(0x04):byte(2)
        app:Send(resolvedVideo(req, RICK, DEMO_NUMBER, 213, "Never Gonna Give You Up", "Rick Astley"))
        ctx.wow:Advance(3)
        T.same(got, { false, "failed" })
        ctx:AssertNoErrors()
    end)

    T.it("does not ask an app from before videos, and says why", function()
        local ctx, app = withApp({ hello = HELLO_BEFORE })
        T.falsy(ctx:Module("Companion"):GetView().playsYouTube)
        ctx:Slash("sc save https://www.youtube.com/watch?v=" .. RICK)
        ctx.wow:Advance(2)
        T.isNil(app:Last(0x04), "the app is not asked")
        T.truthy(ctx:Said("too old to play YouTube videos"))
        -- A SoundCloud link is asked about as before.
        ctx:Slash("sc save https://soundcloud.com/forss/flickermood")
        ctx.wow:Advance(2)
        T.truthy(app:Last(0x04))
        ctx:AssertNoErrors()
    end)

    T.it("saves a pasted video and plays it, telling the app which video the number is", function()
        local ctx, app = withApp()
        ctx.ns.UI:ShowPage("music")
        ctx.wow:Advance(0.2)
        local page = ctx.ns.UI.window.pages.music
        page.find:SetText("youtu.be/" .. RICK)
        T.truthy(page.save:IsShown(), "a YouTube address is a link, with or without https")
        T.falsy(page.searchButton:IsShown())
        page.save:Click()
        ctx.wow:Advance(2)
        local req = assert(app:Last(0x04)):byte(2)
        app:Send(resolvedVideo(req, RICK, RICK_NUMBER, 213, "Never Gonna Give You Up", "Rick Astley"))
        ctx.wow:Advance(3)
        T.truthy(ctx:Said("Saved: Never Gonna Give You Up"))
        local Library = ctx:Module("Library")
        T.equal(Library:Get(RICK_NUMBER).video, RICK)
        T.contains(page.list.rows[4].title:GetText(), "YT", "marked as a video among the songs")

        ctx:Module("Booth"):Request()
        ctx.wow:Advance(5)
        ctx:ClearSent()
        T.truthy(ctx:Module("Booth"):Play(RICK_NUMBER))
        ctx.wow:Advance(8)
        local map, count = told(app)
        T.equal(map[RICK_NUMBER - BASE], RICK)
        T.equal(count, 1, "once is enough for an app session")
        local state = App.ReadState(app:Last(0x03))
        T.equal(state.current and state.current.track, RICK_NUMBER - BASE)
        -- The room is told the title and the video.
        local named = assert(ctx:LastSent("T"))
        T.same({ named.track, named.title, named.video }, { RICK_NUMBER, "Never Gonna Give You Up", RICK })
        -- A new app session knows nothing: it is told again.
        app:Stop()
        ctx.wow:Advance(50)
        local second = App.new(ctx.wow, { hello = HELLO_YOUTUBE })
        second:Start()
        ctx.wow:Advance(8)
        T.equal(select(2, told(second)), 1)
        T.equal(App.ReadState(second:Last(0x03)).current.track, RICK_NUMBER - BASE)
        ctx:AssertNoErrors()
    end)
end)

T.describe("YouTube: from the DJ to the listeners", function()
    local function djPlays(net, number, video, title)
        local Library = net.Dj:Module("Library")
        assert(Library:AddRemote(number - BASE, title, "Channel", 200, video))
        if not net.Dj:Module("Booth"):IsOnAir() then
            net.Dj:Module("Booth"):Request()
            net:Advance(5)
        end
        T.truthy(net.Dj:Module("Booth"):Play(number))
        net:Advance(8)
    end

    T.it("a listener's app is told the video, and plays it in step with the DJ's", function()
        local net, apps = party()
        djPlays(net, RICK_NUMBER, RICK, "Never Gonna Give You Up")
        T.equal(told(apps.Fan)[RICK_NUMBER - BASE], RICK, "the listener's copy heard the id from the DJ")
        local dj = App.ReadState(apps.Dj:Last(0x03)).current
        local fan = App.ReadState(apps.Fan:Last(0x03)).current
        T.same(fan, dj)
        T.equal(fan.track, RICK_NUMBER - BASE)
        local view = net.Fan:Module("Station"):GetView()
        T.same({ view.status, view.track.title }, { "playing", "Never Gonna Give You Up" })
        T.equal(net.Fan:Module("Library"):VideoOf(RICK_NUMBER), RICK)
        net:AssertNoErrors()
    end)

    T.it("a video that is up next is said too, before it starts", function()
        local net, apps = party()
        local Library = net.Dj:Module("Library")
        assert(Library:AddRemote(DEMO_NUMBER - BASE, "Player demo", "Developers", 300, DEMO))
        djPlays(net, RICK_NUMBER, RICK, "Never Gonna Give You Up")
        net.Dj:ClearSent()
        T.truthy(net.Dj:Module("Booth"):Enqueue(DEMO_NUMBER))
        net:Advance(8)
        local videos = {}
        for _, message in ipairs(net.Dj:Sent("T")) do
            videos[assert(net.Dj:Module("Comm").Decode(message.text)).video] = true
        end
        T.truthy(videos[RICK] and videos[DEMO], "both the song on and the song after")
        local map = told(apps.Fan)
        T.equal(map[DEMO_NUMBER - BASE], DEMO)
        local state = App.ReadState(apps.Fan:Last(0x03))
        T.equal(state.next and state.next.track, DEMO_NUMBER - BASE)
        net:AssertNoErrors()
    end)

    T.it("without the id a listener's app is told nothing, and the id is believed only for its number", function()
        local ctx, app = withApp({ player = { name = "Pat", realm = "Plain", rankIndex = 3 } })
        local DJ = { name = "Dee", realm = "Jay" }
        ctx.wow:AddGuildMember(DJ, 1)
        ctx:Module("Roster"):ScanRoster()
        local t = math.floor(ctx.wow.time)
        ctx:AddonMessage(DJ, ctx:StateText({ station = t, track = RICK_NUMBER, startAt = t + 2, duration = 213 }))
        ctx.wow:Advance(5)
        T.equal(select(2, told(app)), 0)
        T.isNil(App.ReadState(app:Last(0x03)).current, "the app cannot play what it has no id for")
        T.same(
            { ctx:Module("Station"):GetView().status, ctx:Module("Station"):GetView().note },
            { "refused", "novideo" }
        )
        -- An older copy's TRACK: a title, no id.
        ctx:AddonMessage(DJ, "2;T;" .. t .. ";" .. RICK_NUMBER .. ";Never Gonna Give You Up;Rick Astley")
        ctx.wow:Advance(2)
        T.equal(ctx:Module("Station"):GetView().track.title, "Never Gonna Give You Up")
        T.isNil(App.ReadState(app:Last(0x03)).current)
        -- Somebody else's id for this number: refused whole.
        ctx:AddonMessage(DJ, "2;T;" .. t .. ";" .. RICK_NUMBER .. ";Fake;Faker;" .. DEMO)
        ctx.wow:Advance(2)
        T.isNil(ctx:Module("Library"):VideoOf(RICK_NUMBER))
        T.equal(ctx:Module("Station"):GetView().track.title, "Never Gonna Give You Up")
        -- The id that is this number's.
        ctx:AddonMessage(DJ, "2;T;" .. t .. ";" .. RICK_NUMBER .. ";Never Gonna Give You Up;Rick Astley;" .. RICK)
        ctx.wow:Advance(2)
        T.equal(told(app)[RICK_NUMBER - BASE], RICK)
        T.equal(App.ReadState(app:Last(0x03)).current.track, RICK_NUMBER - BASE)
        local view = ctx:Module("Station"):GetView()
        T.same({ view.status, view.note, view.youtube }, { "playing", nil, true })
        -- The app says why a video does not play: the window was closed (5),
        -- or YouTube will not play it here (2).
        ctx.ns.UI:ShowPage("now")
        ctx.wow:Advance(0.6)
        local card = ctx.ns.UI.window.pages.now.now
        T.contains(card.hint:GetText(), "video window, which may be behind the game")
        app:Send(string.char(0x82, 4) .. App.Pack(RICK_NUMBER - BASE, 6) .. string.char(5, 3))
        ctx.wow:Advance(1)
        T.equal(ctx:Module("Station"):GetView().note, "closed")
        T.contains(card.hint:GetText(), "The video window was closed")
        app:Send(string.char(0x82, 4) .. App.Pack(RICK_NUMBER - BASE, 6) .. string.char(2, 3))
        ctx.wow:Advance(1)
        T.equal(ctx:Module("Station"):GetView().note, "unavailable")
        T.equal(card.hint:GetText(), "YouTube will not play this video here.")
        ctx:AssertNoErrors()
    end)

    T.it("a message without a video is byte for byte what it was", function()
        local ctx = H.Boot({ login = false })
        local Comm = ctx:Module("Comm")
        local plain =
            Comm.Encode("T", { station = 1796000000, track = BASE + 293, title = "Flickermood", artist = "Forss" })
        T.equal(plain, "2;T;1796000000;1000000000293;Flickermood;Forss")
        local video = Comm.Encode("T", {
            station = 1796000000,
            track = RICK_NUMBER,
            title = "Never Gonna Give You Up",
            artist = "Rick Astley",
            video = RICK,
        })
        T.equal(video, "2;T;1796000000;1965064667316;Never Gonna Give You Up;Rick Astley;" .. RICK)
        T.equal(Comm.Decode(video).video, RICK)
        T.equal(Comm.Decode(plain).video, "")
        T.isNil(Comm.Encode("T", { station = 1, track = RICK_NUMBER, title = "x", artist = "", video = "not a video" }))
        -- An empty artist before a video stays in its place.
        local bare =
            Comm.Encode("T", { station = 1796000000, track = RICK_NUMBER, title = "x", artist = "", video = RICK })
        T.equal(bare, "2;T;1796000000;1965064667316;x;;" .. RICK)
        -- Messages that end in a field a reader needs keep it, empty or not.
        T.equal(Comm.Encode("F", { station = 1796000000, mode = 0, tracks = "" }), "2;F;1796000000;0;")
    end)
end)

T.describe("YouTube: what a video is kept out of", function()
    T.it("no crossfade into or out of a video", function()
        local ctx = withApp()
        local Library, Booth = ctx:Module("Library"), ctx:Module("Booth")
        local video = assert(Library:AddRemote(RICK_NUMBER - BASE, "Video", "", 200, RICK))
        local first = assert(Library:AddRemote(293, "One", "", 200))
        local second = assert(Library:AddRemote(294, "Two", "", 200))
        ctx.ns.Settings:Set("crossfade", 8)
        ctx.ns.Settings:Set("songGap", 2)
        Booth:Request()
        ctx.wow:Advance(5)
        local function gapAfter(now, after)
            Booth:ClearQueue()
            Booth:Play(now.id)
            Booth:Enqueue(after.id)
            local state = Booth:Snapshot()
            T.same({ state.track, state.next }, { now.id, after.id })
            return state.nextStartAt - (state.startAt + state.duration)
        end
        T.equal(gapAfter(first, second), -8, "two SoundCloud tracks overlap")
        T.equal(gapAfter(first, video), 2, "into a video: the pause")
        T.equal(gapAfter(video, second), 2, "out of a video: the pause")
        ctx:AssertNoErrors()
    end)
end)

T.describe("YouTube: fight music", function()
    --- The DJ is on air with a fight playlist of one video and one
    --- SoundCloud track; the Fan listens.
    local function fight(fanHello)
        local net, apps = party(fanHello)
        local Library = net.Dj:Module("Library")
        local video = assert(Library:AddRemote(RICK_NUMBER - BASE, "Boss Video", "Channel", 200, RICK))
        local track = assert(Library:AddRemote(293, "Boss Theme", "", 90))
        local playlist = assert(Library:SavePlaylist("Bosses", { video, track }))
        net.Dj:Module("Booth"):Request()
        net:Advance(5)
        net.Dj:Module("Booth"):Play(1)
        net.Dj.ns.Settings:Set("fightPlaylist", playlist.id)
        net.Dj.ns.Settings:Set("fightMode", "boss")
        net:Advance(8)
        return net, apps
    end

    T.it("the host names its fight videos, so that a listener's app can play them in a fight", function()
        local net, apps = fight()
        local mode, songs = net.Dj:Module("Fight"):Own()
        T.equal(mode, 1)
        T.equal(#songs, 2, "videos are part of fight music")
        T.equal(net.Fan:Module("Library"):VideoOf(RICK_NUMBER), RICK, "said with the FIGHT, before any fight")
        -- Whichever of the two the fight begins with, the video's turn comes
        -- within the round: the app is told it, and plays it.
        net.Fan.wow:Fire("ENCOUNTER_START")
        local active = assert(net.Fan:Module("Fight").active)
        T.equal(#active.songs, 2)
        local seen = false
        for _ = 1, 60 do
            net:Advance(5)
            local state = App.ReadState(apps.Fan:Last(0x03))
            if state.current and state.current.track == RICK_NUMBER - BASE then
                seen = true
                break
            end
        end
        T.truthy(seen, "the fight video reached the listener's app")
        T.equal(told(apps.Fan)[RICK_NUMBER - BASE], RICK)
        net:AssertNoErrors()
    end)

    T.it("a listener whose app is from before videos fights to the rest of the playlist", function()
        local net = fight(HELLO_BEFORE)
        net.Fan.wow:Fire("ENCOUNTER_START")
        local active = assert(net.Fan:Module("Fight").active)
        T.equal(#active.songs, 1)
        T.equal(active.songs[1].track, BASE + 293)
        net:AssertNoErrors()
    end)

    T.it("does not name the same videos again with every FIGHT", function()
        local net = fight()
        local function named()
            local count = 0
            for _, message in ipairs(net.Dj:Sent("T")) do
                if assert(net.Dj:Module("Comm").Decode(message.text)).video == RICK then
                    count = count + 1
                end
            end
            return count
        end
        local before = named()
        T.truthy(before >= 1)
        net.Dj:Module("Fight"):Send()
        net.Dj:Module("Fight"):Send()
        net:Advance(3)
        T.equal(named(), before, "within twenty seconds: said already")
        net:Advance(20)
        net.Dj:Module("Fight"):Send()
        net:Advance(3)
        T.equal(named(), before + 1, "later, for whoever came since")
        net:AssertNoErrors()
    end)
end)

T.describe("YouTube: a pasted playlist", function()
    local LIST = "PLx0sYbCqOb8TBPRdmBHs5Iftvv9TPboYG"

    local function resolvedList(req, title, owner, list)
        return string.char(0x83, req, 9) .. App.Pack(0, 6) .. App.Pack(0, 3) .. str(title) .. str(owner) .. str(list)
    end

    local function line(video, duration, access, title, channel)
        return table.concat({ "Y", video, duration, access, title, channel }, "\t") .. "\n"
    end

    T.it("is saved as a playlist of videos, arriving in parts, and known again by its own id", function()
        local ctx, app = withApp()
        ctx.ns.UI:ShowPage("music")
        ctx.wow:Advance(0.2)
        local page = ctx.ns.UI.window.pages.music
        page.find:SetText("https://www.youtube.com/playlist?list=" .. LIST)
        page.save:Click()
        T.equal(page.strip.text:GetText(), "Looking that link up...")
        ctx.wow:Advance(2)
        local req = assert(app:Last(0x04)):byte(2)
        app:Send(resolvedList(req, "Boss fights", "Somebody", LIST))
        -- The first part comes late, and the rest later still: more than
        -- the fifteen seconds a silent app is given, in all.
        ctx.wow:Advance(10)
        app:Send(string.char(0x86, req, 3) .. line(RICK, 213, 0, "Never Gonna Give You Up", "Rick Astley"))
        ctx.wow:Advance(3)
        T.equal(page.strip.text:GetText(), "Looking that link up: 1 found so far...")
        ctx.wow:Advance(9)
        T.falsy(ctx:Said("did not answer in time"), "each part is a sign of life")
        app:Send(
            string.char(0x86, req, 0)
                .. line(DEMO, 1344, 0, "Player demo", "Developers")
                .. line("jNQXAC9IVRw", 1, 2, "", "")
                .. line("too-short", 10, 0, "Junk", "")
        )
        ctx.wow:Advance(3)
        T.truthy(ctx:Said("Saved 2 track(s) as the playlist Boss fights."))
        T.truthy(ctx:Said("1 track(s) were left out"))
        local saved = ctx:DB().scPlaylists[1]
        T.equal(saved.source, "youtube:" .. LIST)
        T.same(saved.tracks, { RICK_NUMBER - BASE, DEMO_NUMBER - BASE })
        local Library = ctx:Module("Library")
        T.equal(Library:Get(DEMO_NUMBER).video, DEMO)
        T.equal(Library:Get(DEMO_NUMBER).seconds, 1344)
        -- Another playlist is another playlist, though the link looks alike.
        page.find:SetText("https://www.youtube.com/playlist?list=PLother000000")
        page.save:Click()
        ctx.wow:Advance(2)
        req = app:Last(0x04):byte(2)
        app:Send(resolvedList(req, "", "Somebody", "PLother000000"))
        app:Send(string.char(0x86, req, 0) .. line("9bZkp7q19f0", 252, 0, "Another", "Channel"))
        ctx.wow:Advance(3)
        T.equal(#ctx:DB().scPlaylists, 2)
        T.equal(ctx:DB().scPlaylists[2].name, "YouTube playlist", "one YouTube gave no name for")
        -- The first one again: brought up to date, not listed twice.
        page.find:SetText("https://www.youtube.com/playlist?list=" .. LIST)
        page.save:Click()
        ctx.wow:Advance(2)
        req = app:Last(0x04):byte(2)
        app:Send(resolvedList(req, "Boss fights", "Somebody", LIST))
        app:Send(string.char(0x86, req, 0) .. line(RICK, 213, 0, "Never Gonna Give You Up", "Rick Astley"))
        ctx.wow:Advance(3)
        T.equal(#ctx:DB().scPlaylists, 2)
        T.same(ctx:DB().scPlaylists[1].tracks, { RICK_NUMBER - BASE })
        ctx:AssertNoErrors()
    end)

    T.it("is given up when the app falls silent partway, and refused with a list id that is none", function()
        local ctx, app = withApp()
        local got
        ctx:Module("Companion"):Resolve("https://www.youtube.com/playlist?list=" .. LIST, function(ok, result)
            got = { ok, result }
        end)
        ctx.wow:Advance(2)
        local req = app:Last(0x04):byte(2)
        app:Send(resolvedList(req, "Boss fights", "Somebody", LIST))
        app:Send(string.char(0x86, req, 3) .. line(RICK, 213, 0, "Never Gonna Give You Up", "Rick Astley"))
        -- A part with nothing in it is the app saying it is still at it.
        ctx.wow:Advance(12)
        app:Send(string.char(0x86, req, 3))
        ctx.wow:Advance(12)
        T.isNil(got, "kept waiting: the app spoke")
        ctx.wow:Advance(5)
        T.same(got, { false, "timeout" })
        got = nil
        ctx:Module("Companion"):Resolve("https://www.youtube.com/playlist?list=" .. LIST, function(ok, result)
            got = { ok, result }
        end)
        ctx.wow:Advance(2)
        app:Send(resolvedList(app:Last(0x04):byte(2), "Boss fights", "Somebody", "bad list;id"))
        ctx.wow:Advance(3)
        T.same(got, { false, "failed" })
        ctx:AssertNoErrors()
    end)
end)

T.describe("YouTube: requests", function()
    T.it("a listener asks for a video with its id, and the DJ's copy can then play it", function()
        local net, apps = party()
        net.Dj:Module("Booth"):Request()
        net:Advance(5)
        net.Dj:Module("Booth"):Play(1)
        net:Advance(8)
        local fan = net.Fan
        local saved = assert(
            fan:Module("Library"):AddRemote(RICK_NUMBER - BASE, "Never Gonna Give You Up", "Rick Astley", 213, RICK)
        )
        T.truthy(fan.ns.SlashCommands.RequestTrack(saved))
        net:Advance(3)
        local sent = assert(fan:LastSent("R"))
        T.same({ sent.track, sent.video, sent.title }, { RICK_NUMBER, RICK, "Never Gonna Give You Up" })
        local pending = net.Dj:Module("Requests"):GetPending()
        T.equal(#pending, 1)
        T.equal(pending[1].video, RICK)
        T.truthy(net.Dj.ns.SlashCommands.AnswerRequest(pending[1].key, "queued"))
        local entry = assert(net.Dj:Module("Library"):Get(RICK_NUMBER))
        T.equal(entry.video, RICK)
        T.equal(net.Dj:Module("Booth"):GetView().queue[1].id, RICK_NUMBER)
        T.truthy(apps)
        net:AssertNoErrors()
    end)

    T.it("a video asked for without its id cannot be put on", function()
        local net = party()
        net.Dj:Module("Booth"):Request()
        net:Advance(5)
        net.Dj:Module("Booth"):Play(1)
        net:Advance(8)
        -- As an older copy would ask: the number, and no id.
        net.Fan:Module("Comm"):SendRequest({
            station = net.Dj:Module("Booth").station,
            req = 1,
            track = RICK_NUMBER,
            duration = 213,
            title = "Never Gonna Give You Up",
            artist = "Rick Astley",
        }, "guild")
        net:Advance(3)
        local pending = net.Dj:Module("Requests"):GetPending()
        T.equal(#pending, 1)
        T.falsy(net.Dj.ns.SlashCommands.AnswerRequest(pending[1].key, "queued"))
        T.isNil(net.Dj:Module("Library"):Get(RICK_NUMBER))
        -- And a listener's copy does not send one it has no id for.
        T.same({
            net.Fan:Module("Requests"):AskTrack({ scId = RICK_NUMBER - BASE, title = "x", artist = "", duration = 10 }),
        }, { false, "notatrack" })
    end)
end)

T.describe("YouTube: the window", function()
    T.it("names YouTube where a video plays", function()
        local ctx = withApp()
        local Library = ctx:Module("Library")
        assert(Library:AddRemote(RICK_NUMBER - BASE, "Never Gonna Give You Up", "Rick Astley", 213, RICK))
        ctx:Module("Booth"):Request()
        ctx.wow:Advance(5)
        ctx:Module("Booth"):Play(RICK_NUMBER)
        ctx.wow:Advance(8)
        ctx.ns.UI:ShowPage("now")
        ctx.wow:Advance(0.5)
        local page = ctx.ns.UI.window.pages.now
        T.equal(page.now.open.label:GetText(), "YouTube")
        T.equal(page.now.cover.tag.label:GetText(), "YOUTUBE")
        T.contains(ctx.ns.UI.Mini.frame.sub:GetText(), "YT")
        page.now.open:GetScript("OnEnter")(page.now.open)
        page.now.open:GetScript("OnLeave")(page.now.open)
        -- A SoundCloud track says SoundCloud, as before.
        local track = assert(Library:AddRemote(293, "Flickermood", "Forss", 213))
        ctx:Module("Booth"):Play(track.id)
        ctx.wow:Advance(8)
        T.equal(page.now.open.label:GetText(), "SoundCloud")
        T.equal(page.now.cover.tag.label:GetText(), "SOUNDCLOUD")
        ctx:AssertNoErrors()
    end)
end)

T.describe("YouTube: co-DJs", function()
    --- Olive is on air playing song 1 (101 s); Mo listens and is her co-DJ.
    --- Both have an app that plays videos.
    local function station()
        local net = H.Network({
            { name = "Olive", realm = "Officer", rankIndex = 1, helpers = true },
            { name = "Mo", realm = "Member", rankIndex = 1, helpers = true },
        })
        local apps = {
            Olive = App.new(net.Olive.wow, { hello = HELLO_YOUTUBE }),
            Mo = App.new(net.Mo.wow, { hello = HELLO_YOUTUBE }),
        }
        apps.Olive:Start()
        apps.Mo:Start()
        net:Advance(5)
        net.Olive:Module("Booth"):Request()
        net:Advance(5)
        net.Olive:Module("Booth"):Play(1)
        net:Advance(8)
        T.truthy(net.Olive.ns.SlashCommands.SetCoDJ(net.Mo:Module("Roster"):GetPlayerKey()))
        net:Advance(2)
        return net, apps
    end

    T.it("a co-DJ's video reaches the host with its id, and goes into the queue", function()
        local net = station()
        assert(
            net.Mo:Module("Library"):AddRemote(RICK_NUMBER - BASE, "Never Gonna Give You Up", "Rick Astley", 213, RICK)
        )
        T.truthy(net.Mo.ns.SlashCommands.QueueSong(RICK_NUMBER))
        net:Advance(3)
        local sent = assert(net.Mo:LastSent("R"))
        T.same({ sent.track, sent.video }, { RICK_NUMBER, RICK })
        local entry = assert(net.Olive:Module("Library"):Get(RICK_NUMBER), "the host saved it")
        T.equal(entry.video, RICK)
        local booth = net.Olive:Module("Booth"):GetView()
        T.equal((booth.next or booth.queue[1]).id, RICK_NUMBER)
        net:AssertNoErrors()
    end)

    T.it("the host names its queued videos, and the co-DJ who takes the station over plays them", function()
        local net, apps = station()
        local Library = net.Olive:Module("Library")
        assert(Library:AddRemote(RICK_NUMBER - BASE, "Never Gonna Give You Up", "Rick Astley", 213, RICK))
        assert(Library:AddRemote(DEMO_NUMBER - BASE, "Player demo", "Developers", 300, DEMO))
        local Booth = net.Olive:Module("Booth")
        T.truthy(Booth:Enqueue(RICK_NUMBER))
        T.truthy(Booth:Enqueue(DEMO_NUMBER))
        net:Advance(5)
        -- The one that is next was named with the programme; the one behind
        -- it with the queue.
        local mo = net.Mo:Module("Library")
        T.equal(mo:VideoOf(RICK_NUMBER), RICK)
        T.equal(mo:VideoOf(DEMO_NUMBER), DEMO)
        Booth:GoOffAir()
        net:Advance(8)
        local taken = net.Mo:Module("Booth")
        T.truthy(taken:IsOnAir(), "the co-DJ took the station over")
        local view = taken:GetView()
        local ids = {}
        if view.next then
            ids[view.next.id] = true
        end
        for _, track in ipairs(view.queue) do
            ids[track.id] = true
        end
        T.truthy(ids[RICK_NUMBER] and ids[DEMO_NUMBER], "with both videos still queued")
        T.equal(net.Mo:Module("Library"):Get(DEMO_NUMBER).video, DEMO)
        -- And plays them: its app is told which video the number is.
        T.truthy(taken:Play(RICK_NUMBER))
        net:Advance(8)
        T.equal(told(apps.Mo)[RICK_NUMBER - BASE], RICK)
        T.equal(App.ReadState(apps.Mo:Last(0x03)).current.track, RICK_NUMBER - BASE)
        net:AssertNoErrors()
    end)

    T.it("a queued video the new host was never told of is left out", function()
        local net = station()
        -- As an older host would queue it: the number in UPNEXT, no TRACK.
        local Station = net.Mo:Module("Station")
        local session = assert(Station:GetSession())
        session.upnext = { { track = DEMO_NUMBER, duration = 300 }, { track = BASE + 293, duration = 200 } }
        net.Olive:Module("Booth"):GoOffAir()
        net:Advance(8)
        local taken = net.Mo:Module("Booth")
        T.truthy(taken:IsOnAir())
        T.isNil(net.Mo:Module("Library"):Get(DEMO_NUMBER), "nothing to play it from")
        net:AssertNoErrors()
    end)
end)
