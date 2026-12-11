-- Where a fight song begins: a fight is short and a song's best part may be
-- minutes in, so a DJ says of a song of the fight playlist where it begins
-- when it plays as fight music. FIGHT carries those spots (a last field,
-- `offsets`), and each listener's own game begins the song there: a pull
-- starts on the part the DJ chose.

local T = require("framework")
local H = require("helpers")
local App = require("mocks.app")

local BASE = 1000000000000

local function current(ctx)
    return ctx:Module("Player"):GetCurrent()
end

local function fight(ctx)
    return ctx:Module("Fight")
end

local function now(ctx)
    return ctx:Module("Clock"):Now()
end

--- Olive is on air playing song 1 (101 s); Mo and Pat listen. Fight music
--- is as test_fight has it: playlist 3 is "Fight night" (song 2, 60 s),
--- playlist 1 is "Calm" (songs 5, 31 s, and 1). `starts` says where songs
--- begin in a fight, by number, before the station tells the room.
local function station(mode, playlist, starts, extra)
    local specs = {
        { name = "Olive", realm = "Officer", rankIndex = 1 },
        { name = "Mo", realm = "Member", rankIndex = 1 },
        { name = "Pat", realm = "Plain", rankIndex = 1 },
    }
    for _, spec in ipairs(specs) do
        for key, value in pairs((extra or {})[spec.name] or {}) do
            spec[key] = value
        end
    end
    local net = H.Network(specs)
    net:Advance(1)
    T.equal(net.Olive:Module("Booth"):Request(), "checking")
    net:Advance(4.5)
    net.Olive:Module("Booth"):Play(1)
    for id, at in pairs(starts or {}) do
        T.truthy(net.Olive:Module("Library"):SetFightStart(id, at))
    end
    net.Olive.ns.Settings:Set("fightPlaylist", playlist or 3)
    net.Olive.ns.Settings:Set("fightMode", mode or "boss")
    net:Advance(8)
    return net
end

local function fire(net, event, ...)
    for _, name in ipairs({ ... }) do
        net[name].wow:Fire(event)
    end
end

