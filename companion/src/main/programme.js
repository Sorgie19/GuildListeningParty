'use strict';

// What the player should be doing, worked out from the newest STATE and the
// realm clock (docs/BRIDGE.md, section 7, "STATE"). Pure: the two decks are
// objects it is handed, time is asked from functions it is handed, and it is
// driven by setState(), deckEvent() and tick().
//
// A STATE is the whole of what should be heard, never a command:
//   - the current slot sounds now, at position realm now - startAtMs;
//   - the next slot is loaded ahead of time and starts by itself at
//     startAtMs + offsetS * 1000;
//   - a slot is over at startAtMs + durationS * 1000;
//   - whatever is not in the newest STATE stops, and whatever is in it
//     (same track and startAtMs) is left undisturbed.
//   - when the next slot begins before the current one is over, the two
//     overlap: that is a crossfade (the DJ's setting). Both decks play
//     across the overlap, the current one fading out and the next one fading
//     in, equal-power (cos and sin of how far through the overlap), on top of
//     the player's own volume and the app's.
//
// A deck: load(trackId), play(), pause(), seekTo(ms), setVolume(0..100).
// Its events arrive through deckEvent(index, { type, trackId, ... }):
//   ready { durationMs }, play, pause, finish, progress { positionMs },
//   error { reason }.
//
// A slot whose track is a YouTube video (docs/YOUTUBE.md) goes to the video
// player instead: one player in a window the listener can see, never a deck.
//   - a video the app was never told of (`videoOf` knows none) is left out,
//     as if the STATE did not hold it;
//   - there is no crossfade into or out of a video: the slot whose turn it
//     is sounds alone;
//   - a video is cued at most ten seconds before its beginning, and never
//     while another video plays;
//   - its window minimised is nothing to the programme: the video plays on,
//     in step. Closed by the listener, it has failed (the player could not
//     start), and the next video opens the window again.
//
// The video player: cue(video, startMs), play(atMs), pause(), seekTo(ms),
// setVolume(0..100, muted), clear(). Its events arrive through
// videoEvent({ type, video, ... }): cued, state { state, positionMs },
// time { state, positionMs }, error { reason }; and, about its window,
// closed (by the listener) and reset (the page started over).

const { PLAYER, REASON } = require('./messages');
const { isYouTubeTrack } = require('./youtube-url');

const DRIFT_MS = 350; // only a larger error is corrected...
const SEEK_GAP_MS = 2000; // ...and not more often than this
const START_LEAD_MS = 120; // a deck is asked to start this early: starting takes a moment
const LOAD_TIMEOUT_MS = 15000;
const START_TIMEOUT_MS = 8000;
const BUFFERING_MS = 2500;
const SETTLE_MS = 300; // a seek is judged this long after it was asked for
const MUFFLE_MAX_MS = 1500;
const PREVIEW_MAX_MS = 35000;
const MAX_SEEK_LATENCY_MS = 2000;
const VIDEO_DRIFT_MS = 750; // a video further than this from its place is moved...
const VIDEO_CHECK_MS = 2000; // ...and its place is looked at this often
const VIDEO_CUE_AHEAD_MS = 10000; // a video is cued at most this long before its beginning
const MAX_VIDEO_LATENCY_MS = 1500;

function keyOf(slot) {
  return `${slot.track}:${slot.startAtMs}`;
}

function beginOf(slot) {
  return slot.startAtMs + slot.offsetS * 1000;
}

function endOf(slot) {
  return slot.startAtMs + slot.durationS * 1000;
}

