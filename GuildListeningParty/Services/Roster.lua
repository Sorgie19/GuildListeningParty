-- Guild Listening Party: who the local player is, which guild they are in,
-- and who in that guild may run the station.
--
-- Standing of a guild member:
--   "owner"   listed in Data/Owners.lua (the addon author's characters)
--   "leader"  the guild master, or a rank with officer rights
--   "member"  anyone else in the guild
--   nil       not known (the roster has not arrived, or does not list them)
--
-- Nothing about any particular guild is hardcoded: ranks are read from the
-- guild roster and the rank permissions at run time.

local _, ns = ...

local Compat = ns.Compat
local Constants = ns.Constants
local Events = ns.Events
local Util = ns.Util

local Roster = ns:NewModule("Roster")

-- Asking again for a guild name the client has not delivered yet: every two
-- seconds, for half a minute.
local GUILD_NAME_RETRY_DELAY = 2
local GUILD_NAME_RETRIES = 15

function Roster:Initialize()
    self.player = nil -- { name, suffix, key }
    self.surnames = false
    self.guildKey = nil
    self.guildName = nil
    self.members = {} -- player key -> { rankIndex, online }
    self.firstNames = {} -- first name -> player key, or false when shared
    self.count = 0
    self.loaded = false
    self.requestedAt = nil
    self.lastScanAt = nil
    self.scanQueued = false
    self.urgentScan = false -- read the next roster the game delivers at once
    self.officerRanks = {} -- rankIndex -> true / false
    self.rankSource = "none" -- "flags" (rank permissions) or "fallback" (top two ranks)
    self.nameShape = nil -- layout of a roster name, for diagnostics
    self.owners = nil -- folded player key -> true, built on first use
    -- The party or raid group: { kind, members = key -> { leader }, count,
    -- complete, leaderSelf }, or nil when the player is in none.
    self.group = nil
    self.groupSignature = ""
end

-------------------------------------------------------------------------------
-- Local player
-------------------------------------------------------------------------------

--- Reads the local player's identity. Safe to call repeatedly; returns true
--- once the identity is usable.
function Roster:RefreshIdentity()
    local info = Compat.GetPlayerIdentity()
    if not info.name then
        return false
    end
    self.surnames = Compat.UsesSurnames()
    -- The client can fail to report the suffix early in login; keep the one
    -- already known so the key never drops back to a bare name.
    local suffix = Util.NormalizeSuffix(info.suffix) or (self.player and self.player.suffix) or nil
    local key = Util.PlayerKey(info.name, suffix)
    if self.player and self.player.key == key then
        return true
    end
    self.player = { name = info.name, suffix = suffix, key = key }
    self.owners = nil
    return true
end

function Roster:IsReady()
    return self.player ~= nil
end

function Roster:GetPlayerKey()
    return self.player and self.player.key
end

--- The realm an unqualified name belongs to. There is none on clients with
--- surnames: a name without a surname simply has no suffix.
function Roster:GetHomeRealm()
    if self.surnames then
        return nil
    end
    return self.player and self.player.suffix
end

--- Identity key for a player name in any form the client uses.
function Roster:KeyFor(name)
    return Util.PlayerKey(name, nil, self:GetHomeRealm())
end

function Roster:Display(key)
    if type(key) == "string" and key:sub(1, 1) == Constants.GLOBAL_KEY_PREFIX then
        -- A global DJ: known by their SoundCloud name (Modules/Global.lua).
        return ns:GetModule("Global"):NameOf(key)
    end
    return Util.DisplayName(key, self:GetHomeRealm(), self.surnames)
end

function Roster:IsSelf(key)
    return key ~= nil and self.player ~= nil and key == self.player.key
end

-------------------------------------------------------------------------------
-- Guild
-------------------------------------------------------------------------------

local function resetRoster(self)
    self.members = {}
    self.firstNames = {}
    self.count = 0
    self.loaded = false
    self.requestedAt = nil
    self.officerRanks = {}
    self.rankSource = "none"
end

--- Re-reads which guild the player is in. `confirmed` must be true before a
--- "not in a guild" answer is believed, because the client reports that
--- briefly during login even for guilded characters.
function Roster:RefreshGuild(confirmed)
    if not self.player then
        return
    end
    local inGuild = Compat.IsInGuild()
    local name = inGuild and Compat.GetGuildName() or nil
    if inGuild and not name then
        -- In a guild, but the client has not delivered its name yet (just
        -- after joining one, or during login). No event is sure to follow,
        -- so ask again in a moment, for a while.
        self.nameRetries = (self.nameRetries or 0) + 1
        if self.nameRetries <= GUILD_NAME_RETRIES then
            ns:GetModule("Scheduler"):Debounce("roster.guildName", GUILD_NAME_RETRY_DELAY, function()
                self:RefreshGuild(confirmed)
            end)
        end
        return
    end
    self.nameRetries = 0
    if not inGuild and not confirmed then
        return
    end
    local key = name and ("guild:" .. name) or nil
    if key == self.guildKey then
        return
    end
    self.guildKey, self.guildName = key, name
    resetRoster(self)
    if key then
        self:RequestRoster()
    end
    Events:Publish("GUILD_CHANGED", key)
end

function Roster:HasGuild()
    return self.guildKey ~= nil
end

function Roster:GetGuildKey()
    return self.guildKey
end

function Roster:GetGuildName()
    return self.guildName
end

--- Asks the game for a fresh roster. With `urgent`, somebody is waiting
--- for the answer (a sender whose rank is not known), so the next roster
--- the game delivers is read at once instead of waiting out the rate limit.
function Roster:RequestRoster(urgent)
    if not self.requestedAt then
        self.requestedAt = Compat.Uptime()
    end
    if urgent then
        self.urgentScan = true
    end
    Compat.RequestGuildRoster()
end

--- "ready": the roster is loaded. "loading": it was asked for and should
--- still arrive. "unavailable": this client has none to give.
function Roster:GetReadiness()
    if not self.guildKey or not Compat.HasGuildRoster() then
        return "unavailable"
    end
    if self.loaded then
        return "ready"
    end
    if self.requestedAt and Compat.Uptime() - self.requestedAt > Constants.ROSTER_WAIT then
        return "unavailable"
    end
    return "loading"
end

--- Called from GUILD_ROSTER_UPDATE, which can fire in bursts, so scans are
--- rate limited and coalesced.
function Roster:OnRosterUpdate()
    -- A roster update also tells which guild it is: after a change of guild
    -- the client can still have named the old one when PLAYER_GUILD_UPDATE
    -- fired. (A "not in a guild" answer is not believed from here.)
    self:RefreshGuild(false)
    if not self.guildKey then
        return
    end
    if self.urgentScan then
        self:ScanRoster()
        return
    end
    local now = Compat.Uptime()
    if self.lastScanAt and now - self.lastScanAt < Constants.ROSTER_SCAN_INTERVAL then
        if not self.scanQueued then
            self.scanQueued = true
            ns:GetModule("Scheduler"):After(Constants.ROSTER_SCAN_INTERVAL, function()
                self.scanQueued = false
                self:ScanRoster()
            end)
        end
        return
    end
    self:ScanRoster()
end

function Roster:ScanRoster()
    if not self.guildKey or not Compat.HasGuildRoster() then
        return false
    end
    local total = Compat.GetNumGuildMembers()
    local members, firstNames, count = {}, {}, 0
    local shared = {} -- keys that more than one row produced
    for index = 1, total do
        local entry = Compat.GetGuildRosterEntry(index)
        if entry then
            self.nameShape = self.nameShape or Util.NameShape(entry.fullName)
            local key = self:KeyFor(entry.fullName)
            if key then
                count = count + 1
                local first = Util.SplitName(key)
                if shared[key] or members[key] then
                    -- Two rows with one name (a roster that lists first names
                    -- only): neither row says anything about either character.
                    shared[key] = true
                    members[key] = nil
                    firstNames[first] = false
                else
                    members[key] = { rankIndex = entry.rankIndex, online = entry.online }
                    if firstNames[first] == nil then
                        firstNames[first] = key
                    else
                        firstNames[first] = false
                    end
                end
            end
        end
    end
    self.lastScanAt = Compat.Uptime()
    self.urgentScan = false
    -- An empty answer while the client still loads the roster must not wipe
    -- a roster we already have.
    if count == 0 and self.count > 0 then
        return false
    end
    self.members = members
    self.firstNames = firstNames
    self.count = count
    self.loaded = count > 0
    -- Rank permissions can change; ask again after every scan.
    self.officerRanks = {}
    Events:Publish("ROSTER_UPDATED", count)
    return true
end

function Roster:GetCount()
    return self.count
end

--- The roster row for `key`, or nil. On clients with surnames a source that
--- only supplies the first name is matched as long as exactly one member has
--- that first name.
function Roster:FindMember(key)
    if not key then
        return nil
    end
    local member = self.members[key]
    if member then
        return member
    end
    if self.surnames then
        local first, suffix = Util.SplitName(key)
        local otherKey = first and self.firstNames[first]
        if otherKey then
            local _, otherSuffix = Util.SplitName(otherKey)
            if suffix == nil or otherSuffix == nil then
                return self.members[otherKey]
            end
        end
    end
    return nil
end

-------------------------------------------------------------------------------
-- Party and raid
-------------------------------------------------------------------------------

--- Everything about a group that matters here, as one text: two readings
--- that give the same text are the same group.
local function describeGroup(group)
    if not group then
        return ""
    end
    local keys = {}
    for key, member in pairs(group.members) do
        keys[#keys + 1] = key .. (member.leader and "*" or "")
    end
    table.sort(keys)
    return group.kind .. (group.leaderSelf and "*" or "") .. "|" .. table.concat(keys, ",")
end

--- Reads the party or raid group the player is in. Safe to call at any time;
--- tells the other modules (GROUP_CHANGED) only when something changed.
function Roster:RefreshGroup()
    if not self.player then
        return false
    end
    local wasInGroup = self.group ~= nil
    local kind = Compat.GetGroupKind()
    local group
    if kind then
        local list, complete = Compat.GetGroupMembers()
        group = { kind = kind, members = {}, count = 0, complete = complete, leaderSelf = Compat.IsGroupLeaderSelf() }
        for _, entry in ipairs(list) do
            local key = Util.PlayerKey(entry.name, entry.suffix, self:GetHomeRealm())
            if not key then
                group.complete = false
            elseif key ~= self.player.key then
                group.members[key] = { leader = entry.leader }
                group.count = group.count + 1
            end
        end
    end
    self.group = group
    local signature = describeGroup(group)
    if signature == self.groupSignature then
        return false
    end
    self.groupSignature = signature
    Events:Publish("GROUP_CHANGED", group ~= nil, wasInGroup)
    return true
end

function Roster:InGroup()
    return self.group ~= nil
end

--- "party" or "raid", or nil when the player is in no group.
function Roster:GetGroupKind()
    return self.group and self.group.kind
end

--- How many others the group roster lists.
function Roster:GetGroupCount()
    return self.group and self.group.count or 0
end

--- true or false when the group roster says whether `key` is in the
--- player's group; nil when it cannot tell (the client held names back).
function Roster:IsGroupMember(key)
    local group = self.group
    if not group or not key then
        return false
    end
    if group.members[key] then
        return true
    end
    if group.complete then
        return false
    end
    return nil
end

--- true or false when the group roster lists `key`, nil when it does not.
function Roster:IsGroupLeader(key)
    local member = self.group and key and self.group.members[key]
    if member then
        return member.leader
    end
    return nil
end

function Roster:IsSelfGroupLeader()
    return self.group ~= nil and self.group.leaderSelf == true
end

-------------------------------------------------------------------------------
-- Rooms: who a set can be played for
-------------------------------------------------------------------------------

--- Whether the player is in `room` ("guild", "party" or "global") right
--- now. The global room is there while the companion app carries it.
function Roster:HasRoom(room)
    if room == "party" then
        return self.group ~= nil
    end
    if room == Constants.GLOBAL_ROOM then
        return ns:GetModule("Global"):IsAvailable()
    end
    return room == "guild" and self.guildKey ~= nil
end

--- The chat channel that carries a room's messages, or nil when the player
--- is not in that room. A raid group is spoken to as a whole.
function Roster:GetChannel(room)
    if room == "party" then
        local group = self.group
        if not group then
            return nil
        end
        return group.kind == "raid" and "RAID" or "PARTY"
    end
    if room == "guild" and self.guildKey then
        return Constants.COMM_CHANNEL
    end
    return nil
end

--- The room a chat channel belongs to, or nil for a channel that carries
--- none of the addon's messages.
function Roster:RoomOfChannel(channel)
    return Constants.ROOM_CHANNELS[channel]
end

-------------------------------------------------------------------------------
-- Standing
-------------------------------------------------------------------------------

--- Whether a guild rank (0 = guild master) is leadership: the guild master,
--- or a rank that may speak in officer chat or has officer privileges. When
--- the client does not tell, the top two ranks count.
function Roster:RankIsOfficer(rankIndex)
    if rankIndex == nil then
        return false
    end
    if rankIndex == 0 then
        return true
    end
    local cached = self.officerRanks[rankIndex]
    if cached ~= nil then
        return cached
    end
    local answer = Compat.IsOfficerRank(rankIndex)
    if answer == nil then
        answer = rankIndex <= 1
        self.rankSource = "fallback"
    else
        self.rankSource = "flags"
    end
    self.officerRanks[rankIndex] = answer
    return answer
end

function Roster:IsOwner(key)
    if not key then
        return false
    end
    if not self.owners then
        local owners = {}
        for _, name in ipairs(ns.STATION_OWNERS or {}) do
            local ownerKey = self:KeyFor(name)
            if ownerKey then
                owners[Util.FoldKey(ownerKey)] = true
            end
        end
        self.owners = owners
    end
    return self.owners[Util.FoldKey(key)] == true
end

--- True/false when the roster knows whether `key` is guild leadership, nil
--- when it does not list them. A station owner is not leadership by that
--- alone.
function Roster:IsLeader(key)
    local member = self:FindMember(key)
    if not member then
        return nil
    end
    return self:RankIsOfficer(member.rankIndex)
end

--- "owner", "leader", "member", or nil when not known.
function Roster:GetStanding(key)
    if not key then
        return nil
    end
    if self:IsOwner(key) then
        return "owner"
    end
    local leader = self:IsLeader(key)
    if leader == nil then
        return nil
    end
    return leader and "leader" or "member"
end

--- Whether the local player is guild leadership. Falls back on the game's
--- own answer while the roster does not list the player.
function Roster:IsSelfLeader()
    if not self.player or not self.guildKey then
        return false
    end
    local leader = self:IsLeader(self.player.key)
    if leader ~= nil then
        return leader
    end
    return Compat.IsGuildLeaderSelf() == true or Compat.IsGuildOfficerSelf() == true
end

--- The local player's standing: "owner", "leader", "member", or nil when
--- not in a guild.
function Roster:GetSelfStanding()
    if not self.player or not self.guildKey then
        return nil
    end
    if self:IsOwner(self.player.key) then
        return "owner"
    end
    return self:IsSelfLeader() and "leader" or "member"
end
