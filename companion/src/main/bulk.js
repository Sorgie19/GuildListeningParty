'use strict';

// Bulk delivery, app to addon (docs/BRIDGE.md, section 6): a long message is
// written to Inbox.lua, the addon is told through the lane (BULK), loads a
// slot helper that runs the file, and answers BULKACK. One delivery at a
// time: there is one Inbox.lua for the whole game folder.

const { crc16 } = require('./frame');
const { encodeDown, MAX_BULK_MESSAGE } = require('./messages');

const BULK_THRESHOLD = 48; // a message longer than this is worth a slot
const ACK_TIMEOUT_MS = 5000;
const RETRY_CODES = new Set(['EPERM', 'EBUSY', 'EACCES']);

/** The one line Inbox.lua holds (without a line end). */
function inboxLine(serial, message) {
  const data = Buffer.from(message).toString('base64');
  return `local receive = GuildListeningParty_Inbox if receive then receive(${serial}, "${data}") end`;
}

/** What an installed, never-used Inbox.lua holds. */
const EMPTY_INBOX = `${inboxLine(0, Buffer.alloc(0))}\n`;

function sleep(timers, ms) {
  return new Promise((resolve) => timers.setTimeout(resolve, ms));
}

class BulkSender {
  /**
   * options:
   *   inboxFile  full path of Inbox.lua
   *   fs         { readFile, writeFile, rename, unlink } returning promises
   *   timers     { setTimeout, clearTimeout }
   */
  constructor(options) {
    this.inboxFile = options.inboxFile;
    this.fs = options.fs;
    this.timers = options.timers || { setTimeout, clearTimeout };
    this.serial = 0;
    this.jobs = [];
    this.running = false;
    this.waiting = null; // { serial, link, resolve, timer }
    this.stats = { delivered: 0, fellBack: 0 };
  }

  /** Whether a message for this link would go by bulk. */
  suits(link, message) {
    return (
      message.length > BULK_THRESHOLD &&
      message.length <= MAX_BULK_MESSAGE &&
      link.slotsLeft > 0 &&
      link.state !== 'down'
    );
  }

  /**
   * Delivers `message` to the addon of `link`: by bulk when that suits, and
   * through the lane (by calling `fallback`) when it does not or did not
   * work. Resolves to 'bulk', 'lane' or 'dropped'.
   */
  deliver(link, message, fallback) {
    return new Promise((resolve) => {
      this.jobs.push({ link, message: Buffer.from(message), fallback, resolve });
      this._run();
    });
  }

  async _run() {
    if (this.running) {
      return;
    }
    this.running = true;
    try {
      while (this.jobs.length > 0) {
        const job = this.jobs.shift();
        let outcome = 'lane';
        try {
          if (job.link.state === 'down') {
            outcome = 'dropped';
          } else if (this.suits(job.link, job.message) && (await this._bulk(job.link, job.message))) {
            outcome = 'bulk';
            this.stats.delivered += 1;
          } else {
            this.stats.fellBack += 1;
            job.fallback();
          }
        } catch {
          outcome = 'dropped';
        }
        job.resolve(outcome);
      }
    } finally {
      this.running = false;
    }
  }

  async _writeInbox(serial, message) {
    const temporary = `${this.inboxFile}.glp.tmp`;
    try {
      // The file must already be there: the game only finds new files when it starts.
      await this.fs.readFile(this.inboxFile);
    } catch {
      return false;
    }
    try {
      await this.fs.writeFile(temporary, Buffer.from(`${inboxLine(serial, message)}\n`, 'latin1'));
      for (let attempt = 0; attempt < 8; attempt++) {
        try {
          await this.fs.rename(temporary, this.inboxFile);
          return true;
        } catch (error) {
          if (!RETRY_CODES.has(error.code)) {
            throw error;
          }
          await sleep(this.timers, 5 + attempt * 5);
        }
      }
    } catch {
      // fall through to the clean-up
    }
    await this.fs.unlink(temporary).catch(() => {});
    return false;
  }

  async _bulk(link, message) {
    const serial = (this.serial % 65535) + 1;
    this.serial = serial;
    if (!(await this._writeInbox(serial, message))) {
      return false;
    }
    const answer = new Promise((resolve) => {
      const timer = this.timers.setTimeout(() => {
        if (this.waiting && this.waiting.serial === serial) {
          this.waiting = null;
          resolve(false);
        }
      }, ACK_TIMEOUT_MS);
      this.waiting = { serial, link, resolve, timer };
    });
    link.send(encodeDown.bulk({ serial, length: message.length, crc: crc16(message) }));
    return answer;
  }

  /** The addon's BULKACK. */
  onAck(link, ack) {
    link.slotsLeft = ack.slotsLeft;
    const waiting = this.waiting;
    if (waiting && waiting.link === link && waiting.serial === ack.serial) {
      this.waiting = null;
      this.timers.clearTimeout(waiting.timer);
      waiting.resolve(ack.ok === true);
    }
  }

  /** A link went away: whoever waits for its answer stops waiting. */
  onLinkDown(link) {
    const waiting = this.waiting;
    if (waiting && waiting.link === link) {
      this.waiting = null;
      this.timers.clearTimeout(waiting.timer);
      waiting.resolve(false);
    }
  }
}

module.exports = { BulkSender, inboxLine, EMPTY_INBOX, BULK_THRESHOLD, ACK_TIMEOUT_MS };
