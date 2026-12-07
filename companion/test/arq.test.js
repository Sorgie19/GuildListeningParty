'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { UP, DOWN, decodeFrame } = require('../src/main/frame');
const { Endpoint, MAX_MESSAGE_BYTES } = require('../src/main/arq');
const { manualClock, sids } = require('./support');

const APP_HELLO = Buffer.from([0x81, 1, 0, 1, 0, 0]);
const ADDON_HELLO = Buffer.from([0x01, 1, 0, 2, 0, 128, 1]);

function pair(options = {}) {
  const clock = options.clock || manualClock();
  const app = new Endpoint({ sendLane: DOWN, recvLane: UP, now: clock, random: sids(9, 10, 11), hello: () => APP_HELLO, ...options.app });
  const addon = new Endpoint({ sendLane: UP, recvLane: DOWN, now: clock, random: sids(7, 8, 6), hello: () => ADDON_HELLO, ...options.addon });
  const got = { app: [], addon: [] };
  const last = { app: null, addon: null };
  // One side reads the other's frame as it stands.
  const show = (reader, writer, name) => {
    const bytes = writer.frame();
    const frame = decodeFrame(reader.recvLane, bytes);
    assert.ok(frame, 'every frame an endpoint shows is valid');
    const changed = !last[name] || !bytes.equals(last[name]);
    last[name] = bytes;
    const result = reader.receive(frame, changed);
    got[name].push(...result.messages);
    return result;
  };
  const appReads = () => show(app, addon, 'app');
  const addonReads = () => show(addon, app, 'addon');
  const run = (rounds = 60) => {
    for (let i = 0; i < rounds; i++) {
      addonReads();
      appReads();
    }
  };
  return { app, addon, got, clock, appReads, addonReads, run };
}

test('a fresh endpoint shows an idle frame and knows nobody', () => {
  const { app } = pair();
  const frame = decodeFrame(DOWN, app.frame());
  assert.deepEqual([frame.sid, frame.toSid, frame.seq, frame.ack, frame.payload.length], [9, 0, 0, 0, 0]);
});

test('no fragment goes into a frame while the peer is not known, or has not named us', () => {
  const { app, addon, appReads } = pair();
  app.send(Buffer.from('early'));
  assert.equal(decodeFrame(DOWN, app.frame()).seq, 0, 'peer unknown');
  appReads(); // the addon's frame is for nobody yet: toSid 0
  assert.equal(app.peerSid, 7);
  assert.equal(decodeFrame(DOWN, app.frame()).seq, 0, 'known, but it has not named us');
  assert.equal(decodeFrame(DOWN, app.frame()).toSid, 7);
  assert.equal(decodeFrame(UP, addon.frame()).seq, 0);
});

test('HELLO goes first on both sides, then the queue in order', () => {
  const { app, addon, got, run } = pair();
  app.send(Buffer.from('status'));
  addon.send(Buffer.from('state'));
  addon.send(Buffer.from('ping'));
  run();
  assert.deepEqual(got.app.map(String), [String(ADDON_HELLO), 'state', 'ping']);
  assert.deepEqual(got.addon.map(String), [String(APP_HELLO), 'status']);
  assert.equal(app.busy, false);
  assert.equal(addon.busy, false);
});

test('a long message is cut into fragments and put together again', () => {
  const { app, addon, got, run } = pair();
  const up = Buffer.from(Array.from({ length: 300 }, (_, i) => i % 251));
  const down = Buffer.from(Array.from({ length: 333 }, (_, i) => (i * 7) % 256));
  addon.send(up);
  app.send(down);
  run(80);
  assert.deepEqual(got.app[1], up);
  assert.deepEqual(got.addon[1], down);
});

test('sequence numbers wrap from 255 to 1', () => {
  const { app, addon, got, run } = pair();
  for (let i = 0; i < 300; i++) {
    addon.send(Buffer.from([i % 256, i >> 8]));
  }
  run(700);
  assert.equal(got.app.length, 301);
  assert.deepEqual(got.app[300], Buffer.from([299 % 256, 299 >> 8]));
  assert.ok(addon.sendSeq >= 1 && addon.sendSeq <= 255);
});

