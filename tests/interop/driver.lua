-- Runs the real addon in the mocked client against a REAL AddOns.txt and a
-- REAL Inbox.lua on disk, so that the companion app's own code (bridge.js
-- and the rest) can talk to it. Driven line by line on standard input by
-- companion/test/interop.test.js:
--
--   step <seconds>              advance the game by that long, frame by frame
--   onair                       go on air
--   save <id> <seconds> <title> save a SoundCloud track
--   play <id>                   play a saved SoundCloud track for everyone
--   resolve <link>              paste a link
--   likes                       ask for the signed-in player's likes
--   view                        say what the addon knows about the app
--   quit
--
-- Every command's output ends with a line "END". Arguments on the command
-- line: the repository root, the character's AddOns.txt, the Inbox.lua.

local root, stateFile, inboxFile = arg[1], arg[2], arg[3]
package.path = root .. "/tests/?.lua;" .. package.path
TEST_ROOT = root

local H = require("helpers")

local function say(...)
    io.write(table.concat({ ... }, " "), "\n")
end

local function readFile(path)
    local file = assert(io.open(path, "rb"))
    local text = file:read("*a")
    file:close()
    return text
end

-- The lines of the file that are not helpers of the bridge, as the game
-- found them; the game writes them back as they were.
local others = {}
local HELPER = "^GuildListeningParty_Link%d%d%d$"

local function load(wow)
    local disk = wow.addons.disk
    for line in readFile(stateFile):gmatch("[^\r\n]+") do
        local name, value = line:match("^([^:]+):%s*(%a+)%s*$")
        if name and name:find(HELPER) then
            disk[name] = value == "enabled"
        end
    end
end

local function save(wow)
    local lines = {}
    for _, line in ipairs(others) do
        lines[#lines + 1] = line
    end
    for index = 1, 448 do
        local name = string.format("GuildListeningParty_Link%03d", index)
        lines[#lines + 1] = name .. ": " .. (wow.addons.disk[name] == false and "disabled" or "enabled")
    end
    local temporary = stateFile .. ".game.tmp"
    local file = assert(io.open(temporary, "wb"))
    file:write(table.concat(lines, "\r\n"), "\r\n")
    file:close()
    -- Replace in one go, as the game does.
    os.remove(stateFile)
    assert(os.rename(temporary, stateFile))
end

for line in readFile(stateFile):gmatch("[^\r\n]+") do
    local name = line:match("^([^:]+):")
    if not (name and name:find(HELPER)) then
        others[#others + 1] = line
    end
end

local ctx = H.Boot({
    helpers = true,
    login = false,
    player = { name = "Dj", realm = "Tester", rankIndex = 0 },
})
local wow, env = ctx.wow, ctx.env
load(wow)

-- The game's addon functions, backed by the real file.
local addons = env.C_AddOns
local mockSave, mockReset = addons.SaveAddOns, addons.ResetAddOns
addons.ResetAddOns = function()
    load(wow)
    mockReset()
end
addons.SaveAddOns = function()
    mockSave()
    save(wow)
end
addons.LoadAddOn = function(name)
    if not wow.addons.exists[name] or wow.addons.loaded[name] then
        return wow.addons.loaded[name] == true
    end
    wow.addons.loaded[name] = true
    if name:find("^GuildListeningParty_Slot") then
        -- What the game does: run the file the slot names, as it is now.
        local chunk = assert(loadfile(inboxFile))
        setfenv(chunk, env)
        chunk()
    end
    return true
end

wow:Fire("PLAYER_LOGIN")
wow:Fire("PLAYER_ENTERING_WORLD", true, false)
wow:Fire("PLAYER_GUILD_UPDATE", "player")
wow:Fire("GUILD_ROSTER_UPDATE", false)

local Library, Booth, Companion = ctx:Module("Library"), ctx:Module("Booth"), ctx:Module("Companion")

local commands = {}

function commands.step(seconds)
    wow:RunFrames(tonumber(seconds), 0.05)
end

function commands.onair()
    say("BOOTH", tostring(Booth:Request()))
end

function commands.save(rest)
    local id, seconds, title = rest:match("^(%d+)%s+(%d+)%s+(.+)$")
    local entry, why = Library:AddRemote(tonumber(id), title, "Interop", tonumber(seconds))
    say("SAVED", entry and string.format("%.0f", entry.id) or tostring(why))
end

function commands.play(id)
    local ok, why = Booth:Play(Library.RemoteId(tonumber(id)))
    local snapshot = Booth:Snapshot()
    say(
        "PLAY",
        tostring(ok),
        tostring(why),
        string.format("%.0f %d %d", snapshot.startAt, snapshot.duration, snapshot.offset)
    )
end

function commands.resolve(link)
    Companion:Resolve(link, function(ok, result)
        if ok and result.kind == "track" then
            say("RESOLVED", "track", tostring(result.scId), tostring(result.duration), result.title)
        elseif ok then
            say("RESOLVED", "playlist", tostring(#result.tracks), result.title)
        else
            say("RESOLVED", "failed", tostring(result))
        end
    end)
end

function commands.likes()
    Companion:RequestList("likes", nil, function(ok, result)
        if ok then
            local last = result.items[#result.items]
            say("LIKES", tostring(#result.items), last and last.title or "")
        else
            say("LIKES", "failed", tostring(result))
        end
    end)
end

function commands.view()
    local view = Companion:GetView()
    local link = ctx:Module("Link")
    say(
        "VIEW",
        view.status,
        tostring(view.appVersion),
        tostring(view.signedIn),
        tostring(view.username),
        "slots=" .. link:SlotsLeft(),
        "errors=" .. #ctx:Errors()
    )
    for _, text in ipairs(ctx:Errors()) do
        say("ERROR", text)
    end
end

say("READY")
say("END")
io.stdout:flush()
for line in io.lines() do
    local name, rest = line:match("^(%S+)%s*(.-)%s*$")
    if name == "quit" then
        break
    end
    local command = commands[name]
    if command then
        local ok, err = pcall(command, rest)
        if not ok then
            say("FAILED", tostring(err))
        end
    else
        say("UNKNOWN", tostring(name))
    end
    say("END")
    io.stdout:flush()
end
