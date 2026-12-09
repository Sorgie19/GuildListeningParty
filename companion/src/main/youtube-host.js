'use strict';

// The main process's side of the video window (src/video/). The window
// holds YouTube's own embedded player, with YouTube's own controls: one
// that plays the programme's videos, and for a moment a second one, only
// ever cued, while a pasted link is looked up (a video's length, a
// playlist's videos and each of their lengths in turn).
// This file turns the Programme's calls into commands for that window, the
// window's reports back into events for the Programme and answers for the
// Controller, and decides when the window is there (docs/YOUTUBE.md,
// section 4):
//   - made when a video is cued or a link is looked up and there is none;
//   - closed again only when no video is loaded and nothing is looked up,
//     a moment later, in case the next video follows at once;
//   - never hidden, and never restored: there is no command for either.
//     Minimised by the listener, the window stays minimised and the video
//     plays on. Whether they had it minimised is remembered for as long as
//     the app runs: the window made next is then made minimised again.
//
// A window that cannot be seen is told so, and its page's timers are slowed
// down (to one a second, and for a silent page hidden long, to one a
// minute). So nothing here waits on a timer of the page: the main process
// asks, on its own timers, where the video is (`ask()`, every half second)
// and what the page knows of a link being looked up (`askLookups()`, ten
// times a second), and the page only answers. The limits (ten seconds for a
// lookup) are kept here too.
//
// The window runs YouTube's script, so nothing it reports is trusted: every
// report is checked here first. `window` is passed in, so the tests run
// this without Electron:
//   window.open(minimized)  makes the window: shown without taking the
//                           keyboard, or, when the listener had the last one
//                           minimised, minimised again
//   window.close()          closes it (the app's doing, not the listener's)
//   window.send(command)    hands a command to its page

const { REASON } = require('./messages');
const { isVideoId, isListId } = require('./youtube-url');

const LOOKUP_TIMEOUT_MS = 10000;
const LINGER_MS = 3000;
const ASK_MS = 500; // how often the main process asks the page where the video is (main.js runs the timer)
const LOOKUP_ASK_MS = 100; // and how often what it knows of a link being looked up: a playlist is a hundred of those
const STATES = new Set(['unstarted', 'ended', 'playing', 'paused', 'buffering', 'cued']);
const REPORTS = new Set(['cued', 'state', 'time', 'error']);
const MAX_SECONDS = 0xffffff; // what a slot's length can say
const MAX_LIST = 200; // what YouTube's player gives of a playlist at most

function seconds(value) {
  return typeof value === 'number' && Number.isFinite(value) && value >= 0 && value <= MAX_SECONDS ? value : undefined;
}

/**
 * Why a video failed, from what YouTube's player said (its error number, or
 * 'offline' when YouTube's script could not be fetched), as a STATUS reason.
 */
function reasonOf(code) {
  if (code === 100 || code === 2) {
    return REASON.NOT_FOUND; // gone, private, or no such video
  }
  if (code === 101 || code === 150) {
    return REASON.NOT_ALLOWED; // its owner does not let it play here
  }
  if (code === 'offline') {
    return REASON.OFFLINE;
  }
  return REASON.NO_START;
}

class YouTubeHost {
  /**
   * options:
   *   window          { open(minimized), close(), send(command) }
   *   onEvent(event)  the Programme's videoEvent
   *   timers          { setTimeout, clearTimeout }
   */
  constructor(options) {
    this.window = options.window;
    this.onEvent = options.onEvent || (() => {});
    this.timers = options.timers || { setTimeout, clearTimeout };
    this.open = false; // the window is there
    this.ready = false; // and its page takes commands
    this.minimized = false; // how the listener last had the window, also once it is gone
    this.queue = [];
    this.loaded = ''; // the video the programme's player holds
    this.pending = new Map(); // lookup id -> { resolve, timer, list }
    this.asked = new WeakMap(); // the promise of a lookup -> its id, for giving it up
    this.lastRequest = 0;
    this.closeTimer = null;
    // What the Programme is handed as its video player.
    this.player = {
      cue: (video, startMs) => this.cue(video, startMs),
      play: (atMs) => this._send({ op: 'play', atS: Math.max(0, atMs) / 1000 }),
      pause: () => this._send({ op: 'pause' }),
      seekTo: (ms) => this._send({ op: 'seek', atS: Math.max(0, ms) / 1000 }),
      setVolume: (value, muted) =>
        this._send({ op: 'volume', value: Math.max(0, Math.min(100, Math.round(value))), muted: muted === true }),
      clear: () => this.clear(),
    };
  }

