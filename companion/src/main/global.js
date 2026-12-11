'use strict';

// The global room (docs/GLOBAL.md): a station played for everybody who has
// the addon and the app, carried by this app and the website instead of the
// game's guild or party channel.
//
// - The player's own global station: the addon hands over its station
//   messages (GSEND); they are published on the website, signed with the
//   player's SoundCloud sign-in, and the addon hears how that goes
//   (GSTATUS).
// - The station the player follows (GFOLLOW): asked of the website every
//   few seconds and handed to the addon as the messages its DJ sent
//   (GRECV), as if they came through the guild channel.
// - The list of global stations (GLIST, answered with ITEMS), listening
//   (the addon's LISTEN messages, counted with a random number of this
//   app's own) and reports (GREPORT).
//
// No audio and no character name goes anywhere. Everything it needs is
// passed in, so the tests run it without Electron.

const crypto = require('node:crypto');
const { encodeDown, sanitizeText, validSender, GLOBAL, REPORT_REASONS, MAX_STATION_TEXT, MAX_STATION, MAX_DJ_BYTES } = require('./messages');
const { compareVersions } = require('./addon');

// How often the followed station is asked for.
const POLL_MS = 5000;
// Its programme is handed on at least this often, also when unchanged, so
// that the addon does not take the DJ for gone (it waits 75 s).
const STATE_REPEAT_MS = 25000;
// After a failure to publish, the newest of each message is tried again.
const RETRY_MS = 5000;
// The most station-protocol messages taken from one answer, and TRACKs remembered.
const MAX_MESSAGES = 16;
const MAX_TRACKS_SEEN = 16;
const MAX_STATIONS = 50;
// Addons newer than this know GSTATUS 8 (the global stations are full). An
// older one, still running in a game that was not restarted since the app
// updated it, is told ENDED instead: it goes off air too, with the nearest
// words it has.
const FULL_UNKNOWN_UP_TO = '0.8.0';
// What is published, and what is handed to the addon.
const PUBLISHED = new Set(['S', 'T', 'U', 'F', 'E']);
const FORWARDED = new Set(['S', 'T', 'U', 'F', 'E']);

// Control characters, built from code points so that this file holds none.
const CONTROL = new RegExp(`[\\u0000-\\u001f\\u007f-\\u009f]`);

/** The type, station number and fields of a station-protocol text, or null. */
function readStationText(text) {
  if (typeof text !== 'string' || text.length === 0 || Buffer.byteLength(text, 'utf8') > MAX_STATION_TEXT) {
    return null;
  }
  if (CONTROL.test(text)) {
    return null;
  }
  const fields = text.split(';');
  if (fields[0] !== '2' || fields.length < 3 || !/^[A-Z]$/.test(fields[1]) || !/^[0-9]{1,10}$/.test(fields[2])) {
    return null;
  }
  const station = Number(fields[2]);
  if (station < 1 || station > MAX_STATION) {
    return null;
  }
  return { type: fields[1], station, fields: fields.slice(2) };
}

function randomId() {
  return crypto.randomBytes(16).toString('hex');
}

const wholeNumber = (value, max) => (Number.isInteger(value) && value >= 0 && value <= max ? value : null);

class GlobalRoom {
  /**
   * options:
   *   baseUrl    the website ("https://www.guildlisteningparty.com"); empty: no global room
   *   fetch      (url, init) => Promise<Response>
   *   getToken   ({ force }) => Promise<string>: the SoundCloud access token; throws when signed out
   *   now        () => ms          setTimer, clearTimer: as setTimeout, clearTimeout
   *   listenerId this app's random number for counting listeners (made up when not given)
   */
  constructor(options) {
    this.baseUrl = String(options.baseUrl || '').replace(/\/+$/, '');
    this.fetch = options.fetch;
    this.getToken = options.getToken;
    this.now = options.now || Date.now;
    this.setTimer = options.setTimer || setTimeout;
    this.clearTimer = options.clearTimer || clearTimeout;
    this.listenerId = options.listenerId || randomId();
    this.onChange = options.onChange || (() => {});
  }

  /** Whether this app can carry the global room: it knows the website. */
  get available() {
    return Boolean(this.baseUrl && this.fetch);
  }

