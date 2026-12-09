-- Song requests (docs/STATIONS.md phase B): a listener asks the DJ of the
-- station they hear for a SoundCloud track, through their companion app;
-- the DJ adds it to the queue, plays it next, or declines; the listener is
-- told.

local T = require("framework")
local H = require("helpers")
local App = require("mocks.app")

local DJ = { name = "Dee", realm = "Jay" } -- an officer
local MEMBER = { name = "Mo", realm = "Member" }
local ANA = { name = "Ana", realm = "Able" }

local function now(ctx)
    return math.floor(ctx.wow.time)
end

--- The RESOLVED answer the app gives about a track.
local function resolved(req, status, track, duration, title, artist)
    return string.char(0x83, req, status)
        .. App.Pack(track, 6)
        .. App.Pack(duration, 3)
        .. string.char(#title)
        .. title
        .. string.char(#artist)
        .. artist
end

--- The app answers the link it was last asked about with a track.
local function answer(app, scId, title, artist, duration)
    local asked = assert(app:Last(0x04), "the app was asked about the link")
    app:Send(resolved(asked:byte(2), 0, scId, duration or 200, title, artist or ""))
end

--- A guild: Olive DJs; Mo and Pat listen with the companion app, Gil
--- without it.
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
    net:Advance(5)
    T.equal(net.Olive:Module("Booth"):Request(), "checking")
    net:Advance(4.5)
    net.Olive:Module("Booth"):Play(1)
    net:Advance(5)
    return net, apps
end

--- `who` asks for a track by its link; the app answers; the request goes out.
local function ask(net, apps, who, scId, title)
    net[who]:Slash("request https://soundcloud.com/someone/" .. scId)
    net:Advance(2)
    answer(apps[who], scId, title, "Artist " .. scId)
    net:Advance(2)
end

local function pending(ctx)
    local titles = {}
    for index, request in ipairs(ctx:Module("Requests"):GetPending()) do
        titles[index] = request.title .. " (" .. request.name .. ")"
    end
    return titles
end

T.describe("Requests: from a listener to the DJ and back", function()
    T.it("a listener asks for a track, the DJ adds it to the queue, and the listener is told", function()
        local net, apps = guild()
        ask(net, apps, "Mo", 293, "Flickermood")
        T.truthy(net.Mo:Said("Request sent: Flickermood. Olive Officer will answer it."))
        T.same(pending(net.Olive), { "Flickermood (Mo Member)" })
        T.truthy(net.Olive:Said("Song request from Mo Member: Flickermood"))
        T.equal(net.Mo:Module("Requests"):GetAsked().title, "Flickermood")

        T.truthy(net.Olive.ns.SlashCommands.AnswerRequest("Mo-Member", "queued"))
        net:Advance(1)
        T.same(pending(net.Olive), {})
        local Library = net.Olive:Module("Library")
        local booth = net.Olive:Module("Booth"):GetView()
        T.equal(booth.queue[1].id, Library.RemoteId(293), "saved to the DJ's songs and queued")
        T.equal(booth.queueBy[1], "Mo Member")
        T.equal(booth.nextBy, "Mo Member", "and it is announced next")
        T.truthy(net.Mo:Said("Olive Officer added your request to the queue: Flickermood"))
        T.isNil(net.Mo:Module("Requests"):GetAsked())
        T.falsy(net.Pat:Said("added your request"), "only the one who asked is told")
        net:AssertNoErrors()
    end)

    T.it("plays a request next, before the queue, and declines another", function()
        local net, apps = guild()
        local Booth = net.Olive:Module("Booth")
        Booth:Enqueue(2)
        ask(net, apps, "Pat", 444, "Another")
        ask(net, apps, "Mo", 555, "Not Now")
        T.same(pending(net.Olive), { "Not Now (Mo Member)", "Another (Pat Plain)" }, "the newest first")
        T.truthy(net.Olive.ns.SlashCommands.AnswerRequest("Pat-Plain", "next"))
        T.truthy(net.Olive.ns.SlashCommands.AnswerRequest("Mo-Member", "declined"))
        net:Advance(1)
        local view = Booth:GetView()
        T.equal(view.queue[1].id, net.Olive:Module("Library").RemoteId(444))
        T.equal(view.queue[2].id, 2)
        T.truthy(net.Pat:Said("Olive Officer plays your request next: Another"))
        T.truthy(net.Mo:Said("Olive Officer declined your request: Not Now"))
        T.isNil(
            net.Olive:Module("Library"):Get(net.Olive:Module("Library").RemoteId(555)),
            "a declined track is not saved"
        )
        T.equal(#view.queue, 2)
        net:AssertNoErrors()
    end)

    T.it("keeps one request per listener: a new one replaces the one before", function()
        local net, apps = guild()
        ask(net, apps, "Mo", 111, "First")
        ask(net, apps, "Mo", 222, "Second")
        T.same(pending(net.Olive), { "Second (Mo Member)" })
        T.equal(net.Mo:Module("Requests"):GetAsked().title, "Second")
        T.truthy(net.Olive.ns.SlashCommands.AnswerRequest("Mo-Member", "queued"))
        net:Advance(1)
        T.truthy(net.Mo:Said("added your request to the queue: Second"))
        net:AssertNoErrors()
    end)

    T.it("takes no requests when the DJ says so, and drops those that wait", function()
        local net, apps = guild()
        ask(net, apps, "Mo", 293, "Flickermood")
        T.equal(#net.Olive:Module("Requests"):GetPending(), 1)
        net.Olive:Slash("requests off")
        T.truthy(net.Olive:Said("Your station takes no song requests."))
        net:Advance(1)
        T.equal(#net.Olive:Module("Requests"):GetPending(), 0, "what waited is dropped")
        T.equal(net.Olive:LastSent("S").flags % 4 >= 2, false, "the programme says so")
        net.Pat.wow.chat = {}
        net.Pat:Slash("request https://soundcloud.com/someone/1")
        T.truthy(net.Pat:Said("This station takes no song requests right now."))
        T.isNil(apps.Pat:Last(0x04), "the app is not even asked")
        -- A request that arrives anyway is refused.
        net.Olive:AddonMessage(
            net.Mo.wow.player,
            net.Olive:Module("Comm").Encode("R", {
                station = net.Olive:Module("Booth").station,
                req = 9,
                track = 1000000000001,
                duration = 60,
                title = "Sneaky",
                artist = "",
            })
        )
        T.equal(#net.Olive:Module("Requests"):GetPending(), 0)
        net.Olive:Slash("requests on")
        net:Advance(1)
        T.truthy(net.Pat:Module("Requests"):Target(), "open again")
        net:AssertNoErrors()
    end)

    T.it("drops what waits when the station ends", function()
        local net, apps = guild()
        ask(net, apps, "Mo", 293, "Flickermood")
        net.Olive:Module("Booth"):GoOffAir()
        net:Advance(1)
        T.equal(#net.Olive:Module("Requests"):GetPending(), 0)
        net:Advance(31)
        T.isNil(net.Mo:Module("Requests").asked["guild:" .. string.format("%.0f", net.Olive:Module("Booth").station)])
        net:AssertNoErrors()
    end)

    T.it("asks only for a track, through the app, of a station the player hears", function()
        local net, apps = guild()
        -- A playlist link is refused.
        net.Mo:Slash("request https://soundcloud.com/someone/sets/night")
        net:Advance(2)
        local req = apps.Mo:Last(0x04):byte(2)
        apps.Mo:Send(resolved(req, 1, 0, 0, "Night", ""))
        apps.Mo:Send(string.char(0x86, req, 0) .. "T\t1\t60\t0\tOne\tA\n")
        net:Advance(2)
        T.truthy(net.Mo:Said("Only a track can be requested, not a playlist or a profile."))
        T.equal(#net.Olive:Module("Requests"):GetPending(), 0)
        -- Without the app.
        net.Gil:Slash("request https://soundcloud.com/someone/1")
        T.truthy(net.Gil:Said("The companion app is not running."))
        -- Tuned out.
        net.Pat:Module("Station"):TuneOut()
        net.Pat:Slash("request https://soundcloud.com/someone/1")
        T.truthy(net.Pat:Said("Tune in to a station first."))
        -- The DJ.
        net.Olive:Slash("request https://soundcloud.com/someone/1")
        T.truthy(net.Olive:Said("You are on air: queue it yourself."))
        net.Mo:Slash("request")
        T.truthy(net.Mo:Said("Paste the link of a SoundCloud track or a YouTube video after it"))
        net:AssertNoErrors()
    end)
end)

T.describe("Requests: the DJ's side", function()
    --- An officer on air, with requests coming in from guild members.
    local function onAir()
        local ctx = H.Boot({ player = { name = "Olive", realm = "Officer", rankIndex = 1 } })
        ctx.wow:AddGuildMember(DJ, 1)
        ctx.wow:AddGuildMember(MEMBER, 3)
        ctx.wow:AddGuildMember(ANA, 3)
        ctx:Module("Roster"):ScanRoster()
        ctx:Module("Booth"):Request()
        ctx.wow:Advance(5)
        return ctx
    end

    local function request(ctx, who, req, title, station)
        ctx:AddonMessage(
            who,
            ctx:Module("Comm").Encode("R", {
                station = station or ctx:Module("Booth").station,
                req = req,
                track = 1000000000000 + req,
                duration = 120,
                title = title,
                artist = "",
            })
        )
    end

    T.it("drops a request after fifteen minutes without an answer", function()
        local ctx = onAir()
        request(ctx, MEMBER, 1, "Old")
        ctx.wow:Advance(600)
        request(ctx, ANA, 2, "Newer")
        ctx.wow:Advance(330)
        T.same(pending(ctx), { "Newer (Ana Able)" })
        ctx.wow:Advance(600)
        T.same(pending(ctx), {})
        ctx:AssertNoErrors()
    end)

    T.it("ignores a request for another station, and says so in chat at most every ten seconds", function()
        local ctx = onAir()
        request(ctx, MEMBER, 1, "Elsewhere", now(ctx) - 999)
        T.equal(#ctx:Module("Requests"):GetPending(), 0)
        ctx.wow.chat = {}
        request(ctx, MEMBER, 2, "One")
        request(ctx, ANA, 3, "Two")
        local notices = 0
        for _, line in ipairs(ctx.wow.chat) do
            if line:find("Song request from", 1, true) then
                notices = notices + 1
            end
        end
        T.equal(notices, 1, "one line for a burst")
        ctx.wow:Advance(11)
        request(ctx, ANA, 4, "Three")
        T.truthy(ctx:Said("Song request from Ana Able: Three"))
        T.same(pending(ctx), { "Three (Ana Able)", "One (Mo Member)" })
        ctx:AssertNoErrors()
    end)

    T.it("keeps at most thirty waiting, and is not flooded by one listener", function()
        local ctx = onAir()
        for index = 1, 35 do
            local who = {
                name = "Fan" .. string.char(64 + math.ceil(index / 26)) .. string.char(64 + (index - 1) % 26 + 1),
                realm = "Crowd",
            }
            ctx.wow:AddGuildMember(who, 3)
        end
        ctx:Module("Roster"):ScanRoster()
        for index = 1, 35 do
            local who = {
                name = "Fan" .. string.char(64 + math.ceil(index / 26)) .. string.char(64 + (index - 1) % 26 + 1),
                realm = "Crowd",
            }
            request(ctx, who, index, "Song " .. index)
            ctx.wow:Advance(0.01)
        end
        local list = ctx:Module("Requests"):GetPending()
        T.equal(#list, 30)
        T.equal(list[1].title, "Song 35", "the newest are kept")
        -- One listener sending over and over: one request, and the rest is
        -- dropped by the messaging limits.
        for index = 1, 30 do
            request(ctx, MEMBER, 100 + index, "Spam " .. index)
        end
        local mine = 0
        for _, entry in ipairs(ctx:Module("Requests"):GetPending()) do
            if entry.key == "Mo-Member" then
                mine = mine + 1
            end
        end
        T.equal(mine, 1)
        T.truthy((ctx:Module("Comm").counters.rejected.flood or 0) >= 10)
        ctx:AssertNoErrors()
    end)

    T.it("answers with a DECISION to the room, one for each request", function()
        local ctx = onAir()
        request(ctx, MEMBER, 7, "One")
        request(ctx, ANA, 8, "Two")
        ctx.wow.chatLockdown = true -- nothing goes out for a while
        T.truthy(ctx:Module("Requests"):Answer("Mo-Member", "declined"))
        T.truthy(ctx:Module("Requests"):Answer("Ana-Able", "queued"))
        ctx.wow.chatLockdown = false
        ctx.wow:Fire("ADDON_RESTRICTION_STATE_CHANGED", 5, 0)
        ctx.wow:Advance(3)
        local decisions = {}
        for index, message in ipairs(ctx:Sent("D")) do
            local decoded = ctx:Module("Comm").Decode(message.text)
            decisions[index] = decoded.requester .. "=" .. decoded.outcome .. "#" .. decoded.req
        end
        T.same(decisions, { "Mo-Member=declined#7", "Ana-Able=queued#8" }, "neither replaced the other while waiting")
        T.same({ ctx:Module("Requests"):Answer("Mo-Member", "queued") }, { false, "unknown" })
        ctx:AssertNoErrors()
    end)

    T.it("lists and answers requests on My station, and takes them or not with a tick", function()
        local ctx = onAir()
        ctx:Module("Booth"):Play(1)
        ctx.ns.UI:ShowPage("dj")
        ctx.wow:Advance(0.2)
        local box = ctx.ns.UI.window.pages.dj.upnext
        T.truthy(box.requestsHeader:IsShown())
        T.equal(box.requestsHeader:GetText(), "Requests (0)")
        T.truthy(box.requestsEmpty:IsShown())
        request(ctx, MEMBER, 1, "Asked For")
        request(ctx, ANA, 2, "Not This")
        ctx.wow:Advance(0.5)
        T.equal(box.requestsHeader:GetText(), "Requests (2)")
        T.contains(box.requests.rows[1].title:GetText(), "Not This")
        T.contains(box.requests.rows[2].title:GetText(), "from Mo Member")
        box.requests.rows[2].add:Click()
        ctx.wow:Advance(0.5)
        T.contains(box.list.rows[1].title:GetText(), "requested by Mo Member")
        T.contains(box.next:GetText(), "requested by Mo Member")
        box.requests.rows[1].decline:Click()
        ctx.wow:Advance(0.5)
        T.equal(box.requestsHeader:GetText(), "Requests (0)")
        for _, row in ipairs({ box.requests.rows[1] }) do
            for _, widget in ipairs({ row.add, row.playNext, row.decline }) do
                widget:GetScript("OnEnter")(widget)
                widget:GetScript("OnLeave")(widget)
            end
        end
        T.truthy(box.take.tick:IsShown())
        box.take:Click()
        ctx.wow:Advance(0.5)
        T.falsy(ctx.ns.Settings:Get("takeRequests"))
        T.equal(ctx:LastSent("S").flags, 1, "leadership only: no requests")
        T.equal(box.requestsEmpty:GetText(), "Your station takes no song requests.")
        ctx:Slash("requests")
        T.truthy(ctx:Said("Your station takes no song requests."))
        ctx:AssertNoErrors()
    end)

    T.it("leaves a track the DJ saved as the DJ saved it, and saves none it could not queue", function()
        local ctx = onAir()
        local Library = ctx:Module("Library")
        assert(Library:AddRemote(1, "The DJ's title", "The DJ's artist", 300))
        request(ctx, MEMBER, 1, "A listener's title")
        T.truthy(ctx.ns.SlashCommands.AnswerRequest("Mo-Member", "queued"))
        local saved = Library:Get(1000000000001)
        T.same({ saved.title, saved.artist, saved.duration }, { "The DJ's title", "The DJ's artist", 300 })
        -- A co-DJ's song that does not fit in the queue is not kept.
        local Booth = ctx:Module("Booth")
        ctx:Module("Crew").list = { "Mo-Member" }
        Booth.Enqueue = function()
            return false, "full"
        end
        request(ctx, MEMBER, 2, "No room")
        T.isNil(Library:Get(1000000000002))
        local refusal = ctx:LastSent("D")
        T.truthy(refusal == nil or refusal.req ~= 2, "and no refusal is sent")
        ctx:AssertNoErrors()
    end)
end)

T.describe("Requests: the listener's side", function()
    local function listening(options)
        options = options or {}
        options.helpers = true
        options.player = { name = "Pat", realm = "Plain", rankIndex = 3 }
        local ctx = H.Boot(options)
        ctx.wow:AddGuildMember(DJ, 1)
        ctx.wow:AddGuildMember(MEMBER, 3)
        ctx:Module("Roster"):ScanRoster()
        local app = App.new(ctx.wow)
        app:Start()
        ctx.wow:Advance(5)
        local t = now(ctx)
        ctx:AddonMessage(DJ, ctx:StateText({ station = t - 10, flags = 3 }))
        return ctx, app, t - 10
    end

    T.it("believes an answer only from the station's DJ, about this player's latest request", function()
        local ctx, app, id = listening()
        ctx:Slash("request https://soundcloud.com/a/b")
        ctx.wow:Advance(2)
        answer(app, 293, "Flickermood", "Forss")
        ctx.wow:Advance(2)
        local sent = assert(ctx:LastSent("R"))
        T.same({ sent.station, sent.track, sent.title, sent.artist }, { id, 1000000000293, "Flickermood", "Forss" })
        local function decision(from, values)
            ctx:AddonMessage(from, ctx:Module("Comm").Encode("D", values))
        end
        decision(MEMBER, { station = id, req = sent.req, requester = "Pat-Plain", outcome = "queued" })
        decision(DJ, { station = id, req = sent.req, requester = "Mo-Member", outcome = "queued" })
        decision(DJ, { station = id, req = sent.req + 1, requester = "Pat-Plain", outcome = "queued" })
        decision(DJ, { station = id, req = sent.req, requester = "Pat-Plain", outcome = "maybe" })
        T.falsy(ctx:Said("your request"), "none of those")
        T.truthy(ctx:Module("Requests"):GetAsked())
        decision(DJ, { station = id, req = sent.req, requester = "Pat-Plain", outcome = "next" })
        T.truthy(ctx:Said("Dee Jay plays your request next: Flickermood"))
        T.isNil(ctx:Module("Requests"):GetAsked())
        ctx:AssertNoErrors()
    end)

    T.it("offers Request on the Music page instead of Play and Queue", function()
        local ctx, app, id = listening()
        ctx.ns.UI:ShowPage("music")
        ctx.wow:Advance(0.2)
        local page = ctx.ns.UI.window.pages.music
        T.equal(
            page.strip.text:GetText(),
            "Listening to Dee Jay: Request asks them for a SoundCloud track, from a list here or a pasted link."
        )
        T.falsy(page.strip.button:IsShown())
        page.find:SetText("https://soundcloud.com/forss/flickermood")
        T.truthy(page.request:IsShown())
        T.falsy(page.play:IsShown())
        T.falsy(page.queue:IsShown())
        T.truthy(page.save:IsShown())
        T.truthy(page.request:IsEnabled())
        page.request:Click()
        ctx.wow:Advance(2)
        answer(app, 293, "Flickermood", "Forss")
        ctx.wow:Advance(2)
        T.equal(page.find:GetText(), "", "the box empties once it is sent")
        T.contains(page.strip.text:GetText(), "Request sent: Flickermood", "said where the player is looking")
        ctx.wow:Advance(7)
        T.contains(page.strip.text:GetText(), "Your request is with Dee Jay:")
        T.contains(page.strip.text:GetText(), "Flickermood")
        page.find:SetText("https://soundcloud.com/forss/flickermood")
        page.request:GetScript("OnEnter")(page.request)
        page.request:GetScript("OnLeave")(page.request)
        -- A station that takes no requests: there is nobody to ask.
        ctx:AddonMessage(DJ, ctx:StateText({ station = id, rev = 2, flags = 1 }))
        ctx.wow:Advance(0.5)
        T.falsy(page.request:IsShown())
        T.truthy(page.save:IsShown(), "the link can still be saved")
        ctx:AssertNoErrors()
    end)

    T.it("asks for a track with one click on its row", function()
        local ctx, _, id = listening()
        local Library = ctx:Module("Library")
        assert(Library:AddRemote(293, "Flickermood", "Forss", 213))
        ctx.ns.UI:ShowPage("music")
        ctx.wow:Advance(0.2)
        local page = ctx.ns.UI.window.pages.music
        local builtin, saved = page.list.rows[1], page.list.rows[4]
        T.falsy(builtin.buttons.request:IsShown(), "only a SoundCloud track can be asked for")
        builtin:Click()
        T.equal(page.strip.text:GetText(), "Only a SoundCloud track or a YouTube video can be requested.")
        T.isNil(ctx:LastSent("R"))
        T.truthy(saved.buttons.request:IsShown())
        T.falsy(saved.buttons.queue:IsShown())
        saved.buttons.request:GetScript("OnEnter")(saved.buttons.request)
        saved.buttons.request:GetScript("OnLeave")(saved.buttons.request)
        saved:Click()
        local sent = assert(ctx:LastSent("R"))
        T.same(
            { sent.station, sent.track, sent.title, sent.artist, sent.duration },
            { id, Library.RemoteId(293), "Flickermood", "Forss", 213 }
        )
        T.truthy(ctx:Said("Request sent: Flickermood. Dee Jay will answer it."))
        T.contains(saved.info:GetText(), "requested")
        -- The addon's own check, whatever the page offers.
        local Requests = ctx:Module("Requests")
        T.same({ Requests:AskTrack({ scId = 0, title = "x", artist = "", duration = 10 }) }, { false, "notatrack" })
        T.same({ Requests:AskTrack({ scId = 5, title = "x", artist = "" }) }, { false, "notatrack" })
        ctx:AddonMessage(DJ, ctx:StateText({ station = id, rev = 2, flags = 1 }))
        T.same({ Requests:AskTrack({ scId = 5, title = "x", artist = "", duration = 10 }) }, { false, "closed" })
        ctx:AssertNoErrors()
    end)
end)
