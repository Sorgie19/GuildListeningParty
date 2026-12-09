'use strict';

// YouTube on the bridge (docs/YOUTUBE.md, section 3): the new messages, and
// what the Controller does about VIDEO, RESOLVE, OPEN and STATUS, with
// stand-ins for the game's link, YouTube's embed service and the player.

const test = require('node:test');
const assert = require('node:assert/strict');
const { encodeUp, decodeUp, encodeDown, decodeDown, RESOLVED, PLAYER, REASON, UP_TYPE } = require('../src/main/messages');
const { Controller } = require('../src/main/controller');
const { Programme } = require('../src/main/programme');
const { YouTubeHost, LINGER_MS } = require('../src/main/youtube-host');
const { trackOf, ALPHABET } = require('../src/main/youtube-url');

const REALM = 1796000000000;
const RICK = 'dQw4w9WgXcQ';
const DEMO = 'M7lc1UVf-VE';
const RICK_TRACK = trackOf(RICK);
const DEMO_TRACK = trackOf(DEMO);

function settle() {
  return new Promise((resolve) => setImmediate(resolve));
}

// ---------------------------------------------------------------------------
// The messages
// ---------------------------------------------------------------------------

test('VIDEO survives the round trip, and what is not a video is refused', () => {
  const bytes = encodeUp.video({ track: RICK_TRACK, video: RICK });
  assert.equal(bytes[0], 0x07);
  assert.equal(UP_TYPE.VIDEO, 0x07);
  assert.deepEqual(decodeUp(bytes), { type: 'VIDEO', track: RICK_TRACK, video: RICK });
  assert.deepEqual(decodeUp(Buffer.concat([bytes, Buffer.from([1, 2, 3])])), { type: 'VIDEO', track: RICK_TRACK, video: RICK }, 'extra bytes are ignored');
  // The decoder does not judge whether the number is the video's: the Controller does.
  assert.deepEqual(decodeUp(encodeUp.video({ track: 5, video: RICK })), { type: 'VIDEO', track: 5, video: RICK });
  assert.equal(decodeUp(bytes.subarray(0, bytes.length - 1)), null, 'cut short');
  assert.equal(decodeUp(bytes.subarray(0, 7)), null, 'no video at all');
  assert.equal(decodeUp(encodeUp.video({ track: 0, video: RICK })), null, 'track 0');
  for (const wrong of ['', 'dQw4w9WgXc', 'dQw4w9WgXcQQ', 'dQw4w9WgXc!', 'dQw4w9 gXcQ', 'https://evil.example/']) {
    assert.equal(decodeUp(encodeUp.video({ track: RICK_TRACK, video: wrong })), null, wrong);
  }
});

test('HELLO says with bit 3 that the app plays YouTube, and is otherwise what it was', () => {
  const plain = encodeDown.hello({ major: 0, minor: 7, patch: 0, signedIn: true, signInAvailable: true, globalAvailable: true });
  const youtube = encodeDown.hello({ major: 0, minor: 7, patch: 0, signedIn: true, signInAvailable: true, globalAvailable: true, youtubeAvailable: true });
  assert.equal(plain[5], 7);
  assert.equal(youtube[5], 15);
  assert.deepEqual(youtube.subarray(0, 5), plain.subarray(0, 5));
  assert.equal(decodeDown(youtube).youtubeAvailable, true);
  assert.equal(decodeDown(youtube).globalAvailable, true);
  assert.equal('youtubeAvailable' in decodeDown(plain), false);
  assert.equal(encodeDown.hello({ major: 0, minor: 7, patch: 0, youtubeAvailable: true })[5], 8);
});