T.describe("Fight starts: kept with the songs", function()
    T.it("keeps a second for a stream, and the nearest ten seconds for a built-in song", function()
        local ctx = H.Boot()
        local Library = ctx:Module("Library")
        local set = assert(Library:AddRemote(111, "Sydney Set", "Dom", 7200))
        T.equal(Library:FightStart(set.id), 0, "its start, until something else is said")
        T.equal(Library:SetFightStart(set.id, 2530), 2530)
        T.equal(Library:FightStart(set.id), 2530)
        T.equal(Library:SetFightStart(1, 42), 40, "song 1 has a piece every ten seconds")
        T.equal(Library:FightStart(1), 40)
        T.same(ctx:DB().fightStarts, { { id = set.id, at = 2530 }, { id = 1, at = 40 } })
        -- Said again: the same entry, changed.
        T.equal(Library:SetFightStart(set.id, 61), 61)
        T.same(ctx:DB().fightStarts, { { id = set.id, at = 61 }, { id = 1, at = 40 } })
        -- Its start again: nothing is kept for the song.
        T.equal(Library:SetFightStart(1, 3), 0, "the nearest piece to three seconds is the start")
        T.equal(Library:SetFightStart(set.id, 0), 0)
        T.same(ctx:DB().fightStarts, {})
        ctx:AssertNoErrors()
    end)

    T.it("refuses a spot that is not in the song, and a song it does not have", function()
        local ctx = H.Boot()
        local Library = ctx:Module("Library")
        local set = assert(Library:AddRemote(111, "Sydney Set", "Dom", 7200))
        local function refused(id, position, reason)
            local at, why = Library:SetFightStart(id, position)
            T.isNil(at, tostring(position))
            T.equal(why, reason)
        end
        refused(set.id, 7200, "past")
        refused(set.id, 99999, "past")
        refused(1, 101, "past")
        refused(999, 10, "unknown")
        refused(set.id, -1, "unknown")
        refused(set.id, "soon", "unknown")
        T.equal(Library:SetFightStart(set.id, 7199), 7199, "the last second is in it")
        T.equal(Library:SetFightStart(1, 99), 90, "the last piece of song 1 starts at 1:30")
        ctx:AssertNoErrors()
    end)

    T.it("says LIBRARY_CHANGED only when something changed", function()
        local ctx = H.Boot()
        local Library = ctx:Module("Library")
        local count = 0
        ctx.ns.Events:Subscribe("LIBRARY_CHANGED", function()
            count = count + 1
        end, {})
        Library:SetFightStart(1, 40)
        Library:SetFightStart(1, 41)
        Library:SetFightStart(1, 38)
        T.equal(count, 1)
        Library:SetFightStart(1, 0)
        T.equal(count, 2)
    end)

    T.it("survives a reload, and loses what is unusable", function()
        local ctx = H.Boot({
            saved = {
                crate = { { id = 111, title = "Sydney Set", artist = "Dom", duration = 7200 } },
                fightStarts = {
                    { id = BASE + 111, at = 2530 },
                    { id = 1, at = 40 },
                    { id = 1, at = 50 }, -- said twice
                    { id = 2, at = 0 }, -- its start: not kept
                    { id = 2, at = 12.5 },
                    { id = 5, at = 43200 },
                    { id = 7000000, at = 10 }, -- neither a built-in song nor a stream
                    { id = "x", at = 10 },
                    "nonsense",
                },
            },
        })
        T.same(ctx:DB().fightStarts, { { id = BASE + 111, at = 2530 }, { id = 1, at = 40 } })
        T.truthy(ctx.ns.Bootstrap.loadReport.repairs >= 7)
        local Library = ctx:Module("Library")
        T.equal(Library:FightStart(BASE + 111), 2530)
        T.equal(Library:FightStart(1), 40)
        local other = H.Boot({ saved = { fightStarts = "nope" } })
        T.same(other:DB().fightStarts, {})
        ctx:AssertNoErrors()
    end)

    T.it("counts a spot the song no longer has as its start", function()
        local ctx = H.Boot({
            saved = {
                crate = { { id = 111, title = "Short now", artist = "", duration = 60 } },
                fightStarts = { { id = BASE + 111, at = 2530 }, { id = 1, at = 45 }, { id = 2, at = 50 } },
            },
        })
        local Library = ctx:Module("Library")
        T.equal(Library:FightStart(BASE + 111), 0, "past the end of the track as it is now")
        T.equal(Library:FightStart(1), 0, "no piece of song 1 starts at 0:45")
        T.equal(Library:FightStart(2), 50)
        T.equal(Library:FightStart(6), 0, "a song this copy does not have")
    end)

    T.it("forgets a saved track's spot with the track", function()
        local ctx = H.Boot()
        local Library = ctx:Module("Library")
        local set = assert(Library:AddRemote(111, "Sydney Set", "Dom", 7200))
        Library:SetFightStart(set.id, 2530)
        Library:SetFightStart(1, 40)
        T.truthy(Library:RemoveRemote(set.id))
        T.same(ctx:DB().fightStarts, { { id = 1, at = 40 } })
        assert(Library:AddRemote(111, "Sydney Set", "Dom", 7200))
        T.equal(Library:FightStart(set.id), 0, "saved again, it begins at its start")
    end)
end)

