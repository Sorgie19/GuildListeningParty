-- The link to the companion app (Services/Link.lua): the frame format, the
-- shared test vectors of docs/BRIDGE.md, and the exchange of messages with a
-- stand-in app (tests/mocks/app.lua) through the mocked addon states.

local T = require("framework")
local H = require("helpers")
local App = require("mocks.app")

local function hex(bytes)
    return (bytes:gsub(".", function(c)
        return string.format("%02x", c:byte())
    end))
end

local function unhex(text)
    return (text:gsub("%x%x", function(pair)
        return string.char(tonumber(pair, 16))
    end))
end

local function vectors()
    local content = assert(H.ReadFile(H.ROOT .. "/tests/fixtures/bridge_vectors.txt"))
    local map, count = {}, 0
    for line in content:gmatch("[^\r\n]+") do
        local name, value = line:match("^([%a%.]+)=(%x*)$")
        if name then
            map[name] = value
            count = count + 1
        end
    end
    return map, count
end

--- A booted client with the helper addons installed, and its Link module.
local function boot(options)
    options = options or {}
    if options.helpers == nil then
        options.helpers = true
    end
    local ctx = H.Boot(options)
    return ctx, ctx:Module("Link")
end

--- A client and an app that have said hello to each other.
local function paired(options)
    local ctx, Link = boot(options)
    local app = App.new(ctx.wow)
    app:Start()
    ctx.wow:Advance(5)
    return ctx, Link, app
end

