'use strict';

// Every named value of tests/fixtures/bridge_vectors.txt, rebuilt from its
// description with the app's own code.

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { UP, DOWN, crc16, encodeFrame, decodeFrame } = require('../src/main/frame');
const { encodeUp, encodeDown, decodeUp, decodeDown, parseItemsBody, uint } = require('../src/main/messages');
const { inboxLine } = require('../src/main/bulk');
const { trackOf, songNumber } = require('../src/main/youtube-url');

const file = path.join(__dirname, '..', '..', 'tests', 'fixtures', 'bridge_vectors.txt');
const vectors = new Map();
for (const line of fs.readFileSync(file, 'utf8').split(/\r?\n/)) {
  const match = /^([a-z.]+)=([0-9a-f]+)$/.exec(line);
  if (match) {
    vectors.set(match[1], match[2]);
  }
}

const ascii = (text) => Buffer.from(text, 'ascii');
const range = (from, count) => Buffer.from(Array.from({ length: count }, (_, i) => from + i));
const hex4 = (value) => value.toString(16).padStart(4, '0');
const currentSlot = { track: 293, startAtMs: 1796000100000, durationS: 187, offsetS: 0 };
const account = encodeDown.account({ signedIn: true, username: 'Sorgie' });

const built = {
  'crc.check': hex4(crc16(ascii('123456789'))),
  'crc.empty': hex4(crc16(Buffer.alloc(0))),
  'frame.up.idle': encodeFrame(UP, { sid: 7, toSid: 0, seq: 0, ack: 0 }),
  'frame.up.hello': encodeFrame(UP, { sid: 7, toSid: 9, seq: 1, ack: 0, first: true, last: true, payload: ascii('hello') }),
  'frame.up.full': encodeFrame(UP, { sid: 200, toSid: 255, seq: 255, ack: 254, first: true, payload: range(1, 24) }),
  'frame.up.closing': encodeFrame(UP, { sid: 7, toSid: 9, seq: 3, ack: 2, closing: true }),
  'frame.down.idle': encodeFrame(DOWN, { sid: 9, toSid: 7, seq: 0, ack: 0 }),
  'frame.down.full': encodeFrame(DOWN, { sid: 9, toSid: 7, seq: 1, ack: 1, last: true, payload: range(240, 16) }),
  'msg.up.hello': encodeUp.hello({ major: 0, minor: 2, patch: 0, slotsLeft: 128, calibrated: true }),
  'msg.up.ping': encodeUp.ping({ calibrated: true, realmMs: 1796000000123 }),
  'msg.up.state.silent': encodeUp.state({ current: null, next: null, muted: false, volume: 70 }),
  'msg.up.state.both': encodeUp.state({
    current: currentSlot,
    next: { track: 2012345678, startAtMs: 1796000288000, durationS: 3583, offsetS: 30 },
    muted: true,
    volume: 55,
  }),
  'msg.up.state.next': encodeUp.state({ current: null, next: currentSlot, muted: false, volume: 100 }),
  'msg.up.resolve': encodeUp.resolve({ req: 5, url: 'soundcloud.com/forss/flickermood' }),
  'msg.up.open': encodeUp.open({ track: 293 }),
  'msg.up.bulkack': encodeUp.bulkAck({ serial: 513, ok: true, slotsLeft: 127 }),
  'msg.up.list': encodeUp.list({ req: 9, kind: 4, playlist: 1212781357 }),
  'msg.up.search': encodeUp.search({ req: 3, query: 'deep house' }),
  'msg.down.hello': encodeDown.hello({ major: 0, minor: 1, patch: 0, signedIn: true }),
  'msg.down.status': encodeDown.status({ player: 2, track: 293, reason: 0, signedIn: true, clockKnown: true }),
  'msg.down.resolved': encodeDown.resolved({ req: 5, status: 0, track: 293, durationS: 213, title: 'Flickermood', artist: 'Forss' }),
  'msg.down.bulk': encodeDown.bulk({ serial: 513, length: 1000, crc: 0xbeef }),
  'msg.down.account': account,
  'msg.down.items': encodeDown.items({
    req: 9,
    items: [
      { kind: 'track', id: 293, durationS: 213, access: 0, title: 'Flickermood', artist: 'Forss' },
      { kind: 'playlist', id: 1212781357, trackCount: 12, title: 'Late night' },
    ],
  })[0],
  'inbox.line': Buffer.from(inboxLine(513, account), 'utf8'),
  // The global room (docs/GLOBAL.md, section 2).
  'msg.up.gsend': encodeUp.gsend({ text: '2;L;1796000000;1;0.6.0' }),
  'msg.up.gfollow': encodeUp.gfollow({ station: 1796000000 }),
  'msg.up.glist': encodeUp.glist({ req: 9 }),
  'msg.up.greport': encodeUp.greport({ station: 1796000000, reason: 3 }),
  'msg.down.hello.global': encodeDown.hello({ major: 0, minor: 6, patch: 0, signedIn: true, signInAvailable: true, globalAvailable: true }),
  'msg.down.grecv': encodeDown.grecv({ sender: 'sc42', dj: 'Night Owl', text: '2;E;1796000000;2;off' }),
  'msg.down.gstatus': encodeDown.gstatus({ station: 1796000000, result: 3, listeners: 12 }),
  'msg.down.items.global': encodeDown.items({
    req: 9,
    items: [
      {
        kind: 'station',
        station: 1796000000,
        listeners: 4,
        track: 1000000000293,
        startAt: 1796000100,
        duration: 187,
        sender: 'sc42',
        dj: 'Night Owl',
        name: 'Late Night',
        title: 'Flickermood',
        artist: 'Forss',
      },
    ],
  })[0],
  // YouTube (docs/YOUTUBE.md, sections 2 and 3): a video's track, in the 6 bytes of the bridge.
  'youtube.track.rick': uint(trackOf('dQw4w9WgXcQ'), 6),
  'youtube.track.demo': uint(trackOf('M7lc1UVf-VE'), 6),
  'youtube.track.lowest': uint(trackOf('AAAAAAAAAAA'), 6),
  'youtube.track.highest': uint(trackOf('___________'), 6),
  'youtube.track.marks': uint(trackOf('-_-_-_-_-_-'), 6),
  'youtube.track.zoo': uint(trackOf('jNQXAC9IVRw'), 6),
  'youtube.track.wrap': uint(trackOf('aaaaaaaaaab'), 6),
  'msg.up.video': encodeUp.video({ track: trackOf('dQw4w9WgXcQ'), video: 'dQw4w9WgXcQ' }),
  'msg.down.hello.youtube': encodeDown.hello({ major: 0, minor: 8, patch: 0, signedIn: true, signInAvailable: true, globalAvailable: true, youtubeAvailable: true }),
  'msg.down.resolved.video': encodeDown.resolved({
    req: 9,
    status: 7,
    track: trackOf('dQw4w9WgXcQ'),
    durationS: 213,
    title: 'Never Gonna Give You Up',
    artist: 'Rick Astley',
    video: 'dQw4w9WgXcQ',
  }),
  'msg.down.resolved.unplayable': encodeDown.resolved({ req: 9, status: 8 }),
  // A YouTube playlist, and one of its videos as the line of a list.
  'msg.down.resolved.list': encodeDown.resolved({ req: 9, status: 9, title: 'Boss fights', artist: 'Somebody', list: 'PLx0sYbCqOb8TBPRdmBHs5Iftvv9TPboYG' }),
  'msg.down.items.video': encodeDown.items({
    req: 9,
    items: [{ kind: 'video', video: 'dQw4w9WgXcQ', durationS: 213, access: 0, title: 'Never Gonna Give You Up', artist: 'Rick Astley' }],
  })[0],
};

