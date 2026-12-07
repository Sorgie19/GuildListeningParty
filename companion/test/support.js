'use strict';

// Shared by the tests: temporary folders, a clock that is moved by hand, and
// a stand-in for the game side of the bridge.

const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { UP, DOWN, decodeFrame, crc16 } = require('../src/main/frame');
const { Endpoint } = require('../src/main/arq');
const { parseLanes, replaceUp, linkName, INBOX_FOLDER, INBOX_FILE } = require('../src/main/addons-file');
const { encodeUp, decodeDown } = require('../src/main/messages');

function tempDir(label) {
  return fs.mkdtempSync(path.join(os.tmpdir(), `glp-${label}-`));
}

function removeDir(dir) {
  fs.rmSync(dir, { recursive: true, force: true });
}

/** A clock that only moves when told to. */
function manualClock(start = 1000) {
  let now = start;
  const clock = () => now;
  clock.advance = (ms) => {
    now += ms;
    return now;
  };
  clock.set = (value) => {
    now = value;
  };
  return clock;
}

/** A random source that hands out the given session numbers, then counts on. */
function sids(...numbers) {
  let index = 0;
  let last = numbers[numbers.length - 1] || 1;
  return () => {
    const sid = index < numbers.length ? numbers[index++] : (last = (last % 255) + 1);
    return (sid - 1) / 255 + 0.0001;
  };
}

function sleep(ms) {
  return new Promise((resolve) => setTimeout(resolve, ms));
}

/** A game folder with one character's state file. Returns the paths. */
function makeGame(root, options = {}) {
  const character = path.join(root, 'WTF', 'Account', options.account || 'ACCOUNT1', options.realm || '91', options.character || 'Tester');
  fs.mkdirSync(character, { recursive: true });
  const stateFile = path.join(character, 'AddOns.txt');
  const newline = options.newline || '\r\n';
  const lines = options.lines || ['AtlasLootClassic: enabled', 'Questie: disabled', 'WispAI_B001: enabled'];
  fs.writeFileSync(stateFile, lines.join(newline) + newline, 'latin1');
  const inboxDir = path.join(root, 'Interface', 'AddOns', INBOX_FOLDER);
  fs.mkdirSync(inboxDir, { recursive: true });
  const inboxFile = path.join(inboxDir, INBOX_FILE);
  fs.writeFileSync(inboxFile, 'local receive = GuildListeningParty_Inbox if receive then receive(0, "") end\n', 'latin1');
  return { root, stateFile, inboxFile };
}

/**
 * The game's side of the bridge, for tests. It keeps what the game keeps: a
 * copy of the addon list in memory. reset() reads the file into it (the
 * game's "read the list again"), save() writes it out whole (which is what
 * overwrites a line the app changed meanwhile).
 */
class FakeAddon {
  constructor(game, options = {}) {
    this.game = game;
    this.now = options.now || (() => Date.now());
    this.random = options.random || Math.random;
    this.slotsLeft = options.slotsLeft === undefined ? 128 : options.slotsLeft;
    this.version = options.version || { major: 0, minor: 2, patch: 0 };
    this.received = []; // decoded messages from the app
    this.memory = fs.readFileSync(game.stateFile, 'latin1');
    this.inboxSerialSeen = 0;
    this.pendingBulk = null;
    this.saves = 0;
    this._newSession(options.sid);
  }

  _newSession(sid) {
    this.endpoint = new Endpoint({
      sendLane: UP,
      recvLane: DOWN,
      now: this.now,
      random: this.random,
      sid,
      hello: () => encodeUp.hello({ ...this.version, slotsLeft: this.slotsLeft, calibrated: true }),
    });
  }

  /** A new interface session (a reload): a new session number, nothing remembered. */
  reload(sid) {
    this.received = [];
    this._newSession(sid);
  }

  reset() {
    this.memory = fs.readFileSync(this.game.stateFile, 'latin1');
  }

  save() {
    fs.writeFileSync(this.game.stateFile, this.memory, 'latin1');
    this.saves += 1;
  }

  send(bytes, options) {
    this.endpoint.send(bytes, options);
  }

  _loadSlot(bulk) {
    // What loading a slot helper does: the game runs Inbox.lua as it is now.
    const text = fs.readFileSync(this.game.inboxFile, 'latin1');
    const match = /receive\((\d+), "([A-Za-z0-9+/=]*)"\)/.exec(text);
    this.slotsLeft -= 1;
    if (!match || Number(match[1]) !== bulk.serial) {
      return null;
    }
    const data = Buffer.from(match[2], 'base64');
    if (data.length !== bulk.length || crc16(data) !== bulk.crc) {
      return null;
    }
    return data;
  }

  _handle(bytes) {
    const message = decodeDown(bytes);
    if (!message) {
      return;
    }
    if (message.type === 'BULK') {
      const data = this.slotsLeft > 0 ? this._loadSlot(message) : null;
      this.send(encodeUp.bulkAck({ serial: message.serial, ok: data !== null, slotsLeft: Math.max(0, this.slotsLeft) }));
      if (data) {
        this._handle(data);
      }
      return;
    }
    this.received.push(message);
  }

  /** One turn of the addon's timer: read again, handle, write when needed. */
  pump() {
    this.reset();
    const lanes = parseLanes(this.memory);
    const frame = decodeFrame(DOWN, lanes.down);
    if (frame) {
      const changed = !this.lastDown || !lanes.down.equals(this.lastDown);
      this.lastDown = lanes.down;
      for (const message of this.endpoint.receive(frame, changed).messages) {
        this._handle(message);
      }
    }
    const mine = this.endpoint.frame();
    if (!mine.equals(parseLanes(this.memory).up)) {
      this.memory = replaceUp(this.memory, mine);
      this.save();
    }
  }

  /** The last frame of a session (logout or reload). */
  close() {
    const frame = Buffer.from(this.endpoint.frame());
    frame[0] = UP.closingMagic;
    frame.writeUInt16BE(crc16(frame.subarray(0, UP.length - 2)), UP.length - 2);
    this.memory = replaceUp(this.memory, frame);
    this.save();
  }

  messages(type) {
    return this.received.filter((message) => message.type === type);
  }
}

/** Runs `step` until `done()` or the time is up. */
async function until(done, step, timeoutMs = 4000, pauseMs = 5) {
  const deadline = Date.now() + timeoutMs;
  while (Date.now() < deadline) {
    if (await done()) {
      return true;
    }
    if (step) {
      await step();
    }
    await sleep(pauseMs);
  }
  return Boolean(await done());
}

module.exports = { tempDir, removeDir, manualClock, sids, sleep, makeGame, FakeAddon, until, linkName };
