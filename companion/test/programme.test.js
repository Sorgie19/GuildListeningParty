'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { Programme, DRIFT_MS } = require('../src/main/programme');
const { PLAYER, REASON } = require('../src/main/messages');

const REALM = 1796000000000;

/** Two decks that write down what they are asked, a clock moved by hand, and realm = local + REALM. */
function rig(options = {}) {
  let local = 1000;
  let clockKnown = options.clockKnown !== false;
  const calls = [[], []];
  const decks = [0, 1].map((index) => ({
    load: (track) => calls[index].push(['load', track]),
    play: () => calls[index].push(['play']),
    pause: () => calls[index].push(['pause']),
    seekTo: (ms) => calls[index].push(['seekTo', ms]),
    setVolume: (value) => calls[index].push(['setVolume', value]),
  }));
  const statuses = [];
  const programme = new Programme({
    decks,
    realmNow: () => (clockKnown ? REALM + local : null),
    localNow: () => local,
    onStatus: (status) => statuses.push(status),
  });
  const rigged = {
    programme,
    calls,
    statuses,
    realm: () => REALM + local,
    advance(ms, step = 50) {
      for (let passed = 0; passed < ms; passed += step) {
        local += Math.min(step, ms - passed);
        programme.tick();
      }
    },
    learnClock() {
      clockKnown = true;
      programme.tick();
    },
    event(index, type, track, more) {
      programme.deckEvent(index, { type, trackId: track, ...more });
    },
    names(index) {
      return calls[index].map((call) => call[0]);
    },
    last(index, name) {
      return [...calls[index]].reverse().find((call) => call[0] === name);
    },
    count(index, name) {
      return calls[index].filter((call) => call[0] === name).length;
    },
    status() {
      return statuses[statuses.length - 1];
    },
  };
  return rigged;
}

function slot(rigged, track, startInMs, durationS, offsetS = 0) {
  return { track, startAtMs: rigged.realm() + startInMs, durationS, offsetS };
}

test('silence: nothing is loaded and the player is idle', () => {
  const r = rig();
  r.programme.setState({ current: null, next: null, muted: false, volume: 70 });
  assert.deepEqual(r.calls, [[], []]);
  assert.deepEqual(r.status(), { player: PLAYER.IDLE, track: 0, reason: REASON.NONE });
});

test('a current slot is loaded, started, and put at the position the programme is at', () => {
  const r = rig();
  const current = slot(r, 293, -60000, 187); // one minute in
  r.programme.setState({ current, next: null, muted: false, volume: 70 });
  assert.deepEqual(r.calls[0], [['load', 293]]);
  assert.equal(r.status().player, PLAYER.LOADING);
  r.event(0, 'ready', 293, { durationMs: 187000 });
  // It starts silent, because it will begin at the top and has to be moved.
  assert.deepEqual(r.calls[0].slice(1), [['setVolume', 0], ['play']]);
  r.advance(200);
  r.event(0, 'play', 293);
  assert.deepEqual(r.last(0, 'seekTo'), ['seekTo', 60200]);
  assert.equal(r.status().player, PLAYER.PLAYING);
  assert.equal(r.status().track, 293);
  // Once the position reports show it is in place, the volume comes up.
  r.advance(400);
  r.event(0, 'progress', 293, { positionMs: 60600 });
  assert.deepEqual(r.last(0, 'setVolume'), ['setVolume', 70]);
  assert.equal(r.count(0, 'seekTo'), 1);
});

test('nothing sounds until the realm clock is known', () => {
  const r = rig({ clockKnown: false });
  r.programme.setState({ current: { track: 5, startAtMs: REALM, durationS: 600, offsetS: 0 }, next: null, muted: false, volume: 50 });
  r.event(0, 'ready', 5, { durationMs: 600000 });
  r.advance(1000);
  assert.deepEqual(r.names(0), ['load']);
  assert.equal(r.status().player, PLAYER.LOADING);
  r.learnClock();
  assert.ok(r.names(0).includes('play'));
});