class Programme {
  /**
   * options:
   *   decks       two deck objects
   *   realmNow    () => realm time in ms, or null while it is not known
   *   localNow    () => monotonic ms
   *   onStatus    ({ player, track, reason }) => void, called when it changes
   *   video       the video player (youtube-host.js); without one, every
   *               slot is a SoundCloud track, as before there were videos
   *   videoOf     (track) => the video the addon named for that track, or null
   */
  constructor(options) {
    this.realmNow = options.realmNow;
    this.localNow = options.localNow;
    this.onStatus = options.onStatus || (() => {});
    this.decks = options.decks.map((api, index) => ({
      index,
      api,
      slot: null,
      key: null,
      phase: 'idle',
      reason: REASON.NONE,
      durationMs: null,
      loadedAt: 0,
      startAskedAt: 0,
      lastSeekAt: null,
      lastProgressAt: 0,
      pendingSeek: null,
      muffledSince: null,
      volume: null,
    }));
    this.videoOf = options.videoOf || (() => null);
    this.screen = {
      api: options.video || null,
      slot: null,
      key: null,
      video: '',
      phase: 'idle',
      reason: REASON.NONE,
      loadedAt: 0,
      lastProgressAt: 0,
      lastCheckAt: 0,
      aimed: null,
      volume: null,
      muted: null,
    };
    // How much later than asked a video lands, when started and when moved.
    this.videoLatencyMs = { start: 0, jump: 0 };
    this.state = { current: null, next: null, muted: false, volume: 100 };
    this.master = 100;
    this.seekLatencyMs = 0;
    this.lastStatus = null;
  }

  // -------------------------------------------------------------------------
  // Input
  // -------------------------------------------------------------------------

  /** The newest STATE, or null for silence. */
  setState(state) {
    const next = state || {};
    this.state = {
      current: next.current || null,
      next: next.next || null,
      muted: next.muted === true,
      volume: Number.isInteger(next.volume) ? Math.max(0, Math.min(100, next.volume)) : 100,
    };
    this._sync();
  }

  /** The app's own volume, 0 to 100, applied on top of the addon's. */
  setMasterVolume(value) {
    this.master = Math.max(0, Math.min(100, Math.round(value)));
    this._sync();
  }

  tick() {
    this._sync();
  }

  deckEvent(index, event) {
    const deck = this.decks[index];
    if (!deck || !deck.slot || event.trackId !== deck.slot.track) {
      return; // about a track this deck no longer holds
    }
    const now = this.localNow();
    switch (event.type) {
      case 'ready':
        if (deck.phase === 'loading') {
          deck.durationMs = Number.isFinite(event.durationMs) && event.durationMs > 0 ? event.durationMs : null;
          const wanted = deck.slot.durationS * 1000;
          if (deck.durationMs !== null && deck.durationMs <= PREVIEW_MAX_MS && wanted - deck.durationMs > 5000) {
            this._fail(deck, REASON.PREVIEW); // only a snippet of a longer track
          } else {
            deck.phase = 'ready';
          }
        }
        break;
      case 'play':
        if (deck.phase === 'starting') {
          deck.phase = 'playing';
          deck.lastProgressAt = now;
          this._place(deck);
        } else if (deck.phase === 'playing') {
          // The widget says this again after a seek or a stall: nothing to place.
          deck.lastProgressAt = now;
        } else if (deck.phase === 'ready') {
          deck.api.pause(); // it started by itself, ahead of its time
        }
        break;
      case 'pause':
        if (deck.phase === 'playing') {
          // Not ours to stop: the programme says it sounds. Start it again.
          deck.phase = 'ready';
        }
        break;
      case 'progress':
        if (!Number.isFinite(event.positionMs)) {
          break;
        }
        if (deck.phase === 'starting') {
          // It is moving, so it started, whether or not the widget said so.
          deck.phase = 'playing';
          deck.lastProgressAt = now;
          this._place(deck);
        } else if (deck.phase === 'playing') {
          deck.lastProgressAt = now;
          this._follow(deck, event.positionMs);
        }
        break;
      case 'finish':
        if (deck.phase === 'playing' || deck.phase === 'starting') {
          deck.phase = 'finished';
        }
        break;
      case 'error':
        this._fail(deck, Number.isInteger(event.reason) && event.reason >= 1 && event.reason <= 5 ? event.reason : REASON.NOT_FOUND);
        break;
      default:
        break;
    }
    this._sync();
  }

  /** What the video player, or its window, reports. */
  videoEvent(event) {
    const screen = this.screen;
    if (!screen.api || !event) {
      return;
    }
    const now = this.localNow();
    switch (event.type) {
      case 'closed':
        // The listener closed the window: what it held stops there, and is
        // not brought back. The next video opens the window again.
        if (screen.slot && screen.phase !== 'failed' && screen.phase !== 'finished') {
          screen.phase = 'failed';
          screen.reason = REASON.NO_START;
        }
        break;
      case 'reset':
        // The page started over and holds nothing: give it the video again.
        if (screen.slot && screen.phase !== 'failed' && screen.phase !== 'finished') {
          this._cueVideo(screen.slot, screen.video);
        }
        break;
      default:
        if (!screen.slot || event.video !== screen.video) {
          return; // about a video the player no longer holds
        }
        this._videoReport(screen, event, now);
        break;
    }
    this._sync();
  }

