-- Playlists, and the DJ's two waits: before a picked song starts, and
-- between one song of a set and the next.
--
-- A playlist is a named group of songs from the song list. It is the DJ's
-- business only: the booth plays from it, and listeners simply follow the
-- programme as always.

local T = require("framework")
local H = require("helpers")

local RIVAL = { name = "Rita", realm = "Rival" } -- another officer

--- Four songs (1 = 101 s, 2 = 60 s, 5 = 31 s, 8 = 45 s) and two playlists.
local function library()
    local data = H.TestLibrary()
    data.tracks[#data.tracks + 1] =
        { id = 8, file = "008-eight.ogg", title = "Song Eight", artist = "", duration = 45, parts = 3 }
    data.playlists = {
        { id = 1, name = "Calm", tracks = { 5, 1 } },
        { id = 3, name = "Fight night", tracks = { 2, 8, 5 } },
    }
    return data
end

local function boot(options)
    options = options or {}
    options.player = options.player or { name = "Olive", realm = "Officer", rankIndex = 1 }
    options.library = options.library or library()
    local ctx = H.Boot(options)
    ctx.wow:AddGuildMember(RIVAL, 1)
    ctx:Module("Roster"):ScanRoster()
    return ctx
end

--- Boots an officer and puts them on air.
local function onAir(options)
    local ctx = boot(options)
    T.equal(ctx:Module("Booth"):Request(), "checking")
    ctx.wow:Advance(5) -- whole seconds: see test_booth.lua
    T.truthy(ctx:Module("Booth"):IsOnAir(), "should be on air after the air check")
    return ctx
end

local function playing(ctx)
    local current = ctx:Module("Player"):GetCurrent()
    return current and current.trackId or nil
end

local function ids(list)
    local out = {}
    for index, track in ipairs(list) do
        out[index] = track.id
    end
    return out
end

T.describe("Playlists: the library", function()
    T.it("knows the playlists, each with its songs in playing order", function()
        local Library = boot({ login = false }):Module("Library")
        local playlists = Library:GetPlaylists()
        T.equal(#playlists, 2)
        T.equal(playlists[1].name, "Calm")
        T.same(ids(playlists[1].tracks), { 5, 1 }, "the playlist's order, not the song list's")
        T.equal(playlists[2].id, 3, "a playlist keeps its own number")
        T.equal(Library:GetPlaylist(3).name, "Fight night")
        T.isNil(Library:GetPlaylist(2))
        T.isNil(Library:GetPlaylist(0))
    end)

    T.it("gives the songs to play from: a playlist's, or all of them", function()
        local Library = boot({ login = false }):Module("Library")
        T.same(ids(Library:ListFor(1)), { 5, 1 })
        T.same(ids(Library:ListFor(3)), { 2, 8, 5 })
        T.same(ids(Library:ListFor(0)), { 1, 2, 5, 8 })
        T.same(ids(Library:ListFor(nil)), { 1, 2, 5, 8 })
        T.same(ids(Library:ListFor(42)), { 1, 2, 5, 8 }, "a playlist that is gone means every song")
        T.truthy(Library:InPlaylist(5, 1))
        T.falsy(Library:InPlaylist(2, 1))
        T.truthy(Library:InPlaylist(2, 0))
        T.truthy(Library:InPlaylist(2, 42))
        T.falsy(Library:InPlaylist(77, 0))
    end)

    T.it("steps through a playlist in its order and wraps around", function()
        local Library = boot({ login = false }):Module("Library")
        T.equal(Library:NextAfter(5, 1).id, 1)
        T.equal(Library:NextAfter(1, 1).id, 5, "wraps around")
        T.equal(Library:NextAfter(2, 1).id, 5, "a song from outside is followed by the playlist's first")
        T.equal(Library:NextAfter(nil, 1).id, 5)
        T.equal(Library:NextAfter(8, 3).id, 5)
        T.equal(Library:NextAfter(1, 0).id, 2, "all songs: the song list's order")
        T.equal(Library:NextAfter(8, 0).id, 1)
        T.equal(Library:NextAfter(1, 42).id, 2, "a playlist that is gone means every song")
    end)

    T.it("leaves out what it cannot use", function()
        local data = library()
        data.playlists = {
            { id = 1, name = "Mostly fine", tracks = { 1, 99, 1, 2, "x" } }, -- an unknown song, a repeat, junk
            { id = 1, name = "Number taken", tracks = { 5 } },
            { id = 2, name = "", tracks = { 1 } },
            { id = 4, name = "No songs here", tracks = { 99 } },
            { id = 5, name = "No list" },
            { id = "six", name = "Bad number", tracks = { 1 } },
            { id = 7, name = "  Padded  |cffff0000red|r  ", tracks = { 8 } },
            "junk",
        }
        local ctx = boot({ login = false, library = data })
        local Library = ctx:Module("Library")
        local playlists = Library:GetPlaylists()
        T.equal(#playlists, 2)
        T.equal(playlists[1].name, "Mostly fine")
        T.same(ids(playlists[1].tracks), { 1, 2 })
        T.equal(playlists[2].id, 7)
        T.falsy(playlists[2].name:find("|", 1, true), "no colour codes in a name")
        ctx:AssertNoErrors()
    end)

    T.it("works as before with a song list that has no playlists", function()
        local data = library()
        data.playlists = nil
        local ctx = onAir({ library = data })
        T.equal(#ctx:Module("Library"):GetPlaylists(), 0)
        ctx.ns.Settings:Set("playlist", 3) -- left over from an older song list
        ctx:Module("Booth"):Play(8)
        T.equal(ctx:LastSent("S").next, 1, "the next in the list, wrapping around")
        ctx:AssertNoErrors()
    end)
end)

T.describe("Playlists: in the booth", function()
    T.it("plays through the chosen playlist, in its order, round and round", function()
        local ctx = onAir()
        ctx.ns.Settings:Set("playlist", 1) -- Calm: 5, 1
        ctx:Module("Booth"):Play(5)
        local state = ctx:LastSent("S")
        T.equal(state.next, 1)
        ctx.wow:Advance(400)
        local order = {}
        for index = 1, 4 do
            order[index] = (ctx.wow.played[index].path:match("(%d+)%-"))
        end
        T.same(order, { "005", "001", "005", "001" })
        ctx:AssertNoErrors()
    end)

    T.it("follows a song from outside the playlist with the playlist's first", function()
        local ctx = onAir()
        ctx.ns.Settings:Set("playlist", 1)
        T.truthy(ctx:Module("Booth"):Play(2), "any song can still be played by hand")
        T.equal(ctx:LastSent("S").next, 5)
    end)

    T.it("lets the queue go first, then carries on in the playlist", function()
        local ctx = onAir()
        ctx.ns.Settings:Set("playlist", 1)
        ctx:Module("Booth"):Play(5)
        ctx:Module("Booth"):Enqueue(8)
        local state = ctx:LastSent("S")
        T.equal(state.next, 8, "queued songs may come from anywhere")
        ctx.wow:Advance(state.nextStartAt - ctx.wow.time + 0.2)
        T.equal(ctx:LastSent("S").track, 8)
        T.equal(ctx:LastSent("S").next, 5, "back to the playlist")
    end)

    T.it("shuffles within the playlist only", function()
        local ctx = onAir()
        ctx.ns.Settings:Set("playlist", 3) -- Fight night: 2, 8, 5
        ctx.ns.Settings:Set("autoplay", "shuffle")
        local seen = {}
        for _, dice in ipairs({ 0, 0.2, 0.4, 0.6, 0.8, 0.99 }) do
            ctx.wow.randomValue = dice
            ctx.wow:Advance(2) -- messages to the guild are rate limited
            ctx:Module("Booth"):Play(2)
            local next = ctx:LastSent("S").next
            seen[next] = true
            T.truthy(next == 8 or next == 5, "next was " .. next)
        end
        T.truthy(seen[8] and seen[5], "and uses all of it")
    end)

    T.it("announces a different next song when the playlist is changed mid-song", function()
        local ctx = onAir()
        ctx:Module("Booth"):Play(1)
        local state = ctx:LastSent("S")
        T.equal(state.next, 2)
        ctx.wow:Advance(20)
        ctx.ns.Settings:Set("playlist", 1)
        local after = ctx:LastSent("S")
        T.equal(after.next, 5)
        T.equal(after.nextStartAt, state.nextStartAt, "at the time already announced")
        T.equal(after.rev, state.rev + 1)
        T.equal(after.track, 1, "the song that is playing carries on")
        ctx.wow:Advance(state.nextStartAt - ctx.wow.time + 1.2)
        T.equal(playing(ctx), 5)
        ctx:AssertNoErrors()
    end)

    T.it("keeps a random pick that is in the new playlist and re-rolls one that is not", function()
        local ctx = onAir()
        ctx.ns.Settings:Set("autoplay", "shuffle")
        ctx.wow.randomValue = 0.99 -- the dice pick the last song of whatever list
        ctx:Module("Booth"):Play(1)
        local state = ctx:LastSent("S")
        T.equal(state.next, 8)
        ctx.ns.Settings:Set("playlist", 3) -- 8 is in Fight night
        T.equal(ctx:LastSent("S").rev, state.rev, "nothing to announce")
        ctx.ns.Settings:Set("playlist", 1) -- 8 is not in Calm
        local after = ctx:LastSent("S")
        T.equal(after.rev, state.rev + 1)
        T.equal(after.next, 5, "the only song of Calm that is not playing right now")
    end)

    T.it("does not change a next song that is about to start", function()
        local ctx = onAir()
        ctx:Module("Booth"):Play(5) -- 31 s, then song 8 after a second
        local state = ctx:LastSent("S")
        T.equal(state.next, 8)
        ctx.wow:Advance(state.nextStartAt - ctx.wow.time - 3)
        ctx.ns.Settings:Set("playlist", 1)
        T.equal(ctx:LastSent("S").rev, state.rev, "listeners may already have acted on it")
        ctx.wow:Advance(4.2)
        local after = ctx:LastSent("S")
        T.equal(after.track, 8)
        T.equal(after.next, 5, "the song after that is from the new playlist")
    end)

    T.it("plays from every song when the saved playlist no longer exists", function()
        local ctx = onAir({ saved = { schema = 2, settings = { playlist = 42 } } })
        T.equal(ctx.ns.Settings:Get("playlist"), 42)
        T.isNil(ctx:Module("Booth"):GetView().playlist)
        ctx:Module("Booth"):Play(1)
        T.equal(ctx:LastSent("S").next, 2)
        ctx:AssertNoErrors()
    end)

    T.it("stops at the end of the song when 'after each song' says so, playlist or not", function()
        local ctx = onAir()
        ctx.ns.Settings:Set("playlist", 1)
        ctx.ns.Settings:Set("autoplay", "off")
        ctx:Module("Booth"):Play(5)
        T.equal(ctx:LastSent("S").next, 0)
    end)
end)

T.describe("Playlists: for the listeners", function()
    T.it("is the DJ's business only: listeners follow, with or without playlists of their own", function()
        local bare = library()
        bare.playlists = nil
        local net = H.Network({
            { name = "Olive", realm = "Officer", rankIndex = 1, library = library() },
            { name = "Mo", realm = "Member", rankIndex = 3, library = bare },
        })
        net.Olive:Module("Booth"):Request()
        net:Advance(4.5)
        net.Olive.ns.Settings:Set("playlist", 1)
        net.Olive.ns.Settings:Set("songGap", 0)
        net.Olive:Module("Booth"):Play(5)
        net:Advance(20)
        T.equal(playing(net.Mo), 5)
        net:Advance(31)
        T.equal(playing(net.Olive), 1, "the DJ's playlist goes on to song 1")
        T.equal(playing(net.Mo), 1, "and so does the listener")
        local dj, listener = net.Olive.wow.played, net.Mo.wow.played
        T.near(listener[#listener].time, dj[#dj].time, 0.001, "at the same moment")
        T.near(dj[2].time - dj[1].time, 31, 0.001, "back to back: 31 s after the 30.2 s song began")
        net:AssertNoErrors()
    end)
end)

T.describe("The DJ's waits: the pause between songs", function()
    T.it("is one second unless the DJ says otherwise", function()
        local ctx = onAir()
        T.equal(ctx.ns.Settings:Get("songGap"), 1)
        ctx:Module("Booth"):Play(2)
        local state = ctx:LastSent("S")
        T.equal(state.nextStartAt, state.startAt + 60 + 1)
    end)

    T.it("can be turned off, or made longer", function()
        local ctx = onAir()
        ctx.ns.Settings:Set("songGap", 0)
        ctx:Module("Booth"):Play(2)
        local state = ctx:LastSent("S")
        T.equal(state.nextStartAt, state.startAt + 60, "no pause at all")
        ctx.ns.Settings:Set("songGap", 7)
        ctx:Module("Booth"):Play(2)
        state = ctx:LastSent("S")
        T.equal(state.nextStartAt, state.startAt + 60 + 7)
    end)

    T.it("holds for every song of a set that plays on by itself", function()
        local ctx = onAir()
        ctx.ns.Settings:Set("songGap", 0)
        ctx:Module("Booth"):Play(1)
        ctx.wow:Advance(400)
        -- 101 + 60 + 31 + 45 s back to back.
        local played = ctx.wow.played
        T.truthy(#played >= 5, "played " .. #played)
        T.near(played[2].time - played[1].time, 101, 0.001)
        T.near(played[3].time - played[2].time, 60, 0.001)
        T.near(played[4].time - played[3].time, 31, 0.001)
        T.near(played[5].time - played[4].time, 45, 0.001)
        ctx:AssertNoErrors()
    end)

    T.it("moves the next song when it is changed mid-song", function()
        local ctx = onAir()
        ctx:Module("Booth"):Play(2)
        local state = ctx:LastSent("S")
        ctx.wow:Advance(20)
        ctx.ns.Settings:Set("songGap", 5)
        local after = ctx:LastSent("S")
        T.equal(after.next, state.next, "the same song")
        T.equal(after.nextStartAt, state.startAt + 60 + 5, "four seconds later")
        T.equal(after.rev, state.rev + 1)
        ctx.wow:Advance(state.nextStartAt - ctx.wow.time + 2)
        T.isNil(playing(ctx), "silence where the next song used to start")
        ctx.wow:Advance(4)
        T.equal(playing(ctx), state.next)
        T.equal(#ctx.wow.played, 2, "and it started once")
        ctx:AssertNoErrors()
    end)

    T.it("starts the next song soon, never in the past, when a running pause is cut short", function()
        local ctx = onAir()
        ctx.ns.Settings:Set("songGap", 10)
        ctx:Module("Booth"):Play(5) -- 31 s, then a pause until second 41
        local state = ctx:LastSent("S")
        T.equal(state.nextStartAt, state.startAt + 41)
        ctx.wow:Advance(state.startAt + 33 - ctx.wow.time) -- two seconds into the pause
        local t = ctx.wow.time
        ctx.ns.Settings:Set("songGap", 0)
        local after = ctx:LastSent("S")
        T.equal(after.next, state.next)
        T.truthy(after.nextStartAt >= t + 4, "listeners get time to hear about it")
        T.truthy(after.nextStartAt <= t + 5, "but no more than needed: " .. (after.nextStartAt - t))
        ctx.wow:Advance(6.2)
        T.equal(playing(ctx), state.next)
        T.equal(ctx:LastSent("S").startAt, after.nextStartAt)
        T.falsy(ctx:Module("Station"):GetView().behind)
        ctx:AssertNoErrors()
    end)

    T.it("leaves a next song alone that is about to start, and applies from the song after", function()
        local ctx = onAir()
        ctx:Module("Booth"):Play(5)
        local state = ctx:LastSent("S")
        ctx.wow:Advance(state.nextStartAt - ctx.wow.time - 3)
        ctx.ns.Settings:Set("songGap", 9)
        T.equal(ctx:LastSent("S").rev, state.rev)
        ctx.wow:Advance(4.2)
        local after = ctx:LastSent("S")
        T.equal(after.startAt, state.nextStartAt, "started when it was announced for")
        T.equal(after.nextStartAt, after.startAt + after.duration + 9)
    end)
end)

T.describe("The DJ's waits: before a picked song starts", function()
    local function lead(ctx)
        ctx.wow:Advance(0.4)
        local t = ctx.wow.time
        T.truthy(ctx:Module("Booth"):Play(2))
        local state = ctx:LastSent("S")
        T.equal(state.startAt, math.floor(state.startAt), "on a whole second")
        return state.startAt - t, state
    end

    T.it("is three seconds unless the DJ says otherwise", function()
        local ctx = onAir()
        T.equal(ctx.ns.Settings:Get("leadTime"), 3)
        local wait = lead(ctx)
        T.truthy(wait >= 3 and wait <= 4.01, "lead was " .. wait)
    end)

    T.it("can be turned off: the song starts on the next whole second", function()
        local ctx = onAir()
        ctx.ns.Settings:Set("leadTime", 0)
        local wait = lead(ctx)
        -- This client's clock only knows whole seconds yet, hence up to two.
        T.truthy(wait >= 0 and wait <= 2.01, "lead was " .. wait)
        ctx.wow:Advance(2.1)
        T.equal(playing(ctx), 2)
        T.falsy(ctx:Module("Station"):GetView().behind)
        ctx:AssertNoErrors()
    end)

    T.it("can be made longer", function()
        local ctx = onAir()
        ctx.ns.Settings:Set("leadTime", 5)
        local wait = lead(ctx)
        T.truthy(wait >= 5 and wait <= 6.01, "lead was " .. wait)
    end)

    T.it("also governs a skip", function()
        local ctx = onAir()
        ctx.ns.Settings:Set("leadTime", 1)
        ctx:Module("Booth"):Play(1)
        ctx.wow:Advance(20.4)
        local t = ctx.wow.time
        ctx:Module("Booth"):Skip()
        local state = ctx:LastSent("S")
        T.equal(state.track, 2)
        T.truthy(state.startAt - t >= 1 and state.startAt - t <= 2.01, "lead was " .. (state.startAt - t))
    end)

    T.it("with no wait, listeners still start within a moment of the DJ and are not marked as behind", function()
        local net = H.Network({
            { name = "Olive", realm = "Officer", rankIndex = 1 },
            { name = "Mo", realm = "Member", rankIndex = 3 },
        })
        net.Olive:Module("Booth"):Request()
        net:Advance(4.5)
        net.Olive.ns.Settings:Set("leadTime", 0)
        net:Advance(0.5, 0.05)
        net.Olive:Module("Booth"):Play(1)
        net:Advance(1.5, 0.05)
        T.equal(playing(net.Olive), 1)
        T.equal(playing(net.Mo), 1)
        local dj, listener = net.Olive.wow.played[1], net.Mo.wow.played[1]
        T.truthy(listener.time - dj.time < 0.3, "the listener started " .. (listener.time - dj.time) .. " s later")
        T.falsy(net.Mo:Module("Station"):GetView().behind)
        T.same(net.Mo:Hearing(), { "001-one.ogg" }, "the whole file, not pieces")
        net:AssertNoErrors()
    end)
end)

T.describe("The DJ's choices: saved settings", function()
    T.it("accepts only sensible values", function()
        local Settings = boot({ login = false }).ns.Settings
        for _, value in ipairs({ 0, 1, 5 }) do
            T.truthy(Settings:Set("leadTime", value), "leadTime " .. value)
        end
        for _, value in ipairs({ 6, -1, 1.5, "2", true }) do
            T.falsy(Settings:Set("leadTime", value), "leadTime " .. tostring(value))
        end
        T.equal(Settings:Get("leadTime"), 5)
        for _, value in ipairs({ 0, 3, 10 }) do
            T.truthy(Settings:Set("songGap", value), "songGap " .. value)
        end
        for _, value in ipairs({ 11, -1, 0.5, "0" }) do
            T.falsy(Settings:Set("songGap", value), "songGap " .. tostring(value))
        end
        T.equal(Settings:Get("songGap"), 10)
        T.truthy(Settings:Set("playlist", 3))
        T.truthy(Settings:Set("playlist", 0))
        T.falsy(Settings:Set("playlist", -1))
        T.falsy(Settings:Set("playlist", "Calm"))
    end)

    T.it("remembers them across sessions and replaces damaged ones", function()
        local first = boot({ login = false })
        first.ns.Settings:Set("leadTime", 0)
        first.ns.Settings:Set("songGap", 4)
        first.ns.Settings:Set("playlist", 3)
        local again = boot({ login = false, saved = first:DB() })
        T.equal(again.ns.Settings:Get("leadTime"), 0)
        T.equal(again.ns.Settings:Get("songGap"), 4)
        T.equal(again.ns.Settings:Get("playlist"), 3)
        local damaged = boot({
            login = false,
            saved = { schema = 2, settings = { leadTime = 99, songGap = "none", playlist = -4 } },
        })
        T.equal(damaged.ns.Settings:Get("leadTime"), 3)
        T.equal(damaged.ns.Settings:Get("songGap"), 1)
        T.equal(damaged.ns.Settings:Get("playlist"), 0)
        damaged:AssertNoErrors()
    end)

    T.it("gives someone upgrading from the first version the defaults", function()
        local ctx = boot({ login = false, saved = { schema = 1, settings = { autoplay = "shuffle" } } })
        T.equal(ctx.ns.Settings:Get("autoplay"), "shuffle")
        T.equal(ctx.ns.Settings:Get("leadTime"), 3)
        T.equal(ctx.ns.Settings:Get("songGap"), 1)
        T.equal(ctx.ns.Settings:Get("playlist"), 0)
    end)
end)

T.describe("Playlists and waits: slash commands", function()
    T.it("lists the playlists and says which one is being played from", function()
        local ctx = boot()
        ctx:Slash("playlist")
        T.truthy(ctx:Said("playing from: All songs"))
        T.truthy(ctx:Said("1. Calm (2)"))
        T.truthy(ctx:Said("2. Fight night (3)"))
        ctx:AssertNoErrors()
    end)

    T.it("picks a playlist by its place in that list, by name, or all songs", function()
        local ctx = boot()
        ctx:Slash("playlist 2")
        T.equal(ctx.ns.Settings:Get("playlist"), 3, "the second playlist, whose own number is 3")
        T.truthy(ctx:Said("Playing from: Fight night"))
        ctx:Slash("playlist CALM")
        T.equal(ctx.ns.Settings:Get("playlist"), 1)
        ctx:Slash("playlist fight night")
        T.equal(ctx.ns.Settings:Get("playlist"), 3)
        ctx:Slash("playlist all")
        T.equal(ctx.ns.Settings:Get("playlist"), 0)
        T.truthy(ctx:Said("Playing from: All songs"))
        ctx:Slash("playlist polka")
        T.equal(ctx.ns.Settings:Get("playlist"), 0)
        T.truthy(ctx:Said("No such playlist"))
        ctx:AssertNoErrors()
    end)

    T.it("says so when there are none", function()
        local data = library()
        data.playlists = nil
        local ctx = boot({ library = data })
        ctx:Slash("playlist")
        T.truthy(ctx:Said("The song library has no playlists."))
    end)

    T.it("sets the pause between songs", function()
        local ctx = boot()
        ctx:Slash("gap 0")
        T.equal(ctx.ns.Settings:Get("songGap"), 0)
        T.truthy(ctx:Said("Pause between songs: 0 s"))
        ctx:Slash("gap 10")
        T.equal(ctx.ns.Settings:Get("songGap"), 10)
        ctx.wow.chat = {}
        for _, bad in ipairs({ "gap 11", "gap -1", "gap 2.5", "gap soon", "gap" }) do
            ctx:Slash(bad)
            T.equal(ctx.ns.Settings:Get("songGap"), 10, bad)
        end
        T.truthy(ctx:Said("Give a whole number from 0 to 10."))
        T.truthy(ctx:Said("Pause between songs: 10 s"), "and says what it is now")
        ctx:AssertNoErrors()
    end)

    T.it("sets the wait before a picked song starts", function()
        local ctx = boot()
        ctx:Slash("lead 0")
        T.equal(ctx.ns.Settings:Get("leadTime"), 0)
        T.truthy(ctx:Said("A song you pick starts after: 0 s"))
        ctx:Slash("lead 6")
        T.equal(ctx.ns.Settings:Get("leadTime"), 0)
        T.truthy(ctx:Said("Give a whole number from 0 to 5."))
        ctx:AssertNoErrors()
    end)

    T.it("lists the new commands in the help", function()
        local ctx = boot()
        ctx:Slash("help")
        T.truthy(ctx:Said("/glp playlist"))
        T.truthy(ctx:Said("/glp gap"))
        T.truthy(ctx:Said("/glp lead"))
    end)
end)

T.describe("Playlists and waits: the window", function()
    local function open(ctx, page)
        ctx.ns.UI:ShowPage(page or "station")
        ctx.wow:Advance(0.2)
        return ctx.ns.UI.window.pages[page or "station"]
    end

    --- The settings page's control with that label.
    local function control(page, label)
        for _, entry in ipairs(page.controls) do
            if entry.label and entry.label:GetText() == label then
                return entry
            end
        end
        error("no control labelled " .. label, 2)
    end

    --- The Music page's sidebar row for `key`.
    local function source(page, key)
        for _, row in ipairs(page.sources.rows) do
            if row:IsShown() and row.item and row.item.key == key then
                return row
            end
        end
        error("no sidebar row " .. key, 2)
    end

    T.it("lets the DJ pick the playlist the booth plays from", function()
        local ctx = boot()
        local page = open(ctx, "dj")
        local playlist = page.booth.playlist
        T.truthy(playlist:IsShown())
        T.equal(playlist.button.label:GetText(), "All songs")
        local names = {}
        for _, option in ipairs(playlist.button:GetOptions()) do
            names[#names + 1] = option.text
        end
        T.same(names, { "All songs", "Calm", "Fight night" })

        playlist.button:Click()
        T.truthy(ctx.ns.UI.menu:IsShown(), "a click opens the list")
        local rows = ctx.ns.UI.menu.list.rows
        T.equal(rows[2].label:GetText(), "Calm")
        rows[2]:Click()
        ctx.wow:Advance(0.2)
        T.falsy(ctx.ns.UI.menu:IsShown(), "and choosing closes it")
        T.equal(ctx.ns.Settings:Get("playlist"), 1)
        T.equal(playlist.button.label:GetText(), "Calm")
        ctx:AssertNoErrors()
    end)

    T.it("lists every playlist on the Music page, with its songs in order", function()
        local ctx = boot()
        local page = open(ctx, "music")
        T.equal(page.listHeader:GetText(), "All songs (4)")
        source(page, "playlist:1"):Click()
        ctx.wow:Advance(0.2)
        T.equal(page.listHeader:GetText(), "Calm (2)")
        T.same(ids(page.list.items), { 5, 1 })
        T.equal(page.list.rows[1].title:GetText(), "Song Five")
        source(page, "playlist:3"):Click()
        ctx.wow:Advance(0.2)
        T.equal(page.listHeader:GetText(), "Fight night (3)")
        T.falsy(source(page, "playlist:3").remove:IsShown(), "a shipped playlist cannot be deleted")
        ctx:AssertNoErrors()
    end)

    T.it("plays the song that is clicked, and its playlist plays on when chosen in the booth", function()
        local ctx = onAir()
        ctx.ns.Settings:Set("playlist", 1)
        local page = open(ctx, "music")
        source(page, "playlist:1"):Click()
        ctx.wow:Advance(0.2)
        page.list.rows[1]:Click()
        T.equal(ctx:LastSent("S").track, 5, "the playlist's first song, not the song list's")
        T.equal(ctx:LastSent("S").next, 1)
        ctx:AssertNoErrors()
    end)

    T.it("plays a whole playlist with Play all, and queues one with Queue all", function()
        local ctx = onAir()
        ctx.ns.Settings:Set("autoplay", "off")
        local page = open(ctx, "music")
        source(page, "playlist:3"):Click()
        ctx.wow:Advance(0.2)
        T.equal(page.listHeader:GetText(), "Fight night (3)")
        page.playAll:Click()
        T.truthy(ctx:Said("Playing from the playlist Fight night."))
        T.equal(ctx.ns.Settings:Get("playlist"), 3, "it becomes the playlist the station plays from")
        T.equal(ctx.ns.Settings:Get("autoplay"), "order", "and the station plays on through it")
        T.equal(ctx:LastSent("S").track, 2)
        T.equal(ctx:LastSent("S").next, 8)
        T.equal(#ctx:Module("Booth"):GetView().queue, 0, "a playlist is not queued")
        -- Queue all adds its songs behind, in order.
        source(page, "playlist:1"):Click()
        ctx.wow:Advance(0.2)
        page.queueAll:Click()
        T.truthy(ctx:Said("Queued 2 track(s)."))
        T.same(ids(ctx:Module("Booth"):GetView().queue), { 5, 1 })
        T.equal(ctx.ns.Settings:Get("playlist"), 3, "the station's playlist stays")
        -- Part of a list is queued behind its first song instead.
        ctx:Module("Booth"):ClearQueue()
        source(page, "all"):Click()
        page.find:SetText("song")
        ctx.wow:Advance(0.2)
        page.playAll:Click()
        T.equal(ctx:LastSent("S").track, 1)
        T.equal(#ctx:Module("Booth"):GetView().queue, #page.list.items - 1)
        T.equal(ctx.ns.Settings:Get("playlist"), 3)
        ctx:AssertNoErrors()
    end)

    T.it("starts the station with a playlist, when the player says yes", function()
        local ctx = boot()
        local page = open(ctx, "music")
        source(page, "playlist:1"):Click()
        ctx.wow:Advance(0.2)
        page.playAll:Click()
        T.contains(ctx.wow.popups[#ctx.wow.popups].text1, "Start your station (My guild) and play Song Five?")
        T.equal(ctx.ns.Settings:Get("playlist"), 0, "nothing changes before the answer")
        ctx.wow:AcceptPopup()
        ctx.wow:Advance(11)
        T.truthy(ctx:Module("Booth"):IsOnAir())
        T.equal(ctx.ns.Settings:Get("playlist"), 1)
        T.equal(playing(ctx), 5)
        T.equal(ctx:LastSent("S").next, 1)
        ctx:AssertNoErrors()
    end)

    T.it("shows 'all songs' for a saved playlist that no longer exists", function()
        local ctx = boot({ saved = { schema = 2, settings = { playlist = 42 } } })
        local page = open(ctx, "dj")
        T.equal(page.booth.playlist.button.label:GetText(), "All songs")
        ctx:AssertNoErrors()
    end)

    T.it("shows no playlist choice to somebody who cannot DJ, but every song", function()
        local ctx = boot({
            player = { name = "Pat", realm = "Plain", rankIndex = 3 },
            saved = { schema = 2, settings = { playlist = 1 } }, -- from their time as an officer
        })
        local page = open(ctx, "dj")
        T.falsy(page.booth.playlist:IsShown())
        T.equal(open(ctx, "music").listHeader:GetText(), "All songs (4)")
        ctx:AssertNoErrors()
    end)

    T.it("has both waits on the settings page, under DJ", function()
        local ctx = boot()
        local page = open(ctx, "settings")
        ctx.ns.UI:ShowSettings("dj")
        local leadControl = control(page, "A song I pick starts:")
        T.equal(leadControl.button.label:GetText(), "3 s")
        leadControl:Step()
        leadControl:Step()
        T.equal(ctx.ns.Settings:Get("leadTime"), 5)
        leadControl:Step()
        T.equal(ctx.ns.Settings:Get("leadTime"), 0, "after the longest comes none")
        T.equal(leadControl.button.label:GetText(), "At once")

        local gapControl = control(page, "Pause between songs:")
        T.equal(gapControl.button.label:GetText(), "1 s")
        gapControl:Step(-1)
        T.equal(ctx.ns.Settings:Get("songGap"), 0)
        T.equal(gapControl.button.label:GetText(), "None")
        gapControl:Step(-1)
        T.equal(ctx.ns.Settings:Get("songGap"), 10)
        T.equal(gapControl.button.label:GetText(), "10 s")
        -- The menu offers every choice.
        gapControl.button:Click()
        T.equal(#ctx.ns.UI.menu.list.items, 11)
        ctx.ns.UI.menu.list.rows[3]:Click()
        T.equal(ctx.ns.Settings:Get("songGap"), 2)
        ctx:AssertNoErrors()
    end)

    T.it("shows a wait that was set by command", function()
        local ctx = boot()
        local page = open(ctx, "settings")
        ctx:Slash("gap 6")
        ctx.wow:Advance(0.2)
        T.equal(control(page, "Pause between songs:").button.label:GetText(), "6 s")
    end)
end)