test('with nothing more to send the frame keeps the acknowledged fragment', () => {
  const { app, addon, run } = pair();
  run();
  const before = addon.frame();
  run(5);
  assert.deepEqual(addon.frame(), before);
  const shown = decodeFrame(UP, before);
  assert.equal(shown.seq, 1);
  assert.equal(shown.payload.length, ADDON_HELLO.length);
  assert.equal(app.recvSeq, 1);
});

test('a repeat of a fragment is taken once', () => {
  const { app, addon, got, appReads, addonReads } = pair();
  addonReads();
  appReads();
  addonReads();
  for (let i = 0; i < 10; i++) {
    appReads(); // the same frame again and again
  }
  assert.equal(got.app.length, 1);
  assert.equal(addon.stats.sent, 1);
});

test('a message queued later goes out at once when the last one has arrived', () => {
  const { app, addon, got, run, appReads } = pair();
  run();
  addon.send(Buffer.from('later')); // nothing read in between
  assert.equal(decodeFrame(UP, addon.frame()).seq, 2);
  appReads();
  assert.equal(String(got.app[1]), 'later');
  assert.equal(app.recvSeq, 2);
});

test('a waiting message of the same key is replaced; one already started is not', () => {
  const { addon, got, run } = pair();
  addon.send(Buffer.from('state-1'), { key: 'state' });
  addon.send(Buffer.from('state-2'), { key: 'state' });
  addon.send(Buffer.from('other'));
  addon.send(Buffer.from('state-3'), { key: 'state' });
  run();
  assert.deepEqual(got.app.map(String).slice(1), ['state-3', 'other']);
  // Started: it is in flight, so a newer one queues behind it.
  addon.send(Buffer.from('ping-1'), { key: 'ping' });
  addon.send(Buffer.from('ping-2'), { key: 'ping' });
  run();
  assert.deepEqual(got.app.map(String).slice(3), ['ping-1', 'ping-2']);
});

test('a payload given as a function is asked for when its frame is written', () => {
  const { addon, got, run, clock } = pair();
  run();
  let asked = 0;
  addon.send(Buffer.from('first'));
  addon.send(() => {
    asked += 1;
    return Buffer.from(`at ${clock()}`);
  });
  assert.equal(asked, 0, 'not while it waits behind another message');
  clock.advance(500);
  run();
  assert.equal(asked, 1);
  assert.equal(String(got.app[2]), 'at 1500');
});

test('the app restarts: the addon starts over and repeats what was in flight, HELLO first', () => {
  const { addon, got, run, addonReads, clock } = pair();
  run();
  const long = Buffer.alloc(100, 0x55);
  addon.send(long);
  addonReads(); // only its first fragment is out
  assert.ok(addon.busy);
  const app2 = new Endpoint({ sendLane: DOWN, recvLane: UP, now: clock, random: sids(40), hello: () => APP_HELLO });
  const got2 = [];
  let restarts = 0;
  for (let i = 0; i < 60; i++) {
    const down = decodeFrame(DOWN, app2.frame());
    restarts += addon.receive(down, true).restarted ? 1 : 0;
    got2.push(...app2.receive(decodeFrame(UP, addon.frame()), true).messages);
  }
  assert.equal(restarts, 1);
  assert.deepEqual(got2, [ADDON_HELLO, long]);
  assert.equal(got.app.length, 1, 'the old app got nothing more');
});

test('a frame meant for an earlier session is never taken', () => {
  const clock = manualClock();
  const addon = new Endpoint({ sendLane: UP, recvLane: DOWN, now: clock, sid: 7, hello: () => ADDON_HELLO });
  const oldApp = new Endpoint({ sendLane: DOWN, recvLane: UP, now: clock, sid: 9, hello: () => APP_HELLO });
  for (let i = 0; i < 10; i++) {
    addon.receive(decodeFrame(DOWN, oldApp.frame()));
    oldApp.receive(decodeFrame(UP, addon.frame()));
  }
  addon.send(Buffer.from('for the old app'));
  // A new run of the app reads that frame first.
  const stale = decodeFrame(UP, addon.frame());
  const newApp = new Endpoint({ sendLane: DOWN, recvLane: UP, now: clock, random: sids(9, 9, 30), avoidSids: [stale.toSid], hello: () => APP_HELLO });
  assert.notEqual(newApp.sid, 9, 'never the number the stale frame is for');
  const result = newApp.receive(stale, false);
  assert.deepEqual(result.messages, []);
  assert.equal(newApp.recvSeq, 0);
  const announce = decodeFrame(DOWN, newApp.frame());
  assert.deepEqual([announce.toSid, announce.seq, announce.ack], [7, 0, 0]);
});