  _videoReport(screen, event, now) {
    const moving = event.state === 'playing';
    switch (event.type) {
      case 'cued':
        if (screen.phase === 'loading') {
          screen.phase = 'ready';
        }
        break;
      case 'state':
      case 'time':
        if (moving && (screen.phase === 'starting' || screen.phase === 'paused')) {
          // It plays: started by the app, or again by the listener after a
          // pause of their own. Its place is looked at with the next report.
          screen.phase = 'playing';
          screen.lastProgressAt = now;
        } else if (moving && screen.phase === 'playing') {
          screen.lastProgressAt = now;
          if (event.type === 'time' && Number.isFinite(event.positionMs)) {
            this._followVideo(screen, event.positionMs);
          }
        } else if (moving && screen.phase !== 'loading' && screen.phase !== 'failed') {
          screen.api.pause(); // started by hand ahead of its time, or after its end
        } else if (event.type === 'state' && event.state === 'paused' && screen.phase === 'playing') {
          // Paused with YouTube's own controls: the listener's to do, and to undo.
          screen.phase = 'paused';
        } else if (event.type === 'state' && event.state === 'ended' && ['starting', 'playing', 'paused'].includes(screen.phase)) {
          screen.phase = 'finished';
        }
        break;
      case 'error':
        screen.phase = 'failed';
        screen.reason = Number.isInteger(event.reason) && event.reason >= 1 && event.reason <= 5 ? event.reason : REASON.NO_START;
        break;
      default:
        break;
    }
  }

  // -------------------------------------------------------------------------
  // Decks
  // -------------------------------------------------------------------------

  _effectiveVolume() {
    return this.state.muted ? 0 : Math.round((this.state.volume * this.master) / 100);
  }

  /**
   * The crossfade of the newest STATE: { start, end, outKey, inKey } when the
   * next slot begins before the current one is over, otherwise null.
   */
  _overlap() {
    const { current, next } = this.state;
    if (!current || !next || keyOf(current) === keyOf(next)) {
      return null;
    }
    if (this._isVideo(current) || this._isVideo(next)) {
      return null; // no crossfade into or out of a video
    }
    const start = beginOf(next);
    const end = endOf(current);
    if (end <= start || start < beginOf(current)) {
      return null;
    }
    return { start, end, outKey: keyOf(current), inKey: keyOf(next) };
  }

  /** How loud a deck is in a crossfade (0 to 1): equal-power, 1 outside one. */
  _gain(deck) {
    const overlap = this._overlap();
    const realm = this.realmNow();
    if (!overlap || realm === null || (deck.key !== overlap.outKey && deck.key !== overlap.inKey)) {
      return 1;
    }
    const through = Math.max(0, Math.min(1, (realm - overlap.start) / (overlap.end - overlap.start)));
    const angle = (through * Math.PI) / 2;
    return deck.key === overlap.inKey ? Math.sin(angle) : Math.cos(angle);
  }

  /** The volume a deck should have now: the player's, the app's, and its fade. */
  _deckVolume(deck) {
    return Math.round(this._effectiveVolume() * this._gain(deck));
  }

  _setVolume(deck, value) {
    if (deck.volume !== value) {
      deck.volume = value;
      deck.api.setVolume(value);
    }
  }

  _applyVolume(deck) {
    this._setVolume(deck, deck.muffledSince !== null ? 0 : this._deckVolume(deck));
  }

  _release(deck) {
    if (deck.phase === 'playing' || deck.phase === 'starting' || deck.phase === 'loading' || deck.phase === 'ready') {
      deck.api.pause();
    }
    deck.slot = null;
    deck.key = null;
    deck.phase = 'idle';
    deck.reason = REASON.NONE;
    deck.durationMs = null;
    deck.pendingSeek = null;
    deck.muffledSince = null;
    deck.lastSeekAt = null;
  }

  _fail(deck, reason) {
    if (deck.phase === 'playing' || deck.phase === 'starting') {
      deck.api.pause();
    }
    deck.phase = 'failed';
    deck.reason = reason;
    deck.muffledSince = null;
  }

