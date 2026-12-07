-- Randomised whole-guild runs. Six copies of the addon do random things for
-- a while (go on air, take over, play, queue, skip, stop, tune in and out,
-- open and close the decks, enter and leave restricted areas, sit through
-- loading screens, freeze, log out and back in, get promoted and demoted).
-- Then everything is left to settle and the things that must always hold
-- are checked:
--
--   * everybody agrees who is on air, and at most one copy is
--   * whoever is tuned in is playing the song whose turn it is, in step
--   * nothing plays without a station, or while tuned out
--   * once everyone is off air: silence, and the game's music is back on
--   * no copy logged an internal error
--
-- Seeds are fixed, so a failure can be replayed. Set GLP_FUZZ_SEEDS to run
-- more of them (each takes about three seconds):
--
--   set GLP_FUZZ_SEEDS=50 && .tools\lua\lua5.1.exe tests\run.lua fuzz

local T = require("framework")
local H = require("helpers")

local SEEDS = tonumber(os.getenv("GLP_FUZZ_SEEDS") or "") or 2
local EPOCH = 1796000000

local specs = {
    { name = "Gina", realm = "Master", rankIndex = 0 },
    { name = "Olga", realm = "Officer", rankIndex = 1 },
    { name = "Otto", realm = "Officer", rankIndex = 1 },
    { name = "Mo", realm = "Member", rankIndex = 3 },
    { name = "Mia", realm = "Member", rankIndex = 3 },
    { name = "Lars", realm = "Listener", rankIndex = 4 },
}

local function describe(ctx)
    local session = ctx:Module("Station"):GetSession()
    if not session then
        return "nobody"
    end
    return session.djKey .. "#" .. session.id .. (session.lost and "(lost)" or "")
end

