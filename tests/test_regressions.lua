-- One test per defect found by review after the first full pass. Each
-- describes the sequence that went wrong.

local T = require("framework")
local H = require("helpers")

local DJ = { name = "Dee", realm = "Jay" } -- an officer
local MUSIC = "Sound_EnableMusic"

local function boot(options)
    local ctx = H.Boot(options)
    ctx.wow:AddGuildMember(DJ, 1)
    ctx:Module("Roster"):ScanRoster()
    return ctx
end

local function now(ctx)
    return math.floor(ctx.wow.time)
end

local function playing(ctx)
    local current = ctx:Module("Player"):GetCurrent()
    return current and current.trackId or nil
end

--- The client stood still (a loading screen): time passed, no timer ran.
local function freeze(ctx, seconds)
    ctx.wow.uptime = ctx.wow.uptime + seconds
    ctx.wow.time = ctx.wow.time + seconds
end

-- Library used here: song 1 = 101 s, song 2 = 60 s, song 5 = 31 s.

T.describe("Regression: the game's own music is always put back", function()
    T.it("after a loading screen cut a song that is not started again", function()
        local ctx = boot()
        ctx.ns.Settings:Set("joinPolicy", "wait")
        local t = now(ctx)
        ctx:AddonMessage(DJ, ctx:StateText({ station = t, track = 1, startAt = t + 3, duration = 101 }))
        ctx.wow:Advance(30)
        T.equal(ctx.wow.cvars[MUSIC], "0")
        ctx.wow:CutSounds()
        ctx.wow:Fire("LOADING_SCREEN_DISABLED")
        ctx.wow:Advance(2)
        T.isNil(playing(ctx), "waiting for the next song, by the player's choice")
        ctx:AddonMessage(DJ, "2;E;" .. t .. ";2") -- and the DJ leaves before there is one
        ctx.wow:Advance(10)
        T.equal(ctx.wow.cvars[MUSIC], "1")
        T.falsy(ctx:DB().restoreMusic)
    end)

    T.it("after a loading screen cut the sound test", function()
        local ctx = boot()
        ctx:Slash("test")
        ctx.wow:Advance(2)
        T.equal(ctx.wow.cvars[MUSIC], "0")
        ctx.wow:CutSounds()
        ctx.wow:Fire("LOADING_SCREEN_DISABLED")
        ctx.wow:Advance(10)
        T.equal(ctx.wow.cvars[MUSIC], "1")
    end)

    T.it("and is never switched off for a song the client refused to play", function()
        local ctx = boot()
        ctx.wow.playResult = false
        local t = now(ctx)
        ctx:AddonMessage(DJ, ctx:StateText({ station = t, track = 1, startAt = t + 3, duration = 101 }))
        ctx.wow:Advance(20)
        T.equal(ctx:Module("Station"):GetView().status, "refused")
        T.equal(ctx.wow.cvars[MUSIC], "1")
        for _, write in ipairs(ctx.wow.cvarWrites) do
            T.notEqual(write.name, MUSIC, "the game's music was touched")
        end
    end)

    T.it("comes back when a refused song follows one that played", function()
        local ctx = boot()
        local t = now(ctx)
        ctx:AddonMessage(
            DJ,
            ctx:StateText({
                station = t,
                track = 5,
                startAt = t + 3,
                duration = 31,
                next = 2,
                nextStartAt = t + 35,
                nextDuration = 60,
            })
        )
        ctx.wow:Advance(10)
        T.equal(ctx.wow.cvars[MUSIC], "0")
        ctx.wow.playResult = false -- say, song 2 arrived in an update and the game was not restarted
        ctx.wow:Advance(35)
        T.equal(ctx:Module("Station"):GetView().status, "refused")
        T.equal(ctx.wow.cvars[MUSIC], "1", "silence must not also cost the game's music")
    end)

    T.it("keeps its reminder when the client refuses to switch the music back on", function()
        local ctx = boot()
        local Player = ctx:Module("Player")
        Player:Play(ctx:Module("Library"):Get(5), "k")
        T.truthy(ctx:DB().restoreMusic)
        ctx.wow.cvarsLocked = true
        Player:Stop()
        ctx.wow:Advance(10)
        T.equal(ctx.wow.cvars[MUSIC], "0")
        T.truthy(ctx:DB().restoreMusic, "still owed")
        -- The next login tries again.
        local again = H.Boot({ saved = ctx:DB(), login = false })
        again.wow.cvars[MUSIC] = "0"
        again.wow:Fire("PLAYER_LOGIN")
        T.equal(again.wow.cvars[MUSIC], "1")
        T.falsy(again:DB().restoreMusic)
    end)
end)

