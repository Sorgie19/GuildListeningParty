'use strict';

// The messages of the bridge (docs/BRIDGE.md, section 7). Pure.
//
// Decoders return null for anything that does not fit: an unknown type, a
// short message, a number out of range. Nothing read from the file is
// trusted. Extra bytes after the fields of a known type are ignored.

const PROTOCOL = 1;

const UP_TYPE = Object.freeze({
  HELLO: 0x01,
  PING: 0x02,
  STATE: 0x03,
  RESOLVE: 0x04,
  OPEN: 0x05,
  BULKACK: 0x06,
  SIGNIN: 0x10,
  SIGNOUT: 0x11,
  LIST: 0x12,
  SEARCH: 0x13,
});

const DOWN_TYPE = Object.freeze({
  HELLO: 0x81,
  STATUS: 0x82,
  RESOLVED: 0x83,
  BULK: 0x84,
  ACCOUNT: 0x85,
  ITEMS: 0x86,
});

const PLAYER = Object.freeze({ IDLE: 0, LOADING: 1, PLAYING: 2, BUFFERING: 3, FAILED: 4, FINISHED: 5 });
const REASON = Object.freeze({ NONE: 0, NOT_FOUND: 1, NOT_ALLOWED: 2, PREVIEW: 3, OFFLINE: 4, NO_START: 5 });
const RESOLVED = Object.freeze({ TRACK: 0, PLAYLIST: 1, NOT_FOUND: 2, NOT_SOUNDCLOUD: 3, FAILED: 4, NOT_PLAYABLE: 5, LIKES: 6 });
const ITEMS = Object.freeze({ OK: 0, NOT_SIGNED_IN: 1, FAILED: 2, MORE: 3 });
const LIST = Object.freeze({ PLAYLISTS: 1, LIKES: 2, UPLOADS: 3, PLAYLIST_TRACKS: 4, FOLLOWING: 5 });
const ACCESS = Object.freeze({ PLAYABLE: 0, PREVIEW: 1, BLOCKED: 2 });

const MAX_ID = 2 ** 48 - 1;
const MAX_URL_BYTES = 300;
const MAX_QUERY_BYTES = 80;
const MAX_TITLE_BYTES = 80;
const MAX_ARTIST_BYTES = 40;
const MAX_ITEMS = 500;
const MAX_LANE_MESSAGE = 4096;
const MAX_BULK_MESSAGE = 262144;

// ---------------------------------------------------------------------------
// Bytes
// ---------------------------------------------------------------------------

function uint(value, size) {
  if (!Number.isInteger(value) || value < 0 || value > 2 ** (8 * size) - 1) {
    throw new RangeError(`number does not fit ${size} byte(s): ${value}`);
  }
  const out = Buffer.alloc(size);
  out.writeUIntBE(value, 0, size);
  return out;
}

function str(text) {
  const bytes = Buffer.from(String(text), 'utf8');
  if (bytes.length > 255) {
    throw new RangeError('text does not fit a str');
  }
  return Buffer.concat([Buffer.from([bytes.length]), bytes]);
}

const strictUtf8 = new TextDecoder('utf-8', { fatal: true });

function utf8(bytes) {
  try {
    return strictUtf8.decode(bytes);
  } catch {
    return null;
  }
}

class Reader {
  constructor(bytes) {
    this.bytes = bytes;
    this.at = 0;
    this.ok = true;
  }

  uint(size) {
    if (!this.ok || this.at + size > this.bytes.length) {
      this.ok = false;
      return 0;
    }
    const value = this.bytes.readUIntBE(this.at, size);
    this.at += size;
    return value;
  }

  str() {
    const length = this.uint(1);
    if (!this.ok || this.at + length > this.bytes.length) {
      this.ok = false;
      return '';
    }
    const text = utf8(this.bytes.subarray(this.at, this.at + length));
    this.at += length;
    if (text === null) {
      this.ok = false;
      return '';
    }
    return text;
  }