test('RESOLVED: a video carries its id at the end, an unplayable one nothing at all, and the rest is as it was', () => {
  const video = encodeDown.resolved({ req: 9, status: RESOLVED.VIDEO, track: RICK_TRACK, durationS: 213, title: 'Never Gonna Give You Up', artist: 'Rick Astley', video: RICK });
  assert.deepEqual(decodeDown(video), {
    type: 'RESOLVED', req: 9, status: 7, track: RICK_TRACK, durationS: 213, title: 'Never Gonna Give You Up', artist: 'Rick Astley', video: RICK,
  });
  // An addon that knows nothing of videos reads the same fields it always read.
  const asTrack = encodeDown.resolved({ req: 9, status: RESOLVED.TRACK, track: RICK_TRACK, durationS: 213, title: 'Never Gonna Give You Up', artist: 'Rick Astley' });
  assert.deepEqual(video.subarray(3, asTrack.length), asTrack.subarray(3));
  assert.deepEqual(video.subarray(asTrack.length), Buffer.concat([Buffer.from([11]), Buffer.from(RICK, 'ascii')]));
  assert.throws(() => encodeDown.resolved({ req: 9, status: RESOLVED.VIDEO, track: RICK_TRACK, durationS: 213, video: 'nonsense' }), RangeError);

  const unplayable = encodeDown.resolved({ req: 9, status: RESOLVED.VIDEO_UNPLAYABLE, track: 5, durationS: 6, title: 'ignored', artist: 'ignored', video: RICK });
  assert.deepEqual([...unplayable], [0x83, 9, 8]);
  assert.deepEqual(decodeDown(unplayable), { type: 'RESOLVED', req: 9, status: 8, track: 0, durationS: 0, title: '', artist: '' });

  // Every other status: byte for byte what 0.7.0 sent, a video given or not.
  for (const status of [0, 1, 2, 3, 4, 5, 6]) {
    const fields = { req: 3, status, track: 293, durationS: 213, title: 'Flickermood', artist: 'Forss' };
    assert.deepEqual(encodeDown.resolved({ ...fields, video: RICK }), encodeDown.resolved(fields));
    assert.equal(encodeDown.resolved(fields).length, 12 + 1 + 'Flickermood'.length + 1 + 'Forss'.length);
    assert.equal('video' in decodeDown(encodeDown.resolved(fields)), false);
  }
  assert.equal(decodeDown(video.subarray(0, video.length - 2)), null, 'a video answer cut short');
});

// ---------------------------------------------------------------------------
// Stand-ins
// ---------------------------------------------------------------------------

/** A link as the controller sees it: what was sent, decoded; a realm clock that is local + REALM. */
function fakeLink() {
  return {
    state: 'live',
    alive: true,
    slotsLeft: 0,
    data: {},
    clock: { known: true, realmNow: (local) => REALM + local, addPing() {} },
    sent: [],
    keys: [],
    send(bytes, options) {
      const message = decodeDown(Buffer.from(bytes));
      const key = options && options.key;
      const waiting = key ? this.keys.indexOf(key) : -1;
      if (waiting >= 0) {
        this.sent[waiting] = message; // as the bridge does: the waiting one is replaced
      } else {
        this.sent.push(message);
        this.keys.push(key || null);
      }
    },
    /** Everything sent so far has reached the addon: nothing waiting can be replaced. */
    deliver() {
      this.keys = this.keys.map(() => null);
    },
    sendLarge(bytes) {
      this.send(bytes);
      return Promise.resolve('lane');
    },
    of(type) {
      return this.sent.filter((message) => message && message.type === type);
    },
  };
}

/** YouTube's embed service: `answers[video]` is [status, body], or an Error to throw. Requests are kept. */
function fakeOembed(answers) {
  const asked = [];
  const fetch = async (url) => {
    asked.push(url);
    const video = url.slice(-11);
    const answer = answers[video] || [404, 'Not Found'];
    if (answer instanceof Error) {
      throw answer;
    }
    return { status: answer[0], ok: answer[0] === 200, json: async () => answer[1] };
  };
  return { fetch, asked };
}

/** The app's YouTube player, as the Controller sees it: `lengths[video]` is what lengthOf resolves to. */
function fakePlayer(lengths) {
  const asked = [];
  return {
    asked,
    lengthOf(video) {
      asked.push(video);
      const answer = lengths[video];
      if (answer instanceof Error) {
        return Promise.reject(answer);
      }
      return Promise.resolve(answer || { ok: false, reason: 'failed' });
    },
  };
}

/** A Controller with a programme that writes down what it is told, and one live link. */
function rig(options = {}) {
  const programmeCalls = [];
  const programme = options.programme || {
    setState: (state) => programmeCalls.push(['setState', state]),
    tick: () => programmeCalls.push(['tick']),
  };
  const site = fakeOembed(options.oembed || {});
  const player = options.video === false ? null : options.video || fakePlayer(options.lengths || {});
  const resolved = [];
  const opened = [];
  let local = 1000;
  const controller = new Controller({
    programme,
    video: player,
    resolver: {
      async resolve(url, kind) {
        resolved.push([url, kind]);
        return { ok: true, kind, track: { id: 293, durationMs: 213000, title: 'Flickermood', artist: 'Forss', permalink: 'https://soundcloud.com/forss/flickermood' } };
      },
    },
    auth: { signedIn: false, configured: false },
    api: {},
    fetch: site.fetch,
    openExternal: (url) => opened.push(url),
    version: '0.8.0',
    localNow: () => local,
  });
  const link = fakeLink();
  const handlers = {};
  controller.attach({ on: (event, handler) => (handlers[event] = handler), active: link, links: new Map([['one', link]]) });
  return {
    controller,
    link,
    site,
    player,
    programmeCalls,
    resolved,
    opened,
    advance: (ms) => (local += ms),
    async say(bytes) {
      handlers.message(link, bytes, 0);
      await settle();
    },
  };
}