  async _request(path, { method = 'GET', body, token } = {}) {
    const headers = { accept: 'application/json' };
    if (body !== undefined) {
      headers['content-type'] = 'application/json';
    }
    if (token) {
      headers.authorization = `OAuth ${token}`;
    }
    const response = await this.fetch(`${this.baseUrl}/api/global${path}`, {
      method,
      headers,
      body: body === undefined ? undefined : JSON.stringify(body),
    });
    let data = null;
    try {
      data = await response.json();
    } catch {
      data = null;
    }
    return { status: response.status, data: data && typeof data === 'object' && !Array.isArray(data) ? data : {} };
  }

  // -------------------------------------------------------------------------
  // The player's own global station
  // -------------------------------------------------------------------------

  _out(link) {
    if (!link.data.globalOut) {
      // queue: key -> { text, type, station }, oldest first; the newest of
      // each kind replaces a waiting one. live: { station, rev } once listed.
      link.data.globalOut = { queue: new Map(), busy: false, timer: null, live: null, status: null };
    }
    return link.data.globalOut;
  }

  /** A message of the player's own global station (GSEND S, T, U, F or E). */
  publish(link, text) {
    if (!this.available) {
      return;
    }
    const message = readStationText(text);
    if (!message || !PUBLISHED.has(message.type)) {
      return;
    }
    const out = this._out(link);
    const key = message.type === 'T' ? `T:${message.fields[1]}` : message.type;
    if (message.type === 'T') {
      // A track's name goes after the programme that names it.
      out.queue.delete(key);
    }
    // A newer programme takes the waiting one's place in the line.
    out.queue.set(key, { text, type: message.type, station: message.station, rev: Number(message.fields[1]) || 0 });
    while (out.queue.size > MAX_MESSAGES) {
      out.queue.delete(out.queue.keys().next().value);
    }
    this._drain(link);
  }

  _setStatus(link, station, result, listeners) {
    const out = this._out(link);
    const status = { station, result, listeners: wholeNumber(listeners, 0xffff) ?? (out.status ? out.status.listeners : 0) };
    const before = out.status;
    if (before && before.station === status.station && before.result === status.result && before.listeners === status.listeners) {
      return;
    }
    out.status = status;
    if (link.alive) {
      link.send(encodeDown.gstatus(status), { key: 'gstatus' });
    }
    this.onChange();
  }

  async _drain(link) {
    const out = this._out(link);
    if (out.busy || out.timer || out.queue.size === 0) {
      return;
    }
    out.busy = true;
    try {
      while (out.queue.size > 0) {
        const [key, item] = out.queue.entries().next().value;
        out.queue.delete(key);
        const outcome = await this._publishOne(item);
        if (outcome.retry) {
          // Tried again later, unless a newer one of its kind came meanwhile.
          if (!out.queue.has(key)) {
            out.queue = new Map([[key, item], ...out.queue]);
          }
          this._setStatus(link, item.station, outcome.result);
          out.timer = this.setTimer(() => {
            out.timer = null;
            this._drain(link);
          }, RETRY_MS);
          return;
        }
        this._settle(link, item, outcome);
      }
    } finally {
      out.busy = false;
    }
  }

  /** What one answer means for the station and what still waits. */
  _settle(link, item, outcome) {
    const out = this._out(link);
    if (outcome.result === null) {
      return; // refused as malformed, or about a station that is not live: nothing to say
    }
    if (outcome.clear) {
      out.queue.clear();
      out.live = null;
    }
    if (outcome.result === GLOBAL.TAKEN) {
      // What waits for that number goes nowhere: the addon takes a new one.
      for (const [key, waiting] of out.queue) {
        if (waiting.station === item.station) {
          out.queue.delete(key);
        }
      }
    }
    if (outcome.result === GLOBAL.LISTED) {
      if (item.type === 'S') {
        out.live = { station: item.station, rev: item.rev };
      } else if (item.type === 'E' && out.live && out.live.station === item.station) {
        out.live = null;
      }
    }
    this._setStatus(link, item.station, this._resultFor(link, outcome.result), outcome.listeners);
  }

  /** `result` as the addon on this link can read it (see FULL_UNKNOWN_UP_TO). */
  _resultFor(link, result) {
    if (result === GLOBAL.FULL && compareVersions(link.addonVersion, FULL_UNKNOWN_UP_TO) !== 1) {
      return GLOBAL.ENDED;
    }
    return result;
  }