test('the fixture holds the 46 vectors', () => {
  assert.equal(vectors.size, 46);
  assert.deepEqual([...vectors.keys()].sort(), Object.keys(built).sort());
});

for (const [name, value] of Object.entries(built)) {
  test(`vector ${name}`, () => {
    const hex = typeof value === 'string' ? value : value.toString('hex');
    assert.equal(hex, vectors.get(name));
  });
}

test('the frames of the fixture read back as what they were built from', () => {
  const hello = decodeFrame(UP, Buffer.from(vectors.get('frame.up.hello'), 'hex'));
  assert.deepEqual(
    { ...hello, payload: hello.payload.toString('ascii') },
    { sid: 7, toSid: 9, seq: 1, ack: 0, first: true, last: true, closing: false, payload: 'hello' },
  );
  const closing = decodeFrame(UP, Buffer.from(vectors.get('frame.up.closing'), 'hex'));
  assert.equal(closing.closing, true);
  assert.equal(closing.seq, 3);
  const full = decodeFrame(DOWN, Buffer.from(vectors.get('frame.down.full'), 'hex'));
  assert.equal(full.payload.length, 16);
  assert.equal(full.last, true);
  assert.equal(full.first, false);
});

test('the messages of the fixture read back', () => {
  const state = decodeUp(Buffer.from(vectors.get('msg.up.state.both'), 'hex'));
  assert.equal(state.type, 'STATE');
  assert.equal(state.muted, true);
  assert.equal(state.volume, 55);
  assert.deepEqual(state.current, currentSlot);
  assert.deepEqual(state.next, { track: 2012345678, startAtMs: 1796000288000, durationS: 3583, offsetS: 30 });
  const resolved = decodeDown(Buffer.from(vectors.get('msg.down.resolved'), 'hex'));
  assert.deepEqual(resolved, { type: 'RESOLVED', req: 5, status: 0, track: 293, durationS: 213, title: 'Flickermood', artist: 'Forss' });
  assert.deepEqual(decodeUp(Buffer.from(vectors.get('msg.up.ping'), 'hex')), { type: 'PING', calibrated: true, realmMs: 1796000000123 });
});