  // -------------------------------------------------------------------------
  // The window
  // -------------------------------------------------------------------------

  /**
   * A video is about to be loaded: the window is made first, when there is
   * none. One that is there is left as the listener has it, minimised or not.
   */
  _want() {
    if (this.closeTimer !== null) {
      this.timers.clearTimeout(this.closeTimer);
      this.closeTimer = null;
    }
    if (!this.open) {
      this.open = true;
      this.ready = false;
      this.queue = [];
      this.window.open(this.minimized);
    }
  }

  /** Nothing loaded and nothing looked up: the window goes, unless something follows shortly. */
  _rest() {
    if (!this.open || this.loaded !== '' || this.pending.size > 0 || this.closeTimer !== null) {
      return;
    }
    this.closeTimer = this.timers.setTimeout(() => {
      this.closeTimer = null;
      if (this.open && this.loaded === '' && this.pending.size === 0) {
        this._gone();
        this.window.close();
      }
    }, LINGER_MS);
  }

  /** The window is no more: whatever it was asked is void. */
  _gone() {
    this.open = false;
    this.ready = false;
    this.queue = [];
    this.loaded = '';
    if (this.closeTimer !== null) {
      this.timers.clearTimeout(this.closeTimer);
      this.closeTimer = null;
    }
    this._failLookups();
  }

  _failLookups() {
    for (const [id, entry] of [...this.pending]) {
      this.pending.delete(id);
      this.timers.clearTimeout(entry.timer);
      entry.resolve({ ok: false, reason: 'closed' });
    }
  }

  _send(command) {
    if (!this.open) {
      return; // no window, nothing to tell: only a video or a lookup opens one
    }
    if (this.ready) {
      this.window.send(command);
    } else {
      this.queue.push(command);
    }
  }

  /**
   * What happened to the window: 'minimized', 'restored', 'closed' (by the
   * listener; the app's own closing is not reported) or 'gone' (its page
   * crashed and is being loaded again). Minimised and restored are only
   * remembered: the video plays on either way.
   */
  windowEvent(name) {
    if (!this.open) {
      return;
    }
    if (name === 'minimized' || name === 'restored') {
      this.minimized = name === 'minimized';
    } else if (name === 'closed') {
      this.minimized = false; // closed is not minimised: the next one is shown
      this._gone();
      this.onEvent({ type: 'closed' });
    } else if (name === 'gone') {
      this.ready = false;
      this.queue = [];
      this.loaded = '';
      this._failLookups();
      this.onEvent({ type: 'reset' });
      this._rest();
    }
  }

  /**
   * Asks the page where the loaded video is, and what it knows by now of
   * each link being looked up. Called on the main process's own timer, every
   * ASK_MS: the page answers when asked and has no timer of its own to tell
   * by itself.
   */
  ask() {
    if (!this.open || !this.ready) {
      return;
    }
    if (this.loaded !== '') {
      this.window.send({ op: 'time' });
    }
    this.askLookups();
  }

  /**
   * Asks the page what it knows by now of each link being looked up. Called
   * on the main process's timer too, every LOOKUP_ASK_MS: oftener than the
   * time, because every video of a playlist waits for such an answer.
   */
  askLookups() {
    if (!this.open || !this.ready) {
      return;
    }
    for (const id of this.pending.keys()) {
      this.window.send({ op: 'tell', id });
    }
  }

  // -------------------------------------------------------------------------
  // The Programme's player
  // -------------------------------------------------------------------------

  cue(video, startMs) {
    if (!isVideoId(video)) {
      return;
    }
    this._want();
    this.loaded = video;
    this._send({ op: 'cue', video, startS: Math.max(0, Number(startMs) || 0) / 1000 });
  }

  clear() {
    if (this.loaded === '') {
      return;
    }
    this.loaded = '';
    this._send({ op: 'clear' });
    this._rest();
  }

  // -------------------------------------------------------------------------
  // What a pasted link is: a video's length, a playlist's videos
  // -------------------------------------------------------------------------
  //
  // Both are asked of a player of its own, in which the video or the playlist
  // is cued, which plays nothing: a video that is loaded is left alone. When
  // no answer is to be had the reason says why:
  //   'unplayable'  the player refuses the video (YouTube's 100, 101, 150)
  //   'refused'     the player refuses the playlist
  //   'timeout'     nothing came within ten seconds
  //   'closed'      the window was closed, or its page started over
  //   'offline'     YouTube's script could not be fetched
  //   'failed'      anything else

