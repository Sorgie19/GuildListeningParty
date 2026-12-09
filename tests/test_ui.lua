-- User interface smoke tests. The widget mock is strict: calling a method
-- that the real widget type does not have on the Forever client raises, so
-- building and redrawing every view here catches API mistakes that would
-- otherwise only show up in game.

local T = require("framework")
local H = require("helpers")
local App = require("mocks.app")

local RIVAL = { name = "Rita", realm = "Rival" }

local function officer(options)
    options = options or {}
    options.player = { name = "Olive", realm = "Officer", rankIndex = 1 }
    local ctx = H.Boot(options)
    ctx.wow:AddGuildMember(RIVAL, 1)
    ctx:Module("Roster"):ScanRoster()
    return ctx
end

--- Opens a page ("now" when not given). Returns the window and the page.
local function open(ctx, page)
    ctx.ns.UI:ShowPage(page or "now")
    ctx.wow:Advance(0.2)
    return ctx.ns.UI.window, ctx.ns.UI.window.pages[page or "now"]
end

local function now(ctx)
    return math.floor(ctx.wow.time)
end

local function goOnAir(ctx)
    ctx:Module("Booth"):Request()
    ctx.wow:Advance(5)
end

--- The Music page's sidebar row for `key`, or nil.
local function source(page, key)
    for _, row in ipairs(page.sources.rows) do
        if row:IsShown() and row.item and row.item.key == key then
            return row
        end
    end
    return nil
end

