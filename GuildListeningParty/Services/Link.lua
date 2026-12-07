-- Guild Listening Party: the link to the companion app.
--
-- The addon cannot reach anything outside the game. What it can do is switch
-- addons on and off and have the game save that list to disk at once, and
-- have the game read the list from disk again. The companion app reads and
-- writes the same file. So the addon ships with several hundred empty helper
-- addons, each one bit, and this file sends and receives small frames of
-- bytes through them.
--
-- docs/BRIDGE.md is the contract and explains every rule below. This file
-- only moves messages: what they mean is Modules/Companion.lua's business.
--
-- Nothing received is ever evaluated as code. The one file the game runs for
-- the app (section 6 of the contract) is a single fixed line that hands this
-- file a number and a base64 string.

local _, ns = ...

local Compat = ns.Compat
local Constants = ns.Constants
local Util = ns.Util

local LINK = Constants.LINK

local Link = ns:NewModule("Link")

local byte, char, floor = string.byte, string.char, math.floor

local UP_CAPACITY = LINK.UP_BYTES - LINK.HEADER_BYTES - LINK.CRC_BYTES
local MAX_BULK_BYTES = 262144
local WAKE_DELAY = 0.02

-------------------------------------------------------------------------------
-- Bytes
-------------------------------------------------------------------------------

--- Flips the bit of `value` that is worth `power`.
local function flip(value, power)
    if floor(value / power) % 2 == 1 then
        return value - power
    end
    return value + power
end

--- CRC-16/CCITT-FALSE of a string of bytes (polynomial 0x1021, start
--- 0xFFFF). Done with plain arithmetic: the game's Lua has no bit operators.
function Link.Crc16(text)
    local crc = 65535
    for index = 1, #text do
        local value = byte(text, index)
        local weight = 128
        for _ = 1, 8 do
            local incoming = floor(value / weight) % 2
            local top = floor(crc / 32768)
            crc = (crc * 2) % 65536
            if top ~= incoming then
                crc = flip(flip(flip(crc, 4096), 32), 1)
            end
            weight = weight / 2
        end
    end
    return crc
end

--- A whole number as `size` bytes, high byte first.
function Link.Pack(value, size)
    local bytes = {}
    for index = size, 1, -1 do
        bytes[index] = char(value % 256)
        value = floor(value / 256)
    end
    return table.concat(bytes)
end

--- The whole number in `size` bytes of `text` from `position`, or nil when
--- the text is too short.
function Link.Unpack(text, position, size)
    if #text < position + size - 1 then
        return nil
    end
    local value = 0
    for index = position, position + size - 1 do
        value = value * 256 + byte(text, index)
    end
    return value
end

