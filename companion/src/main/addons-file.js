'use strict';

// The state file, AddOns.txt, as text (docs/BRIDGE.md, section 1). Pure.
//
// The text is handled as a "latin1" string: one character per byte, so every
// line this module does not own goes back to disk byte for byte whatever
// encoding its addon name uses.

const { UP, DOWN } = require('./frame');

const LINK_COUNT = 448;
const SLOT_COUNT = 128;
const UP_FIRST = 1; // Link001 ... Link256
const DOWN_FIRST = 257; // Link257 ... Link448

function pad3(n) {
  return String(n).padStart(3, '0');
}

function linkName(n) {
  return `GuildListeningParty_Link${pad3(n)}`;
}

function slotName(n) {
  return `GuildListeningParty_Slot${pad3(n)}`;
}

const INBOX_FOLDER = 'GuildListeningParty_Inbox';
const INBOX_FILE = 'Inbox.lua';

function laneIndex(first, bits) {
  const map = new Map();
  for (let i = 0; i < bits; i++) {
    map.set(linkName(first + i), i);
  }
  return map;
}

const UP_INDEX = laneIndex(UP_FIRST, UP.length * 8);
const DOWN_INDEX = laneIndex(DOWN_FIRST, DOWN.length * 8);

const LINE = /^([^:\r\n]+):[ \t]*([^\r\n]*?)[ \t]*$/;

/** A read that is empty, or does not end with a line end, is the game still writing. */
function isComplete(text) {
  return typeof text === 'string' && text.length > 0 && text.endsWith('\n');
}

function newlineOf(text) {
  return text.includes('\r\n') ? '\r\n' : '\n';
}

/** Splits into lines that keep their own line end. */
function splitLines(text) {
  const lines = [];
  let start = 0;
  while (start < text.length) {
    const end = text.indexOf('\n', start);
    if (end === -1) {
      lines.push(text.slice(start));
      break;
    }
    lines.push(text.slice(start, end + 1));
    start = end + 1;
  }
  return lines;
}

function readLane(lines, index, byteLength) {
  // A helper with no line is enabled: the lane starts as all ones.
  const bytes = Buffer.alloc(byteLength, 0xff);
  const seen = new Set();
  for (const line of lines) {
    const match = LINE.exec(line.replace(/\r?\n$/, ''));
    if (!match) {
      continue;
    }
    const bit = index.get(match[1]);
    // When the game wrote a helper twice, the first line is the one read.
    if (bit === undefined || seen.has(bit)) {
      continue;
    }
    seen.add(bit);
    if (match[2] === 'disabled') {
      bytes[bit >> 3] &= ~(1 << (bit & 7));
    }
  }
  return bytes;
}

/** The two lanes as raw frame bytes: { up: Buffer(32), down: Buffer(24) }. */
function parseLanes(text) {
  const lines = splitLines(text);
  return {
    up: readLane(lines, UP_INDEX, UP.length),
    down: readLane(lines, DOWN_INDEX, DOWN.length),
  };
}

/**
 * The text with the DOWN lane saying `frame`. Every other line is kept byte
 * for byte, a DOWN helper's line is only touched when it says the wrong
 * thing, and a DOWN helper with no line gets one appended. Line ends are
 * those the file already uses.
 */
function replaceDown(text, frame) {
  if (!frame || frame.length !== DOWN.length) {
    throw new RangeError('wrong frame size for the DOWN lane');
  }
  const newline = newlineOf(text);
  const want = (bit) => ((frame[bit >> 3] >> (bit & 7)) & 1 ? 'enabled' : 'disabled');
  const seen = new Set();
  const out = [];
  for (const line of splitLines(text)) {
    const ending = /\r?\n$/.exec(line);
    const body = ending ? line.slice(0, ending.index) : line;
    const match = LINE.exec(body);
    const bit = match ? DOWN_INDEX.get(match[1]) : undefined;
    if (bit === undefined) {
      out.push(line);
      continue;
    }
    seen.add(bit);
    if (match[2] === want(bit)) {
      out.push(line);
    } else {
      out.push(`${match[1]}: ${want(bit)}${ending ? ending[0] : ''}`);
    }
  }
  let result = out.join('');
  if (result.length > 0 && !result.endsWith('\n')) {
    result += newline;
  }
  for (const [name, bit] of DOWN_INDEX) {
    if (!seen.has(bit)) {
      result += `${name}: ${want(bit)}${newline}`;
    }
  }
  return result;
}

/** The same for the UP lane: only the game side writes it, so tests use this. */
function replaceUp(text, frame) {
  if (!frame || frame.length !== UP.length) {
    throw new RangeError('wrong frame size for the UP lane');
  }
  const newline = newlineOf(text);
  const want = (bit) => ((frame[bit >> 3] >> (bit & 7)) & 1 ? 'enabled' : 'disabled');
  const seen = new Set();
  const out = [];
  for (const line of splitLines(text)) {
    const ending = /\r?\n$/.exec(line);
    const body = ending ? line.slice(0, ending.index) : line;
    const match = LINE.exec(body);
    const bit = match ? UP_INDEX.get(match[1]) : undefined;
    if (bit === undefined) {
      out.push(line);
      continue;
    }
    seen.add(bit);
    out.push(match[2] === want(bit) ? line : `${match[1]}: ${want(bit)}${ending ? ending[0] : ''}`);
  }
  let result = out.join('');
  if (result.length > 0 && !result.endsWith('\n')) {
    result += newline;
  }
  for (const [name, bit] of UP_INDEX) {
    if (!seen.has(bit)) {
      result += `${name}: ${want(bit)}${newline}`;
    }
  }
  return result;
}

module.exports = {
  LINK_COUNT,
  SLOT_COUNT,
  UP_FIRST,
  DOWN_FIRST,
  INBOX_FOLDER,
  INBOX_FILE,
  linkName,
  slotName,
  isComplete,
  newlineOf,
  parseLanes,
  replaceDown,
  replaceUp,
};