  rest() {
    const text = this.ok ? utf8(this.bytes.subarray(this.at)) : null;
    this.at = this.bytes.length;
    if (text === null) {
      this.ok = false;
      return '';
    }
    return text;
  }
}

// ---------------------------------------------------------------------------
// Text shown to the player
// ---------------------------------------------------------------------------

// Tabs, line ends and every other control character (C0, DEL, C1, and the
// two Unicode line separators), built from code points so that this file
// holds none of them.
const CONTROL_CHARACTERS = new RegExp(
  `[${[[0x00, 0x1f], [0x7f, 0x9f], [0x2028, 0x2029]]
    .map(([from, to]) => `\\u${from.toString(16).padStart(4, '0')}-\\u${to.toString(16).padStart(4, '0')}`)
    .join('')}]`,
  'g',
);

/**
 * Removes tabs, line ends and control characters, and cuts to `maxBytes` of
 * UTF-8 on a character boundary.
 */
function sanitizeText(text, maxBytes) {
  const clean = String(text == null ? '' : text)
    .replace(CONTROL_CHARACTERS, ' ')
    .replace(/ {2,}/g, ' ')
    .trim();
  let bytes = 0;
  let out = '';
  for (const character of clean) {
    const size = Buffer.byteLength(character, 'utf8');
    if (bytes + size > maxBytes) {
      break;
    }
    bytes += size;
    out += character;
  }
  return out.trim();
}

function validId(value) {
  return Number.isInteger(value) && value >= 1 && value <= MAX_ID;
}

// ---------------------------------------------------------------------------
// Addon to app
// ---------------------------------------------------------------------------

function encodeSlot(slot) {
  return Buffer.concat([uint(slot.track, 6), uint(slot.startAtMs, 6), uint(slot.durationS, 3), uint(slot.offsetS || 0, 3)]);
}

function readSlot(reader) {
  const slot = {
    track: reader.uint(6),
    startAtMs: reader.uint(6),
    durationS: reader.uint(3),
    offsetS: reader.uint(3),
  };
  if (!reader.ok || slot.track < 1 || slot.startAtMs < 1 || slot.durationS < 1 || slot.offsetS >= slot.durationS) {
    reader.ok = false;
    return null;
  }
  return slot;
}

const encodeUp = {
  hello({ major, minor, patch, slotsLeft, calibrated }) {
    return Buffer.concat([
      Buffer.from([UP_TYPE.HELLO, PROTOCOL]),
      uint(major, 1),
      uint(minor, 1),
      uint(patch, 1),
      uint(slotsLeft, 1),
      Buffer.from([calibrated ? 1 : 0]),
    ]);
  },
  ping({ calibrated, realmMs }) {
    return Buffer.concat([Buffer.from([UP_TYPE.PING, calibrated ? 1 : 0]), uint(realmMs, 6)]);
  },
  state({ current, next, muted, volume }) {
    const flags = (current ? 1 : 0) | (next ? 2 : 0) | (muted ? 4 : 0);
    const parts = [Buffer.from([UP_TYPE.STATE, flags]), uint(volume, 1)];
    if (current) {
      parts.push(encodeSlot(current));
    }
    if (next) {
      parts.push(encodeSlot(next));
    }
    return Buffer.concat(parts);
  },
  resolve({ req, url }) {
    return Buffer.concat([Buffer.from([UP_TYPE.RESOLVE]), uint(req, 1), Buffer.from(url, 'utf8')]);
  },
  open({ track }) {
    return Buffer.concat([Buffer.from([UP_TYPE.OPEN]), uint(track, 6)]);
  },
  bulkAck({ serial, ok, slotsLeft }) {
    return Buffer.concat([Buffer.from([UP_TYPE.BULKACK]), uint(serial, 2), Buffer.from([ok ? 1 : 0]), uint(slotsLeft, 1)]);
  },
  signIn() {
    return Buffer.from([UP_TYPE.SIGNIN]);
  },
  signOut() {
    return Buffer.from([UP_TYPE.SIGNOUT]);
  },
  list({ req, kind, playlist = 0 }) {
    return Buffer.concat([Buffer.from([UP_TYPE.LIST]), uint(req, 1), uint(kind, 1), uint(playlist, 6)]);
  },
  search({ req, query }) {
    return Buffer.concat([Buffer.from([UP_TYPE.SEARCH]), uint(req, 1), Buffer.from(query, 'utf8')]);
  },
};

