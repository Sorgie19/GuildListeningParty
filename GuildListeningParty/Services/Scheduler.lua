-- Guild Listening Party: timers. A thin layer over C_Timer that adds
-- cancellation, named trailing debounces and error isolation.

local _, ns = ...

local Compat = ns.Compat

local Scheduler = ns:NewModule("Scheduler")

function Scheduler:Initialize()
    self.generations = {} -- key -> number of the newest debounce call
    self.pending = {} -- key -> true while a debounce is waiting to run
    self.tickers = {}
    self.active = true
end

local function run(callback)
    local ok, err = pcall(callback)
    if not ok then
        ns.Logger:Error("timer callback failed: %s", tostring(err))
    end
end

--- Runs `callback` once after `delay` seconds. Returns a handle whose
--- `cancelled` field can be set to true to cancel it.
function Scheduler:After(delay, callback)
    local handle = { cancelled = false }
    if delay < 0 then
        delay = 0
    end
    local scheduled = Compat.After(delay, function()
        if not handle.cancelled and self.active then
            run(callback)
        end
    end)
    if not scheduled then
        -- Without a timer API the work still has to happen.
        run(callback)
    end
    return handle
end

--- Cancels a handle returned by After. Safe to call with nil.
function Scheduler:Cancel(handle)
    if handle then
        handle.cancelled = true
    end
end

--- Trailing debounce: `callback` runs once, `delay` seconds after the most
--- recent call with the same `key`.
function Scheduler:Debounce(key, delay, callback)
    local generation = (self.generations[key] or 0) + 1
    self.generations[key] = generation
    self.pending[key] = true
    self:After(delay, function()
        if self.pending[key] and self.generations[key] == generation then
            self.pending[key] = nil
            callback()
        end
    end)
end

function Scheduler:CancelDebounce(key)
    self.pending[key] = nil
end

--- True while a debounce with this key is waiting to run.
function Scheduler:IsPending(key)
    return self.pending[key] == true
end

--- Starts (or restarts) a named repeating timer.
function Scheduler:StartTicker(key, interval, callback)
    self:StopTicker(key)
    local ticker = Compat.NewTicker(interval, function()
        if self.active then
            run(callback)
        end
    end)
    self.tickers[key] = ticker or false
    return ticker ~= nil
end

function Scheduler:StopTicker(key)
    local ticker = self.tickers[key]
    if ticker and ticker.Cancel then
        ticker:Cancel()
    end
    self.tickers[key] = nil
end

function Scheduler:HasTicker(key)
    return self.tickers[key] ~= nil
end

function Scheduler:Shutdown()
    self.active = false
    for key in pairs(self.tickers) do
        self:StopTicker(key)
    end
    self.generations = {}
    self.pending = {}
end