local function titles(list)
    local out = {}
    for _, row in ipairs(list.rows) do
        if row:IsShown() then
            out[#out + 1] = row.title:GetText()
        end
    end
    return out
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

--- An officer with the companion app running.
local function withApp(options)
    options = options or {}
    options.helpers = true
    local ctx = officer(options)
    local app = App.new(ctx.wow, { hello = options.hello })
    if options.app ~= false then
        app:Start()
        ctx.wow:Advance(5)
    end
    return ctx, app
end

T.describe("Window: the look", function()
    T.it("draws text in the Inter font the addon ships", function()
        local ctx = H.Boot()
        local window = open(ctx)
        local path, height = window.title:GetFont()
        T.equal(path, "Interface\\AddOns\\GuildListeningParty\\Media\\Fonts\\Inter-Bold.ttf")
        T.equal(height, 13)
        T.equal(
            (window.tabs.now.label:GetFont()),
            "Interface\\AddOns\\GuildListeningParty\\Media\\Fonts\\Inter-SemiBold.ttf"
        )
        ctx:AssertNoErrors()
    end)

    T.it("sizes text to whole screen pixels, so it is not drawn soft", function()
        local ctx = H.Boot()
        local Theme = ctx.ns.UI.Theme
        -- 1080 pixels for 768 / 0.64 units: 0.8533 of a unit is one pixel.
        ctx.env.GetPhysicalScreenSize = function()
            return 1920, 1080
        end
        ctx.env.GetScreenHeight = function()
            return 768 / 0.64
        end
        local perUnit = Theme.PixelsPerUnit()
        T.truthy(math.abs(perUnit - 0.9) < 1e-9, perUnit)
        local size = Theme.CrispSize(12)
        T.truthy(math.abs(size * perUnit - 11) < 1e-9, "12 units is 10.8 pixels: drawn at 11")
        ctx.env.GetPhysicalScreenSize, ctx.env.GetScreenHeight = nil, nil
        T.equal(Theme.CrispSize(12), 12, "unchanged when the game does not say")
    end)

    T.it("loads every face of the font as the addon loads, before any window is built", function()
        local ctx = H.Boot()
        local Theme = ctx.ns.UI.Theme
        for name, path in pairs(Theme.faces) do
            T.equal((Theme.preloaded[name]:GetFont()), path, name)
        end
        T.isNil(ctx.ns.UI.window, "no window yet")
    end)

    T.it("falls back to the game's own font when the game has not found Inter yet", function()
        local ctx = H.Boot()
        local Theme = ctx.ns.UI.Theme
        local label = ctx.env.CreateFrame("Frame"):CreateFontString(nil, "OVERLAY", Theme.Template("body"))
        T.truthy(Theme.ApplyFont(label, "body"))
        -- A game updated without a restart: new files are not found yet.
        label.__factory.fontsMissing = true
        local other = ctx.env.CreateFrame("Frame"):CreateFontString(nil, "OVERLAY", Theme.Template("body"))
        T.falsy(Theme.ApplyFont(other, "body"))
        T.isNil(other:GetFont(), "left on the game font it was made with")
        label.__factory.fontsMissing = false
        ctx:AssertNoErrors()
    end)

    T.it("ships the font with its licence", function()
        for _, name in ipairs({
            "Inter-Regular.ttf",
            "Inter-Medium.ttf",
            "Inter-SemiBold.ttf",
            "Inter-Bold.ttf",
            "Inter-LICENSE.txt",
        }) do
            T.truthy(H.ReadFile(H.ADDON_DIR .. "/Media/Fonts/" .. name), name)
        end
        T.contains(H.ReadFile(H.ADDON_DIR .. "/Media/Fonts/Inter-LICENSE.txt"), "SIL Open Font License")
    end)

    T.it("gives each song a cover tile of its own colour, grey with nothing on", function()
        local ctx = H.Boot()
        local cover = ctx.ns.UI.Cover(ctx.env.CreateFrame("Frame"), 40)
        T.equal(cover.colorName, "panelRaised")
        cover:SetTrack(7)
        local seven = cover.colorName
        T.truthy(seven:match("^cover%d$"), seven)
        cover:SetTrack(8)
        T.truthy(cover.colorName ~= seven, "the next song looks different")
        cover:SetTrack(7)
        T.equal(cover.colorName, seven, "the same song always gets the same colour")
        cover:SetTrack(1000000000293)
        T.truthy(cover.colorName:match("^cover%d$"), "a SoundCloud track too")
        cover:SetTrack(7, true)
        T.equal(cover.colorName, "coverFight")
        cover:SetTrack(nil)
        T.equal(cover.colorName, "panelRaised")
    end)

    T.it("styles buttons: square and flat, the main action in the accent colour", function()
        local ctx = H.Boot()
        local UI = ctx.ns.UI
        local parent = ctx.env.CreateFrame("Frame")
        local button = UI.Button(parent, "Play", 60, 22):SetStyle("primary")
        T.equal(button.style, "primary")
        T.truthy(button.fill:IsShown())
        local ghost = UI.Button(parent, "", 22, 22):SetStyle("ghost"):SetGlyph("close")
        T.falsy(ghost.fill:IsShown(), "a ghost button has no fill until the mouse is over it")
        T.equal(ghost.glyph.kind, "close")
        T.equal(UI.Button(parent, "x", 10, 10):SetStyle("nonsense").style, "secondary")
        ctx:AssertNoErrors()
    end)
end)

T.describe("Window: lists and menus", function()
    T.it("shows every row a list was sized for, though the game reports a hair less", function()
        local ctx = H.Boot()
        local UI = ctx.ns.UI
        local list = UI.List(ctx.env.UIParent, 20, function(parent)
            return ctx.env.CreateFrame("Frame", nil, parent)
        end, function() end)
        list:SetHeight(39.99) -- two rows of 20, as the game measures them
        list:SetItems({ "one", "two" })
        T.equal((list:VisibleCount()), 2)
        T.truthy(list.rows[1]:IsShown() and list.rows[2]:IsShown())
        T.falsy(list.track:IsShown(), "nothing to scroll")
        list:SetItems({ "one", "two", "three" })
        T.truthy(list.track:IsShown(), "a third does not fit")
        list:SetHeight(59) -- not three rows: a row cut off is not shown
        T.equal((list:VisibleCount()), 3)
        list:SetHeight(58.5)
        T.equal((list:VisibleCount()), 2)
        ctx:AssertNoErrors()
    end)

    T.it("opens a menu of two choices with both showing", function()
        local ctx = officer()
        ctx:SetGroup({ members = { RIVAL, ctx.wow.player }, leader = RIVAL, raid = false })
        ctx.wow:Advance(5)
        local _, page = open(ctx, "dj")
        local room = page.booth.room
        T.truthy(room:IsShown(), "guild and party: a choice")
        room.button:Click()
        local menu = ctx.ns.UI.menu
        T.truthy(menu:IsShown())
        T.equal(#menu.list.items, 2)
        -- The menu is as tall as its rows; the game says a hair less.
        menu.list:SetHeight(menu:GetHeight() - 8 - 0.01)
        menu.list:Refresh()
        T.truthy(menu.list.rows[1]:IsShown() and menu.list.rows[2]:IsShown())
        T.same({ menu.list.rows[1].label:GetText(), menu.list.rows[2].label:GetText() }, { "My guild", "My party" })
        T.falsy(menu.list.track:IsShown(), "no scroll bar for two choices")
        ctx:AssertNoErrors()
    end)
end)

T.describe("Window: tabs", function()
    T.it("opens on Now Playing and switches between its five pages", function()
        local ctx = H.Boot()
        local window, page = open(ctx)
        T.truthy(window:IsShown())
        T.truthy(page:IsShown())
        T.same({
            window.tabs.now.label:GetText(),
            window.tabs.stations.label:GetText(),
            window.tabs.dj.label:GetText(),
            window.tabs.music.label:GetText(),
            window.tabs.settings.label:GetText(),
        }, { "Now Playing", "Stations", "My station", "Music", "Settings" })
        for _, name in ipairs({ "music", "stations", "dj", "settings", "now" }) do
            window.tabs[name]:Click()
            for other, frame in pairs(window.pages) do
                T.equal(frame:IsShown(), other == name, name .. " / " .. other)
            end
            T.truthy(window.tabs[name].active)
        end
        -- The names of the old pages still work.
        ctx.ns.UI:ShowPage("station")
        T.truthy(window.pages.now:IsShown())
        ctx.ns.UI:ShowPage("soundcloud")
        T.truthy(window.pages.music:IsShown())
        ctx.ns.UI:ShowPage("listeners")
        T.truthy(window.pages.now:IsShown(), "who listens is on Now Playing")
        ctx.ns.UI:ShowPage("global")
        T.truthy(window.pages.stations:IsShown())
        ctx.ns.UI:ShowPage("booth")
        T.truthy(window.pages.dj:IsShown())
        T.equal(window.version:GetText(), "v0.1.0")
        -- Each link says what its page is for.
        for name, tab in pairs(window.tabs) do
            tab:GetScript("OnEnter")(tab)
            T.truthy(ctx.env.GameTooltip:IsShown(), name)
            tab:GetScript("OnLeave")(tab)
        end
        T.equal(window.tabs.dj.badge:GetText(), "", "no mark while the player is off air")
        ctx:AssertNoErrors()
    end)

    T.it("puts the pages in a sidebar: the page showing is marked, the others are not", function()
        local ctx = H.Boot()
        local window = open(ctx)
        T.truthy(window.sidebar:IsShown())
        for name, tab in pairs(window.tabs) do
            T.equal(tab:GetParent(), window.sidebar, name)
            T.equal(tab.bar:IsShown(), name == "now", name)
        end
        window.tabs.music:Click()
        T.truthy(window.tabs.music.bar:IsShown())
        T.falsy(window.tabs.now.bar:IsShown())
        T.equal(window.version:GetParent(), window.sidebar, "the version sits at the bottom of the sidebar")
        ctx:AssertNoErrors()
    end)

    T.it("closes with its button and with Escape", function()
        local ctx = H.Boot()
        local window = open(ctx)
        local listed = false
        for _, name in ipairs(ctx.env.UISpecialFrames) do
            listed = listed or name == "GuildListeningPartyWindow"
        end
        T.truthy(listed, "registered for Escape")
        window.closeButton:Click()
        T.falsy(window:IsShown())
    end)

    T.it("mentions a newer version when a guild member has one", function()
        local ctx = officer()
        local window = open(ctx)
        ctx:AddonMessage(RIVAL, "2;Q;0.4.0")
        ctx.wow:Advance(0.5)
        T.contains(window.version:GetText(), "Update available: 0.4.0")
    end)

    T.it("stops its timer when the window is closed", function()
        local ctx = H.Boot()
        local window = open(ctx)
        T.truthy(ctx:Module("Scheduler"):HasTicker("ui.progress"))
        window:Hide()
        T.falsy(ctx:Module("Scheduler"):HasTicker("ui.progress"))
    end)
end)

T.describe("Window: Now Playing", function()
    T.it("shows an off-air station", function()
        local ctx = H.Boot()
        local _, page = open(ctx)
        T.equal(page.now.status:GetText(), "Off air")
        T.equal(page.now.title:GetText(), "Nobody is on air")
        T.equal(page.now.hint:GetText(), "You will hear the station when a DJ goes on air.")
        T.equal(page.tune.label:GetText(), "Tune out")
        T.equal(page.upnext.next:GetText(), "Nothing: nobody is on air.")
        T.falsy(page.upnext.manage:IsShown(), "only a DJ has a station to go to")
        T.falsy(page.now.fix:IsShown(), "and nothing a click would put right")
        T.equal(page.listHeader:GetText(), "Listening (0)")
        T.equal(page.empty:GetText(), "Tune in to a station to see who listens to it.")
        T.isNil(page.booth, "the DJ's controls are on My station")
        ctx:AssertNoErrors()
    end)

    T.it("tells a member why there are no DJ controls", function()
        local ctx = H.Boot()
        local _, page = open(ctx, "dj")
        T.falsy(page.booth.air:IsShown())
        T.truthy(page.booth.hint:IsShown())
        T.contains(page.booth.hint:GetText(), "Only the guild master and officers can DJ")
        T.falsy(page.booth.fix:IsShown(), "nothing a click would change")
        T.falsy(page.booth.playlist:IsShown())
        T.falsy(page.booth.fightMode:IsShown())
        T.truthy(page.upnext.guide:IsShown(), "how to begin, where the queue would be")
        T.equal(page.band.status:GetText(), "Off air")
        local alone = H.Boot({ guild = false })
        local _, lonely = open(alone, "dj")
        T.contains(lonely.booth.hint:GetText(), "join a guild")
        T.falsy(lonely.band.inviteGuild:IsEnabled(), "nobody to invite")
        T.falsy(lonely.band.inviteParty:IsEnabled())
    end)

    T.it("shows what is on air, counts the seconds, and says what is next", function()
        local ctx = officer()
        local _, page = open(ctx)
        local t = now(ctx)
        ctx:AddonMessage(
            RIVAL,
            ctx:StateText({
                station = t,
                track = 1,
                startAt = t + 3,
                duration = 101,
                next = 2,
                nextStartAt = t + 105,
                nextDuration = 60,
            })
        )
        ctx.wow:Advance(0.5)
        T.equal(page.now.status:GetText(), "On air: Rita's Station (Rita Rival)")
        T.equal(page.now.title:GetText(), "Song One")
        T.equal(page.now.artist:GetText(), "First Band")
        T.contains(page.now.hint:GetText(), "Starts in")
        ctx.wow:Advance(13)
        T.equal(page.now.time:GetText(), "0:10 / 1:40")
        T.truthy(page.now.bar.fraction > 0.09 and page.now.bar.fraction < 0.11)
        T.equal(page.now.hint:GetText(), "")
        T.contains(page.upnext.next:GetText(), "Song Two")
        ctx:AssertNoErrors()
    end)

    T.it("explains every way of not hearing the station", function()
        local ctx = officer()
        local _, page = open(ctx)
        local t = now(ctx)
        ctx.ns.Settings:Set("joinPolicy", "wait")
        ctx:AddonMessage(
            RIVAL,
            ctx:StateText({
                station = t - 100,
                track = 1,
                startAt = t - 30,
                duration = 101,
                next = 2,
                nextStartAt = t + 72,
                nextDuration = 60,
            })
        )
        ctx.wow:Advance(1)
        T.contains(page.now.hint:GetText(), "the next one starts in 1:1")

        ctx.ns.Settings:Set("joinPolicy", "restart")
        ctx:Module("Station"):TuneOut()
        ctx.wow:Advance(1)
        T.equal(page.now.hint:GetText(), "You are tuned out: click Tune in to hear this station.")
        T.equal(page.tune.label:GetText(), "Tune in")
        T.equal(page.tune.style, "primary", "the thing to do is drawn as the main action")
        T.falsy(page.now.fix:IsShown(), "Tune in is right below: no second button")
        page.tune:Click()
        ctx.wow:Advance(1)
        T.equal(page.tune.style, "secondary")
        T.equal(page.now.hint:GetText(), "You joined late and run behind until the next song.")

        ctx:AddonMessage(
            RIVAL,
            ctx:StateText({ station = t - 100, rev = 2, track = 77, startAt = now(ctx) + 3, duration = 50 })
        )
        ctx.wow:Advance(5)
        T.equal(page.now.title:GetText(), "A song this version does not have")
        T.equal(page.now.hint:GetText(), "Update the addon to get this song.")

        ctx.wow.playResult = false
        ctx:AddonMessage(
            RIVAL,
            ctx:StateText({ station = t - 100, rev = 3, track = 2, startAt = now(ctx) + 3, duration = 60 })
        )
        ctx.wow:Advance(5)
        T.contains(page.now.hint:GetText(), "check the Dialog sound channel")

        ctx:AddonMessage(RIVAL, ctx:StateText({ station = t - 100, rev = 4 }))
        ctx.wow:Advance(1)
        T.equal(page.now.title:GetText(), "No song is playing")

        ctx:AddonMessage(RIVAL, "2;E;" .. (t - 100) .. ";5")
        ctx.wow:Advance(1)
        T.equal(page.now.artist:GetText(), "Rita Rival went off air.")
        ctx:AssertNoErrors()
    end)

    T.it("warns when the DJ's signal is lost", function()
        local ctx = officer()
        local _, page = open(ctx)
        local t = now(ctx)
        ctx:AddonMessage(RIVAL, ctx:StateText({ station = t, track = 1, startAt = t + 3, duration = 101 }))
        ctx.wow:Advance(85)
        T.equal(page.now.status:GetText(), "Lost contact with Rita Rival")
    end)

    T.it("runs a set from My station and the Music page", function()
        local ctx = officer()
        local window, page = open(ctx, "dj")
        local booth = page.booth
        T.truthy(booth.air:IsShown())
        T.equal(booth.air.label:GetText(), "Start my station")
        T.equal(booth.air.style, "primary", "going on air is the main action")
        T.truthy(booth.name:IsShown(), "a guild station has a name")
        T.equal(booth.name.box.hint:GetText(), "Olive's Station")
        T.falsy(booth.stop:IsEnabled())
        booth.air:Click()
        ctx.wow:Advance(0.2)
        T.equal(booth.air.label:GetText(), "Checking...")
        T.falsy(booth.air:IsEnabled())
        ctx.wow:Advance(4.5)
        T.equal(booth.air.label:GetText(), "End my station")
        T.equal(booth.air.style, "danger", "ending the station is a red button")
        T.equal(page.band.status:GetText(), "On air: Olive's Station, 0 listening")
        T.equal(window.tabs.dj.badge:GetText(), "on air", "the sidebar says so on every page")
        T.contains(booth.next:GetText(), "Pick songs on Music")
        T.falsy(page.upnext.guide:IsShown())
        T.equal(page.upnext.next:GetText(), "Nothing announced yet.")
        T.equal(page.upnext.queueHeader:GetText(), "Your queue (0)")

        -- Add songs leads to the Music page: with nothing on, the song clicked starts.
        page.upnext.add:Click()
        ctx.wow:Advance(0.2)
        local music = window.pages.music
        T.truthy(music:IsShown())
        T.contains(music.strip.text:GetText(), "On air, with nothing playing")
        music.list.rows[2]:Click()
        ctx.wow:Advance(5.1)
        T.equal(ctx:Module("Player"):GetCurrent().trackId, 2)

        -- Queue the first song with its Queue button.
        T.truthy(music.list.rows[1].buttons.queue:IsShown())
        music.list.rows[1].buttons.queue:Click()
        -- Now Playing shows the DJ their own station, and the way back.
        local _, listening = open(ctx, "now")
        T.equal(listening.now.status:GetText(), "On air: Olive's Station (you)")
        T.equal(listening.now.title:GetText(), "Song Two")
        T.contains(listening.upnext.next:GetText(), "Song One")
        T.truthy(listening.upnext.manage:IsShown())
        listening.upnext.manage:Click()
        ctx.wow:Advance(0.2)
        T.truthy(page:IsShown())
        T.contains(page.upnext.next:GetText(), "Song One")
        T.equal(page.upnext.queueHeader:GetText(), "Your queue (1)")
        T.same(titles(page.upnext.list), { "Song One  " .. ctx.ns.UI.Theme.Colorize("First Band", "textDim") })
        T.truthy(page.upnext.clear:IsShown())
        page.upnext.clear:Click()
        ctx.wow:Advance(0.2)
        T.falsy(page.upnext.clear:IsShown())

        booth.skip:Click()
        ctx.wow:Advance(5.1)
        T.equal(ctx:Module("Player"):GetCurrent().trackId, 5)
        booth.stop:Click()
        ctx.wow:Advance(0.2)
        T.isNil(ctx:Module("Player"):GetCurrent())
        booth.air:Click()
        ctx.wow:Advance(0.2)
        T.equal(booth.air.label:GetText(), "Start my station")
        T.equal(page.band.status:GetText(), "Off air")
        T.equal(window.tabs.dj.badge:GetText(), "")
        T.truthy(page.upnext.guide:IsShown())
        T.equal(select(2, open(ctx, "now")).now.artist:GetText(), "You went off air.")
        ctx:AssertNoErrors()
    end)

    T.it("lets the DJ reorder and take songs out of the queue", function()
        local ctx = officer()
        goOnAir(ctx)
        local Booth = ctx:Module("Booth")
        Booth:Play(1)
        Booth:Enqueue(2)
        Booth:Enqueue(5)
        local _, page = open(ctx, "dj")
        local rows = page.upnext.list.rows
        T.contains(rows[1].title:GetText(), "Song Two")
        T.contains(rows[2].title:GetText(), "Song Five")
        rows[2].up:Click()
        ctx.wow:Advance(0.2)
        T.contains(rows[1].title:GetText(), "Song Five")
        T.equal(Booth:GetView().next.id, 5, "the new head of the queue is announced next")
        rows[1].down:Click()
        ctx.wow:Advance(0.2)
        T.contains(rows[1].title:GetText(), "Song Two")
        rows[1].remove:Click()
        ctx.wow:Advance(0.2)
        T.equal(page.upnext.queueHeader:GetText(), "Your queue (1)")
        T.contains(rows[1].title:GetText(), "Song Five")
        T.falsy(Booth:MoveQueued(1, -1), "nothing above the first")
        T.falsy(Booth:RemoveQueued(9))
        ctx:AssertNoErrors()
    end)

    T.it("picks what plays after each song from a drop-down", function()
        local ctx = officer()
        local _, page = open(ctx, "dj")
        local autoplay = page.booth.autoplay
        T.equal(autoplay.button.label:GetText(), "Play the next in the list")
        autoplay.button:Click()
        local menu = ctx.ns.UI.menu
        T.truthy(menu:IsShown())
        T.same(
            { menu.list.rows[1].label:GetText(), menu.list.rows[2].label:GetText(), menu.list.rows[3].label:GetText() },
            { "Play the next in the list", "Play a random song", "Stop" }
        )
        menu.list.rows[2]:Click()
        T.falsy(menu:IsShown())
        T.equal(ctx.ns.Settings:Get("autoplay"), "shuffle")
        T.equal(autoplay.button.label:GetText(), "Play a random song")
        -- A click anywhere else closes the menu without choosing.
        autoplay.button:Click()
        T.truthy(menu:IsShown())
        menu.catcher:Click()
        T.falsy(menu:IsShown())
        T.equal(ctx.ns.Settings:Get("autoplay"), "shuffle")
        -- So does closing the window.
        autoplay.button:Click()
        ctx.ns.UI.window:Hide()
        T.falsy(menu:IsShown())
        ctx:AssertNoErrors()
    end)

    T.it("shows tooltips without errors", function()
        local ctx = officer()
        local _, page = open(ctx)
        for _, widget in ipairs({
            page.tune,
            page.now.seek,
            page.now.open,
            page.now.fix,
            page.upnext.manage,
            page.mute,
        }) do
            widget:GetScript("OnEnter")(widget)
            widget:GetScript("OnLeave")(widget)
        end
        ctx:AssertNoErrors()
    end)

    T.it("says why it is quiet and offers the button that puts it right", function()
        -- Nobody on air: a DJ is offered the way to start, a listener with
        -- the app the list of stations, and a plain member nothing.
        local ctx = officer()
        local window, page = open(ctx)
        T.equal(page.now.hint:GetText(), "You will hear the station when a DJ goes on air.")
        T.truthy(page.now.fix:IsShown())
        T.equal(page.now.fix.label:GetText(), "Start a station")
        page.now.fix:Click()
        T.truthy(window.pages.dj:IsShown())

        -- An app that carries the global room (its HELLO's flags say so).
        local withGlobal = withApp({ hello = string.char(0x81, 1, 0, 6, 0, 7) })
        local globalWindow, globalPage = open(withGlobal)
        T.equal(globalPage.now.fix.label:GetText(), "Find a station")
        globalPage.now.fix:Click()
        T.truthy(globalWindow.pages.stations:IsShown())

        local member = H.Boot()
        local _, plain = open(member)
        T.falsy(plain.now.fix:IsShown())
        member:Module("Station"):TuneOut()
        member.wow:Advance(0.5)
        T.contains(plain.now.hint:GetText(), "You are tuned out")
        T.equal(plain.tune.style, "primary")
        ctx:AssertNoErrors()
        withGlobal:AssertNoErrors()
        member:AssertNoErrors()
    end)

    T.it("lists who listens to the station heard, under what is on", function()
        local ctx = officer()
        local _, page = open(ctx)
        local t = now(ctx)
        ctx:AddonMessage(RIVAL, ctx:StateText({ station = t, track = 1, startAt = t + 3, duration = 101 }))
        ctx.wow:Advance(8)
        T.equal(page.listHeader:GetText(), "Listening to Rita's Station (1)")
        T.equal(page.list.rows[1].name:GetText(), "Olive Officer (you)")
        T.falsy(page.list.rows[1].codj:IsShown(), "only the host names co-DJs")
        T.contains(page.hint:GetText(), "a few seconds after they tune in")
        ctx:AssertNoErrors()
    end)
end)

T.describe("Window: My station", function()
    T.it("puts everything a DJ sets on one page", function()
        local ctx = officer()
        local _, page = open(ctx, "dj")
        local booth = page.booth
        for name, control in pairs({
            start = booth.air,
            name = booth.name,
            playlist = booth.playlist,
            autoplay = booth.autoplay,
            votes = booth.skipVotes,
            fightMode = booth.fightMode,
            fightPlaylist = booth.fightPlaylist,
            timing = booth.timing,
        }) do
            T.truthy(control:IsShown(), name)
        end
        T.falsy(booth.room:IsShown(), "one room to play for: nothing to choose")
        T.equal(booth.air.label:GetText(), "Start my station")
        T.contains(booth.next:GetText(), "pick songs on Music")
        T.contains(page.upnext.guide:GetText(), "Click Start my station")
        T.truthy(page.upnext.guide:IsShown())
        T.truthy(page.upnext.add:IsShown(), "songs can be lined up before the station starts")
        -- Timing is set once, under Settings: one click away.
        booth.timing:Click()
        ctx.wow:Advance(0.2)
        local settings = ctx.ns.UI.window.pages.settings
        T.truthy(settings:IsShown())
        T.equal(settings.section, "dj")
        T.truthy(settings.sections.dj:IsShown())
        ctx:AssertNoErrors()
    end)

    T.it("sets fight music where the station is, and says when it has nothing to play", function()
        local ctx = officer()
        local _, page = open(ctx, "dj")
        local booth = page.booth
        T.equal(booth.fightMode.button.label:GetText(), "Off")
        T.equal(booth.fightPlaylist.button.label:GetText(), "None")
        T.contains(booth.fightHint:GetText(), "Off")
        booth.fightMode:Choose("boss")
        ctx.wow:Advance(0.2)
        T.equal(ctx.ns.Settings:Get("fightMode"), "boss")
        T.equal(booth.fightHint:GetText(), "Pick a fight playlist: there is nothing to play yet.")
        T.contains(booth.next:GetText(), "Fight music is on but has no playlist")
        local options = booth.fightPlaylist.button:GetOptions()
        T.same({ options[1].text, options[2].text, options[3].text }, { "None", "Calm", "Fight night" })
        booth.fightPlaylist:Choose(3)
        ctx.wow:Advance(0.2)
        T.equal(ctx.ns.Settings:Get("fightPlaylist"), 3)
        T.equal(booth.fightHint:GetText(), "Your listeners hear it while they fight.")
        T.contains(booth.next:GetText(), "pick songs on Music")
        ctx:AssertNoErrors()
    end)

    T.it("shows tooltips without errors", function()
        local ctx = officer()
        goOnAir(ctx)
        ctx:Module("Booth"):Play(1)
        ctx:Module("Booth"):Enqueue(2)
        local _, page = open(ctx, "dj")
        local row = page.upnext.list.rows[1]
        for _, widget in ipairs({
            page.booth.air,
            page.booth.stop,
            page.booth.skip,
            page.booth.name.box,
            page.booth.autoplay.button,
            page.booth.playlist.button,
            page.booth.skipVotes.button,
            page.booth.fightMode.button,
            page.booth.fightPlaylist.button,
            page.booth.timing,
            page.band.inviteGuild,
            page.band.inviteParty,
            page.upnext.add,
            page.upnext.clear,
            page.upnext.take,
            row.up,
            row.down,
            row.remove,
        }) do
            widget:GetScript("OnEnter")(widget)
            T.truthy(ctx.env.GameTooltip:IsShown())
            widget:GetScript("OnLeave")(widget)
        end
        ctx:AssertNoErrors()
    end)
end)

T.describe("Window: Music", function()
    T.it("lists where to look and what is there", function()
        local ctx = H.Boot()
        local window, page = open(ctx, "music")
        T.equal(page.listHeader:GetText(), "All songs (3)")
        T.equal(source(page, "all").count:GetText(), "3")
        T.equal(source(page, "builtin").count:GetText(), "3")
        T.equal(source(page, "saved").count:GetText(), "0")
        T.equal(source(page, "saved").label:GetText(), "From SoundCloud")
        T.truthy(source(page, "playlist:1"), "the shipped playlists")
        local row = page.list.rows[1]
        T.contains(row.title:GetText(), "Song One")
        T.contains(row.title:GetText(), "First Band")
        T.equal(row.info:GetText(), "1:40")
        for name, button in pairs(row.buttons) do
            T.falsy(button:IsShown(), name .. ": nothing to do for somebody who cannot DJ")
        end
        for _, button in ipairs({ page.playAll, page.queueAll, page.saveAll, page.backButton }) do
            T.falsy(button:IsShown())
        end
        -- The strip says where things stand, and its button leads on.
        T.contains(page.strip.text:GetText(), "My station says what you need")
        T.equal(page.strip.button.label:GetText(), "My station")
        page.strip.button:Click()
        T.truthy(window.pages.dj:IsShown())
        ctx:AssertNoErrors()
    end)

    T.it("narrows the list as the player types, and clears the box with a click", function()
        local ctx = H.Boot()
        local _, page = open(ctx, "music")
        T.equal(page.find.hint:GetText(), "Search your songs and SoundCloud, or paste a SoundCloud link")
        T.truthy(page.find.hint:IsShown())
        T.falsy(page.clear:IsShown())
        page.find:SetText("five")
        ctx.wow:Advance(0.2)
        T.falsy(page.find.hint:IsShown(), "the hint goes while there is text")
        T.equal(page.listHeader:GetText(), "All songs (1)")
        T.contains(page.list.rows[1].title:GetText(), "Song Five")
        page.find:SetText("second band")
        T.contains(page.list.rows[1].title:GetText(), "Song Two")
        page.find:SetText("nothing like it")
        T.equal(page.empty:GetText(), "None of these match: nothing like it")
        T.falsy(page.emptySearch:IsShown(), "SoundCloud cannot be asked without the app")
        T.truthy(page.clear:IsShown())
        page.clear:Click()
        T.equal(page.find:GetText(), "")
        T.equal(page.listHeader:GetText(), "All songs (3)")
        T.falsy(page.empty:IsShown())
        ctx:AssertNoErrors()
    end)

    T.it("tells somebody who cannot DJ why a click on a song does nothing", function()
        local ctx = H.Boot()
        local _, page = open(ctx, "music")
        page.list.rows[1]:Click()
        T.contains(page.strip.text:GetText(), "My station says what you need")
        T.equal(#ctx:Module("Booth"):GetView().queue, 0)
        T.equal(#ctx:Sent("S"), 0)
        ctx:AssertNoErrors()
    end)

    T.it("lines songs up before the station starts, and starts it from here", function()
        local ctx = officer()
        local _, page = open(ctx, "music")
        T.equal(page.strip.text:GetText(), "Off air. Click songs to line them up, then start your station.")
        T.equal(page.strip.button.label:GetText(), "Start my station")
        T.equal(page.strip.button.style, "secondary")
        local row = page.list.rows[1]
        T.truthy(row.buttons.queue:IsShown())
        T.truthy(row.buttons.play:IsShown())
        T.falsy(row.buttons.save:IsShown(), "a song of the library is saved already")
        row:GetScript("OnEnter")(row)
        row:GetScript("OnLeave")(row)
        row:Click()
        T.truthy(ctx:Said("Lined up: Song One"))
        T.contains(page.strip.text:GetText(), "Lined up: Song One", "what the click did, where the player is looking")
        T.contains(row.info:GetText(), "queued")
        page.list.rows[2].buttons.queue:Click()
        ctx.wow:Advance(7)
        T.contains(page.strip.text:GetText(), "2 lined up, first:", "the notice gives way to where things stand")
        T.contains(page.strip.text:GetText(), "Song One")
        T.equal(page.strip.button.style, "primary", "starting is the next thing to do")
        T.equal(#ctx:Sent("S"), 0, "nothing goes out before the station starts")

        -- My station lists them, in place of the guide.
        local _, dj = open(ctx, "dj")
        T.falsy(dj.upnext.guide:IsShown())
        T.equal(dj.upnext.queueHeader:GetText(), "Your queue (2)")
        T.contains(dj.upnext.list.rows[1].title:GetText(), "Song One")
        T.truthy(dj.upnext.clear:IsShown())
        T.contains(dj.booth.next:GetText(), "2 song(s) lined up")

        open(ctx, "music")
        page.strip.button:GetScript("OnEnter")(page.strip.button)
        page.strip.button:GetScript("OnLeave")(page.strip.button)
        page.strip.button:Click()
        ctx.wow:Advance(5)
        T.truthy(ctx:Module("Booth"):IsOnAir())
        ctx.wow:Advance(6)
        local booth = ctx:Module("Booth"):GetView()
        T.equal(booth.trackId, 1, "the first song lined up goes on")
        T.equal(booth.next and booth.next.id, 2, "and the second follows")
        T.equal(ctx:Module("Player"):GetCurrent().trackId, 1)
        T.contains(page.strip.text:GetText(), "On air. Now:")
        T.contains(page.strip.text:GetText(), "Song One")
        T.contains(page.strip.text:GetText(), "Next:")
        T.contains(page.strip.text:GetText(), "1 in the queue")
        T.equal(page.strip.button.label:GetText(), "My station")
        ctx:AssertNoErrors()
    end)

    T.it("asks before starting the station with a song", function()
        local ctx = officer()
        local _, page = open(ctx, "music")
        page.list.rows[1]:Click()
        page.list.rows[2].buttons.play:Click()
        local popup = ctx.wow.popups[#ctx.wow.popups]
        T.equal(popup.text1, "You are off air. Start your station (My guild) and play Song Two?")
        T.falsy(ctx:Module("Booth"):IsOnAir())
        T.equal(#ctx:Module("Booth"):GetView().queue, 1, "not lined up before the player says yes")
        ctx.wow:AcceptPopup()
        ctx.wow:Advance(11)
        local booth = ctx:Module("Booth"):GetView()
        T.truthy(booth.onAir)
        T.equal(booth.trackId, 2, "the song asked for starts the station")
        T.equal(booth.next and booth.next.id, 1, "and what was lined up follows")
        ctx:AssertNoErrors()
    end)

    T.it("queues with a click and plays with Play, on air", function()
        local ctx = officer()
        goOnAir(ctx)
        local _, page = open(ctx, "music")
        T.contains(page.strip.text:GetText(), "On air, with nothing playing")
        page.list.rows[1]:Click()
        ctx.wow:Advance(6)
        T.equal(ctx:Module("Booth"):GetView().trackId, 1, "with nothing on, a queued song starts")
        T.contains(page.list.rows[1].info:GetText(), "on now")
        page.list.rows[2]:Click()
        ctx.wow:Advance(0.2)
        T.truthy(ctx:Said("Queued: Song Two"))
        T.equal(ctx:Module("Booth"):GetView().trackId, 1, "a click never cuts the song that is on")
        T.contains(page.list.rows[2].info:GetText(), "queued")
        page.list.rows[3].buttons.play:Click()
        ctx.wow:Advance(6)
        T.equal(ctx:Module("Booth"):GetView().trackId, 5, "Play puts a song on now")

        -- The whole list at once.
        T.truthy(page.playAll:IsShown())
        T.truthy(page.queueAll:IsShown())
        T.falsy(page.saveAll:IsShown(), "nothing to save in the player's own songs")
        for _, button in ipairs({ page.playAll, page.queueAll, page.list.rows[1].buttons.queue }) do
            button:GetScript("OnEnter")(button)
            button:GetScript("OnLeave")(button)
        end
        ctx:Module("Booth"):ClearQueue()
        page.find:SetText("song t")
        page.queueAll:Click()
        T.truthy(ctx:Said("Queued 1 track(s)."), "only what the box's words leave")
        T.same({ ctx:Module("Booth"):GetView().queue[1].id }, { 2 })
        ctx:AssertNoErrors()
    end)

    T.it("scrolls a long list with a fixed number of rows", function()
        local tracks = {}
        for id = 1, 200 do
            tracks[id] = { id = id, file = id .. ".ogg", title = "Song " .. id, artist = "Band", duration = 100 + id }
        end
        local ctx = H.Boot({ library = { tracks = tracks } })
        local _, page = open(ctx, "music")
        T.truthy(#page.list.rows <= 17, "rows created: " .. #page.list.rows)
        T.contains(page.list.rows[1].title:GetText(), "Song 1  ")
        page.list:GetScript("OnMouseWheel")(page.list, -1)
        T.contains(page.list.rows[1].title:GetText(), "Song 4  ")
        for _ = 1, 100 do
            page.list:GetScript("OnMouseWheel")(page.list, -1)
        end
        T.contains(page.list.rows[#page.list.rows].title:GetText(), "Song 200")
        ctx:AssertNoErrors()
    end)

    T.it("marks saved SoundCloud tracks, and takes one off where only those are", function()
        local ctx = withApp()
        ctx:Module("Library"):AddRemote(293, "Flickermood", "Forss", 213)
        local _, page = open(ctx, "music")
        T.contains(page.list.rows[4].title:GetText(), "SC")
        T.falsy(page.list.rows[4].buttons.remove:IsShown(), "taking off is done under From SoundCloud")
        source(page, "saved"):Click()
        ctx.wow:Advance(0.2)
        T.equal(page.listHeader:GetText(), "From SoundCloud (1)")
        T.truthy(page.list.rows[1].buttons.remove:IsShown())
        page.list.rows[1].buttons.remove:Click()
        ctx.wow:Advance(0.2)
        T.equal(page.listHeader:GetText(), "From SoundCloud (0)")
        T.contains(page.empty:GetText(), "Nothing saved yet")
        T.contains(page.strip.text:GetText(), "Taken off your list: Flickermood")
        ctx:AssertNoErrors()
    end)

    T.it("says what is missing when there is no companion app, and offers it", function()
        local ctx = H.Boot()
        local _, page = open(ctx, "music")
        local missing = source(page, "sc:app")
        T.equal(missing.label:GetText(), "Get the companion app")
        missing:GetScript("OnEnter")(missing)
        missing:GetScript("OnLeave")(missing)
        missing:Click()
        T.equal(page.source, "all", "a way on is not a place")
        T.truthy(ctx.ns.UI.linkWindow:IsShown())
        ctx.ns.UI.linkWindow:Hide()
        T.equal(page.searchButton.label:GetText(), "Get the app")
        page.searchButton:Click()
        T.truthy(ctx.ns.UI.linkWindow:IsShown())
        -- A pasted link cannot be looked up: the strip says so.
        page.find:SetText("https://soundcloud.com/forss/flickermood")
        ctx.wow:Advance(0.2)
        T.falsy(page.searchButton:IsShown(), "a link is not searched for")
        T.truthy(page.save:IsShown())
        T.falsy(page.save:IsEnabled())
        T.equal(page.strip.text:GetText(), "SoundCloud needs the companion app.")
        T.equal(page.strip.button.label:GetText(), "Get the app")
        T.equal(page.listHeader:GetText(), "All songs (3)", "and a link does not narrow the list")
        local _, nowPage = open(ctx, "now")
        T.falsy(nowPage.volume:IsShown(), "and Now Playing has no volume to offer")
        ctx:AssertNoErrors()
    end)

    T.it("offers sign-in, and the player's SoundCloud once signed in", function()
        local ctx, app = withApp()
        local _, page = open(ctx, "music")
        T.equal(page.searchButton.label:GetText(), "Sign in to search")
        local signIn = source(page, "sc:signin")
        T.truthy(signIn)
        signIn:Click()
        ctx.wow:Advance(2)
        T.equal(app:Last(0x10), "\16")
        T.truthy(ctx:Said("Finish signing in in your browser"))
        T.contains(page.strip.text:GetText(), "Finish signing in in your browser")
        app:Send(string.char(0x85, 1, 6) .. "Sorgie")
        ctx.wow:Advance(3)
        T.isNil(source(page, "sc:signin"))
        for _, key in ipairs({ "sc:likes", "sc:playlists", "sc:uploads", "sc:following" }) do
            T.truthy(source(page, key), key)
        end
        T.isNil(source(page, "sc:search"), "no results before a search")
        T.equal(page.searchButton.label:GetText(), "Search SoundCloud")
        ctx:AssertNoErrors()
    end)

    T.it("says when sign-in is not set up in the app", function()
        local ctx, app = withApp({ hello = string.char(0x81, 1, 0, 1, 0, 0) })
        local _, page = open(ctx, "music")
        T.equal(source(page, "sc:app").label:GetText(), "Sign-in not set up")
        T.falsy(page.searchButton:IsEnabled())
        ctx:Slash("sc signin")
        T.truthy(ctx:Said("Sign-in is not set up in this copy of the companion app yet."))
        ctx.wow:Advance(2)
        T.isNil(app:Last(0x10), "the app is not asked")
        ctx:AssertNoErrors()
    end)

    T.it("saves a pasted link, and plays one for everyone", function()
        local ctx, app = withApp()
        local _, page = open(ctx, "music")
        page.find:SetText("https://soundcloud.com/forss/flickermood")
        ctx.wow:Advance(0.2)
        T.falsy(page.searchButton:IsShown())
        for _, button in ipairs({ page.play, page.queue, page.save }) do
            T.truthy(button:IsShown())
            T.truthy(button:IsEnabled())
        end
        T.falsy(page.request:IsShown())
        page.save:Click()
        T.equal(page.strip.text:GetText(), "Asking SoundCloud...")
        T.falsy(page.save:IsEnabled(), "one thing at a time")
        ctx.wow:Advance(2)
        local request = assert(app:Last(0x04))
        app:Send(resolved(request:byte(2), 0, 293, 213, "Flickermood", "Forss"))
        ctx.wow:Advance(3)
        T.truthy(ctx:Said("Saved: Flickermood"))
        T.contains(page.strip.text:GetText(), "Saved: Flickermood")
        T.equal(page.find:GetText(), "", "the box empties when it worked")
        T.truthy(page.searchButton:IsShown(), "and the search is back")
        local Library = ctx:Module("Library")
        T.truthy(Library:Get(Library.RemoteId(293)))

        -- Off air, Play asks whether to start the station with it.
        page.find:SetText("https://soundcloud.com/someone/another")
        page.find:GetScript("OnEnterPressed")(page.find)
        ctx.wow:Advance(2)
        app:Send(resolved(app:Last(0x04):byte(2), 0, 444, 100, "Another", "Someone"))
        ctx.wow:Advance(3)
        T.falsy(ctx:Module("Booth"):IsOnAir())
        T.contains(ctx.wow.popups[#ctx.wow.popups].text1, "and play Another?")
        ctx.wow:AcceptPopup()
        ctx.wow:Advance(12)
        local view = ctx:Module("Station"):GetView()
        T.same({ view.trackId, view.status, view.track.title }, { Library.RemoteId(444), "playing", "Another" })

        -- On air, it plays at once.
        page.find:SetText("https://soundcloud.com/forss/flickermood")
        page.play:Click()
        ctx.wow:Advance(2)
        app:Send(resolved(app:Last(0x04):byte(2), 0, 293, 213, "Flickermood", "Forss"))
        ctx.wow:Advance(8)
        T.equal(ctx:Module("Booth"):GetView().trackId, Library.RemoteId(293))
        ctx:AssertNoErrors()
    end)

    T.it("says why a pasted link did not work", function()
        local ctx, app = withApp()
        local _, page = open(ctx, "music")
        page.find:SetText("https://example.com/nope")
        page.save:Click()
        T.truthy(ctx:Said("That is not a SoundCloud link."))
        T.equal(page.strip.text:GetText(), "That is not a SoundCloud link.")
        page.find:SetText("https://soundcloud.com/someone/private")
        page.save:Click()
        ctx.wow:Advance(2)
        app:Send(string.char(0x83, app:Last(0x04):byte(2), 2))
        ctx.wow:Advance(3)
        T.truthy(ctx:Said("SoundCloud has no track or playlist at that link"))
        T.contains(page.strip.text:GetText(), "SoundCloud has no track or playlist at that link")
        T.equal(page.find:GetText(), "https://soundcloud.com/someone/private", "the text stays to be corrected")
    end)

    T.it("plays a pasted playlist through, leaving out what will not play", function()
        local ctx, app = withApp()
        goOnAir(ctx)
        local _, page = open(ctx, "music")
        page.find:SetText("https://soundcloud.com/someone/sets/night")
        page.play:Click()
        ctx.wow:Advance(2)
        local req = app:Last(0x04):byte(2)
        app:Send(resolved(req, 1, 0, 0, "Night", ""))
        app:Send(string.char(0x86, req, 0) .. "T\t1\t60\t0\tOne\tA\nT\t2\t60\t1\tTwo\tB\nT\t3\t60\t0\tThree\tC\n")
        ctx.wow:Advance(8)
        T.truthy(ctx:Said("Saved 2 track(s) as the playlist Night."))
        T.truthy(ctx:Said("1 track(s) were left out"))
        T.truthy(ctx:Said("Playing from the playlist Night."))
        local booth = ctx:Module("Booth"):GetView()
        local Library = ctx:Module("Library")
        T.equal(booth.trackId, Library.RemoteId(1))
        T.equal(booth.next and booth.next.id, Library.RemoteId(3))
        T.equal(booth.playlist.name, "Night")
        T.truthy(source(page, "playlist:" .. booth.playlist.id), "and it is in the sidebar")
    end)

    T.it("browses the player's likes and playlists, and saves from them", function()
        local ctx, app = withApp()
        app:Send(string.char(0x85, 1, 6) .. "Sorgie")
        ctx.wow:Advance(3)
        local Library = ctx:Module("Library")
        local _, page = open(ctx, "music")
        source(page, "sc:likes"):Click()
        ctx.wow:Advance(1)
        T.equal(page.empty:GetText(), "Loading...")
        T.falsy(page.saveAll:IsShown(), "nothing to save while it loads")
        local request = assert(app:Last(0x12))
        T.equal(request:byte(3), 2)
        app:Send(
            string.char(0x86, request:byte(2), 0)
                .. "T\t11\t200\t0\tLiked one\tArtist\nT\t12\t30\t1\tA preview\tX\nT\t13\t30\t2\tBlocked\tY\n"
        )
        ctx.wow:Advance(3)
        T.equal(page.listHeader:GetText(), "Your likes (3)")
        T.truthy(source(page, "sc:likes").selected)
        local rows = page.list.rows
        T.contains(rows[2].info:GetText(), "preview only")
        T.contains(rows[3].info:GetText(), "cannot be played here")
        for _, name in ipairs({ "queue", "play", "save" }) do
            T.truthy(rows[1].buttons[name]:IsShown(), name)
            T.falsy(rows[2].buttons[name]:IsShown(), name .. ": a preview cannot be played")
            T.falsy(rows[3].buttons[name]:IsShown(), name .. ": nor a track SoundCloud holds back")
        end
        rows[3]:Click()
        T.equal(page.strip.text:GetText(), "SoundCloud does not let this track play here.")
        rows[2]:Click()
        T.contains(page.strip.text:GetText(), "short preview")
        T.isNil(Library:Get(Library.RemoteId(12)), "a click does not save what cannot be played")
        rows[1].buttons.save:Click()
        T.truthy(ctx:Said("Saved: Liked one"))
        T.falsy(rows[1].buttons.save:IsShown())
        T.truthy(rows[1].saved:IsShown(), "said where Save was")
        T.truthy(rows[1].buttons.queue:IsShown(), "and it can still be queued")
        -- The box narrows a list of SoundCloud's too.
        page.find:SetText("preview")
        T.equal(page.listHeader:GetText(), "Your likes (1)")
        page.clear:Click()
        T.equal(page.listHeader:GetText(), "Your likes (3)")

        source(page, "sc:playlists"):Click()
        ctx.wow:Advance(2)
        app:Send(string.char(0x86, app:Last(0x12):byte(2), 0) .. "P\t900\t2\tRoad trip\n")
        ctx.wow:Advance(3)
        T.equal(page.list.rows[1].title:GetText(), "Road trip")
        T.equal(page.list.rows[1].info:GetText(), "2 tracks")
        T.truthy(page.list.rows[1].open:IsShown())
        T.falsy(page.saveAll:IsShown(), "a list of playlists holds no songs")
        page.list.rows[1]:Click()
        ctx.wow:Advance(2)
        local opened = app:Last(0x12)
        T.same({ opened:byte(3), App.Unpack(opened, 4, 6) }, { 4, 900 })
        app:Send(string.char(0x86, opened:byte(2), 0) .. "T\t21\t60\t0\tFirst\tA\nT\t22\t61\t0\tSecond\tB\n")
        ctx.wow:Advance(3)
        T.equal(page.listHeader:GetText(), "Road trip (2)")
        T.truthy(page.backButton:IsShown())
        T.truthy(page.saveAll:IsShown())
        T.truthy(page.playAll:IsShown())
        page.saveAll:Click()
        T.truthy(ctx:Said("Saved 2 track(s) as the playlist Road trip."))
        T.equal(ctx:DB().scPlaylists[1].source, "playlist:900", "known by its number on SoundCloud")
        -- Queue all lines its tracks up, and leaves no second playlist.
        page.queueAll:Click()
        T.truthy(ctx:Said("Lined up 2 track(s)."))
        T.equal(#ctx:DB().scPlaylists, 1)
        T.contains(page.list.rows[1].info:GetText(), "queued")
        page.backButton:Click()
        T.equal(page.listHeader:GetText(), "Your playlists (1)")
        ctx:AssertNoErrors()
    end)

    T.it("searches SoundCloud from the box, and ignores an answer to a list the player has left", function()
        local ctx, app = withApp()
        app:Send(string.char(0x85, 1, 6) .. "Sorgie")
        ctx.wow:Advance(3)
        local _, page = open(ctx, "music")
        -- Nothing to look for yet: the button says where to type.
        page.searchButton:Click()
        T.contains(page.strip.text:GetText(), "Type what you are looking for")
        T.isNil(app:Last(0x13))
        -- Words that match none of the player's songs: SoundCloud is a click away.
        page.find:SetText("deep house")
        T.equal(page.empty:GetText(), "None of these match: deep house")
        T.truthy(page.emptySearch:IsShown())
        T.equal(page.searchButton.style, "primary")
        page.emptySearch:Click()
        ctx.wow:Advance(2)
        local first = app:Last(0x13)
        T.equal(first:sub(3), "deep house")
        T.truthy(source(page, "sc:search").selected, "the results have a place in the sidebar")
        T.equal(page.empty:GetText(), "Loading...")
        page.find:SetText("techno")
        page.find:GetScript("OnEnterPressed")(page.find)
        ctx.wow:Advance(2)
        local second = app:Last(0x13)
        T.equal(second:sub(3), "techno")
        app:Send(string.char(0x86, first:byte(2), 0) .. "T\t1\t60\t0\tStale\tA\n")
        app:Send(string.char(0x86, second:byte(2), 0) .. "T\t2\t60\t0\tFresh\tB\n")
        ctx.wow:Advance(4)
        T.equal(page.listHeader:GetText(), "Search results (1)")
        T.contains(page.list.rows[1].title:GetText(), "Fresh")
        T.equal(source(page, "sc:search").count:GetText(), "1")
        -- Away and back: the results are kept, and the words return to the box.
        source(page, "all"):Click()
        T.equal(page.find:GetText(), "")
        T.equal(page.listHeader:GetText(), "All songs (3)")
        source(page, "sc:search"):Click()
        ctx.wow:Advance(2)
        T.equal(page.find:GetText(), "techno")
        T.contains(page.list.rows[1].title:GetText(), "Fresh")
        T.equal(app:Last(0x13), second, "without asking again")
        -- The button searches as Enter does.
        page.find:SetText("house")
        page.searchButton:Click()
        ctx.wow:Advance(2)
        T.equal(app:Last(0x13):sub(3), "house")
        ctx:AssertNoErrors()
    end)

    T.it("shows tooltips without errors", function()
        local ctx = withApp()
        ctx:Module("Library"):AddRemote(293, "Flickermood", "Forss", 213)
        local _, page = open(ctx, "music")
        page.find:SetText("https://soundcloud.com/forss/flickermood")
        local widgets = { page.play, page.queue, page.save, page.find, page.clear, page.list.rows[1] }
        for _, button in pairs(page.list.rows[1].buttons) do
            widgets[#widgets + 1] = button
        end
        page.find:SetText("")
        widgets[#widgets + 1] = page.searchButton
        widgets[#widgets + 1] = page.strip.button
        for _, widget in ipairs(widgets) do
            widget:GetScript("OnEnter")(widget)
            widget:GetScript("OnLeave")(widget)
        end
        local row = source(page, "all")
        row:GetScript("OnEnter")(row)
        row:GetScript("OnLeave")(row)
        ctx:AssertNoErrors()
    end)
end)

T.describe("Window: Settings", function()
    --- The control labelled `label`.
    local function control(page, label)
        for _, entry in ipairs(page.controls) do
            if entry.label and entry.label:GetText() == label then
                return entry
            end
        end
        error("no control labelled " .. label, 2)
    end

    T.it("changes settings when its controls are used", function()
        local ctx = H.Boot()
        local _, page = open(ctx, "settings")
        local Settings = ctx.ns.Settings
        local before = {}
        local keys = {
            "tunedIn",
            "miniPlayer",
            "showListening",
            "chatNotices",
            "minimapHide",
            "preferRoom",
            "leadTime",
            "songGap",
            "channel",
            "muteGameMusic",
            "playInBackground",
            "joinPolicy",
            "playFightMusic",
            "crossfade",
        }
        for _, key in ipairs(keys) do
            before[key] = Settings:Get(key)
        end
        -- Section by section: a control is used while its section shows.
        local used = 0
        for _, name in ipairs({ "listening", "dj", "soundcloud", "tools", "advanced" }) do
            page.tabs[name]:Click()
            for _, entry in ipairs(page.controls) do
                if entry ~= page.decks and entry:IsVisible() then
                    used = used + 1
                    if rawget(entry, "Step") then
                        entry:Step()
                    else
                        entry:Click()
                    end
                end
            end
        end
        T.equal(used, #page.controls - 1, "every control but the guild's is in one section")
        for key, value in pairs(before) do
            T.notEqual(Settings:Get(key), value, key .. " should have changed")
        end
        ctx:AssertNoErrors()
    end)

    T.it("shows one section at a time, picked along the top, with nothing to scroll", function()
        local ctx = H.Boot()
        local _, page = open(ctx, "settings")
        T.isNil(page.scroll, "no section is longer than the page")
        local channel = control(page, "Play songs through:")
        local tunedIn = control(page, "Play the station whenever a DJ is on air")
        T.truthy(tunedIn:IsVisible(), "Listening comes first")
        T.falsy(channel:IsVisible(), "the advanced choices are a section of their own")
        T.equal(page.tabs.listening.style, "secondary", "the section showing is filled")
        T.equal(page.tabs.advanced.style, "ghost")
        page.tabs.advanced:Click()
        T.truthy(channel:IsVisible())
        T.falsy(tunedIn:IsVisible())
        T.equal(page.tabs.advanced.style, "secondary")
        local labels = {}
        for _, name in ipairs({ "listening", "dj", "soundcloud", "tools", "advanced" }) do
            labels[#labels + 1] = page.tabs[name].label:GetText()
            page.tabs[name]:Click()
            local showing = 0
            for _, section in pairs(page.sections) do
                showing = showing + (section:IsShown() and 1 or 0)
            end
            T.equal(showing, 1, name)
            page.tabs[name]:GetScript("OnEnter")(page.tabs[name])
            page.tabs[name]:GetScript("OnLeave")(page.tabs[name])
        end
        T.same(labels, { "Listening", "DJ", "SoundCloud", "Tools", "Built-in songs" })
        -- The game's own music is every listener's business, a SoundCloud
        -- set's too; the sound channel is the built-in songs' alone.
        page.tabs.listening:Click()
        T.truthy(control(page, "Switch the game's own music off while a song plays"):IsVisible())
        T.falsy(channel:IsVisible())
        -- A section can be opened from elsewhere, and the DJ's leads back
        -- to the rest of a station's choices.
        ctx.ns.UI:ShowPage("now")
        ctx.ns.UI:ShowSettings("dj")
        T.truthy(page:IsShown() and page.sections.dj:IsShown())
        T.truthy(control(page, "Crossfade SoundCloud tracks:"):IsVisible())
        page.openStation:Click()
        T.truthy(ctx.ns.UI.window.pages.dj:IsShown())
        ctx.ns.UI:ShowSettings("nonsense")
        T.truthy(page.sections.dj:IsShown(), "an unknown name changes nothing")
        ctx:AssertNoErrors()
    end)

    T.it("says beside each tool what it does", function()
        local ctx = H.Boot()
        local _, page = open(ctx, "settings")
        page.tabs.tools:Click()
        for _, key in ipairs({ "test", "status", "reset", "guide" }) do
            local tool = page.tools[key]
            T.truthy(tool:IsVisible(), key)
            T.truthy(#tool.about:GetText() > 20, key)
            tool:GetScript("OnEnter")(tool)
            tool:GetScript("OnLeave")(tool)
        end
        page.tools.status:Click()
        T.truthy(ctx.ns.UI.statusWindow:IsShown())
        page.tools.guide:Click()
        T.truthy(ctx.ns.UI.welcome:IsShown())
        ctx:AssertNoErrors()
    end)

    T.it("lets an officer open the decks, and nobody else", function()
        local ctx = officer()
        local _, page = open(ctx, "settings")
        page.tabs.dj:Click()
        local decks = page.decks
        T.truthy(decks:IsVisible(), "who may DJ in the guild is under DJ")
        T.truthy(decks:IsEnabled())
        decks:Click()
        T.truthy(ctx:Module("Policy"):IsOpen())
        T.truthy(decks.tick:IsShown())
        decks:Click()
        T.falsy(ctx:Module("Policy"):IsOpen())

        local member = H.Boot()
        local _, other = open(member, "settings")
        other.tabs.dj:Click()
        T.falsy(other.decks:IsEnabled())
        other.decks:Click()
        T.falsy(member:Module("Policy"):IsOpen())
        T.contains(other.decksHint:GetText(), "Only the guild master and officers")
    end)

    T.it("shows a change an officer made while the page is open", function()
        local ctx = H.Boot()
        ctx.wow:AddGuildMember(RIVAL, 1)
        ctx:Module("Roster"):ScanRoster()
        local _, page = open(ctx, "settings")
        T.falsy(page.decks.tick:IsShown())
        ctx:AddonMessage(RIVAL, "2;O;1;" .. now(ctx) .. ";Rita-Rival")
        ctx.wow:Advance(0.5)
        T.truthy(page.decks.tick:IsShown())
    end)

    T.it("shows the companion app and the SoundCloud account, and signs in and out", function()
        local plain = H.Boot()
        local _, missing = open(plain, "settings")
        missing.tabs.soundcloud:Click()
        T.contains(missing.app:GetText(), "needs the companion app")
        T.falsy(missing.sign:IsEnabled())
        T.truthy(missing.getApp:IsVisible())

        local ctx, app = withApp()
        local _, page = open(ctx, "settings")
        page.tabs.soundcloud:Click()
        T.falsy(page.getApp:IsShown(), "nothing to get with the app connected")
        T.contains(page.app:GetText(), "Companion app 0.3.0 connected")
        T.contains(page.account:GetText(), "Not signed in")
        page.sign:Click()
        ctx.wow:Advance(2)
        T.equal(app:Last(0x10), "\16")
        app:Send(string.char(0x85, 1, 6) .. "Sorgie")
        ctx.wow:Advance(3)
        T.contains(page.account:GetText(), "Sorgie")
        T.equal(page.sign.label:GetText(), "Sign out")
        page.sign:Click()
        ctx.wow:Advance(2)
        T.equal(app:Last(0x11), "\17")

        local waiting = withApp({ app = false })
        local _, searching = open(waiting, "settings")
        searching.tabs.soundcloud:Click()
        T.contains(searching.app:GetText(), "Waiting for the companion app")
        ctx:AssertNoErrors()
    end)

    T.it("shows tooltips without errors", function()
        local ctx = H.Boot()
        local _, page = open(ctx, "settings")
        for _, entry in ipairs(page.controls) do
            local widget = entry.button or entry
            widget:GetScript("OnEnter")(widget)
            widget:GetScript("OnLeave")(widget)
        end
        ctx:AssertNoErrors()
    end)
end)

T.describe("Window: mini player", function()
    local function mini(ctx)
        return ctx.ns.UI.Mini.frame
    end

    T.it("appears while somebody is on air, and goes when they go", function()
        local ctx = officer()
        T.falsy(mini(ctx) and mini(ctx):IsShown(), "nothing to show off air")
        local t = now(ctx)
        ctx:AddonMessage(RIVAL, ctx:StateText({ station = t, track = 1, startAt = t + 3, duration = 101 }))
        ctx.wow:Advance(13.5)
        local frame = mini(ctx)
        T.truthy(frame:IsShown())
        T.contains(frame.song:GetText(), "Song One")
        T.contains(frame.sub:GetText(), "First Band")
        T.equal(frame.time:GetText(), "0:10 / 1:40")
        T.equal(frame.tune.label:GetText(), "Tune out")
        frame.tune:Click()
        ctx.wow:Advance(0.2)
        T.equal(frame.tune.label:GetText(), "Tune in")
        T.falsy(ctx.ns.Settings:Get("tunedIn"))
        frame.open:Click()
        T.truthy(ctx.ns.UI.window:IsShown())
        ctx:AddonMessage(RIVAL, "2;E;" .. t .. ";5")
        ctx.wow:Advance(0.5)
        T.falsy(frame:IsShown())
        ctx:AssertNoErrors()
    end)

    T.it("hides until the next set when closed, and for good when switched off", function()
        local ctx = officer()
        local t = now(ctx)
        ctx:AddonMessage(RIVAL, ctx:StateText({ station = t, track = 1, startAt = t + 3, duration = 101 }))
        ctx.wow:Advance(1)
        local frame = mini(ctx)
        frame.close:Click()
        T.falsy(frame:IsShown())
        ctx:AddonMessage(RIVAL, ctx:StateText({ station = t, rev = 2, track = 2, startAt = t + 3, duration = 60 }))
        ctx.wow:Advance(1)
        T.falsy(frame:IsShown(), "the same set stays hidden")
        ctx:AddonMessage(RIVAL, ctx:StateText({ station = t + 5, track = 2, startAt = t + 9, duration = 60 }))
        ctx.wow:Advance(1)
        T.truthy(frame:IsShown(), "a new set brings it back")
        ctx.ns.Settings:Set("miniPlayer", false)
        ctx.wow:Advance(0.2)
        T.falsy(frame:IsShown())
        T.falsy(ctx:Module("Scheduler"):HasTicker("ui.mini"), "and its timer stops")
        ctx:AssertNoErrors()
    end)

    T.it("remembers where it was dragged, and goes back on Reset windows", function()
        local ctx = officer()
        local t = now(ctx)
        ctx:AddonMessage(RIVAL, ctx:StateText({ station = t, track = 1, startAt = t + 3, duration = 101 }))
        ctx.wow:Advance(1)
        local frame = mini(ctx)
        frame:ClearAllPoints()
        frame:SetPoint("BOTTOM", ctx.env.UIParent, "BOTTOM", 10, 200)
        frame:GetScript("OnDragStop")(frame)
        local layout = ctx.ns.Database:GetWindowLayout("GuildListeningPartyMiniPlayer")
        T.same({ layout.point, layout.x, layout.y }, { "BOTTOM", 10, 200 })
        ctx.ns.UI:ResetWindows()
        T.isNil(ctx.ns.Database:GetWindowLayout("GuildListeningPartyMiniPlayer"))
        for _, widget in ipairs({ frame.close, frame.open, frame.volumeControls.mute }) do
            widget:GetScript("OnEnter")(widget)
            widget:GetScript("OnLeave")(widget)
        end
        ctx:AssertNoErrors()
    end)
end)

T.describe("Window: position and minimap button", function()
    T.it("remembers where the window was dragged", function()
        local ctx = H.Boot()
        local window = open(ctx)
        window:ClearAllPoints()
        window:SetPoint("TOPLEFT", ctx.env.UIParent, "TOPLEFT", 120, -80)
        window.titleBar:GetScript("OnDragStop")(window.titleBar)
        local layout = ctx.ns.Database:GetWindowLayout("GuildListeningPartyWindow")
        T.equal(layout.point, "TOPLEFT")
        T.equal(layout.x, 120)
        ctx.ns.UI:ResetWindows()
        T.isNil(ctx.ns.Database:GetWindowLayout("GuildListeningPartyWindow"))
        ctx:AssertNoErrors()
    end)

    T.it("puts a button on the minimap that opens the window", function()
        local ctx = H.Boot()
        local button = ctx.ns.UI.minimapButton
        T.truthy(button and button:IsShown())
        button:Click("LeftButton")
        T.truthy(ctx.ns.UI.window:IsShown())
        button:Click("RightButton")
        T.falsy(ctx.ns.Settings:Get("tunedIn"), "right click tunes out")
        button:Click("RightButton")
        T.truthy(ctx.ns.Settings:Get("tunedIn"))
        button:GetScript("OnEnter")(button)
        button:GetScript("OnLeave")(button)
        ctx:AssertNoErrors()
    end)

    T.it("hides the minimap button on request", function()
        local ctx = H.Boot()
        ctx.ns.Settings:Set("minimapHide", true)
        T.falsy(ctx.ns.UI.minimapButton:IsShown())
        ctx.ns.Settings:Set("minimapHide", false)
        T.truthy(ctx.ns.UI.minimapButton:IsShown())
        local hidden = H.Boot({ saved = { settings = { minimapHide = true } } })
        T.isNil(hidden.ns.UI.minimapButton, "never created when it starts hidden")
    end)

    T.it("moves the minimap button when dragged", function()
        local ctx = H.Boot()
        local button = ctx.ns.UI.minimapButton
        button:GetScript("OnDragStart")(button)
        button:GetScript("OnUpdate")(button, 0.02)
        button:GetScript("OnDragStop")(button)
        T.isNil(button:GetScript("OnUpdate"), "the per-frame script is removed when the drag ends")
        local angle = ctx.ns.Settings:Get("minimapAngle")
        T.truthy(angle >= 0 and angle <= 360)
        ctx:AssertNoErrors()
    end)
end)

T.describe("Window: SoundCloud tracks on Now Playing", function()
    T.it("sets the SoundCloud volume anywhere from 0 to 100 with a slider, and mutes it", function()
        local ctx, app = withApp()
        local _, page = open(ctx)
        local slider = page.volumeSlider
        T.truthy(slider:IsShown())
        T.equal(slider:GetValue(), 70)
        T.equal(page.volume:GetText(), "70")
        T.same({ slider:GetMinMaxValues() }, { 0, 100 })

        -- Dragging: every whole value in between, not steps of ten.
        slider:SetValue(37.4)
        ctx.wow:Advance(0.2)
        T.equal(ctx.ns.Settings:Get("volume"), 37)
        T.equal(page.volume:GetText(), "37")
        ctx.wow:Advance(2)
        T.equal(App.ReadState(app:Last(0x03)).volume, 37, "the app hears it")

        -- The mouse wheel: five a notch, and never past the ends.
        slider:GetScript("OnMouseWheel")(slider, 1)
        T.equal(ctx.ns.Settings:Get("volume"), 42)
        for _ = 1, 30 do
            slider:GetScript("OnMouseWheel")(slider, 1)
        end
        T.equal(ctx.ns.Settings:Get("volume"), 100)
        for _ = 1, 30 do
            slider:GetScript("OnMouseWheel")(slider, -1)
        end
        T.equal(ctx.ns.Settings:Get("volume"), 0)

        -- Set elsewhere (/glp volume): the slider follows without setting it again.
        ctx:Slash("volume 83")
        ctx.wow:Advance(0.2)
        T.equal(slider:GetValue(), 83)
        T.equal(page.volume:GetText(), "83")
        T.equal(ctx.ns.Settings:Get("volume"), 83)

        page.mute:Click()
        T.truthy(ctx.ns.Settings:Get("muted"))
        ctx.wow:Advance(2)
        T.truthy(App.ReadState(app:Last(0x03)).muted)
        ctx:AssertNoErrors()
    end)

    T.it("offers the track's SoundCloud page and explains a missing app", function()
        local net = H.Network({
            { name = "Dj", rankIndex = 0, helpers = true },
            { name = "Fan" },
        })
        local app = App.new(net.Dj.wow)
        app:Start()
        net:Advance(5)
        local track = assert(net.Dj:Module("Library"):AddRemote(293, "Flickermood", "Forss", 213))
        net.Dj:Module("Booth"):Request()
        net:Advance(5)
        net.Dj:Module("Booth"):Play(track.id)
        net:Advance(8)
        local _, dj = open(net.Dj)
        T.truthy(dj.now.open:IsShown())
        T.truthy(dj.now.seek:IsShown())
        T.truthy(dj.now.cover.tag:IsShown(), "a SoundCloud track says so on its cover")
        T.equal(dj.now.title:GetText(), "Flickermood")
        dj.now.open:Click()
        net:Advance(2)
        T.equal(App.Unpack(app:Last(0x05), 2, 6), 293)
        local _, fan = open(net.Fan)
        T.contains(fan.now.title:GetText(), "Flickermood")
        T.equal(fan.now.hint:GetText(), "A SoundCloud track: start the companion app to hear it.")
        T.falsy(fan.now.open:IsShown())
        net:AssertNoErrors()
    end)
end)

T.describe("Window: first-run guide and the website's address", function()
    T.it("opens once, a few seconds after the first login, and never again by itself", function()
        local ctx = H.Boot({ settle = false })
        T.isNil(ctx.ns.UI.welcome)
        ctx.wow:Advance(5)
        local welcome = ctx.ns.UI.welcome
        T.truthy(welcome and welcome:IsShown())
        T.truthy(ctx:DB().onboarded)
        T.equal(welcome.heading:GetText(), "A radio for your guild")
        T.equal(welcome.stepText:GetText(), "Step 1 of 3")
        T.falsy(welcome.back:IsEnabled())
        welcome.skip:Click()
        T.falsy(welcome:IsShown())
        local again = H.Boot({ saved = ctx:DB(), settle = false })
        again.wow:Advance(10)
        T.isNil(again.ns.UI.welcome, "not for somebody who has seen it")
        again:Slash("setup")
        T.truthy(again.ns.UI.welcome:IsShown(), "but /glp setup brings it back")
        ctx:AssertNoErrors()
    end)

    T.it("walks through its steps, with the companion app's status on the second", function()
        local ctx = H.Boot({ helpers = true, settle = false })
        ctx.wow:Advance(5)
        local welcome = ctx.ns.UI.welcome
        welcome.next:Click()
        T.equal(welcome.heading:GetText(), "SoundCloud needs the companion app")
        T.truthy(welcome.status:IsShown())
        T.contains(welcome.status:GetText(), "not running")
        T.truthy(welcome.getApp:IsShown())
        local app = App.new(ctx.wow)
        app:Start()
        ctx.wow:Advance(5)
        T.contains(welcome.status:GetText(), "Companion app 0.3.0 connected", "it follows the app as it comes")
        T.falsy(welcome.getApp:IsShown())
        welcome.next:Click()
        T.equal(welcome.next.label:GetText(), "Open the station")
        welcome.back:Click()
        T.equal(welcome.stepText:GetText(), "Step 2 of 3")
        welcome.next:Click()
        welcome.next:Click()
        T.falsy(welcome:IsShown())
        T.truthy(ctx.ns.UI.window:IsShown(), "the last step opens the station")
        ctx:AssertNoErrors()
    end)

    T.it("shows the website's address, selected and ready to copy, and keeps it unchanged", function()
        local ctx = H.Boot({ settle = false })
        ctx.wow:Advance(5)
        ctx.ns.UI.welcome.next:Click()
        ctx.ns.UI.welcome.getApp:Click()
        local link = ctx.ns.UI.linkWindow
        T.truthy(link:IsShown())
        local address = ctx.ns.Constants.WEBSITE .. "/setup"
        T.equal(link.box:GetText(), address)
        T.truthy(link.box:HasFocus())
        link.box:SetText("something else")
        T.equal(link.box:GetText(), address, "an edit puts it back")
        link.done:Click()
        T.falsy(link:IsShown())
        ctx:Slash("app")
        T.truthy(link:IsShown(), "/glp app shows it too")
        ctx:AssertNoErrors()
    end)

    T.it("offers the app wherever it is missing", function()
        local ctx = H.Boot({ helpers = true })
        local _, music = open(ctx, "music")
        T.equal(music.searchButton.label:GetText(), "Get the app")
        music.searchButton:Click()
        T.truthy(ctx.ns.UI.linkWindow:IsShown())
        local _, settings = open(ctx, "settings")
        settings.tabs.soundcloud:Click()
        T.truthy(settings.getApp:IsVisible())

        local net = H.Network({
            { name = "Dj", rankIndex = 0, helpers = true },
            { name = "Fan" },
        })
        local app = App.new(net.Dj.wow)
        app:Start()
        net:Advance(5)
        local track = assert(net.Dj:Module("Library"):AddRemote(293, "Flickermood", "Forss", 213))
        net.Dj:Module("Booth"):Request()
        net:Advance(5)
        net.Dj:Module("Booth"):Play(track.id)
        net:Advance(8)
        local _, fan = open(net.Fan)
        T.truthy(fan.now.fix:IsShown(), "beside the line that says the app is missing")
        T.equal(fan.now.fix.label:GetText(), "Get the app")
        T.equal(fan.now.fix.style, "primary")
        fan.now.fix:Click()
        T.truthy(net.Fan.ns.UI.linkWindow:IsShown())
        T.falsy(fan.now.open:IsShown())
        T.truthy(net.Fan:Said("you need the companion app: type /glp app"))
        local _, dj = open(net.Dj)
        T.falsy(dj.now.fix:IsShown(), "not for somebody who has it")
        T.falsy(net.Dj:Said("you need the companion app"))
        net:AssertNoErrors()
    end)
end)

T.describe("Window: the DJ's arrows in the mini player", function()
    --- An officer on air with song 2 on, then song 5.
    local function djOnAir()
        local ctx = officer()
        ctx:Module("Booth"):Request()
        ctx.wow:Advance(5)
        ctx:Module("Booth"):Play(2)
        ctx:Module("Booth"):Play(5)
        ctx.wow:Advance(5)
        return ctx, ctx.ns.UI.Mini.frame
    end

    T.it("shows back and forward to the DJ, and no vote", function()
        local ctx, frame = djOnAir()
        T.truthy(frame:IsShown())
        T.truthy(frame.back:IsShown())
        T.truthy(frame.forward:IsShown())
        T.falsy(frame.vote:IsShown())
        T.equal(frame.back.glyph.kind, "back")
        T.equal(frame.forward.glyph.kind, "skip")
        ctx:AssertNoErrors()
    end)

    T.it("starts the song again on one click, and goes back a song on two", function()
        local ctx, frame = djOnAir()
        ctx:ClearSent()
        frame.back:Click()
        local state = ctx:LastSent("S")
        T.equal(state.track, 5, "the same song")
        T.equal(state.offset or 0, 0, "from its beginning")
        ctx.wow:Advance(0.2)
        frame.back:Click()
        T.equal(ctx:LastSent("S").track, 2, "a second click straight after: the song before")
        ctx.wow:Advance(2)
        frame.back:Click()
        T.equal(ctx:LastSent("S").track, 2, "a click later on starts it again instead")
        ctx:AssertNoErrors()
    end)

    T.it("skips to the next song with forward", function()
        local ctx, frame = djOnAir()
        local before = ctx:LastSent("S")
        frame.forward:Click()
        local after = ctx:LastSent("S")
        T.equal(after.track, before.next)
        ctx:AssertNoErrors()
    end)

    T.it("says how many are tuned in, to the DJ and to a listener", function()
        local ctx, frame = djOnAir()
        T.contains(frame.sub:GetText(), "0 listening", "a DJ sees that nobody is there yet")
        local t = now(ctx)
        local station = ctx:Module("Booth").station
        ctx:AddonMessage(RIVAL, ctx:Module("Comm").Encode("L", { station = station, on = true, version = "0.7.0" }))
        ctx.wow:Advance(1)
        T.contains(frame.sub:GetText(), "1 listening")
        T.falsy(frame.sub:GetText():find("2 listening", 1, true), "the DJ is not one of their own listeners")
        T.truthy(t)

        -- A listener counts themselves, and whoever the host says is there.
        local other = officer()
        local at = now(other)
        other:AddonMessage(
            RIVAL,
            other:StateText({ station = at, track = 1, startAt = at + 3, duration = 101, listeners = 4 })
        )
        other.wow:Advance(8)
        local shown = other.ns.UI.Mini.frame.sub:GetText()
        T.contains(shown, "4 listening", "as many as its host counts")
        other.ns.Settings:Set("tunedIn", false)
        other.wow:Advance(1)
        T.contains(other.ns.UI.Mini.frame.sub:GetText(), "4 listening", "still said to somebody tuned out")
        ctx:AssertNoErrors()
        other:AssertNoErrors()
    end)

    T.it("shows a listener the vote to skip, with an arrow", function()
        local ctx = officer()
        local t = now(ctx)
        ctx:AddonMessage(RIVAL, ctx:StateText({ station = t, track = 1, startAt = t + 3, duration = 101, skip = 1 }))
        ctx.wow:Advance(8)
        local frame = ctx.ns.UI.Mini.frame
        T.falsy(frame.back:IsShown(), "no DJ arrows for a listener")
        T.falsy(frame.forward:IsShown())
        T.equal(frame.vote.glyph.kind, "skip")
        ctx:AssertNoErrors()
    end)
end)
