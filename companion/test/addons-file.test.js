'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { UP, DOWN, encodeFrame } = require('../src/main/frame');
const {
  LINK_COUNT,
  SLOT_COUNT,
  linkName,
  slotName,
  isComplete,
  parseLanes,
  replaceDown,
  replaceUp,
} = require('../src/main/addons-file');

test('helper names', () => {
  assert.equal(LINK_COUNT, 448);
  assert.equal(SLOT_COUNT, 128);
  assert.equal(linkName(1), 'GuildListeningParty_Link001');
  assert.equal(linkName(448), 'GuildListeningParty_Link448');
  assert.equal(slotName(128), 'GuildListeningParty_Slot128');
});

test('a helper with no line is enabled: an untouched file reads as all ones', () => {
  const lanes = parseLanes('Questie: enabled\r\nBagnon: disabled\r\n');
  assert.deepEqual(lanes.up, Buffer.alloc(32, 0xff));
  assert.deepEqual(lanes.down, Buffer.alloc(24, 0xff));
});

test('bit i of a lane is helper first + i, least significant bit first', () => {
  // Link001 is bit 0 of byte 0 of UP; Link010 is bit 1 of byte 1.
  let lanes = parseLanes('GuildListeningParty_Link001: disabled\n');
  assert.equal(lanes.up[0], 0xfe);
  lanes = parseLanes('GuildListeningParty_Link010: disabled\n');
  assert.equal(lanes.up[1], 0xfd);
  // Link256 is the last UP bit, Link257 the first DOWN bit, Link448 the last.
  lanes = parseLanes('GuildListeningParty_Link256: disabled\nGuildListeningParty_Link257: disabled\nGuildListeningParty_Link448: disabled\n');
  assert.equal(lanes.up[31], 0x7f);
  assert.equal(lanes.down[0], 0xfe);
  assert.equal(lanes.down[23], 0x7f);
});

test('a frame written into the text reads back, in both lanes', () => {
  const start = 'Questie: enabled\r\nBagnon: disabled\r\n';
  const down = encodeFrame(DOWN, { sid: 9, toSid: 7, seq: 4, ack: 3, first: true, last: true, payload: [1, 2, 250] });
  const up = encodeFrame(UP, { sid: 7, toSid: 9, seq: 3, ack: 4, first: true, payload: Buffer.alloc(24, 0xaa) });
  const text = replaceUp(replaceDown(start, down), up);
  assert.deepEqual(parseLanes(text).down, down);
  assert.deepEqual(parseLanes(text).up, up);
});

test('every other line is kept byte for byte, and the line ends are the file\'s own', () => {
  const start = 'Questie: enabled\r\n  odd line without a state\r\nBagnon:disabled\r\nWispAI_S0001: disabled\r\n';
  const frame = encodeFrame(DOWN, { sid: 9, toSid: 7 });
  const text = replaceDown(start, frame);
  assert.ok(text.startsWith(start), 'the original lines come first, unchanged');
  const added = text.slice(start.length);
  assert.equal(added.split('\r\n').length - 1, 192, 'one line per DOWN helper');
  assert.ok(!/[^\r]\n/.test(added), 'only \\r\\n line ends');
  const unix = replaceDown('Questie: enabled\n', frame);
  assert.ok(!unix.includes('\r'));
});

test('a DOWN line is only touched when it says the wrong thing', () => {
  const frame = encodeFrame(DOWN, { sid: 9, toSid: 7 });
  const once = replaceDown('A: enabled\n', frame);
  assert.equal(replaceDown(once, frame), once, 'writing the same frame again changes nothing');
  // Odd spacing on a line that already says the right thing is left alone.
  const bit0 = frame[0] & 1 ? 'enabled' : 'disabled';
  const spaced = once.replace(`GuildListeningParty_Link257: ${bit0}`, `GuildListeningParty_Link257:   ${bit0}  `);
  assert.equal(replaceDown(spaced, frame), spaced);
  // The UP helpers' lines are never written by replaceDown.
  const withUp = replaceUp(once, encodeFrame(UP, { sid: 3 }));
  const other = replaceDown(withUp, encodeFrame(DOWN, { sid: 10, toSid: 3, seq: 1, ack: 0, first: true, last: true, payload: [5] }));
  assert.deepEqual(parseLanes(other).up, parseLanes(withUp).up);
});

test('a helper the game wrote twice: the first line is read, and both are set', () => {
  const text = 'GuildListeningParty_Link257: disabled\nGuildListeningParty_Link257: enabled\n';
  assert.equal(parseLanes(text).down[0] & 1, 0);
  const allOnes = Buffer.alloc(24, 0xff);
  const fixed = replaceDown(text, allOnes);
  assert.ok(fixed.startsWith('GuildListeningParty_Link257: enabled\nGuildListeningParty_Link257: enabled\n'));
});

test('bytes that are not text survive', () => {
  const odd = Buffer.from([0xc3, 0x28, 0xff, 0xfe]).toString('latin1');
  const start = `${odd}: enabled\r\n`;
  const text = replaceDown(start, encodeFrame(DOWN, { sid: 1 }));
  assert.deepEqual(Buffer.from(text, 'latin1').subarray(0, 4), Buffer.from([0xc3, 0x28, 0xff, 0xfe]));
});

test('a read that is empty or has no final line end is the game still writing', () => {
  assert.equal(isComplete(''), false);
  assert.equal(isComplete('Questie: enabled'), false);
  assert.equal(isComplete('Questie: enabled\r\n'), true);
  assert.equal(isComplete('Questie: enabled\n'), true);
});

test('a frame of the wrong size is a bug in the caller', () => {
  assert.throws(() => replaceDown('A: enabled\n', Buffer.alloc(32)), RangeError);
  assert.throws(() => replaceUp('A: enabled\n', Buffer.alloc(24)), RangeError);
});
