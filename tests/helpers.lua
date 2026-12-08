-- Test helpers: boot the real addon (every file listed in the TOC, in TOC
-- order) inside a mocked client and drive it through game events. Several
-- mocked clients can be joined into one guild, and into parties, that pass
-- addon messages between them the way the game does (guild chat to the
-- guild, party chat to the party), which is how the station is tested end
-- to end.

local Mock = require("mocks.wow")

local H = {}

H.ROOT = TEST_ROOT or "."
H.ADDON = "GuildListeningParty"
H.ADDON_DIR = H.ROOT .. "/" .. H.ADDON
H.PREFIX = "GLParty"

function H.ReadFile(path)
    local file, err = io.open(path, "rb")
    if not file then
        return nil, err
    end
    local content = file:read("*a")
    file:close()
    return content
end

--- Parses the TOC. Returns the list of files (forward slashes) and a table
--- of the "## Key: value" metadata.
function H.ReadToc()
    local content = assert(H.ReadFile(H.ADDON_DIR .. "/" .. H.ADDON .. ".toc"))
    local files, metadata = {}, {}
    for line in content:gmatch("[^\r\n]+") do
        local key, value = line:match("^##%s*([^:]+):%s*(.-)%s*$")
        if key then
            metadata[key] = value
        elseif not line:match("^%s*#") and line:match("%S") then
            files[#files + 1] = (line:gsub("\\", "/"):gsub("^%s+", ""):gsub("%s+$", ""))
        end
    end
    return files, metadata
end

--- A small library for tests that should not depend on the shipped songs.
function H.TestLibrary()
    -- Join pieces every ten seconds, as scripts/library.mjs cuts them.
    return {
        revision = 7,
        partLength = 10,
        partOverlap = 0.1,
        tracks = {
            { id = 1, file = "001-one.ogg", title = "Song One", artist = "First Band", duration = 100.4, parts = 9 },
            { id = 2, file = "002-two.ogg", title = "Song Two", artist = "Second Band", duration = 60, parts = 5 },
            { id = 5, file = "005-five.ogg", title = "Song Five", artist = "", duration = 30.2, parts = 2 },
        },
        -- Playlists have their own numbers and their own playing order.
        playlists = {
            { id = 1, name = "Calm", tracks = { 5, 1 } },
            { id = 3, name = "Fight night", tracks = { 2 } },
        },
    }
end

--- Loads the addon into a fresh mocked client.
---
--- options (all optional):
---   saved        value to place in GuildListeningPartyDB before ADDON_LOADED
---   login        false to stop after ADDON_LOADED
---   guild        false for a guildless character, or a (shared) guild table
---   player       { name, realm, rankIndex }
---   library      library data to use instead of the shipped songs
---                (default: H.TestLibrary(); pass "shipped" for the real one)
---   owners       station owners to use instead of the shipped list
---   everyoneMayDJ  true switches the testing switch on (it is off in tests
---                whatever Data/Owners.lua ships with; "shipped" keeps that)
---   group        a (shared) party or raid table the character is in
---   settle       false to skip advancing past the login timers
---   plus everything Mock.new accepts (surnames, isPlayingMode, ...)
function H.Boot(options)
    options = options or {}
    local wow = Mock.new(options)
    local ns = {}
    local files = H.ReadToc()
    for _, relative in ipairs(files) do
        local chunk = assert(loadfile(H.ADDON_DIR .. "/" .. relative))
        setfenv(chunk, wow.env)
        chunk(H.ADDON, ns)
        if relative == "Data/Library.lua" and options.library ~= "shipped" then
            ns.LibraryData = options.library or H.TestLibrary()
        end
        if relative == "Data/Owners.lua" then
            if options.owners then
                ns.STATION_OWNERS = options.owners
            end
            -- Tests describe a guild that keeps to its ranks unless they say
            -- otherwise, whatever the shipped file has the switch at.
            if options.everyoneMayDJ ~= "shipped" then
                ns.EVERYONE_MAY_DJ = options.everyoneMayDJ == true
            end
        end
    end

    local ctx = { wow = wow, ns = ns, env = wow.env }
    setmetatable(ctx, { __index = H.Context })

    if options.saved ~= nil then
        wow.env.GuildListeningPartyDB = options.saved
    end
    wow:Fire("ADDON_LOADED", H.ADDON)
    if options.login == false then
        return ctx
    end
    wow:Fire("PLAYER_LOGIN")
    wow:Fire("PLAYER_ENTERING_WORLD", true, false)
    if wow.guild then
        wow:Fire("PLAYER_GUILD_UPDATE", "player")
        wow:Fire("GUILD_ROSTER_UPDATE", false)
    end
    if options.settle ~= false then
        -- Let the delayed login work (guild confirmation, greeting) finish.
        wow:Advance(30)
        ctx:ClearSent()
        wow.chat = {}
    end
    return ctx
end

-------------------------------------------------------------------------------
-- Context methods
-------------------------------------------------------------------------------

local Context = {}
H.Context = Context

function Context:Module(name)
    return assert(self.ns:GetModule(name), "no module named " .. name)
end

function Context:DB()
    return self.env.GuildListeningPartyDB
end

function Context:Errors()
    return self.ns.Logger:GetRecentErrors()
end

--- Fails the test when the addon logged an internal error.
function Context:AssertNoErrors()
    local errors = self:Errors()
    if #errors > 0 then
        error("addon logged errors: " .. table.concat(errors, " | "), 2)
    end
end

--- Puts this client in a party or raid group (a table that every client in
--- it shares; see mocks/wow.lua), or with nil takes it out of its group, and
--- has the game say so.
function Context:SetGroup(group)
    local had = self.wow.group ~= nil
    self.wow.group = group
    if group and not had then
        self.wow:Fire("GROUP_JOINED")
    elseif had and not group then
        self.wow:Fire("GROUP_LEFT")
    end
    self.wow:Fire("GROUP_ROSTER_UPDATE")
end

--- Simulates an addon message arriving on the guild channel. `sender` is a
--- player table or the sender string as the game would write it.
function Context:AddonMessage(sender, text, channel, prefix)
    if type(sender) == "table" then
        sender = self.wow:SenderName(sender)
    end
    self.wow:Fire("CHAT_MSG_ADDON", prefix or H.PREFIX, text, channel or "GUILD", sender, "", 0, 0, "", 0)
end

--- Addon messages the client sent, optionally only those of one type.
function Context:Sent(messageType)
    local list = {}
    for _, message in ipairs(self.wow.sent) do
        if not messageType or message.text:match("^%d+;" .. messageType .. ";") then
            list[#list + 1] = message
        end
    end
    return list
end

function Context:ClearSent()
    self.wow.sent = {}
end

--- The last message of a type the client sent, decoded.
function Context:LastSent(messageType)
    local list = self:Sent(messageType)
    local last = list[#list]
    if not last then
        return nil
    end
    local message = assert(self:Module("Comm").Decode(last.text))
    return message
end

--- Runs a slash command line as the player would.
function Context:Slash(text)
    local handler = assert(self.env.SlashCmdList.GUILDLISTENINGPARTY, "slash command not registered")
    handler(text or "")
end

--- True when a chat line containing `needle` was printed.
function Context:Said(needle)
    for _, line in ipairs(self.wow.chat) do
        if line:find(needle, 1, true) then
            return true
        end
    end
    return false
end

--- The songs sounding right now, as a list of file names.
function Context:Hearing()
    local names = {}
    for _, record in ipairs(self.wow:Sounding()) do
        names[#names + 1] = (record.path:match("([^\\]+)$"))
    end
    return names
end

--- Encodes a STATE message from overrides of a valid idle programme.
function Context:StateText(overrides)
    local values = {
        station = math.floor(self.wow.time),
        rev = 1,
        track = 0,
        startAt = 0,
        duration = 0,
        next = 0,
        nextStartAt = 0,
        nextDuration = 0,
        flags = 0,
        version = "0.1.0",
    }
    for key, value in pairs(overrides or {}) do
        values[key] = value
    end
    local text = assert(self:Module("Comm").Encode("S", values), "test built an invalid STATE message")
    return text -- one value only: assert passes its message through as well
end

-------------------------------------------------------------------------------
-- A guild of several clients
-------------------------------------------------------------------------------

local Network = {}
Network.__index = Network

--- Boots several clients in one guild. `specs` is a list of
--- { name, realm, rankIndex, ...Boot options }. Returns the network; clients
--- are reachable as net.clients[index] and net[<first name>].
function H.Network(specs, guildOptions)
    local net = setmetatable({ clients = {}, mail = {}, delivered = 0 }, Network)
    local guild = {
        name = "Listening Party",
        members = {},
        officerRanks = { [1] = true },
        flags = "full",
    }
    for key, value in pairs(guildOptions or {}) do
        guild[key] = value
    end
    net.guild = guild
    -- Everybody is on the roster before anybody logs in.
    local helper = Mock.new({ guild = guild, listPlayer = false, surnames = guildOptions and guildOptions.surnames })
    for _, spec in ipairs(specs) do
        -- `guildless = true` makes a character that is in no guild.
        if not spec.guildless then
            helper:AddGuildMember({ name = spec.name, realm = spec.realm or "Tester" }, spec.rankIndex or 2)
        end
    end
    for _, spec in ipairs(specs) do
        local options = {}
        for key, value in pairs(spec) do
            options[key] = value
        end
        options.player = { name = spec.name, realm = spec.realm or "Tester", rankIndex = spec.rankIndex or 2 }
        options.guild = not spec.guildless and guild or false
        options.listPlayer = false
        options.settle = false
        if guildOptions and guildOptions.surnames ~= nil then
            options.surnames = guildOptions.surnames
        end
        net:Connect(H.Boot(options), spec.name)
    end
    net:Advance(30)
    for _, ctx in ipairs(net.clients) do
        ctx:ClearSent()
        ctx.wow.chat = {}
    end
    return net
end

--- Wires a booted client into the guild's message traffic.
function Network:Connect(ctx, name)
    ctx.wow.onSend = function(message)
        -- Who it reaches is settled when it is sent.
        self.mail[#self.mail + 1] = { from = ctx, message = message, guild = ctx.wow.guild, group = ctx.wow.group }
    end
    self.clients[#self.clients + 1] = ctx
    if name then
        self[name] = ctx
    end
    return ctx
end

--- A member logs in while the others are already online. `spec` is as for
--- H.Network; the roster is told about them first.
function Network:Join(spec)
    local reference = self.clients[1].wow
    reference:AddGuildMember({ name = spec.name, realm = spec.realm or "Tester" }, spec.rankIndex or 2)
    local options = {}
    for key, value in pairs(spec) do
        options[key] = value
    end
    options.player = { name = spec.name, realm = spec.realm or "Tester", rankIndex = spec.rankIndex or 2 }
    options.guild = self.guild
    options.listPlayer = false
    options.settle = false
    options.surnames = reference.surnames
    options.time = reference.time -- the realm clock is the same for everyone
    options.uptime = 77 -- their own session clock is not
    return self:Connect(H.Boot(options), spec.name)
end

--- Forms a party of the named clients, led by the first. `options.raid`
--- makes it a raid group. Returns the group, for JoinParty and LeaveParty.
function Network:Party(names, options)
    local group = { members = {}, raid = options and options.raid or false }
    for _, name in ipairs(names) do
        group.members[#group.members + 1] = self[name].wow.player
    end
    group.leader = group.members[1]
    for _, name in ipairs(names) do
        self[name]:SetGroup(group)
    end
    return group
end

local function tellGroup(self, group)
    for _, ctx in ipairs(self.clients) do
        if ctx.wow.group == group and not ctx.offline then
            ctx.wow:Fire("GROUP_ROSTER_UPDATE")
        end
    end
end

--- A client joins an existing party.
function Network:JoinParty(group, name)
    group.members[#group.members + 1] = self[name].wow.player
    tellGroup(self, group)
    self[name]:SetGroup(group)
end

--- A client leaves its party; the others are told. When the leader goes,
--- the next member leads.
function Network:LeaveParty(group, name)
    local player = self[name].wow.player
    for index, member in ipairs(group.members) do
        if member == player then
            table.remove(group.members, index)
            break
        end
    end
    if group.leader == player then
        group.leader = group.members[1]
    end
    self[name]:SetGroup(nil)
    tellGroup(self, group)
end

--- Makes another member the party's leader.
function Network:PromoteLeader(group, name)
    group.leader = self[name].wow.player
    for _, ctx in ipairs(self.clients) do
        if ctx.wow.group == group and not ctx.offline then
            ctx.wow:Fire("PARTY_LEADER_CHANGED")
        end
    end
end

--- Whether a message sent on `item`'s channel reaches `ctx`: guild chat
--- goes to the sender's guild, party and raid chat to the sender's group.
local function reaches(item, ctx)
    local channel = item.message.channel
    if channel == "GUILD" then
        return item.guild ~= nil and ctx.wow.guild == item.guild
    elseif channel == "PARTY" or channel == "RAID" then
        return item.group ~= nil and ctx.wow.group == item.group
    end
    return true
end

--- Hands every message in transit to every client that can receive it
--- (the sender too: the game echoes guild and party addon messages).
function Network:Deliver()
    local mail = self.mail
    self.mail = {}
    for _, item in ipairs(mail) do
        local sender = item.from.wow:SenderName()
        for _, ctx in ipairs(self.clients) do
            if not ctx.offline and reaches(item, ctx) then
                local text, name = item.message.text, sender
                if ctx.wow.chatLockdown then
                    -- In chat lockdown the payload is secret.
                    text, name = Mock.Secret("string"), Mock.Secret("string")
                end
                ctx.wow:Fire("CHAT_MSG_ADDON", item.message.prefix, text, item.message.channel, name, "", 0, 0, "", 0)
                self.delivered = self.delivered + 1
            end
        end
    end
end

--- Advances every client's clock together, delivering messages as they go.
function Network:Advance(seconds, step)
    step = step or 0.25
    local steps = math.floor(seconds / step + 0.5)
    for _ = 1, steps do
        for _, ctx in ipairs(self.clients) do
            if not ctx.offline then
                ctx.wow:Advance(step)
                -- A rendered frame, so each client finds the realm clock's
                -- place within the second as a real one does.
                ctx.wow:Frame(step)
            else
                -- Time passes for a logged-out client too.
                ctx.wow.uptime = ctx.wow.uptime + step
                ctx.wow.time = ctx.wow.time + step
            end
        end
        self:Deliver()
    end
end

function Network:AssertNoErrors()
    for _, ctx in ipairs(self.clients) do
        local errors = ctx:Errors()
        if #errors > 0 then
            error(ctx.wow.player.name .. " logged errors: " .. table.concat(errors, " | "), 2)
        end
    end
end

H.Secret = Mock.Secret
H.Mock = Mock

return H
