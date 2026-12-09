-- Guild Listening Party: logging. Debug output is off by default; errors are
-- kept in a small in-memory ring so `/glp status` can report them.

local _, ns = ...

local Logger = {}
ns.Logger = Logger

local MAX_ERRORS = ns.Constants.MAX_ERROR_LOG

Logger.debugEnabled = false
Logger.recentErrors = {}
Logger.sink = nil -- function(text); set by the bootstrap and by tests
Logger.echo = nil -- function(text); the window, to show a chat line where the player is looking

local PREFIX = "|cffe6b422Listening Party|r: "

local function safeFormat(fmt, ...)
    if select("#", ...) == 0 then
        return tostring(fmt)
    end
    local ok, text = pcall(string.format, fmt, ...)
    if ok then
        return text
    end
    return tostring(fmt)
end

function Logger:SetDebug(enabled)
    self.debugEnabled = enabled and true or false
end

function Logger:Output(text)
    if self.sink then
        self.sink(PREFIX .. text)
    end
end

--- User-facing chat output (always shown).
function Logger:Print(fmt, ...)
    local text = safeFormat(fmt, ...)
    self:Output(text)
    if self.echo then
        self.echo(text)
    end
end

function Logger:Debug(fmt, ...)
    if self.debugEnabled then
        self:Output("|cff8a8a8a[debug]|r " .. safeFormat(fmt, ...))
    end
end

--- Records an internal error. Callers must only pass values they have already
--- established are readable (never raw event payloads).
function Logger:Error(fmt, ...)
    local text = safeFormat(fmt, ...)
    ns.Util.PushBounded(self.recentErrors, text, MAX_ERRORS)
    if self.debugEnabled then
        self:Output("|cffff5555[error]|r " .. text)
    end
end

function Logger:GetRecentErrors()
    return self.recentErrors
end

function Logger:ClearErrors()
    self.recentErrors = {}
end