  _load(deck, slot) {
    deck.slot = slot;
    deck.key = keyOf(slot);
    deck.phase = 'loading';
    deck.reason = REASON.NONE;
    deck.durationMs = null;
    deck.loadedAt = this.localNow();
    deck.pendingSeek = null;
    deck.muffledSince = null;
    deck.lastSeekAt = null;
    deck.volume = null;
    deck.api.load(slot.track);
  }

  /** Where in its track a deck should be right now, in ms. */
  _expected(deck) {
    const realm = this.realmNow();
    return Math.max(realm - deck.slot.startAtMs, deck.slot.offsetS * 1000);
  }

  _seek(deck, expected) {
    const now = this.localNow();
    let target = expected + this.seekLatencyMs;
    if (deck.durationMs !== null) {
      target = Math.min(target, Math.max(0, deck.durationMs - 500));
    }
    deck.api.seekTo(Math.max(0, Math.round(target)));
    deck.lastSeekAt = now;
    deck.pendingSeek = { askedAt: now };
  }

  /** Just started: put it where the programme is. */
  _place(deck) {
    const expected = this._expected(deck);
    if (expected > DRIFT_MS) {
      // It began at the top; keep that quiet until it is in the right spot.
      deck.muffledSince = this.localNow();
      this._seek(deck, expected);
    } else {
      deck.muffledSince = null;
    }
    this._applyVolume(deck);
  }

  /** A position report: learn how long seeking takes, and correct drift. */
  _follow(deck, positionMs) {
    const now = this.localNow();
    const expected = this._expected(deck);
    const behind = expected - positionMs;
    if (deck.pendingSeek && now - deck.pendingSeek.askedAt >= SETTLE_MS) {
      // What the seek still missed by is how much longer seeking takes than allowed for.
      const learned = Math.max(0, Math.min(MAX_SEEK_LATENCY_MS, this.seekLatencyMs + behind));
      this.seekLatencyMs = Math.round((this.seekLatencyMs + learned) / 2);
      deck.pendingSeek = null;
      if (deck.muffledSince !== null) {
        deck.muffledSince = null;
        this._applyVolume(deck);
      }
    }
    if (deck.pendingSeek) {
      return; // still settling
    }
    if (Math.abs(behind) > DRIFT_MS && (deck.lastSeekAt === null || now - deck.lastSeekAt >= SEEK_GAP_MS)) {
      this._seek(deck, expected);
    }
  }

  // -------------------------------------------------------------------------
  // The video player
  // -------------------------------------------------------------------------

  _isVideo(slot) {
    return this.screen.api !== null && isYouTubeTrack(slot.track);
  }

  /** False for a video the app was never told of: such a slot is left out. */
  _known(slot) {
    return !this._isVideo(slot) || this.screen.key === keyOf(slot) || Boolean(this.videoOf(slot.track));
  }

  _cueVideo(slot, video) {
    const screen = this.screen;
    const realm = this.realmNow();
    screen.slot = slot;
    screen.key = keyOf(slot);
    screen.video = video;
    screen.phase = 'loading';
    screen.reason = REASON.NONE;
    screen.loadedAt = this.localNow();
    screen.aimed = null;
    screen.volume = null;
    screen.muted = null;
    screen.api.cue(video, realm === null ? slot.offsetS * 1000 : this._expected(screen));
  }

  _releaseVideo() {
    const screen = this.screen;
    screen.api.clear();
    screen.slot = null;
    screen.key = null;
    screen.video = '';
    screen.phase = 'idle';
    screen.reason = REASON.NONE;
    screen.aimed = null;
  }

  /** The player's 0 to 100 is the STATE's volume times the app's own; muted is muted. */
  _applyVideoVolume(screen) {
    const value = Math.round((this.state.volume * this.master) / 100);
    const muted = this.state.muted;
    if (screen.volume !== value || screen.muted !== muted) {
      screen.volume = value;
      screen.muted = muted;
      screen.api.setVolume(value, muted);
    }
  }

