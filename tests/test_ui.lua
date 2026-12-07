-- User interface smoke tests. The widget mock is strict: calling a method
-- that the real widget type does not have on the Forever client raises, so
-- building and redrawing every view here catches API mistakes that would
-- otherwise only show up in game.

local T = require("framework")
local H = require("helpers")

local RIVAL = { name = "Rita", realm = "Rival" }

local function officer(options)
    options = options or {}
    options.player = { name = "Olive", realm = "Officer", rankIndex = 1 }
    local ctx = H.Boot(options)
    ctx.wow:AddGuildMember(RIVAL, 1)
    ctx:Module("Roster"):ScanRoster()
    return ctx
end

local function open(ctx, page)
    ctx.ns.UI:ShowPage(page or "station")
    ctx.wow:Advance(0.2)
    return ctx.ns.UI.window, ctx.ns.UI.window.pages.station
end

local function now(ctx)
    return math.floor(ctx.wow.time)
end

T.describe("Window: station page", function()
    T.it("builds and shows an off-air station", function()
        local ctx = H.Boot()
        local window, page = open(ctx)
        T.truthy(window:IsShown())
        T.equal(page.now.status:GetText(), "Off air")
        T.equal(page.now.title:GetText(), "Nobody is on air")
        T.equal(page.now.hint:GetText(), "You will hear the station when a DJ goes on air.")
        T.equal(page.tune.label:GetText(), "Tune out")
        T.equal(page.listHeader:GetText(), "Songs (3)")
        T.equal(window.version:GetText(), "v0.1.0")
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

    T.it("lists the songs", function()
        local ctx = H.Boot()
        local _, page = open(ctx)
        local row = page.list.rows[1]
        T.equal(row.index:GetText(), "1.")
        T.contains(row.title:GetText(), "Song One")
        T.contains(row.title:GetText(), "First Band")
        T.equal(row.duration:GetText(), "1:40")
        T.equal(page.list.rows[3].title:GetText(), "Song Five")
        T.falsy(row.add:IsShown(), "no queue button for somebody who is not on air")
    end)

    T.it("tells a member why there are no DJ controls", function()
        local ctx = H.Boot()
        local _, page = open(ctx)
        T.falsy(page.booth.air:IsShown())
        T.truthy(page.booth.hint:IsShown())
        T.contains(page.booth.hint:GetText(), "Only the guild master and officers can DJ")
        local alone = H.Boot({ guild = false })
        local _, lonely = open(alone)
        T.contains(lonely.booth.hint:GetText(), "join a guild")
    end)

    T.it("shows what is on air and counts the seconds", function()
        local ctx = officer()
        local _, page = open(ctx)
        local t = now(ctx)
        ctx:AddonMessage(RIVAL, ctx:StateText({ session = t, track = 1, startAt = t + 3, duration = 101 }))
        ctx.wow:Advance(0.5)
        T.equal(page.now.status:GetText(), "On air: Rita Rival")
        T.equal(page.now.title:GetText(), "Song One")
        T.equal(page.now.artist:GetText(), "First Band")
        T.contains(page.now.hint:GetText(), "Starts in")
        ctx.wow:Advance(13)
        T.equal(page.now.time:GetText(), "0:10 / 1:40")
        T.truthy(page.now.bar.fraction > 0.09 and page.now.bar.fraction < 0.11)
        T.equal(page.now.hint:GetText(), "")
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
                session = t - 100,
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
        T.equal(page.now.hint:GetText(), "You are tuned out.")
        T.equal(page.tune.label:GetText(), "Tune in")
        page.tune:Click()
        ctx.wow:Advance(1)
        T.equal(page.now.hint:GetText(), "You joined late and run behind until the next song.")

        ctx:AddonMessage(
            RIVAL,
            ctx:StateText({ session = t - 100, rev = 2, track = 77, startAt = now(ctx) + 3, duration = 50 })
        )
        ctx.wow:Advance(5)
        T.equal(page.now.title:GetText(), "A song this version does not have")
        T.equal(page.now.hint:GetText(), "Update the addon to get this song.")

        ctx.wow.playResult = false
        ctx:AddonMessage(
            RIVAL,
            ctx:StateText({ session = t - 100, rev = 3, track = 2, startAt = now(ctx) + 3, duration = 60 })
        )
        ctx.wow:Advance(5)
        T.contains(page.now.hint:GetText(), "check the Dialog sound channel")

        ctx:AddonMessage(RIVAL, ctx:StateText({ session = t - 100, rev = 4 }))
        ctx.wow:Advance(1)
        T.equal(page.now.title:GetText(), "No song is playing")

        ctx:AddonMessage(RIVAL, "1;E;" .. (t - 100) .. ";5")
        ctx.wow:Advance(1)
        T.equal(page.now.artist:GetText(), "Rita Rival went off air.")
        ctx:AssertNoErrors()
    end)

    T.it("warns when the DJ's signal is lost", function()
        local ctx = officer()
        local _, page = open(ctx)
        local t = now(ctx)
        ctx:AddonMessage(RIVAL, ctx:StateText({ session = t, track = 1, startAt = t + 3, duration = 101 }))
        ctx.wow:Advance(85)
        T.equal(page.now.status:GetText(), "Lost contact with Rita Rival")
    end)

    T.it("runs a set with the booth's buttons", function()
        local ctx = officer()
        local _, page = open(ctx)
        local booth = page.booth
        T.truthy(booth.air:IsShown())
        T.equal(booth.air.label:GetText(), "Go on air")
        T.falsy(booth.stop:IsEnabled())
        booth.air:Click()
        ctx.wow:Advance(0.2)
        T.equal(booth.air.label:GetText(), "Checking...")
        T.falsy(booth.air:IsEnabled())
        ctx.wow:Advance(4.5)
        T.equal(booth.air.label:GetText(), "Go off air")
        T.equal(page.now.status:GetText(), "On air: you")
        T.contains(booth.next:GetText(), "Up next: nothing")
        T.equal(page.listHint:GetText(), "Click a song to play it now; + queues it.")

        -- Click the second song to play it.
        page.list.rows[2]:Click()
        ctx.wow:Advance(5.1)
        T.equal(ctx:Module("Player"):GetCurrent().trackId, 2)
        T.equal(page.now.title:GetText(), "Song Two")
        T.contains(booth.next:GetText(), "Up next: Song Five")
        T.truthy(booth.stop:IsEnabled())

        -- Queue the first song with its + button.
        T.truthy(page.list.rows[1].add:IsShown())
        page.list.rows[1].add:Click()
        ctx.wow:Advance(0.2)
        T.contains(booth.next:GetText(), "Up next: Song One")
        T.contains(booth.next:GetText(), "(1 queued)")
        T.truthy(booth.clear:IsShown())
        booth.clear:Click()
        ctx.wow:Advance(0.2)
        T.falsy(booth.clear:IsShown())

        booth.skip:Click()
        ctx.wow:Advance(5.1)
        T.equal(ctx:Module("Player"):GetCurrent().trackId, 5)
        booth.stop:Click()
        ctx.wow:Advance(0.2)
        T.isNil(ctx:Module("Player"):GetCurrent())
        booth.air:Click()
        ctx.wow:Advance(0.2)
        T.equal(booth.air.label:GetText(), "Go on air")
        T.equal(page.now.artist:GetText(), "You went off air.")
        ctx:AssertNoErrors()
    end)

    T.it("steps through the autoplay choices", function()
        local ctx = officer()
        local _, page = open(ctx)
        local cycle = page.booth.autoplay
        T.equal(cycle.button.label:GetText(), "Play the next in the list")
        cycle.button:Click()
        T.equal(ctx.ns.Settings:Get("autoplay"), "shuffle")
        T.equal(cycle.button.label:GetText(), "Play a random song")
        cycle.button:Click("RightButton")
        T.equal(ctx.ns.Settings:Get("autoplay"), "order")
    end)

    T.it("tells a member who clicks a song that they are not on air", function()
        local ctx = H.Boot()
        local _, page = open(ctx)
        page.list.rows[1]:Click()
        T.truthy(ctx:Said("Go on air first"))
        T.equal(#ctx:Sent("S"), 0)
    end)

    T.it("scrolls a long list with a fixed number of rows", function()
        local tracks = {}
        for id = 1, 200 do
            tracks[id] = { id = id, file = id .. ".ogg", title = "Song " .. id, artist = "Band", duration = 100 + id }
        end
        local ctx = H.Boot({ library = { tracks = tracks } })
        local _, page = open(ctx)
        T.truthy(#page.list.rows <= 12, "rows created: " .. #page.list.rows)
        T.equal(page.list.rows[1].index:GetText(), "1.")
        page.list:GetScript("OnMouseWheel")(page.list, -1)
        T.equal(page.list.rows[1].index:GetText(), "4.")
        for _ = 1, 100 do
            page.list:GetScript("OnMouseWheel")(page.list, -1)
        end
        T.equal(page.list.rows[#page.list.rows].index:GetText(), "200.")
        ctx:AssertNoErrors()
    end)

    T.it("shows tooltips without errors", function()
        local ctx = officer()
        local _, page = open(ctx)
        for _, widget in ipairs({
            page.booth.stop,
            page.booth.skip,
            page.booth.autoplay.button,
            page.list.rows[1],
            page.tune,
        }) do
            widget:GetScript("OnEnter")(widget)
            widget:GetScript("OnLeave")(widget)
        end
        ctx:AssertNoErrors()
    end)

    T.it("mentions a newer version when a guild member has one", function()
        local ctx = officer()
        local window = open(ctx)
        ctx:AddonMessage(RIVAL, "1;Q;0.4.0")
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

T.describe("Window: settings page", function()
    T.it("builds and reflects the saved choices", function()
        local ctx = H.Boot()
        local window = open(ctx, "settings")
        T.truthy(window.pages.settings:IsShown())
        T.falsy(window.pages.station:IsShown())
        T.truthy(#window.pages.settings.controls >= 6)
        ctx:AssertNoErrors()
    end)

    T.it("changes settings when its controls are clicked", function()
        local ctx = H.Boot()
        local window = open(ctx, "settings")
        local Settings = ctx.ns.Settings
        local before = {}
        local keys =
            { "tunedIn", "channel", "muteGameMusic", "playInBackground", "joinPolicy", "chatNotices", "minimapHide" }
        for _, key in ipairs(keys) do
            before[key] = Settings:Get(key)
        end
        for _, control in ipairs(window.pages.settings.controls) do
            if control ~= window.pages.settings.decks then
                local target = control.button or control
                target:Click()
            end
        end
        for key, value in pairs(before) do
            T.notEqual(Settings:Get(key), value, key .. " should have changed")
        end
        ctx:AssertNoErrors()
    end)

    T.it("lets an officer open the decks, and nobody else", function()
        local ctx = officer()
        local window = open(ctx, "settings")
        local decks = window.pages.settings.decks
        T.truthy(decks:IsEnabled())
        decks:Click()
        T.truthy(ctx:Module("Policy"):IsOpen())
        T.truthy(decks.tick:IsShown())
        decks:Click()
        T.falsy(ctx:Module("Policy"):IsOpen())

        local member = H.Boot()
        local other = open(member, "settings")
        T.falsy(other.pages.settings.decks:IsEnabled())
        other.pages.settings.decks:Click()
        T.falsy(member:Module("Policy"):IsOpen())
        T.contains(other.pages.settings.decksHint:GetText(), "Only the guild master and officers")
    end)

    T.it("shows a change an officer made while the page is open", function()
        local ctx = H.Boot()
        ctx.wow:AddGuildMember(RIVAL, 1)
        ctx:Module("Roster"):ScanRoster()
        local window = open(ctx, "settings")
        T.falsy(window.pages.settings.decks.tick:IsShown())
        ctx:AddonMessage(RIVAL, "1;O;1;" .. now(ctx) .. ";Rita-Rival")
        ctx.wow:Advance(0.5)
        T.truthy(window.pages.settings.decks.tick:IsShown())
    end)

    T.it("switches between its two pages", function()
        local ctx = H.Boot()
        local window = open(ctx)
        window.tabs.settings:Click()
        T.truthy(window.pages.settings:IsShown())
        window.tabs.station:Click()
        T.truthy(window.pages.station:IsShown())
        T.falsy(window.pages.settings:IsShown())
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
