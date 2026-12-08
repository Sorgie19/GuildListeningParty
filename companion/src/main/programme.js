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

const { PLAYER, REASON } = require('./messages');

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
  // The whole picture
  // -------------------------------------------------------------------------

  _wanted(realm) {
    const slots = [];
    for (const slot of [this.state.current, this.state.next]) {
      if (!slot) {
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
    const wanted = this._wanted(realm);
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

    // The slot whose turn it is: of those that have begun, the one that began last.
    let sounding = null;
    if (realm !== null) {
      for (const deck of this.decks) {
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

    this._report(sounding, realm);
  }

  status() {
    return this.lastStatus || { player: PLAYER.IDLE, track: 0, reason: REASON.NONE };
  }

  _report(sounding, realm) {
    const now = this.localNow();
    let status = { player: PLAYER.IDLE, track: 0, reason: REASON.NONE };
    const shown = sounding || this.decks.find((deck) => deck.slot);
    if (shown) {
      status.track = shown.slot.track;
      if (shown.phase === 'failed') {
        status.player = PLAYER.FAILED;
        status.reason = shown.reason;
      } else if (shown.phase === 'finished') {
        status.player = PLAYER.FINISHED;
      } else if (shown.phase === 'playing' && realm !== null) {
        status.player = now - shown.lastProgressAt > BUFFERING_MS ? PLAYER.BUFFERING : PLAYER.PLAYING;
      } else {
        status.player = PLAYER.LOADING;
      }
    } else if (this.state.current || this.state.next) {
      // Something is wanted but both decks are busy, or its time is over.
      const slot = this.state.current || this.state.next;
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

module.exports = { Programme, DRIFT_MS, SEEK_GAP_MS, START_LEAD_MS, keyOf };
