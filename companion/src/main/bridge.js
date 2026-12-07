'use strict';

// The app's end of the bridge: finds the state files, watches them, keeps
// one link per file and rewrites a file when its DOWN lane is not our frame
// (docs/BRIDGE.md, sections 1, 3, 5 and 6). File access and time are passed
// in, so the tests run it against a temporary folder.

const { EventEmitter } = require('node:events');
const path = require('node:path');
const { UP, DOWN, decodeFrame } = require('./frame');
const { Endpoint } = require('./arq');
const { RealmClock } = require('./clock');
const { BulkSender } = require('./bulk');
const { isComplete, parseLanes, replaceDown, INBOX_FOLDER, INBOX_FILE } = require('./addons-file');

const STATE_FILE = /^addons\.txt$/i;
const POLL_MS = 250;
const RESCAN_MS = 10000;
const CLOSING_GRACE_MS = 20000;
const STALE_MS = 120000;
const RETRY_CODES = new Set(['EPERM', 'EBUSY', 'EACCES']);
const MAX_STATE_FILE_BYTES = 4 * 1024 * 1024;

function defaultFs() {
  const fs = require('node:fs');
  const fsp = require('node:fs/promises');
  return {
    readFile: (file) => fsp.readFile(file),
    writeFile: (file, data) => fsp.writeFile(file, data),
    rename: (from, to) => fsp.rename(from, to),
    unlink: (file) => fsp.unlink(file),
    readdir: (dir) => fsp.readdir(dir, { withFileTypes: true }),
    stat: (file) => fsp.stat(file),
    watch: (dir, listener) => fs.watch(dir, listener),
  };
}

class Link {
  constructor(bridge, file, endpoint) {
    this.bridge = bridge;
    this.file = file;
    this.endpoint = endpoint;
    this.clock = new RealmClock();
    this.lastUp = null; // the UP lane as last read
    this.lastUpChangeAt = null; // when it last changed while we watched
    this.createdAt = bridge.now();
    // new: found with a valid frame, not seen changing yet. live: the addon
    // is writing. closing: it said goodbye. down: gone; nothing is written.
    this.state = 'new';
    this.closingAt = null;
    this.slotsLeft = 0;
    this.addonVersion = null;
    this.data = {}; // for whoever uses the bridge
  }

  /** Queues a message for the addon (see Endpoint.send). */
  send(bytes, options) {
    this.endpoint.send(bytes, options);
    this.bridge.kick(this.file);
  }

  /**
   * Sends a message that may be long: by bulk when that suits, else through
   * the lane by calling `fallback` (default: the message itself, which then
   * has to fit 4,096 bytes).
   */
  sendLarge(bytes, fallback) {
    const message = Buffer.from(bytes);
    return this.bridge.bulk.deliver(this, message, fallback || (() => this.send(message)));
  }

  get alive() {
    return this.state === 'live' || this.state === 'closing';
  }
}

class Bridge extends EventEmitter {
  /**
   * options:
   *   gameDir   the game folder (the one holding WTF and Interface)
   *   hello     (link) => Buffer: the HELLO sent first in every session
   *   fs, now, random, timers   injected for tests
   *   pollMs    how often each file is looked at
   */
  constructor(options) {
    super();
    this.gameDir = options.gameDir;
    this.accountDir = path.join(this.gameDir, 'WTF', 'Account');
    this.fs = options.fs || defaultFs();
    this.now = options.now || (() => Number(process.hrtime.bigint() / 1000000n));
    this.random = options.random || Math.random;
    this.timers = options.timers || { setTimeout, clearTimeout, setInterval, clearInterval };
    this.pollMs = options.pollMs || POLL_MS;
    this.hello = options.hello || null;
    this.bulk = new BulkSender({
      inboxFile: path.join(this.gameDir, 'Interface', 'AddOns', INBOX_FOLDER, INBOX_FILE),
      fs: this.fs,
      timers: this.timers,
    });
    this.links = new Map(); // file -> Link
    this.files = new Map(); // file -> { signature } for every state file found
    this.watchers = new Map(); // directory -> watcher
    this.work = new Map(); // file -> { running, again }
    this.retries = new Map(); // file -> timer
    this.active = null;
    this.started = false;
    this.stopped = false;
    this.pollTimer = null;
    this.lastScanAt = null;
    this.stats = { writes: 0, collisions: 0, reads: 0 };
  }

  // -------------------------------------------------------------------------
  // Finding and watching the files
  // -------------------------------------------------------------------------

