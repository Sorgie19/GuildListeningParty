-- Guild Listening Party: the invitation.
--
-- One line the player posts in guild chat, or in the chat of the party or
-- raid they are in, asking the others to come and listen: which station is
-- on, and where to get the addon.
--
-- It is the only thing the addon ever says in a chat channel, and it says
-- it only when the player clicks Invite or types /glp invite: never by
-- itself, never in a public channel or a whisper, and at most once every
-- INVITE_COOLDOWN seconds per chat. The words are the addon's own, with the
-- station's name (cleaned of anything that is not plain text) and the
-- website's address in them.

local _, ns = ...

local Compat = ns.Compat
local Constants = ns.Constants

local Invite = ns:NewModule("Invite")

local function module(name)
    return ns:GetModule(name)
end

function Invite:Initialize()
    -- When the player last posted, per target ("guild", "party").
    self.postedAt = {}
end

--- The chat a target stands for: "GUILD" for "guild"; "PARTY" or "RAID"
--- for "party" (the group the player is in, spoken to as a whole). nil
--- when the player is in no such guild or group, or for any other target.
function Invite:ChatFor(target)
    local Roster = module("Roster")
    if target == "guild" then
        return Roster:HasGuild() and "GUILD" or nil
    elseif target == "party" then
        local kind = Roster:GetGroupKind()
        if kind then
            return kind == "raid" and "RAID" or "PARTY"
        end
    end
    return nil
end

--- Where an invitation goes when the player does not say: the chat of the
--- room their own station plays for, else their guild's, else their
--- group's. nil when they are in neither.
function Invite:DefaultTarget()
    local view = module("Station"):GetView()
    if view.onAir and view.mine and view.room ~= Constants.GLOBAL_ROOM and self:ChatFor(view.room) then
        return view.room
    end
    if self:ChatFor("guild") then
        return "guild"
    end
    return self:ChatFor("party") and "party" or nil
end

--- A name as it may stand in a chat line: no control characters and no
--- interface escapes.
local function plain(name)
    return (tostring(name or ""):gsub("[%c|]", ""))
end

--- `text` cut to the bytes one chat line holds, without splitting a
--- character.
local function fit(text)
    local limit = Constants.CHAT_MAX_BYTES
    if #text <= limit then
        return text
    end
    local cut = limit
    -- Back off a continuation byte: the character it belongs to goes whole.
    while cut > 0 and text:byte(cut + 1) and text:byte(cut + 1) >= 128 and text:byte(cut + 1) < 192 do
        cut = cut - 1
    end
    return text:sub(1, cut)
end

--- What an invitation says right now: the player's own station when they
--- are on air, the station they listen to otherwise, and the addon alone
--- when nothing is on.
function Invite:Text()
    local L = ns.L
    local site = Constants.WEBSITE:gsub("^%a+://", "")
    local view = module("Station"):GetView()
    local global = view.room == Constants.GLOBAL_ROOM
    local name = plain(view.stationName)
    local text
    if view.onAir and view.mine then
        if view.room == "party" then
            text = string.format(L.INVITE_TEXT_PARTY, site)
        else
            text = string.format(global and L.INVITE_TEXT_GLOBAL or L.INVITE_TEXT_GUILD, name, site)
        end
    elseif view.onAir and not view.lost and name ~= "" then
        text = string.format(global and L.INVITE_TEXT_LISTENING_GLOBAL or L.INVITE_TEXT_LISTENING, name, site)
    else
        text = string.format(L.INVITE_TEXT_IDLE, site)
    end
    return fit(text)
end

--- Seconds until the player may post in `target`'s chat again (0: now).
function Invite:WaitFor(target)
    local at = self.postedAt[target]
    if not at then
        return 0
    end
    return math.max(0, math.ceil(Constants.INVITE_COOLDOWN - (Compat.Uptime() - at)))
end

--- Whether an invitation can be posted in `target`'s chat now. Returns
--- true and the chat, or false and why: "noguild", "nogroup",
--- "unsupported" (this client has no way), "lockdown" (the game blocks
--- addons' chat here) or "wait" with the seconds left.
function Invite:Check(target)
    local chat = self:ChatFor(target)
    if not chat then
        return false, target == "party" and "nogroup" or "noguild"
    end
    if not Compat.CanChat() then
        return false, "unsupported"
    end
    if Compat.InChatLockdown() then
        return false, "lockdown"
    end
    local wait = self:WaitFor(target)
    if wait > 0 then
        return false, "wait", wait
    end
    return true, chat
end

--- Posts the invitation in `target`'s chat ("guild" or "party"), as the
--- player. Returns true, or false and why (see Check; "failed" when the
--- game would not take it).
function Invite:Post(target)
    local ok, why, wait = self:Check(target)
    if not ok then
        return false, why, wait
    end
    if not Compat.SendChat(self:Text(), why) then
        return false, "failed"
    end
    self.postedAt[target] = Compat.Uptime()
    return true
end

function Invite:Describe()
    return {
        guild = self:ChatFor("guild") or "none",
        party = self:ChatFor("party") or "none",
        waitGuild = self:WaitFor("guild"),
        waitParty = self:WaitFor("party"),
    }
end