// ---------------------------------------------------------------------------
// HELLO and VIDEO
// ---------------------------------------------------------------------------

test('the app says it plays YouTube only when it has a player for it', () => {
  assert.equal(decodeDown(rig().controller.hello()).youtubeAvailable, true);
  assert.equal(rig().controller.hello()[5] & 8, 8);
  assert.equal(rig({ video: false }).controller.hello()[5] & 8, 0);
});

test('VIDEO is believed only when the number is that video\'s, and the newest 256 are kept', async () => {
  const r = rig();
  await r.say(encodeUp.video({ track: RICK_TRACK, video: RICK }));
  assert.equal(r.controller.videoOf(RICK_TRACK), RICK);
  // Nobody can make a number mean another video.
  await r.say(encodeUp.video({ track: RICK_TRACK, video: DEMO }));
  await r.say(encodeUp.video({ track: DEMO_TRACK + 1, video: DEMO }));
  await r.say(encodeUp.video({ track: 293, video: DEMO }));
  assert.equal(r.controller.videoOf(RICK_TRACK), RICK);
  assert.equal(r.controller.videoOf(DEMO_TRACK), null);
  assert.equal(r.controller.videoOf(DEMO_TRACK + 1), null);
  assert.equal(r.controller.videoOf(293), null);
  assert.equal(r.controller.videos.size, 1);
  // 300 more: the oldest go; the one said again counts as new from then.
  const others = [];
  for (let index = 0; index < 300; index++) {
    const video = `video${String(index).padStart(3, '0')}${ALPHABET[index % 64]}${ALPHABET[(index * 7) % 64]}${ALPHABET[(index * 13) % 64]}`;
    others.push(video);
    await r.say(encodeUp.video({ track: trackOf(video), video }));
    if (index === 100) {
      await r.say(encodeUp.video({ track: RICK_TRACK, video: RICK })); // said again: harmless, and it is new again
    }
  }
  assert.equal(r.controller.videos.size, 256);
  assert.equal(r.controller.videoOf(trackOf(others[299])), others[299]);
  assert.equal(r.controller.videoOf(trackOf(others[45])), others[45], 'the 256th newest');
  assert.equal(r.controller.videoOf(trackOf(others[44])), null, 'older than that: forgotten');
  assert.equal(r.controller.videoOf(trackOf(others[0])), null);
  assert.equal(r.controller.videoOf(RICK_TRACK), RICK, 'older than all of them, but said again since');
});

test('a VIDEO said again changes nothing but its place among the newest', async () => {
  const r = rig();
  await r.say(encodeUp.video({ track: RICK_TRACK, video: RICK }));
  await r.say(encodeUp.video({ track: DEMO_TRACK, video: DEMO }));
  await r.say(encodeUp.video({ track: RICK_TRACK, video: RICK }));
  await r.say(encodeUp.video({ track: RICK_TRACK, video: RICK }));
  assert.deepEqual([...r.controller.videos], [[DEMO_TRACK, DEMO], [RICK_TRACK, RICK]]);
  assert.deepEqual(r.link.sent, [], 'and nothing is answered');
});

// ---------------------------------------------------------------------------
// The whole of it: the Controller, the Programme, the host and a window
// ---------------------------------------------------------------------------