  /**
   * A report of where the video is, while it plays: every two seconds its
   * place is compared with the programme's, and it is moved when they are
   * more than three quarters of a second apart. After an advertisement, a
   * stall or a pause the first report that it plays again is compared at
   * once.
   */
  _followVideo(screen, positionMs) {
    const now = this.localNow();
    if (this.realmNow() === null || now - screen.lastCheckAt < VIDEO_CHECK_MS) {
      return;
    }
    screen.lastCheckAt = now;
    const expected = this._expected(screen);
    const behind = expected - positionMs;
    if (screen.aimed && Math.abs(behind) <= MAX_VIDEO_LATENCY_MS) {
      // What it still missed by is how much longer that takes than allowed for.
      const before = this.videoLatencyMs[screen.aimed];
      const learned = Math.max(0, Math.min(MAX_VIDEO_LATENCY_MS, before + behind));
      this.videoLatencyMs[screen.aimed] = Math.round((before + learned) / 2);
    }
    screen.aimed = null;
    if (Math.abs(behind) > VIDEO_DRIFT_MS) {
      screen.api.seekTo(Math.round(expected + this.videoLatencyMs.jump));
      screen.aimed = 'jump';
    }
  }

  /**
   * Gives the one player the video whose turn it is: of those that have
   * begun, the one that began last; before any has, the first to come, and
   * that one only from ten seconds before its beginning.
   */
  _syncVideo(videos, realm) {
    const screen = this.screen;
    const begun = (slot) => realm !== null && realm >= beginOf(slot) - START_LEAD_MS;
    let turn = null;
    for (const slot of videos) {
      if (!turn) {
        turn = slot;
      } else if (begun(slot) !== begun(turn)) {
        turn = begun(slot) ? slot : turn;
      } else if (begun(slot) ? beginOf(slot) > beginOf(turn) : beginOf(slot) < beginOf(turn)) {
        turn = slot;
      }
    }
    if (turn && screen.key === keyOf(turn)) {
      screen.slot = turn; // its length or beginning may have been corrected
      return;
    }
    const current = this.state.current;
    const due =
      turn !== null &&
      ((current && keyOf(current) === keyOf(turn)) || (realm !== null && realm >= beginOf(turn) - VIDEO_CUE_AHEAD_MS));
    if (due) {
      // In the place of whatever the player held: one video at a time.
      this._cueVideo(turn, this.videoOf(turn.track));
    } else if (screen.slot) {
      this._releaseVideo();
    }
  }

  _driveVideo(sounding, now) {
    const screen = this.screen;
    if (!screen.slot || screen.phase === 'failed') {
      return;
    }
    if (screen.phase === 'loading') {
      if (now - screen.loadedAt > LOAD_TIMEOUT_MS) {
        screen.phase = 'failed';
        screen.reason = REASON.OFFLINE;
      }
      return;
    }
    this._applyVideoVolume(screen);
    if (screen.phase === 'finished') {
      return;
    }
    const active = ['starting', 'playing', 'paused'].includes(screen.phase);
    if (screen !== sounding) {
      // Waiting for its turn, or overtaken by the slot after it: silent.
      if (active) {
        screen.api.pause();
      }
      screen.phase = 'ready';
    } else if (screen.phase === 'ready') {
      screen.phase = 'starting';
      screen.lastCheckAt = now;
      screen.aimed = 'start';
      screen.api.play(Math.round(this._expected(screen) + this.videoLatencyMs.start));
    }
  }

  // -------------------------------------------------------------------------
  // The whole picture
  // -------------------------------------------------------------------------

  _wanted(realm) {
    const slots = [];
    for (const slot of [this.state.current, this.state.next]) {
      if (!slot || !this._known(slot)) {
        continue;
      }
      if (realm !== null && realm >= endOf(slot)) {
        continue; // over
      }
      if (!slots.some((other) => keyOf(other) === keyOf(slot))) {
        slots.push(slot);
      }
    }
    return slots;
  }