  async _publishOne(item) {
    let token;
    try {
      token = await this.getToken({});
    } catch {
      return { result: GLOBAL.SIGNIN, clear: true };
    }
    let reply;
    try {
      reply = await this._request('/publish', { method: 'POST', body: { text: item.text }, token });
      if (reply.status === 401) {
        // The token may have just expired: once more with a fresh one.
        token = await this.getToken({ force: true });
        reply = await this._request('/publish', { method: 'POST', body: { text: item.text }, token });
      }
    } catch (error) {
      if (error && error.code === 'signedout') {
        return { result: GLOBAL.SIGNIN, clear: true };
      }
      return { result: GLOBAL.OFFLINE, retry: true };
    }
    const error = reply.data.error;
    if (reply.status !== 200 && error === 'full') {
      // As many global stations are on air as the site lets be: this one is
      // not listed, and asking again at once would not change that.
      return { result: GLOBAL.FULL, clear: true };
    }
    switch (reply.status) {
      case 200:
        return { result: GLOBAL.LISTED, listeners: reply.data.listeners };
      case 401:
        return { result: GLOBAL.SIGNIN, clear: true };
      case 403:
        return { result: GLOBAL.BANNED, clear: true };
      case 409:
        return { result: GLOBAL.TAKEN };
      case 422:
        return { result: error === 'name' ? GLOBAL.NAME : null };
      case 404:
        // The site ended this station (or it is not live): for a programme
        // that means the site took it off.
        return item.type === 'S' ? { result: GLOBAL.ENDED, clear: true } : { result: null };
      case 429:
        return { result: GLOBAL.RATE, retry: true };
      default:
        return { result: GLOBAL.OFFLINE, retry: true };
    }
  }

  // -------------------------------------------------------------------------
  // Listening
  // -------------------------------------------------------------------------

  /** The addon says the player listens to (or left) a global station (GSEND L). */
  async listen(text) {
    const message = readStationText(text);
    if (!this.available || !message || message.type !== 'L') {
      return;
    }
    try {
      await this._request('/listen', {
        method: 'POST',
        body: { station: message.station, listener: this.listenerId, on: message.fields[1] === '1' },
      });
    } catch {
      // Not counted this time; the addon says it again within a minute.
    }
  }

  /** The player reports a global station (GREPORT). */
  async report(station, reason) {
    if (!this.available || !REPORT_REASONS[reason]) {
      return;
    }
    try {
      await this._request('/report', {
        method: 'POST',
        body: { station, listener: this.listenerId, reason: REPORT_REASONS[reason] },
      });
    } catch {
      // Lost; nothing to tell the player that would help.
    }
  }

  /** The live global stations, as ITEMS entries; null when the site could not be asked. */
  async list() {
    if (!this.available) {
      return null;
    }
    let reply;
    try {
      reply = await this._request('/stations');
    } catch {
      return null;
    }
    if (reply.status !== 200 || !Array.isArray(reply.data.stations)) {
      return null;
    }
    const items = [];
    for (const raw of reply.data.stations.slice(0, MAX_STATIONS)) {
      if (!raw || typeof raw !== 'object') {
        continue;
      }
      const item = {
        kind: 'station',
        station: wholeNumber(raw.id, MAX_STATION),
        listeners: Math.min(9999, wholeNumber(raw.listeners, Number.MAX_SAFE_INTEGER) ?? 0),
        track: wholeNumber(raw.track, 9999999999999) ?? 0,
        startAt: wholeNumber(raw.startAt, MAX_STATION) ?? 0,
        duration: wholeNumber(raw.duration, 0xffffff) ?? 0,
        sender: raw.sender,
        dj: sanitizeText(raw.dj, MAX_DJ_BYTES),
        name: sanitizeText(raw.name, 96),
        title: sanitizeText(raw.title, 80),
        artist: sanitizeText(raw.artist, 40),
      };
      if (item.station && validSender(item.sender)) {
        items.push(item);
      }
    }
    return items;
  }

  // -------------------------------------------------------------------------
  // The followed station
  // -------------------------------------------------------------------------

  /** The player tunes in to global station `station` (0: none). */
  follow(link, station) {
    const current = link.data.follow;
    if (current && current.station === station) {
      return;
    }
    this._stopFollowing(link);
    if (!this.available || !station) {
      return;
    }
    const follow = { station, sender: '', dj: '', rev: 0, last: { S: null, U: null, F: null }, tracks: [], stateAt: 0, timer: null };
    link.data.follow = follow;
    this._poll(link, follow);
  }

