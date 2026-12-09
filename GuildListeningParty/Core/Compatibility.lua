-- Guild Listening Party: WoW API compatibility layer.
--
-- Every call into the game client goes through this file. Nothing here
-- assumes an API exists: each wrapper looks the function up at call time,
-- protects the call, and treats secret (restricted) return values as
-- "unknown" instead of touching them.
--
-- docs/API_NOTES.md lists the source for every API referenced here, and
-- tests/test_api_usage.lua fails if a name below is not present in the World
-- of Warcraft: Forever (1.60.1) API manifest or the reviewed list in
-- tests/fixtures/verified_globals.lua.

local _, ns = ...

local Compat = {}
ns.Compat = Compat

-------------------------------------------------------------------------------
-- Protected lookups
-------------------------------------------------------------------------------

local function finish(ok, ...)
    if ok then
        return ...
    end
    return nil
end

local function hasGlobal(name)
    return type(_G[name]) == "function"
end

local function hasNamespace(namespace, name)
    local tbl = _G[namespace]
    return type(tbl) == "table" and type(tbl[name]) == "function"
end

local function callGlobal(name, ...)
    local fn = _G[name]
    if type(fn) ~= "function" then
        return nil
    end
    return finish(pcall(fn, ...))
end

local function callNamespace(namespace, name, ...)
    local tbl = _G[namespace]
    local fn = type(tbl) == "table" and tbl[name]
    if type(fn) ~= "function" then
        return nil
    end
    return finish(pcall(fn, ...))
end

-------------------------------------------------------------------------------
-- Secret values
--
-- Forever inherits Midnight's addon restrictions: in restricted contexts some
-- API returns and event payloads are "secret". Comparing, indexing with,
-- doing arithmetic on or branching on a secret raises an error, so a value
-- must be checked with issecretvalue() BEFORE any other operation. type() is
-- always safe.
-------------------------------------------------------------------------------

--- True when `value` is secret, or when that cannot be established.
function Compat.IsSecret(value)
    local probe = _G.issecretvalue
    if type(probe) ~= "function" then
        return false
    end
    local ok, result = pcall(probe, value)
    if not ok then
        return true
    end
    return result == true
end

--- Returns `value` if the addon may operate on it, otherwise nil.
function Compat.Read(value)
    if Compat.IsSecret(value) then
        return nil
    end
    local probe = _G.canaccessvalue
    if type(probe) == "function" then
        local ok, result = pcall(probe, value)
        if ok and result == false then
            return nil
        end
    end
    return value
end

function Compat.ReadString(value)
    value = Compat.Read(value)
    if type(value) == "string" then
        return value
    end
    return nil
end

function Compat.ReadNumber(value)
    value = Compat.Read(value)
    if type(value) == "number" then
        return value
    end
    return nil
end

--- Returns true/false for a readable boolean and nil for anything else
--- (including secret booleans, which must never be branched on).
function Compat.ReadBoolean(value)
    value = Compat.Read(value)
    if type(value) == "boolean" then
        return value
    end
    return nil
end

local Read, ReadString, ReadNumber, ReadBoolean = Compat.Read, Compat.ReadString, Compat.ReadNumber, Compat.ReadBoolean

local function flag(apiName, ...)
    return ReadBoolean(callGlobal(apiName, ...))
end

-------------------------------------------------------------------------------
-- Client
-------------------------------------------------------------------------------

function Compat.GetBuildInfo()
    local version, build, buildDate, interface = callGlobal("GetBuildInfo")
    return {
        version = ReadString(version),
        build = ReadString(build),
        date = ReadString(buildDate),
        interface = ReadNumber(interface),
    }
end

--- Forever identifies itself with the project constant WOW_PROJECT_CAMELOT,
--- which is only defined on that client.
function Compat.IsForeverClient()
    local projectID = ReadNumber(_G.WOW_PROJECT_ID)
    local foreverID = ReadNumber(_G.WOW_PROJECT_CAMELOT)
    return projectID ~= nil and projectID == foreverID
end

function Compat.GetAddOnVersion()
    local version = ReadString(callNamespace("C_AddOns", "GetAddOnMetadata", ns.ADDON_NAME, "Version"))
    if version and version ~= "" and not version:find("@", 1, true) then
        return version
    end
    return ns.VERSION
end