--- Builds a frame of `length` bytes.
function Link.EncodeFrame(length, magic, sid, toSid, seq, ack, payload, first, last)
    payload = payload or ""
    local capacity = length - LINK.HEADER_BYTES - LINK.CRC_BYTES
    local ctl = #payload + (first and 64 or 0) + (last and 128 or 0)
    local body = char(magic, sid, toSid, seq, ack, ctl) .. payload .. string.rep("\0", capacity - #payload)
    local crc = Link.Crc16(body)
    return body .. char(floor(crc / 256), crc % 256)
end

--- Reads a frame of `length` bytes that must carry `magic`. Returns its
--- fields, or nil for anything that is not a valid frame.
function Link.DecodeFrame(raw, length, magic)
    if type(raw) ~= "string" or #raw ~= length or byte(raw, 1) ~= magic then
        return nil
    end
    local sid, toSid, seq, ack, ctl = byte(raw, 2, 6)
    if sid == 0 then
        return nil
    end
    local capacity = length - LINK.HEADER_BYTES - LINK.CRC_BYTES
    local size = ctl % 64
    local first = floor(ctl / 64) % 2 == 1
    local last = ctl >= 128
    if size > capacity or (seq == 0 and (size > 0 or first or last)) then
        return nil
    end
    local body = raw:sub(1, length - LINK.CRC_BYTES)
    if Link.Crc16(body) ~= byte(raw, length - 1) * 256 + byte(raw, length) then
        return nil
    end
    local start = LINK.HEADER_BYTES + 1
    if raw:sub(start + size, length - LINK.CRC_BYTES) ~= string.rep("\0", capacity - size) then
        return nil
    end
    return {
        sid = sid,
        toSid = toSid,
        seq = seq,
        ack = ack,
        first = first,
        last = last,
        payload = raw:sub(start, start + size - 1),
    }
end

local function nextSeq(seq)
    return seq % 255 + 1
end

-------------------------------------------------------------------------------
-- Helpers: one bit each
-------------------------------------------------------------------------------

local helperNames = {}

local function helperName(index)
    local name = helperNames[index]
    if not name then
        name = string.format(LINK.HELPER_FORMAT, index)
        helperNames[index] = name
    end
    return name
end

--- The bytes a lane shows, or nil when the client would not say for some
--- helper.
local function readLane(firstHelper, bytes, guid)
    local out = {}
    local helper = firstHelper
    for index = 1, bytes do
        local value, weight = 0, 1
        for _ = 1, 8 do
            local on = Compat.IsAddOnSwitchedOn(helperName(helper), guid)
            if on == nil then
                return nil
            end
            if on then
                value = value + weight
            end
            weight = weight * 2
            helper = helper + 1
        end
        out[index] = char(value)
    end
    return table.concat(out)
end

--- Makes a lane show `frame`. Returns true when a helper had to change, and
--- nil when the client would not say how a helper stands.
local function writeLane(firstHelper, frame, guid)
    local changed = false
    local helper = firstHelper
    for index = 1, #frame do
        local value = byte(frame, index)
        for _ = 1, 8 do
            local name = helperName(helper)
            local want = value % 2 == 1
            local have = Compat.IsAddOnSwitchedOn(name, guid)
            if have == nil then
                return nil
            end
            if have ~= want then
                Compat.SwitchAddOn(name, guid, want)
                changed = true
            end
            value = floor(value / 2)
            helper = helper + 1
        end
    end
    return changed
end

-------------------------------------------------------------------------------
-- Lifecycle
-------------------------------------------------------------------------------

local function newSid(avoid)
    local sid = floor(Compat.Random() * 255) + 1
    if sid > 255 then
        sid = 255
    end
    if sid == avoid then
        sid = sid % 255 + 1
    end
    return sid
end

function Link:Initialize()
    self.available = false -- the client and the helpers allow a link at all
    self.reason = "disabled" -- why not, for /glp status
    self.closed = false -- logged out: nothing more is read or written
    self.guid = nil
    self.sid = newSid()
    self.peerSid = 0 -- the app's session, as last seen
    self.peerAck = 0 -- the last of our fragments the app said it has
    self.peerChangedAt = nil -- when the app's frame last changed
    self.sendSeq = 0 -- the fragment in our frame
    self.recvSeq = 0 -- the last fragment taken from the app
    self.fragment = nil -- { payload, first, last }: what our frame carries
    self.flight = nil -- { entry, parts, index }: the message being sent
    self.queue = {} -- { message = string or function, key = string or nil }
    self.assembly = nil -- { parts, size }: the message being received
    self.sentAt = nil -- when the unacknowledged fragment went into the frame
    self.lastDown = nil -- the app's lane as last read
    self.baselined = false -- the lane has been read once this session
    self.startedAt = nil
    self.busyUntil = 0
    self.lastRestartAt = nil
    self.generation = 0 -- cancels the older pump timer
    self.slotCursor = 0 -- slot helpers used in this interface session
    self.slots = 0 -- slot helpers there are
    self.expecting = nil -- { serial, length, crc }: the delivery being loaded
    self.delivered = nil -- its bytes, once the game has run the inbox file
    -- Set by Modules/Companion.lua.
    self.onMessage = nil -- function(bytes)
    self.onSession = nil -- function(): a HELLO is due (new session, new app)
    self.stats = { saves = 0, reads = 0, sent = 0, received = 0, restarts = 0, peers = 0, bulk = 0, bulkFailed = 0 }
end

local function scheduler()
    return ns:GetModule("Scheduler")
end

--- True while the app's frame has changed lately: it is running.
function Link:IsPeerAlive()
    local changed = self.peerChangedAt
    return changed ~= nil and Compat.Uptime() - changed < LINK.PEER_TIMEOUT
end

local function pace(self, now)
    local alive = self:IsPeerAlive()
    if alive then
        local unacknowledged = self.sendSeq ~= 0 and self.peerAck ~= self.sendSeq
        if unacknowledged or self.assembly or #self.queue > 0 or now < self.busyUntil then
            return LINK.PACE_BUSY
        end
        return LINK.PACE_IDLE
    end
    if self.startedAt and now - self.startedAt < LINK.LOGIN_WINDOW then
        return LINK.PACE_LOGIN
    end
    return LINK.PACE_SEARCH
end

local function schedule(self, delay)
    self.generation = self.generation + 1
    local generation = self.generation
    scheduler():After(delay, function()
        if self.generation ~= generation or self.closed or not self.available then
            return
        end
        self:Pump()
        if self.generation == generation then
            schedule(self, pace(self, Compat.Uptime()))
        end
    end)
end

function Link:Enable()
    if not Compat.CanSwitchAddOns() then
        self.reason = "client"
        return
    end
    local first, last = helperName(LINK.UP_FIRST), helperName(LINK.DOWN_FIRST + LINK.DOWN_BYTES * 8 - 1)
    if not Compat.AddOnExists(first) or not Compat.AddOnExists(last) then
        -- The helper addons are installed by the companion app.
        self.reason = "helpers"
        return
    end
    self.available = true
    self.reason = nil
    self.startedAt = Compat.Uptime()
    if Compat.AddOnExists(string.format(LINK.SLOT_FORMAT, LINK.SLOTS)) then
        self.slots = LINK.SLOTS
    end
    if self.onSession then
        self.onSession()
    end
    schedule(self, WAKE_DELAY)
end

function Link:IsAvailable()
    return self.available
end

function Link:GetReason()
    return self.reason
end

--- Slot helpers still unused in this interface session.
function Link:SlotsLeft()
    return math.max(0, self.slots - self.slotCursor)
end

-------------------------------------------------------------------------------
-- Sending
-------------------------------------------------------------------------------

--- Looks at the lane again soon rather than at the next regular time.
function Link:Wake()
    if self.available and not self.closed then
        self.busyUntil = Compat.Uptime() + LINK.BUSY_LINGER
        schedule(self, WAKE_DELAY)
    end
end

--- Queues a message: a string of bytes, or a function that returns one when
--- the message is put into the frame (for a time stamp; it must then fit one
--- frame). A waiting message with the same `key` is replaced. With `first`
--- it goes ahead of everything waiting. Returns false when there is no link.
function Link:Send(message, key, first)
    if not self.available or self.closed then
        return false
    end
    local entry = { message = message, key = key }
    if key then
        for index, waiting in ipairs(self.queue) do
            if waiting.key == key then
                if first then
                    table.remove(self.queue, index)
                    break
                end
                self.queue[index] = entry
                self:Wake()
                return true
            end
        end
    end
    if first then
        table.insert(self.queue, 1, entry)
    else
        self.queue[#self.queue + 1] = entry
    end
    self:Wake()
    return true
end

--- Forgets every waiting message with this key.
function Link:Unsend(key)
    for index = #self.queue, 1, -1 do
        if self.queue[index].key == key then
            table.remove(self.queue, index)
        end
    end
end

--- Cuts a message into the pieces that fit one frame each.
local function cut(text)
    local parts = {}
    if text == "" then
        return { "" }
    end
    for position = 1, #text, UP_CAPACITY do
        parts[#parts + 1] = text:sub(position, position + UP_CAPACITY - 1)
    end
    return parts
end

--- Starts over as a new session of our own: the app then drops what it had
--- half received from us, and so do we from it.
local function restart(self, now)
    self.sid = newSid(self.sid)
    self.sendSeq, self.recvSeq, self.peerAck = 0, 0, 0
    self.fragment, self.assembly, self.sentAt = nil, nil, nil
    if self.flight then
        table.insert(self.queue, 1, self.flight.entry)
        self.flight = nil
    end
    self.lastRestartAt = now
    self.stats.restarts = self.stats.restarts + 1
    if self.onSession then
        self.onSession()
    end
end

--- Puts the next fragment into our frame when the one in it has arrived,
--- and notices a link that has stopped moving.
local function advance(self, now)
    local arrived = self.sendSeq == 0 or self.peerAck == self.sendSeq
    if not arrived then
        local stuck = self.sentAt and now - self.sentAt >= LINK.STALL
        local peerMoving = self.peerChangedAt and now - self.peerChangedAt < LINK.STALL
        local rested = not self.lastRestartAt or now - self.lastRestartAt >= LINK.STALL
        if stuck and peerMoving and rested then
            restart(self, now)
        end
        return
    end
    self.sentAt = nil
    if self.peerSid == 0 then
        return -- nobody to send to yet
    end
    local flight = self.flight
    if flight and flight.index >= #flight.parts then
        flight = nil
        self.flight = nil
        self.stats.sent = self.stats.sent + 1
    end
    if not flight then
        local entry = table.remove(self.queue, 1)
        if not entry then
            return
        end
        local text = entry.message
        if type(text) == "function" then
            text = text()
        end
        if type(text) ~= "string" or #text > LINK.MAX_MESSAGE_BYTES then
            ns.Logger:Error("dropped a message the link cannot carry")
            return
        end
        flight = { entry = entry, parts = cut(text), index = 0 }
        self.flight = flight
    end
    flight.index = flight.index + 1
    self.fragment = {
        payload = flight.parts[flight.index],
        first = flight.index == 1,
        last = flight.index == #flight.parts,
    }
    self.sendSeq = nextSeq(self.sendSeq)
    self.sentAt = now
    self.busyUntil = now + LINK.BUSY_LINGER
end

--- Makes the helpers show our frame, and saves when one had to change.
local function publish(self, guid, magic)
    local fragment = self.fragment
    local frame = Link.EncodeFrame(
        LINK.UP_BYTES,
        magic or LINK.MAGIC_UP,
        self.sid,
        self.peerSid,
        self.sendSeq,
        self.recvSeq,
        fragment and fragment.payload,
        fragment and fragment.first,
        fragment and fragment.last
    )
    if writeLane(LINK.UP_FIRST, frame, guid) then
        Compat.SaveAddOnStates()
        self.stats.saves = self.stats.saves + 1
    end
end

-------------------------------------------------------------------------------
-- Receiving
-------------------------------------------------------------------------------

local function deliver(self, text)
    self.stats.received = self.stats.received + 1
    if byte(text, 1) == Constants.LINK_MSG.APP_BULK then
        self:OnBulk(text)
        return
    end
    local handler = self.onMessage
    if handler then
        local ok, err = pcall(handler, text)
        if not ok then
            ns.Logger:Error("a message from the companion app failed: %s", tostring(err))
        end
    end
end

--- The app turned out to be a new one (it restarted, or it is the first one
--- seen): nothing half sent or half received survives.
local function meetPeer(self, sid)
    self.peerSid = sid
    self.sendSeq, self.recvSeq, self.peerAck = 0, 0, 0
    self.fragment, self.assembly, self.sentAt = nil, nil, nil
    if self.flight then
        table.insert(self.queue, 1, self.flight.entry)
        self.flight = nil
    end
    self.stats.peers = self.stats.peers + 1
    if self.onSession then
        self.onSession()
    end
end

local function receive(self, frame, now)
    if frame.sid ~= self.peerSid then
        meetPeer(self, frame.sid)
    end
    if frame.toSid ~= self.sid then
        return -- the app does not know this session yet; our frame tells it
    end
    self.peerAck = frame.ack
    if frame.seq == 0 or frame.seq ~= nextSeq(self.recvSeq) then
        return -- nothing new: no fragment, a repeat, or out of step
    end
    self.recvSeq = frame.seq
    self.busyUntil = now + LINK.BUSY_LINGER
    local assembly = self.assembly
    if frame.first then
        assembly = { parts = {}, size = 0 }
    elseif not assembly then
        return -- the middle of a message whose start we never had
    end
    assembly.parts[#assembly.parts + 1] = frame.payload
    assembly.size = assembly.size + #frame.payload
    if assembly.size > LINK.MAX_MESSAGE_BYTES then
        self.assembly = nil
        return
    end
    if frame.last then
        self.assembly = nil
        deliver(self, table.concat(assembly.parts))
    else
        self.assembly = assembly
    end
end

--- One look at the app's lane, and one write of ours when it is due.
function Link:Pump()
    if not self.available or self.closed then
        return
    end
    if Compat.IsAddOnListOpen() then
        return -- the player is ticking addons: leave their list alone
    end
    local guid = self.guid or Compat.GetPlayerGUID()
    if not guid then
        return
    end
    self.guid = guid
    Compat.RereadAddOnStates()
    self.stats.reads = self.stats.reads + 1
    local now = Compat.Uptime()
    local raw = readLane(LINK.DOWN_FIRST, LINK.DOWN_BYTES, guid)
    if raw and raw ~= self.lastDown then
        self.lastDown = raw
        local frame = Link.DecodeFrame(raw, LINK.DOWN_BYTES, LINK.MAGIC_DOWN)
        if frame then
            -- What the lane held when we first looked may be left over from
            -- an app that has since closed: it only counts as alive once its
            -- frame changes.
            if self.baselined then
                self.peerChangedAt = now
            end
            receive(self, frame, now)
        end
    end
    self.baselined = true
    advance(self, now)
    publish(self, guid)
end

-------------------------------------------------------------------------------
-- Larger deliveries (docs/BRIDGE.md, section 6)
-------------------------------------------------------------------------------

--- The app announced a delivery waiting in the inbox file: load the next
--- unused slot helper, which makes the game run that file, and say how it
--- went.
function Link:OnBulk(text)
    local MSG = Constants.LINK_MSG
    local serial, length, crc = Link.Unpack(text, 2, 2), Link.Unpack(text, 4, 3), Link.Unpack(text, 7, 2)
    if not serial or not length or not crc then
        return
    end
    local ok = false
    if self:SlotsLeft() > 0 and length <= MAX_BULK_BYTES then
        self.slotCursor = self.slotCursor + 1
        self.expecting = { serial = serial, length = length, crc = crc }
        self.delivered = nil
        Compat.LoadAddOn(string.format(LINK.SLOT_FORMAT, self.slotCursor))
        self.expecting = nil
        ok = self.delivered ~= nil
    end
    local delivered = self.delivered
    self.delivered = nil
    if ok then
        self.stats.bulk = self.stats.bulk + 1
    else
        self.stats.bulkFailed = self.stats.bulkFailed + 1
    end
    self:Send(char(MSG.BULKACK) .. Link.Pack(serial, 2) .. char(ok and 1 or 0, self:SlotsLeft()))
    if ok and byte(delivered, 1) ~= MSG.APP_BULK then
        deliver(self, delivered)
    end
end

--- Called by the inbox file while a slot helper loads. Anything that is not
--- exactly the delivery being waited for is ignored.
function Link:OnInbox(serial, data)
    local expecting = self.expecting
    if not expecting or serial ~= expecting.serial or type(data) ~= "string" then
        return
    end
    if #data > MAX_BULK_BYTES * 2 then
        return
    end
    local bytes = Util.DecodeBase64(data)
    if not bytes or #bytes ~= expecting.length or #bytes < 1 or Link.Crc16(bytes) ~= expecting.crc then
        return
    end
    self.delivered = bytes
end

-- The inbox file is one fixed line that calls this with a number and a
-- string; see docs/BRIDGE.md, section 6.
function _G.GuildListeningParty_Inbox(serial, data)
    if ns.Bootstrap and ns.Bootstrap.ready then
        pcall(Link.OnInbox, Link, serial, data)
    end
end

-------------------------------------------------------------------------------
-- Leaving
-------------------------------------------------------------------------------

--- Logout or reload: one last frame that says so, straight out, because no
--- timer will run again.
function Link:Shutdown()
    if not self.available or self.closed then
        return
    end
    self.closed = true
    self.generation = self.generation + 1
    local guid = self.guid or Compat.GetPlayerGUID()
    if guid and not Compat.IsAddOnListOpen() then
        publish(self, guid, LINK.MAGIC_UP_CLOSING)
    end
end

function Link:GetStats()
    return self.stats
end