/** Everything real but the window, the link and the clock. */
function whole() {
  let local = 1000;
  const window = { calls: [] };
  for (const name of ['open', 'close', 'send']) {
    window[name] = (...args) => window.calls.push([name, ...args]);
  }
  const timers = [];
  let controller;
  let programme;
  const host = new YouTubeHost({
    window,
    onEvent: (event) => programme.videoEvent(event),
    timers: { setTimeout: (fn, ms) => timers.push({ fn, ms }) && timers[timers.length - 1], clearTimeout: (timer) => (timer.cleared = true) },
  });
  const decks = [0, 1].map(() => {
    const deck = { calls: [] };
    for (const name of ['load', 'play', 'pause', 'seekTo', 'setVolume']) {
      deck[name] = (...args) => deck.calls.push([name, ...args]);
    }
    return deck;
  });
  programme = new Programme({
    decks,
    video: host.player,
    videoOf: (track) => controller.videoOf(track),
    realmNow: () => controller.realmNow(),
    localNow: () => local,
    onStatus: (status) => controller.onPlayerStatus(status),
  });
  controller = new Controller({ programme, video: host, auth: { signedIn: false, configured: false }, api: {}, version: '0.8.0', localNow: () => local });
  const link = fakeLink();
  const handlers = {};
  controller.attach({ on: (event, handler) => (handlers[event] = handler), active: link, links: new Map([['one', link]]) });
  return {
    controller,
    programme,
    host,
    window,
    decks,
    link,
    timers,
    realm: () => REALM + local,
    advance(ms, step = 50) {
      for (let passed = 0; passed < ms; passed += step) {
        local += Math.min(step, ms - passed);
        programme.tick();
      }
    },
    async say(bytes) {
      handlers.message(link, bytes, local);
      await settle();
    },
    /** What the window was asked since the last look. */
    asked() {
      return window.calls.splice(0);
    },
    page(event) {
      host.receive({ kind: 'player', event });
    },
    status() {
      const all = link.of('STATUS');
      const last = all[all.length - 1];
      return last && { player: last.player, track: last.track, reason: last.reason };
    },
  };
}

test('a STATE that names a video before its VIDEO arrives starts the video, in step, as soon as the VIDEO comes', async () => {
  const w = whole();
  const current = { track: RICK_TRACK, startAtMs: w.realm() - 40000, durationS: 213, offsetS: 0 };
  await w.say(encodeUp.state({ current, next: null, muted: false, volume: 80 }));
  w.advance(3000);
  assert.deepEqual(w.asked(), [], 'the app knows no video for that number: no window, nothing loaded');
  assert.deepEqual(w.decks.map((deck) => deck.calls), [[], []]);
  assert.deepEqual(w.status(), { player: PLAYER.IDLE, track: 0, reason: REASON.NONE });

  await w.say(encodeUp.video({ track: RICK_TRACK, video: RICK })); // no tick in between: the VIDEO itself does it
  assert.deepEqual(w.asked(), [['open', false]], 'the newest STATE was looked at again');
  w.host.receive({ kind: 'ready' });
  assert.deepEqual(w.asked(), [['send', { op: 'cue', video: RICK, startS: 43 }]]);
  assert.deepEqual(w.status(), { player: PLAYER.LOADING, track: RICK_TRACK, reason: REASON.NONE });
  w.advance(500);
  w.page({ type: 'cued', video: RICK });
  assert.deepEqual(w.asked(), [
    ['send', { op: 'volume', value: 80, muted: false }],
    ['send', { op: 'play', atS: 43.5 }],
  ]);
  w.page({ type: 'state', video: RICK, state: 'playing', positionS: 43.5 });
  assert.deepEqual(w.status(), { player: PLAYER.PLAYING, track: RICK_TRACK, reason: REASON.NONE });

  // The same VIDEO again, as the addon may: nothing is disturbed.
  await w.say(encodeUp.video({ track: RICK_TRACK, video: RICK }));
  await w.say(encodeUp.video({ track: RICK_TRACK, video: RICK }));
  assert.deepEqual(w.asked(), []);
  assert.deepEqual(w.status(), { player: PLAYER.PLAYING, track: RICK_TRACK, reason: REASON.NONE });
});

test('a VIDEO whose number is not the video\'s starts nothing', async () => {
  const w = whole();
  const current = { track: RICK_TRACK, startAtMs: w.realm() - 40000, durationS: 213, offsetS: 0 };
  await w.say(encodeUp.state({ current, next: null, muted: false, volume: 80 }));
  await w.say(encodeUp.video({ track: RICK_TRACK, video: DEMO }));
  w.advance(1000);
  assert.deepEqual(w.asked(), []);
  assert.deepEqual(w.status(), { player: PLAYER.IDLE, track: 0, reason: REASON.NONE });
});

test('STATUS for a video: its number, and why it failed', async () => {
  const cases = [
    [100, REASON.NOT_FOUND, 'gone'],
    [101, REASON.NOT_ALLOWED, 'its owner does not let it play here'],
    [150, REASON.NOT_ALLOWED, 'the same, in disguise'],
    [5, REASON.NO_START, 'the player could not play it'],
  ];
  for (const [code, reason, why] of cases) {
    const w = whole();
    await w.say(encodeUp.video({ track: RICK_TRACK, video: RICK }));
    await w.say(encodeUp.state({ current: { track: RICK_TRACK, startAtMs: w.realm() - 1000, durationS: 213, offsetS: 0 }, next: null, muted: false, volume: 80 }));
    w.host.receive({ kind: 'ready' });
    w.page({ type: 'error', video: RICK, code });
    assert.deepEqual(w.status(), { player: PLAYER.FAILED, track: RICK_TRACK, reason }, why);
  }
});