-------------------------------------------------------------------------------
-- Time and timers
-------------------------------------------------------------------------------

--- Realm (server) time in whole epoch seconds. Every guild member's client
--- reports the same value, which is what makes a shared start time possible.
function Compat.ServerTime()
    local now = ReadNumber(callGlobal("GetServerTime")) or ReadNumber(callGlobal("time")) or 0
    return math.floor(now)
end

--- Monotonic session clock in seconds (sub-second precision).
function Compat.Uptime()
    return ReadNumber(callGlobal("GetTime")) or 0
end

function Compat.After(delay, callback)
    if hasNamespace("C_Timer", "After") then
        _G.C_Timer.After(delay, callback)
        return true
    end
    return false
end

function Compat.NewTicker(interval, callback)
    if hasNamespace("C_Timer", "NewTicker") then
        return _G.C_Timer.NewTicker(interval, callback)
    end
    return nil
end

--- A random number in [0, 1).
function Compat.Random()
    local value = math.random()
    if type(value) ~= "number" then
        return 0
    end
    return value
end

-------------------------------------------------------------------------------
-- Player identity
-------------------------------------------------------------------------------

--- True on clients where characters have a first name and a surname that are
--- unique across the region ("regional unique names"), as World of Warcraft:
--- Forever does. There the second value the unit name functions return is
--- the surname, not a realm, and chat writes a character as "First Surname".
function Compat.UsesSurnames()
    return flag("RegionalUniqueNamesEnabled") == true
end

--- Identity of the local player. `suffix` is the realm, or the surname on
--- clients with surnames. It may be unknown early in the login sequence.
function Compat.GetPlayerIdentity()
    local name, suffix = callGlobal("UnitFullName", "player")
    name = ReadString(name)
    if not name or name == "" then
        name, suffix = callGlobal("UnitName", "player")
        name = ReadString(name)
    end
    suffix = ReadString(suffix)
    -- A realm name is only a valid stand-in where the suffix is a realm.
    if not Compat.UsesSurnames() then
        if not suffix or suffix == "" then
            suffix = ReadString(callGlobal("GetNormalizedRealmName"))
        end
        if not suffix or suffix == "" then
            suffix = ReadString(callGlobal("GetRealmName"))
        end
    end
    if suffix == "" then
        suffix = nil
    end
    return { name = name, suffix = suffix }
end

--- Layout of one name value ("w w"), or "secret" when it may not be read.
function Compat.DescribeName(value)
    if Compat.IsSecret(value) then
        return "secret"
    end
    return ns.Util.NameShape(Read(value))
end

-------------------------------------------------------------------------------
-- Restrictions
-------------------------------------------------------------------------------

--- `kind` is a key of Enum.AddOnRestrictionType ("Combat", "Encounter",
--- "ChallengeMode", "PvPMatch", "Map", "Chat"). Returns nil when unknown.
function Compat.IsRestrictionActive(kind)
    local enum = _G.Enum
    local types = type(enum) == "table" and enum.AddOnRestrictionType
    local value = type(types) == "table" and types[kind]
    if value == nil then
        return nil
    end
    return ReadBoolean(callNamespace("C_RestrictedActions", "IsAddOnRestrictionActive", value))
end

--- True while chat payloads are secret and addon messages are blocked
--- (encounters, challenge modes, PvP matches, and dungeon and raid maps).
function Compat.InChatLockdown()
    local locked = ReadBoolean(callNamespace("C_ChatInfo", "InChatMessagingLockdown"))
    if locked ~= nil then
        return locked
    end
    return Compat.IsRestrictionActive("Chat") == true
end

function Compat.GetRestrictionReport()
    local report = {}
    for _, kind in ipairs({ "Combat", "Encounter", "ChallengeMode", "PvPMatch", "Map", "Chat" }) do
        report[kind] = Compat.IsRestrictionActive(kind)
    end
    report.ChatLockdown = Compat.InChatLockdown()
    return report
end

-------------------------------------------------------------------------------
-- Guild
-------------------------------------------------------------------------------

function Compat.IsInGuild()
    return flag("IsInGuild") == true
end

--- Name of the local player's guild, or nil while the client has not
--- delivered guild data yet.
function Compat.GetGuildName()
    local name = ReadString((callGlobal("GetGuildInfo", "player")))
    if name == "" then
        return nil
    end
    return name
end

