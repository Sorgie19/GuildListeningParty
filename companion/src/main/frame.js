'use strict';

// Frames of the bridge (docs/BRIDGE.md, section 2). Pure: no file access.

const UP = Object.freeze({ name: 'UP', length: 32, capacity: 24, magic: 0xc5, closingMagic: 0xc6 });
const DOWN = Object.freeze({ name: 'DOWN', length: 24, capacity: 16, magic: 0x5c, closingMagic: null });

const FIRST = 0x40;
const LAST = 0x80;
const LENGTH_MASK = 0x3f;

/** CRC-16/CCITT-FALSE: polynomial 0x1021, start 0xFFFF, no reversal, no final XOR. */
function crc16(bytes) {
  let crc = 0xffff;
  for (let i = 0; i < bytes.length; i++) {
    crc ^= bytes[i] << 8;
    for (let bit = 0; bit < 8; bit++) {
      crc = crc & 0x8000 ? ((crc << 1) ^ 0x1021) & 0xffff : (crc << 1) & 0xffff;
    }
  }
  return crc;
}

/** The number after `n`: after 255 comes 1. */
function nextSeq(n) {
  return (n % 255) + 1;
}

function isByte(value) {
  return Number.isInteger(value) && value >= 0 && value <= 255;
}

/**
 * Builds a frame. `fields`: sid, toSid, seq, ack, first, last, payload
 * (Buffer or array of bytes), closing (UP only). Throws on values that do
 * not fit: that is a bug in the caller, never something to send.
 */
function encodeFrame(lane, fields) {
  const payload = Buffer.from(fields.payload || []);
  const { sid, toSid = 0, seq = 0, ack = 0 } = fields;
  if (!isByte(sid) || sid === 0 || !isByte(toSid) || !isByte(seq) || !isByte(ack)) {
    throw new RangeError('frame field out of range');
  }
  if (payload.length > lane.capacity) {
    throw new RangeError('payload too long for the lane');
  }
  if (seq === 0 && (payload.length > 0 || fields.first || fields.last)) {
    throw new RangeError('a frame with seq 0 carries nothing');
  }
  if (fields.closing && lane.closingMagic === null) {
    throw new RangeError('this lane has no closing frame');
  }
  const frame = Buffer.alloc(lane.length);
  frame[0] = fields.closing ? lane.closingMagic : lane.magic;
  frame[1] = sid;
  frame[2] = toSid;
  frame[3] = seq;
  frame[4] = ack;
  frame[5] = payload.length | (fields.first ? FIRST : 0) | (fields.last ? LAST : 0);
  payload.copy(frame, 6);
  frame.writeUInt16BE(crc16(frame.subarray(0, lane.length - 2)), lane.length - 2);
  return frame;
}

/**
 * Reads a frame. Returns null for anything that is not a valid frame of the
 * lane (a lane nobody has written reads as all ones and fails the magic).
 */
function decodeFrame(lane, bytes) {
  if (!bytes || bytes.length !== lane.length) {
    return null;
  }
  const magic = bytes[0];
  const closing = lane.closingMagic !== null && magic === lane.closingMagic;
  if (magic !== lane.magic && !closing) {
    return null;
  }
  const sid = bytes[1];
  if (sid === 0) {
    return null;
  }
  const ctl = bytes[5];
  const length = ctl & LENGTH_MASK;
  if (length > lane.capacity) {
    return null;
  }
  for (let i = 6 + length; i < lane.length - 2; i++) {
    if (bytes[i] !== 0) {
      return null;
    }
  }
  const crc = (bytes[lane.length - 2] << 8) | bytes[lane.length - 1];
  if (crc !== crc16(bytes.subarray(0, lane.length - 2))) {
    return null;
  }
  const seq = bytes[3];
  const first = (ctl & FIRST) !== 0;
  const last = (ctl & LAST) !== 0;
  if (seq === 0 && (length !== 0 || first || last)) {
    return null;
  }
  return {
    sid,
    toSid: bytes[2],
    seq,
    ack: bytes[4],
    first,
    last,
    closing,
    payload: Buffer.from(bytes.subarray(6, 6 + length)),
  };
}

module.exports = { UP, DOWN, crc16, nextSeq, encodeFrame, decodeFrame };