test('the window: closed by the listener is STATUS failed, reason 5; the app closes it only when nothing is loaded', async () => {
  const w = whole();
  await w.say(encodeUp.video({ track: RICK_TRACK, video: RICK }));
  await w.say(encodeUp.video({ track: DEMO_TRACK, video: DEMO }));
  const first = { track: RICK_TRACK, startAtMs: w.realm() - 1000, durationS: 213, offsetS: 0 };
  await w.say(encodeUp.state({ current: first, next: null, muted: false, volume: 80 }));
  w.host.receive({ kind: 'ready' });
  w.page({ type: 'cued', video: RICK });
  w.page({ type: 'state', video: RICK, state: 'playing', positionS: 1 });
  w.asked();
  // Minimised, even: closing is what counts. (A minimised window plays on: the test below.)
  w.host.windowEvent('minimized');
  // Closed by the listener.
  w.host.windowEvent('closed');
  assert.deepEqual(w.status(), { player: PLAYER.FAILED, track: RICK_TRACK, reason: REASON.NO_START });
  w.advance(5000);
  assert.deepEqual(w.asked(), [], 'the app does not open it again for that slot');
  // The next YouTube slot opens it again.
  const second = { track: DEMO_TRACK, startAtMs: w.realm(), durationS: 600, offsetS: 0 };
  await w.say(encodeUp.state({ current: second, next: null, muted: false, volume: 80 }));
  assert.deepEqual(w.asked(), [['open', false]], 'shown: closed is not minimised');
  w.host.receive({ kind: 'ready' });
  assert.deepEqual(w.asked(), [['send', { op: 'cue', video: DEMO, startS: 0 }]]);
  // Silence: the player is cleared, and a moment later the app closes the window. Never before.
  await w.say(encodeUp.state({ current: null, next: null, muted: false, volume: 80 }));
  assert.deepEqual(w.asked(), [['send', { op: 'clear' }]]);
  const linger = w.timers.filter((timer) => !timer.cleared && timer.ms === LINGER_MS);
  assert.equal(linger.length, 1);
  linger[0].fn();
  assert.deepEqual(w.asked(), [['close']]);
  assert.deepEqual(w.status(), { player: PLAYER.IDLE, track: 0, reason: REASON.NONE });
});