test('the next slot is loaded ahead of time and starts by itself when its beginning comes', () => {
  const r = rig();
  const current = slot(r, 1, -10000, 12); // two seconds left
  const next = slot(r, 2, 3000, 100); // begins in three seconds
  r.programme.setState({ current, next, muted: false, volume: 80 });
  assert.deepEqual(r.calls[0][0], ['load', 1]);
  assert.deepEqual(r.calls[1][0], ['load', 2]);
  r.event(0, 'ready', 1, { durationMs: 12000 });
  r.event(1, 'ready', 2, { durationMs: 100000 });
  r.event(0, 'play', 1);
  assert.equal(r.count(1, 'play'), 0, 'the next one waits');
  r.advance(1900);
  assert.equal(r.count(1, 'play'), 0);
  assert.equal(r.status().track, 1);
  r.advance(100); // the current slot is over: it stops, and nothing sounds in the gap
  assert.deepEqual(r.last(0, 'pause'), ['pause']);
  assert.equal(r.count(1, 'play'), 0);
  r.advance(900); // 100 ms before its beginning: asked to start, since starting takes a moment
  assert.equal(r.count(1, 'play'), 1);
  assert.deepEqual(r.calls[1].slice(-2), [['setVolume', 80], ['play']], 'at full volume: it begins at its start');
  r.event(1, 'play', 2);
  assert.equal(r.count(1, 'seekTo'), 0, 'on time: not moved');
  assert.equal(r.status().track, 2);
  assert.equal(r.status().player, PLAYER.PLAYING);
});

test('a slot that begins partway is started at its beginning and moved to its offset', () => {
  const r = rig();
  const next = { track: 9, startAtMs: r.realm() + 2000 - 30000, durationS: 600, offsetS: 30 };
  r.programme.setState({ current: null, next, muted: false, volume: 60 });
  r.event(0, 'ready', 9, { durationMs: 600000 });
  r.advance(1000);
  assert.equal(r.count(0, 'play'), 0);
  r.advance(1000);
  assert.equal(r.count(0, 'play'), 1);
  r.event(0, 'play', 9);
  const seek = r.last(0, 'seekTo');
  assert.ok(seek[1] >= 30000 && seek[1] <= 30100, `moved to its offset, got ${seek[1]}`);
});

test('a queued song with a time to begin at follows the current one, begins there, and is left alone when it is the current slot', () => {
  const r = rig();
  const current = slot(r, 1, -10000, 12); // two seconds left
  // It begins in three seconds, 2530 s into it: its first second would have
  // been that much earlier (the addon's docs/PROTOCOL.md, "nextOffset").
  const next = { track: 2, startAtMs: r.realm() + 3000 - 2530000, durationS: 7200, offsetS: 2530 };
  r.programme.setState({ current, next, muted: false, volume: 80 });
  assert.deepEqual(r.calls[1][0], ['load', 2], 'loaded ahead of time');
  r.event(0, 'ready', 1, { durationMs: 12000 });
  r.event(1, 'ready', 2, { durationMs: 7200000 });
  r.event(0, 'play', 1);
  r.advance(2000);
  assert.equal(r.count(1, 'play'), 0, 'not before its beginning, though its first second is long past');
  r.advance(900); // 100 ms before its beginning
  assert.equal(r.count(1, 'play'), 1);
  r.event(1, 'play', 2);
  const seek = r.last(1, 'seekTo');
  assert.ok(seek[1] >= 2530000 && seek[1] <= 2530300, `moved to where it begins, got ${seek[1]}`);
  assert.equal(r.status().track, 2);
  // The DJ's copy now says the same song as the current one: the same slot
  // (same track, same startAtMs), so there is nothing to start over.
  r.advance(500);
  const before = r.calls[1].length;
  r.programme.setState({ current: next, next: null, muted: false, volume: 80 });
  assert.deepEqual(r.calls[1].slice(before).filter((call) => call[0] !== 'setVolume'), [], 'the deck plays on');
  assert.equal(r.status().track, 2);
});

test('what is no longer in the newest STATE stops; what still is, is left undisturbed', () => {
  const r = rig();
  const a = slot(r, 1, -5000, 300);
  const b = slot(r, 2, 295000, 200);
  r.programme.setState({ current: a, next: b, muted: false, volume: 70 });
  r.event(0, 'ready', 1, { durationMs: 300000 });
  r.event(1, 'ready', 2, { durationMs: 200000 });
  r.event(0, 'play', 1);
  r.advance(500);
  r.event(0, 'progress', 1, { positionMs: 5500 });
  const before = r.calls[0].length;
  // The DJ changes what follows: the current slot is the same one.
  const c = slot(r, 3, 294500, 100);
  r.programme.setState({ current: a, next: c, muted: false, volume: 70 });
  assert.equal(r.calls[0].length, before, 'the playing deck was not touched');
  assert.deepEqual(r.calls[1].slice(-2), [['pause'], ['load', 3]]);
  // The DJ stops the music.
  r.programme.setState({ current: null, next: null, muted: false, volume: 70 });
  assert.deepEqual(r.last(0, 'pause'), ['pause']);
  assert.deepEqual(r.status(), { player: PLAYER.IDLE, track: 0, reason: REASON.NONE });
});