/** Decodes a message the addon sent. Returns { type: 'HELLO' | ..., fields } or null. */
function decodeUp(bytes) {
  if (!bytes || bytes.length < 1) {
    return null;
  }
  const reader = new Reader(bytes);
  const type = reader.uint(1);
  let message = null;
  switch (type) {
    case UP_TYPE.HELLO: {
      const proto = reader.uint(1);
      const major = reader.uint(1);
      const minor = reader.uint(1);
      const patch = reader.uint(1);
      const slotsLeft = reader.uint(1);
      const flags = reader.uint(1);
      message = { type: 'HELLO', proto, major, minor, patch, slotsLeft, calibrated: (flags & 1) !== 0 };
      break;
    }
    case UP_TYPE.PING: {
      const flags = reader.uint(1);
      const realmMs = reader.uint(6);
      if (realmMs < 1) {
        return null;
      }
      message = { type: 'PING', calibrated: (flags & 1) !== 0, realmMs };
      break;
    }
    case UP_TYPE.STATE: {
      const flags = reader.uint(1);
      const volume = reader.uint(1);
      if (!reader.ok || volume > 100) {
        return null;
      }
      const current = flags & 1 ? readSlot(reader) : null;
      const next = flags & 2 ? readSlot(reader) : null;
      message = { type: 'STATE', current, next, muted: (flags & 4) !== 0, volume };
      break;
    }
    case UP_TYPE.RESOLVE: {
      const req = reader.uint(1);
      const length = bytes.length - reader.at;
      const url = reader.rest();
      if (length < 1 || length > MAX_URL_BYTES) {
        return null;
      }
      message = { type: 'RESOLVE', req, url };
      break;
    }
    case UP_TYPE.OPEN: {
      const track = reader.uint(6);
      if (track < 1) {
        return null;
      }
      message = { type: 'OPEN', track };
      break;
    }
    case UP_TYPE.BULKACK: {
      const serial = reader.uint(2);
      const ok = reader.uint(1);
      const slotsLeft = reader.uint(1);
      if (ok > 1) {
        return null;
      }
      message = { type: 'BULKACK', serial, ok: ok === 1, slotsLeft };
      break;
    }
    case UP_TYPE.SIGNIN:
      message = { type: 'SIGNIN' };
      break;
    case UP_TYPE.SIGNOUT:
      message = { type: 'SIGNOUT' };
      break;
    case UP_TYPE.LIST: {
      const req = reader.uint(1);
      const kind = reader.uint(1);
      const playlist = reader.uint(6);
      if (kind < 1 || kind > 5 || (kind === LIST.PLAYLIST_TRACKS && playlist < 1)) {
        return null;
      }
      message = { type: 'LIST', req, kind, playlist: kind === LIST.PLAYLIST_TRACKS ? playlist : 0 };
      break;
    }
    case UP_TYPE.SEARCH: {
      const req = reader.uint(1);
      const length = bytes.length - reader.at;
      const query = reader.rest();
      if (length < 1 || length > MAX_QUERY_BYTES) {
        return null;
      }
      message = { type: 'SEARCH', req, query };
      break;
    }
    default:
      return null;
  }
  return reader.ok ? message : null;
}

// ---------------------------------------------------------------------------
// App to addon
// ---------------------------------------------------------------------------

