-- Mocked World of Warcraft client for the offline test suite.
--
-- Mock.new() returns a self-contained fake client: a global environment for
-- the addon's files, a controllable clock with C_Timer support, a guild with
-- ranks, addon messaging, sound playback, client settings and the strict
-- widget factory from frames.lua. Each test boots its own instance, so tests
-- never share state.
--
-- The environment only exposes what WoW's sandboxed Lua exposes (no os, io,
-- require or debug), so accidental use of stock-Lua-only globals fails here
-- rather than in game.

local Frames = require("mocks.frames")
local manifest = require("fixtures.forever_api")

local Mock = {}

local realType = type

local function isSecret(value)
    return realType(value) == "table" and rawget(value, "__secret") == true
end

local secretMeta = {
    __index = function()
        error("attempt to index a secret value", 2)
    end,
    __newindex = function()
        error("attempt to write to a secret value", 2)
    end,
    __concat = function()
        error("attempt to concatenate a secret value", 2)
    end,
    __call = function()
        error("attempt to call a secret value", 2)
    end,
    __add = function()
        error("attempt to perform arithmetic on a secret value", 2)
    end,
    __lt = function()
        error("attempt to compare a secret value", 2)
    end,
    __le = function()
        error("attempt to compare a secret value", 2)
    end,
    __tostring = function()
        error("attempt to convert a secret value to a string", 2)
    end,
}
secretMeta.__sub, secretMeta.__mul, secretMeta.__div = secretMeta.__add, secretMeta.__add, secretMeta.__add

--- A stand-in for a secret value. Like the real thing it reports the type of
--- the value it hides, and operating on it raises.
function Mock.Secret(kind)
    return setmetatable({ __secret = true, __kind = kind or "string" }, secretMeta)
end

Mock.IsSecret = isSecret

local DEFAULT_TIME = 1796000000 -- an arbitrary fixed "now" (late 2026)