T.describe("Regression: a timer that fires late", function()
    local function announce(ctx, startsIn, track, duration)
        local t = now(ctx)
        ctx:AddonMessage(DJ, ctx:StateText({ station = t, track = track, startAt = t + startsIn, duration = duration }))
    end

    T.it("does not start a song late for a listener who prefers to wait", function()
        local ctx = boot()
        ctx.ns.Settings:Set("joinPolicy", "wait")
        announce(ctx, 3, 1, 101)
        freeze(ctx, 15) -- the song's start falls inside a loading screen
        ctx.wow:Advance(0.5)
        T.equal(#ctx.wow.played, 0)
        T.equal(ctx:Module("Station"):GetView().status, "waiting")
    end)

    T.it("starts it from the top, marked as behind, for a listener who prefers that", function()
        local ctx = boot()
        ctx.ns.Settings:Set("joinPolicy", "restart")
        announce(ctx, 3, 1, 101)
        freeze(ctx, 15)
        ctx.wow:Advance(0.5)
        T.equal(playing(ctx), 1)
        T.truthy(ctx:Module("Station"):GetView().behind)
    end)

    T.it("never starts a song whose turn is already over", function()
        local ctx = boot()
        announce(ctx, 3, 5, 31)
        freeze(ctx, 40)
        ctx.wow:Advance(0.5)
        T.equal(#ctx.wow.played, 0)
        T.equal(ctx:Module("Station"):GetView().status, "idle")
        ctx:AssertNoErrors()
    end)

    T.it("still starts on time after a freeze that ended before the song", function()
        local ctx = boot()
        announce(ctx, 10, 1, 101)
        freeze(ctx, 6)
        ctx.wow:Advance(4.2)
        T.equal(playing(ctx), 1)
        T.falsy(ctx:Module("Station"):GetView().behind)
    end)
end)

T.describe("Regression: who is on air", function()
    -- The air check is now about a party's one station; a guild has several
    -- (this test used to be about the guild).
    T.it("a party member who could not hear the DJ is still stopped by the air check", function()
        for _, delay in ipairs({ 0.25, 1, 2 }) do
            local net = H.Network({
                { name = "Gil", realm = "Master", rankIndex = 0 },
                { name = "Anna", realm = "Member", rankIndex = 3 },
                { name = "Cara", realm = "Member", rankIndex = 3 },
            })
            net:Party({ "Gil", "Anna", "Cara" })
            net:Advance(5)
            net.Cara.wow.chatLockdown = true -- in a dungeon: hears nothing from here on
            T.equal(net.Anna:Module("Booth"):Request("party"), "checking")
            net:Advance(4.5)
            T.truthy(net.Anna:Module("Booth"):IsOnAir())
            net:Advance(10)
            net.Anna:Module("Booth"):Play(1) -- a fresh programme goes out right now
            net:Advance(delay)
            net.Cara.wow.chatLockdown = false -- out of the dungeon, and straight to the button
            T.isNil(net.Cara:Module("Station"):GetSession(), "Cara has not heard of Anna")
            T.equal(net.Cara:Module("Booth"):Request("party"), "checking")
            net:Advance(8)
            T.falsy(net.Cara:Module("Booth"):IsOnAir(), "after " .. delay .. " s: Cara must be told the air is taken")
            T.truthy(net.Anna:Module("Booth"):IsOnAir(), "after " .. delay .. " s: Anna keeps the air")
            T.truthy(net.Cara:Said("Anna Member is already on air"))
            net:AssertNoErrors()
        end
    end)

    T.it(
        "a guild member who could not hear a station learns of it in the air check, and numbers hers after it",
        function()
            local net = H.Network({
                { name = "Gil", realm = "Master", rankIndex = 0 },
                { name = "Anna", realm = "Member", rankIndex = 3 },
                { name = "Cara", realm = "Member", rankIndex = 3 },
            })
            net.Gil:Module("Policy"):Set(true)
            net:Advance(1)
            net.Cara.wow.chatLockdown = true
            T.equal(net.Anna:Module("Booth"):Request(), "checking")
            net:Advance(4.5)
            net.Cara.wow.chatLockdown = false
            T.equal(#net.Cara:Module("Station"):GetStations(), 0, "Cara has not heard of Anna's station")
            T.equal(net.Cara:Module("Booth"):Request(), "checking")
            net:Advance(8)
            T.truthy(net.Cara:Module("Booth"):IsOnAir())
            T.truthy(net.Anna:Module("Booth"):IsOnAir())
            T.truthy(net.Cara:Module("Booth").station > net.Anna:Module("Booth").station)
            T.equal(net.Gil:Module("Station"):CountLive("guild"), 2)
            net:AssertNoErrors()
        end
    )

    T.it("answers a question within a second and a half, however many are asked", function()
        local ctx = H.Boot({ player = { name = "Olive", realm = "Officer", rankIndex = 1 } })
        ctx.wow:AddGuildMember(DJ, 3)
        ctx:Module("Roster"):ScanRoster()
        ctx:Module("Booth"):Request()
        ctx.wow:Advance(5)
        ctx:Module("Booth"):Play(1) -- a programme just went out
        ctx:ClearSent()
        for _ = 1, 8 do
            ctx:AddonMessage(DJ, "2;Q;0.1.0")
            ctx.wow:Advance(0.2) -- more questions keep coming
        end
        T.equal(#ctx:Sent("S"), 1, "answered once, on time, not pushed back by the later questions")
        T.truthy(ctx:Sent("S")[1].at - (ctx.wow.uptime - 1.6) <= 1.5)
    end)

    T.it("refuses a station numbered in the far future, which no new station could be numbered after", function()
        local ctx = H.Boot({ player = { name = "Olive", realm = "Officer", rankIndex = 1 } })
        ctx.wow:AddGuildMember(DJ, 1)
        ctx:Module("Roster"):ScanRoster()
        ctx:AddonMessage(DJ, ctx:StateText({ station = 4102444800 }))
        ctx:AddonMessage(DJ, ctx:StateText({ station = now(ctx) + 100000 }))
        T.isNil(ctx:Module("Station"):GetSession())
        T.equal(ctx:Module("Station").counters.refused, 2)
        -- A clock a few minutes ahead is still accepted, and a new station
        -- is numbered after it.
        ctx:AddonMessage(DJ, ctx:StateText({ station = now(ctx) + 200 }))
        T.equal(ctx:Module("Station"):GetSession().djName, "Dee Jay")
        T.equal(ctx:Module("Booth"):Request(), "checking")
        ctx.wow:Advance(5)
        T.equal(#ctx:Sent("S"), 1, "the new station really went out")
        T.truthy(ctx:LastSent("S").station > now(ctx) + 195)
        ctx:AssertNoErrors()
    end)
end)

T.describe("Regression: chatter", function()
    T.it("does not ask what is on every time combat starts or ends", function()
        local ctx = boot()
        ctx:ClearSent()
        for _ = 1, 6 do
            ctx.wow:Fire("ADDON_RESTRICTION_STATE_CHANGED", 0, 1) -- combat
            ctx.wow:Advance(11)
            ctx.wow:Fire("ADDON_RESTRICTION_STATE_CHANGED", 0, 0)
            ctx.wow:Advance(11)
        end
        T.equal(#ctx:Sent(), 0)
    end)

    T.it("asks once after really having been cut off", function()
        local ctx = boot()
        ctx:ClearSent()
        ctx.wow.chatLockdown = true
        -- No event told us; a message we may not read is how we find out.
        ctx.wow:Fire("CHAT_MSG_ADDON", H.PREFIX, H.Secret("string"), "GUILD", H.Secret("string"), "", 0, 0, "", 0)
        ctx.wow:Advance(60)
        ctx.wow.chatLockdown = false
        ctx.wow:Fire("ADDON_RESTRICTION_STATE_CHANGED", 5, 0)
        ctx.wow:Advance(2)
        T.equal(#ctx:Sent("Q"), 1)
        ctx.wow:Fire("ADDON_RESTRICTION_STATE_CHANGED", 0, 1)
        ctx.wow:Advance(30)
        T.equal(#ctx:Sent("Q"), 1, "and not again for unrelated restrictions")
    end)
end)

T.describe("Regression: open decks after a demotion", function()
    local function guild()
        return H.Network({
            { name = "Gil", realm = "Master", rankIndex = 0 },
            { name = "Olga", realm = "Officer", rankIndex = 1 },
            { name = "Mo", realm = "Member", rankIndex = 3 },
        })
    end

    local function demote(net, name)
        local ctx = net[name]
        ctx.wow.player.rankIndex = 3
        for _, member in ipairs(net.guild.members) do
            if member.fullName == ctx.wow:SenderName() then
                member.rankIndex = 3
            end
        end
        for _, client in ipairs(net.clients) do
            client.wow:Fire("GUILD_ROSTER_UPDATE", false)
        end
        net:Advance(6)
    end

    T.it("a newcomer still learns that the decks are open", function()
        local net = guild()
        T.truthy(net.Olga:Module("Policy"):Set(true))
        net:Advance(400) -- the change is history by now
        demote(net, "Olga")
        local nina = net:Join({ name = "Nina", realm = "Newcomer", rankIndex = 3 })
        net:Advance(30)
        T.truthy(nina:Module("Policy"):IsOpen(), "the record reached her although its author is no officer any more")
        T.equal(net.Mo:Module("Booth"):Request(), "checking")
        net:Advance(5)
        net.Mo:Module("Booth"):Play(2)
        net:Advance(6)
        T.equal(playing(nina), 2, "and she hears the member who DJs")
        net:AssertNoErrors()
    end)

    T.it("a member who was offline still learns that the decks were closed", function()
        local net = guild()
        net.Gil:Module("Policy"):Set(true)
        net:Advance(2)
        net.Mo.offline = true
        net:Advance(10)
        T.truthy(net.Olga:Module("Policy"):Set(false))
        net:Advance(400)
        demote(net, "Olga")
        net.Mo.offline = false
        net.Mo:Module("Station"):Query(true) -- back online, asks what is on
        net:Advance(30)
        T.falsy(net.Mo:Module("Policy"):IsOpen())
        T.equal(net.Mo:Module("Booth"):Request(), "rank")
        net:AssertNoErrors()
    end)
end)

T.describe("Regression: the game window loses focus (reported from the live game)", function()
    -- "The song stops playing if I tab out, and then if I tab back in, it
    -- won't finish playing."

    local function onAir(ctx, track, duration)
        local t = now(ctx)
        ctx:AddonMessage(DJ, ctx:StateText({ station = t, track = track, startAt = t + 3, duration = duration }))
        ctx.wow:Advance(10)
        return t
    end

    T.it("switches sound in the background on as soon as the station is on air", function()
        local ctx = boot()
        local t = now(ctx)
        ctx:AddonMessage(DJ, ctx:StateText({ station = t })) -- on air, nothing playing yet
        T.equal(ctx.wow.cvars.Sound_EnableSoundWhenGameIsInBG, "1")
        ctx:AddonMessage(DJ, "2;E;" .. t .. ";2")
        ctx.wow:Advance(6)
        T.equal(ctx.wow.cvars.Sound_EnableSoundWhenGameIsInBG, "0", "and back off when the station is")
    end)

    T.it("does not, for a listener who is tuned out", function()
        local ctx = boot()
        ctx:Module("Station"):TuneOut()
        onAir(ctx, 1, 101)
        T.equal(ctx.wow.cvars.Sound_EnableSoundWhenGameIsInBG, "0")
    end)

    T.it("jumps back in at the right spot after a song was killed", function()
        local ctx = boot()
        ctx.ns.Settings:Set("playInBackground", false) -- the player wants the game silent in the background
        local t = onAir(ctx, 1, 101)
        ctx.wow:CutSounds() -- tabbed out: the client kills the song
        ctx.wow:Advance(20.5) -- back in the game: two looks, then the next join point
        T.equal(playing(ctx), 1)
        local view = ctx:Module("Station"):GetView()
        T.equal(view.status, "playing")
        T.falsy(view.behind)
        T.near(view.elapsed, now(ctx) - (t + 3), 0.6, "at the spot the song has reached meanwhile")
        T.equal(ctx:Module("Player").stats.cut, 1)
        ctx:AssertNoErrors()
    end)

    T.it("starts a killed song again from the top, for a listener who prefers that", function()
        local ctx = boot()
        ctx.ns.Settings:Set("joinPolicy", "restart")
        ctx.ns.Settings:Set("playInBackground", false)
        onAir(ctx, 1, 101)
        T.equal(#ctx.wow.played, 1)
        ctx.wow:CutSounds() -- tabbed out: the client kills the song
        ctx.wow:Advance(10.5) -- back in the game; two looks five seconds apart
        T.equal(#ctx.wow.played, 2, "started again")
        T.equal(playing(ctx), 1)
        T.truthy(ctx:Module("Station"):GetView().behind, "from the top, so behind the others")
        T.equal(ctx:Module("Player").stats.cut, 1)
        ctx:AssertNoErrors()
    end)

    T.it("waits for the next song instead, when that is the player's choice", function()
        local ctx = boot()
        ctx.ns.Settings:Set("playInBackground", false)
        ctx.ns.Settings:Set("joinPolicy", "wait")
        onAir(ctx, 1, 101)
        ctx.wow:CutSounds()
        ctx.wow:Advance(10.5)
        T.equal(#ctx.wow.played, 1)
        T.equal(ctx:Module("Station"):GetView().status, "waiting", "and the window says so, instead of a running clock")
    end)

    T.it("is not fooled by a single odd answer from the client", function()
        local ctx = boot()
        onAir(ctx, 1, 101)
        local record = ctx.wow.played[1]
        record.cut = true -- one look says "not playing" ...
        ctx.wow:Advance(5)
        record.cut = nil -- ... the next says "playing" again
        ctx.wow:Advance(20)
        T.equal(#ctx.wow.played, 1, "the song was left alone")
        T.equal(ctx:Module("Player").stats.cut, 0)
    end)

    T.it("never restarts a song on a client that cannot tell whether it is playing", function()
        local ctx = boot({ isPlayingMode = "never" })
        onAir(ctx, 1, 101)
        ctx.wow:Advance(60)
        T.equal(#ctx.wow.played, 1)
        local other = boot({ isPlayingMode = "missing" })
        onAir(other, 1, 101)
        other.wow:CutSounds()
        other.wow:Advance(60)
        T.equal(#other.wow.played, 1)
    end)

    T.it("does not mistake a song that simply ended for one that was cut", function()
        local ctx = boot()
        onAir(ctx, 5, 31) -- 30.2 s of audio in a 31 s turn; seven seconds are played
        ctx.wow:Advance(22.4) -- into the song's last second
        ctx.wow.played[1].cut = true -- the audio runs out; the client says "not playing"
        ctx.wow:Advance(30)
        T.equal(#ctx.wow.played, 1)
        T.equal(ctx:Module("Player").stats.cut, 0)
        T.equal(ctx:Module("Station"):GetView().status, "idle")
    end)

    T.it("also rescues the DJ's own copy", function()
        local ctx = H.Boot({ player = { name = "Olive", realm = "Officer", rankIndex = 1 } })
        ctx.ns.Settings:Set("playInBackground", false)
        ctx:Module("Booth"):Request()
        ctx.wow:Advance(5)
        ctx:Module("Booth"):Play(1)
        ctx.wow:Advance(15)
        ctx.wow:CutSounds()
        ctx.wow:Advance(20.5)
        T.equal(playing(ctx), 1)
        T.truthy(#ctx.wow.played >= 2, "sounding again")
        T.falsy(ctx:Module("Station"):GetView().behind, "at the right spot")
        T.truthy(ctx:Module("Booth"):IsOnAir(), "and stays on air throughout")
        ctx:AssertNoErrors()
    end)
end)