  /** Every <account>/<realm>/<character>/AddOns.txt under WTF/Account. */
  async _findFiles() {
    const found = [];
    const list = async (dir) => {
      try {
        return await this.fs.readdir(dir);
      } catch {
        return [];
      }
    };
    for (const account of await list(this.accountDir)) {
      if (!account.isDirectory()) {
        continue;
      }
      const accountDir = path.join(this.accountDir, account.name);
      for (const realm of await list(accountDir)) {
        if (!realm.isDirectory()) {
          continue;
        }
        const realmDir = path.join(accountDir, realm.name);
        for (const character of await list(realmDir)) {
          if (!character.isDirectory()) {
            continue;
          }
          const characterDir = path.join(realmDir, character.name);
          for (const entry of await list(characterDir)) {
            if (entry.isFile() && STATE_FILE.test(entry.name)) {
              found.push(path.join(characterDir, entry.name));
            }
          }
        }
      }
    }
    return found;
  }

  _watch(file) {
    const dir = path.dirname(file);
    if (this.watchers.has(dir) || this.stopped) {
      return;
    }
    try {
      const watcher = this.fs.watch(dir, (_event, name) => {
        if (!name || STATE_FILE.test(String(name))) {
          this.kick(file);
        }
      });
      if (watcher && typeof watcher.on === 'function') {
        watcher.on('error', () => {
          // The folder went away or cannot be watched: the poll still sees changes.
          try {
            watcher.close();
          } catch {
            // already closed
          }
          this.watchers.delete(dir);
        });
      }
      this.watchers.set(dir, watcher);
    } catch {
      // Watching only makes it quicker.
    }
  }

  async _scan() {
    this.lastScanAt = this.now();
    const found = await this._findFiles();
    for (const file of found) {
      if (!this.files.has(file)) {
        this.files.set(file, { signature: null });
        this._watch(file);
        this.kick(file);
      }
    }
  }

  async start() {
    if (this.started) {
      return;
    }
    this.started = true;
    await this._scan();
    await this.settle();
    this.pollTimer = this.timers.setInterval(() => {
      this._poll().catch((error) => this.emit('error', error));
    }, this.pollMs);
  }

  async stop() {
    this.stopped = true;
    if (this.pollTimer) {
      this.timers.clearInterval(this.pollTimer);
      this.pollTimer = null;
    }
    for (const timer of this.retries.values()) {
      this.timers.clearTimeout(timer);
    }
    this.retries.clear();
    for (const watcher of this.watchers.values()) {
      try {
        watcher.close();
      } catch {
        // already closed
      }
    }
    this.watchers.clear();
    await this.settle();
  }

  /** Resolves when no file is being worked on. */
  async settle() {
    for (;;) {
      const running = [...this.work.values()].map((entry) => entry.running).filter(Boolean);
      if (running.length === 0) {
        return;
      }
      await Promise.allSettled(running);
    }
  }

  // -------------------------------------------------------------------------
  // Timers
  // -------------------------------------------------------------------------

  async _poll() {
    if (this.stopped) {
      return;
    }
    const now = this.now();
    if (this.lastScanAt === null || now - this.lastScanAt >= RESCAN_MS) {
      await this._scan();
    }
    for (const [file, known] of this.files) {
      let signature = null;
      try {
        const stat = await this.fs.stat(file);
        signature = `${stat.mtimeMs}:${stat.size}:${stat.ino}`;
      } catch {
        signature = 'missing';
      }
      if (signature !== known.signature) {
        this.kick(file);
      }
    }
    for (const link of this.links.values()) {
      if (link.state === 'closing' && now - link.closingAt >= CLOSING_GRACE_MS) {
        this._down(link, 'closed');
      } else if (
        (link.state === 'live' || link.state === 'new') &&
        now - (link.lastUpChangeAt === null ? link.createdAt : link.lastUpChangeAt) >= STALE_MS
      ) {
        this._down(link, 'stale');
      } else if (link.state === 'live' && link.endpoint.tick()) {
        this.kick(link.file); // stalled: a new session number to write
      }
    }
    this._chooseActive();
  }

  _down(link, reason) {
    if (link.state === 'down') {
      return;
    }
    const wasAlive = link.alive;
    link.state = 'down';
    this.bulk.onLinkDown(link);
    if (wasAlive) {
      this.emit('down', link, reason);
    }
    this._chooseActive();
  }

  /** The link whose UP frame changed most recently is the one that is played. */
  _chooseActive() {
    let best = null;
    for (const link of this.links.values()) {
      if (link.alive && link.lastUpChangeAt !== null && (!best || link.lastUpChangeAt > best.lastUpChangeAt)) {
        best = link;
      }
    }
    if (best !== this.active) {
      this.active = best;
      this.emit('active', best);
    }
  }

  // -------------------------------------------------------------------------
  // One file
  // -------------------------------------------------------------------------

  /** Asks for a file to be looked at (again). */
  kick(file) {
    if (this.stopped) {
      return;
    }
    let entry = this.work.get(file);
    if (!entry) {
      entry = { running: null, again: false };
      this.work.set(file, entry);
    }
    if (entry.running) {
      entry.again = true;
      return;
    }
    entry.running = (async () => {
      try {
        do {
          entry.again = false;
          await this._process(file);
        } while (entry.again && !this.stopped);
      } catch (error) {
        this.emit('error', error);
      } finally {
        entry.running = null;
      }
    })();
  }