test('the same track begun again is a different slot', () => {
  const r = rig();
  const first = slot(r, 7, -20000, 300);
  r.programme.setState({ current: first, next: null, muted: false, volume: 70 });
  r.event(0, 'ready', 7, { durationMs: 300000 });
  r.event(0, 'play', 7);
  // A jump to another spot: same track, another startAtMs.
  const jumped = slot(r, 7, -120000, 300);
  r.programme.setState({ current: jumped, next: null, muted: false, volume: 70 });
  assert.deepEqual(r.calls[0].slice(-2), [['pause'], ['load', 7]]);
});

test('volume and mute are applied without restarting anything', () => {
  const r = rig();
  const current = slot(r, 1, 0, 300);
  r.programme.setState({ current, next: null, muted: false, volume: 70 });
  r.event(0, 'ready', 1, { durationMs: 300000 });
  r.event(0, 'play', 1);
  const plays = r.count(0, 'play');
  r.programme.setState({ current, next: null, muted: false, volume: 30 });
  assert.deepEqual(r.last(0, 'setVolume'), ['setVolume', 30]);
  r.programme.setState({ current, next: null, muted: true, volume: 30 });
  assert.deepEqual(r.last(0, 'setVolume'), ['setVolume', 0]);
  r.programme.setState({ current, next: null, muted: false, volume: 100 });
  r.programme.setMasterVolume(50);
  assert.deepEqual(r.last(0, 'setVolume'), ['setVolume', 50]);
  assert.equal(r.count(0, 'play'), plays);
  assert.equal(r.count(0, 'load'), 1);
});

test('drift is only corrected beyond 350 ms, and not more often than every two seconds', () => {
  const r = rig();
  const current = slot(r, 1, 0, 600);
  r.programme.setState({ current, next: null, muted: false, volume: 70 });
  r.event(0, 'ready', 1, { durationMs: 600000 });
  r.event(0, 'play', 1);
  r.advance(1000);
  r.event(0, 'progress', 1, { positionMs: 1000 - (DRIFT_MS - 50) });
  assert.equal(r.count(0, 'seekTo'), 0, 'a small error is left alone');
  r.advance(1000);
  r.event(0, 'progress', 1, { positionMs: 2000 - 900 }); // 900 ms behind
  assert.equal(r.count(0, 'seekTo'), 1);
  assert.deepEqual(r.last(0, 'seekTo'), ['seekTo', 2000]);
  // The seek lands 200 ms short: that much is allowed for next time, and no second seek follows yet.
  r.advance(500);
  r.event(0, 'progress', 1, { positionMs: 2500 - 200 });
  r.advance(500);
  r.event(0, 'progress', 1, { positionMs: 3000 - 1000 });
  assert.equal(r.count(0, 'seekTo'), 1, 'less than two seconds since the last one');
  r.advance(1100);
  r.event(0, 'progress', 1, { positionMs: 4100 - 1000 });
  assert.equal(r.count(0, 'seekTo'), 2);
  assert.deepEqual(r.last(0, 'seekTo'), ['seekTo', 4100 + 100], 'the next seek aims a little ahead');
});

test('a track that only offers a preview is not played', () => {
  const r = rig();
  r.programme.setState({ current: slot(r, 1, -5000, 240), next: null, muted: false, volume: 70 });
  r.event(0, 'ready', 1, { durationMs: 30000 });
  assert.equal(r.count(0, 'play'), 0);
  assert.deepEqual(r.status(), { player: PLAYER.FAILED, track: 1, reason: REASON.PREVIEW });
});

test('failures are reported with their reason', () => {
  const r = rig();
  r.programme.setState({ current: slot(r, 1, 0, 240), next: null, muted: false, volume: 70 });
  r.event(0, 'error', 1, { reason: REASON.NOT_ALLOWED });
  assert.deepEqual(r.status(), { player: PLAYER.FAILED, track: 1, reason: REASON.NOT_ALLOWED });
  // A track that never loads.
  const slow = rig();
  slow.programme.setState({ current: slot(slow, 2, 0, 240), next: null, muted: false, volume: 70 });
  slow.advance(16000, 500);
  assert.deepEqual(slow.status(), { player: PLAYER.FAILED, track: 2, reason: REASON.OFFLINE });
  // A player that will not start.
  const stuck = rig();
  stuck.programme.setState({ current: slot(stuck, 3, 0, 240), next: null, muted: false, volume: 70 });
  stuck.event(0, 'ready', 3, { durationMs: 240000 });
  stuck.advance(9000, 500);
  assert.deepEqual(stuck.status(), { player: PLAYER.FAILED, track: 3, reason: REASON.NO_START });
});