function Compat.HasGuildRoster()
    return hasGlobal("GetNumGuildMembers") and hasGlobal("GetGuildRosterInfo")
end

function Compat.RequestGuildRoster()
    if hasNamespace("C_GuildInfo", "GuildRoster") then
        callNamespace("C_GuildInfo", "GuildRoster")
        return true
    end
    return false
end

function Compat.GetNumGuildMembers()
    return ReadNumber((callGlobal("GetNumGuildMembers"))) or 0
end

--- One roster row: { fullName, rankIndex, online }. `rankIndex` counts from
--- 0, the guild master's rank; it is nil when the client does not say.
function Compat.GetGuildRosterEntry(index)
    -- fullName, rank, rankIndex, level, class, zone, note, officerNote, online, ...
    local fullName, _, rankIndex, _, _, _, _, _, online = callGlobal("GetGuildRosterInfo", index)
    fullName = ReadString(fullName)
    if not fullName or fullName == "" then
        return nil
    end
    rankIndex = ReadNumber(rankIndex)
    if rankIndex and (rankIndex < 0 or rankIndex ~= math.floor(rankIndex)) then
        rankIndex = nil
    end
    return {
        fullName = fullName,
        rankIndex = rankIndex,
        online = ReadBoolean(online) == true,
    }
end

-- Positions in the permission list of a guild rank, the order of the
-- checkboxes in Blizzard's guild control window (GUILDCONTROL_OPTION<n>):
-- 4 is "Officerchat Speak"; 22 is the "has officer privileges" box
-- (Blizzard_GuildControlUI.xml, OfficerCheckbox id).
local RANK_FLAG_OFFICER_CHAT = 4
local RANK_FLAG_OFFICER = 22

--- Whether the rank with `rankIndex` (0 = guild master) is an officer rank:
--- true or false, or nil when the client does not tell.
function Compat.IsOfficerRank(rankIndex)
    if type(rankIndex) ~= "number" then
        return nil
    end
    -- The client counts rank order from 1.
    local flags = Read(callNamespace("C_GuildInfo", "GuildControlGetRankFlags", rankIndex + 1))
    if type(flags) ~= "table" then
        return nil
    end
    local ok, speaks, officer = pcall(function()
        return flags[RANK_FLAG_OFFICER_CHAT], flags[RANK_FLAG_OFFICER]
    end)
    if not ok then
        return nil
    end
    speaks, officer = ReadBoolean(speaks), ReadBoolean(officer)
    if speaks == nil and officer == nil then
        return nil
    end
    return speaks == true or officer == true
end

--- The game's own answer for the local player: guild master, officer.
function Compat.IsGuildLeaderSelf()
    return flag("IsGuildLeader")
end

function Compat.IsGuildOfficerSelf()
    return ReadBoolean(callNamespace("C_GuildInfo", "IsGuildOfficer"))
end

-------------------------------------------------------------------------------
-- Party and raid
-------------------------------------------------------------------------------

--- The kind of group the local player is in: "raid", "party" or nil.
function Compat.GetGroupKind()
    if flag("IsInRaid") == true then
        return "raid"
    end
    if flag("IsInGroup") == true then
        return "party"
    end
    if not hasGlobal("IsInGroup") and flag("UnitExists", "party1") == true then
        return "party"
    end
    return nil
end

--- The players of the group as the unit functions list them: a list of
--- { name, suffix, leader }, which in a raid includes the local player.
--- The second value is false when the client held a name back (they are
--- secret in restricted places), so the list may be short.
function Compat.GetGroupMembers()
    local kind = Compat.GetGroupKind()
    local members, complete = {}, true
    if not kind then
        return members, complete
    end
    local prefix, most = "party", 4
    if kind == "raid" then
        prefix, most = "raid", 40
    end
    for index = 1, most do
        local unit = prefix .. index
        if flag("UnitExists", unit) == true then
            local name, suffix = callGlobal("UnitFullName", unit)
            name, suffix = ReadString(name), ReadString(suffix)
            if name and name ~= "" then
                if suffix == "" then
                    suffix = nil
                end
                members[#members + 1] = {
                    name = name,
                    suffix = suffix,
                    leader = flag("UnitIsGroupLeader", unit) == true,
                }
            else
                complete = false
            end
        end
    end
    return members, complete
end