  /** How long a video is. Resolves to { ok: true, durationS } or { ok: false, reason }. */
  lengthOf(video) {
    if (!isVideoId(video)) {
      return Promise.resolve({ ok: false, reason: 'failed' });
    }
    return this._lookUp({ video }, false);
  }

  /**
   * The videos of a playlist, in its order, as far as YouTube's player gives
   * them. Resolves to { ok: true, videos } or { ok: false, reason }.
   */
  videosOf(list) {
    if (!isListId(list)) {
      return Promise.resolve({ ok: false, reason: 'failed' });
    }
    return this._lookUp({ list }, true);
  }

  /** Gives a lookup up that nobody waits for any more: its promise resolves as failed. */
  cancel(promise) {
    const id = this.asked.get(promise);
    if (id !== undefined && this.pending.has(id)) {
      this._send({ op: 'forget', id });
      this._answer(id, { ok: false, reason: 'failed' });
    }
  }

  _lookUp(what, list) {
    this.lastRequest = (this.lastRequest % 1000000) + 1;
    const id = this.lastRequest;
    const promise = new Promise((resolve) => {
      const timer = this.timers.setTimeout(() => {
        if (this.pending.has(id)) {
          this._send({ op: 'forget', id });
          this._answer(id, { ok: false, reason: 'timeout' });
        }
      }, LOOKUP_TIMEOUT_MS);
      this.pending.set(id, { resolve, timer, list });
      this._want();
      this._send({ op: 'lookup', id, ...what });
    });
    this.asked.set(promise, id);
    return promise;
  }

  _answer(id, result) {
    const entry = this.pending.get(id);
    if (!entry) {
      return;
    }
    this.pending.delete(id);
    this.timers.clearTimeout(entry.timer);
    entry.resolve(result);
    this._rest();
  }

  // -------------------------------------------------------------------------
  // Reports from the window
  // -------------------------------------------------------------------------

  /** A report from the window's page. Anything that does not fit is dropped. */
  receive(message) {
    if (!this.open || !message || typeof message !== 'object') {
      return;
    }
    if (message.kind === 'ready') {
      this.ready = true;
      const queued = this.queue;
      this.queue = [];
      for (const command of queued) {
        this.window.send(command);
      }
    } else if (message.kind === 'player') {
      this._player(message.event);
    } else if (message.kind === 'lookup') {
      this._lookup(message);
    }
  }

  _player(event) {
    if (!event || typeof event !== 'object' || !REPORTS.has(event.type)) {
      return;
    }
    if (this.loaded === '' || event.video !== this.loaded) {
      return; // about a video the player no longer holds
    }
    const clean = { type: event.type, video: this.loaded };
    if (event.type === 'state' || event.type === 'time') {
      if (!STATES.has(event.state)) {
        return;
      }
      clean.state = event.state;
      const position = seconds(event.positionS);
      if (position !== undefined) {
        clean.positionMs = Math.round(position * 1000);
      } else if (event.type === 'time') {
        return;
      }
    } else if (event.type === 'error') {
      clean.reason = reasonOf(event.code);
    }
    this.onEvent(clean);
  }

  _lookup(message) {
    const entry = this.pending.get(message.id);
    if (!entry) {
      return;
    }
    if (message.error === 'offline') {
      this._answer(message.id, { ok: false, reason: 'offline' });
    } else if (entry.list) {
      // Only what is a video id is kept, in the order it came.
      const videos = (Array.isArray(message.videos) ? message.videos : []).slice(0, MAX_LIST).filter(isVideoId);
      if (videos.length > 0) {
        this._answer(message.id, { ok: true, videos });
      } else {
        this._answer(message.id, { ok: false, reason: Number.isInteger(message.error) ? 'refused' : 'failed' });
      }
    } else {
      const duration = seconds(message.durationS);
      if (duration !== undefined && duration > 0) {
        this._answer(message.id, { ok: true, durationS: duration });
      } else {
        const refused = message.error === 100 || message.error === 101 || message.error === 150;
        this._answer(message.id, { ok: false, reason: refused ? 'unplayable' : 'failed' });
      }
    }
  }
}

module.exports = { YouTubeHost, reasonOf, LOOKUP_TIMEOUT_MS, LINGER_MS, ASK_MS, LOOKUP_ASK_MS };
