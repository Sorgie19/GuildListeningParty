'use strict';

// The main process's side of the hidden player window (src/player/). The
// window holds SoundCloud's own widget: two decks that play, and a third
// widget that only looks up what a pasted link is. This file turns the
// Programme's calls on a deck into commands for that window, and the
// window's reports back into deck events and lookup answers.
//
// The window runs SoundCloud's script, so nothing it reports is trusted:
// every event is checked here before the Programme or the Controller sees
// it. `send(command)` is passed in, so the tests run this without Electron.

const { validId } = require('./messages');
const { isSoundCloudPage } = require('./soundcloud-url');

const RESOLVE_TIMEOUT_MS = 20000;
const EVENT_TYPES = new Set(['ready', 'play', 'pause', 'finish', 'progress', 'error']);
const MAX_TEXT = 500;

function text(value) {
  return typeof value === 'string' ? value.slice(0, MAX_TEXT) : '';
}

function finite(value) {
  return typeof value === 'number' && Number.isFinite(value) && value >= 0 ? value : undefined;
}

/** A track as the widget described it, or null when it is not one. */
function cleanTrack(raw) {
  if (!raw || typeof raw !== 'object') {
    return null;
  }
  const id = Number(raw.id);
  const durationMs = Number(raw.durationMs);
  if (!validId(id) || !(durationMs > 0) || !Number.isFinite(durationMs)) {
    return null;
  }
  const permalink = text(raw.permalink);
  return {
    id,
    durationMs: Math.round(durationMs),
    title: text(raw.title),
    artist: text(raw.artist),
    permalink: isSoundCloudPage(permalink) ? permalink : '',
  };
}

class Deck {
  constructor(index, send) {
    this.index = index;
    this.send = send;
    this.trackId = 0;
  }

  load(trackId) {
    this.trackId = trackId;
    this.send({ op: 'load', deck: this.index, trackId });
  }

  play() {
    this.send({ op: 'play', deck: this.index });
  }

  pause() {
    this.send({ op: 'pause', deck: this.index });
  }

  seekTo(ms) {
    this.send({ op: 'seek', deck: this.index, ms: Math.max(0, Math.round(ms)) });
  }

  setVolume(value) {
    this.send({ op: 'volume', deck: this.index, value: Math.max(0, Math.min(100, Math.round(value))) });
  }
}

class PlayerHost {
  /**
   * options:
   *   send(command)          hands a command to the player window
   *   onDeckEvent(index, event)  the Programme's deckEvent
   *   onPermalink(id, page)  a track's page, as the widget reported it
   *   timers                 { setTimeout, clearTimeout }
   */
  constructor(options) {
    this.send = (command) => options.send(command);
    this.onDeckEvent = options.onDeckEvent || (() => {});
    this.onPermalink = options.onPermalink || (() => {});
    this.timers = options.timers || { setTimeout, clearTimeout };
    this.decks = [new Deck(0, this.send), new Deck(1, this.send)];
    this.pending = new Map(); // request id -> { resolve, timer }
    this.lastRequest = 0;
    this.resolver = { resolve: (url, kind) => this.resolve(url, kind) };
  }

  /** Has the window look up a link. Resolves as the Controller's resolver must. */
  resolve(url, kind) {
    this.lastRequest = (this.lastRequest % 1000000) + 1;
    const id = this.lastRequest;
    return new Promise((resolve) => {
      const timer = this.timers.setTimeout(() => {
        if (this.pending.delete(id)) {
          resolve({ ok: false, reason: 'failed' });
        }
      }, RESOLVE_TIMEOUT_MS);
      this.pending.set(id, { resolve, timer });
      this.send({ op: 'resolve', id, url, kind: kind === 'playlist' ? 'playlist' : 'track' });
    });
  }

  /** The window was reloaded or closed: whatever it was asked is void. */
  reset() {
    for (const [id, entry] of this.pending) {
      this.timers.clearTimeout(entry.timer);
      entry.resolve({ ok: false, reason: 'failed' });
      this.pending.delete(id);
    }
    for (const deck of this.decks) {
      deck.trackId = 0;
    }
  }

  /** A report from the window. Anything that does not fit is dropped. */
  receive(message) {
    if (!message || typeof message !== 'object') {
      return;
    }
    if (message.kind === 'deck') {
      this._deck(message);
    } else if (message.kind === 'resolved') {
      this._resolved(message);
    }
  }

  _deck(message) {
    const deck = this.decks[message.deck];
    const event = message.event;
    if (!deck || !event || typeof event !== 'object' || !EVENT_TYPES.has(event.type)) {
      return;
    }
    const trackId = Number(event.trackId);
    if (!validId(trackId) || trackId !== deck.trackId) {
      return; // about a track this deck no longer holds
    }
    const clean = { type: event.type, trackId };
    if (event.type === 'ready') {
      clean.durationMs = finite(event.durationMs);
      const permalink = text(event.permalink);
      if (isSoundCloudPage(permalink)) {
        this.onPermalink(trackId, permalink);
      }
    } else if (event.type === 'progress') {
      clean.positionMs = finite(event.positionMs);
      if (clean.positionMs === undefined) {
        return;
      }
    } else if (event.type === 'error') {
      clean.reason = Number.isInteger(event.reason) && event.reason >= 1 && event.reason <= 5 ? event.reason : 2;
    }
    this.onDeckEvent(deck.index, clean);
  }

  _resolved(message) {
    const entry = this.pending.get(message.id);
    if (!entry) {
      return;
    }
    this.pending.delete(message.id);
    this.timers.clearTimeout(entry.timer);
    const result = message.result;
    if (!result || typeof result !== 'object' || result.ok !== true) {
      entry.resolve({ ok: false, reason: result && result.reason === 'notfound' ? 'notfound' : 'failed' });
      return;
    }
    if (result.kind === 'playlist') {
      const tracks = (Array.isArray(result.tracks) ? result.tracks : []).slice(0, 500).map(cleanTrack).filter(Boolean);
      entry.resolve({ ok: true, kind: 'playlist', title: text(result.title), tracks });
      return;
    }
    const track = cleanTrack(result.track);
    entry.resolve(track ? { ok: true, kind: 'track', track } : { ok: false, reason: 'notfound' });
  }
}

module.exports = { PlayerHost, Deck, cleanTrack, RESOLVE_TIMEOUT_MS };