--- Whether the local player leads the group they are in.
function Compat.IsGroupLeaderSelf()
    return flag("UnitIsGroupLeader", "player") == true
end

-------------------------------------------------------------------------------
-- Addon messaging
-------------------------------------------------------------------------------

-- The chats of the player's own the addon may speak in, for the invitation
-- (Modules/Invite.lua): never a public channel, never a whisper.
local OWN_CHATS = { GUILD = true, PARTY = true, RAID = true }

function Compat.CanChat()
    return hasNamespace("C_ChatInfo", "SendChatMessage")
end

--- Says `text` as the player in their guild's, party's or raid's chat
--- (`chat`: "GUILD", "PARTY" or "RAID"; anything else is refused). Returns
--- whether the game took the line.
function Compat.SendChat(text, chat)
    if not OWN_CHATS[chat] or type(text) ~= "string" or text == "" or not Compat.CanChat() then
        return false
    end
    return (pcall(_G.C_ChatInfo.SendChatMessage, text, chat))
end

function Compat.CanMessage()
    return hasNamespace("C_ChatInfo", "SendAddonMessage") and hasNamespace("C_ChatInfo", "RegisterAddonMessagePrefix")
end

function Compat.RegisterAddonPrefix(prefix)
    if not hasNamespace("C_ChatInfo", "RegisterAddonMessagePrefix") then
        return false
    end
    local result = Read(callNamespace("C_ChatInfo", "RegisterAddonMessagePrefix", prefix))
    -- Modern clients return Enum.RegisterAddonMessagePrefixResult (0 success,
    -- 1 already registered); older ones returned a boolean.
    if result == true or result == 0 or result == 1 then
        return true
    end
    return ReadBoolean(callNamespace("C_ChatInfo", "IsAddonMessagePrefixRegistered", prefix)) == true
end

--- Sends an addon message. Returns `true` on success, or `false` plus the
--- numeric Enum.SendAddonMessageResult code (nil when the call itself failed).
function Compat.SendAddonMessage(prefix, message, channel)
    if not hasNamespace("C_ChatInfo", "SendAddonMessage") then
        return false, nil
    end
    local ok, result = pcall(_G.C_ChatInfo.SendAddonMessage, prefix, message, channel)
    if not ok then
        return false, nil
    end
    result = Read(result)
    if result == true or result == 0 then
        return true
    end
    if type(result) == "number" then
        return false, result
    end
    -- Clients that return nothing treat the absence of an error as success.
    if result == nil then
        return true
    end
    return false, nil
end

--- Name of a numeric Enum.SendAddonMessageResult value, for diagnostics.
function Compat.GetSendResultName(code)
    local enum = _G.Enum
    local results = type(enum) == "table" and enum.SendAddonMessageResult
    if type(results) == "table" and code ~= nil then
        for name, value in pairs(results) do
            if value == code then
                return name
            end
        end
    end
    return code ~= nil and tostring(code) or "unknown"
end

function Compat.GetSendResultCode(name)
    local enum = _G.Enum
    local results = type(enum) == "table" and enum.SendAddonMessageResult
    return type(results) == "table" and results[name] or nil
end

-------------------------------------------------------------------------------
-- Sound
-------------------------------------------------------------------------------

function Compat.CanPlayFiles()
    return hasGlobal("PlaySoundFile")
end

--- Plays an audio file from the addon folder on a sound channel. Returns
--- whether the client said it will play, and the handle that stops it.
--- A sound can only be played from its beginning: the client has no way to
--- start partway through.
function Compat.PlayFile(path, channel)
    local play = _G.PlaySoundFile
    if type(play) ~= "function" then
        return false, nil
    end
    local ok, willPlay, handle = pcall(play, path, channel)
    if not ok then
        return false, nil
    end
    return ReadBoolean(willPlay) == true, ReadNumber(handle)
end

--- Stops a playing sound, fading it out over `fadeMs` milliseconds.
function Compat.StopSound(handle, fadeMs)
    local stop = _G.StopSound
    if type(stop) ~= "function" or type(handle) ~= "number" then
        return false
    end
    return (pcall(stop, handle, fadeMs or 0))
end

--- true/false when the client can say whether `handle` is still sounding,
--- nil when it cannot.
function Compat.SoundIsPlaying(handle)
    if type(handle) ~= "number" then
        return nil
    end
    return ReadBoolean(callNamespace("C_Sound", "IsPlaying", handle))