test('a minimised window plays on: nothing is paused, STATUS says nothing of it, nothing restores it, and the next window is made minimised', async () => {
  const w = whole();
  await w.say(encodeUp.video({ track: RICK_TRACK, video: RICK }));
  await w.say(encodeUp.video({ track: DEMO_TRACK, video: DEMO }));
  const first = { track: RICK_TRACK, startAtMs: w.realm() - 1000, durationS: 20, offsetS: 0 };
  const second = { track: DEMO_TRACK, startAtMs: w.realm() + 22000, durationS: 600, offsetS: 0 };
  await w.say(encodeUp.state({ current: first, next: second, muted: false, volume: 80 }));
  w.host.receive({ kind: 'ready' });
  w.page({ type: 'cued', video: RICK });
  w.page({ type: 'state', video: RICK, state: 'playing', positionS: 1 });
  w.asked();
  const statuses = w.link.of('STATUS').length;

  w.host.windowEvent('minimized');
  assert.deepEqual(w.asked(), [], 'no pause, and nothing done to the window');
  assert.deepEqual(w.status(), { player: PLAYER.PLAYING, track: RICK_TRACK, reason: REASON.NONE });
  // In step, with the drift check as always.
  w.advance(2000);
  w.page({ type: 'time', video: RICK, state: 'playing', positionS: 3 });
  assert.deepEqual(w.asked(), [], 'in step: left alone');
  w.advance(2000);
  w.page({ type: 'time', video: RICK, state: 'playing', positionS: 1.5 });
  assert.deepEqual(w.asked(), [['send', { op: 'seek', atS: 5 }]], '3.5 s behind: it jumps, minimised or not');
  // A link is looked up meanwhile: in the minimised window, which stays as it is.
  w.controller.fetch = async () => ({ status: 200, json: async () => ({ title: 'Demo', author_name: 'Channel' }) });
  await w.say(encodeUp.resolve({ req: 6, url: 'https://youtu.be/M7lc1UVf-VE' }));
  assert.deepEqual(w.asked(), [['send', { op: 'lookup', id: 1, video: DEMO }]]);
  w.host.receive({ kind: 'lookup', id: 1, durationS: 1344 });
  await settle();
  assert.equal(w.link.of('RESOLVED')[0].durationS, 1344);
  // The first video is over; the next one's turn comes while the window is still minimised.
  w.advance(15000);
  assert.deepEqual(w.asked(), [['send', { op: 'cue', video: DEMO, startS: 0 }]], 'cued in the minimised window');
  w.page({ type: 'cued', video: DEMO });
  w.advance(3000);
  assert.deepEqual(w.asked(), [['send', { op: 'volume', value: 80, muted: false }], ['send', { op: 'play', atS: 0 }]], 'and started in its time');
  w.page({ type: 'state', video: DEMO, state: 'playing', positionS: 0 });
  assert.deepEqual(w.status(), { player: PLAYER.PLAYING, track: DEMO_TRACK, reason: REASON.NONE });
  assert.equal(w.link.of('STATUS').slice(statuses).some((status) => status.player === PLAYER.BUFFERING || status.player === PLAYER.FAILED), false, 'no STATUS came of the minimising');

  // Silence: the app closes the window. The next video's window is made minimised, as the listener had this one.
  await w.say(encodeUp.state({ current: null, next: null, muted: false, volume: 80 }));
  w.timers.filter((timer) => !timer.cleared && timer.ms === LINGER_MS).forEach((timer) => timer.fn());
  assert.deepEqual(w.asked(), [['send', { op: 'clear' }], ['close']]);
  const third = { track: RICK_TRACK, startAtMs: w.realm() - 5000, durationS: 213, offsetS: 0 };
  await w.say(encodeUp.state({ current: third, next: null, muted: false, volume: 80 }));
  assert.deepEqual(w.asked(), [['open', true]], 'made minimised again, not shown');
  w.host.receive({ kind: 'ready' });
  w.page({ type: 'cued', video: RICK });
  assert.deepEqual(w.asked(), [
    ['send', { op: 'cue', video: RICK, startS: 5 }],
    ['send', { op: 'volume', value: 80, muted: false }],
    ['send', { op: 'play', atS: 5 }],
  ], 'and the video plays in it');
  w.page({ type: 'state', video: RICK, state: 'playing', positionS: 5 });
  assert.deepEqual(w.status(), { player: PLAYER.PLAYING, track: RICK_TRACK, reason: REASON.NONE });
});

// ---------------------------------------------------------------------------
// RESOLVE
// ---------------------------------------------------------------------------

const ABOUT_RICK = [200, { title: 'Never Gonna Give You Up', author_name: 'Rick Astley', html: '<iframe></iframe>' }];

test('a pasted YouTube link comes back as a video: number, length, title, channel and id', async () => {
  const r = rig({ oembed: { [RICK]: ABOUT_RICK }, lengths: { [RICK]: { ok: true, durationS: 212.4 } } });
  await r.say(encodeUp.resolve({ req: 9, url: 'https://www.youtube.com/watch?v=dQw4w9WgXcQ&list=PLx&t=42s' }));
  assert.deepEqual(r.link.sent, [
    { type: 'RESOLVED', req: 9, status: 7, track: RICK_TRACK, durationS: 213, title: 'Never Gonna Give You Up', artist: 'Rick Astley', video: RICK },
  ]);
  assert.deepEqual(r.site.asked, ['https://www.youtube.com/oembed?format=json&url=https://www.youtube.com/watch?v=dQw4w9WgXcQ'], 'only an address built from the id is fetched');
  assert.deepEqual(r.player.asked, [RICK]);
  assert.deepEqual(r.resolved, [], 'SoundCloud\'s player is not asked');
  assert.equal(r.controller.videoOf(RICK_TRACK), null, 'looking a link up is not the addon naming a video');
  // Every way of writing the link.
  for (const url of ['youtu.be/dQw4w9WgXcQ', 'https://music.youtube.com/watch?v=dQw4w9WgXcQ', 'https://www.youtube.com/shorts/dQw4w9WgXcQ', 'http://m.youtube.com/watch?v=dQw4w9WgXcQ']) {
    await r.say(encodeUp.resolve({ req: 10, url }));
    assert.equal(r.link.sent[r.link.sent.length - 1].video, RICK, url);
  }
});

