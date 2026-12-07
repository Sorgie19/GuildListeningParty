-- Minimal test framework for the offline suite. No dependencies beyond a
-- stock Lua 5.1 interpreter (the Lua version World of Warcraft embeds).
--
--   local T = require("framework")
--   T.describe("thing", function()
--       T.it("does something", function()
--           T.equal(actual, expected)
--       end)
--   end)

local T = {}

local suites = {}
local current

function T.describe(name, body)
    local suite = { name = name, tests = {} }
    suites[#suites + 1] = suite
    local previous = current
    current = suite
    body()
    current = previous
end

function T.it(name, body)
    assert(current, "T.it must be called inside T.describe")
    current.tests[#current.tests + 1] = { name = name, body = body }
end

local function show(value)
    if type(value) == "string" then
        return string.format("%q", value)
    end
    return tostring(value)
end

local function fail(message, level)
    error(message, (level or 1) + 1)
end

function T.equal(actual, expected, label)
    if actual ~= expected then
        fail(string.format("%sexpected %s, got %s", label and (label .. ": ") or "", show(expected), show(actual)), 2)
    end
end

function T.notEqual(actual, unexpected, label)
    if actual == unexpected then
        fail(string.format("%sdid not expect %s", label and (label .. ": ") or "", show(unexpected)), 2)
    end
end

function T.truthy(value, label)
    if not value then
        fail(string.format("%sexpected a truthy value, got %s", label and (label .. ": ") or "", show(value)), 2)
    end
end

function T.falsy(value, label)
    if value then
        fail(string.format("%sexpected a falsy value, got %s", label and (label .. ": ") or "", show(value)), 2)
    end
end

function T.isNil(value, label)
    if value ~= nil then
        fail(string.format("%sexpected nil, got %s", label and (label .. ": ") or "", show(value)), 2)
    end
end

function T.near(actual, expected, tolerance, label)
    tolerance = tolerance or 1e-9
    if type(actual) ~= "number" or math.abs(actual - expected) > tolerance then
        fail(
            string.format("%sexpected about %s, got %s", label and (label .. ": ") or "", show(expected), show(actual)),
            2
        )
    end
end

--- Deep structural equality for plain tables.
local function deepEqual(a, b, path)
    if type(a) ~= type(b) then
        return false, path
    end
    if type(a) ~= "table" then
        return a == b, path
    end
    for key, value in pairs(a) do
        local ok, where = deepEqual(value, b[key], path .. "." .. tostring(key))
        if not ok then
            return false, where
        end
    end
    for key in pairs(b) do
        if a[key] == nil then
            return false, path .. "." .. tostring(key)
        end
    end
    return true
end

function T.same(actual, expected, label)
    local ok, where = deepEqual(actual, expected, "value")
    if not ok then
        fail(string.format("%stables differ at %s", label and (label .. ": ") or "", tostring(where)), 2)
    end
end

function T.raises(body, label)
    local ok = pcall(body)
    if ok then
        fail(string.format("%sexpected an error", label and (label .. ": ") or ""), 2)
    end
end

function T.contains(haystack, needle, label)
    if type(haystack) ~= "string" or not haystack:find(needle, 1, true) then
        fail(
            string.format("%sexpected %s to contain %s", label and (label .. ": ") or "", show(haystack), show(needle)),
            2
        )
    end
end

--- Runs every registered suite. Returns counts: passed, failed, list of
--- failure descriptions.
function T.run(options)
    options = options or {}
    local passed, failed, failures = 0, 0, {}
    for _, suite in ipairs(suites) do
        for _, test in ipairs(suite.tests) do
            local ok, err = xpcall(test.body, function(message)
                return debug.traceback(tostring(message), 2)
            end)
            if ok then
                passed = passed + 1
                if options.verbose then
                    io.write("  ok   ", suite.name, " - ", test.name, "\n")
                end
            else
                failed = failed + 1
                failures[#failures + 1] = { suite = suite.name, test = test.name, message = err }
                io.write("  FAIL ", suite.name, " - ", test.name, "\n")
            end
        end
    end
    return passed, failed, failures
end

function T.reset()
    suites = {}
    current = nil
end

function T.suiteCount()
    return #suites
end

return T
