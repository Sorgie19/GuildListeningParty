-- The player's SoundCloud likes as the station's playlist: signed in to
-- SoundCloud through the companion app, a DJ picks "My SoundCloud likes" in
-- My station's Playlist drop-down. The app is asked for the likes, those
-- that can be played are kept as the playlist "My Likes" and become the
-- station's playlist, and they are looked up again each time a station
-- starts with them.

local T = require("framework")
local H = require("helpers")
local App = require("mocks.app")

local BASE = 1000000000000
local LIKES_LABEL = "My SoundCloud likes"

--- An officer with the companion app running, signed in to SoundCloud
--- unless `signedIn` is false.
local function withApp(signedIn)
    local ctx = H.Boot({ helpers = true, player = { name = "Olive", realm = "Officer", rankIndex = 1 } })
    local app = App.new(ctx.wow)
    app:Start()
    ctx.wow:Advance(5)
    if signedIn ~= false then
        app:Send(string.char(0x85, 1, 6) .. "Sorgie")
        ctx.wow:Advance(3)
    end
    return ctx, app
end

local function goOnAir(ctx)
    ctx:Module("Booth"):Request()
    ctx.wow:Advance(5)
end

--- The Playlist drop-down of My station, with the page open.
local function dropdown(ctx)
    ctx.ns.UI:ShowPage("dj")
    ctx.wow:Advance(0.2)
    return ctx.ns.UI.window.pages.dj.booth.playlist
end

local function texts(row)
    local out = {}
    for index, option in ipairs(row.button:GetOptions()) do
        out[index] = option.text
    end
    return out
end

--- The app answers the newest request for a list with `lines` (ITEMS).
local function answer(ctx, app, lines)
    local request = assert(app:Last(0x12), "the app was asked for a list")
    T.equal(request:byte(3), 2, "the likes")
    app:Send(string.char(0x86, request:byte(2), 0) .. lines)
    ctx.wow:Advance(3)
    return request
end

local THREE = "T\t11\t200\t0\tLiked one\tArtist\nT\t12\t30\t1\tA preview\tX\nT\t13\t90\t0\tLiked two\tY\n"