test('the YouTube vectors of the fixture read back, and the numbers are those of its comments', () => {
  // The song numbers the fixture's comments give for its youtube.track.* lines.
  const numbers = {
    rick: ['dQw4w9WgXcQ', 1965064667316],
    demo: ['M7lc1UVf-VE', 1951376167577],
    lowest: ['AAAAAAAAAAA', 1500000000000],
    highest: ['___________', 1797937259455],
    marks: ['-_-_-_-_-_-', 1749569009248],
    zoo: ['jNQXAC9IVRw', 1601437937837],
    wrap: ['aaaaaaaaaab', 1995974107062],
  };
  for (const [name, [video, number]] of Object.entries(numbers)) {
    assert.equal(songNumber(video), number, video);
    assert.equal(Buffer.from(vectors.get(`youtube.track.${name}`), 'hex').readUIntBE(0, 6), number - 1000000000000, video);
  }
  const track = trackOf('dQw4w9WgXcQ');
  assert.deepEqual(decodeUp(Buffer.from(vectors.get('msg.up.video'), 'hex')), { type: 'VIDEO', track, video: 'dQw4w9WgXcQ' });
  assert.deepEqual(decodeDown(Buffer.from(vectors.get('msg.down.hello.youtube'), 'hex')), {
    type: 'HELLO', proto: 1, major: 0, minor: 8, patch: 0, signedIn: true, signInAvailable: true, globalAvailable: true, youtubeAvailable: true,
  });
  assert.deepEqual(decodeDown(Buffer.from(vectors.get('msg.down.resolved.video'), 'hex')), {
    type: 'RESOLVED', req: 9, status: 7, track, durationS: 213, title: 'Never Gonna Give You Up', artist: 'Rick Astley', video: 'dQw4w9WgXcQ',
  });
  assert.deepEqual(decodeDown(Buffer.from(vectors.get('msg.down.resolved.unplayable'), 'hex')), {
    type: 'RESOLVED', req: 9, status: 8, track: 0, durationS: 0, title: '', artist: '',
  });
  assert.deepEqual(decodeDown(Buffer.from(vectors.get('msg.down.resolved.list'), 'hex')), {
    type: 'RESOLVED', req: 9, status: 9, track: 0, durationS: 0, title: 'Boss fights', artist: 'Somebody', list: 'PLx0sYbCqOb8TBPRdmBHs5Iftvv9TPboYG',
  });
  const items = decodeDown(Buffer.from(vectors.get('msg.down.items.video'), 'hex'));
  assert.deepEqual([items.req, items.status], [9, 0]);
  assert.deepEqual(parseItemsBody(items.body), [
    { kind: 'video', video: 'dQw4w9WgXcQ', durationS: 213, access: 0, title: 'Never Gonna Give You Up', artist: 'Rick Astley' },
  ]);
});