end

--- Plays a built-in interface sound by SOUNDKIT name.
function Compat.PlayKit(kitName)
    local kits = _G.SOUNDKIT
    local id = type(kits) == "table" and kits[kitName]
    if type(id) ~= "number" then
        return false
    end
    callGlobal("PlaySound", id)
    return true
end

-------------------------------------------------------------------------------
-- Client settings
-------------------------------------------------------------------------------

--- The value of a client setting as a string, or nil.
function Compat.GetCVar(name)
    return ReadString(callNamespace("C_CVar", "GetCVar", name))
end

--- Changes a client setting. The addon uses this for exactly one setting,
--- the game's own music, and puts it back (see Services/Player.lua).
--- Returns true only when the setting reads back as `value` afterwards, so
--- the caller never has to trust the call's own answer.
function Compat.SetCVar(name, value)
    callNamespace("C_CVar", "SetCVar", name, value)
    return Compat.GetCVar(name) == value
end

-------------------------------------------------------------------------------
-- Addon states: the bridge to the companion app (docs/BRIDGE.md)
--
-- Whether an addon is switched on is the one thing an addon can make the
-- game write to disk at once, and read back from disk on request. The
-- companion app reads and writes the same file. Only the addon's own empty
-- helper addons are ever switched: Services/Link.lua is the sole caller.
-------------------------------------------------------------------------------

--- True when the client has every function the bridge needs.
function Compat.CanSwitchAddOns()
    return hasNamespace("C_AddOns", "DoesAddOnExist")
        and hasNamespace("C_AddOns", "GetAddOnEnableState")
        and hasNamespace("C_AddOns", "EnableAddOn")
        and hasNamespace("C_AddOns", "DisableAddOn")
        and hasNamespace("C_AddOns", "SaveAddOns")
        and hasNamespace("C_AddOns", "ResetAddOns")
        and hasGlobal("UnitGUID")
end

function Compat.AddOnExists(name)
    return ReadBoolean(callNamespace("C_AddOns", "DoesAddOnExist", name)) == true
end

--- The logged-in character's identifier, which the addon states are kept
--- under. Nil early in the login sequence.
function Compat.GetPlayerGUID()
    local guid = ReadString(callGlobal("UnitGUID", "player"))
    if guid == "" then
        return nil
    end
    return guid
end

--- Whether the addon `name` is switched on for the character `guid`: true,
--- false, or nil when the client does not say.
function Compat.IsAddOnSwitchedOn(name, guid)
    local state = ReadNumber(callNamespace("C_AddOns", "GetAddOnEnableState", name, guid))
    if state == nil then
        return nil
    end
    return state == 2
end

--- Switches the addon `name` on or off for the character `guid`. Nothing is
--- written to disk until SaveAddOnStates.
function Compat.SwitchAddOn(name, guid, on)
    callNamespace("C_AddOns", on and "EnableAddOn" or "DisableAddOn", name, guid)
end

--- Has the game write the addon states to disk now.
function Compat.SaveAddOnStates()
    callNamespace("C_AddOns", "SaveAddOns")
end

--- Has the game read the addon states from disk again, dropping changes
--- that were not saved.
function Compat.RereadAddOnStates()
    callNamespace("C_AddOns", "ResetAddOns")
end

--- Loads a load-on-demand addon. Returns whether it loaded.
function Compat.LoadAddOn(name)
    if not hasNamespace("C_AddOns", "LoadAddOn") then
        return false
    end
    return ReadBoolean((callNamespace("C_AddOns", "LoadAddOn", name))) == true
end

--- True while the game's own addon list is open. Reading the states from
--- disk then would throw away the ticks the player has not confirmed yet.
function Compat.IsAddOnListOpen()
    local list = _G.AddonList
    if type(list) ~= "table" or type(list.IsShown) ~= "function" then
        return false
    end
    local ok, shown = pcall(list.IsShown, list)
    return ok and ReadBoolean(shown) == true
end

-------------------------------------------------------------------------------
-- Output
-------------------------------------------------------------------------------

function Compat.Print(text)
    local frame = _G.DEFAULT_CHAT_FRAME
    if type(frame) == "table" and type(frame.AddMessage) == "function" then
        frame:AddMessage(text)
    elseif type(_G.print) == "function" then
        _G.print(text)
    end
end