function itemLine(item) {
  if (item.kind === 'playlist') {
    return `P\t${item.id}\t${item.trackCount || 0}\t${sanitizeText(item.title, MAX_TITLE_BYTES)}\n`;
  }
  const access = Number.isInteger(item.access) && item.access >= 0 && item.access <= 2 ? item.access : ACCESS.PLAYABLE;
  return (
    `T\t${item.id}\t${item.durationS}\t${access}\t` +
    `${sanitizeText(item.title, MAX_TITLE_BYTES)}\t${sanitizeText(item.artist, MAX_ARTIST_BYTES)}\n`
  );
}

function usableItem(item) {
  if (!item || !validId(item.id)) {
    return false;
  }
  if (item.kind === 'playlist') {
    return true;
  }
  return Number.isInteger(item.durationS) && item.durationS >= 1 && item.durationS <= 0xffffff;
}

const encodeDown = {
  hello({ major, minor, patch, signedIn, signInAvailable }) {
    return Buffer.concat([
      Buffer.from([DOWN_TYPE.HELLO, PROTOCOL]),
      uint(major, 1),
      uint(minor, 1),
      uint(patch, 1),
      Buffer.from([(signedIn ? 1 : 0) | (signInAvailable ? 2 : 0)]),
    ]);
  },
  status({ player, track = 0, reason = 0, signedIn, clockKnown }) {
    return Buffer.concat([
      Buffer.from([DOWN_TYPE.STATUS]),
      uint(player, 1),
      uint(track, 6),
      uint(reason, 1),
      Buffer.from([(signedIn ? 1 : 0) | (clockKnown ? 2 : 0)]),
    ]);
  },
  resolved({ req, status, track = 0, durationS = 0, title = '', artist = '' }) {
    return Buffer.concat([
      Buffer.from([DOWN_TYPE.RESOLVED]),
      uint(req, 1),
      uint(status, 1),
      uint(track, 6),
      uint(durationS, 3),
      str(sanitizeText(title, MAX_TITLE_BYTES)),
      str(sanitizeText(artist, MAX_ARTIST_BYTES)),
    ]);
  },
  bulk({ serial, length, crc }) {
    return Buffer.concat([Buffer.from([DOWN_TYPE.BULK]), uint(serial, 2), uint(length, 3), uint(crc, 2)]);
  },
  account({ signedIn, username = '' }) {
    return Buffer.concat([
      Buffer.from([DOWN_TYPE.ACCOUNT, signedIn ? 1 : 0]),
      str(sanitizeText(signedIn ? username : '', MAX_ARTIST_BYTES)),
    ]);
  },
  /** One ITEMS message with a ready-made body. */
  itemsRaw({ req, status, body = '' }) {
    return Buffer.concat([Buffer.from([DOWN_TYPE.ITEMS]), uint(req, 1), uint(status, 1), Buffer.from(body, 'utf8')]);
  },
  /**
   * A list as ITEMS messages of at most `maxBytes` each: all but the last
   * say "more follows". At most 500 items; ones that cannot be described
   * (no id, no length) are left out.
   */
  items({ req, items, maxBytes = MAX_LANE_MESSAGE }) {
    const lines = (items || []).filter(usableItem).slice(0, MAX_ITEMS).map(itemLine);
    const room = maxBytes - 3;
    const bodies = [];
    let body = '';
    let size = 0;
    for (const line of lines) {
      const bytes = Buffer.byteLength(line, 'utf8');
      if (size > 0 && size + bytes > room) {
        bodies.push(body);
        body = '';
        size = 0;
      }
      body += line;
      size += bytes;
    }
    bodies.push(body);
    return bodies.map((text, index) =>
      encodeDown.itemsRaw({ req, status: index === bodies.length - 1 ? ITEMS.OK : ITEMS.MORE, body: text }),
    );
  },
};

