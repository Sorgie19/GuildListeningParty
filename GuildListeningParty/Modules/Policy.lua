-- Guild Listening Party: the guild's "open decks" setting.
--
-- Normally only the guild master, officers and station owners may DJ. The
-- guild master or an officer can open the decks, which lets any guild member
-- DJ, and close them again.
--
-- There is no server to keep a guild-wide setting, so every copy of the
-- addon remembers the newest value it has heard, { on, at, by }: whether the
-- decks are open, the realm time the choice was made and who made it. The
-- newest choice wins. Members pass the setting on to those who log in later,
-- so it also holds while no officer is online.
--
-- Trust: a member who states a change of their own, stamped just now, must
-- be leadership according to the roster, or the change is refused. A record
-- that is passed on later cannot be checked that way: its author may have
-- been demoted or have left since, and refusing it would leave the guild
-- split between copies that hold the record and copies that will not take
-- it. A copy of the addon that has been tampered with can therefore lie
-- about who made a change; the worst that does is let a guild member play
-- songs from the library, which every listener can tune out of and any
-- officer can take over. See docs/PROTOCOL.md.

local _, ns = ...

local Compat = ns.Compat
local Constants = ns.Constants
local Events = ns.Events

local Policy = ns:NewModule("Policy")

function Policy:Initialize()
    self.replyScheduled = false
    self.lastReplyAt = nil
    self.heardCurrentAt = nil -- when somebody last stated the value we hold
    self.pending = nil -- a change waiting for the roster: { senderKey, message }
    self.counters = { adopted = 0, refused = 0 }
end

local function roster()
    return ns:GetModule("Roster")
end

--- The saved setting of the current guild, or nil when guildless.
local function record()
    local guildKey = roster():GetGuildKey()
    if not guildKey then
        return nil
    end
    return ns.Database:GetGuild(guildKey).policy
end

--- True while this version of the addon lets every guild member DJ by
--- itself (the testing switch in Data/Owners.lua), whatever the guild's own
--- setting says.
function Policy:IsForcedOpen()
    return ns.EVERYONE_MAY_DJ == true
end

function Policy:IsOpen()
    if self:IsForcedOpen() then
        return true
    end
    local policy = record()
    return policy ~= nil and policy.on == true
end

--- { on, at, by } for the current guild, or nil. Callers must not change it.
function Policy:Get()
    return record()
end

--- Only guild leadership may open or close the decks. A station owner's
--- pass covers DJing, not this.
function Policy:CanChange()
    return roster():HasGuild() and roster():IsSelfLeader()
end

--- Opens or closes the decks and tells the guild. Returns false and a
--- reason ("rank", "noguild") when the local player may not.
function Policy:Set(on)
    local policy = record()
    if not policy then
        return false, "noguild"
    end
    if not self:CanChange() then
        return false, "rank"
    end
    policy.on = on and true or false
    -- Strictly newer than whatever we held, so every copy takes it.
    policy.at = math.max(Compat.ServerTime(), policy.at + 1)
    policy.by = roster():GetPlayerKey()
    self.heardCurrentAt = Compat.Uptime()
    ns:GetModule("Comm"):SendPolicy(policy.on, policy.at, policy.by)
    Events:Publish("POLICY_CHANGED", policy.on)
    return true
end

local function scheduleReply(self)
    if self.replyScheduled then
        return
    end
    local now = Compat.Uptime()
    if self.lastReplyAt and now - self.lastReplyAt < Constants.POLICY_REPLY_INTERVAL then
        return
    end
    self.replyScheduled = true
    local spread = Constants.POLICY_REPLY_MAX - Constants.POLICY_REPLY_MIN
    local delay = Constants.POLICY_REPLY_MIN + Compat.Random() * spread
    ns:GetModule("Scheduler"):After(delay, function()
        self.replyScheduled = false
        local policy = record()
        if not policy or policy.at == 0 then
            return
        end
        -- Somebody else said it while we waited: one answer is enough.
        if self.heardCurrentAt and self.heardCurrentAt >= now then
            return
        end
        self.lastReplyAt = Compat.Uptime()
        ns:GetModule("Comm"):SendPolicy(policy.on, policy.at, policy.by)
    end)
end

--- A member asked what is on (they just logged in): tell them the setting,
--- after a random delay so that not everybody answers at once.
function Policy:OnQuery()
    local policy = record()
    if policy and policy.at > 0 then
        scheduleReply(self)
    end
end

--- A member stated the setting. `message` holds { on, at, by }.
function Policy:OnPolicy(senderKey, message)
    local policy = record()
    if not policy then
        return
    end
    if message.at > Compat.ServerTime() + Constants.POLICY_FUTURE_LIMIT then
        self.counters.refused = self.counters.refused + 1
        return
    end
    if message.at < policy.at then
        -- The sender is behind: put them right.
        scheduleReply(self)
        return
    end
    if message.at == policy.at then
        if message.on == policy.on then
            self.heardCurrentAt = Compat.Uptime()
            return
        end
        -- Two different choices with the same stamp: closed wins everywhere.
        if message.on then
            scheduleReply(self)
            return
        end
    end

    local byKey = roster():KeyFor(message.by)
    if not byKey then
        self.counters.refused = self.counters.refused + 1
        return
    end
    -- Somebody announcing a change of their own, made just now, has to hold
    -- the rank for it. An older record, or one passed on by somebody else,
    -- is history: whoever made it may have been demoted since, and it must
    -- still reach everyone or the guild ends up with two settings.
    local fresh = math.abs(Compat.ServerTime() - message.at) <= Constants.POLICY_FRESH
    if byKey == senderKey and fresh then
        local leader = roster():IsLeader(byKey)
        if leader == false then
            self.counters.refused = self.counters.refused + 1
            return
        end
        if leader == nil and roster():GetReadiness() == "loading" then
            -- Who that is cannot be told yet: look again when the roster is in.
            self.pending = { senderKey = senderKey, message = message }
            roster():RequestRoster(true)
            return
        end
    end

    policy.on, policy.at, policy.by = message.on, message.at, byKey
    self.heardCurrentAt = Compat.Uptime()
    self.counters.adopted = self.counters.adopted + 1
    Events:Publish("POLICY_CHANGED", policy.on)
end

--- The roster arrived: decide on a change that was waiting for it.
function Policy:OnRosterUpdated()
    local pending = self.pending
    if pending then
        self.pending = nil
        self:OnPolicy(pending.senderKey, pending.message)
    end
end
