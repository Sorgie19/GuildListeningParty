'use strict';

// The messages of the bridge (docs/BRIDGE.md, section 7). Pure.
//
// Decoders return null for anything that does not fit: an unknown type, a
// short message, a number out of range. Nothing read from the file is
// trusted. Extra bytes after the fields of a known type are ignored.

const { isVideoId, isListId } = require('./youtube-url');

const PROTOCOL = 1;

const UP_TYPE = Object.freeze({
  HELLO: 0x01,
  PING: 0x02,
  STATE: 0x03,
  RESOLVE: 0x04,
  OPEN: 0x05,
  BULKACK: 0x06,
  VIDEO: 0x07,
  SIGNIN: 0x10,
  SIGNOUT: 0x11,
  LIST: 0x12,
  SEARCH: 0x13,
  GSEND: 0x14,
  GFOLLOW: 0x15,
  GLIST: 0x16,
  GREPORT: 0x17,
});

const DOWN_TYPE = Object.freeze({
  HELLO: 0x81,
  STATUS: 0x82,
  RESOLVED: 0x83,
  BULK: 0x84,
  ACCOUNT: 0x85,
  ITEMS: 0x86,
  GRECV: 0x87,
  GSTATUS: 0x88,
});

const PLAYER = Object.freeze({ IDLE: 0, LOADING: 1, PLAYING: 2, BUFFERING: 3, FAILED: 4, FINISHED: 5 });
const REASON = Object.freeze({ NONE: 0, NOT_FOUND: 1, NOT_ALLOWED: 2, PREVIEW: 3, OFFLINE: 4, NO_START: 5 });
// VIDEO: a YouTube video; VIDEO_UNPLAYABLE: one that cannot be played outside
// YouTube; VIDEO_LIST: a YouTube playlist, whose videos follow in ITEMS (docs/YOUTUBE.md).
const RESOLVED = Object.freeze({
  TRACK: 0,
  PLAYLIST: 1,
  NOT_FOUND: 2,
  NOT_SOUNDCLOUD: 3,
  FAILED: 4,
  NOT_PLAYABLE: 5,
  LIKES: 6,
  VIDEO: 7,
  VIDEO_UNPLAYABLE: 8,
  VIDEO_LIST: 9,
});
const ITEMS = Object.freeze({ OK: 0, NOT_SIGNED_IN: 1, FAILED: 2, MORE: 3 });
const LIST = Object.freeze({ PLAYLISTS: 1, LIKES: 2, UPLOADS: 3, PLAYLIST_TRACKS: 4, FOLLOWING: 5 });
const ACCESS = Object.freeze({ PLAYABLE: 0, PREVIEW: 1, BLOCKED: 2 });
// GSTATUS: how publishing the player's own global station goes (docs/GLOBAL.md).
const GLOBAL = Object.freeze({ LISTED: 0, SIGNIN: 1, NAME: 2, TAKEN: 3, BANNED: 4, OFFLINE: 5, ENDED: 6, RATE: 7, FULL: 8 });
const REPORT_REASONS = Object.freeze({ 1: 'name', 2: 'music', 3: 'spam', 4: 'other' });

const MAX_ID = 2 ** 48 - 1;
const MAX_URL_BYTES = 300;
const MAX_QUERY_BYTES = 80;
const MAX_TITLE_BYTES = 80;
const MAX_ARTIST_BYTES = 40;
const MAX_ITEMS = 500;
const MAX_LANE_MESSAGE = 4096;
const MAX_BULK_MESSAGE = 262144;
// One station-protocol message (docs/PROTOCOL.md), carried for the global room.
const MAX_STATION_TEXT = 255;
// A global station's number is the realm time it began, in epoch seconds.
const MAX_STATION = 2 ** 32 - 1;
const MAX_DJ_BYTES = 40;
const MAX_SENDER_BYTES = 24;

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

