-- Static checks on the addon's source: every game API, event, widget
-- template, texture, client setting and text string it references must
-- exist, and the things it promises never to do must not appear in the code.
--
-- "Exists" means: listed in the API manifest generated from Blizzard's own
-- documentation for the Forever client (tests/fixtures/forever_api.lua), or
-- in the short hand-reviewed list of undocumented globals
-- (tests/fixtures/verified_globals.lua).

local T = require("framework")
local H = require("helpers")
local manifest = require("fixtures.forever_api")
local verified = require("fixtures.verified_globals")

local files = H.ReadToc()

local function names(lines)
    local set = {}
    for _, line in ipairs(lines or {}) do
        for name in line:gmatch("%S+") do
            set[name] = true
        end
    end
    return set
end

local documented = {}
for namespace, lines in pairs(manifest.functions) do
    documented[namespace] = names(lines)
end
local documentedEvents = names(manifest.events)

--- Source of a file with comments removed (string contents are kept).
local function stripComments(source)
    source = source:gsub("%-%-%[%[.-%]%]", "")
    local out = {}
    for line in (source .. "\n"):gmatch("(.-)\n") do
        local result, inString, quote = {}, false, nil
        local index = 1
        while index <= #line do
            local char = line:sub(index, index)
            if inString then
                result[#result + 1] = char
                if char == "\\" then
                    index = index + 1
                    result[#result + 1] = line:sub(index, index)
                elseif char == quote then
                    inString = false
                end
            elseif char == '"' or char == "'" then
                inString, quote = true, char
                result[#result + 1] = char
            elseif char == "-" and line:sub(index + 1, index + 1) == "-" then
                break
            else
                result[#result + 1] = char
            end
            index = index + 1
        end
        out[#out + 1] = table.concat(result)
    end
    return table.concat(out, "\n")
end

local sources = {}
for _, relative in ipairs(files) do
    sources[relative] = stripComments(assert(H.ReadFile(H.ADDON_DIR .. "/" .. relative)))
end

local COMPAT = "Core/Compatibility.lua"

local function isKnownFunction(namespace, name)
    if documented[namespace] and documented[namespace][name] then
        return true
    end
    local key = namespace == "" and name or (namespace .. "." .. name)
    return verified.functions[key] ~= nil
end

T.describe("API usage: functions", function()
    local compat = sources[COMPAT]

    T.it("only calls global functions that exist on the Forever client", function()
        local checked = 0
        for _, helper in ipairs({ "callGlobal", "hasGlobal", "flag" }) do
            for name in compat:gmatch("%f[%w_]" .. helper .. '%(%s*"([%w_]+)"') do
                checked = checked + 1
                T.truthy(isKnownFunction("", name), "unknown global function: " .. name)
            end
        end
        T.truthy(checked >= 15, "expected to find the compatibility layer's API calls, found " .. checked)
    end)

    T.it("only calls namespaced functions that exist on the Forever client", function()
        local checked = 0
        for _, helper in ipairs({ "callNamespace", "hasNamespace" }) do
            for namespace, name in compat:gmatch(helper .. '%(%s*"([%w_]+)"%s*,%s*"([%w_]+)"') do
                checked = checked + 1
                T.truthy(isKnownFunction(namespace, name), "unknown function: " .. namespace .. "." .. name)
            end
        end
        T.truthy(checked >= 12, "found " .. checked)
    end)

    T.it("references no undocumented C_ namespace function anywhere", function()
        for relative, code in pairs(sources) do
            for namespace, name in code:gmatch("%f[%w_](C_[%w_]+)%.([%w_]+)") do
                T.truthy(isKnownFunction(namespace, name), relative .. ": unknown " .. namespace .. "." .. name)
            end
        end
    end)

    T.it("reaches the game API only through the compatibility layer", function()
        for relative, code in pairs(sources) do
            if relative ~= COMPAT then
                T.falsy(code:find("%f[%w_]C_[%w_]+%."), relative .. " calls a C_ namespace directly")
                -- Calls through the layer (Compat.StopSound) are the point; bare ones are not.
                local bare = code:gsub("Compat%.[%w_]+", "")
                local direct = { "PlaySoundFile", "StopSound", "GetServerTime", "GetTime", "GetGuildRosterInfo" }
                for _, name in ipairs(direct) do
                    T.falsy(bare:find("%f[%w_]" .. name .. "%f[^%w_]"), relative .. " calls " .. name .. " directly")
                end
            end
        end
    end)

    T.it("knows every global it reads through _G", function()
        local own = {
            GuildListeningParty = true,
            GuildListeningPartyDB = true,
            GuildListeningParty_OnAddonCompartmentClick = true,
            GuildListeningParty_Inbox = true,
            SLASH_GUILDLISTENINGPARTY1 = true,
            SLASH_GUILDLISTENINGPARTY2 = true,
        }
        local checked = 0
        for relative, code in pairs(sources) do
            for name in code:gmatch("_G%.([%a_][%w_]*)") do
                checked = checked + 1
                local known = own[name]
                    or documented[""][name]
                    or documented[name] ~= nil
                    or verified.globals[name] ~= nil
                    or verified.functions[name] ~= nil
                T.truthy(known, relative .. ": unverified global _G." .. name)
            end
        end
        T.truthy(checked >= 20)
    end)

    T.it("knows every global listed for the linter", function()
        -- Luacheck predefines `files` in the configuration environment.
        local config = { files = {} }
        local chunk = assert(loadfile(H.ROOT .. "/.luacheckrc"))
        setfenv(chunk, setmetatable(config, { __index = _G }))
        chunk()
        local section = assert(config.files["GuildListeningParty/**/*.lua"], "the addon's section of .luacheckrc")
        local checked = 0
        for _, list in ipairs({ section.read_globals, section.globals }) do
            for _, name in ipairs(list) do
                checked = checked + 1
                local known = name:find("^GuildListeningParty")
                    or name:find("^SLASH_GUILDLISTENINGPARTY")
                    or documented[""][name]
                    or verified.globals[name] ~= nil
                    or verified.functions[name] ~= nil
                T.truthy(known, "unverified global in .luacheckrc: " .. name)
            end
        end
        T.truthy(checked >= 8)
    end)

    T.it("documents where every undocumented name was verified", function()
        for _, group in ipairs({
            verified.functions,
            verified.globals,
            verified.templates,
            verified.textures,
            verified.cvars,
        }) do
            for name, note in pairs(group) do
                T.truthy(type(note) == "string" and #note > 10, "missing verification note for " .. name)
            end
        end
    end)

    T.it("uses every name on the hand-verified list (no stale entries)", function()
        local all = {}
        for _, code in pairs(sources) do
            all[#all + 1] = code
        end
        all = table.concat(all, "\n")
        for _, group in ipairs({ verified.functions, verified.globals, verified.templates, verified.cvars }) do
            for name in pairs(group) do
                T.truthy(all:find(name, 1, true), "verified but unused: " .. name)
            end
        end
    end)

    T.it("reads only client settings that exist, and writes exactly two", function()
        local constants = sources["Core/Constants.lua"] .. sources["Core/Diagnostics.lua"]
        local checked = 0
        for name in constants:gmatch('"(Sound_[%w_]+)"') do
            checked = checked + 1
            T.truthy(verified.cvars[name], "unverified client setting: " .. name)
        end
        T.truthy(checked >= 10)
        -- The only writer is the sound output, and only for the two settings
        -- in its table of holds: the game's music and sound in the background.
        for relative, code in pairs(sources) do
            if relative ~= COMPAT then
                for arguments in code:gmatch("Compat%.SetCVar(%b())") do
                    T.equal(relative, "Services/Player.lua")
                    T.truthy(arguments:find("^%(entry%.cvar, entry%.[%a]+%)$"), "writes " .. arguments)
                end
                T.falsy(code:find("%f[%w_]SetCVar%f[^%w_]") and relative ~= "Services/Player.lua", relative)
            end
        end
        local held = {}
        for name in sources["Services/Player.lua"]:gmatch("cvar = Constants%.([%w_]+),") do
            held[#held + 1] = name
        end
        table.sort(held)
        T.same(held, { "CVAR_BACKGROUND_SOUND", "CVAR_GAME_MUSIC" })
        local ctx = H.Boot({ login = false })
        T.equal(ctx.ns.Constants.CVAR_GAME_MUSIC, "Sound_EnableMusic")
        T.equal(ctx.ns.Constants.CVAR_BACKGROUND_SOUND, "Sound_EnableSoundWhenGameIsInBG")
        T.truthy(verified.cvars[ctx.ns.Constants.CVAR_BACKGROUND_SOUND])
    end)
end)

T.describe("API usage: events and templates", function()
    T.it("registers only game events that exist on the Forever client", function()
        local bootstrap = sources["Core/Bootstrap.lua"]
        local checked = 0
        local block = assert(bootstrap:match("local runtimeEvents = (%b{})"))
        for event in block:gmatch('"([A-Z_]+)"') do
            checked = checked + 1
            T.truthy(documentedEvents[event], "unknown event: " .. event)
            T.truthy(bootstrap:find("handlers%." .. event), "no handler for " .. event)
        end
        for event in bootstrap:gmatch('RegisterEvent%("([A-Z_]+)"%)') do
            checked = checked + 1
            T.truthy(documentedEvents[event], "unknown event: " .. event)
        end
        for event in bootstrap:gmatch("handlers%.([A-Z_]+)") do
            T.truthy(documentedEvents[event], "handler for unknown event: " .. event)
            T.truthy(block:find('"' .. event .. '"', 1, true), "handler without registration: " .. event)
        end
        T.equal(checked, 17)
    end)

    T.it("actually registers them at login", function()
        local ctx = H.Boot()
        T.same(ctx.ns.Bootstrap:GetRegisteredEvents(), {
            "ADDON_RESTRICTION_STATE_CHANGED",
            "CHAT_MSG_ADDON",
            "ENCOUNTER_END",
            "ENCOUNTER_START",
            "GROUP_JOINED",
            "GROUP_LEFT",
            "GROUP_ROSTER_UPDATE",
            "GUILD_ROSTER_UPDATE",
            "LOADING_SCREEN_DISABLED",
            "PARTY_LEADER_CHANGED",
            "PLAYER_ENTERING_WORLD",
            "PLAYER_GUILD_UPDATE",
            "PLAYER_LOGOUT",
            "PLAYER_REGEN_DISABLED",
            "PLAYER_REGEN_ENABLED",
        })
        ctx:AssertNoErrors()
    end)

    T.it("registers game events in one place only", function()
        for relative, code in pairs(sources) do
            if relative ~= "Core/Bootstrap.lua" then
                T.falsy(code:find("RegisterEvent", 1, true), relative .. " registers game events")
            end
        end
    end)

    T.it("uses only internal events that are declared, and declares none it does not use", function()
        local ctx = H.Boot({ login = false })
        local declared = ctx.ns.Events.Names
        local used, found = {}, 0
        for relative, code in pairs(sources) do
            for _, verb in ipairs({ "Publish", "Subscribe" }) do
                for event in code:gmatch("Events:" .. verb .. '%(%s*"([A-Z_]+)"') do
                    found = found + 1
                    used[event] = true
                    T.truthy(declared[event], relative .. ": undeclared internal event " .. event)
                end
            end
        end
        for event in sources["UI/MainFrame.lua"]:gmatch('\n    "([A-Z_]+)",') do
            used[event] = true
            T.truthy(declared[event], "UI/MainFrame.lua: undeclared internal event " .. event)
        end
        T.truthy(found >= 25, "found " .. found)
        for event in pairs(declared) do
            T.truthy(used[event], "declared but never used: " .. event)
        end
    end)

    T.it("uses only verified frame templates and widget types", function()
        -- Slider: the volume control. Its methods are Blizzard's SimpleSliderAPI
        -- in the Forever interface code (tests/fixtures/forever_api.lua).
        local allowedTypes = { Frame = true, Button = true, EditBox = true, ScrollFrame = true, Slider = true }
        local apiFixture = assert(io.open("tests/fixtures/forever_api.lua", "rb")):read("*a")
        T.truthy(apiFixture:find('["SimpleSliderAPI"]', 1, true), "Forever has sliders")
        local checked = 0
        for relative, code in pairs(sources) do
            for arguments in code:gmatch("CreateFrame(%b())") do
                checked = checked + 1
                local frameType = arguments:match('^%(%s*"(%a+)"')
                T.truthy(
                    frameType and allowedTypes[frameType],
                    relative .. ": unexpected frame type " .. tostring(arguments)
                )
                local template = arguments:match('"([%a_]+Template)"')
                if template then
                    T.truthy(verified.templates[template], relative .. ": unverified template " .. template)
                end
            end
        end
        T.truthy(checked >= 12)
    end)

    T.it("references only built-in textures that Blizzard's own UI uses", function()
        local checked = 0
        for relative, code in pairs(sources) do
            for path in code:gmatch('"(Interface\\\\[^"]+)"') do
                local normal = path:gsub("\\\\", "\\")
                -- Paths ending in a separator are directory prefixes.
                if not normal:find("\\$") and not normal:find("^Interface\\AddOns\\") then
                    checked = checked + 1
                    T.truthy(verified.textures[normal], relative .. ": unverified built-in texture " .. normal)
                end
            end
        end
        T.equal(checked, 3)
        local used = sources["UI/Theme.lua"]
        for texture in pairs(verified.textures) do
            T.truthy(used:find(texture:gsub("\\", "\\\\"), 1, true), "verified but unused texture: " .. texture)
        end
    end)

    T.it("ships every texture of its own that it refers to", function()
        local ctx = H.Boot({ login = false })
        local own = 0
        for name, texture in pairs(ctx.ns.UI.Theme.textures) do
            if texture:find("^Interface\\AddOns\\GuildListeningParty\\") then
                own = own + 1
                local file = texture:gsub("^Interface\\AddOns\\GuildListeningParty\\", ""):gsub("\\", "/")
                T.truthy(H.ReadFile(H.ADDON_DIR .. "/" .. file), "theme texture " .. name .. " is missing: " .. file)
            else
                T.truthy(verified.textures[texture], "theme texture " .. name .. " is not verified: " .. texture)
            end
        end
        T.equal(own, 1)
    end)
end)

T.describe("API usage: things the addon must never do", function()
    local forbidden = {
        { "loadstring", "evaluating strings as code" },
        { "RunScript", "evaluating strings as code" },
        { "setfenv", "changing function environments" },
        { "getfenv", "reading function environments" },
        { "TargetUnit", "targeting players" },
        { "TargetByName", "targeting players by name" },
        { "FocusUnit", "changing focus" },
        { "ConsoleExec", "running console commands" },
        { "SecureActionButtonTemplate", "secure action buttons" },
        { "SetAttribute", "secure attributes" },
        { "hooksecurefunc", "hooking client functions" },
        { "HookScript", "hooking other frames" },
        { "SetOverrideBinding", "changing key bindings" },
        { "BNSendWhisper", "Battle.net messaging" },
        { "BNGet", "reading Battle.net information" },
        { "C_BattleNet", "reading Battle.net information" },
        { "UnitPosition", "reading unit positions" },
        { "PlayMusic", "an API whose existence on this client is not verified" },
        { "os%.", "stock Lua libraries WoW does not provide" },
        { "io%.", "stock Lua libraries WoW does not provide" },
        { "require%(", "stock Lua libraries WoW does not provide" },
        { "debug%.", "stock Lua libraries WoW does not provide" },
        { "collectgarbage", "manual garbage collection" },
    }

    for _, entry in ipairs(forbidden) do
        T.it("never uses " .. entry[1]:gsub("%%", "") .. " (" .. entry[2] .. ")", function()
            for relative, code in pairs(sources) do
                T.falsy(code:find("%f[%w_]" .. entry[1]), relative .. " uses " .. entry[1])
            end
        end)
    end

    -- The one thing the addon says in a chat channel is the invitation the
    -- player posts by clicking Invite (Modules/Invite.lua).
    T.it("writes to chat in one place only: the invitation, in guild, party or raid chat", function()
        for relative, code in pairs(sources) do
            if relative ~= COMPAT then
                T.falsy(code:find("SendChatMessage", 1, true), relative .. " writes to chat")
            end
            if relative ~= COMPAT and relative ~= "Modules/Invite.lua" then
                T.falsy(code:find("Compat%.SendChat%f[^%w_]"), relative .. " posts in chat")
            end
        end
        local _, calls = sources[COMPAT]:gsub("SendChatMessage", "")
        T.equal(calls, 2, "asked whether it exists, and called, once each")
        local _, posts = sources["Modules/Invite.lua"]:gsub("Compat%.SendChat%f[^%w_]", "")
        T.equal(posts, 1)
        -- Never a public channel, never a whisper, whatever it is handed.
        local ctx = H.Boot()
        for _, chat in ipairs({ "SAY", "YELL", "CHANNEL", "WHISPER", "EMOTE", "OFFICER", "INSTANCE_CHAT", "" }) do
            T.falsy(ctx.ns.Compat.SendChat("hello", chat), chat)
        end
        T.falsy(ctx.ns.Compat.SendChat("", "GUILD"))
        T.same(ctx.wow.said, {})
        T.truthy(ctx.ns.Compat.SendChat("hello", "GUILD"))
        T.equal(#ctx.wow.said, 1)
    end)

    T.it("sends addon messages from exactly one file, on the channel of a room", function()
        local callers = 0
        for relative, code in pairs(sources) do
            if relative ~= COMPAT then
                for arguments in code:gmatch("Compat%.SendAddonMessage(%b())") do
                    callers = callers + 1
                    T.equal(relative, "Services/Comm.lua")
                    -- `channel` is always what Roster:GetChannel gave for a room.
                    T.truthy(arguments:find("^%(PREFIX, [%w%.]+, channel%)$"), "sends with " .. arguments)
                end
            end
        end
        T.equal(callers, 2)
        -- The compatibility layer cannot address a single player at all.
        local send = sources[COMPAT]:match("function Compat%.SendAddonMessage(%b())")
        T.equal(send, "(prefix, message, channel)")
        local ctx = H.Boot({ login = false })
        T.equal(ctx.ns.Constants.COMM_CHANNEL, "GUILD")
        -- Guild chat, and the chat of the player's own party or raid group:
        -- nothing that reaches strangers.
        T.same(ctx.ns.Constants.ROOM_CHANNELS, { GUILD = "guild", PARTY = "party", RAID = "party" })
        local Roster = ctx:Module("Roster")
        local seen = {}
        local body = assert(sources["Services/Roster.lua"]:match("function Roster:GetChannel(.-)\nend"))
        for channel in body:gmatch('"(%u+)"') do
            seen[#seen + 1] = channel
        end
        table.sort(seen)
        T.same(seen, { "PARTY", "RAID" })
        T.isNil(Roster:GetChannel("whisper"))
        T.truthy(#ctx.ns.Constants.COMM_PREFIX <= 16)
    end)

    T.it("plays sound files from exactly one file, and only its own songs", function()
        for relative, code in pairs(sources) do
            if relative ~= COMPAT then
                for _ in code:gmatch("Compat%.PlayFile%(") do
                    T.equal(relative, "Services/Player.lua")
                end
            end
        end
        local ctx = H.Boot({ login = false })
        T.equal(ctx.ns.Constants.MUSIC_FOLDER, "Interface\\AddOns\\GuildListeningParty\\Music\\")
        T.truthy(sources["Services/Library.lua"]:find("return Constants.MUSIC_FOLDER .. track.file", 1, true))
    end)

    T.it("uses per-frame scripts only for the clock and for dragging the minimap button", function()
        for relative, code in pairs(sources) do
            if code:find("OnUpdate", 1, true) then
                T.truthy(
                    relative == "Core/Bootstrap.lua" or relative == "UI/MinimapButton.lua",
                    relative .. " uses OnUpdate"
                )
            end
        end
    end)

    T.it("names characters in one file only", function()
        local ctx = H.Boot({ login = false })
        for _, owner in ipairs(ctx.ns.STATION_OWNERS) do
            local first = owner:match("^[^%s%-]+")
            for relative, code in pairs(sources) do
                if relative ~= "Data/Owners.lua" then
                    T.falsy(code:find(first, 1, true), relative .. " names a station owner")
                end
            end
        end
        for relative, code in pairs(sources) do
            T.falsy(code:find("guild:%a", 1), relative .. " hardcodes a guild")
        end
    end)

    T.it("contains no network or telemetry endpoints, and one address to show", function()
        -- The website's address is shown for the player to copy (the addon
        -- cannot open it); it is the only one, in one line of one file.
        local shown = 0
        for relative, code in pairs(sources) do
            local lower = code:lower()
            T.falsy(lower:find("http://", 1, true), relative)
            T.falsy(lower:find("telemetry", 1, true), relative)
            for line in (code .. "\n"):gmatch("(.-)\n") do
                if line:lower():find("https://", 1, true) then
                    shown = shown + 1
                    T.equal(relative, "Core/Constants.lua")
                    T.truthy(line:find('^Constants%.WEBSITE = "https://[%w%.%-]+"$'), line)
                end
            end
        end
        T.equal(shown, 1)
    end)

    T.it("creates only the globals it declares", function()
        local ctx = H.Boot()
        ctx.ns.UI:ShowPage("settings")
        ctx.ns.UI:ShowStatus()
        local allowed = {
            GuildListeningParty = true,
            GuildListeningPartyDB = true,
            GuildListeningParty_OnAddonCompartmentClick = true,
            -- What the companion app's delivery file calls (docs/BRIDGE.md).
            GuildListeningParty_Inbox = true,
            SLASH_GUILDLISTENINGPARTY1 = true,
            SLASH_GUILDLISTENINGPARTY2 = true,
            -- Named frames register themselves, as the client does.
            GuildListeningPartyWindow = true,
            GuildListeningPartyStatusWindow = true,
            GuildListeningPartyMinimapButton = true,
            GuildListeningPartyMiniPlayer = true,
            GuildListeningPartyMenu = true,
            GuildListeningPartyWelcome = true,
            GuildListeningPartyLink = true,
        }
        local baseline = H.Mock.new({}).env
        for name in pairs(ctx.env) do
            if baseline[name] == nil then
                T.truthy(allowed[name], "unexpected global: " .. tostring(name))
            end
        end
    end)
end)

T.describe("Text", function()
    local ctx = H.Boot({ login = false })
    local L = ctx.ns.L

    local function defined(key)
        return rawget(L, key) ~= nil
    end

    T.it('defines every string referenced as L.KEY or L["KEY"]', function()
        local checked = 0
        for relative, code in pairs(sources) do
            for key in code:gmatch("%f[%w_]L%.([A-Z][A-Z0-9_]+)") do
                checked = checked + 1
                T.truthy(defined(key), relative .. ": missing string L." .. key)
            end
            for key in code:gmatch('%f[%w_]L%["([A-Z][A-Z0-9_]+)"%]') do
                checked = checked + 1
                T.truthy(defined(key), relative .. ": missing string L." .. key)
            end
        end
        T.truthy(checked > 150, "checked " .. checked)
    end)

    T.it("defines every string whose name is put together at run time", function()
        for _, entry in ipairs(ctx.ns.Constants.CHANNELS) do
            T.truthy(defined("CHANNEL_" .. entry.value:upper()), entry.value)
        end
        -- The sidebar's links and their tooltips.
        for _, page in ipairs({ "NOW", "STATIONS", "DJ", "MUSIC", "SETTINGS" }) do
            T.truthy(defined("TAB_" .. page) and defined("TAB_" .. page .. "_TIP"), page)
        end
        local commands = sources["Core/SlashCommands.lua"]
        local helps = 0
        for key in commands:gmatch('define%("[%a]*", "(HELP_[A-Z_]+)"') do
            helps = helps + 1
            T.truthy(defined(key), "missing help text " .. key)
        end
        T.equal(helps, #ctx.ns.SlashCommands:GetCommandNames())
    end)

    T.it("has no unused strings", function()
        local dynamic = {}
        for _, page in ipairs({ "NOW", "STATIONS", "DJ", "MUSIC", "SETTINGS" }) do
            dynamic["TAB_" .. page], dynamic["TAB_" .. page .. "_TIP"] = true, true
        end
        for _, entry in ipairs(ctx.ns.Constants.CHANNELS) do
            dynamic["CHANNEL_" .. entry.value:upper()] = true
        end
        local usage = {}
        for relative, code in pairs(sources) do
            if relative ~= "Localization/enUS.lua" then
                usage[#usage + 1] = code
            end
        end
        usage = table.concat(usage, "\n")
        local count = 0
        for key in pairs(L) do
            count = count + 1
            local used = dynamic[key]
                or usage:find("L%." .. key .. "%f[^%w_]") ~= nil
                or usage:find('"' .. key .. '"', 1, true) ~= nil
            T.truthy(used, "unused string: " .. key)
        end
        T.truthy(count > 150)
    end)

    T.it("never uses the pipe character, which starts a UI escape sequence", function()
        for key, value in pairs(L) do
            T.falsy(value:find("|", 1, true), key)
        end
    end)

    T.it("keeps format placeholders valid", function()
        for key, value in pairs(L) do
            local stripped = value:gsub("%%%%", "")
            for specifier in stripped:gmatch("%%(.)") do
                T.truthy(specifier:find("[sd]"), key .. " uses %" .. specifier)
            end
        end
    end)

    T.it("shows a missing string's name instead of failing", function()
        T.equal(L.NO_SUCH_STRING_ANYWHERE, "NO_SUCH_STRING_ANYWHERE")
    end)
end)