function Mock.new(options)
    options = options or {}
    local wow = {
        time = options.time or DEFAULT_TIME, -- realm time; may carry a fraction
        uptime = options.uptime or 1000,
        timers = {},
        sent = {}, -- addon messages the client sent
        said = {}, -- lines the client said in a chat channel
        chat = {}, -- lines printed to the chat frame
        played = {}, -- every PlaySoundFile call: { path, channel, handle, at, stopped, fade }
        kits = {}, -- interface sounds played by kit id
        popups = {},
        prefixes = {},
        rosterRequests = 0,
        chatLockdown = false,
        restrictions = {},
        sendResult = nil,
        randomValue = 0.5,
        secretsEnabled = options.secretsEnabled ~= false,
        -- Regional unique names: every character is "First Surname" and the
        -- unit name functions return the surname where a realm would be.
        surnames = options.surnames ~= false,
        realmName = options.realmName or "Forever",
        -- How the client answers "is this sound still playing?":
        -- "works", "never" (always false) or "missing" (no such function).
        isPlayingMode = options.isPlayingMode or "works",
        playResult = true, -- false makes PlaySoundFile refuse
        soundFilesAvailable = options.soundFilesAvailable ~= false,
        nextHandle = 100,
        cvars = {
            Sound_EnableAllSound = "1",
            Sound_EnableMusic = "1",
            Sound_EnableDialog = "1",
            Sound_EnableSFX = "1",
            Sound_EnableAmbience = "1",
            Sound_MasterVolume = "1",
            Sound_MusicVolume = "0.4",
            Sound_DialogVolume = "1",
            Sound_SFXVolume = "1",
            Sound_AmbienceVolume = "0.6",
            Sound_EnableSoundWhenGameIsInBG = "0",
        },
        cvarWrites = {},
        onSend = nil, -- function(message): set by the test network
    }

    -- name = first name, realm = surname (surname clients) or realm.
    wow.player = options.player or { name = "Tester", realm = "Mctest", rankIndex = 2 }
    if wow.player.rankIndex == nil then
        wow.player.rankIndex = 2
    end

    if options.guild ~= false then
        -- A guild may be shared between several mocked clients.
        wow.guild = options.guild
            or {
                name = "Listening Party",
                members = {},
                -- rankIndex (0 = guild master) -> has officer rights
                officerRanks = { [1] = true },
                flags = "full", -- "full", "chat" (no officer flag), "none" (client gives no flags)
            }
    end

    local env = {}
    wow.env = env
    local factory = Frames.new(manifest, env)
    wow.frames = factory
    wow.allFrames = {}

    ---------------------------------------------------------------------------
    -- Lua environment (what WoW's sandbox provides)
    ---------------------------------------------------------------------------
    env._G = env
    for _, name in ipairs({
        "assert",
        "error",
        "getmetatable",
        "ipairs",
        "next",
        "pairs",
        "pcall",
        "rawequal",
        "rawget",
        "rawset",
        "select",
        "setmetatable",
        "tonumber",
        "tostring",
        "unpack",
        "xpcall",
        "string",
        "table",
    }) do
        env[name] = _G[name]
    end
    env.type = function(value)
        if isSecret(value) then
            return rawget(value, "__kind")
        end
        return realType(value)
    end
    env.math = setmetatable({
        random = function(low, high)
            local value = wow.randomValue
            if low and high then
                return low + math.floor(value * (high - low + 1))
            elseif low then
                return 1 + math.floor(value * low)
            end
            return value
        end,
    }, { __index = math })
    env.time = function()
        return math.floor(wow.time)
    end
    env.print = function(...)
        local parts = {}
        for i = 1, select("#", ...) do
            parts[i] = tostring((select(i, ...)))
        end
        wow.chat[#wow.chat + 1] = table.concat(parts, " ")
    end

    ---------------------------------------------------------------------------
    -- Secret values
    ---------------------------------------------------------------------------
    if wow.secretsEnabled then
        env.issecretvalue = function(value)
            return isSecret(value)
        end
        env.canaccessvalue = function(value)
            return not isSecret(value)
        end
    end

    ---------------------------------------------------------------------------
    -- Client, time, timers
    ---------------------------------------------------------------------------
    env.WOW_PROJECT_CAMELOT = 18
    env.WOW_PROJECT_ID = options.projectID or 18
    env.GetBuildInfo = function()
        return "1.60.1", "71139", "Nov 25 2026", 16001
    end
    -- The real client reports whole seconds.
    env.GetServerTime = function()
        return math.floor(wow.time)
    end
    env.GetTime = function()
        return wow.uptime
    end
    -- Addon states, as the game keeps them: on disk (the character's
    -- AddOns.txt), the game's own copy of that file as it last read or wrote
    -- it, and changes made since and not saved yet. An addon with no entry is
    -- switched on. Saving writes the game's copy of EVERY installed addon,
    -- so a change another program made to the file since the game last read
    -- it is lost: the real client behaves so, and the bridge must cope.
    -- `options.helpers` installs the helper addons of the bridge to the
    -- companion app (docs/BRIDGE.md); tests/mocks/app.lua plays the app's
    -- part on the "disk".
    wow.addons = {
        exists = {},
        disk = {}, -- name -> false when switched off
        view = nil, -- the game's copy of `disk`; nil until it first reads it
        memory = {}, -- name -> true/false: changed and not saved
        loaded = {},
        saves = 0,
        rereads = 0,
        listOpen = false, -- the game's own addon list window is showing
        inbox = nil, -- { serial, data }: what Inbox.lua holds
        onSaved = nil, -- function(): the game wrote the file
    }
    wow.guid = options.guid or "Player-91-0A1B2C3D"
    if options.helpers then
        for index = 1, 448 do
            wow.addons.exists[string.format("GuildListeningParty_Link%03d", index)] = true
        end
        if options.helpers ~= "noslots" then
            for index = 1, 128 do
                wow.addons.exists[string.format("GuildListeningParty_Slot%03d", index)] = true
            end
        end
    end
    local function switchedOn(name)
        local addons = wow.addons
        local value = addons.memory[name]
        if value == nil then
            value = (addons.view or addons.disk)[name]
        end
        return value ~= false
    end
    local function copy(map)
        local out = {}
        for key, value in pairs(map) do
            out[key] = value
        end
        return out
    end
    env.UnitGUID = function(token)
        if token == "player" and not wow.guidUnknown then
            return wow.guid
        end
        return nil
    end
    env.AddonList = {
        IsShown = function()
            return wow.addons.listOpen
        end,
    }
    env.C_AddOns = {
        GetAddOnMetadata = function(_, field)
            if field == "Version" then
                return options.addonVersion or "0.1.0"
            end
            return nil
        end,
        DoesAddOnExist = function(name)
            return wow.addons.exists[name] == true
        end,
        GetAddOnEnableState = function(name, guid)
            assert(guid == nil or guid == wow.guid, "addon state asked for another character")
            if not wow.addons.exists[name] then
                return 0
            end
            return switchedOn(name) and 2 or 0
        end,
        EnableAddOn = function(name, guid)
            assert(guid == wow.guid, "EnableAddOn must name the character")
            assert(wow.addons.exists[name], "EnableAddOn of an addon that is not installed: " .. tostring(name))
            wow.addons.memory[name] = true
        end,
        DisableAddOn = function(name, guid)
            assert(guid == wow.guid, "DisableAddOn must name the character")
            assert(wow.addons.exists[name], "DisableAddOn of an addon that is not installed: " .. tostring(name))
            wow.addons.memory[name] = false
        end,
        SaveAddOns = function()
            local addons = wow.addons
            -- The file is written whole from the game's copy; tests keep a
            -- reference to `disk`, so it is changed in place.
            for name in pairs(addons.exists) do
                addons.disk[name] = switchedOn(name)
            end
            addons.view = copy(addons.disk)
            addons.memory = {}
            addons.saves = addons.saves + 1
            if addons.onSaved then
                addons.onSaved()
            end
        end,
        ResetAddOns = function()
            wow.addons.memory = {}
            wow.addons.view = copy(wow.addons.disk)
            wow.addons.rereads = wow.addons.rereads + 1
        end,
        LoadAddOn = function(name)
            local addons = wow.addons
            if not addons.exists[name] then
                return false, "MISSING"
            end
            if not switchedOn(name) then
                return false, "DISABLED"
            end
            if addons.loaded[name] then
                return true -- an addon runs once per interface session
            end
            addons.loaded[name] = true
            local receive = env.GuildListeningParty_Inbox
            if name:find("^GuildListeningParty_Slot") and addons.inbox and receive then
                receive(addons.inbox.serial, addons.inbox.data)
            end
            return true
        end,
    }

    local function schedule(delay, callback, interval)
        local timer = { at = wow.uptime + delay, callback = callback, interval = interval, cancelled = false }
        wow.timerCount = (wow.timerCount or 0) + 1
        timer.order = wow.timerCount
        wow.timers[#wow.timers + 1] = timer
        return timer
    end
    env.C_Timer = {
        After = function(delay, callback)
            assert(realType(delay) == "number" and realType(callback) == "function", "C_Timer.After(seconds, fn)")
            assert(delay >= 0, "C_Timer.After with a negative delay")
            schedule(delay, callback)
        end,
        NewTicker = function(interval, callback)
            assert(realType(interval) == "number" and interval > 0, "C_Timer.NewTicker interval")
            local timer = schedule(interval, callback, interval)
            return {
                Cancel = function()
                    timer.cancelled = true
                end,
                IsCancelled = function()
                    return timer.cancelled
                end,
            }
        end,
    }

    -- Clocks are kept to the microsecond: adding up steps such as 0.1 s in
    -- floating point would otherwise leave the realm clock a hair short of
    -- a whole second (139.9999998), which the real client never reports.
    local function snap(value)
        return math.floor(value * 1000000 + 0.5) / 1000000
    end

    --- Advances both clocks, firing due timers in chronological order.
    function wow:Advance(seconds)
        local target = self.uptime + seconds
        local guard = 0
        while true do
            local nextTimer
            for _, timer in ipairs(self.timers) do
                if not timer.cancelled and timer.at <= target then
                    if
                        not nextTimer
                        or timer.at < nextTimer.at
                        or (timer.at == nextTimer.at and timer.order < nextTimer.order)
                    then
                        nextTimer = timer
                    end
                end
            end
            if not nextTimer then
                break
            end
            guard = guard + 1
            assert(guard < 100000, "timer storm in mock clock")
            local delta = nextTimer.at - self.uptime
            if delta > 0 then
                self.uptime = snap(self.uptime + delta)
                self.time = snap(self.time + delta)
            end
            if nextTimer.interval then
                nextTimer.at = nextTimer.at + nextTimer.interval
            else
                nextTimer.cancelled = true
            end
            nextTimer.callback()
        end
        local remaining = target - self.uptime
        self.uptime = snap(target)
        self.time = snap(self.time + remaining)
        -- Drop finished timers so long tests stay fast.
        local alive = {}
        for _, timer in ipairs(self.timers) do
            if not timer.cancelled then
                alive[#alive + 1] = timer
            end
        end
        self.timers = alive
    end

    --- Runs every OnUpdate script once, as one rendered frame would.
    function wow:Frame(elapsed)
        for _, frame in ipairs(self.allFrames) do
            local script = frame:GetScript("OnUpdate")
            if script and frame:IsVisible() then
                script(frame, elapsed or 0)
            end
        end
    end

    --- Advances the clocks in rendered frames of `step` seconds.
    function wow:RunFrames(seconds, step)
        step = step or 0.02
        local steps = math.floor(seconds / step + 0.5)
        for _ = 1, steps do
            self:Advance(step)
            self:Frame(step)
        end
    end

    ---------------------------------------------------------------------------
    -- Player
    ---------------------------------------------------------------------------
    local function playerNames()
        return wow.player.name, wow.player.realm
    end
    env.UnitFullName = function(token)
        if token ~= "player" or wow.playerNameSecret then
            return wow.playerNameSecret and Mock.Secret("string") or nil
        end
        return playerNames()
    end
    env.UnitName = env.UnitFullName
    env.RegionalUniqueNamesEnabled = function()
        return wow.surnames
    end
    env.GetNormalizedRealmName = function()
        if wow.surnames then
            return wow.realmName
        end
        return wow.player.realm and (wow.player.realm:gsub("[%s%-]", "")) or nil
    end
    env.GetRealmName = function()
        if wow.surnames then
            return wow.realmName
        end
        return wow.player.realm
    end

    ---------------------------------------------------------------------------
    -- Party and raid
    ---------------------------------------------------------------------------
    -- A group may be shared between several mocked clients:
    --   { members = { <player table>, ... }, leader = <player table>, raid = false }
    wow.group = options.group

    local function samePlayer(a, b)
        return a ~= nil and b ~= nil and a.name == b.name and a.realm == b.realm
    end

    --- The player a unit token stands for, or nil. "raid<n>" lists everybody
    --- in a raid, the local player included; "party<n>" lists the others.
    local function unitPlayer(token)
        if token == "player" then
            return wow.player
        end
        local group = wow.group
        if not group or realType(token) ~= "string" then
            return nil
        end
        local kind, index = token:match("^(%a+)(%d+)$")
        index = tonumber(index)
        if kind == "raid" then
            return group.raid and group.members[index] or nil
        elseif kind == "party" and index <= 4 then
            local seen = 0
            for _, member in ipairs(group.members) do
                if not samePlayer(member, wow.player) then
                    seen = seen + 1
                    if seen == index then
                        return member
                    end
                end
            end
        end
        return nil
    end

    if options.groupApi ~= false then
        env.IsInGroup = function()
            return wow.group ~= nil
        end
        env.IsInRaid = function()
            return wow.group ~= nil and wow.group.raid == true
        end
    end
    env.UnitExists = function(token)
        return unitPlayer(token) ~= nil
    end
    env.UnitIsGroupLeader = function(token)
        local player = unitPlayer(token)
        return wow.group ~= nil and player ~= nil and samePlayer(wow.group.leader, player)
    end
    local ownName = env.UnitFullName
    env.UnitFullName = function(token)
        if token == "player" then
            return ownName(token)
        end
        local player = unitPlayer(token)
        if not player then
            return nil
        end
        if wow.groupNamesSecret then
            return Mock.Secret("string"), Mock.Secret("string")
        end
        if wow.surnames then
            return player.name, player.realm
        end
        -- A realm is only given for somebody from another realm.
        if player.realm == wow.player.realm then
            return player.name, nil
        end
        return player.name, (player.realm:gsub("[%s%-]", ""))
    end
    env.UnitName = env.UnitFullName

    --- The name the game puts in CHAT_MSG_ADDON for a character.
    function wow:SenderName(player)
        player = player or self.player
        if self.surnames then
            return player.name .. " " .. player.realm
        end
        return player.name .. "-" .. (player.realm:gsub("[%s%-]", ""))
    end

    ---------------------------------------------------------------------------
    -- Restrictions
    ---------------------------------------------------------------------------
    env.Enum = {}
    for name, fields in pairs(manifest.enums) do
        env.Enum[name] = fields
    end
    env.C_RestrictedActions = {
        IsAddOnRestrictionActive = function(kind)
            for name, value in pairs(env.Enum.AddOnRestrictionType) do
                if value == kind then
                    if name == "Chat" then
                        return wow.chatLockdown
                    end
                    return wow.restrictions[name] == true
                end
            end
            return false
        end,
    }

    ---------------------------------------------------------------------------
    -- Guild
    ---------------------------------------------------------------------------
    local function rankIsOfficer(rankIndex)
        return rankIndex == 0 or (wow.guild and wow.guild.officerRanks[rankIndex] == true)
    end

    env.IsInGuild = function()
        return wow.guild ~= nil
    end
    env.GetGuildInfo = function(token)
        if token == "player" and wow.guild and not wow.guild.pending then
            return wow.guild.name, "Rank " .. wow.player.rankIndex, wow.player.rankIndex, nil
        end
        return nil
    end
    env.GetNumGuildMembers = function()
        if not wow.guild or wow.guild.rosterHidden then
            return 0
        end
        return #wow.guild.members
    end
    if options.rosterApi ~= false then
        env.GetGuildRosterInfo = function(index)
            local member = wow.guild and not wow.guild.rosterHidden and wow.guild.members[index]
            if not member then
                return nil
            end
            -- fullName, rank, rankIndex, level, class, zone, note, officerNote,
            -- online, status, classFileName, ...
            return member.fullName,
                "Rank " .. member.rankIndex,
                member.rankIndex,
                60,
                "Mage",
                "Elwynn Forest",
                "",
                "",
                member.online ~= false,
                0,
                "MAGE"
        end
    end
    env.IsGuildLeader = function()
        return wow.guild ~= nil and wow.player.rankIndex == 0
    end
    env.C_GuildInfo = {
        GuildRoster = function()
            wow.rosterRequests = wow.rosterRequests + 1
        end,
        IsGuildOfficer = function()
            return wow.guild ~= nil and wow.player.rankIndex ~= 0 and rankIsOfficer(wow.player.rankIndex)
        end,
        GuildControlGetRankFlags = function(rankOrder)
            assert(realType(rankOrder) == "number" and rankOrder >= 1, "rank order counts from 1")
            if not wow.guild or wow.guild.flags == "none" then
                return nil
            end
            local officer = rankIsOfficer(rankOrder - 1)
            local flags = {}
            for index = 1, 21 do
                flags[index] = false
            end
            flags[1], flags[2] = true, true -- guild chat listen and speak
            flags[3], flags[4] = officer, officer -- officer chat listen and speak
            if wow.guild.flags == "full" then
                flags[22] = officer
            end
            return flags
        end,
    }

    --- Adds a guild member (to every client sharing the guild table).
    function wow:AddGuildMember(player, rankIndex, extra)
        assert(self.guild, "mock player is not in a guild")
        local fullName
        if type(player) == "string" then
            fullName = player
        elseif self.guild.rosterNameStyle == "dash" then
            fullName = player.name .. "-" .. player.realm
        elseif self.guild.rosterNameStyle == "first" then
            fullName = player.name
        else
            fullName = self:SenderName(player)
        end
        local member = { fullName = fullName, rankIndex = rankIndex or 2, online = true }
        for key, value in pairs(extra or {}) do
            member[key] = value
        end
        self.guild.members[#self.guild.members + 1] = member
        return member
    end

    if wow.guild and options.listPlayer ~= false then
        local listed = false
        local own = wow:SenderName()
        for _, member in ipairs(wow.guild.members) do
            if member.fullName == own then
                listed = true
            end
        end
        if not listed then
            wow:AddGuildMember(wow.player, wow.player.rankIndex)
        end
    end

    ---------------------------------------------------------------------------
    -- Addon messages
    ---------------------------------------------------------------------------
    local success = env.Enum.SendAddonMessageResult.Success
    local lockdown = env.Enum.SendAddonMessageResult.AddOnMessageLockdown
    env.C_ChatInfo = {
        RegisterAddonMessagePrefix = function(prefix)
            assert(realType(prefix) == "string" and #prefix > 0 and #prefix <= 16, "invalid addon prefix")
            if wow.prefixes[prefix] then
                return env.Enum.RegisterAddonMessagePrefixResult.DuplicatePrefix
            end
            wow.prefixes[prefix] = true
            return env.Enum.RegisterAddonMessagePrefixResult.Success
        end,
        IsAddonMessagePrefixRegistered = function(prefix)
            return wow.prefixes[prefix] == true
        end,
        SendAddonMessage = function(prefix, text, channel, target)
            assert(realType(prefix) == "string" and realType(text) == "string", "SendAddonMessage(prefix, text, ...)")
            assert(not isSecret(text), "secret passed to SendAddonMessage")
            assert(wow.prefixes[prefix], "addon prefix was never registered")
            if #text > 255 then
                return env.Enum.SendAddonMessageResult.InvalidMessage
            end
            if wow.chatLockdown then
                return lockdown
            end
            if wow.sendResult ~= nil then
                return wow.sendResult
            end
            if channel == "GUILD" and not wow.guild then
                return env.Enum.SendAddonMessageResult.NotInGuild
            end
            if (channel == "PARTY" or channel == "RAID") and not wow.group then
                return env.Enum.SendAddonMessageResult.NotInGroup
            end
            local message = { prefix = prefix, text = text, channel = channel, target = target, at = wow.uptime }
            wow.sent[#wow.sent + 1] = message
            if wow.onSend then
                wow.onSend(message)
            end
            return success
        end,
        InChatMessagingLockdown = function()
            return wow.chatLockdown
        end,
        SendChatMessage = function(text, chatType, languageID, target)
            assert(realType(text) == "string" and realType(chatType) == "string", "SendChatMessage(text, chatType)")
            assert(not isSecret(text), "secret passed to SendChatMessage")
            assert(#text > 0 and #text <= 255, "a chat line is 1 to 255 bytes")
            assert(not text:find("[%c|]"), "a chat line with a control character or an escape")
            assert(not wow.chatLockdown, "chat is blocked for addons here")
            assert(languageID == nil and target == nil, "the addon speaks to a chat, not to a player")
            if chatType == "GUILD" and not wow.guild then
                return
            end
            if (chatType == "PARTY" or chatType == "RAID") and not wow.group then
                return
            end
            wow.said[#wow.said + 1] = { text = text, chat = chatType, at = wow.uptime }
        end,
    }
    env.DEFAULT_CHAT_FRAME = {
        AddMessage = function(_, text)
            assert(not isSecret(text), "secret printed to chat")
            wow.chat[#wow.chat + 1] = text
        end,
    }
    env.SlashCmdList = {}

    ---------------------------------------------------------------------------
    -- Sound and client settings
    ---------------------------------------------------------------------------
    if wow.soundFilesAvailable then
        env.PlaySoundFile = function(path, channel)
            assert(realType(path) == "string" or realType(path) == "number", "PlaySoundFile(path, channel)")
            assert(realType(channel) == "string", "PlaySoundFile needs a channel name")
            if wow.playResult == false then
                wow.played[#wow.played + 1] = { path = path, channel = channel, at = wow.uptime, refused = true }
                return false
            end
            wow.nextHandle = wow.nextHandle + 1
            local record = { path = path, channel = channel, handle = wow.nextHandle, at = wow.uptime, time = wow.time }
            wow.played[#wow.played + 1] = record
            return true, record.handle
        end
    end
    env.StopSound = function(handle, fade)
        assert(realType(handle) == "number", "StopSound(handle, fade)")
        for _, record in ipairs(wow.played) do
            if record.handle == handle and not record.stopped then
                record.stopped = wow.uptime
                record.fade = fade
            end
        end
    end
    env.C_Sound = {}
    if wow.isPlayingMode ~= "missing" then
        env.C_Sound.IsPlaying = function(handle)
            if wow.isPlayingMode == "never" then
                return false
            end
            for _, record in ipairs(wow.played) do
                if record.handle == handle then
                    return not record.stopped and not record.cut
                end
            end
            return false
        end
    end
    env.C_CVar = {
        GetCVar = function(name)
            return wow.cvars[name]
        end,
        SetCVar = function(name, value)
            assert(realType(name) == "string", "SetCVar(name, value)")
            wow.cvarWrites[#wow.cvarWrites + 1] = { name = name, value = value }
            if wow.cvarsLocked then
                return false
            end
            wow.cvars[name] = tostring(value)
            return true
        end,
    }
    env.SOUNDKIT = {
        IG_MAINMENU_OPTION_CHECKBOX_ON = 856,
        IG_MAINMENU_OPTION_CHECKBOX_OFF = 857,
    }
    env.PlaySound = function(id)
        assert(realType(id) == "number", "PlaySound requires a sound kit id")
        wow.kits[#wow.kits + 1] = id
        return true
    end

    --- The sounds that are audible right now (started and not stopped).
    function wow:Sounding()
        local list = {}
        for _, record in ipairs(self.played) do
            if record.handle and not record.stopped and not record.cut then
                list[#list + 1] = record
            end
        end
        return list
    end

    --- Simulates the client cutting every sound off (a loading screen).
    function wow:CutSounds()
        for _, record in ipairs(self.played) do
            if record.handle and not record.stopped then
                record.cut = true
            end
        end
    end

    ---------------------------------------------------------------------------
    -- UI globals
    ---------------------------------------------------------------------------
    env.CreateFrame = function(...)
        local frame = factory.CreateFrame(...)
        wow.allFrames[#wow.allFrames + 1] = frame
        return frame
    end
    env.UIParent = factory.CreateFrame("Frame", "UIParent")
    env.UIParent:SetSize(1920, 1080)
    env.Minimap = factory.CreateFrame("Minimap", "Minimap", env.UIParent)
    env.Minimap:SetSize(140, 140)
    env.GameTooltip = factory.CreateFrame("GameTooltip", "GameTooltip", env.UIParent)
    env.GameTooltip:Hide()
    env.UISpecialFrames = {}
    env.StaticPopupDialogs = {}
    env.StaticPopup_Show = function(which, text1, text2, data)
        local dialog = env.StaticPopupDialogs[which]
        assert(dialog, "StaticPopup_Show: unknown dialog " .. tostring(which))
        local popup = { which = which, dialog = dialog, data = data, text1 = text1, text2 = text2 }
        wow.popups[#wow.popups + 1] = popup
        return popup
    end
    env.GetCursorPosition = function()
        return 960, 540
    end
    for _, font in ipairs({
        "GameFontNormal",
        "GameFontNormalLarge",
        "GameFontHighlight",
        "GameFontHighlightSmall",
        "GameFontDisableSmall",
    }) do
        env[font] = { __font = font }
    end

    ---------------------------------------------------------------------------
    -- Test conveniences
    ---------------------------------------------------------------------------
    function wow:Fire(event, ...)
        return factory.Fire(event, ...)
    end

    --- Confirms the most recent confirmation dialog.
    function wow:AcceptPopup()
        local popup = table.remove(self.popups)
        assert(popup, "no popup is open")
        if popup.dialog.OnAccept then
            popup.dialog.OnAccept(popup, popup.data)
        end
        return popup
    end

    return wow
end

Mock.manifest = manifest

return Mock
