-- Guild Listening Party: update notice.
--
-- New songs arrive with new versions of the addon, so a member on an old
-- version silently misses them. Every message that carries a version is
-- compared with the installed one, and the player is told once per session
-- when a guild member runs something newer. Nothing is sent for this.

local _, ns = ...

local Compat = ns.Compat
local Util = ns.Util

local Updates = ns:NewModule("Updates")

function Updates:Initialize()
    self.newest = nil
    self.announced = false
end

--- Notes a version another copy of the addon reported. It is untrusted text:
--- anything that is not a plain version number is ignored.
function Updates:Note(version)
    local mine = Compat.GetAddOnVersion()
    if Util.CompareVersions(version, mine) ~= 1 then
        return
    end
    if self.newest and Util.CompareVersions(version, self.newest) ~= 1 then
        return
    end
    self.newest = version
    ns.Events:Publish("UPDATE_AVAILABLE", version)
    if not self.announced then
        self.announced = true
        ns.Logger:Print(ns.L.MSG_UPDATE_AVAILABLE, version, mine)
    end
end

--- The newest version seen this session that is newer than ours, or nil.
function Updates:GetNewest()
    return self.newest
end