test('a slot is over at its end, whatever the deck says', () => {
  const r = rig();
  r.programme.setState({ current: slot(r, 1, -8000, 10), next: null, muted: false, volume: 70 });
  r.event(0, 'ready', 1, { durationMs: 60000 });
  r.event(0, 'play', 1);
  r.advance(2500);
  assert.deepEqual(r.last(0, 'pause'), ['pause']);
  assert.equal(r.status().player, PLAYER.FINISHED);
  assert.equal(r.status().track, 1);
});

test('a deck that finishes early is reported as finished', () => {
  const r = rig();
  r.programme.setState({ current: slot(r, 1, 0, 100), next: null, muted: false, volume: 70 });
  r.event(0, 'ready', 1, { durationMs: 95000 });
  r.event(0, 'play', 1);
  r.event(0, 'finish', 1);
  assert.equal(r.status().player, PLAYER.FINISHED);
});

test('a player paused from outside is started again; position reports count as started', () => {
  const r = rig();
  r.programme.setState({ current: slot(r, 1, 0, 300), next: null, muted: false, volume: 70 });
  r.event(0, 'ready', 1, { durationMs: 300000 });
  r.event(0, 'play', 1);
  const plays = r.count(0, 'play');
  r.event(0, 'pause', 1);
  assert.equal(r.count(0, 'play'), plays + 1);
  r.advance(300);
  r.event(0, 'progress', 1, { positionMs: 300 });
  assert.equal(r.status().player, PLAYER.PLAYING);
});

test('no position reports for a while reads as buffering', () => {
  const r = rig();
  r.programme.setState({ current: slot(r, 1, 0, 300), next: null, muted: false, volume: 70 });
  r.event(0, 'ready', 1, { durationMs: 300000 });
  r.event(0, 'play', 1);
  r.advance(3000, 500);
  assert.equal(r.status().player, PLAYER.BUFFERING);
  r.event(0, 'progress', 1, { positionMs: 3000 });
  assert.equal(r.status().player, PLAYER.PLAYING);
});

/** The volumes of an equal-power crossfade `through` (0 to 1) of the way along. */
function faded(volume, through) {
  const angle = (through * Math.PI) / 2;
  return { out: Math.round(volume * Math.cos(angle)), in: Math.round(volume * Math.sin(angle)) };
}

/** Deck 0 plays song 1 from now for ten seconds; song 2 begins four seconds in: a six-second crossfade. */
function crossfading(volume = 80) {
  const r = rig();
  const current = slot(r, 1, 0, 10);
  const next = slot(r, 2, 4000, 200);
  r.programme.setState({ current, next, muted: false, volume });
  r.event(0, 'ready', 1, { durationMs: 10000 });
  r.event(1, 'ready', 2, { durationMs: 200000 });
  r.event(0, 'play', 1);
  return { r, current, next };
}

test('an overlap is a crossfade: both decks play, the current one fading out and the next one in', () => {
  const { r } = crossfading();
  assert.deepEqual(r.last(0, 'setVolume'), ['setVolume', 80], 'full volume before the overlap');
  r.advance(3900); // 100 ms before the next slot begins: asked to start, silent
  assert.equal(r.count(1, 'play'), 1);
  assert.deepEqual(r.last(1, 'setVolume'), ['setVolume', 0]);
  assert.equal(r.count(0, 'pause'), 0, 'the current one goes on');
  r.event(1, 'play', 2);
  r.advance(1600); // a quarter of the way through
  let expected = faded(80, 0.25);
  assert.deepEqual(r.last(0, 'setVolume'), ['setVolume', expected.out]);
  assert.deepEqual(r.last(1, 'setVolume'), ['setVolume', expected.in]);
  r.advance(1500); // halfway: as loud as each other
  expected = faded(80, 0.5);
  assert.equal(expected.out, expected.in);
  assert.deepEqual(r.last(0, 'setVolume'), ['setVolume', expected.out]);
  assert.deepEqual(r.last(1, 'setVolume'), ['setVolume', expected.in]);
  r.advance(2850); // nearly at the end
  assert.ok(r.last(0, 'setVolume')[1] <= 3, `nearly silent, got ${r.last(0, 'setVolume')[1]}`);
  assert.ok(r.last(1, 'setVolume')[1] >= 79);
  assert.equal(r.count(0, 'pause'), 0);
  r.advance(200); // the current slot is over: its deck stops, the next one is at full volume
  assert.deepEqual(r.last(0, 'pause'), ['pause']);
  assert.deepEqual(r.last(1, 'setVolume'), ['setVolume', 80]);
  assert.equal(r.status().track, 2);
  assert.equal(r.count(1, 'seekTo'), 0, 'on time: not moved');
});

