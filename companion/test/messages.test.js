'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const {
  encodeUp,
  decodeUp,
  encodeDown,
  decodeDown,
  parseItemsBody,
  sanitizeText,
  parseVersion,
  ITEMS,
  MAX_ITEMS,
} = require('../src/main/messages');

const slot = { track: 293, startAtMs: 1796000100000, durationS: 187, offsetS: 0 };

test('every addon message survives the round trip', () => {
  const cases = [
    [encodeUp.hello({ major: 1, minor: 22, patch: 3, slotsLeft: 0, calibrated: false }), { type: 'HELLO', proto: 1, major: 1, minor: 22, patch: 3, slotsLeft: 0, calibrated: false }],
    [encodeUp.ping({ calibrated: false, realmMs: 1 }), { type: 'PING', calibrated: false, realmMs: 1 }],
    [encodeUp.state({ current: slot, next: null, muted: false, volume: 0 }), { type: 'STATE', current: slot, next: null, muted: false, volume: 0 }],
    [encodeUp.resolve({ req: 255, url: 'https://soundcloud.com/a/b' }), { type: 'RESOLVE', req: 255, url: 'https://soundcloud.com/a/b' }],
    [encodeUp.open({ track: 2 ** 48 - 1 }), { type: 'OPEN', track: 2 ** 48 - 1 }],
    [encodeUp.bulkAck({ serial: 65535, ok: false, slotsLeft: 0 }), { type: 'BULKACK', serial: 65535, ok: false, slotsLeft: 0 }],
    [encodeUp.signIn(), { type: 'SIGNIN' }],
    [encodeUp.signOut(), { type: 'SIGNOUT' }],
    [encodeUp.list({ req: 1, kind: 2 }), { type: 'LIST', req: 1, kind: 2, playlist: 0 }],
    [encodeUp.search({ req: 2, query: 'd\u00e9j\u00e0 vu' }), { type: 'SEARCH', req: 2, query: 'd\u00e9j\u00e0 vu' }],
  ];
  for (const [bytes, expected] of cases) {
    assert.deepEqual(decodeUp(bytes), expected);
  }
});

test('extra bytes after a known message are ignored; unknown types and short messages are refused', () => {
  const hello = Buffer.concat([encodeUp.hello({ major: 0, minor: 2, patch: 0, slotsLeft: 5, calibrated: true }), Buffer.from([9, 9, 9])]);
  assert.equal(decodeUp(hello).slotsLeft, 5);
  assert.equal(decodeUp(Buffer.from([0x7f, 1, 2])), null);
  assert.equal(decodeUp(Buffer.alloc(0)), null);
  assert.equal(decodeUp(null), null);
  assert.equal(decodeUp(Buffer.from([0x01, 1, 0])), null, 'a HELLO cut short');
  assert.equal(decodeUp(encodeUp.open({ track: 5 }).subarray(0, 4)), null);
});

test('numbers out of range are refused', () => {
  const loud = encodeUp.state({ current: null, next: null, muted: false, volume: 100 });
  loud[2] = 101;
  assert.equal(decodeUp(loud), null, 'volume above 100');
  const zeroTrack = encodeUp.state({ current: { ...slot, track: 0 }, next: null, muted: false, volume: 50 });
  assert.equal(decodeUp(zeroTrack), null, 'track 0');
  const lateOffset = encodeUp.state({ current: { ...slot, offsetS: 187 }, next: null, muted: false, volume: 50 });
  assert.equal(decodeUp(lateOffset), null, 'a beginning that is not inside the song');
  const cut = encodeUp.state({ current: slot, next: slot, muted: false, volume: 50 }).subarray(0, 30);
  assert.equal(decodeUp(cut), null, 'a slot cut short');
  assert.equal(decodeUp(Buffer.from([0x04, 1])), null, 'RESOLVE with no text');
  assert.equal(decodeUp(encodeUp.resolve({ req: 1, url: 'x'.repeat(301) })), null, 'RESOLVE too long');
  assert.equal(decodeUp(encodeUp.search({ req: 1, query: 'x'.repeat(81) })), null, 'SEARCH too long');
  assert.equal(decodeUp(Buffer.from([0x04, 1, 0xff, 0xfe])), null, 'text that is not UTF-8');
  assert.equal(decodeUp(encodeUp.list({ req: 1, kind: 4, playlist: 0 })), null, 'the tracks of no playlist');
  assert.equal(decodeUp(Buffer.from([0x12, 1, 6, 0, 0, 0, 0, 0, 0])), null, 'a kind that does not exist');
  const badAck = encodeUp.bulkAck({ serial: 1, ok: true, slotsLeft: 1 });
  badAck[3] = 2;
  assert.equal(decodeUp(badAck), null);
  assert.throws(() => encodeUp.state({ current: null, next: null, muted: false, volume: 256 }), RangeError);
  assert.throws(() => encodeUp.open({ track: 2 ** 48 }), RangeError);
});