test('a message longer than 4,096 bytes is dropped by the receiver and refused by the sender', () => {
  const { app, addon, got, run } = pair();
  assert.throws(() => addon.send(Buffer.alloc(MAX_MESSAGE_BYTES + 1)), RangeError);
  addon.send(() => Buffer.alloc(MAX_MESSAGE_BYTES + 50, 1)); // a sender that does not keep to it
  addon.send(Buffer.from('after'));
  run(400);
  assert.deepEqual(got.app.map((m) => m.length), [ADDON_HELLO.length, 5]);
  assert.equal(app.stats.dropped, 1);
  addon.send(Buffer.alloc(MAX_MESSAGE_BYTES, 2));
  run(400);
  assert.equal(got.app[2].length, MAX_MESSAGE_BYTES);
});

test('stalled: unacknowledged for five seconds while the peer is alive means a new session', () => {
  const { app, addon, got, run, clock, appReads } = pair();
  run();
  // The app loses track (as after a missed restart): it stops taking what the addon sends.
  app.recvSeq = 77;
  addon.send(Buffer.from('lost?'));
  appReads();
  assert.equal(got.app.length, 1);
  clock.advance(4000);
  assert.equal(addon.tick(), false, 'not yet five seconds');
  clock.advance(1500);
  // The app's frame changed just now (it is alive), and still does not acknowledge.
  app.send(Buffer.from('app is alive'));
  addon.receive(decodeFrame(DOWN, app.frame()), true);
  assert.equal(addon.tick(), true);
  assert.equal(addon.sid, 8);
  assert.equal(addon.tick(), false, 'at most once per five seconds');
  run();
  assert.deepEqual(got.app.map(String).slice(1), [String(ADDON_HELLO), 'lost?']);
  assert.equal(String(got.addon[got.addon.length - 1]), 'app is alive');
});

test('a peer whose frame does not change is gone: nothing is restarted', () => {
  const { addon, run, clock } = pair();
  run();
  addon.send(Buffer.from('into the void'));
  for (let i = 0; i < 20; i++) {
    clock.advance(5000);
    assert.equal(addon.tick(), false);
  }
  assert.equal(addon.sid, 7);
  assert.equal(addon.stats.rotations, 0);
});

test('a closing frame is not data', () => {
  const { app, addon, run } = pair();
  run();
  const before = app.recvSeq;
  const result = app.receive({ ...decodeFrame(UP, addon.frame()), closing: true, seq: before + 1 }, true);
  assert.deepEqual(result, { messages: [], restarted: false });
  assert.equal(app.recvSeq, before);
});

test('a fragment that is not first, with no message started, is taken and dropped', () => {
  const clock = manualClock();
  const app = new Endpoint({ sendLane: DOWN, recvLane: UP, now: clock, sid: 9 });
  app.receive({ sid: 7, toSid: 0, seq: 0, ack: 0, first: false, last: false, closing: false, payload: Buffer.alloc(0) });
  const result = app.receive({ sid: 7, toSid: 9, seq: 1, ack: 0, first: false, last: true, closing: false, payload: Buffer.from('tail') });
  assert.deepEqual(result.messages, []);
  assert.equal(app.recvSeq, 1, 'taken, so the sender moves on');
  const next = app.receive({ sid: 7, toSid: 9, seq: 2, ack: 0, first: true, last: true, closing: false, payload: Buffer.from('whole') });
  assert.equal(String(next.messages[0]), 'whole');
});

test('avoidSid changes a session number that was not used yet', () => {
  const app = new Endpoint({ sendLane: DOWN, recvLane: UP, now: manualClock(), random: sids(9, 12) });
  assert.equal(app.sid, 9);
  app.avoidSid(9);
  assert.equal(app.sid, 12);
});
