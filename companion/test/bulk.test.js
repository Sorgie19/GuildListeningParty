'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const fsp = require('node:fs/promises');
const path = require('node:path');
const { BulkSender, inboxLine, EMPTY_INBOX, BULK_THRESHOLD } = require('../src/main/bulk');
const { decodeDown } = require('../src/main/messages');
const { crc16 } = require('../src/main/frame');
const { tempDir, removeDir } = require('./support');

function rig(options = {}) {
  const dir = tempDir('bulk');
  const inboxFile = path.join(dir, 'Inbox.lua');
  if (options.inbox !== false) {
    fs.writeFileSync(inboxFile, EMPTY_INBOX);
  }
  const timers = [];
  const sender = new BulkSender({
    inboxFile,
    fs: { readFile: fsp.readFile, writeFile: fsp.writeFile, rename: fsp.rename, unlink: fsp.unlink },
    timers: {
      setTimeout: (fn, ms) => {
        const timer = { fn, ms, cleared: false };
        timers.push(timer);
        return timer;
      },
      clearTimeout: (timer) => {
        timer.cleared = true;
      },
    },
  });
  const link = { state: 'live', slotsLeft: options.slotsLeft === undefined ? 128 : options.slotsLeft, sent: [], send(bytes) { this.sent.push(Buffer.from(bytes)); } };
  return { dir, inboxFile, sender, link, timers, done: () => removeDir(dir) };
}

// The sender writes real files, which takes real time: wait for what it
// does, not for a number of turns of the event loop.
const pause = (ms) => new Promise((resolve) => setTimeout(resolve, ms));
async function until(condition, label = 'the sender to act') {
  const end = Date.now() + 5000;
  while (!condition()) {
    if (Date.now() > end) {
      throw new Error(`timed out waiting for ${label}`);
    }
    await pause(5);
  }
}

test('the inbox line, and an inbox nobody has used', () => {
  assert.equal(inboxLine(7, Buffer.from('hi')), 'local receive = GuildListeningParty_Inbox if receive then receive(7, "aGk=") end');
  assert.equal(EMPTY_INBOX, 'local receive = GuildListeningParty_Inbox if receive then receive(0, "") end\n');
});

test('a long message goes into the inbox, the addon is told, and its answer settles it', async () => {
  const r = rig();
  try {
    const message = Buffer.alloc(500, 0x61);
    let fellBack = false;
    const outcome = r.sender.deliver(r.link, message, () => {
      fellBack = true;
    });
    await until(() => r.link.sent.length === 1);
    assert.equal(fs.readFileSync(r.inboxFile, 'utf8'), `${inboxLine(1, message)}\n`);
    assert.deepEqual(decodeDown(r.link.sent[0]), { type: 'BULK', serial: 1, length: 500, crc: crc16(message) });
    r.sender.onAck(r.link, { serial: 1, ok: true, slotsLeft: 127 });
    assert.equal(await outcome, 'bulk');
    assert.equal(r.link.slotsLeft, 127);
    assert.equal(fellBack, false);
    assert.deepEqual(fs.readdirSync(r.dir), ['Inbox.lua'], 'no temporary file is left');
  } finally {
    r.done();
  }
});

test('a short message, no free slots, or no inbox: through the lane', async () => {
  for (const [options, size] of [[{}, BULK_THRESHOLD], [{ slotsLeft: 0 }, 500], [{ inbox: false }, 500]]) {
    const r = rig(options);
    try {
      let fellBack = 0;
      const outcome = await r.sender.deliver(r.link, Buffer.alloc(size, 1), () => {
        fellBack += 1;
      });
      assert.equal(outcome, 'lane');
      assert.equal(fellBack, 1);
      assert.equal(r.link.sent.length, 0, 'no BULK was announced');
    } finally {
      r.done();
    }
  }
});

test('an answer of "did not work", or none within five seconds, falls back to the lane', async () => {
  const refused = rig();
  try {
    let fellBack = 0;
    const outcome = refused.sender.deliver(refused.link, Buffer.alloc(100, 1), () => {
      fellBack += 1;
    });
    await until(() => refused.link.sent.length === 1);
    refused.sender.onAck(refused.link, { serial: 1, ok: false, slotsLeft: 0 });
    assert.equal(await outcome, 'lane');
    assert.equal(fellBack, 1);
    assert.equal(refused.link.slotsLeft, 0);
  } finally {
    refused.done();
  }
  const silent = rig();
  try {
    let fellBack = 0;
    const outcome = silent.sender.deliver(silent.link, Buffer.alloc(100, 1), () => {
      fellBack += 1;
    });
    await until(() => silent.timers.some((entry) => entry.ms === 5000));
    const timer = silent.timers.find((entry) => entry.ms === 5000);
    assert.ok(timer, 'it waits five seconds');
    timer.fn();
    assert.equal(await outcome, 'lane');
    assert.equal(fellBack, 1);
  } finally {
    silent.done();
  }
});

test('one delivery at a time, each with the next serial; an answer for another serial is not taken', async () => {
  const r = rig();
  try {
    const first = r.sender.deliver(r.link, Buffer.alloc(100, 1), () => {});
    const second = r.sender.deliver(r.link, Buffer.alloc(200, 2), () => {});
    await until(() => r.link.sent.length === 1);
    await pause(100);
    assert.equal(r.link.sent.length, 1, 'the second waits for the first');
    r.sender.onAck(r.link, { serial: 9, ok: true, slotsLeft: 100 });
    await pause(100);
    assert.equal(r.link.sent.length, 1);
    r.sender.onAck(r.link, { serial: 1, ok: true, slotsLeft: 127 });
    assert.equal(await first, 'bulk');
    await until(() => r.link.sent.length === 2);
    assert.equal(decodeDown(r.link.sent[1]).serial, 2);
    assert.ok(fs.readFileSync(r.inboxFile, 'utf8').includes('receive(2, '));
    r.sender.onAck(r.link, { serial: 2, ok: true, slotsLeft: 126 });
    assert.equal(await second, 'bulk');
  } finally {
    r.done();
  }
});

test('after 65,535 comes 1, and a link that went away stops the wait', async () => {
  const r = rig();
  try {
    r.sender.serial = 65535;
    const outcome = r.sender.deliver(r.link, Buffer.alloc(100, 1), () => {});
    await until(() => r.link.sent.length === 1);
    assert.equal(decodeDown(r.link.sent[0]).serial, 1);
    r.link.state = 'down';
    r.sender.onLinkDown(r.link);
    assert.equal(await outcome, 'lane');
    assert.equal(await r.sender.deliver(r.link, Buffer.alloc(100, 1), () => {}), 'dropped');
  } finally {
    r.done();
  }
});

test('a message beyond 262,144 bytes is not for the inbox', () => {
  const r = rig();
  try {
    assert.equal(r.sender.suits(r.link, Buffer.alloc(262144)), true);
    assert.equal(r.sender.suits(r.link, Buffer.alloc(262145)), false);
    assert.equal(r.sender.suits(r.link, Buffer.alloc(48)), false);
    assert.equal(r.sender.suits(r.link, Buffer.alloc(49)), true);
  } finally {
    r.done();
  }
});
