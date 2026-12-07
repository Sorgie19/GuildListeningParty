'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { UP, DOWN, crc16, nextSeq, encodeFrame, decodeFrame } = require('../src/main/frame');

function refreshCrc(lane, frame) {
  frame.writeUInt16BE(crc16(frame.subarray(0, lane.length - 2)), lane.length - 2);
  return frame;
}

test('sizes are those of the specification', () => {
  assert.deepEqual([UP.length, UP.capacity, DOWN.length, DOWN.capacity], [32, 24, 24, 16]);
});

test('after 255 comes 1', () => {
  assert.equal(nextSeq(0), 1);
  assert.equal(nextSeq(1), 2);
  assert.equal(nextSeq(254), 255);
  assert.equal(nextSeq(255), 1);
});

test('a frame survives the round trip', () => {
  const frame = encodeFrame(DOWN, { sid: 3, toSid: 4, seq: 9, ack: 8, first: true, last: false, payload: [1, 2, 3] });
  assert.equal(frame.length, 24);
  assert.deepEqual(decodeFrame(DOWN, frame), {
    sid: 3,
    toSid: 4,
    seq: 9,
    ack: 8,
    first: true,
    last: false,
    closing: false,
    payload: Buffer.from([1, 2, 3]),
  });
});

test('a lane nobody has written is not a frame', () => {
  assert.equal(decodeFrame(UP, Buffer.alloc(32, 0xff)), null);
  assert.equal(decodeFrame(UP, Buffer.alloc(32, 0x00)), null);
  assert.equal(decodeFrame(DOWN, Buffer.alloc(24, 0xff)), null);
});

test('a frame of the other lane, or of the wrong size, is refused', () => {
  const up = encodeFrame(UP, { sid: 1 });
  const down = encodeFrame(DOWN, { sid: 1 });
  assert.equal(decodeFrame(DOWN, up), null);
  assert.equal(decodeFrame(UP, down), null);
  assert.equal(decodeFrame(UP, up.subarray(0, 31)), null);
  assert.equal(decodeFrame(UP, null), null);
});

test('every flipped bit is noticed', () => {
  const frame = encodeFrame(UP, { sid: 7, toSid: 9, seq: 1, ack: 0, first: true, last: true, payload: Buffer.from('hello') });
  for (let bit = 0; bit < frame.length * 8; bit++) {
    const damaged = Buffer.from(frame);
    damaged[bit >> 3] ^= 1 << (bit & 7);
    const read = decodeFrame(UP, damaged);
    // The only single bit that still reads is the one that makes it a closing frame... and that breaks the CRC.
    assert.equal(read, null, `bit ${bit}`);
  }
});

test('the rules beyond the CRC', () => {
  const zeroSid = refreshCrc(UP, Object.assign(encodeFrame(UP, { sid: 1 }), { 1: 0 }));
  assert.equal(decodeFrame(UP, zeroSid), null, 'sid 0');
  const tooLong = refreshCrc(UP, Object.assign(encodeFrame(UP, { sid: 1, seq: 1 }), { 5: 25 }));
  assert.equal(decodeFrame(UP, tooLong), null, 'length beyond the capacity');
  const dirtyPadding = refreshCrc(UP, Object.assign(encodeFrame(UP, { sid: 1, seq: 1, payload: [1] }), { 20: 9 }));
  assert.equal(decodeFrame(UP, dirtyPadding), null, 'a byte after the payload');
  const seqZeroWithData = refreshCrc(UP, Object.assign(encodeFrame(UP, { sid: 1 }), { 5: 0x41, 6: 5 }));
  assert.equal(decodeFrame(UP, seqZeroWithData), null, 'seq 0 with a payload');
  const seqZeroWithFlag = refreshCrc(UP, Object.assign(encodeFrame(UP, { sid: 1 }), { 5: 0x80 }));
  assert.equal(decodeFrame(UP, seqZeroWithFlag), null, 'seq 0 with a flag');
});

test('only the UP lane has a closing frame', () => {
  const closing = encodeFrame(UP, { sid: 5, toSid: 6, seq: 2, ack: 1, closing: true });
  assert.equal(closing[0], 0xc6);
  assert.equal(decodeFrame(UP, closing).closing, true);
  assert.throws(() => encodeFrame(DOWN, { sid: 5, closing: true }), RangeError);
});

test('the encoder refuses what does not fit', () => {
  assert.throws(() => encodeFrame(UP, { sid: 0 }), RangeError);
  assert.throws(() => encodeFrame(UP, { sid: 256 }), RangeError);
  assert.throws(() => encodeFrame(DOWN, { sid: 1, seq: 1, payload: Buffer.alloc(17) }), RangeError);
  assert.throws(() => encodeFrame(DOWN, { sid: 1, seq: 0, payload: [1] }), RangeError);
});