test('every app message survives the round trip', () => {
  assert.deepEqual(decodeDown(encodeDown.hello({ major: 0, minor: 1, patch: 0, signedIn: false })), {
    type: 'HELLO', proto: 1, major: 0, minor: 1, patch: 0, signedIn: false, signInAvailable: false, globalAvailable: false,
  });
  assert.deepEqual(decodeDown(encodeDown.status({ player: 4, track: 77, reason: 2, signedIn: false, clockKnown: true })), {
    type: 'STATUS', player: 4, track: 77, reason: 2, signedIn: false, clockKnown: true,
  });
  assert.deepEqual(decodeDown(encodeDown.bulk({ serial: 1, length: 262144, crc: 0xffff })), { type: 'BULK', serial: 1, length: 262144, crc: 0xffff });
  assert.deepEqual(decodeDown(encodeDown.account({ signedIn: false, username: 'ignored' })), { type: 'ACCOUNT', signedIn: false, username: '' });
  assert.deepEqual(decodeDown(encodeDown.resolved({ req: 3, status: 2 })), {
    type: 'RESOLVED', req: 3, status: 2, track: 0, durationS: 0, title: '', artist: '',
  });
});

test('text for the player loses tabs, line ends and control characters, and is cut on a character boundary', () => {
  assert.equal(sanitizeText('  a\tb\r\nc\u0000d\u007fe  ', 80), 'a b c d e');
  assert.equal(sanitizeText(null, 80), '');
  // Each of these letters is two bytes of UTF-8: 40 bytes hold 20 of them.
  const accented = '\u00e9'.repeat(50);
  assert.equal(Buffer.byteLength(sanitizeText(accented, 41), 'utf8'), 40);
  // A four-byte character is kept whole or left out.
  const emoji = `ab${String.fromCodePoint(0x1f3b5)}cd`;
  assert.equal(sanitizeText(emoji, 5), 'ab');
  assert.equal(sanitizeText(emoji, 6), `ab${String.fromCodePoint(0x1f3b5)}`);
  const resolved = decodeDown(encodeDown.resolved({ req: 1, status: 0, track: 5, durationS: 9, title: 'T'.repeat(200), artist: 'A'.repeat(200) }));
  assert.equal(resolved.title.length, 80);
  assert.equal(resolved.artist.length, 40);
});

test('a list is one message when it fits, and several that say "more follows" when it does not', () => {
  const items = Array.from({ length: 120 }, (_, i) => ({
    kind: 'track', id: 1000 + i, durationS: 200 + i, access: i % 3, title: `Track number ${i} with a long enough title`, artist: `Artist ${i}`,
  }));
  const whole = encodeDown.items({ req: 4, items, maxBytes: 262144 });
  assert.equal(whole.length, 1);
  assert.equal(decodeDown(whole[0]).status, ITEMS.OK);
  const pieces = encodeDown.items({ req: 4, items, maxBytes: 4096 });
  assert.ok(pieces.length > 1);
  const read = [];
  pieces.forEach((piece, index) => {
    assert.ok(piece.length <= 4096);
    const message = decodeDown(piece);
    assert.equal(message.req, 4);
    assert.equal(message.status, index === pieces.length - 1 ? ITEMS.OK : ITEMS.MORE);
    assert.ok(message.body.endsWith('\n'), 'cut between lines');
    read.push(...parseItemsBody(message.body));
  });
  assert.equal(read.length, 120);
  assert.deepEqual(read[119], { kind: 'track', id: 1119, durationS: 319, access: 2, title: 'Track number 119 with a long enough title', artist: 'Artist 119' });
});

test('a list holds at most 500 items, and leaves out what cannot be described', () => {
  const many = Array.from({ length: 700 }, (_, i) => ({ kind: 'track', id: i + 1, durationS: 60, title: 't', artist: 'a' }));
  const body = decodeDown(encodeDown.items({ req: 1, items: many, maxBytes: 262144 })[0]).body;
  assert.equal(parseItemsBody(body).length, MAX_ITEMS);
  const odd = [
    { kind: 'track', id: 0, durationS: 60, title: 'no id' },
    { kind: 'track', id: 5, durationS: 0, title: 'no length' },
    null,
    { kind: 'playlist', id: 9, trackCount: 3, title: 'ok\tlist\n' },
  ];
  const kept = parseItemsBody(decodeDown(encodeDown.items({ req: 1, items: odd })[0]).body);
  assert.deepEqual(kept, [{ kind: 'playlist', id: 9, trackCount: 3, title: 'ok list' }]);
  const empty = encodeDown.items({ req: 1, items: [] });
  assert.equal(empty.length, 1);
  assert.deepEqual(decodeDown(empty[0]), { type: 'ITEMS', req: 1, status: 0, body: '' });
});

test('version text', () => {
  assert.deepEqual(parseVersion('0.1.0'), { major: 0, minor: 1, patch: 0 });
  assert.deepEqual(parseVersion('12.300.7-beta'), { major: 12, minor: 255, patch: 7 });
  assert.deepEqual(parseVersion('nonsense'), { major: 0, minor: 0, patch: 0 });
});