T.describe("Fight starts: on the wire", function()
    local Comm = H.Boot({ login = false }):Module("Comm")
    local plain = "2;F;1796000000;1;1000000000111:7200,12:95"

    T.it("says where fight songs begin in a last field of FIGHT, and nothing when that is their start", function()
        local message = { station = 1796000000, mode = 1, tracks = "1000000000111:7200,12:95" }
        T.equal(Comm.Encode("F", message), plain, "byte for byte what it was before")
        message.offsets = ""
        T.equal(Comm.Encode("F", message), plain)
        message.offsets = "1:2530"
        T.equal(Comm.Encode("F", message), plain .. ";1:2530")
        T.equal(Comm.Decode(plain).offsets, "")
        T.equal(Comm.Decode(plain .. ";1:2530").offsets, "1:2530")
        T.equal(Comm.Decode(plain .. ";1:2530,2:40").offsets, "1:2530,2:40")
        T.equal(Comm.Decode(plain .. ";1:2530;later").offsets, "1:2530", "what a later version adds is ignored")
        for _, offsets in ipairs({ "0:10", "9:10", "1:0", "1:43201", "1", "1:10,", "a:b" }) do
            T.isNil(Comm.Decode(plain .. ";" .. offsets), offsets)
        end
    end)

    T.it("is sent by the host with the songs' places in the list", function()
        local ctx = H.Boot()
        ctx:Module("Comm"):SendFight(1796000000, 1, {
            { track = 5, duration = 31 },
            { track = BASE + 111, duration = 7200, offset = 2530 },
            { track = 1, duration = 101, offset = 40 },
        }, "guild")
        ctx.wow:Advance(1)
        local sent = ctx:Sent("F")
        T.equal(sent[#sent].text, "2;F;1796000000;1;5:31,1000000000111:7200,1:101;2:2530,3:40")
    end)
end)

T.describe("Fight starts: the host's word", function()
    T.it("tells the room where its fight songs begin", function()
        local net = station("boss", 1, { [1] = 40 })
        local sent = net.Olive:LastSent("F")
        T.same({ sent.mode, sent.tracks, sent.offsets }, { 1, "5:31,1:101", "2:40" })
        local known = net.Mo:Module("Station"):GetSession().fight
        T.same(known, {
            mode = 1,
            songs = { { track = 5, duration = 31 }, { track = 1, duration = 101, offset = 40 } },
        })
        net:AssertNoErrors()
    end)

    T.it("tells it again, a second later, when a spot changes", function()
        local net = station("boss", 1)
        T.equal(net.Olive:LastSent("F").offsets, "")
        net.Olive:ClearSent()
        net.Olive:Module("Library"):SetFightStart(5, 20)
        net:Advance(0.5)
        T.equal(#net.Olive:Sent("F"), 0, "not at once: the DJ may still be typing others")
        net:Advance(1.5)
        T.equal(net.Olive:LastSent("F").offsets, "1:20")
        T.equal(net.Mo:Module("Station"):GetSession().fight.songs[1].offset, 20)
        -- Back to its start: said too.
        net.Olive:Module("Library"):SetFightStart(5, 0)
        net:Advance(2)
        T.equal(net.Olive:LastSent("F").offsets, "")
        T.isNil(net.Mo:Module("Station"):GetSession().fight.songs[1].offset)
        net:AssertNoErrors()
    end)

    T.it("says nothing new for a song that is not fight music", function()
        local net = station("boss", 3) -- song 2 only
        net.Olive:ClearSent()
        net.Olive:Module("Library"):SetFightStart(5, 20)
        net:Advance(3)
        T.equal(#net.Olive:Sent("F"), 0)
    end)

    T.it("a listener leaves out a spot that is not inside its song", function()
        local net = station("boss", 1)
        local Olive = net.Olive
        Olive:Module("Comm")
            :Queue("F", string.format("2;F;%d;1;5:31,1:101;1:31,2:100,3:10", Olive:Module("Booth").station), "guild")
        net:Advance(1)
        local songs = net.Mo:Module("Station"):GetSession().fight.songs
        T.isNil(songs[1].offset, "at the song's end")
        T.equal(songs[2].offset, 100)
        T.equal(#songs, 2, "and there is no third song")
        net:AssertNoErrors()
    end)
end)

T.describe("Fight starts: in a fight", function()
    T.it("begins a built-in fight song at its spot, with the piece that starts there", function()
        local net = station("boss", 3, { [2] = 30 }) -- song 2 (60 s) from 0:30
        fire(net, "ENCOUNTER_START", "Mo", "Pat")
        local startAt = fight(net.Mo).active.startAt
        net:Advance(1.25)
        for _, name in ipairs({ "Mo", "Pat" }) do
            local playing = current(net[name])
            T.equal(playing.trackId, 2, name)
            T.equal(playing.part, 3, name .. ": the piece that starts 30 s in")
            T.equal(playing.key, "fight:2:" .. startAt, name)
        end
        local view = net.Mo:Module("Station"):GetView()
        T.truthy(view.fight)
        T.truthy(view.elapsed >= 30 and view.elapsed < 32, "the window shows where in the song it is")
        net:AssertNoErrors()
    end)

    T.it("gives a song begun partway the time that is heard of it, then the next song", function()
        -- Song 5 (31 s) from 0:20: 11 s are heard. Song 1 (101 s) from 0:40: 61 s.
        local net = station("boss", 1, { [5] = 20, [1] = 40 })
        fire(net, "ENCOUNTER_START", "Mo", "Pat")
        local active = fight(net.Mo).active
        local startAt = active.startAt
        T.equal(active.cycle, (11 + 1) + (61 + 1))
        local first, second = active.songs[1], active.songs[2]
        local function heard(song)
            return song.duration - song.offset
        end
        local function at(seconds)
            net:Advance(startAt + seconds - now(net.Mo))
            local playing = current(net.Mo)
            return playing.trackId, playing.key, playing.part
        end
        local turn = heard(first) + 1
        T.same({ at(1) }, { first.track, "fight:" .. first.track .. ":" .. startAt, first.offset / 10 })
        T.same(
            { at(turn + 1) },
            { second.track, "fight:" .. second.track .. ":" .. (startAt + turn), second.offset / 10 },
            "the second song, at its own spot, when the first has ended"
        )
        local round = turn + heard(second) + 1
        T.same(
            { at(round + 1) },
            { first.track, "fight:" .. first.track .. ":" .. (startAt + round), first.offset / 10 },
            "round again, from its spot again"
        )
        T.equal(current(net.Pat).key, current(net.Mo).key, "still together")
        net:AssertNoErrors()
    end)

    T.it("plays the DJ's own fight music from its spot too", function()
        local net = station("boss", 3, { [2] = 30 })
        fire(net, "ENCOUNTER_START", "Olive")
        net:Advance(1.25)
        T.same({ current(net.Olive).trackId, current(net.Olive).part }, { 2, 3 })
        T.equal(current(net.Mo).trackId, 1, "the station goes on for the others")
        net:AssertNoErrors()
    end)

    T.it("a listener who joins the fight late comes in where the song has got to", function()
        local net = station("boss", 3, { [2] = 30 })
        fire(net, "ENCOUNTER_START", "Mo")
        local startAt = fight(net.Mo).active.startAt
        -- Tuned out when it began, and back twelve seconds into the fight.
        net.Mo.ns.Settings:Set("tunedIn", false)
        net:Advance(12)
        T.falsy(fight(net.Mo).active, "tuning out ended it here")
        net.Mo.ns.Settings:Set("tunedIn", true)
        fire(net, "ENCOUNTER_START", "Mo")
        net:Advance(1.25)
        local playing = current(net.Mo)
        T.equal(playing.trackId, 2)
        T.truthy(fight(net.Mo).active.startAt > startAt)
        T.equal(playing.part, 3, "a new fight for this copy: from the spot again")
        net:AssertNoErrors()
    end)

    --- Olive's fight playlist is a saved SoundCloud playlist of one track
    --- (90 s), which begins 42 s in as fight music.
    local function soundcloud(extra)
        local net = station("off", 0, nil, extra)
        local Library = net.Olive:Module("Library")
        local track = assert(Library:AddRemote(111, "Boss Theme", "", 90))
        local playlist = assert(Library:SavePlaylist("Boss", { track }))
        T.equal(Library:SetFightStart(track.id, 42), 42)
        net.Olive.ns.Settings:Set("fightPlaylist", playlist.id)
        net.Olive.ns.Settings:Set("fightMode", "boss")
        net:Advance(2)
        return net
    end

    T.it("hands the companion app a stream that begins at its spot, round after round", function()
        local net = soundcloud({ Mo = { helpers = true } })
        T.equal(net.Olive:LastSent("F").offsets, "1:42")
        local app = App.new(net.Mo.wow)
        app:Start()
        net:Advance(5)
        fire(net, "ENCOUNTER_START", "Mo")
        local startAt = fight(net.Mo).active.startAt
        net:Advance(1.5)
        local state = App.ReadState(assert(app:Last(0x03)))
        -- The song's first second lies 42 s before the fight: the app begins 42 s in.
        T.same(
            { state.current.track, state.current.startAtMs, state.current.offsetS },
            { 111, (startAt - 42) * 1000, 42 }
        )
        -- 48 s are heard, a second of silence, and it begins at its spot again.
        T.same(
            { state.next.track, state.next.startAtMs, state.next.offsetS },
            { 111, (startAt + 48 + 1 - 42) * 1000, 42 }
        )
        T.equal(current(net.Mo).trackId, BASE + 111)
        net:AssertNoErrors()
    end)

    T.it("a copy that was told no spots plays the songs from their start", function()
        -- What a listener on a version from before this hears: the same
        -- message without its last field.
        local net = station("boss", 3, { [2] = 30 })
        local text = net.Olive:Sent("F")[#net.Olive:Sent("F")].text
        T.truthy(text:find(";1:30$"), text)
        local older = assert(net.Pat:Module("Comm").Decode((text:gsub(";1:30$", ""))))
        net.Pat:Module("Fight"):OnFight(net.Pat:Module("Station"):GetSession().djKey, older, "guild")
        fire(net, "ENCOUNTER_START", "Mo", "Pat")
        net:Advance(1.25)
        T.same({ current(net.Mo).trackId, current(net.Mo).part }, { 2, 3 })
        T.equal(current(net.Pat).trackId, 2)
        T.isNil(current(net.Pat).part, "from its beginning")
        net:AssertNoErrors()
    end)
end)

T.describe("Fight starts: the Music page and My station", function()
    --- Olive, on air with "Calm" (songs 5 and 1) as her fight playlist,
    --- looks at that playlist on the Music page.
    local function atFightList()
        local net = station("boss", 1)
        local ctx = net.Olive
        ctx.ns.UI:ShowPage("music")
        local page = ctx.ns.UI.window.pages.music
        ctx.ns.UI.ShowMusicSource(page, "playlist:1")
        ctx.wow:Advance(0.2)
        return net, ctx, page
    end

    local function type(box, text)
        box:SetFocus()
        box:SetText(text)
    end

    T.it("shows a box on every row of the fight playlist, and on no other list", function()
        local net, ctx, page = atFightList()
        local rows = page.list.rows
        T.equal(rows[1].title:GetText():match("Song %a+"), "Song Five")
        T.truthy(rows[1].start:IsShown() and rows[2].start:IsShown())
        T.equal(rows[1].start:GetText(), "")
        T.contains(page.listHeader:GetText(), "Fight playlist")
        T.contains(page.strip.text:GetText(), "Type in a song's box where it begins in a fight")
        -- Its tooltip says what it is for, and what a built-in song can do.
        rows[1].start:GetScript("OnEnter")(rows[1].start)
        local tip = table.concat(ctx.env.GameTooltip.__lines, " | ")
        T.contains(tip, "Begins at, in a fight")
        T.contains(tip, "every ten seconds")
        -- Another list: no boxes, and nothing said about fights.
        ctx.ns.UI.ShowMusicSource(page, "all")
        ctx.wow:Advance(0.2)
        T.falsy(rows[1].start:IsShown())
        T.falsy(page.listHeader:GetText():find("Fight playlist", 1, true))
        -- Another playlist picked for fights: this one has the boxes no more.
        ctx.ns.UI.ShowMusicSource(page, "playlist:1")
        ctx.ns.Settings:Set("fightPlaylist", 3)
        ctx.wow:Advance(0.2)
        T.falsy(rows[1].start:IsShown())
        net:AssertNoErrors()
    end)

    T.it("keeps what is typed on Enter, says so, and tells the room", function()
        local net, ctx, page = atFightList()
        local box = page.list.rows[2].start -- song 1
        type(box, "0:42")
        box:GetScript("OnEnterPressed")(box)
        T.falsy(box:HasFocus())
        T.equal(ctx:Module("Library"):FightStart(1), 40)
        T.equal(box:GetText(), "0:40", "the box shows what was kept")
        T.truthy(ctx:Said("In a fight, Song One now begins at 0:40: the nearest spot"))
        T.contains(page.strip.text:GetText(), "Song One now begins at 0:40")
        net:Advance(2)
        T.equal(net.Olive:LastSent("F").offsets, "2:40")
        T.equal(net.Mo:Module("Station"):GetSession().fight.songs[2].offset, 40)
        -- An exact spot is said plainly; emptying the box is its start again.
        type(box, "50")
        box:GetScript("OnEnterPressed")(box)
        T.truthy(ctx:Said("In a fight, Song One now begins at 0:50."))
        type(box, "")
        box:GetScript("OnEnterPressed")(box)
        T.equal(ctx:Module("Library"):FightStart(1), 0)
        T.truthy(ctx:Said("In a fight, Song One now begins at its start."))
        net:AssertNoErrors()
    end)

    T.it("keeps it when the box is left, and brings back what it said on Escape", function()
        local net, ctx, page = atFightList()
        local box = page.list.rows[1].start -- song 5 (31 s)
        type(box, "0:20")
        box:ClearFocus()
        T.equal(ctx:Module("Library"):FightStart(5), 20)
        type(box, "0:10")
        box:GetScript("OnEscapePressed")(box)
        T.equal(ctx:Module("Library"):FightStart(5), 20)
        T.equal(box:GetText(), "0:20")
        net:AssertNoErrors()
    end)

    T.it("says why a time is not kept", function()
        local net, ctx, page = atFightList()
        local box = page.list.rows[1].start -- song 5 (31 s)
        type(box, "soon")
        box:GetScript("OnEnterPressed")(box)
        T.truthy(ctx:Said("Type a time like 42:10 or 1:02:30."))
        T.equal(box:GetText(), "", "and the box says what holds")
        type(box, "0:45")
        box:GetScript("OnEnterPressed")(box)
        T.truthy(ctx:Said("That is past the end of the song, which is 0:31 long."))
        T.equal(ctx:Module("Library"):FightStart(5), 0)
        net:AssertNoErrors()
    end)

    T.it("drops what is being typed when the row comes to show another song", function()
        local net, ctx, page = atFightList()
        local box = page.list.rows[1].start
        type(box, "0:20")
        ctx.ns.UI.ShowMusicSource(page, "all") -- the rows are drawn for another list
        ctx.wow:Advance(0.2)
        T.falsy(box:HasFocus())
        T.equal(ctx:Module("Library"):FightStart(5), 0)
        T.equal(ctx:Module("Library"):FightStart(1), 0)
        net:AssertNoErrors()
    end)

    T.it("leads there from My station, once a fight playlist is picked", function()
        local net = station("boss", 0)
        local ctx = net.Olive
        ctx.ns.UI:ShowPage("dj")
        local booth = ctx.ns.UI.window.pages.dj.booth
        T.falsy(booth.fightStarts:IsShown(), "no fight playlist: nothing to fine-tune")
        ctx.ns.Settings:Set("fightPlaylist", 3)
        ctx.wow:Advance(0.2)
        T.truthy(booth.fightStarts:IsShown())
        T.equal(booth.fightStarts.label:GetText(), "Start times")
        booth.fightStarts:Click()
        ctx.wow:Advance(0.2)
        local music = ctx.ns.UI.window.pages.music
        T.truthy(music:IsShown())
        T.equal(music.source, "playlist:3")
        T.truthy(music.list.rows[1].start:IsShown())
        net:AssertNoErrors()
    end)
end)