  _stopFollowing(link) {
    const follow = link.data.follow;
    if (follow && follow.timer) {
      this.clearTimer(follow.timer);
    }
    link.data.follow = null;
  }

  async _poll(link, follow) {
    follow.timer = null;
    let reply = null;
    try {
      reply = await this._request(`/stations/${follow.station}`);
    } catch {
      reply = null; // the site cannot be reached: asked again, nothing handed on
    }
    if (link.data.follow !== follow || !link.alive) {
      return;
    }
    if (reply && reply.status === 404) {
      this._end(link, follow);
      return;
    }
    if (reply && reply.status === 200) {
      this._handOn(link, follow, reply.data);
    }
    follow.timer = this.setTimer(() => this._poll(link, follow), POLL_MS);
  }

  _send(link, follow, text, key) {
    link.send(encodeDown.grecv({ sender: follow.sender, dj: follow.dj, text }), key ? { key } : undefined);
  }

  _handOn(link, follow, data) {
    if (!validSender(data.sender)) {
      return;
    }
    follow.sender = data.sender;
    follow.dj = sanitizeText(data.dj, MAX_DJ_BYTES);
    const now = this.now();
    const messages = Array.isArray(data.messages) ? data.messages.slice(0, MAX_MESSAGES) : [];
    for (const text of messages) {
      const message = readStationText(text);
      if (!message || !FORWARDED.has(message.type) || message.station !== follow.station) {
        continue;
      }
      if (message.type === 'S') {
        follow.rev = Number(message.fields[1]) || follow.rev;
        if (text === follow.last.S && now - follow.stateAt < STATE_REPEAT_MS) {
          continue;
        }
        follow.last.S = text;
        follow.stateAt = now;
        this._send(link, follow, text, 'grecv:S');
      } else if (message.type === 'T') {
        if (follow.tracks.includes(text)) {
          continue;
        }
        follow.tracks.push(text);
        if (follow.tracks.length > MAX_TRACKS_SEEN) {
          follow.tracks.shift();
        }
        this._send(link, follow, text);
      } else if (message.type === 'E') {
        this._send(link, follow, text);
      } else {
        if (follow.last[message.type] === text) {
          continue;
        }
        follow.last[message.type] = text;
        this._send(link, follow, text, `grecv:${message.type}`);
      }
    }
  }

  /** The site says the followed station is over: the addon hears its END. */
  _end(link, follow) {
    if (follow.sender) {
      this._send(link, follow, `2;E;${follow.station};${follow.rev + 1};off`);
    }
    this._stopFollowing(link);
  }

  /** The addon asks what is on (GSEND Q): what we have of the followed station, again. */
  repeat(link) {
    const follow = link.data.follow;
    if (!follow || !follow.sender) {
      return;
    }
    for (const text of [follow.last.S, ...follow.tracks.slice(-2), follow.last.U, follow.last.F]) {
      if (text) {
        this._send(link, follow, text);
      }
    }
    follow.stateAt = this.now();
  }

  // -------------------------------------------------------------------------
  // Links
  // -------------------------------------------------------------------------

  /** A game this app spoke to is gone: its following stops, and its station ends. */
  linkDown(link) {
    this._stopFollowing(link);
    const out = link.data.globalOut;
    if (!out) {
      return;
    }
    if (out.timer) {
      this.clearTimer(out.timer);
      out.timer = null;
    }
    out.queue.clear();
    const live = out.live;
    out.live = null;
    if (live) {
      // Nobody says goodbye for a game that closed: end it on the list now
      // rather than when it runs out (90 s).
      this._publishOne({ type: 'E', station: live.station, text: `2;E;${live.station};${live.rev + 1};off` }).catch(() => {});
    }
  }

  /** A new session of the addon in that game (an interface reload): it says again what it follows. */
  linkReset(link) {
    this._stopFollowing(link);
  }

  /** For the status window. */
  describe(link) {
    const follow = link && link.data.follow;
    const out = link && link.data.globalOut;
    return {
      following: follow ? { station: follow.station, dj: follow.dj } : null,
      publishing: out && out.status ? { ...out.status } : null,
    };
  }
}

module.exports = { GlobalRoom, readStationText, POLL_MS, STATE_REPEAT_MS, RETRY_MS };
