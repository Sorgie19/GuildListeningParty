-- A stand-in for the companion app in the offline tests. It plays the app's
-- part of docs/BRIDGE.md on the mocked client's "disk": it reads the addon's
-- lane from the saved addon states and writes its own lane back, exactly as
-- the real app does with AddOns.txt.
--
-- It is written from the contract, not from the addon's code, and shares
-- nothing with Services/Link.lua: when the two agree, that is two readings
-- of the same document agreeing.

local App = {}
App.__index = App

local UP_FIRST, UP_BYTES = 1, 32
local DOWN_FIRST, DOWN_BYTES = 257, 24
local DOWN_CAPACITY = DOWN_BYTES - 8
local MAGIC_UP, MAGIC_UP_CLOSING, MAGIC_DOWN = 0xC5, 0xC6, 0x5C

local floor = math.floor

-- Bitwise exclusive or of two 16-bit numbers.
local function xor16(a, b)
    local result, weight = 0, 1
    for _ = 1, 16 do
        if a % 2 ~= b % 2 then
            result = result + weight
        end
        a, b, weight = floor(a / 2), floor(b / 2), weight * 2
    end
    return result
end

--- CRC-16/CCITT-FALSE, the byte-at-a-time way.
function App.Crc16(text)
    local crc = 0xFFFF
    for index = 1, #text do
        crc = xor16(crc, text:byte(index) * 256)
        for _ = 1, 8 do
            if crc >= 0x8000 then
                crc = xor16((crc * 2) % 0x10000, 0x1021)
            else
                crc = (crc * 2) % 0x10000
            end
        end
    end
    return crc
end

local function helper(index)
    return string.format("GuildListeningParty_Link%03d", index)
end

local function nextSeq(seq)
    return seq % 255 + 1
end