  _later(file, ms) {
    if (this.retries.has(file) || this.stopped) {
      return;
    }
    this.retries.set(
      file,
      this.timers.setTimeout(() => {
        this.retries.delete(file);
        this.kick(file);
      }, ms),
    );
  }

  async _read(file) {
    const known = this.files.get(file);
    try {
      const stat = await this.fs.stat(file);
      if (known) {
        known.signature = `${stat.mtimeMs}:${stat.size}:${stat.ino}`;
      }
      if (stat.size > MAX_STATE_FILE_BYTES) {
        return null;
      }
      this.stats.reads += 1;
      return (await this.fs.readFile(file)).toString('latin1');
    } catch (error) {
      if (known) {
        known.signature = 'missing';
      }
      if (RETRY_CODES.has(error.code)) {
        this._later(file, 20);
      }
      return null;
    }
  }

  _newLink(file, frame) {
    const endpoint = new Endpoint({
      sendLane: DOWN,
      recvLane: UP,
      now: this.now,
      random: this.random,
      // A frame meant for an earlier run of the app must never look new.
      avoidSids: [frame.toSid],
      hello: this.hello ? () => this.hello(link) : null,
    });
    const link = new Link(this, file, endpoint);
    this.links.set(file, link);
    return link;
  }

  /** Reads the file, handles the UP frame, and writes our frame when the file does not hold it. */
  async _process(file) {
    for (let round = 0; round < 6; round++) {
      const text = await this._read(file);
      if (text === null) {
        return;
      }
      if (!isComplete(text)) {
        this._later(file, 30); // the game is still writing
        return;
      }
      const lanes = parseLanes(text);
      const frame = decodeFrame(UP, lanes.up);
      let link = this.links.get(file);
      if (!frame) {
        // No copy of the addon runs the bridge for this character: never written.
        return;
      }
      if (!link) {
        link = this._newLink(file, frame);
      }
      const first = link.lastUp === null;
      const changed = !first && !lanes.up.equals(link.lastUp);
      link.lastUp = lanes.up;
      const seenAt = this.now();

      if (frame.closing) {
        if (first) {
          link.state = 'down'; // that game ended before we started
        } else if (changed && link.alive) {
          link.state = 'closing';
          link.closingAt = seenAt;
          link.lastUpChangeAt = seenAt;
          this.emit('closing', link);
        }
      } else {
        const result = link.endpoint.receive(frame, changed);
        if (changed) {
          link.lastUpChangeAt = seenAt;
          if (link.state !== 'live') {
            link.state = 'live';
            link.closingAt = null;
            this.emit('up', link);
          }
          this._chooseActive();
        }
        for (const message of result.messages) {
          this.emit('message', link, message, seenAt);
        }
      }

      if (link.state === 'down') {
        return; // gone: nothing more is written for it
      }
      const desired = link.endpoint.frame();
      if (desired.equals(lanes.down)) {
        return;
      }
      const outcome = await this._rewrite(file, text, desired);
      if (outcome === 'written') {
        this.stats.writes += 1;
        return;
      }
      if (outcome === 'busy') {
        this._later(file, 40);
        return;
      }
      this.stats.collisions += 1; // the game saved meanwhile: start over from the new content
    }
    this._later(file, 50);
  }

  /**
   * Replaces the DOWN lane of `file`, whose content was `text`. Returns
   * 'written', 'changed' (the file is no longer `text`) or 'busy'.
   */
  async _rewrite(file, text, frame) {
    const temporary = `${file}.glp.tmp`;
    const wanted = Buffer.from(replaceDown(text, frame), 'latin1');
    try {
      await this.fs.writeFile(temporary, wanted);
    } catch (error) {
      if (RETRY_CODES.has(error.code)) {
        return 'busy';
      }
      throw error;
    }
    try {
      for (let attempt = 0; attempt < 8; attempt++) {
        let current;
        try {
          current = (await this.fs.readFile(file)).toString('latin1');
        } catch (error) {
          if (!RETRY_CODES.has(error.code)) {
            throw error;
          }
          current = null;
        }
        if (current !== null && current !== text) {
          return 'changed';
        }
        if (current !== null) {
          try {
            await this.fs.rename(temporary, file);
            return 'written';
          } catch (error) {
            if (!RETRY_CODES.has(error.code)) {
              throw error;
            }
          }
        }
        await new Promise((resolve) => this.timers.setTimeout(resolve, 5 + attempt * 5));
      }
      return 'busy';
    } finally {
      await this.fs.unlink(temporary).catch(() => {});
    }
  }
}

module.exports = { Bridge, Link, CLOSING_GRACE_MS, STALE_MS, POLL_MS };