test('the crossfade follows the player\'s volume, the app\'s and mute', () => {
  const { r, current, next } = crossfading();
  r.advance(3900);
  r.event(1, 'play', 2);
  r.advance(3100); // halfway
  r.programme.setState({ current, next, muted: true, volume: 80 });
  assert.deepEqual(r.last(0, 'setVolume'), ['setVolume', 0]);
  assert.deepEqual(r.last(1, 'setVolume'), ['setVolume', 0]);
  assert.equal(r.count(0, 'pause') + r.count(1, 'pause'), 0, 'muted, not stopped');
  r.programme.setState({ current, next, muted: false, volume: 80 });
  r.programme.setMasterVolume(50);
  const expected = faded(40, 0.5);
  assert.deepEqual(r.last(0, 'setVolume'), ['setVolume', expected.out]);
  assert.deepEqual(r.last(1, 'setVolume'), ['setVolume', expected.in]);
});

test('a player who arrives in the middle of a crossfade starts both decks at their places and their volumes', () => {
  const r = rig();
  // Song 1 is 100 s in with 6 s left; song 2 began 2 s ago: 8 s of overlap, a quarter gone.
  const current = slot(r, 1, -100000, 106);
  const next = slot(r, 2, -2000, 200);
  r.programme.setState({ current, next, muted: false, volume: 80 });
  r.event(0, 'ready', 1, { durationMs: 106000 });
  r.event(1, 'ready', 2, { durationMs: 200000 });
  assert.equal(r.count(0, 'play'), 1, 'both start');
  assert.equal(r.count(1, 'play'), 1);
  assert.deepEqual(r.last(0, 'setVolume'), ['setVolume', 0], 'silent until moved');
  assert.deepEqual(r.last(1, 'setVolume'), ['setVolume', 0]);
  r.advance(200);
  r.event(0, 'play', 1);
  r.event(1, 'play', 2);
  assert.deepEqual(r.last(0, 'seekTo'), ['seekTo', 100200]);
  assert.deepEqual(r.last(1, 'seekTo'), ['seekTo', 2200]);
  r.advance(400);
  r.event(0, 'progress', 1, { positionMs: 100600 });
  r.event(1, 'progress', 2, { positionMs: 2600 });
  const expected = faded(80, 2600 / 8000);
  assert.deepEqual(r.last(0, 'setVolume'), ['setVolume', expected.out]);
  assert.deepEqual(r.last(1, 'setVolume'), ['setVolume', expected.in]);
});

test('without an overlap there is no fade: a next slot that begins as the current one ends plays at full volume', () => {
  const r = rig();
  const current = slot(r, 1, 0, 5);
  const next = slot(r, 2, 5000, 100);
  r.programme.setState({ current, next, muted: false, volume: 70 });
  r.event(0, 'ready', 1, { durationMs: 5000 });
  r.event(1, 'ready', 2, { durationMs: 100000 });
  r.event(0, 'play', 1);
  r.advance(4900);
  assert.deepEqual(r.last(1, 'setVolume'), ['setVolume', 70], 'at full volume from its first moment');
  assert.deepEqual(r.last(0, 'pause'), ['pause'], 'and the current one gives way, as before');
  assert.deepEqual(r.last(0, 'setVolume'), ['setVolume', 70], 'never faded');
});

test('events about a track a deck no longer holds are ignored', () => {
  const r = rig();
  r.programme.setState({ current: slot(r, 1, 0, 300), next: null, muted: false, volume: 70 });
  r.programme.setState({ current: slot(r, 2, 0, 300), next: null, muted: false, volume: 70 });
  // Deck 0 was given track 2 after track 1 was dropped; a late "ready" for 1 arrives.
  const before = r.calls[0].length + r.calls[1].length;
  r.event(0, 'ready', 1, { durationMs: 300000 });
  r.event(1, 'ready', 1, { durationMs: 300000 });
  assert.equal(r.calls[0].length + r.calls[1].length, before);
});