--- Runs one seed. Returns the list of problems found and the action log.
local function run(seed)
    math.randomseed(seed * 7919)
    for _ = 1, 5 do
        math.random()
    end
    local problems, log = {}, {}
    local function problem(round, text)
        problems[#problems + 1] = string.format("seed %d round %d: %s", seed, round, text)
    end

    local net = H.Network(specs)
    local live = {}
    for index, ctx in ipairs(net.clients) do
        ctx:Slash("") -- with the window open, so the views are exercised too
        live[index] = ctx
    end
    local function act(ctx, text)
        log[#log + 1] = string.format("%.2f %s: %s", ctx.wow.time - EPOCH, ctx.wow.player.name, text)
    end
    local function djClient()
        for _, ctx in ipairs(live) do
            if ctx:Module("Booth"):IsOnAir() then
                return ctx
            end
        end
    end
    local function loadingScreen(ctx)
        ctx.wow:CutSounds()
        ctx.wow:Fire("PLAYER_ENTERING_WORLD", false, false)
        ctx.wow:Fire("LOADING_SCREEN_DISABLED")
    end
    local function relog(index)
        local old = live[index]
        act(old, "relog")
        old.wow:Fire("PLAYER_LOGOUT")
        old.offline = true
        if old.wow.cvars.Sound_EnableMusic ~= "1" then
            problem(0, old.wow.player.name .. " logged out with the game's music off")
        end
        net:Advance(math.random(1, 4) * 0.5)
        local fresh = H.Boot({
            player = old.wow.player,
            guild = net.guild,
            listPlayer = false,
            settle = false,
            surnames = old.wow.surnames,
            time = live[index == 1 and 2 or 1].wow.time,
            uptime = 50 + math.random(500),
            saved = old:DB(),
        })
        net:Connect(fresh, old.wow.player.name)
        fresh:Slash(math.random(2) == 1 and "" or "status copy")
        live[index] = fresh
    end
    local function changeRank()
        -- An officer is demoted or a member promoted (never the guild master).
        local target = live[math.random(2, #live)]
        local newRank = target.wow.player.rankIndex == 1 and 3 or 1
        act(target, "rank -> " .. newRank)
        target.wow.player.rankIndex = newRank
        for _, member in ipairs(net.guild.members) do
            if member.fullName == target.wow:SenderName() then
                member.rankIndex = newRank
            end
        end
        for _, ctx in ipairs(live) do
            ctx.wow:Fire("GUILD_ROSTER_UPDATE", false)
        end
    end

    for round = 1, 6 do
        for _ = 1, math.random(8, 30) do
            local index = math.random(#live)
            local ctx = live[index]
            local dj = djClient()
            local roll = math.random(100)
            if roll > 14 and roll <= 50 and dj and math.random(3) > 1 then
                ctx = dj -- DJ actions mostly come from the DJ
            end
            if roll <= 14 then
                act(ctx, "dj")
                ctx:Slash("dj")
                if #ctx.wow.popups > 0 then
                    if math.random(2) == 1 then
                        act(ctx, "confirm takeover")
                        ctx.wow:AcceptPopup()
                    else
                        table.remove(ctx.wow.popups)
                    end
                end
            elseif roll <= 30 then
                local song = math.random(3)
                local choice = math.random(4)
                if choice == 1 then
                    -- Begin the song partway.
                    local at = string.format("%d:%02d", math.random(0, 1), math.random(0, 59))
                    act(ctx, "play " .. song .. " " .. at)
                    ctx:Slash("play " .. song .. " " .. at)
                elseif choice == 2 then
                    -- Jump about in whatever is on.
                    local at = math.random(0, 110)
                    act(ctx, "seek " .. at)
                    ctx:Slash("seek " .. at)
                else
                    act(ctx, "play " .. song)
                    ctx:Slash("play " .. song)
                end
            elseif roll <= 40 then
                local song = math.random(3)
                act(ctx, "queue " .. song)
                ctx:Slash("queue " .. song)
            elseif roll <= 46 then
                act(ctx, "skip")
                ctx:Slash("skip")
            elseif roll <= 50 then
                act(ctx, "stop")
                ctx:Slash("stop")
            elseif roll <= 56 then
                act(ctx, "tune")
                ctx:Slash("tune")
            elseif roll <= 61 then
                local on = math.random(2) == 1 and "on" or "off"
                act(ctx, "open " .. on)
                ctx:Slash("open " .. on)
            elseif roll <= 66 or roll > 97 then
                -- One of the DJ's choices, usually made by the DJ.
                local who = dj and math.random(4) > 1 and dj or ctx
                local choice = math.random(4)
                if choice == 1 then
                    local mode = ({ "order", "shuffle", "off" })[math.random(3)]
                    act(who, "autoplay " .. mode)
                    who.ns.Settings:Set("autoplay", mode)
                elseif choice == 2 then
                    -- 0 is every song; 42 is a playlist that does not exist.
                    local playlist = ({ 0, 1, 3, 42 })[math.random(4)]
                    act(who, "playlist " .. playlist)
                    who.ns.Settings:Set("playlist", playlist)
                elseif choice == 3 then
                    local gap = ({ 0, 0, 1, 4, 10 })[math.random(5)]
                    act(who, "gap " .. gap)
                    who:Slash("gap " .. gap)
                else
                    local lead = ({ 0, 0, 1, 3, 5 })[math.random(5)]
                    act(who, "lead " .. lead)
                    who:Slash("lead " .. lead)
                end
            elseif roll <= 72 then
                ctx.wow.chatLockdown = not ctx.wow.chatLockdown
                act(ctx, "lockdown " .. tostring(ctx.wow.chatLockdown))
                ctx.wow:Fire("ADDON_RESTRICTION_STATE_CHANGED", 5, ctx.wow.chatLockdown and 1 or 0)
            elseif roll <= 78 then
                act(ctx, "loading screen")
                loadingScreen(ctx)
            elseif roll <= 82 then
                local policy = ({ "jump", "restart", "wait" })[math.random(3)]
                act(ctx, "joinPolicy " .. policy)
                ctx.ns.Settings:Set("joinPolicy", policy)
            elseif roll <= 85 then
                if math.random(2) == 1 then
                    ctx.ns.Settings:Set("muteGameMusic", math.random(2) == 1)
                else
                    local shown = math.random(3) > 1
                    act(ctx, "showListening " .. tostring(shown))
                    ctx.ns.Settings:Set("showListening", shown)
                end
            elseif roll <= 88 then
                act(ctx, "queue clear")
                ctx:Slash("queue clear")
            elseif roll <= 91 then
                act(ctx, "freeze")
                ctx.offline = true
                net:Advance(math.random(2, 24))
                ctx.offline = false
                loadingScreen(ctx)
            elseif roll <= 94 then
                relog(index)
            elseif roll <= 97 then
                changeRank()
            end
            local waits = { 0.25, 0.5, 1, 2, 3, 5, 10, 40, 80, 130 }
            net:Advance(waits[math.random(#waits)])
        end

        -- Restrictions end, then a long quiet stretch.
        for _, ctx in ipairs(live) do
            if ctx.wow.chatLockdown then
                ctx.wow.chatLockdown = false
                ctx.wow:Fire("ADDON_RESTRICTION_STATE_CHANGED", 5, 0)
            end
            ctx.wow.popups = {}
        end
        local quietStart = live[1].wow.time
        net:Advance(260)

        -- Whoever is tuned in plays the song whose turn it is, in step.
        for _, ctx in ipairs(live) do
            local session = ctx:Module("Station"):GetSession()
            if session and ctx.ns.Settings:Get("tunedIn") then
                local now = ctx:Module("Clock"):Now()
                for _, slot in ipairs(session.slots) do
                    local settled = slot.beginAt > quietStart + 5
                    if settled and now > slot.beginAt + 2 and now < slot.startAt + slot.duration - 2 then
                        local current = ctx:Module("Player"):GetCurrent()
                        if not current or current.key ~= slot.key then
                            problem(
                                round,
                                ctx.wow.player.name .. " is not playing the song on air (" .. slot.key .. ")"
                            )
                        else
                            local behind = (now - slot.startAt) - (ctx.wow.uptime - current.startedAt)
                            if behind > 1.3 or behind < -0.3 then
                                problem(round, ctx.wow.player.name .. " is out of step by " .. behind .. " s")
                            end
                        end
                    end
                end
            end
        end

        -- Everybody agrees who is on air.
        local onAir, views, agree = {}, {}, true
        for _, ctx in ipairs(live) do
            if ctx:Module("Booth"):IsOnAir() then
                onAir[#onAir + 1] = ctx.wow.player.name
            end
            views[#views + 1] = describe(ctx)
            if ctx:Module("Booth").checking then
                problem(round, ctx.wow.player.name .. " is stuck checking the air")
            end
        end
        for index = 2, #views do
            agree = agree and views[index] == views[1]
        end
        if not agree or #onAir > 1 then
            problem(
                round,
                "disagreement: on air [" .. table.concat(onAir, ",") .. "], views " .. table.concat(views, " | ")
            )
        end
        if agree and #onAir == 0 and views[1] ~= "nobody" then
            problem(round, "everyone follows " .. views[1] .. " but nobody is on air")
        end

        -- Everybody agrees who is listening: the players who are tuned in to
        -- the set and have not chosen to stay off the list, and nobody else.
        local host = djClient()
        if agree and #onAir == 1 and host then
            local id = host:Module("Station"):GetSession().id
            local expected = {}
            for _, ctx in ipairs(live) do
                local session = ctx:Module("Station"):GetSession()
                local settings = ctx.ns.Settings
                local listens = ctx ~= host and session and session.id == id
                if listens and settings:Get("tunedIn") and settings:Get("showListening") then
                    expected[#expected + 1] = ctx:Module("Roster"):GetPlayerKey()
                end
            end
            table.sort(expected)
            local want = table.concat(expected, ", ")
            for _, ctx in ipairs(live) do
                local keys = {}
                for index, entry in ipairs(ctx:Module("Audience"):GetView().listeners) do
                    keys[index] = entry.key
                end
                table.sort(keys)
                local got = table.concat(keys, ", ")
                if got ~= want then
                    problem(round, ctx.wow.player.name .. " lists [" .. got .. "] as listening; it is [" .. want .. "]")
                end
            end
        end
        for _, ctx in ipairs(live) do
            local name = ctx.wow.player.name
            local current = ctx:Module("Player"):GetCurrent()
            if current and not ctx:Module("Station"):GetSession() then
                problem(round, name .. " plays with no station on air")
            end
            if current and not ctx.ns.Settings:Get("tunedIn") then
                problem(round, name .. " plays while tuned out")
            end
        end

        -- Everybody goes off air: silence, and the game's music is back.
        for _, ctx in ipairs(live) do
            if ctx:Module("Booth"):IsOnAir() then
                ctx:Slash("dj")
            end
        end
        net:Advance(260)
        for _, ctx in ipairs(live) do
            local name = ctx.wow.player.name
            if ctx:Module("Station"):GetSession() then
                problem(round, name .. " still follows " .. describe(ctx))
            end
            if ctx:Module("Player"):GetCurrent() then
                problem(round, name .. " is still playing")
            end
            if ctx.wow.cvars.Sound_EnableMusic ~= "1" then
                problem(round, name .. ": the game's music was left off")
            end
            if ctx.wow.cvars.Sound_EnableSoundWhenGameIsInBG ~= "0" then
                problem(round, name .. ": sound in the background was left on")
            end
            if ctx:DB().restoreMusic or ctx:DB().restoreBackground then
                problem(round, name .. ": a restore reminder was left set")
            end
            for _, text in ipairs(ctx:Errors()) do
                problem(round, name .. " logged an error: " .. text)
            end
            ctx.ns.Logger:ClearErrors()
        end
        if #problems > 0 then
            break
        end
    end
    return problems, log
end

T.describe("Randomised guild runs", function()
    for seed = 1, SEEDS do
        T.it("seed " .. seed .. " keeps every promise", function()
            local problems, log = run(seed)
            if #problems > 0 then
                local tail = {}
                for index = math.max(1, #log - 25), #log do
                    tail[#tail + 1] = "  " .. log[index]
                end
                error(
                    #problems
                        .. " problem(s); first: "
                        .. problems[1]
                        .. "\nlast actions:\n"
                        .. table.concat(tail, "\n"),
                    0
                )
            end
        end)
    end
end)