--- The bytes a lane shows on disk.
local function readLane(disk, first, bytes)
    local out = {}
    for index = 0, bytes - 1 do
        local value = 0
        for bit = 0, 7 do
            if disk[helper(first + index * 8 + bit)] ~= false then
                value = value + 2 ^ bit
            end
        end
        out[#out + 1] = string.char(value)
    end
    return table.concat(out)
end

local function writeLane(disk, first, frame)
    for index = 0, #frame - 1 do
        local value = frame:byte(index + 1)
        for bit = 0, 7 do
            disk[helper(first + index * 8 + bit)] = floor(value / 2 ^ bit) % 2 == 1
        end
    end
end

function App.EncodeFrame(length, magic, sid, toSid, seq, ack, payload, first, last)
    payload = payload or ""
    local ctl = #payload + (first and 0x40 or 0) + (last and 0x80 or 0)
    local body = string.char(magic, sid, toSid, seq, ack, ctl) .. payload .. string.rep("\0", length - 8 - #payload)
    local crc = App.Crc16(body)
    return body .. string.char(floor(crc / 256), crc % 256)
end

--- Reads an UP frame. Returns its fields (with `closing`), or nil.
function App.DecodeUp(raw)
    local magic = raw:byte(1)
    if #raw ~= UP_BYTES or (magic ~= MAGIC_UP and magic ~= MAGIC_UP_CLOSING) then
        return nil
    end
    local sid, toSid, seq, ack, ctl = raw:byte(2, 6)
    local size = ctl % 64
    local first, last = floor(ctl / 64) % 2 == 1, ctl >= 128
    if sid == 0 or size > UP_BYTES - 8 or (seq == 0 and (size > 0 or first or last)) then
        return nil
    end
    if App.Crc16(raw:sub(1, UP_BYTES - 2)) ~= raw:byte(UP_BYTES - 1) * 256 + raw:byte(UP_BYTES) then
        return nil
    end
    if raw:sub(7 + size, UP_BYTES - 2) ~= string.rep("\0", UP_BYTES - 8 - size) then
        return nil
    end
    return {
        closing = magic == MAGIC_UP_CLOSING,
        sid = sid,
        toSid = toSid,
        seq = seq,
        ack = ack,
        first = first,
        last = last,
        payload = raw:sub(7, 6 + size),
    }
end

--- An app for the mocked client `wow`. options: sid (default 9), hello
--- (bytes of the HELLO it sends first; false for none), manual (true: it only
--- acts when Step is called, instead of whenever the game saves).
function App.new(wow, options)
    options = options or {}
    local self = setmetatable({
        wow = wow,
        sid = options.sid or 9,
        peerSid = 0,
        peerAck = 0,
        sendSeq = 0,
        recvSeq = 0,
        fragment = nil,
        flight = nil,
        queue = {},
        assembly = nil,
        received = {}, -- complete messages from the addon, oldest first
        frames = 0, -- valid UP frames seen that differed from the one before
        closings = 0,
        writes = 0,
        running = false,
        lastUp = nil,
        serial = 0,
        hello = options.hello,
        onMessage = nil, -- function(bytes): called for every message
    }, App)
    if self.hello == nil then
        -- Protocol 1, app 0.1.0, signed out, sign-in set up.
        self.hello = string.char(0x81, 1, 0, 3, 0, 2) -- app 0.3.0, sign-in set up
    end
    if not options.manual then
        wow.addons.onSaved = function()
            if self.running then
                self:Step()
            end
        end
    end
    return self
end

function App:Start()
    self.running = true
    self:Step()
end

--- The app closes: its last frame stays on disk, as it does in the real world.
function App:Stop()
    self.running = false
end

--- Queues a message for the addon.
function App:Send(message, first)
    if first then
        table.insert(self.queue, 1, message)
    else
        self.queue[#self.queue + 1] = message
    end
    if self.running then
        self:Step()
    end
end

local function meetPeer(self, sid)
    self.peerSid = sid
    self.sendSeq, self.recvSeq, self.peerAck = 0, 0, 0
    self.fragment, self.assembly = nil, nil
    if self.flight then
        table.insert(self.queue, 1, self.flight.message)
        self.flight = nil
    end
    if self.hello then
        table.insert(self.queue, 1, self.hello)
    end
end

local function advance(self)
    if not (self.sendSeq == 0 or self.peerAck == self.sendSeq) or self.peerSid == 0 then
        return
    end
    local flight = self.flight
    if flight and flight.index >= #flight.parts then
        flight, self.flight = nil, nil
    end
    if not flight then
        local message = table.remove(self.queue, 1)
        if not message then
            return
        end
        local parts = {}
        for position = 1, math.max(1, #message), DOWN_CAPACITY do
            parts[#parts + 1] = message:sub(position, position + DOWN_CAPACITY - 1)
        end
        flight = { message = message, parts = parts, index = 0 }
        self.flight = flight
    end
    flight.index = flight.index + 1
    self.fragment = {
        payload = flight.parts[flight.index],
        first = flight.index == 1,
        last = flight.index == #flight.parts,
    }
    self.sendSeq = nextSeq(self.sendSeq)
end

--- One look at the file, as the real app takes when the file changes.
function App:Step()
    local disk = self.wow.addons.disk
    local raw = readLane(disk, UP_FIRST, UP_BYTES)
    local frame = App.DecodeUp(raw)
    if not frame then
        return -- no copy of the addon is running the bridge on this character
    end
    if raw ~= self.lastUp then
        self.lastUp = raw
        self.frames = self.frames + 1
        if frame.closing then
            self.closings = self.closings + 1
        end
        if frame.sid ~= self.peerSid then
            meetPeer(self, frame.sid)
        end
        if frame.toSid == self.sid then
            self.peerAck = frame.ack
            if frame.seq ~= 0 and frame.seq == nextSeq(self.recvSeq) then
                self.recvSeq = frame.seq
                local assembly = self.assembly
                if frame.first then
                    assembly = { parts = {} }
                end
                if assembly then
                    assembly.parts[#assembly.parts + 1] = frame.payload
                    if frame.last then
                        self.assembly = nil
                        local message = table.concat(assembly.parts)
                        self.received[#self.received + 1] = message
                        if self.onMessage then
                            self.onMessage(message)
                        end
                    else
                        self.assembly = assembly
                    end
                end
            end
        end
    end
    advance(self)
    local fragment = self.fragment
    local mine = App.EncodeFrame(
        DOWN_BYTES,
        MAGIC_DOWN,
        self.sid,
        self.peerSid,
        self.sendSeq,
        self.recvSeq,
        fragment and fragment.payload,
        fragment and fragment.first,
        fragment and fragment.last
    )
    if readLane(disk, DOWN_FIRST, DOWN_BYTES) ~= mine then
        writeLane(disk, DOWN_FIRST, mine)
        self.writes = self.writes + 1
    end
end

--- The app restarts: a new session, nothing remembered.
function App:Restart(sid)
    self.sid = sid or (self.sid % 255 + 1)
    self.peerSid, self.peerAck, self.sendSeq, self.recvSeq = 0, 0, 0, 0
    self.fragment, self.flight, self.assembly, self.lastUp = nil, nil, nil, nil
    self.queue = {}
    self.running = true
    self:Step()
end

--- Messages received whose first byte is `messageType`.
function App:Received(messageType)
    local list = {}
    for _, message in ipairs(self.received) do
        if message:byte(1) == messageType then
            list[#list + 1] = message
        end
    end
    return list
end

function App:Last(messageType)
    local list = self:Received(messageType)
    return list[#list]
end

local BASE64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"

function App.Base64(bytes)
    local out = {}
    for position = 1, #bytes, 3 do
        local a, b, c = bytes:byte(position, position + 2)
        local value = a * 65536 + (b or 0) * 256 + (c or 0)
        local chars = {}
        for index = 1, 4 do
            local digit = floor(value / 64 ^ (4 - index)) % 64
            chars[index] = BASE64:sub(digit + 1, digit + 1)
        end
        if not b then
            chars[3], chars[4] = "=", "="
        elseif not c then
            chars[4] = "="
        end
        out[#out + 1] = table.concat(chars)
    end
    return table.concat(out)
end

local function pack(value, size)
    local bytes = {}
    for index = size, 1, -1 do
        bytes[index] = string.char(value % 256)
        value = floor(value / 256)
    end
    return table.concat(bytes)
end
App.Pack = pack

function App.Unpack(text, position, size)
    local value = 0
    for index = position, position + size - 1 do
        value = value * 256 + text:byte(index)
    end
    return value
end

--- Hands `message` to the addon the bulk way (docs/BRIDGE.md, section 6):
--- writes the inbox file and announces it. `tamper` can change what the
--- announcement or the file says, to test what the addon refuses.
function App:Bulk(message, tamper)
    tamper = tamper or {}
    self.serial = self.serial % 65535 + 1
    self.wow.addons.inbox = {
        serial = tamper.fileSerial or self.serial,
        data = tamper.data or App.Base64(message),
    }
    local crc = tamper.crc or App.Crc16(message)
    self:Send(string.char(0x84) .. pack(self.serial, 2) .. pack(tamper.length or #message, 3) .. pack(crc, 2))
    return self.serial
end

--- Reads a STATE message from the addon into a table.
function App.ReadState(message)
    local flags, volume = message:byte(2), message:byte(3)
    local state = { muted = floor(flags / 4) % 2 == 1, volume = volume }
    local position = 4
    local function slot()
        local value = {
            track = App.Unpack(message, position, 6),
            startAtMs = App.Unpack(message, position + 6, 6),
            durationS = App.Unpack(message, position + 12, 3),
            offsetS = App.Unpack(message, position + 15, 3),
        }
        position = position + 18
        return value
    end
    if flags % 2 == 1 then
        state.current = slot()
    end
    if floor(flags / 2) % 2 == 1 then
        state.next = slot()
    end
    return state
end

return App
