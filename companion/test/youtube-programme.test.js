'use strict';

// YouTube slots in the programme (docs/YOUTUBE.md, section 4): one video
// player beside the two SoundCloud decks, here a stand-in that writes down
// what it is asked.

const test = require('node:test');
const assert = require('node:assert/strict');
const { Programme, VIDEO_DRIFT_MS, VIDEO_CHECK_MS, VIDEO_CUE_AHEAD_MS } = require('../src/main/programme');
const { PLAYER, REASON } = require('../src/main/messages');
const { trackOf } = require('../src/main/youtube-url');

const REALM = 1796000000000;
const RICK = 'dQw4w9WgXcQ';
const DEMO = 'M7lc1UVf-VE';
const RICK_TRACK = trackOf(RICK);
const DEMO_TRACK = trackOf(DEMO);

/**
 * Two decks and a video player that write down what they are asked, a clock
 * moved by hand, and realm = local + REALM. `known` is what the addon said
 * with VIDEO; `video: false` leaves the video player out, as before 0.8.
 */
function rig(options = {}) {
  let local = 1000;
  const calls = [[], []];
  const screen = [];
  const videos = new Map(options.known || [[RICK_TRACK, RICK], [DEMO_TRACK, DEMO]]);
  const decks = [0, 1].map((index) => ({
    load: (track) => calls[index].push(['load', track]),
    play: () => calls[index].push(['play']),
    pause: () => calls[index].push(['pause']),
    seekTo: (ms) => calls[index].push(['seekTo', ms]),
    setVolume: (value) => calls[index].push(['setVolume', value]),
  }));
  const player = {
    cue: (video, startMs) => screen.push(['cue', video, startMs]),
    play: (atMs) => screen.push(['play', atMs]),
    pause: () => screen.push(['pause']),
    seekTo: (ms) => screen.push(['seekTo', ms]),
    setVolume: (value, muted) => screen.push(['setVolume', value, muted]),
    clear: () => screen.push(['clear']),
  };
  const statuses = [];
  const programme = new Programme({
    decks,
    video: options.video === false ? undefined : player,
    videoOf: (track) => videos.get(track) || null,
    realmNow: () => REALM + local,
    localNow: () => local,
    onStatus: (status) => statuses.push(status),
  });
  const rigged = {
    programme,
    calls,
    screen,
    videos,
    statuses,
    realm: () => REALM + local,
    advance(ms, step = 50) {
      for (let passed = 0; passed < ms; passed += step) {
        local += Math.min(step, ms - passed);
        programme.tick();
      }
    },
    /** A deck's report, as in programme.test.js. */
    event(index, type, track, more) {
      programme.deckEvent(index, { type, trackId: track, ...more });
    },
    /** The video player's report. */
    video(type, video, more) {
      programme.videoEvent({ type, video, ...more });
    },
    /** Where the video is, as its page says twice a second. */
    time(video, state, positionMs) {
      programme.videoEvent({ type: 'time', video, state, positionMs });
    },
    /** What happened to the window. */
    window(type) {
      programme.videoEvent({ type });
    },
    /** Where in its video a slot should be right now. */
    place(slot) {
      return REALM + local - slot.startAtMs;
    },
    last(index, name) {
      return [...calls[index]].reverse().find((call) => call[0] === name);
    },
    count(index, name) {
      return calls[index].filter((call) => call[0] === name).length;
    },
    asked(name) {
      return screen.filter((call) => call[0] === name);
    },
    lastAsked(name) {
      return [...screen].reverse().find((call) => call[0] === name);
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

/** The video RICK as the current slot, `inMs` into it, cued, started and playing. */
function playing(inMs = 60000, options) {
  const r = rig(options);
  const current = slot(r, RICK_TRACK, -inMs, 600);
  r.programme.setState({ current, next: null, muted: false, volume: 70 });
  r.video('cued', RICK);
  r.video('state', RICK, { state: 'playing', positionMs: inMs });
  return { r, current };
}

// ---------------------------------------------------------------------------
// Starting in step
// ---------------------------------------------------------------------------

test('a video that is the current slot is cued, and started at the place the programme is at', () => {
  const r = rig();
  const current = slot(r, RICK_TRACK, -60000, 213); // one minute in
  r.programme.setState({ current, next: null, muted: false, volume: 70 });
  assert.deepEqual(r.screen, [['cue', RICK, 60000]]);
  assert.deepEqual(r.calls, [[], []], 'no deck is given a video');
  assert.deepEqual(r.status(), { player: PLAYER.LOADING, track: RICK_TRACK, reason: REASON.NONE });
  r.advance(600);
  assert.equal(r.asked('play').length, 0, 'not before the player holds it');
  r.video('cued', RICK);
  assert.deepEqual(r.screen.slice(1), [['setVolume', 70, false], ['play', 60600]], 'where the programme is now, not where it was');
  r.advance(450);
  r.video('state', RICK, { state: 'buffering', positionMs: 60600 });
  assert.equal(r.status().player, PLAYER.LOADING);
  r.video('state', RICK, { state: 'playing', positionMs: 60610 });
  assert.deepEqual(r.status(), { player: PLAYER.PLAYING, track: RICK_TRACK, reason: REASON.NONE });
  assert.equal(r.asked('seekTo').length, 0);
  assert.equal(r.asked('play').length, 1);
});

test('a video that is to come is cued ten seconds ahead, and starts by itself at its beginning, offsetS in', () => {
  const r = rig();
  const next = { track: RICK_TRACK, startAtMs: r.realm() + 15000 - 30000, durationS: 213, offsetS: 30 }; // sounds in 15 s, from 0:30
  r.programme.setState({ current: null, next, muted: false, volume: 60 });
  assert.deepEqual(r.screen, [], 'more than ten seconds away: no video is loaded, so no window is shown');
  assert.equal(r.status().player, PLAYER.LOADING);
  r.advance(15000 - VIDEO_CUE_AHEAD_MS - 50);
  assert.deepEqual(r.screen, []);
  r.advance(50);
  assert.deepEqual(r.screen, [['cue', RICK, 30000]], 'ten seconds before its beginning');
  r.video('cued', RICK);
  r.advance(9850);
  assert.equal(r.asked('play').length, 0, 'cued, and waiting');
  r.advance(50); // 100 ms before its beginning: asked to start, since starting takes a moment
  assert.deepEqual(r.lastAsked('play'), ['play', 30000]);
  r.video('state', RICK, { state: 'playing', positionMs: 30000 });
  assert.deepEqual(r.status(), { player: PLAYER.PLAYING, track: RICK_TRACK, reason: REASON.NONE });
});

test('nothing sounds until the realm clock is known, but the current video is cued', () => {
  let known = false;
  let local = 1000;
  const screen = [];
  const player = { cue: (...args) => screen.push(['cue', ...args]), play: (at) => screen.push(['play', at]), pause() {}, seekTo() {}, setVolume() {}, clear() {} };
  const programme = new Programme({
    decks: [],
    video: player,
    videoOf: () => RICK,
    realmNow: () => (known ? REALM + local : null),
    localNow: () => local,
  });
  programme.setState({ current: { track: RICK_TRACK, startAtMs: REALM - 20000, durationS: 213, offsetS: 0 }, next: null, muted: false, volume: 50 });
  assert.deepEqual(screen, [['cue', RICK, 0]]);
  programme.videoEvent({ type: 'cued', video: RICK });
  local += 1000;
  programme.tick();
  assert.equal(screen.length, 1, 'not started');
  known = true;
  programme.tick();
  assert.deepEqual(screen[1], ['play', 22000]);
});

// ---------------------------------------------------------------------------
// In step
// ---------------------------------------------------------------------------

test('every two seconds the video\'s place is compared, and it jumps when more than 0.75 s away', () => {
  const { r, current } = playing();
  assert.equal(VIDEO_CHECK_MS, 2000);
  assert.equal(VIDEO_DRIFT_MS, 750);
  r.advance(1000);
  r.time(RICK, 'playing', r.place(current) - 3000);
  assert.equal(r.asked('seekTo').length, 0, 'one second after it was started: not looked at yet');
  r.advance(1000);
  r.time(RICK, 'playing', r.place(current) - 700);
  assert.equal(r.asked('seekTo').length, 0, '0.7 s behind is left alone');
  r.advance(1000);
  r.time(RICK, 'playing', r.place(current) - 2000);
  assert.equal(r.asked('seekTo').length, 0, 'only a second since the last look');
  r.advance(1000);
  r.time(RICK, 'playing', r.place(current) - 900);
  assert.deepEqual(r.asked('seekTo'), [['seekTo', r.place(current)]], '0.9 s behind: it jumps to where it should be');
  // The jump lands 200 ms short: that much is allowed for next time.
  r.advance(2000);
  r.time(RICK, 'playing', r.place(current) - 200);
  assert.equal(r.asked('seekTo').length, 1);
  r.advance(2000);
  r.time(RICK, 'playing', r.place(current) + 800);
  assert.deepEqual(r.lastAsked('seekTo'), ['seekTo', r.place(current) + 100], 'ahead is put right too, aiming a little further on');
  assert.equal(r.asked('play').length, 1, 'never started again for it');
  assert.equal(r.asked('pause').length, 0);
});

test('after a stall or an advertisement the first report that it plays again is compared at once', () => {
  const { r, current } = playing();
  r.advance(2000);
  r.time(RICK, 'playing', r.place(current));
  const frozen = r.place(current);
  // Five seconds in which the player does not play the video (it buffers, or shows what YouTube shows).
  for (let i = 0; i < 10; i++) {
    r.advance(500);
    r.time(RICK, i % 2 ? 'buffering' : 'unstarted', frozen);
  }
  assert.equal(r.asked('seekTo').length, 0, 'nothing is done to it meanwhile');
  assert.equal(r.asked('play').length, 1);
  assert.equal(r.asked('pause').length, 0);
  assert.equal(r.status().player, PLAYER.BUFFERING);
  r.advance(500);
  r.time(RICK, 'playing', frozen + 400);
  assert.deepEqual(r.asked('seekTo'), [['seekTo', r.place(current)]], 'back in step');
  assert.equal(r.status().player, PLAYER.PLAYING);
  assert.deepEqual(r.programme.videoLatencyMs, { start: 0, jump: 0 }, 'a delay like that is not taken for the time a jump takes');
});

test('a video that started late is put right two seconds on, and the next one is started that much ahead', () => {
  const r = rig();
  const current = slot(r, RICK_TRACK, -60000, 213);
  r.programme.setState({ current, next: null, muted: false, volume: 70 });
  r.video('cued', RICK);
  r.advance(600); // starting took 0.6 s
  r.video('state', RICK, { state: 'playing', positionMs: 60000 });
  r.advance(1400);
  r.time(RICK, 'playing', r.place(current) - 600);
  assert.equal(r.asked('seekTo').length, 0, 'inside three quarters of a second');
  assert.equal(r.programme.videoLatencyMs.start, 300);
  const again = slot(r, DEMO_TRACK, -5000, 300);
  r.programme.setState({ current: again, next: null, muted: false, volume: 70 });
  r.video('cued', DEMO);
  assert.deepEqual(r.lastAsked('play'), ['play', 5300]);
});

// ---------------------------------------------------------------------------
// One player, no crossfade
// ---------------------------------------------------------------------------

test('no crossfade into a video: the SoundCloud track keeps its volume to the video\'s beginning, and stops there', () => {
  const r = rig();
  const current = slot(r, 1, 0, 10);
  const next = slot(r, RICK_TRACK, 4000, 213); // six seconds of overlap, as a crossfade would be planned
  r.programme.setState({ current, next, muted: false, volume: 80 });
  r.event(0, 'ready', 1, { durationMs: 10000 });
  r.event(0, 'play', 1);
  assert.deepEqual(r.screen, [['cue', RICK, 0]], 'cued while the SoundCloud track plays: cueing plays nothing');
  r.video('cued', RICK);
  r.advance(3850);
  assert.equal(r.asked('play').length, 0);
  assert.equal(r.count(0, 'pause'), 0);
  r.advance(50); // 100 ms before the video's beginning
  assert.deepEqual(r.lastAsked('play'), ['play', 0]);
  assert.deepEqual(r.last(0, 'pause'), ['pause'], 'the track gives way at once');
  r.video('state', RICK, { state: 'playing', positionMs: 0 });
  r.advance(3000); // in the middle of what would have been the fade
  assert.deepEqual(r.calls[0].filter((call) => call[0] === 'setVolume'), [['setVolume', 80]], 'never faded');
  assert.deepEqual(r.asked('setVolume'), [['setVolume', 80, false]], 'the video at full volume from its first moment');
  assert.equal(r.count(0, 'play'), 1, 'and the track is not started again');
  assert.equal(r.count(1, 'load'), 0, 'the video never went to a deck');
  assert.equal(r.status().track, RICK_TRACK);
});

test('no crossfade out of a video: it stops when the SoundCloud track begins, which starts at full volume', () => {
  const { r, current } = playing(203000); // far from its end: the next slot cuts it short
  const next = slot(r, 2, 4000, 100);
  r.programme.setState({ current, next, muted: false, volume: 80 });
  assert.deepEqual(r.calls[0], [['load', 2]], 'the track is loaded ahead of time, as ever');
  r.event(0, 'ready', 2, { durationMs: 100000 });
  r.advance(3850);
  assert.equal(r.count(0, 'play'), 0);
  assert.equal(r.asked('pause').length, 0);
  r.advance(50);
  assert.deepEqual(r.calls[0].slice(-2), [['setVolume', 80], ['play']]);
  assert.deepEqual(r.lastAsked('pause'), ['pause'], 'the video stops there');
  r.event(0, 'play', 2);
  r.advance(3000);
  assert.deepEqual(r.calls[0].filter((call) => call[0] === 'setVolume'), [['setVolume', 80]], 'never faded in');
  assert.deepEqual(r.asked('setVolume'), [['setVolume', 70, false], ['setVolume', 80, false]], 'the video only ever at the player\'s volume');
  assert.equal(r.asked('play').length, 1);
  assert.equal(r.status().track, 2);
  // A video that plays although its turn is over is stopped again.
  r.time(RICK, 'playing', 210000);
  assert.equal(r.asked('pause').length, 2);
});

test('a video is never loaded while another plays: the next one is cued when the one before it is over', () => {
  const r = rig();
  const current = slot(r, RICK_TRACK, -208000, 213); // five seconds left
  const next = slot(r, DEMO_TRACK, 8000, 600); // begins three seconds after that
  r.programme.setState({ current, next, muted: false, volume: 70 });
  assert.deepEqual(r.screen, [['cue', RICK, 208000]]);
  r.video('cued', RICK);
  r.video('state', RICK, { state: 'playing', positionMs: 208000 });
  r.advance(4950);
  assert.equal(r.asked('cue').length, 1, 'within ten seconds of its beginning, but another video plays');
  r.advance(50);
  assert.deepEqual(r.screen.slice(-1), [['cue', DEMO, 0]], 'the moment the first is over, in its place');
  assert.equal(r.asked('clear').length, 0, 'the window is kept: the player is given the next video');
  r.video('cued', DEMO);
  r.advance(2850);
  assert.equal(r.asked('play').length, 1);
  r.advance(50);
  assert.deepEqual(r.lastAsked('play'), ['play', 0]);
});

test('two videos that overlap do not: the one that began last takes the player', () => {
  const { r, current } = playing(100000);
  const next = slot(r, DEMO_TRACK, 4000, 600);
  r.programme.setState({ current, next, muted: false, volume: 70 });
  r.advance(3850);
  assert.equal(r.asked('cue').length, 1, 'not loaded while the other plays');
  r.advance(50);
  assert.deepEqual(r.screen.slice(-1), [['cue', DEMO, 0]]);
  r.video('cued', DEMO);
  assert.deepEqual(r.lastAsked('play'), ['play', 0]);
  r.video('state', RICK, { state: 'playing', positionMs: 104000 }); // a late word about the first
  assert.equal(r.asked('pause').length, 0, 'which is no longer anybody\'s business');
  assert.equal(r.status().track, DEMO_TRACK);
});

test('a video that is over, with none to follow, is cleared from the player', () => {
  const r = rig();
  const current = slot(r, RICK_TRACK, -210000, 213);
  r.programme.setState({ current, next: null, muted: false, volume: 70 });
  r.video('cued', RICK);
  r.video('state', RICK, { state: 'playing', positionMs: 210000 });
  r.advance(2950);
  assert.equal(r.asked('clear').length, 0);
  r.advance(50);
  assert.deepEqual(r.screen.slice(-1), [['clear']]);
  assert.equal(r.status().player, PLAYER.FINISHED);
  // And silence clears it too.
  const other = playing();
  other.r.programme.setState({ current: null, next: null, muted: false, volume: 70 });
  assert.deepEqual(other.r.screen.slice(-1), [['clear']]);
  assert.deepEqual(other.r.status(), { player: PLAYER.IDLE, track: 0, reason: REASON.NONE });
});

// ---------------------------------------------------------------------------
// SoundCloud and YouTube in one STATE
// ---------------------------------------------------------------------------

/** Runs the same story on a rig with the video player and on one as before there were videos. */
function sameDecks(mixedState, plainState, story) {
  const mixed = rig();
  const plain = rig({ video: false });
  mixed.programme.setState(mixedState(mixed));
  plain.programme.setState(plainState(plain));
  story(mixed);
  story(plain);
  assert.deepEqual(mixed.calls, plain.calls, 'the decks are asked exactly what they were asked before there were videos');
  return mixed;
}

test('a SoundCloud track now and a video next: the decks do exactly what they did, and the video comes in its time', () => {
  const sound = (r) => slot(r, 293, -5000, 25); // twenty seconds left
  const mixed = sameDecks(
    (r) => ({ current: sound(r), next: slot(r, RICK_TRACK, 30000, 213), muted: false, volume: 70 }),
    (r) => ({ current: sound(r), next: null, muted: false, volume: 70 }),
    (r) => {
      r.event(0, 'ready', 293, { durationMs: 25000 });
      r.advance(200);
      r.event(0, 'play', 293);
      r.advance(400);
      r.event(0, 'progress', 293, { positionMs: 5600 });
      r.advance(19000);
      r.event(0, 'progress', 293, { positionMs: 24600 });
      r.advance(500); // the track is over; the video, ten seconds away, is cued
      if (r.screen.length > 0) {
        r.video('cued', RICK);
      }
      r.advance(9900);
    },
  );
  assert.deepEqual(mixed.screen, [['cue', RICK, 0], ['setVolume', 70, false], ['play', 0]]);
  assert.equal(mixed.statuses.find((status) => status.track === RICK_TRACK).player, PLAYER.LOADING);
  assert.equal(mixed.statuses.filter((status) => status.track === 293).some((status) => status.player === PLAYER.PLAYING), true);
});

test('a video now and a SoundCloud track next: the track is loaded ahead and starts by itself, as before', () => {
  const sound = (r) => slot(r, 293, 20000, 100);
  const mixed = sameDecks(
    (r) => ({ current: slot(r, RICK_TRACK, -193000, 213), next: sound(r), muted: false, volume: 70 }),
    (r) => ({ current: null, next: sound(r), muted: false, volume: 70 }),
    (r) => {
      r.event(0, 'ready', 293, { durationMs: 100000 });
      if (r.screen.length > 0) {
        r.video('cued', RICK);
        r.video('state', RICK, { state: 'playing', positionMs: 193000 });
      }
      r.advance(19950);
      r.event(0, 'play', 293);
      r.advance(500);
      r.event(0, 'progress', 293, { positionMs: 450 });
    },
  );
  assert.deepEqual(mixed.calls[0], [['load', 293], ['setVolume', 70], ['play']]);
  // The video gives way 100 ms early, when the track is asked to start, as a deck would.
  assert.deepEqual(mixed.screen, [['cue', RICK, 193000], ['setVolume', 70, false], ['play', 193000], ['pause'], ['clear']]);
  assert.deepEqual(mixed.status(), { player: PLAYER.PLAYING, track: 293, reason: REASON.NONE });
});

test('without a video player a track in the videos\' range goes to a deck, as it did', () => {
  const r = rig({ video: false });
  r.programme.setState({ current: slot(r, RICK_TRACK, 0, 213), next: null, muted: false, volume: 70 });
  assert.deepEqual(r.calls[0], [['load', RICK_TRACK]]);
  r.programme.videoEvent({ type: 'closed' });
  r.programme.videoEvent({ type: 'cued', video: RICK });
  assert.deepEqual(r.calls[0], [['load', RICK_TRACK]]);
});

// ---------------------------------------------------------------------------
// The window: minimised, closed
// ---------------------------------------------------------------------------

test('a minimised window is nothing to the programme: the video plays on, and is kept in step', () => {
  // The host only remembers that the window is minimised (youtube-host.js);
  // were the programme told all the same, nothing would come of it.
  const { r, current } = playing();
  const before = r.screen.length;
  r.window('minimized');
  assert.equal(r.screen.length, before, 'nothing is asked of the player: no pause');
  assert.deepEqual(r.status(), { player: PLAYER.PLAYING, track: RICK_TRACK, reason: REASON.NONE }, 'and the addon is told nothing new');
  assert.equal(r.programme.videoHeld(), '');
  // The drift check goes on as always: in step is left alone, out of step is moved.
  r.advance(2000);
  r.time(RICK, 'playing', r.place(current) - 100);
  assert.equal(r.asked('seekTo').length, 0);
  r.advance(2000);
  r.time(RICK, 'playing', r.place(current) - 3000);
  assert.deepEqual(r.asked('seekTo'), [['seekTo', r.place(current)]]);
  assert.equal(r.status().player, PLAYER.PLAYING);
  r.window('restored');
  assert.equal(r.asked('pause').length, 0);
  assert.equal(r.asked('play').length, 1, 'nothing was stopped, so nothing is started again');
  assert.equal(r.statuses.filter((status) => status.player === PLAYER.BUFFERING).length, 0);
});

test('a video whose turn comes while the window is minimised is cued and starts like any other', () => {
  const r = rig();
  r.window('minimized');
  const next = slot(r, RICK_TRACK, 12000, 213);
  r.programme.setState({ current: null, next, muted: false, volume: 70 });
  r.advance(2000);
  assert.deepEqual(r.screen, [['cue', RICK, 0]], 'ten seconds ahead, minimised or not');
  r.video('cued', RICK);
  r.advance(9900);
  assert.deepEqual(r.screen.slice(1), [['setVolume', 70, false], ['play', 0]]);
  r.video('state', RICK, { state: 'playing', positionMs: 0 });
  assert.deepEqual(r.status(), { player: PLAYER.PLAYING, track: RICK_TRACK, reason: REASON.NONE });
  assert.equal(r.asked('pause').length, 0);
});

test('closed by the listener: the video has failed with reason 5, and the next video opens the window again', () => {
  const { r, current } = playing();
  const before = r.screen.length;
  r.window('closed');
  assert.deepEqual(r.status(), { player: PLAYER.FAILED, track: RICK_TRACK, reason: REASON.NO_START });
  assert.equal(REASON.NO_START, 5);
  r.advance(3000);
  r.programme.setState({ current, next: null, muted: false, volume: 70 }); // the same STATE again
  r.video('state', RICK, { state: 'playing', positionMs: 63000 });
  assert.equal(r.screen.length, before, 'nothing is asked for the video that was in it: the window stays closed');
  assert.deepEqual(r.status(), { player: PLAYER.FAILED, track: RICK_TRACK, reason: REASON.NO_START });
  const next = slot(r, DEMO_TRACK, 0, 600);
  r.programme.setState({ current: next, next: null, muted: false, volume: 70 });
  assert.deepEqual(r.screen.slice(before), [['cue', DEMO, 0]], 'cueing the next one shows the window');
  r.video('cued', DEMO);
  assert.deepEqual(r.lastAsked('play'), ['play', 0]);
  assert.equal(r.status().track, DEMO_TRACK);
  assert.notEqual(r.status().player, PLAYER.FAILED);
});

test('closed while a video was only cued: that slot has failed too, and says so when its turn comes', () => {
  const r = rig();
  const current = slot(r, 293, -5000, 15);
  const next = slot(r, RICK_TRACK, 10000, 213);
  r.programme.setState({ current, next, muted: false, volume: 70 });
  r.event(0, 'ready', 293, { durationMs: 15000 });
  r.event(0, 'play', 293);
  r.video('cued', RICK);
  r.window('closed');
  assert.equal(r.status().track, 293, 'the track that plays is not disturbed');
  r.advance(10000);
  assert.deepEqual(r.status(), { player: PLAYER.FAILED, track: RICK_TRACK, reason: REASON.NO_START });
  assert.equal(r.asked('play').length, 0);
  // The same video begun again is a new slot: the window opens for it.
  r.programme.setState({ current: slot(r, RICK_TRACK, -2000, 213), next: null, muted: false, volume: 70 });
  assert.deepEqual(r.screen.slice(-1), [['cue', RICK, 2000]]);
});

test('a page that started over is given the video again, at the place the programme is at', () => {
  const { r, current } = playing();
  r.advance(4000);
  r.window('reset');
  assert.deepEqual(r.screen.slice(-1), [['cue', RICK, r.place(current)]]);
  r.video('cued', RICK);
  assert.deepEqual(r.lastAsked('play'), ['play', 64000]);
});

// ---------------------------------------------------------------------------
// A video the app was never told of
// ---------------------------------------------------------------------------

test('a YouTube slot with no VIDEO is left out, and starts in step as soon as the VIDEO comes', () => {
  const r = rig({ known: [] });
  const current = slot(r, RICK_TRACK, -30000, 213);
  r.programme.setState({ current, next: null, muted: false, volume: 70 });
  r.advance(5000);
  assert.deepEqual(r.screen, [], 'nothing is loaded, so no window is shown');
  assert.deepEqual(r.calls, [[], []], 'and it is no SoundCloud track either');
  assert.deepEqual(r.status(), { player: PLAYER.IDLE, track: 0, reason: REASON.NONE }, 'as if the STATE did not hold it');
  r.videos.set(RICK_TRACK, RICK); // the addon's VIDEO
  r.programme.tick();
  assert.deepEqual(r.screen, [['cue', RICK, 35000]]);
  r.video('cued', RICK);
  assert.deepEqual(r.lastAsked('play'), ['play', 35000]);
});

test('an unknown video beside a SoundCloud track does not disturb the track', () => {
  const r = rig({ known: [] });
  const current = slot(r, 293, 0, 10);
  const next = slot(r, RICK_TRACK, 4000, 213); // would cut the track short, were it known
  r.programme.setState({ current, next, muted: false, volume: 70 });
  r.event(0, 'ready', 293, { durationMs: 10000 });
  r.event(0, 'play', 293);
  r.advance(8000);
  assert.deepEqual(r.screen, []);
  assert.equal(r.count(0, 'pause'), 0, 'it plays to its end');
  assert.deepEqual(r.calls[0].filter((call) => call[0] === 'setVolume'), [['setVolume', 70]]);
  assert.equal(r.count(1, 'load'), 0);
  assert.deepEqual(r.status(), { player: PLAYER.BUFFERING, track: 293, reason: REASON.NONE }, 'only the track is spoken of (no reports came, so: buffering)');
});

test('a video that plays is not let go when the addon\'s word for its number is forgotten', () => {
  const { r, current } = playing();
  r.videos.clear(); // more than 256 newer ones
  r.advance(2000);
  r.programme.setState({ current, next: null, muted: false, volume: 70 });
  assert.equal(r.asked('clear').length, 0);
  assert.equal(r.asked('cue').length, 1);
  assert.equal(r.asked('pause').length, 0);
  assert.deepEqual(r.status(), { player: PLAYER.PLAYING, track: RICK_TRACK, reason: REASON.NONE });
});

// ---------------------------------------------------------------------------
// Volume, the listener's own controls, failures
// ---------------------------------------------------------------------------

test('the player\'s volume is the STATE\'s times the app\'s own, and muted is muted', () => {
  const { r, current } = playing();
  assert.deepEqual(r.asked('setVolume'), [['setVolume', 70, false]]);
  r.programme.setState({ current, next: null, muted: false, volume: 30 });
  assert.deepEqual(r.lastAsked('setVolume'), ['setVolume', 30, false]);
  r.programme.setState({ current, next: null, muted: true, volume: 30 });
  assert.deepEqual(r.lastAsked('setVolume'), ['setVolume', 30, true]);
  r.programme.setState({ current, next: null, muted: false, volume: 100 });
  r.programme.setMasterVolume(50);
  assert.deepEqual(r.lastAsked('setVolume'), ['setVolume', 50, false]);
  r.advance(1000);
  assert.equal(r.asked('setVolume').length, 5, 'said when it changes, not again and again');
  assert.equal(r.asked('play').length, 1);
  assert.equal(r.asked('cue').length, 1);
});

test('paused with YouTube\'s own controls, the video stays paused; played again, it is put back in step', () => {
  const { r, current } = playing();
  r.advance(2000);
  r.time(RICK, 'playing', r.place(current));
  r.video('state', RICK, { state: 'paused', positionMs: 62100 });
  assert.equal(r.status().player, PLAYER.BUFFERING);
  assert.equal(r.programme.videoHeld(), 'paused');
  for (let i = 0; i < 12; i++) {
    r.advance(500);
    r.time(RICK, 'paused', 62100);
  }
  assert.equal(r.asked('play').length, 1, 'the app does not press play for the listener');
  assert.equal(r.asked('seekTo').length, 0);
  r.video('state', RICK, { state: 'playing', positionMs: 62100 });
  assert.equal(r.status().player, PLAYER.PLAYING);
  r.advance(500);
  r.time(RICK, 'playing', 62600);
  assert.deepEqual(r.asked('seekTo'), [['seekTo', r.place(current)]]);
  assert.equal(r.place(current), 68500);
});

test('a cued video started by hand ahead of its time is stopped again', () => {
  const r = rig();
  r.programme.setState({ current: null, next: slot(r, RICK_TRACK, 8000, 213), muted: false, volume: 70 });
  r.video('cued', RICK);
  r.video('state', RICK, { state: 'playing', positionMs: 0 });
  assert.deepEqual(r.screen.slice(-1), [['pause']]);
  r.advance(7900);
  assert.deepEqual(r.lastAsked('play'), ['play', 0], 'and starts in its time all the same');
});

test('a video that reports an error has failed with that reason; one that never loads, with "no connection"', () => {
  for (const reason of [REASON.NOT_FOUND, REASON.NOT_ALLOWED, REASON.NO_START]) {
    const r = rig();
    r.programme.setState({ current: slot(r, RICK_TRACK, -1000, 213), next: null, muted: false, volume: 70 });
    r.video('error', RICK, { reason });
    assert.deepEqual(r.status(), { player: PLAYER.FAILED, track: RICK_TRACK, reason });
    r.advance(3000);
    r.video('cued', RICK);
    assert.equal(r.asked('play').length, 0, 'and is not tried again');
  }
  const midway = playing();
  midway.r.video('error', RICK, { reason: REASON.NOT_ALLOWED });
  assert.deepEqual(midway.r.status(), { player: PLAYER.FAILED, track: RICK_TRACK, reason: REASON.NOT_ALLOWED });
  const odd = rig();
  odd.programme.setState({ current: slot(odd, RICK_TRACK, 0, 213), next: null, muted: false, volume: 70 });
  odd.video('error', RICK, { reason: 99 });
  assert.equal(odd.status().reason, REASON.NO_START);
  const slow = rig();
  slow.programme.setState({ current: slot(slow, RICK_TRACK, 0, 213), next: null, muted: false, volume: 70 });
  slow.advance(16000, 500);
  assert.deepEqual(slow.status(), { player: PLAYER.FAILED, track: RICK_TRACK, reason: REASON.OFFLINE });
});

test('a video that takes long to start (an advertisement first) has not failed', () => {
  const r = rig();
  const current = slot(r, RICK_TRACK, 0, 213);
  r.programme.setState({ current, next: null, muted: false, volume: 70 });
  r.video('cued', RICK);
  for (let i = 0; i < 60; i++) {
    r.advance(500);
    r.time(RICK, 'unstarted', 0);
  }
  assert.deepEqual(r.status(), { player: PLAYER.LOADING, track: RICK_TRACK, reason: REASON.NONE });
  assert.equal(r.asked('play').length, 1, 'asked once, and then left to YouTube');
  assert.equal(r.asked('seekTo').length, 0);
  r.time(RICK, 'playing', 0);
  r.advance(500);
  r.time(RICK, 'playing', 500);
  assert.deepEqual(r.asked('seekTo'), [['seekTo', r.place(current)]], 'put in step when the video itself plays');
});

test('a video that ends before its slot is over is finished; reports about another video are ignored', () => {
  const { r } = playing();
  const before = r.screen.length;
  r.video('state', DEMO, { state: 'ended', positionMs: 0 });
  r.video('error', DEMO, { reason: REASON.NOT_FOUND });
  r.time(DEMO, 'playing', 5);
  r.programme.videoEvent(null);
  r.programme.videoEvent({ type: 'nonsense', video: RICK });
  assert.equal(r.status().player, PLAYER.PLAYING);
  assert.equal(r.screen.length, before);
  r.video('state', RICK, { state: 'ended', positionMs: 212000 });
  assert.deepEqual(r.status(), { player: PLAYER.FINISHED, track: RICK_TRACK, reason: REASON.NONE });
  r.time(RICK, 'playing', 100); // played again from its end screen
  assert.deepEqual(r.screen.slice(before), [['pause']]);
});
