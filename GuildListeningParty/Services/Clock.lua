-- Guild Listening Party: the shared clock.
--
-- Every guild member's client reports the same realm time, but only in whole
-- seconds. To start a song at the same moment everywhere, each client works
-- out where inside the current second it is: it watches for the instant the
-- whole-second value changes and notes the reading of its own precise
-- session clock at that instant. From then on
--
--     realm time = session clock + offset
--
-- with sub-second precision. Until the first change has been seen, whole
-- seconds are used, which can start a song up to a second late.

local _, ns = ...

local Compat = ns.Compat

local Clock = ns:NewModule("Clock")

-- A change is seen up to one frame after it happened, so every estimate of
-- the offset is a little too small. The largest estimate is the best one;
-- it is let go slowly so a real change of the realm clock is followed.
local DECAY_PER_TICK = 0.002
local RESET_THRESHOLD = 1.5

function Clock:Initialize()
    self.offset = nil
    self.lastSecond = nil
    self.ticks = 0
end

--- Called every frame (Core/Bootstrap.lua). Cheap: two reads and a compare.
function Clock:Sample()
    local second = Compat.ServerTime()
    local previous = self.lastSecond
    self.lastSecond = second
    if previous == nil or second == previous then
        return
    end
    if second ~= previous + 1 then
        -- More than a second passed between two frames (a loading screen or
        -- a hitch): where inside the second we are is not known this time.
        return
    end
    local candidate = second - Compat.Uptime()
    local offset = self.offset
    if not offset or math.abs(candidate - offset) > RESET_THRESHOLD then
        self.offset = candidate
    else
        self.offset = math.max(candidate, offset - DECAY_PER_TICK)
    end
    self.ticks = self.ticks + 1
end

--- Realm time in epoch seconds, with a fraction once calibrated.
function Clock:Now()
    local second = Compat.ServerTime()
    local offset = self.offset
    if offset then
        local precise = Compat.Uptime() + offset
        if precise >= second - 0.5 and precise <= second + 1.5 then
            return precise
        end
        -- The two clocks disagree (the session clock stalled or the realm
        -- clock jumped): start over rather than schedule from a bad value.
        self.offset = nil
    end
    return second
end

function Clock:IsCalibrated()
    return self.offset ~= nil
end

function Clock:GetTicks()
    return self.ticks
end