T.describe("SoundCloud likes: the choice on My station", function()
    T.it("is offered to a player who is signed in to SoundCloud, and to nobody else", function()
        local plain = H.Boot({ player = { name = "Olive", realm = "Officer", rankIndex = 1 } })
        goOnAir(plain)
        T.same(texts(dropdown(plain)), { "All songs", "Calm", "Fight night" })

        local ctx, app = withApp(false)
        goOnAir(ctx)
        local row = dropdown(ctx)
        T.same(texts(row), { "All songs", "Calm", "Fight night" }, "the app is there, but not signed in")
        app:Send(string.char(0x85, 1, 6) .. "Sorgie")
        ctx.wow:Advance(3)
        T.same(texts(row), { "All songs", "Calm", "Fight night", LIKES_LABEL })
        app:Send(string.char(0x85, 0, 0))
        ctx.wow:Advance(3)
        T.same(texts(row), { "All songs", "Calm", "Fight night" }, "signed out again")
        ctx:AssertNoErrors()
    end)

    T.it("asks the app for the likes, keeps what can be played, and plays from it", function()
        local ctx, app = withApp()
        goOnAir(ctx)
        local row = dropdown(ctx)
        row:Choose("likes")
        T.truthy(ctx:Said("Getting your SoundCloud likes..."))
        T.equal(row.button.label:GetText(), LIKES_LABEL, "shown as picked while they come")
        T.equal(ctx.ns.Settings:Get("playlist"), 0, "nothing changes before they have come")
        ctx.wow:Advance(1)
        answer(ctx, app, THREE)
        T.truthy(ctx:Said("Your station now plays from your SoundCloud likes: 2 track(s)."))
        T.truthy(ctx:Said("1 track(s) were left out"))
        local saved = ctx:DB().scPlaylists
        T.equal(#saved, 1)
        T.same(
            { saved[1].name, saved[1].source, saved[1].tracks },
            { "My Likes", "mine:likes", { 11, 13 } },
            "the playlist the Music page's Save all makes of the Likes list"
        )
        T.equal(ctx.ns.Settings:Get("playlist"), saved[1].id)
        T.equal(ctx:Module("Booth"):GetView().playlist.name, "My Likes")
        T.equal(row.button.label:GetText(), LIKES_LABEL)
        T.same(texts(row), { "All songs", "Calm", "Fight night", LIKES_LABEL }, "and it does not stand there twice")
        -- The station was on air with nothing playing: the first like goes
        -- on by itself, and the other follows.
        local booth = ctx:Module("Booth"):GetView()
        T.equal(booth.trackId, BASE + 11)
        T.equal(booth.next and booth.next.id, BASE + 13)
        ctx:AssertNoErrors()
    end)

    T.it("leaves the song that is on alone, and follows it with a like", function()
        local ctx, app = withApp()
        goOnAir(ctx)
        ctx:Module("Booth"):Play(2)
        ctx.wow:Advance(5)
        dropdown(ctx):Choose("likes")
        ctx.wow:Advance(1)
        answer(ctx, app, THREE)
        local booth = ctx:Module("Booth"):GetView()
        T.equal(booth.trackId, 2, "it plays on")
        T.equal(booth.next and booth.next.id, BASE + 11, "and a like comes next")
        ctx:AssertNoErrors()
    end)

    T.it("only keeps them for a player who is not on air", function()
        local ctx, app = withApp()
        ctx:Slash("playlist likes")
        ctx.wow:Advance(1)
        answer(ctx, app, THREE)
        T.truthy(ctx:Said("Your station now plays from your SoundCloud likes: 2 track(s)."))
        T.falsy(ctx:Module("Booth"):IsOnAir())
        T.isNil(ctx:Module("Player"):GetCurrent())
        ctx:AssertNoErrors()
    end)

    T.it("is picked again to bring the list up to date", function()
        local ctx, app = withApp()
        goOnAir(ctx)
        local row = dropdown(ctx)
        row:Choose("likes")
        ctx.wow:Advance(1)
        answer(ctx, app, THREE)
        local id = ctx.ns.Settings:Get("playlist")
        row:Choose("likes")
        ctx.wow:Advance(1)
        answer(ctx, app, "T\t14\t60\t0\tNew like\tZ\nT\t11\t200\t0\tLiked one\tArtist\n")
        T.truthy(ctx:Said("Your station now plays from your SoundCloud likes: 2 track(s)."))
        T.equal(ctx.ns.Settings:Get("playlist"), id, "the same playlist")
        T.same(ctx:DB().scPlaylists[1].tracks, { 14, 11 }, "as SoundCloud has them now")
        T.equal(#ctx:DB().scPlaylists, 1)
        ctx:AssertNoErrors()
    end)

    T.it("says why when the likes cannot be had, and leaves the playlist as it was", function()
        local ctx, app = withApp()
        goOnAir(ctx)
        ctx.ns.Settings:Set("playlist", 1)
        local row = dropdown(ctx)
        -- SoundCloud refuses (the app says "signed out").
        row:Choose("likes")
        ctx.wow:Advance(1)
        local request = assert(app:Last(0x12))
        app:Send(string.char(0x86, request:byte(2), 1))
        ctx.wow:Advance(3)
        T.equal(ctx.ns.Settings:Get("playlist"), 1)
        T.equal(row.button.label:GetText(), "Calm", "back to what the station plays from")
        -- No likes that can be played.
        row:Choose("likes")
        ctx.wow:Advance(1)
        answer(ctx, app, "T\t12\t30\t1\tA preview\tX\n")
        T.truthy(ctx:Said("You have no likes on SoundCloud that can be played here."))
        T.equal(ctx.ns.Settings:Get("playlist"), 1)
        T.equal(#ctx:DB().scPlaylists, 0)
        -- The app does not answer.
        row:Choose("likes")
        ctx.wow:Advance(20)
        T.truthy(ctx:Said("The companion app did not answer in time."))
        T.equal(row.button.label:GetText(), "Calm")
        ctx:AssertNoErrors()
    end)

    T.it("is not asked for twice while the first answer is on its way", function()
        local ctx, app = withApp()
        goOnAir(ctx)
        local row = dropdown(ctx)
        row:Choose("likes")
        ctx.wow:Advance(1)
        local first = assert(app:Last(0x12))
        row:Choose("likes")
        ctx.wow:Advance(1)
        T.equal(app:Last(0x12), first)
        T.equal(#app:Received(0x12), 1)
        ctx:AssertNoErrors()
    end)

    T.it("is picked with /glp playlist likes too", function()
        local ctx, app = withApp()
        goOnAir(ctx)
        ctx:Slash("playlist likes")
        T.truthy(ctx:Said("Getting your SoundCloud likes..."))
        ctx.wow:Advance(1)
        answer(ctx, app, THREE)
        T.equal(ctx:Module("Booth"):GetView().playlist.name, "My Likes")
        -- Without the app there is nobody to ask.
        local plain = H.Boot({ player = { name = "Olive", realm = "Officer", rankIndex = 1 } })
        plain:Slash("playlist likes")
        T.truthy(plain:Said("The companion app is not running."))
        ctx:AssertNoErrors()
    end)

    T.it("shows the playlist kept under its own name to a player who is signed out", function()
        local ctx, app = withApp()
        goOnAir(ctx)
        local row = dropdown(ctx)
        row:Choose("likes")
        ctx.wow:Advance(1)
        answer(ctx, app, THREE)
        app:Send(string.char(0x85, 0, 0))
        ctx.wow:Advance(3)
        T.same(texts(row), { "All songs", "Calm", "Fight night", "My Likes" })
        T.equal(row.button.label:GetText(), "My Likes", "and the station still plays from it")
        ctx:AssertNoErrors()
    end)
end)

T.describe("SoundCloud likes: looked up again when a station starts", function()
    --- A player whose station played from their likes (tracks 11 and 13)
    --- the last time, signed in, not yet on air.
    local function returning(signedIn)
        local ctx = H.Boot({
            helpers = true,
            player = { name = "Olive", realm = "Officer", rankIndex = 1 },
            saved = {
                settings = { playlist = 100001 },
                crate = {
                    { id = 11, title = "Liked one", artist = "Artist", duration = 200 },
                    { id = 13, title = "Liked two", artist = "Y", duration = 90 },
                },
                scPlaylists = { { id = 100001, name = "My Likes", tracks = { 11, 13 }, source = "mine:likes" } },
            },
        })
        local app = App.new(ctx.wow)
        app:Start()
        ctx.wow:Advance(5)
        if signedIn ~= false then
            app:Send(string.char(0x85, 1, 6) .. "Sorgie")
            ctx.wow:Advance(3)
        end
        return ctx, app
    end

    T.it("asks without a word, and plays what is liked now", function()
        local ctx, app = returning()
        T.isNil(app:Last(0x12), "not before the station starts")
        goOnAir(ctx)
        answer(ctx, app, "T\t14\t60\t0\tNew like\tZ\nT\t11\t200\t0\tLiked one\tArtist\n")
        T.same(ctx:DB().scPlaylists[1].tracks, { 14, 11 })
        T.equal(ctx.ns.Settings:Get("playlist"), 100001)
        T.falsy(ctx:Said("SoundCloud likes"), "nothing is said about it")
        T.equal(dropdown(ctx).button.label:GetText(), LIKES_LABEL)
        -- Once per start: nothing more is asked while the station is on.
        ctx.wow:Advance(120)
        T.equal(#app:Received(0x12), 1)
        ctx:AssertNoErrors()
    end)

    T.it("plays the list kept when SoundCloud cannot be asked", function()
        local ctx, app = returning()
        goOnAir(ctx)
        local request = assert(app:Last(0x12))
        app:Send(string.char(0x86, request:byte(2), 2))
        ctx.wow:Advance(3)
        T.same(ctx:DB().scPlaylists[1].tracks, { 11, 13 })
        T.falsy(ctx:Said("did not give your likes"), "a quiet look fails quietly")
        -- And an empty answer does not empty it.
        local again = returning()
        goOnAir(again)
        T.same(again:DB().scPlaylists[1].tracks, { 11, 13 })
        ctx:AssertNoErrors()
    end)

    T.it("does not ask when the station plays from something else, or nobody is signed in", function()
        local other, otherApp = returning()
        other.ns.Settings:Set("playlist", 1)
        goOnAir(other)
        T.isNil(otherApp:Last(0x12))

        local out, outApp = returning(false)
        goOnAir(out)
        T.isNil(outApp:Last(0x12))
        T.equal(out:Module("Booth"):GetView().playlist.name, "My Likes", "the list kept plays")
        other:AssertNoErrors()
        out:AssertNoErrors()
    end)
end)
