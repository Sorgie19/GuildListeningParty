-- Offline test runner.
--
--   lua5.1 tests/run.lua            run every suite
--   lua5.1 tests/run.lua -v         also list passing tests
--   lua5.1 tests/run.lua station    run only files whose name contains "station"
--
-- Exits with status 1 when any test fails. These tests run against mocked
-- WoW APIs; they are not a substitute for the in-game checklist in
-- docs/TESTING.md.

local script = arg and arg[0] or "tests/run.lua"
local testsDir = script:gsub("\\", "/"):match("^(.*)/[^/]+$") or "."
local root = testsDir:match("^(.*)/[^/]+$") or "."
if testsDir == "tests" then
    root = "."
end

package.path = testsDir .. "/?.lua;" .. package.path
TEST_ROOT = root

local T = require("framework")

local files = {
    "test_utilities",
    "test_database",
    "test_scheduler",
    "test_clock",
    "test_roster",
    "test_library",
    "test_protocol",
    "test_comm",
    "test_player",
    "test_station",
    "test_parts",
    "test_booth",
    "test_playlists",
    "test_seek",
    "test_start_times",
    "test_audience",
    "test_party",
    "test_policy",
    "test_guild_radio",
    "test_stations",
    "test_requests",
    "test_votes",
    "test_crossfade",
    "test_crew",
    "test_fight",
    "test_fight_starts",
    "test_likes",
    "test_regressions",
    "test_fuzz",
    "test_link",
    "test_companion",
    "test_soundcloud",
    "test_global",
    "test_youtube",
    "test_invite",
    "test_commands",
    "test_ui",
    "test_api_usage",
    "test_packaging",
}

local verbose, filter = false, nil
for _, argument in ipairs(arg or {}) do
    if argument == "-v" or argument == "--verbose" then
        verbose = true
    else
        filter = argument
    end
end

local loaded = 0
for _, name in ipairs(files) do
    if not filter or name:find(filter, 1, true) then
        local path = testsDir .. "/" .. name .. ".lua"
        local chunk, err = loadfile(path)
        if not chunk then
            io.write("ERROR loading ", path, ": ", tostring(err), "\n")
            os.exit(1)
        end
        chunk()
        loaded = loaded + 1
    end
end

local started = os.clock()
local passed, failed, failures = T.run({ verbose = verbose })
local elapsed = os.clock() - started

if #failures > 0 then
    io.write("\nFailures:\n")
    for index, failure in ipairs(failures) do
        io.write(string.format("\n%d) %s - %s\n%s\n", index, failure.suite, failure.test, failure.message))
    end
end

io.write(
    string.format(
        "\n%d test file(s), %d test(s): %d passed, %d failed (%.2fs)\n",
        loaded,
        passed + failed,
        passed,
        failed,
        elapsed
    )
)
os.exit(failed == 0 and 0 or 1)