test('titles and names are cleaned and cut as SoundCloud\'s are', async () => {
  const title = `Tab\there, line\nend, ${'long '.repeat(30)}`;
  const r = rig({ oembed: { [RICK]: [200, { title, author_name: `\u0000${'é'.repeat(50)}` }] }, lengths: { [RICK]: { ok: true, durationS: 30 } } });
  await r.say(encodeUp.resolve({ req: 1, url: 'https://youtu.be/dQw4w9WgXcQ' }));
  const answer = r.link.sent[0];
  assert.equal(answer.status, 7);
  assert.ok(answer.title.startsWith('Tab here, line end, long long'));
  assert.ok(Buffer.byteLength(answer.title, 'utf8') <= 80);
  assert.equal(answer.artist, 'é'.repeat(20), '40 bytes, on a character boundary');
  assert.equal(answer.video, RICK);
});

test('what cannot be played or found is said with the statuses of the contract', async () => {
  const length = { ok: true, durationS: 213 };
  const cases = [
    ['embedding switched off', [401, 'Unauthorized'], length, RESOLVED.VIDEO_UNPLAYABLE],
    ['private', [403, 'Forbidden'], length, RESOLVED.VIDEO_UNPLAYABLE],
    ['no such video', [404, 'Not Found'], length, RESOLVED.NOT_FOUND],
    ['a bad request', [400, 'Bad Request'], length, RESOLVED.NOT_FOUND],
    ['YouTube is unwell', [500, {}], length, RESOLVED.FAILED],
    ['too many requests', [429, {}], length, RESOLVED.FAILED],
    ['no connection', new Error('offline'), length, RESOLVED.FAILED],
    ['an answer with no channel', [200, { title: 'x' }], length, RESOLVED.FAILED],
    ['the player gave up after ten seconds', ABOUT_RICK, { ok: false, reason: 'timeout' }, RESOLVED.FAILED],
    ['the window was closed meanwhile', ABOUT_RICK, { ok: false, reason: 'closed' }, RESOLVED.FAILED],
    ['the player failed otherwise', ABOUT_RICK, { ok: false, reason: 'failed' }, RESOLVED.FAILED],
    ['the player refuses it', ABOUT_RICK, { ok: false, reason: 'unplayable' }, RESOLVED.VIDEO_UNPLAYABLE],
    ['the player broke', ABOUT_RICK, new Error('boom'), RESOLVED.FAILED],
    ['a length of nothing', ABOUT_RICK, { ok: true, durationS: 0 }, RESOLVED.FAILED],
    ['a length that makes no sense', ABOUT_RICK, { ok: true, durationS: NaN }, RESOLVED.FAILED],
    ['a length no slot can say', ABOUT_RICK, { ok: true, durationS: 2 ** 24 }, RESOLVED.FAILED],
  ];
  for (const [why, about, measured, status] of cases) {
    const r = rig({ oembed: { [RICK]: about }, lengths: { [RICK]: measured } });
    await r.say(encodeUp.resolve({ req: 4, url: 'https://youtu.be/dQw4w9WgXcQ' }));
    assert.equal(r.link.sent.length, 1, why);
    assert.equal(r.link.sent[0].status, status, why);
    assert.equal(r.link.sent[0].req, 4);
    assert.equal(r.link.sent[0].track, 0, `${why}: nothing is described`);
  }
});

test('an unplayable video is answered in three bytes', async () => {
  const r = rig({ oembed: { [RICK]: [401, 'Unauthorized'] }, lengths: { [RICK]: { ok: true, durationS: 213 } } });
  const raw = [];
  r.link.send = (bytes) => raw.push(Buffer.from(bytes));
  await r.say(encodeUp.resolve({ req: 9, url: 'https://youtu.be/dQw4w9WgXcQ' }));
  assert.deepEqual(raw.map((bytes) => bytes.toString('hex')), ['830908']);
});

test('a YouTube link that is neither a video nor a playlist is "cannot be played"; nothing is fetched or loaded for it', async () => {
  const r = rig({ oembed: { [RICK]: ABOUT_RICK }, lengths: { [RICK]: { ok: true, durationS: 213 } } });
  const links = [
    'https://www.youtube.com/playlist?list=x',
    'https://www.youtube.com/@RickAstleyYT',
    'https://www.youtube.com/results?search_query=dQw4w9WgXcQ',
    'https://www.youtube.com/embed/videoseries?list=PLx',
    'youtube.com',
  ];
  for (const url of links) {
    await r.say(encodeUp.resolve({ req: 2, url }));
  }
  assert.deepEqual(r.link.sent.map((message) => message.status), links.map(() => RESOLVED.NOT_PLAYABLE));
  assert.deepEqual(r.site.asked, []);
  assert.deepEqual(r.player.asked, []);
  assert.deepEqual(r.resolved, []);
});