T.describe("Link: the frame format", function()
    local ctx = H.Boot({ login = false })
    local Link = ctx:Module("Link")
    local Util = ctx.ns.Util
    local expected, count = vectors()

    local function bytes(first, last)
        local out = {}
        for value = first, last do
            out[#out + 1] = string.char(value)
        end
        return table.concat(out)
    end

    T.it("has every vector of the contract to check against", function()
        T.equal(count, 33)
    end)

    T.it("computes the contract's checksum", function()
        T.equal(string.format("%04x", Link.Crc16("123456789")), expected["crc.check"])
        T.equal(string.format("%04x", Link.Crc16("")), expected["crc.empty"])
        -- The stand-in app computes it another way and must agree.
        for _, text in ipairs({ "", "a", "123456789", bytes(0, 255), string.rep("\255", 40) }) do
            T.equal(Link.Crc16(text), App.Crc16(text), hex(text):sub(1, 20))
        end
    end)

    T.it("builds the contract's frames", function()
        T.equal(hex(Link.EncodeFrame(32, 0xC5, 7, 0, 0, 0)), expected["frame.up.idle"])
        T.equal(hex(Link.EncodeFrame(32, 0xC5, 7, 9, 1, 0, "hello", true, true)), expected["frame.up.hello"])
        T.equal(
            hex(Link.EncodeFrame(32, 0xC5, 200, 255, 255, 254, bytes(1, 24), true, false)),
            expected["frame.up.full"]
        )
        T.equal(hex(Link.EncodeFrame(32, 0xC6, 7, 9, 3, 2)), expected["frame.up.closing"])
        T.equal(hex(Link.EncodeFrame(24, 0x5C, 9, 7, 0, 0)), expected["frame.down.idle"])
        T.equal(hex(Link.EncodeFrame(24, 0x5C, 9, 7, 1, 1, bytes(240, 255), false, true)), expected["frame.down.full"])
    end)

    T.it("reads the contract's frames back", function()
        local frame = assert(Link.DecodeFrame(unhex(expected["frame.down.full"]), 24, 0x5C))
        T.same({ frame.sid, frame.toSid, frame.seq, frame.ack, frame.first, frame.last }, { 9, 7, 1, 1, false, true })
        T.equal(frame.payload, bytes(240, 255))
        local idle = assert(Link.DecodeFrame(unhex(expected["frame.down.idle"]), 24, 0x5C))
        T.same({ idle.seq, idle.payload }, { 0, "" })
    end)

    T.it("refuses everything that is not a frame", function()
        local good = unhex(expected["frame.down.full"])
        T.truthy(Link.DecodeFrame(good, 24, 0x5C))
        T.isNil(Link.DecodeFrame(good, 24, 0xC5), "the other lane's magic")
        T.isNil(Link.DecodeFrame(good:sub(1, 23), 24, 0x5C), "too short")
        T.isNil(Link.DecodeFrame(good .. "\0", 24, 0x5C), "too long")
        T.isNil(Link.DecodeFrame(string.rep("\255", 24), 24, 0x5C), "a lane nobody wrote: all ones")
        T.isNil(Link.DecodeFrame(string.rep("\0", 24), 24, 0x5C), "all zeroes")
        T.isNil(Link.DecodeFrame(nil, 24, 0x5C))
        -- One flipped bit anywhere fails the checksum.
        for position = 1, 24 do
            local changed = good:sub(1, position - 1)
                .. string.char((good:byte(position) + 1) % 256)
                .. good:sub(position + 1)
            T.isNil(Link.DecodeFrame(changed, 24, 0x5C), "byte " .. position)
        end
        -- Correct checksums over contents the contract does not allow.
        T.isNil(Link.DecodeFrame(Link.EncodeFrame(24, 0x5C, 0, 7, 1, 0, "x", true, true), 24, 0x5C), "session 0")
        local padded = Link.EncodeFrame(24, 0x5C, 9, 7, 1, 0, "ab\1", true, true)
        local body = padded:sub(1, 5) .. string.char(2 + 64 + 128) .. padded:sub(7, 22)
        local crc = Link.Crc16(body)
        local sneaky = body .. string.char(math.floor(crc / 256), crc % 256)
        T.isNil(Link.DecodeFrame(sneaky, 24, 0x5C), "bytes after the stated length")
        local body0 = good:sub(1, 3) .. "\0" .. good:sub(5, 22)
        local crc0 = Link.Crc16(body0)
        T.isNil(
            Link.DecodeFrame(body0 .. string.char(math.floor(crc0 / 256), crc0 % 256), 24, 0x5C),
            "a payload without a fragment number"
        )
    end)

    T.it("packs and unpacks whole numbers, high byte first", function()
        T.equal(hex(Link.Pack(1796000000123, 6)), "01a229f1287b")
        T.equal(Link.Unpack(unhex("01a229f1287b"), 1, 6), 1796000000123)
        T.equal(Link.Unpack("\0\1\2", 2, 2), 258)
        T.isNil(Link.Unpack("\1\2", 2, 2), "too short")
        T.equal(hex(Link.Pack(0, 3)), "000000")
    end)

    T.it("decodes base64 and refuses what is not", function()
        T.equal(Util.DecodeBase64(""), "")
        T.equal(Util.DecodeBase64("aGVsbG8="), "hello")
        T.equal(Util.DecodeBase64("aGk="), "hi")
        T.equal(Util.DecodeBase64("YQ=="), "a")
        T.equal(Util.DecodeBase64("YWJj"), "abc")
        local all = bytes(0, 255)
        T.equal(Util.DecodeBase64(App.Base64(all)), all)
        T.equal(Util.DecodeBase64(App.Base64(all .. "x")), all .. "x")
        T.equal(Util.DecodeBase64(App.Base64(all .. "xy")), all .. "xy")
        for _, bad in ipairs({ "abc", "a===", "=abc", "ab=c", "YQ==YQ==", "a b=", "YW\nj", "YWJ*", 5 }) do
            T.isNil(Util.DecodeBase64(bad), tostring(bad))
        end
    end)

    T.it("matches the contract's inbox line", function()
        local line = unhex(expected["inbox.line"])
        local serial, data = line:match(
            '^local receive = GuildListeningParty_Inbox if receive then receive%((%d+), "([%w%+/=]*)"%) end$'
        )
        T.equal(serial, "513")
        T.equal(hex(Util.DecodeBase64(data)), expected["msg.down.account"])
    end)
end)

T.describe("Link: without the helper addons", function()
    T.it("stays out of the way and says why", function()
        local ctx = H.Boot()
        local Link = ctx:Module("Link")
        T.falsy(Link:IsAvailable())
        T.equal(Link:GetReason(), "helpers")
        T.falsy(Link:Send("x"))
        ctx.wow:Advance(120)
        T.equal(ctx.wow.addons.saves, 0)
        T.equal(ctx.wow.addons.rereads, 0)
        T.equal(ctx:Module("Companion"):GetView().status, "helpers")
        ctx:AssertNoErrors()
    end)

    T.it("needs the client's addon functions", function()
        local ctx = H.Boot({ login = false, helpers = true })
        ctx.env.C_AddOns.SaveAddOns = nil
        ctx.wow:Fire("PLAYER_LOGIN")
        T.equal(ctx:Module("Link"):GetReason(), "client")
        T.equal(ctx:Module("Companion"):GetView().status, "client")
    end)
end)

T.describe("Link: finding the app", function()
    T.it("writes one frame at login and then only reads while no app is there", function()
        local ctx, Link = boot()
        T.truthy(Link:IsAvailable())
        local wow = ctx.wow
        -- The login work already ran (30 s). One save: our frame.
        T.equal(wow.addons.saves, 1)
        local frame = assert(App.DecodeUp((function()
            local out = {}
            for index = 0, 31 do
                local value = 0
                for bit = 0, 7 do
                    local name = string.format("GuildListeningParty_Link%03d", 1 + index * 8 + bit)
                    if wow.addons.disk[name] ~= false then
                        value = value + 2 ^ bit
                    end
                end
                out[#out + 1] = string.char(value)
            end
            return table.concat(out)
        end)()))
        T.same({ frame.seq, frame.toSid, frame.closing }, { 0, 0, false })
        local rereads = wow.addons.rereads
        wow:Advance(60)
        T.equal(wow.addons.saves, 1, "nothing more is written for nobody")
        -- Searching: one look every three seconds.
        T.near(wow.addons.rereads - rereads, 20, 2)
        T.falsy(Link:IsPeerAlive())
        ctx:AssertNoErrors()
    end)

    T.it("says hello to an app that starts later", function()
        local ctx, Link = boot()
        local app = App.new(ctx.wow)
        ctx.wow:Advance(20)
        app:Start()
        ctx.wow:Advance(4)
        local hello = assert(app:Last(0x01), "the app got the addon's hello")
        T.same({ hello:byte(1, 7) }, { 1, 1, 0, 1, 0, 128, hello:byte(7) })
        T.truthy(Link:IsPeerAlive())
        T.truthy(ctx:Module("Companion"):IsReady())
        T.equal(ctx:Module("Companion"):GetView().appVersion, "0.3.0")
        ctx:AssertNoErrors()
    end)

    T.it("finds an app that was already running at login", function()
        local ctx = H.Boot({ helpers = true, login = false })
        local app = App.new(ctx.wow)
        app:Start() -- nothing to answer yet: no frame of ours on disk
        T.equal(app.writes, 0)
        ctx.wow:Fire("PLAYER_LOGIN")
        ctx.wow:Fire("PLAYER_ENTERING_WORLD", true, false)
        ctx.wow:Advance(3)
        T.truthy(ctx:Module("Companion"):IsReady())
        T.equal(#app:Received(0x01), 1)
    end)

    T.it("does not take an app's leftover frame for a running app", function()
        local ctx, _, app = paired()
        T.truthy(ctx:Module("Companion"):IsReady())
        app:Stop()
        -- A new interface session: the helpers still show the old app's frame.
        local saved, disk = ctx:DB(), ctx.wow.addons.disk
        local again = H.Boot({ helpers = true, saved = saved, settle = false })
        again.wow.addons.disk = disk
        again.wow:Advance(40)
        T.falsy(again:Module("Link"):IsPeerAlive())
        T.falsy(again:Module("Companion"):IsReady())
        T.equal(again:Module("Companion"):GetView().status, "searching")
    end)
end)

T.describe("Link: messages", function()
    T.it("carries a message of one frame and a longer one, in order", function()
        local ctx, Link, app = paired()
        local long = string.rep("abcdefghij", 13) -- 130 bytes: six frames
        T.truthy(Link:Send("\200short"))
        T.truthy(Link:Send("\201" .. long))
        T.truthy(Link:Send("\202"))
        ctx.wow:Advance(5)
        T.equal(app:Last(200), "\200short")
        T.equal(app:Last(201), "\201" .. long)
        T.equal(app:Last(202), "\202")
        local order = {}
        for _, message in ipairs(app.received) do
            if message:byte(1) >= 200 then
                order[#order + 1] = message:byte(1)
            end
        end
        T.same(order, { 200, 201, 202 })
        ctx:AssertNoErrors()
    end)

    T.it("hands the app's messages to the application, whole", function()
        local ctx, Link, app = paired()
        local got = {}
        Link.onMessage = function(text)
            got[#got + 1] = text
        end
        local long = "\250" .. string.rep("0123456789", 30)
        app:Send("\251one")
        app:Send(long)
        ctx.wow:Advance(10)
        T.same(got, { "\251one", long })
        ctx:AssertNoErrors()
    end)

    T.it("replaces a waiting message that has the same key", function()
        local ctx, Link, app = paired()
        app:Stop() -- nothing is acknowledged: everything waits
        Link:Send("\210first")
        ctx.wow:Advance(0.5)
        Link:Send("\211a", "volume")
        Link:Send("\211b", "volume")
        Link:Send("\211c", "volume")
        app.running = true
        app:Step()
        ctx.wow:Advance(5)
        T.same(app:Received(211), { "\211c" })
        T.equal(app:Last(210), "\210first")
    end)

    T.it("builds a late-bound message when it goes into the frame", function()
        local ctx, Link, app = paired()
        app:Stop()
        local built
        Link:Send("\220blocker")
        ctx.wow:Advance(1)
        Link:Send(function()
            built = ctx.wow.uptime
            return "\221" .. tostring(ctx.wow.uptime)
        end)
        ctx.wow:Advance(3)
        T.isNil(built, "not built while it waits behind an unacknowledged fragment")
        local resumedAt = ctx.wow.uptime
        app.running = true
        app:Step()
        ctx.wow:Advance(2)
        T.truthy(built and built >= resumedAt)
        T.equal(app:Last(221), "\221" .. tostring(built))
    end)

    T.it("drops a message that is too long to carry", function()
        local ctx, Link, app = paired()
        Link:Send(string.rep("x", 4097))
        Link:Send("\230after")
        ctx.wow:Advance(3)
        T.equal(app:Last(230), "\230after")
        T.truthy(#ctx:Errors() > 0)
    end)

    T.it("refuses a message from the app that is longer than allowed", function()
        local ctx, Link, app = paired()
        local got = {}
        Link.onMessage = function(text)
            got[#got + 1] = #text
        end
        app:Send("\240" .. string.rep("y", 4200))
        app:Send("\241ok")
        ctx.wow:Advance(60)
        T.same(got, { 3 })
        ctx:AssertNoErrors()
    end)
end)

T.describe("Link: things going wrong", function()
    T.it("writes its frame again when the app overwrote it with an old copy", function()
        local ctx, Link, app = paired()
        local disk = ctx.wow.addons.disk
        local before = {}
        for index = 1, 256 do
            local name = string.format("GuildListeningParty_Link%03d", index)
            before[name] = disk[name]
        end
        Link:Send("\200new")
        ctx.wow:Advance(0.05)
        -- The app's rename lands late and puts the old lane back.
        for name, value in pairs(before) do
            disk[name] = value
        end
        app.lastUp = nil
        ctx.wow:Advance(3)
        T.equal(app:Last(200), "\200new")
    end)

    T.it("gets a frame through that the addon's own save wiped", function()
        local ctx, Link = boot()
        local app = App.new(ctx.wow, { manual = true })
        app.running = true
        for _ = 1, 200 do
            ctx.wow:Advance(0.1)
            app:Step()
        end
        T.truthy(ctx:Module("Companion"):IsReady(), "the two have met")
        local got = {}
        Link.onMessage = function(text)
            got[#got + 1] = text
        end
        app:Send("\250precious")
        -- The addon changes a helper in memory and saves before it has read
        -- the app's write: the game's stale copy of the app's lane wins.
        ctx.env.C_AddOns.DisableAddOn("GuildListeningParty_Link400", ctx.wow.guid)
        ctx.env.C_AddOns.SaveAddOns()
        T.equal(#got, 0)
        for _ = 1, 50 do
            ctx.wow:Advance(0.1)
            app:Step()
        end
        T.same(got, { "\250precious" })
    end)

    T.it("starts over with an app that restarted", function()
        local ctx, Link, app = paired()
        local got = {}
        local original = Link.onMessage
        Link.onMessage = function(text)
            got[#got + 1] = text:byte(1)
            original(text)
        end
        app:Stop()
        Link:Send("\200" .. string.rep("z", 60)) -- three frames, cut off after the first
        ctx.wow:Advance(1)
        app.received = {}
        app:Restart(77)
        ctx.wow:Advance(5)
        local hellos = app:Received(0x01)
        T.equal(#hellos, 1, "a new app is greeted again")
        T.equal(app.received[1]:byte(1), 0x01, "and before anything else")
        T.equal(app:Last(200), "\200" .. string.rep("z", 60), "the message that was cut off is sent again, whole")
        T.same(got, { 0x81 }, "and the new app's hello arrived")
        T.truthy(ctx:Module("Companion"):IsReady())
        ctx:AssertNoErrors()
    end)

    T.it("starts a new session of its own when an exchange is stuck", function()
        local ctx, Link, app = paired()
        local sid = Link.sid
        -- The app is alive (its frame keeps changing) but never takes our
        -- fragment: it believes it is talking to another session.
        app.onMessage = nil
        Link:Send("\200stuck")
        ctx.wow:Advance(0.05)
        local realStep = app.Step
        local tick = 0
        app.Step = function(self)
            tick = tick + 1
            local disk = self.wow.addons.disk
            local frame = App.EncodeFrame(24, 0x5C, self.sid, 250, 0, tick % 200)
            for index = 0, 23 do
                local value = frame:byte(index + 1)
                for bit = 0, 7 do
                    disk[string.format("GuildListeningParty_Link%03d", 257 + index * 8 + bit)] = math.floor(
                        value / 2 ^ bit
                    ) % 2 == 1
                end
            end
        end
        for _ = 1, 70 do
            app:Step()
            ctx.wow:Advance(0.1)
        end
        T.notEqual(Link.sid, sid, "a new session number")
        T.truthy(Link:GetStats().restarts >= 1)
        app.Step = realStep
        app.lastUp = nil
        app:Step()
        ctx.wow:Advance(5)
        T.equal(app:Last(200), "\200stuck", "what was stuck gets through afterwards")
        ctx:AssertNoErrors()
    end)

    T.it("does not restart anything for an app that is simply gone", function()
        local ctx, Link, app = paired()
        local sid = Link.sid
        app:Stop()
        Link:Send("\200nobody")
        local saves = ctx.wow.addons.saves
        ctx.wow:Advance(300)
        T.equal(Link.sid, sid)
        T.equal(Link:GetStats().restarts, 0)
        T.equal(ctx.wow.addons.saves, saves + 1, "one write for the message, then silence")
        T.falsy(Link:IsPeerAlive())
        T.falsy(ctx:Module("Companion"):IsReady())
    end)

    T.it("leaves the addon list alone while the player has it open", function()
        local ctx, Link, app = paired()
        ctx.wow.addons.listOpen = true
        local rereads, saves = ctx.wow.addons.rereads, ctx.wow.addons.saves
        Link:Send("\200later")
        ctx.wow:Advance(20)
        T.equal(ctx.wow.addons.rereads, rereads)
        T.equal(ctx.wow.addons.saves, saves)
        ctx.wow.addons.listOpen = false
        ctx.wow:Advance(5)
        T.equal(app:Last(200), "\200later")
    end)

    T.it("waits for the character's identifier", function()
        local ctx = H.Boot({ helpers = true, login = false })
        ctx.wow.guidUnknown = true
        ctx.wow:Fire("PLAYER_LOGIN")
        ctx.wow:Advance(10)
        T.equal(ctx.wow.addons.saves, 0)
        ctx.wow.guidUnknown = false
        ctx.wow:Advance(5)
        T.equal(ctx.wow.addons.saves, 1)
        ctx:AssertNoErrors()
    end)

    T.it("survives a handler that fails", function()
        local ctx, Link, app = paired()
        Link.onMessage = function()
            error("boom")
        end
        app:Send("\250x")
        ctx.wow:Advance(3)
        T.equal(#ctx:Errors(), 1)
        Link.onMessage = nil
        app:Send("\251y")
        ctx.wow:Advance(3)
        T.equal(#ctx:Errors(), 1)
    end)
end)

T.describe("Link: leaving", function()
    T.it("says goodbye with a closing frame at logout", function()
        local ctx, _, app = paired()
        T.equal(app.closings, 0)
        ctx.wow:Fire("PLAYER_LOGOUT")
        T.equal(app.closings, 1)
        local saves = ctx.wow.addons.saves
        ctx.wow:Advance(30)
        T.equal(ctx.wow.addons.saves, saves, "and writes nothing after it")
        T.falsy(ctx:Module("Link"):Send("x"))
    end)
end)

T.describe("Link: larger deliveries", function()
    local function listen(Link)
        local got = {}
        Link.onMessage = function(text)
            got[#got + 1] = text
        end
        return got
    end

    T.it("loads a delivery through a slot helper and acknowledges it", function()
        local ctx, Link, app = paired()
        local got = listen(Link)
        local message = "\134" .. string.rep("A fairly long list of things. ", 400)
        local serial = app:Bulk(message)
        ctx.wow:Advance(3)
        T.same(got, { message })
        local ack = assert(app:Last(0x06))
        T.same({ App.Unpack(ack, 2, 2), ack:byte(4), ack:byte(5) }, { serial, 1, 127 })
        T.equal(Link:SlotsLeft(), 127)
        T.truthy(ctx.wow.addons.loaded["GuildListeningParty_Slot001"])
        ctx:AssertNoErrors()
    end)

    T.it("uses a fresh slot for every delivery", function()
        local ctx, Link, app = paired()
        local got = listen(Link)
        for index = 1, 3 do
            app:Bulk("\134delivery " .. index)
            ctx.wow:Advance(3)
        end
        T.same(got, { "\134delivery 1", "\134delivery 2", "\134delivery 3" })
        T.equal(Link:SlotsLeft(), 125)
    end)

    T.it("refuses a delivery that is not the one announced", function()
        local cases = {
            { "another serial in the file", { fileSerial = 999 } },
            { "a wrong checksum", { crc = 1 } },
            { "a wrong length", { length = 5 } },
            { "data that is not base64", { data = "not base64!" } },
            { "no data", { data = "" } },
        }
        for _, case in ipairs(cases) do
            local ctx, Link, app = paired()
            local got = listen(Link)
            local serial = app:Bulk("\134payload", case[2])
            ctx.wow:Advance(3)
            T.same(got, {}, case[1])
            local ack = assert(app:Last(0x06), case[1])
            T.same({ App.Unpack(ack, 2, 2), ack:byte(4) }, { serial, 0 }, case[1])
            ctx:AssertNoErrors()
        end
    end)

    T.it("says no when it has no slots", function()
        local ctx, Link, app = paired({ helpers = "noslots" })
        local got = listen(Link)
        T.equal(Link:SlotsLeft(), 0)
        app:Bulk("\134payload")
        ctx.wow:Advance(3)
        T.same(got, {})
        local ack = assert(app:Last(0x06))
        T.same({ ack:byte(4), ack:byte(5) }, { 0, 0 })
    end)

    T.it("runs out of slots after 128 deliveries, until the interface reloads", function()
        local ctx, Link, app = paired()
        local got = listen(Link)
        Link.slotCursor = 127
        app:Bulk("\134last one")
        ctx.wow:Advance(3)
        app:Bulk("\134one too many")
        ctx.wow:Advance(3)
        T.same(got, { "\134last one" })
        T.equal(app:Last(0x06):byte(4), 0)
        T.equal(Link:SlotsLeft(), 0)
    end)

    T.it("ignores the inbox file when nothing was announced", function()
        local ctx, Link = paired()
        local got = listen(Link)
        ctx.env.GuildListeningParty_Inbox(1, App.Base64("\134uninvited"))
        ctx.env.GuildListeningParty_Inbox("x", nil)
        ctx.env.GuildListeningParty_Inbox()
        T.same(got, {})
        ctx:AssertNoErrors()
    end)

    T.it("never treats a delivery as code", function()
        local ctx, Link, app = paired()
        local got = listen(Link)
        local hostile = '\134") end os.exit() --[[ |cffff0000|r'
        app:Bulk(hostile)
        ctx.wow:Advance(3)
        T.same(got, { hostile })
    end)
end)