  _sync() {
    const now = this.localNow();
    const realm = this.realmNow();
    const all = this._wanted(realm);
    const wanted = all.filter((slot) => !this._isVideo(slot));
    const keys = new Set(wanted.map(keyOf));

    for (const deck of this.decks) {
      if (deck.slot && !keys.has(deck.key)) {
        this._release(deck);
      }
    }
    for (const slot of wanted) {
      const holder = this.decks.find((deck) => deck.key === keyOf(slot));
      if (holder) {
        holder.slot = slot; // its length or beginning may have been corrected
        continue;
      }
      const free = this.decks.find((deck) => deck.phase === 'idle');
      if (free) {
        this._load(free, slot);
      }
    }
    if (this.screen.api) {
      this._syncVideo(all.filter((slot) => this._isVideo(slot)), realm);
    }

    // The slot whose turn it is: of those that have begun, the one that began last.
    let sounding = null;
    if (realm !== null) {
      for (const deck of [...this.decks, this.screen]) {
        if (deck.slot && realm >= beginOf(deck.slot) - START_LEAD_MS) {
          if (!sounding || beginOf(deck.slot) > beginOf(sounding.slot)) {
            sounding = deck;
          }
        }
      }
    }
    // In a crossfade the slot it overtook goes on until its end, fading out.
    const overlap = this._overlap();
    const fadingOut = (deck) =>
      overlap !== null && sounding !== null && sounding.key === overlap.inKey && deck.key === overlap.outKey;

    for (const deck of this.decks) {
      if (!deck.slot) {
        continue;
      }
      if (deck.phase === 'loading' && now - deck.loadedAt > LOAD_TIMEOUT_MS) {
        this._fail(deck, REASON.OFFLINE);
      }
      if (deck !== sounding && !fadingOut(deck)) {
        // Waiting for its turn (or overtaken by the slot after it): silent.
        if (deck.phase === 'playing' || deck.phase === 'starting') {
          deck.api.pause();
          deck.phase = 'ready';
        }
        continue;
      }
      if (deck.phase === 'ready') {
        const willSeek = this._expected(deck) > DRIFT_MS;
        this._setVolume(deck, willSeek ? 0 : this._deckVolume(deck));
        deck.muffledSince = willSeek ? now : null;
        deck.phase = 'starting';
        deck.startAskedAt = now;
        deck.api.play();
      } else if (deck.phase === 'starting') {
        if (now - deck.startAskedAt > START_TIMEOUT_MS) {
          this._fail(deck, REASON.NO_START);
        }
      } else if (deck.phase === 'playing') {
        if (deck.muffledSince !== null && now - deck.muffledSince > MUFFLE_MAX_MS) {
          deck.muffledSince = null; // never leave it silent for long
        }
        this._applyVolume(deck);
      }
    }
    this._driveVideo(sounding, now);

    this._report(sounding, realm);
  }

  status() {
    return this.lastStatus || { player: PLAYER.IDLE, track: 0, reason: REASON.NONE };
  }

  /** What the video player is kept from: 'paused' (by the listener, with YouTube's own controls) or ''. */
  videoHeld() {
    return this.screen.phase === 'paused' ? 'paused' : '';
  }

  /** The slots of the newest STATE, without a video the app was never told of. */
  _stated() {
    return [this.state.current, this.state.next].filter((slot) => slot && this._known(slot));
  }

  _report(sounding, realm) {
    const now = this.localNow();
    let status = { player: PLAYER.IDLE, track: 0, reason: REASON.NONE };
    const shown = sounding || [...this.decks, this.screen].find((deck) => deck.slot);
    if (shown) {
      status.track = shown.slot.track;
      if (shown.phase === 'failed') {
        status.player = PLAYER.FAILED;
        status.reason = shown.reason;
      } else if (shown.phase === 'finished') {
        status.player = PLAYER.FINISHED;
      } else if (shown.phase === 'playing' && realm !== null) {
        status.player = now - shown.lastProgressAt > BUFFERING_MS ? PLAYER.BUFFERING : PLAYER.PLAYING;
      } else if (shown.phase === 'paused') {
        // A video the listener paused: it has the video and waits for them.
        status.player = PLAYER.BUFFERING;
      } else {
        status.player = PLAYER.LOADING;
      }
    } else if (this._stated().length > 0) {
      // Something is wanted but both decks are busy, or its time is over.
      const slot = this._stated()[0];
      const over = realm !== null && realm >= endOf(slot);
      status = { player: over ? PLAYER.FINISHED : PLAYER.LOADING, track: slot.track, reason: REASON.NONE };
    }
    const last = this.lastStatus;
    if (!last || last.player !== status.player || last.track !== status.track || last.reason !== status.reason) {
      this.lastStatus = status;
      this.onStatus(status);
    }
  }
}

module.exports = { Programme, DRIFT_MS, SEEK_GAP_MS, START_LEAD_MS, VIDEO_DRIFT_MS, VIDEO_CHECK_MS, VIDEO_CUE_AHEAD_MS, keyOf };