test('SoundCloud links and links to nowhere are answered as before', async () => {
  const r = rig({ oembed: { [RICK]: ABOUT_RICK }, lengths: { [RICK]: { ok: true, durationS: 213 } } });
  await r.say(encodeUp.resolve({ req: 5, url: 'https://soundcloud.com/forss/flickermood?si=x' }));
  await r.say(encodeUp.resolve({ req: 6, url: 'https://evil.example/watch?v=dQw4w9WgXcQ' }));
  await r.say(encodeUp.resolve({ req: 7, url: 'https://www.youtube.com.evil.example/watch?v=dQw4w9WgXcQ' }));
  assert.deepEqual(r.link.sent, [
    { type: 'RESOLVED', req: 5, status: 0, track: 293, durationS: 213, title: 'Flickermood', artist: 'Forss' },
    { type: 'RESOLVED', req: 6, status: 3, track: 0, durationS: 0, title: '', artist: '' },
    { type: 'RESOLVED', req: 7, status: 3, track: 0, durationS: 0, title: '', artist: '' },
  ]);
  assert.deepEqual(r.resolved, [['https://soundcloud.com/forss/flickermood', 'track']]);
  assert.deepEqual(r.player.asked, []);
  assert.deepEqual(r.site.asked, []);
});

test('an app without the YouTube player takes a YouTube link for no link at all, as 0.7.0 did', async () => {
  const r = rig({ video: false, oembed: { [RICK]: ABOUT_RICK } });
  await r.say(encodeUp.resolve({ req: 8, url: 'https://www.youtube.com/watch?v=dQw4w9WgXcQ' }));
  assert.deepEqual(r.link.sent, [{ type: 'RESOLVED', req: 8, status: 3, track: 0, durationS: 0, title: '', artist: '' }]);
  assert.deepEqual(r.site.asked, []);
});

test('the real player\'s answer is used: its length, and its ten seconds', async () => {
  const w = whole();
  const fetched = [];
  w.controller.fetch = async (url) => {
    fetched.push(url);
    return { status: 200, json: async () => ABOUT_RICK[1] };
  };
  await w.say(encodeUp.resolve({ req: 3, url: 'https://youtu.be/dQw4w9WgXcQ' }));
  assert.deepEqual(w.asked(), [['open', false]], 'the window is shown while the link is looked up');
  w.host.receive({ kind: 'ready' });
  assert.deepEqual(w.asked(), [['send', { op: 'lookup', id: 1, video: RICK }]]);
  w.host.receive({ kind: 'lookup', id: 1, durationS: 214 });
  await settle();
  assert.deepEqual(w.link.of('RESOLVED'), [
    { type: 'RESOLVED', req: 3, status: 7, track: RICK_TRACK, durationS: 214, title: 'Never Gonna Give You Up', artist: 'Rick Astley', video: RICK },
  ]);
  // The next one is never answered by the page: the host's ten seconds run out.
  await w.say(encodeUp.resolve({ req: 4, url: 'https://youtu.be/dQw4w9WgXcQ' }));
  const limit = w.timers.filter((timer) => !timer.cleared && timer.ms === 10000);
  assert.equal(limit.length, 1);
  limit[0].fn();
  await settle();
  assert.equal(w.link.of('RESOLVED')[1].status, RESOLVED.FAILED);
  assert.equal(w.link.of('RESOLVED')[1].req, 4);
});

// ---------------------------------------------------------------------------
// OPEN
// ---------------------------------------------------------------------------

test('OPEN for a video shows its page on YouTube, built from the id the addon named', async () => {
  const r = rig();
  await r.say(encodeUp.open({ track: RICK_TRACK })); // not named yet
  assert.deepEqual(r.opened, []);
  await r.say(encodeUp.video({ track: RICK_TRACK, video: RICK }));
  await r.say(encodeUp.open({ track: RICK_TRACK }));
  assert.deepEqual(r.opened, ['https://www.youtube.com/watch?v=dQw4w9WgXcQ']);
  // A number in the videos' range is never looked up among SoundCloud's pages, and the other way round.
  r.controller.permalinks.set(DEMO_TRACK, 'https://soundcloud.com/forss/flickermood');
  await r.say(encodeUp.open({ track: DEMO_TRACK }));
  r.controller.notePermalink(293, 'https://soundcloud.com/forss/flickermood');
  await r.say(encodeUp.open({ track: 293 }));
  assert.deepEqual(r.opened, ['https://www.youtube.com/watch?v=dQw4w9WgXcQ', 'https://soundcloud.com/forss/flickermood']);
});