/** A global DJ's key: "sc" and their SoundCloud user number. */
function validSender(value) {
  return typeof value === 'string' && /^sc[0-9]{1,20}$/.test(value);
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
  /** "This number is that video" (docs/YOUTUBE.md, section 3). */
  video({ track, video }) {
    return Buffer.concat([Buffer.from([UP_TYPE.VIDEO]), uint(track, 6), str(video)]);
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
  gsend({ text }) {
    return Buffer.concat([Buffer.from([UP_TYPE.GSEND]), Buffer.from(text, 'utf8')]);
  },
  gfollow({ station }) {
    return Buffer.concat([Buffer.from([UP_TYPE.GFOLLOW]), uint(station, 4)]);
  },
  glist({ req }) {
    return Buffer.concat([Buffer.from([UP_TYPE.GLIST]), uint(req, 1)]);
  },
  greport({ station, reason }) {
    return Buffer.concat([Buffer.from([UP_TYPE.GREPORT]), uint(station, 4), uint(reason, 1)]);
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
    case UP_TYPE.VIDEO: {
      const track = reader.uint(6);
      const video = reader.str();
      // Whether the number is that video's is for the Controller to say.
      if (track < 1 || !isVideoId(video)) {
        return null;
      }
      message = { type: 'VIDEO', track, video };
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
    case UP_TYPE.GSEND: {
      const length = bytes.length - reader.at;
      const text = reader.rest();
      if (length < 1 || length > MAX_STATION_TEXT) {
        return null;
      }
      message = { type: 'GSEND', text };
      break;
    }
    case UP_TYPE.GFOLLOW:
      message = { type: 'GFOLLOW', station: reader.uint(4) };
      break;
    case UP_TYPE.GLIST:
      message = { type: 'GLIST', req: reader.uint(1) };
      break;
    case UP_TYPE.GREPORT: {
      const station = reader.uint(4);
      const reason = reader.uint(1);
      if (station < 1 || !REPORT_REASONS[reason]) {
        return null;
      }
      message = { type: 'GREPORT', station, reason };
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
  if (item.kind === 'station') {
    // A global station (docs/GLOBAL.md): G, station, listeners, track,
    // startAt, duration, sender, dj, name, title, artist.
    return (
      `G\t${item.station}\t${item.listeners}\t${item.track}\t${item.startAt}\t${item.duration}\t` +
      `${item.sender}\t${sanitizeText(item.dj, MAX_DJ_BYTES)}\t${sanitizeText(item.name, 96)}\t` +
      `${sanitizeText(item.title, MAX_TITLE_BYTES)}\t${sanitizeText(item.artist, MAX_ARTIST_BYTES)}\n`
    );
  }
  if (item.kind === 'playlist') {
    return `P\t${item.id}\t${item.trackCount || 0}\t${sanitizeText(item.title, MAX_TITLE_BYTES)}\n`;
  }
  if (item.kind === 'video') {
    // A video of a YouTube playlist (docs/YOUTUBE.md): its id in the place of
    // a number, and either playable (0) or not (2).
    const blocked = item.access === ACCESS.BLOCKED;
    return (
      `Y\t${item.video}\t${item.durationS}\t${blocked ? ACCESS.BLOCKED : ACCESS.PLAYABLE}\t` +
      `${sanitizeText(item.title, MAX_TITLE_BYTES)}\t${sanitizeText(item.artist, MAX_ARTIST_BYTES)}\n`
    );
  }
  const access = Number.isInteger(item.access) && item.access >= 0 && item.access <= 2 ? item.access : ACCESS.PLAYABLE;
  return (
    `T\t${item.id}\t${item.durationS}\t${access}\t` +
    `${sanitizeText(item.title, MAX_TITLE_BYTES)}\t${sanitizeText(item.artist, MAX_ARTIST_BYTES)}\n`
  );
}

const wholeNumber = (value, max) => Number.isInteger(value) && value >= 0 && value <= max;

function usableItem(item) {
  if (item && item.kind === 'station') {
    return (
      wholeNumber(item.station, MAX_STATION) &&
      item.station >= 1 &&
      wholeNumber(item.listeners, 9999) &&
      wholeNumber(item.track, 9999999999999) &&
      wholeNumber(item.startAt, MAX_STATION) &&
      wholeNumber(item.duration, 0xffffff) &&
      validSender(item.sender)
    );
  }
  if (item && item.kind === 'video') {
    return isVideoId(item.video) && Number.isInteger(item.durationS) && item.durationS >= 1 && item.durationS <= 0xffffff;
  }
  if (!item || !validId(item.id)) {
    return false;
  }
  if (item.kind === 'playlist') {
    return true;
  }
  return Number.isInteger(item.durationS) && item.durationS >= 1 && item.durationS <= 0xffffff;
}

const encodeDown = {
  hello({ major, minor, patch, signedIn, signInAvailable, globalAvailable, youtubeAvailable }) {
    return Buffer.concat([
      Buffer.from([DOWN_TYPE.HELLO, PROTOCOL]),
      uint(major, 1),
      uint(minor, 1),
      uint(patch, 1),
      Buffer.from([(signedIn ? 1 : 0) | (signInAvailable ? 2 : 0) | (globalAvailable ? 4 : 0) | (youtubeAvailable ? 8 : 0)]),
    ]);
  },
  /** One station-protocol message of the followed global station. */
  grecv({ sender, dj, text }) {
    return Buffer.concat([
      Buffer.from([DOWN_TYPE.GRECV]),
      str(sender),
      str(sanitizeText(dj, MAX_DJ_BYTES)),
      Buffer.from(text, 'utf8'),
    ]);
  },
  gstatus({ station, result, listeners = 0 }) {
    return Buffer.concat([
      Buffer.from([DOWN_TYPE.GSTATUS]),
      uint(station, 4),
      uint(result, 1),
      uint(Math.min(listeners, 0xffff), 2),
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
  resolved({ req, status, track = 0, durationS = 0, title = '', artist = '', video = '', list = '' }) {
    if (status === RESOLVED.VIDEO_UNPLAYABLE) {
      // No other fields are read.
      return Buffer.concat([Buffer.from([DOWN_TYPE.RESOLVED]), uint(req, 1), uint(status, 1)]);
    }
    const parts = [
      Buffer.from([DOWN_TYPE.RESOLVED]),
      uint(req, 1),
      uint(status, 1),
      uint(track, 6),
      uint(durationS, 3),
      str(sanitizeText(title, MAX_TITLE_BYTES)),
      str(sanitizeText(artist, MAX_ARTIST_BYTES)),
    ];
    if (status === RESOLVED.VIDEO) {
      // Added to the end: the video's id, which its number cannot say.
      if (!isVideoId(video)) {
        throw new RangeError('not a video id');
      }
      parts.push(str(video));
    }
    if (status === RESOLVED.VIDEO_LIST) {
      // Added to the end: the playlist's id.
      if (!isListId(list)) {
        throw new RangeError('not a playlist id');
      }
      parts.push(str(list));
    }
    return Buffer.concat(parts);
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
   * say "more follows", and with `more` the last one too (a list sent as it
   * is found out, of which this is not the end). At most 500 items; ones
   * that cannot be described (no id, no length) are left out.
   */
  items({ req, items, maxBytes = MAX_LANE_MESSAGE, more = false }) {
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
      encodeDown.itemsRaw({ req, status: index === bodies.length - 1 && !more ? ITEMS.OK : ITEMS.MORE, body: text }),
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
    } else if (fields[0] === 'Y' && fields.length >= 6) {
      items.push({ kind: 'video', video: fields[1], durationS: Number(fields[2]), access: Number(fields[3]), title: fields[4], artist: fields[5] });
    } else if (fields[0] === 'G' && fields.length >= 11) {
      items.push({
        kind: 'station',
        station: Number(fields[1]),
        listeners: Number(fields[2]),
        track: Number(fields[3]),
        startAt: Number(fields[4]),
        duration: Number(fields[5]),
        sender: fields[6],
        dj: fields[7],
        name: fields[8],
        title: fields[9],
        artist: fields[10],
      });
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
      message = {
        type: 'HELLO',
        proto,
        major,
        minor,
        patch,
        signedIn: (flags & 1) !== 0,
        signInAvailable: (flags & 2) !== 0,
        globalAvailable: (flags & 4) !== 0,
      };
      // Only an app that plays YouTube videos says so (docs/YOUTUBE.md): the
      // HELLO of an older one reads as it always did.
      if (flags & 8) {
        message.youtubeAvailable = true;
      }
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
      if (reader.ok && status === RESOLVED.VIDEO_UNPLAYABLE) {
        // Nothing follows, and nothing that did would be read.
        message = { type: 'RESOLVED', req, status, track: 0, durationS: 0, title: '', artist: '' };
        break;
      }
      const track = reader.uint(6);
      const durationS = reader.uint(3);
      const title = reader.str();
      const artist = reader.str();
      message = { type: 'RESOLVED', req, status, track, durationS, title, artist };
      if (status === RESOLVED.VIDEO) {
        message.video = reader.str();
      }
      if (status === RESOLVED.VIDEO_LIST) {
        message.list = reader.str();
      }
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
    case DOWN_TYPE.GRECV: {
      const sender = reader.str();
      const dj = reader.str();
      const text = reader.rest();
      message = { type: 'GRECV', sender, dj, text };
      break;
    }
    case DOWN_TYPE.GSTATUS: {
      const station = reader.uint(4);
      const result = reader.uint(1);
      const listeners = reader.uint(2);
      message = { type: 'GSTATUS', station, result, listeners };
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
  GLOBAL,
  REPORT_REASONS,
  MAX_ID,
  MAX_STATION_TEXT,
  MAX_STATION,
  MAX_DJ_BYTES,
  MAX_SENDER_BYTES,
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
  validSender,
  encodeUp,
  decodeUp,
  encodeDown,
  decodeDown,
  parseItemsBody,
  parseVersion,
};
