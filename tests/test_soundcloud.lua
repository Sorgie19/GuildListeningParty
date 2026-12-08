-- SoundCloud tracks in the station: the tracks a player saved, their titles
-- travelling from the DJ to the listeners, and several players' companion
-- apps being told the same thing.

local T = require("framework")
local H = require("helpers")
local App = require("mocks.app")

local BASE = 1000000000000

T.describe("SoundCloud tracks: the saved list", function()
    T.it("lists a saved track after the shipped songs, under its own number", function()
        local ctx = H.Boot()
        local Library = ctx:Module("Library")
        T.equal(Library:Count(), 3)
        local track = assert(Library:AddRemote(293, "Flickermood", "Forss", 213))
        T.same(
            { track.id, track.remote, track.scId, track.title, track.artist, track.seconds, track.index },
            { BASE + 293, true, 293, "Flickermood", "Forss", 213, 4 }
        )
        T.equal(Library:Count(), 4)
        T.equal(Library:ShippedCount(), 3)
        T.equal(Library:Get(BASE + 293), track)
        T.equal(Library:Find("flicker"), track)
        T.equal(Library:Find("4"), track)
        T.truthy(Library.IsRemoteId(BASE + 293))
        T.falsy(Library.IsRemoteId(3))
        T.falsy(Library.IsRemoteId(BASE))
        T.falsy(Library.IsRemoteId(BASE * 2))
        T.equal(Library.SoundCloudId(Library.RemoteId(293)), 293)
    end)

    T.it("keeps saved tracks between sessions", function()
        local ctx = H.Boot()
        ctx:Module("Library"):AddRemote(293, "Flickermood", "Forss", 213)
        ctx:Module("Library"):AddRemote(2012345678, "Two hour mix", "Sorgie", 7200)
        local again = H.Boot({ saved = ctx:DB() })
        local list = again:Module("Library"):List()
        T.equal(#list, 5)
        T.same({ list[4].title, list[5].title, list[5].seconds }, { "Flickermood", "Two hour mix", 7200 })
    end)

    T.it("brings a track that is saved again up to date instead of listing it twice", function()
        local ctx = H.Boot()
        local Library = ctx:Module("Library")
        local first = Library:AddRemote(293, "Old name", "", 100)
        local second = Library:AddRemote(293, "New name", "Forss", 213)
        T.equal(first, second)
        T.equal(Library:Count(), 4)
        T.same({ second.title, second.artist, second.seconds }, { "New name", "Forss", 213 })
        T.same(ctx:DB().crate, { { id = 293, title = "New name", artist = "Forss", duration = 213 } })
    end)

    T.it("takes a track out again", function()
        local ctx = H.Boot()
        local Library = ctx:Module("Library")
        local a = Library:AddRemote(1, "A", "", 10)
        local b = Library:AddRemote(2, "B", "", 10)
        T.truthy(Library:RemoveRemote(a.id))
        T.falsy(Library:RemoveRemote(a.id))
        T.falsy(Library:RemoveRemote(1), "a shipped song stays")
        T.equal(Library:Count(), 4)
        T.equal(b.index, 4)
        T.same(ctx:DB().crate, { { id = 2, title = "B", artist = "", duration = 10 } })
    end)

    T.it("refuses what is not a track, and a full list", function()
        local ctx = H.Boot()
        local Library = ctx:Module("Library")
        for _, bad in ipairs({
            { 0, "x", "", 10 },
            { -1, "x", "", 10 },
            { 1.5, "x", "", 10 },
            { 1e13, "x", "", 10 },
            { 1, "x", "", 0 },
            { 1, "x", "", 43201 },
            { 1, "x", "", 2.5 },
            { "1", "x", "", 10 },
        }) do
            local entry, why = Library:AddRemote(bad[1], bad[2], bad[3], bad[4])
            T.isNil(entry, tostring(bad[1]) .. "/" .. tostring(bad[4]))
            T.equal(why, "invalid")
        end
        for index = 1, 2000 do
            assert(Library:AddRemote(index, "Song", "", 10))
        end
        local entry, why = Library:AddRemote(2001, "One too many", "", 10)
        T.isNil(entry)
        T.equal(why, "full")
        T.truthy(Library:AddRemote(7, "Renamed", "", 10), "one that is already saved can still be renamed")
    end)

    T.it("cleans the text it is given, and names a track that has none", function()
        local ctx = H.Boot()
        local Library = ctx:Module("Library")
        local track = Library:AddRemote(5, "|cffff0000Loud|r; title\n", string.rep("a", 60), 10)
        T.equal(track.title, "cffff0000Loudr title")
        T.equal(#track.artist, 40)
        T.equal(Library:AddRemote(6, "", "", 10).title, "SoundCloud track")
    end)

    T.it("repairs a saved list that was tampered with", function()
        local saved = {
            crate = {
                { id = 293, title = "Good", artist = "A", duration = 213 },
                { id = 293, title = "Twice", artist = "", duration = 5 },
                { id = 0, title = "No number", artist = "", duration = 5 },
                { id = 7, title = 9, artist = "", duration = 5 },
                { id = 8, title = "No length", artist = "" },
                "nonsense",
                { id = 9, title = "Esc|ape", artist = nil, duration = 9 },
            },
        }
        local ctx = H.Boot({ saved = saved })
        T.same(ctx:DB().crate, {
            { id = 293, title = "Good", artist = "A", duration = 213 },
            { id = 9, title = "Escape", artist = "", duration = 9 },
        })
        T.equal(ctx:Module("Library"):Count(), 5)
        local other = H.Boot({ saved = { crate = "nope" } })
        T.same(other:DB().crate, {})
        other:AssertNoErrors()
    end)

    T.it("tells the window when the list changed", function()
        local ctx = H.Boot()
        local changes = 0
        ctx.ns.Events:Subscribe("LIBRARY_CHANGED", function()
            changes = changes + 1
        end)
        local track = ctx:Module("Library"):AddRemote(1, "A", "", 10)
        ctx:Module("Library"):AddRemote(1, "A again", "", 10)
        ctx:Module("Library"):RemoveRemote(track.id)
        T.equal(changes, 3)
    end)

    T.it("can begin a saved track at any second, and has no pieces", function()
        local ctx = H.Boot()
        local Library = ctx:Module("Library")
        local track = Library:AddRemote(1, "A", "", 100)
        T.equal(Library:SeekPoint(track, 0), 0)
        T.equal(Library:SeekPoint(track, 37.4), 37)
        T.equal(Library:SeekPoint(track, 37.5), 38)
        T.equal(Library:SeekPoint(track, 5000), 99)
        T.equal(Library:SeekPoint(track, -3), 0)
        T.isNil(Library:NextJoinPoint(track, 10))
        T.isNil(Library:PartAt(track, 10))
    end)

    T.it("does not play a saved track as the sound test", function()
        local ctx = H.Boot({ library = { revision = 1, tracks = {} } })
        ctx:Module("Library"):AddRemote(1, "A", "", 100)
        ctx:Slash("test")
        T.same(ctx:Hearing(), {})
        ctx:AssertNoErrors()
    end)
end)

T.describe("SoundCloud tracks: titles between players", function()
    local Comm = H.Boot({ login = false }):Module("Comm")

    T.it("says a title and an artist in one message", function()
        local text =
            Comm.Encode("T", { station = 1796000000, track = BASE + 293, title = "Flickermood", artist = "Forss" })
        T.equal(text, "2;T;1796000000;1000000000293;Flickermood;Forss")
        local message = assert(Comm.Decode(text))
        T.same(
            { message.type, message.station, message.track, message.title, message.artist },
            { "T", 1796000000, BASE + 293, "Flickermood", "Forss" }
        )
        T.truthy(Comm.Decode("2;T;1796000000;1000000000293;Untitled;"), "an artist may be missing")
        local longest = Comm.Encode("T", {
            station = 4102444800,
            track = BASE + 999999999999,
            title = string.rep("t", 80),
            artist = string.rep("a", 40),
        })
        T.truthy(#longest <= 255)
    end)

    T.it("refuses text that could break the window or the message", function()
        local function reason(text)
            local message, why = Comm.Decode(text)
            T.isNil(message, text)
            return why
        end
        T.equal(reason("2;T;1796000000;1000000000293;|cffff0000Red|r;x"), "bad_value")
        T.equal(reason("2;T;1796000000;1000000000293;;x"), "bad_value", "no title")
        T.equal(reason("2;T;1796000000;1000000000293;" .. string.rep("t", 81) .. ";x"), "bad_value")
        T.equal(reason("2;T;1796000000;1000000000293;ok;" .. string.rep("a", 41)), "bad_value")
        T.equal(reason("2;T;1796000000;12;A shipped song;x"), "bad_value")
        T.equal(reason("2;T;0;1000000000293;No set;x"), "bad_value")
        T.equal(reason("2;T;1796000000;1000000000293"), "bad_schema")
        T.isNil(Comm.Encode("T", { station = 1, track = BASE + 1, title = "a|b", artist = "" }))
        T.isNil(Comm.Encode("T", { station = 1, track = BASE + 1, title = "a;b", artist = "" }))
    end)

    T.it("lets a listener see what the DJ is playing, without having saved it", function()
        local net = H.Network({
            { name = "Dj", rankIndex = 0 },
            { name = "Fan" },
        })
        local track = assert(net.Dj:Module("Library"):AddRemote(293, "Flickermood", "Forss", 213))
        net.Dj:Module("Booth"):Request()
        net:Advance(5)
        net.Dj:Module("Booth"):Play(track.id)
        net:Advance(6)
        local sent = net.Dj:LastSent("T")
        T.same({ sent.track, sent.title, sent.artist }, { BASE + 293, "Flickermood", "Forss" })
        local view = net.Fan:Module("Station"):GetView()
        T.equal(view.trackId, BASE + 293)
        T.same({ view.track.title, view.track.artist, view.remote }, { "Flickermood", "Forss", true })
        T.equal(view.duration, 213)
        T.isNil(net.Fan:Module("Library"):Get(BASE + 293), "it is not in the listener's own list")
        -- The DJ says it again with every repeat of the programme.
        net.Dj:ClearSent()
        net:Advance(35)
        T.truthy(#net.Dj:Sent("T") >= 1)
        net:AssertNoErrors()
    end)

    T.it("answers somebody who logs in mid-song with the title as well", function()
        local net = H.Network({ { name = "Dj", rankIndex = 0 } })
        local track = assert(net.Dj:Module("Library"):AddRemote(293, "Flickermood", "Forss", 213))
        net.Dj:Module("Booth"):Request()
        net:Advance(5)
        net.Dj:Module("Booth"):Play(track.id)
        net:Advance(20)
        local late = net:Join({ name = "Late" })
        net:Advance(40)
        local view = late:Module("Station"):GetView()
        T.equal(view.track.title, "Flickermood")
        T.near(view.elapsed, 57, 4)
    end)

    T.it("believes only the DJ it follows about a title", function()
        local net = H.Network({
            { name = "Dj", rankIndex = 0 },
            { name = "Fan" },
            { name = "Joker" },
        })
        local track = assert(net.Dj:Module("Library"):AddRemote(293, "Flickermood", "Forss", 213))
        net.Dj:Module("Booth"):Request()
        net:Advance(5)
        net.Dj:Module("Booth"):Play(track.id)
        net:Advance(6)
        local session = net.Dj:Module("Booth").station
        net.Fan:AddonMessage(net.Joker.wow.player, "2;T;" .. session .. ";1000000000293;Never Gonna;Joker")
        net.Fan:AddonMessage(net.Dj.wow.player, "2;T;" .. (session - 5) .. ";1000000000293;Old set;Dj")
        T.equal(net.Fan:Module("Station"):GetView().track.title, "Flickermood")
        net:AssertNoErrors()
    end)

    T.it("shows a plain name for a track nobody has named yet", function()
        local ctx = H.Boot()
        local dj = { name = "Boss", realm = "Tester" }
        ctx.wow:AddGuildMember(dj, 0)
        ctx.wow:Fire("GUILD_ROSTER_UPDATE", false)
        local now = math.floor(ctx.wow.time)
        ctx:AddonMessage(dj, ctx:StateText({ track = BASE + 777, startAt = now - 10, duration = 100 }))
        local view = ctx:Module("Station"):GetView()
        T.same(
            { view.track.title, view.track.artist, view.remote, view.duration },
            { "SoundCloud track", "", true, 100 }
        )
        ctx:AssertNoErrors()
    end)

    T.it("remembers only so many titles", function()
        local ctx = H.Boot()
        local Library = ctx:Module("Library")
        for index = 1, 205 do
            Library:NoteHeard(BASE + index, "Title " .. index, "")
        end
        T.equal(Library:Describe(BASE + 1).title, "SoundCloud track", "the oldest is forgotten")
        T.equal(Library:Describe(BASE + 205).title, "Title 205")
        -- A shipped song is never renamed by what a DJ says.
        Library:NoteHeard(1, "Something else", "")
        T.equal(Library:Describe(1).title, "Song One")
        T.isNil(Library:Describe(999), "neither shipped nor SoundCloud")
    end)
end)

T.describe("SoundCloud tracks: everybody's app is told the same", function()
    local function party()
        local net = H.Network({
            { name = "Dj", rankIndex = 0, helpers = true },
            { name = "Fan", helpers = true },
            { name = "Nohelp" },
        })
        local apps = { Dj = App.new(net.Dj.wow), Fan = App.new(net.Fan.wow) }
        apps.Dj:Start()
        apps.Fan:Start()
        net:Advance(5)
        return net, apps
    end

    T.it("gives the DJ's app and a listener's app the same song, start and length", function()
        local net, apps = party()
        local track = assert(net.Dj:Module("Library"):AddRemote(293, "Flickermood", "Forss", 213))
        net.Dj:Module("Booth"):Request()
        net:Advance(5)
        net.Dj:Module("Booth"):Play(track.id)
        net:Advance(8)
        local dj = App.ReadState(apps.Dj:Last(0x03)).current
        local fan = App.ReadState(apps.Fan:Last(0x03)).current
        T.same(fan, dj)
        T.equal(dj.track, 293)
        T.equal(net.Fan:Module("Station"):GetView().status, "playing")
        -- The member without the helper addons is told why they hear nothing.
        local view = net.Nohelp:Module("Station"):GetView()
        T.same({ view.status, view.note, view.track.title }, { "refused", "nocompanion", "Flickermood" })
        net:AssertNoErrors()
    end)

    T.it("puts a late listener's app at the spot the song has reached, at once", function()
        local net, apps = party()
        local track = assert(net.Dj:Module("Library"):AddRemote(2012345678, "Two hour mix", "Sorgie", 7200))
        net.Fan:Module("Station"):TuneOut()
        net.Dj:Module("Booth"):Request()
        net:Advance(5)
        net.Dj:Module("Booth"):Play(track.id)
        net:Advance(600)
        T.isNil(App.ReadState(apps.Fan:Last(0x03)).current)
        net.Fan:Module("Station"):TuneIn()
        net:Advance(2)
        local dj = App.ReadState(apps.Dj:Last(0x03)).current
        local fan = App.ReadState(apps.Fan:Last(0x03)).current
        T.same(fan, dj, "the same start time: the app works out the spot from the clock")
        local view = net.Fan:Module("Station"):GetView()
        T.equal(view.status, "playing", "no waiting for a join piece")
        T.near(view.elapsed, 600, 5)
        T.falsy(view.behind)
    end)

    T.it("moves everybody when the DJ jumps about in the song", function()
        local net, apps = party()
        local track = assert(net.Dj:Module("Library"):AddRemote(2012345678, "Two hour mix", "Sorgie", 7200))
        net.Dj:Module("Booth"):Request()
        net:Advance(5)
        net.Dj:Module("Booth"):Play(track.id)
        net:Advance(30)
        net.Dj:Module("Booth"):Seek(3601)
        net:Advance(8)
        local dj = App.ReadState(apps.Dj:Last(0x03)).current
        local fan = App.ReadState(apps.Fan:Last(0x03)).current
        T.same(fan, dj)
        T.equal(dj.offsetS, 3601)
        T.near(net.Fan:Module("Station"):GetView().elapsed, 3604, 5)
    end)

    T.it("stops everybody's app when the DJ goes off air", function()
        local net, apps = party()
        local track = assert(net.Dj:Module("Library"):AddRemote(293, "Flickermood", "Forss", 213))
        net.Dj:Module("Booth"):Request()
        net:Advance(5)
        net.Dj:Module("Booth"):Play(track.id)
        net:Advance(20)
        net.Dj:Module("Booth"):GoOffAir()
        net:Advance(3)
        T.isNil(App.ReadState(apps.Dj:Last(0x03)).current)
        T.isNil(App.ReadState(apps.Fan:Last(0x03)).current)
        net:AssertNoErrors()
    end)

    T.it("mixes shipped songs and SoundCloud tracks in one set", function()
        local net, apps = party()
        local Booth = net.Dj:Module("Booth")
        local track = assert(net.Dj:Module("Library"):AddRemote(293, "Flickermood", "Forss", 30))
        Booth:Request()
        net:Advance(5)
        Booth:Play(5) -- a shipped song of 30.2 s
        Booth:Enqueue(track.id)
        net:Advance(10)
        T.same(net.Fan:Hearing(), { "005-five.ogg" })
        local state = App.ReadState(apps.Fan:Last(0x03))
        T.isNil(state.current)
        T.equal(state.next.track, 293, "the app gets the SoundCloud track ahead of time")
        local files = #net.Fan.wow.played
        net:Advance(30)
        T.equal(#net.Fan.wow.played, files, "the game plays no file for it")
        T.truthy(net.Fan:Module("Player"):GetCurrent().remote)
        T.equal(App.ReadState(apps.Fan:Last(0x03)).current.track, 293)
        T.equal(net.Fan:Module("Station"):GetView().status, "playing")
        net:AssertNoErrors()
    end)
end)

T.describe("SoundCloud tracks: saved playlists and somebody's likes", function()
    --- `listId`: the playlist's or the person's number on SoundCloud (0 or
    --- left out: the app does not know it, as before 0.4.4).
    local function resolvedList(req, status, title, listId)
        return string.char(0x83, req, status)
            .. App.Pack(listId or 0, 6)
            .. App.Pack(0, 3)
            .. string.char(#title)
            .. title
            .. "\0"
    end

    --- A DJ with the app, who pastes `link` and gets `items` back as `status`.
    local function paste(link, action, status, title, body, onAir, listId)
        local ctx = H.Boot({ helpers = true, player = { name = "Dj", realm = "Tester", rankIndex = 0 } })
        local app = App.new(ctx.wow)
        app:Start()
        ctx.wow:Advance(5)
        if onAir then
            ctx:Module("Booth"):Request()
            ctx.wow:Advance(5)
        end
        ctx:Slash("sc " .. action .. " " .. link)
        ctx.wow:Advance(2)
        local req = app:Last(0x04):byte(2)
        app:Send(resolvedList(req, status, title, listId))
        app:Send(string.char(0x86, req, 0) .. body)
        ctx.wow:Advance(8)
        return ctx, app
    end

    --- Pastes another link into the same game.
    local function pasteAgain(ctx, app, link, status, title, body, listId)
        ctx:Slash("sc save " .. link)
        ctx.wow:Advance(2)
        local req = app:Last(0x04):byte(2)
        app:Send(resolvedList(req, status, title, listId))
        app:Send(string.char(0x86, req, 0) .. body)
        ctx.wow:Advance(8)
    end

    local LIKES = "T\t11\t60\t0\tFirst like\tA\nT\t12\t61\t1\tA preview\tB\nT\t13\t62\t0\tSecond like\tC\n"

    T.it("saves somebody's likes as a playlist named after them", function()
        local ctx = paste("https://soundcloud.com/forss", "save", 6, "Forss", LIKES)
        T.truthy(ctx:Said("Saved 2 track(s) as the playlist Forss's Likes."))
        T.truthy(ctx:Said("1 track(s) were left out"))
        local Library = ctx:Module("Library")
        local playlist
        for _, entry in ipairs(Library:GetPlaylists()) do
            if entry.name == "Forss's Likes" then
                playlist = entry
            end
        end
        T.truthy(playlist, "the playlist is listed")
        T.truthy(Library.IsSavedPlaylistId(playlist.id))
        T.same({ playlist.tracks[1].title, playlist.tracks[2].title }, { "First like", "Second like" })
        T.same(
            ctx:DB().scPlaylists,
            { { id = playlist.id, name = "Forss's Likes", tracks = { 11, 13 }, source = "link:soundcloud.com/forss" } }
        )
        ctx:AssertNoErrors()
    end)

    T.it("plays through it when on air: it becomes the booth's playlist", function()
        local ctx = paste("https://soundcloud.com/forss", "play", 6, "Forss", LIKES, true)
        local booth = ctx:Module("Booth"):GetView()
        T.equal(booth.playlist and booth.playlist.name, "Forss's Likes")
        T.equal(booth.trackId, BASE + 11)
        T.equal(booth.next and booth.next.id, BASE + 13, "what follows comes from the playlist")
        T.truthy(ctx:Said("Playing from the playlist Forss's Likes."))
    end)

    T.it("queues its tracks, as many as the queue takes", function()
        local ctx = paste("https://soundcloud.com/forss/sets/night", "queue", 1, "Night", LIKES, true)
        T.truthy(ctx:Said("Saved 2 track(s) as the playlist Night."))
        T.truthy(ctx:Said("Queued 2 track(s)."))
        local booth = ctx:Module("Booth"):GetView()
        T.equal(booth.trackId, BASE + 11, "with nothing on, the first one starts")
    end)

    T.it("brings a playlist up to date when the same link is pasted again", function()
        local ctx, app = paste("https://soundcloud.com/forss", "save", 6, "Forss", LIKES)
        ctx:Slash("sc save https://soundcloud.com/forss")
        ctx.wow:Advance(2)
        local req = app:Last(0x04):byte(2)
        app:Send(resolvedList(req, 6, "Forss"))
        app:Send(string.char(0x86, req, 0) .. "T\t14\t60\t0\tNewest like\tD\n")
        ctx.wow:Advance(8)
        local lists = ctx:DB().scPlaylists
        T.equal(#lists, 1)
        T.same(lists[1].tracks, { 14 })
    end)

    T.it("keeps two different playlists of the same name apart", function()
        -- The bug in 0.4.0 to 0.4.3: every pasted playlist came named
        -- "SoundCloud track", and each one replaced the one before.
        local ctx, app =
            paste("https://soundcloud.com/a/sets/chill", "save", 1, "Chill", "T\t21\t60\t0\tOne\tA\n", false, 501)
        pasteAgain(ctx, app, "https://soundcloud.com/b/sets/chill", 1, "Chill", "T\t22\t60\t0\tTwo\tB\n", 502)
        pasteAgain(ctx, app, "https://soundcloud.com/c/sets/x", 1, "", "T\t23\t60\t0\tThree\tC\n")
        pasteAgain(ctx, app, "https://soundcloud.com/d/sets/y", 1, "", "T\t24\t60\t0\tFour\tD\n")
        local lists = ctx:DB().scPlaylists
        T.equal(#lists, 4, "none replaced another")
        T.same(
            { lists[1].name, lists[2].name, lists[3].name, lists[4].name },
            { "Chill", "Chill (2)", "SoundCloud playlist", "SoundCloud playlist (2)" }
        )
        T.same({ lists[1].tracks, lists[2].tracks }, { { 21 }, { 22 } })
        T.truthy(ctx:Said("Saved 1 track(s) as the playlist Chill (2)."))
        ctx:AssertNoErrors()
    end)

    T.it("knows a playlist again by its number, whatever link it comes by or name it has now", function()
        local ctx, app =
            paste("https://soundcloud.com/forss/sets/night", "save", 1, "Night", "T\t21\t60\t0\tOne\tA\n", false, 777)
        local id = ctx:DB().scPlaylists[1].id
        pasteAgain(ctx, app, "https://on.soundcloud.com/AbC123", 1, "Late night", "T\t22\t60\t0\tTwo\tB\n", 777)
        local lists = ctx:DB().scPlaylists
        T.equal(#lists, 1)
        T.same(lists[1], { id = id, name = "Late night", tracks = { 22 }, source = "playlist:777" })
    end)

    T.it("without a number, knows a playlist again by its link, however it was copied", function()
        local ctx, app =
            paste("https://soundcloud.com/forss/sets/night?si=abc", "save", 1, "Night", "T\t21\t60\t0\tOne\tA\n")
        pasteAgain(ctx, app, "soundcloud.com/Forss/sets/night/", 1, "Night", "T\t22\t60\t0\tTwo\tB\n")
        pasteAgain(ctx, app, "https://m.soundcloud.com/forss/sets/night#top", 1, "Night", "T\t23\t60\t0\tThree\tC\n")
        local lists = ctx:DB().scPlaylists
        T.equal(#lists, 1)
        T.same(lists[1].tracks, { 23 })
        T.equal(lists[1].source, "link:soundcloud.com/forss/sets/night")
    end)

    T.it('takes over a playlist saved before 0.4.4 by its name, but never a "SoundCloud track" one', function()
        local ctx = H.Boot({
            saved = {
                scPlaylists = {
                    { id = 100001, name = "SoundCloud track", tracks = { 5 } },
                    { id = 100002, name = "Forss's Likes", tracks = { 6 } },
                },
            },
        })
        local Library = ctx:Module("Library")
        local entry = assert(Library:AddRemote(9, "A", "", 10))
        T.equal(Library:SavePlaylist("Forss's Likes", { entry }, "likes:183").id, 100002)
        local other = Library:SavePlaylist("SoundCloud track", { entry }, "playlist:9")
        T.equal(other.name, "SoundCloud track (2)")
        local lists = ctx:DB().scPlaylists
        T.same(lists[1], { id = 100001, name = "SoundCloud track", tracks = { 5 } }, "the old one is left as it was")
        T.same(lists[2], { id = 100002, name = "Forss's Likes", tracks = { 9 }, source = "likes:183" })
        T.equal(#lists, 3)
    end)

    T.it("fits the number into a long name, without splitting a letter", function()
        local ctx = H.Boot()
        local Library = ctx:Module("Library")
        local entry = assert(Library:AddRemote(1, "A", "", 10))
        local long = string.rep("\195\169", 20) -- 20 letters, 40 bytes
        T.equal(Library:SavePlaylist(long, { entry }, "playlist:1").name, long)
        local second = Library:SavePlaylist(long, { entry }, "playlist:2").name
        T.equal(second, string.rep("\195\169", 18) .. " (2)")
        T.equal(#second, 40)
    end)

    T.it("keeps where a saved playlist came from between sessions", function()
        local ctx =
            paste("https://soundcloud.com/forss/sets/night", "save", 1, "Night", "T\t21\t60\t0\tOne\tA\n", false, 777)
        local again = H.Boot({ saved = ctx:DB() })
        T.equal(again:DB().scPlaylists[1].source, "playlist:777")
    end)

    T.it("names somebody without a name, and refuses an empty list", function()
        local ctx = paste("https://soundcloud.com/x", "save", 6, "", "T\t15\t60\t0\tOne\tA\n")
        T.truthy(ctx:Said("as the playlist Someone's Likes."))
        local Library = ctx:Module("Library")
        T.isNil(Library:SavePlaylist("Nothing", {}))
    end)

    T.it("keeps saved playlists between sessions, and lets one be deleted", function()
        local ctx = paste("https://soundcloud.com/forss", "save", 6, "Forss", LIKES)
        local again = H.Boot({ saved = ctx:DB() })
        local Library = again:Module("Library")
        local id = ctx:DB().scPlaylists[1].id
        T.equal(Library:GetPlaylist(id).name, "Forss's Likes")
        T.equal(#Library:GetPlaylist(id).tracks, 2)
        -- A track taken off the list leaves the playlist too.
        Library:RemoveRemote(BASE + 11)
        T.equal(#Library:GetPlaylist(id).tracks, 1)
        T.truthy(Library:RemovePlaylist(id))
        T.isNil(Library:GetPlaylist(id))
        T.falsy(Library:RemovePlaylist(1), "a shipped playlist cannot be deleted")
        T.equal(Library:Count(), 4, "its tracks stay in the song list")
    end)

    T.it("refuses more saved playlists than it keeps", function()
        local ctx = H.Boot()
        local Library = ctx:Module("Library")
        local entry = assert(Library:AddRemote(1, "A", "", 10))
        for index = 1, 50 do
            assert(Library:SavePlaylist("List " .. index, { entry }))
        end
        local playlist, why = Library:SavePlaylist("One too many", { entry })
        T.isNil(playlist)
        T.equal(why, "full")
    end)

    T.it("repairs saved playlists that were tampered with", function()
        local ctx = H.Boot({
            saved = {
                scPlaylists = {
                    { id = 100001, name = "Good|one", tracks = { 5, "x", 0, 7 } },
                    { id = 100001, name = "Same number", tracks = {} },
                    { id = 3, name = "Too low", tracks = {} },
                    "nonsense",
                },
            },
        })
        T.same(ctx:DB().scPlaylists, { { id = 100001, name = "Goodone", tracks = { 5, 7 } } })
        ctx:AssertNoErrors()
    end)

    T.it("lists saved playlists in the booth and the Music page, and deletes one from there", function()
        local ctx = paste("https://soundcloud.com/forss", "save", 6, "Forss", LIKES, true)
        local id = ctx:DB().scPlaylists[1].id
        ctx.ns.UI:ShowPage("now")
        ctx.wow:Advance(0.2)
        local names = {}
        for _, option in ipairs(ctx.ns.UI.window.pages.now.booth.playlist.button:GetOptions()) do
            names[#names + 1] = option.text
        end
        T.contains(table.concat(names, ","), "Forss's Likes")
        ctx.ns.Settings:Set("playlist", id)

        ctx.ns.UI:ShowPage("music")
        ctx.wow:Advance(0.2)
        local page = ctx.ns.UI.window.pages.music
        local row
        for _, candidate in ipairs(page.sources.rows) do
            if candidate:IsShown() and candidate.item and candidate.item.key == "playlist:" .. id then
                row = candidate
            end
        end
        T.truthy(row, "the playlist is in the sidebar")
        T.truthy(row.remove:IsShown(), "a saved playlist can be deleted")
        row:Click()
        ctx.wow:Advance(0.2)
        T.equal(page.listHeader:GetText(), "Forss's Likes (2)")
        row.remove:Click()
        T.equal(#ctx:DB().scPlaylists, 1, "it asks first")
        ctx.wow:AcceptPopup()
        T.equal(#ctx:DB().scPlaylists, 0)
        T.equal(ctx.ns.Settings:Get("playlist"), 0)
        ctx.wow:Advance(0.2)
        T.equal(page.listHeader:GetText(), "All songs (5)", "the page goes back to all songs")
        ctx:AssertNoErrors()
    end)
end)