/** Parses an ITEMS body (the addon's side of it; used by tests and tools). */
function parseItemsBody(body) {
  const items = [];
  for (const line of body.split('\n')) {
    if (line === '') {
      continue;
    }
    const fields = line.split('\t');
    if (fields[0] === 'T' && fields.length >= 6) {
      items.push({
        kind: 'track',
        id: Number(fields[1]),
        durationS: Number(fields[2]),
        access: Number(fields[3]),
        title: fields[4],
        artist: fields[5],
      });
    } else if (fields[0] === 'P' && fields.length >= 4) {
      items.push({ kind: 'playlist', id: Number(fields[1]), trackCount: Number(fields[2]), title: fields[3] });
    }
  }
  return items;
}

/** Decodes a message the app sent (the addon's side; used by tests and tools). */
function decodeDown(bytes) {
  if (!bytes || bytes.length < 1) {
    return null;
  }
  const reader = new Reader(bytes);
  const type = reader.uint(1);
  let message = null;
  switch (type) {
    case DOWN_TYPE.HELLO: {
      const proto = reader.uint(1);
      const major = reader.uint(1);
      const minor = reader.uint(1);
      const patch = reader.uint(1);
      const flags = reader.uint(1);
      message = { type: 'HELLO', proto, major, minor, patch, signedIn: (flags & 1) !== 0, signInAvailable: (flags & 2) !== 0 };
      break;
    }
    case DOWN_TYPE.STATUS: {
      const player = reader.uint(1);
      const track = reader.uint(6);
      const reason = reader.uint(1);
      const flags = reader.uint(1);
      message = { type: 'STATUS', player, track, reason, signedIn: (flags & 1) !== 0, clockKnown: (flags & 2) !== 0 };
      break;
    }
    case DOWN_TYPE.RESOLVED: {
      const req = reader.uint(1);
      const status = reader.uint(1);
      const track = reader.uint(6);
      const durationS = reader.uint(3);
      const title = reader.str();
      const artist = reader.str();
      message = { type: 'RESOLVED', req, status, track, durationS, title, artist };
      break;
    }
    case DOWN_TYPE.BULK: {
      const serial = reader.uint(2);
      const length = reader.uint(3);
      const crc = reader.uint(2);
      message = { type: 'BULK', serial, length, crc };
      break;
    }
    case DOWN_TYPE.ACCOUNT: {
      const signedIn = reader.uint(1);
      const username = reader.str();
      message = { type: 'ACCOUNT', signedIn: signedIn === 1, username };
      break;
    }
    case DOWN_TYPE.ITEMS: {
      const req = reader.uint(1);
      const status = reader.uint(1);
      const body = reader.rest();
      message = { type: 'ITEMS', req, status, body };
      break;
    }
    default:
      return null;
  }
  return reader.ok ? message : null;
}

/** "0.1.0" as { major, minor, patch }, each 0 to 255. */
function parseVersion(text) {
  const match = /^(\d{1,3})\.(\d{1,3})\.(\d{1,3})/.exec(String(text || ''));
  const part = (value) => Math.min(255, Number(value) || 0);
  return match ? { major: part(match[1]), minor: part(match[2]), patch: part(match[3]) } : { major: 0, minor: 0, patch: 0 };
}

module.exports = {
  PROTOCOL,
  UP_TYPE,
  DOWN_TYPE,
  PLAYER,
  REASON,
  RESOLVED,
  ITEMS,
  LIST,
  ACCESS,
  MAX_ID,
  MAX_URL_BYTES,
  MAX_QUERY_BYTES,
  MAX_TITLE_BYTES,
  MAX_ARTIST_BYTES,
  MAX_ITEMS,
  MAX_LANE_MESSAGE,
  MAX_BULK_MESSAGE,
  uint,
  str,
  sanitizeText,
  validId,
  encodeUp,
  decodeUp,
  encodeDown,
  decodeDown,
  parseItemsBody,
  parseVersion,
};
