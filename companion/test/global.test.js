'use strict';

// The global room (docs/GLOBAL.md): the messages, publishing the player's own
// station, following another, the list, listening and reports, against a
// stand-in for the website.

const test = require('node:test');
const assert = require('node:assert/strict');
const { encodeUp, decodeUp, encodeDown, decodeDown, parseItemsBody, GLOBAL } = require('../src/main/messages');
const { GlobalRoom, readStationText, POLL_MS, STATE_REPEAT_MS, RETRY_MS } = require('../src/main/global');
const { Controller } = require('../src/main/controller');
const { manualClock } = require('./support');

const STATE = '2;S;1796000000;3;1000000123456;1796000100;187;0;0;0;0;0.6.0;0;Late Night;0;0;0;4';
const TRACK = '2;T;1796000000;1000000123456;Song;Artist';

// ---------------------------------------------------------------------------
// Stand-ins
// ---------------------------------------------------------------------------

/** A link as the controller and the room see it: what was sent, decoded. */
function fakeLink() {
  return {
    state: 'live',
    alive: true,
    slotsLeft: 0,
    data: {},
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
    sendLarge(bytes, fallback) {
      fallback();
      return Promise.resolve('lane');
    },
    of(type) {
      return this.sent.filter((message) => message && message.type === type);
    },
  };
}

/** Timers moved by hand. */
function manualTimers() {
  const timers = new Map();
  let next = 1;
  return {
    setTimer(callback, ms) {
      const id = next++;
      timers.set(id, { callback, ms });
      return id;
    },
    clearTimer(id) {
      timers.delete(id);
    },
    /** Runs every timer that is waiting now (not ones they set). */
    async fire() {
      const waiting = [...timers.entries()];
      timers.clear();
      for (const [, timer] of waiting) {
        await timer.callback();
      }
      await settle();
    },
    get count() {
      return timers.size;
    },
    delays() {
      return [...timers.values()].map((timer) => timer.ms);
    },
  };
}

function settle() {
  return new Promise((resolve) => setImmediate(resolve));
}

/** The website: routes answer with `routes[method path](request)`; requests are kept. */
function fakeSite(routes) {
  const requests = [];
  const fetch = async (url, init = {}) => {
    const path = new URL(url).pathname;
    const request = { url, path, method: init.method || 'GET', headers: init.headers || {}, body: init.body ? JSON.parse(init.body) : undefined };
    requests.push(request);
    const route = routes[`${request.method} ${path}`] || routes[`${request.method} *`];
    if (!route) {
      return { status: 404, json: async () => ({ error: 'ended' }) };
    }
    const answer = await route(request);
    if (answer instanceof Error) {
      throw answer;
    }
    return { status: answer.status || 200, json: async () => answer.body || {} };
  };
  return { fetch, requests };
}

function room(site, options = {}) {
  const timers = manualTimers();
  const clock = manualClock(0);
  const tokens = [];
  const global = new GlobalRoom({
    baseUrl: 'https://site.example/',
    fetch: site.fetch,
    getToken: options.getToken || (async ({ force }) => {
      tokens.push(force ? 'fresh' : 'token');
      return force ? 'fresh' : 'token';
    }),
    now: clock,
    setTimer: timers.setTimer,
    clearTimer: timers.clearTimer,
    listenerId: 'listener-0123456789abcdef',
  });
  return { global, timers, clock, tokens };
}

// ---------------------------------------------------------------------------
// Messages
// ---------------------------------------------------------------------------

test('the global room messages survive the round trip', () => {
  assert.deepEqual(decodeUp(encodeUp.gsend({ text: STATE })), { type: 'GSEND', text: STATE });
  assert.deepEqual(decodeUp(encodeUp.gfollow({ station: 1796000000 })), { type: 'GFOLLOW', station: 1796000000 });
  assert.deepEqual(decodeUp(encodeUp.gfollow({ station: 0 })), { type: 'GFOLLOW', station: 0 });
  assert.deepEqual(decodeUp(encodeUp.glist({ req: 7 })), { type: 'GLIST', req: 7 });
  assert.deepEqual(decodeUp(encodeUp.greport({ station: 5, reason: 2 })), { type: 'GREPORT', station: 5, reason: 2 });
  assert.deepEqual(decodeDown(encodeDown.grecv({ sender: 'sc42', dj: 'djé', text: TRACK })), {
    type: 'GRECV',
    sender: 'sc42',
    dj: 'djé',
    text: TRACK,
  });
  assert.deepEqual(decodeDown(encodeDown.gstatus({ station: 1796000000, result: GLOBAL.TAKEN, listeners: 70000 })), {
    type: 'GSTATUS',
    station: 1796000000,
    result: GLOBAL.TAKEN,
    listeners: 65535,
  });
  const hello = decodeDown(encodeDown.hello({ major: 0, minor: 6, patch: 0, signedIn: true, signInAvailable: true, globalAvailable: true }));
  assert.equal(hello.globalAvailable, true);
  assert.equal(decodeDown(encodeDown.hello({ major: 0, minor: 6, patch: 0 })).globalAvailable, false);
});

test('a GSEND must hold 1 to 255 bytes and a report a known reason', () => {
  assert.equal(decodeUp(Buffer.from([0x14])), null);
  assert.equal(decodeUp(encodeUp.gsend({ text: 'x'.repeat(256) })), null);
  assert.ok(decodeUp(encodeUp.gsend({ text: 'x'.repeat(255) })));
  assert.equal(decodeUp(encodeUp.greport({ station: 5, reason: 0 })), null);
  assert.equal(decodeUp(encodeUp.greport({ station: 5, reason: 5 })), null);
  assert.equal(decodeUp(encodeUp.greport({ station: 0, reason: 1 })), null);
});

test('global stations travel as G lines of an ITEMS list', () => {
  const station = {
    kind: 'station',
    station: 1796000000,
    listeners: 4,
    track: 1000000123456,
    startAt: 1796000100,
    duration: 187,
    sender: 'sc42',
    dj: 'Somebody',
    name: 'Late\tNight',
    title: 'Song',
    artist: '',
  };
  const [bytes] = encodeDown.items({ req: 3, items: [station, { ...station, sender: 'nobody' }, { ...station, station: 0 }] });
  const message = decodeDown(bytes);
  assert.deepEqual(parseItemsBody(message.body), [{ ...station, name: 'Late Night' }]);
});

test('station texts are read only when they are protocol 2 with a station number', () => {
  assert.deepEqual(readStationText(TRACK).type, 'T');
  assert.equal(readStationText(TRACK).station, 1796000000);
  assert.equal(readStationText('1;S;1796000000'), null);
  assert.equal(readStationText('2;S;'), null);
  assert.equal(readStationText('2;S;abc'), null);
  assert.equal(readStationText('2;S;0'), null);
  assert.equal(readStationText('2;S;1\u0007'), null);
  assert.equal(readStationText(`2;S;1;${'x'.repeat(260)}`), null);
});

// ---------------------------------------------------------------------------
// Publishing
// ---------------------------------------------------------------------------

test('the player\'s own station is published with their SoundCloud sign-in, and the addon hears how it went', async () => {
  const site = fakeSite({ 'POST /api/global/publish': () => ({ body: { ok: true, station: 1796000000, listeners: 3 } }) });
  const { global } = room(site);
  const link = fakeLink();
  global.publish(link, STATE);
  global.publish(link, TRACK);
  await settle();
  await settle();
  assert.deepEqual(
    site.requests.map((request) => [request.path, request.headers.authorization, request.body.text]),
    [
      ['/api/global/publish', 'OAuth token', STATE],
      ['/api/global/publish', 'OAuth token', TRACK],
    ],
  );
  assert.deepEqual(link.of('GSTATUS'), [{ type: 'GSTATUS', station: 1796000000, result: GLOBAL.LISTED, listeners: 3 }]);
  assert.deepEqual(global.describe(link).publishing, { station: 1796000000, result: GLOBAL.LISTED, listeners: 3 });
});

test('a newer programme replaces one still waiting, and keeps its place before the track names', async () => {
  let release;
  const site = fakeSite({
    'POST /api/global/publish': (request) =>
      request.body.text === STATE ? new Promise((resolve) => (release = () => resolve({ body: { ok: true, listeners: 1 } }))) : { body: { ok: true, listeners: 1 } },
  });
  const { global } = room(site);
  const link = fakeLink();
  global.publish(link, STATE); // in flight
  await settle();
  const second = STATE.replace(';3;', ';4;');
  const third = STATE.replace(';3;', ';5;');
  global.publish(link, second);
  global.publish(link, TRACK);
  global.publish(link, third); // replaces the second, in its place
  release();
  await settle();
  await settle();
  await settle();
  assert.deepEqual(
    site.requests.map((request) => request.body.text),
    [STATE, third, TRACK],
  );
});

test('refusals from the site become GSTATUS results', async (t) => {
  const cases = [
    [401, 'signin', GLOBAL.SIGNIN],
    [403, 'banned', GLOBAL.BANNED],
    [409, 'taken', GLOBAL.TAKEN],
    [422, 'name', GLOBAL.NAME],
    [404, 'ended', GLOBAL.ENDED],
  ];
  for (const [status, error, result] of cases) {
    await t.test(`${status} ${error}`, async () => {
      const site = fakeSite({ 'POST /api/global/publish': () => ({ status, body: { error } }) });
      const { global } = room(site);
      const link = fakeLink();
      global.publish(link, STATE);
      await settle();
      await settle();
      assert.deepEqual(link.of('GSTATUS').map((message) => message.result), [result]);
    });
  }
});

test('a full room: the addon is told once and the site is not asked again; an older addon hears that its station ended', async (t) => {
  const cases = [
    ['0.8.1', GLOBAL.FULL],
    ['1.0.0', GLOBAL.FULL],
    ['0.8.0', GLOBAL.ENDED],
    ['0.6.0', GLOBAL.ENDED],
    [null, GLOBAL.ENDED],
  ];
  for (const [addonVersion, result] of cases) {
    await t.test(`addon ${addonVersion}`, async () => {
      // 404 is what the site answers; the word decides, whatever the status.
      for (const status of [404, 503]) {
        const site = fakeSite({ 'POST /api/global/publish': () => ({ status, body: { error: 'full' } }) });
        const { global, timers } = room(site);
        const link = fakeLink();
        link.addonVersion = addonVersion;
        global.publish(link, STATE);
        global.publish(link, TRACK); // waits behind the STATE, and goes nowhere
        await settle();
        await settle();
        assert.deepEqual(link.of('GSTATUS').map((message) => message.result), [result]);
        assert.equal(site.requests.length, 1);
        assert.equal(timers.count, 0, 'nothing is tried again');
      }
    });
  }
});

test('an expired token is refreshed once; signed out means GSTATUS 1 and nothing more is sent', async () => {
  const site = fakeSite({
    'POST /api/global/publish': (request) =>
      request.headers.authorization === 'OAuth fresh' ? { body: { ok: true, listeners: 0 } } : { status: 401, body: { error: 'signin' } },
  });
  const { global, tokens } = room(site);
  const link = fakeLink();
  global.publish(link, STATE);
  await settle();
  await settle();
  assert.deepEqual(tokens, ['token', 'fresh']);
  assert.equal(link.of('GSTATUS')[0].result, GLOBAL.LISTED);

  const signedOut = room(site, {
    getToken: async () => {
      throw Object.assign(new Error('not signed in'), { code: 'signedout' });
    },
  });
  const other = fakeLink();
  signedOut.global.publish(other, STATE);
  signedOut.global.publish(other, TRACK);
  await settle();
  assert.deepEqual(other.of('GSTATUS').map((message) => message.result), [GLOBAL.SIGNIN]);
  assert.equal(site.requests.length, 2);
});

test('a site that cannot be reached is tried again with the newest programme; a TRACK for a station that is not live says nothing', async () => {
  let up = false;
  const site = fakeSite({
    'POST /api/global/publish': (request) => {
      if (!up) {
        return new Error('offline');
      }
      return request.body.text.startsWith('2;T;') ? { status: 404, body: { error: 'ended' } } : { body: { ok: true, listeners: 2 } };
    },
  });
  const { global, timers } = room(site);
  const link = fakeLink();
  global.publish(link, STATE);
  await settle();
  assert.equal(link.of('GSTATUS')[0].result, GLOBAL.OFFLINE);
  assert.deepEqual(timers.delays(), [RETRY_MS]);
  const newer = STATE.replace(';3;', ';9;');
  global.publish(link, newer); // waits for the retry
  global.publish(link, TRACK);
  await settle();
  assert.equal(site.requests.length, 1);
  up = true;
  await timers.fire();
  await settle();
  assert.deepEqual(site.requests.slice(1).map((request) => request.body.text), [newer, TRACK]);
  assert.deepEqual(link.of('GSTATUS').map((message) => [message.result, message.listeners]), [
    [GLOBAL.LISTED, 2], // the OFFLINE one was replaced while it waited
  ]);
});

test('a game that closes ends its station on the list at once', async () => {
  const site = fakeSite({ 'POST /api/global/publish': () => ({ body: { ok: true, listeners: 0 } }) });
  const { global } = room(site);
  const link = fakeLink();
  global.publish(link, STATE);
  await settle();
  await settle();
  global.linkDown(link);
  await settle();
  await settle();
  assert.deepEqual(site.requests.map((request) => request.body.text), [STATE, '2;E;1796000000;4;off']);
});

// ---------------------------------------------------------------------------
// Following
// ---------------------------------------------------------------------------

function stationAnswer(messages, extra = {}) {
  return { body: { id: 1796000000, sender: 'sc42', dj: 'Somebody', listeners: 4, messages, ...extra } };
}

test('the followed station is asked for every 5 s; changes are handed on at once, the programme at least every 25 s', async () => {
  let messages = [STATE, TRACK];
  const site = fakeSite({ 'GET /api/global/stations/1796000000': () => stationAnswer(messages) });
  const { global, timers, clock } = room(site);
  const link = fakeLink();
  global.follow(link, 1796000000);
  await settle();
  link.deliver();
  assert.deepEqual(link.of('GRECV').map((message) => [message.sender, message.dj, message.text]), [
    ['sc42', 'Somebody', STATE],
    ['sc42', 'Somebody', TRACK],
  ]);
  assert.deepEqual(timers.delays(), [POLL_MS]);

  clock.advance(POLL_MS);
  await timers.fire(); // nothing new
  assert.equal(link.of('GRECV').length, 2);

  const upnext = '2;U;1796000000;1;1000000000777:200';
  messages = [STATE.replace(';3;', ';4;'), TRACK, upnext];
  clock.advance(POLL_MS);
  await timers.fire();
  link.deliver();
  assert.deepEqual(link.of('GRECV').slice(2).map((message) => message.text), [STATE.replace(';3;', ';4;'), upnext]);

  clock.advance(STATE_REPEAT_MS);
  await timers.fire(); // unchanged, but repeated
  assert.deepEqual(link.of('GRECV').slice(4).map((message) => message.text), [STATE.replace(';3;', ';4;')]);
});

test('messages about another station, of other types, or from a sender that is not a SoundCloud account are not handed on', async () => {
  const site = fakeSite({
    'GET /api/global/stations/1796000000': () =>
      stationAnswer([STATE, '2;S;1796000001;1;0;0;0;0;0;0;0;0.6.0', '2;R;1796000000;1;5;200;a;b', 'nonsense']),
  });
  const { global } = room(site);
  const link = fakeLink();
  global.follow(link, 1796000000);
  await settle();
  assert.deepEqual(link.of('GRECV').map((message) => message.text), [STATE]);

  const bad = fakeSite({ 'GET /api/global/stations/1796000000': () => stationAnswer([STATE], { sender: 'Adannim-Lifebane' }) });
  const other = room(bad);
  const link2 = fakeLink();
  other.global.follow(link2, 1796000000);
  await settle();
  assert.equal(link2.of('GRECV').length, 0);
});

test('a station the site no longer has ends: the addon hears an END and the asking stops', async () => {
  let live = true;
  const site = fakeSite({
    'GET /api/global/stations/1796000000': () => (live ? stationAnswer([STATE]) : { status: 404, body: { error: 'ended' } }),
  });
  const { global, timers } = room(site);
  const link = fakeLink();
  global.follow(link, 1796000000);
  await settle();
  live = false;
  await timers.fire();
  assert.deepEqual(link.of('GRECV').map((message) => message.text), [STATE, '2;E;1796000000;4;off']);
  assert.equal(timers.count, 0);
  assert.equal(global.describe(link).following, null);
});

test('following another station or none stops the asking; a site that cannot be reached is asked again', async () => {
  const site = fakeSite({
    'GET /api/global/stations/1796000000': () => new Error('offline'),
    'GET /api/global/stations/1796000005': () => stationAnswer([]),
  });
  const { global, timers } = room(site);
  const link = fakeLink();
  global.follow(link, 1796000000);
  await settle();
  assert.equal(timers.count, 1);
  global.follow(link, 1796000005);
  await settle();
  assert.equal(timers.count, 1);
  assert.deepEqual(global.describe(link).following, { station: 1796000005, dj: 'Somebody' });
  global.follow(link, 0);
  assert.equal(timers.count, 0);
  assert.equal(global.describe(link).following, null);
});

test('asked what is on (GSEND Q), the app hands on again what it has of the followed station', async () => {
  const site = fakeSite({ 'GET /api/global/stations/1796000000': () => stationAnswer([STATE, TRACK]) });
  const { global } = room(site);
  const link = fakeLink();
  global.follow(link, 1796000000);
  await settle();
  global.repeat(link);
  assert.deepEqual(link.of('GRECV').map((message) => message.text), [STATE, TRACK, STATE, TRACK]);
});

// ---------------------------------------------------------------------------
// The list, listening, reports
// ---------------------------------------------------------------------------

test('the list keeps only what it can describe', async () => {
  const site = fakeSite({
    'GET /api/global/stations': () => ({
      body: {
        stations: [
          { id: 1796000000, sender: 'sc42', dj: 'Somebody', name: 'Late Night', listeners: 12000, track: 1000000123456, title: 'Song', artist: 'Artist', startAt: 1796000100, duration: 187 },
          { id: 1796000001, sender: 'not-a-sender', dj: 'x', name: 'y' },
          { id: -1, sender: 'sc1' },
          null,
        ],
      },
    }),
  });
  const { global } = room(site);
  const items = await global.list();
  assert.equal(items.length, 1);
  assert.equal(items[0].listeners, 9999);
  assert.equal(items[0].name, 'Late Night');
  const down = room(fakeSite({ 'GET /api/global/stations': () => new Error('offline') }));
  assert.equal(await down.global.list(), null);
});

test('listening and reports carry the app\'s random number, never a name', async () => {
  const site = fakeSite({ 'POST /api/global/listen': () => ({ body: { ok: true } }), 'POST /api/global/report': () => ({ body: { ok: true } }) });
  const { global } = room(site);
  await global.listen('2;L;1796000000;1;0.6.0');
  await global.listen('2;L;1796000000;0;0.6.0');
  await global.report(1796000000, 3);
  assert.deepEqual(
    site.requests.map((request) => [request.path, request.body]),
    [
      ['/api/global/listen', { station: 1796000000, listener: 'listener-0123456789abcdef', on: true }],
      ['/api/global/listen', { station: 1796000000, listener: 'listener-0123456789abcdef', on: false }],
      ['/api/global/report', { station: 1796000000, listener: 'listener-0123456789abcdef', reason: 'spam' }],
    ],
  );
});

test('without a website there is no global room', async () => {
  const site = fakeSite({});
  const global = new GlobalRoom({ baseUrl: '', fetch: site.fetch, getToken: async () => 't' });
  assert.equal(global.available, false);
  const link = fakeLink();
  global.publish(link, STATE);
  global.follow(link, 1796000000);
  assert.equal(await global.list(), null);
  await settle();
  assert.equal(site.requests.length, 0);
});

// ---------------------------------------------------------------------------
// Through the controller
// ---------------------------------------------------------------------------

test('the controller passes the global messages on and says in its HELLO that it carries the room', async () => {
  const calls = [];
  const global = {
    available: true,
    publish: (link, text) => calls.push(['publish', text]),
    listen: (text) => calls.push(['listen', text]),
    repeat: () => calls.push(['repeat']),
    follow: (link, station) => calls.push(['follow', station]),
    report: async (station, reason) => calls.push(['report', station, reason]),
    list: async () => [
      { kind: 'station', station: 1796000000, listeners: 1, track: 0, startAt: 0, duration: 0, sender: 'sc42', dj: 'A', name: 'B', title: '', artist: '' },
    ],
    linkReset: () => calls.push(['reset']),
    linkDown: () => calls.push(['down']),
  };
  const controller = new Controller({ global, programme: { setState() {}, tick() {} }, version: '0.6.0', localNow: () => 0 });
  assert.equal(decodeDown(controller.hello()).globalAvailable, true);
  const link = fakeLink();
  const handlers = {};
  controller.attach({ on: (event, handler) => (handlers[event] = handler), active: link, links: new Map() });
  const say = async (bytes) => {
    handlers.message(link, bytes, 0);
    await settle();
  };
  await say(encodeUp.gsend({ text: STATE }));
  await say(encodeUp.gsend({ text: '2;L;1796000000;1;0.6.0' }));
  await say(encodeUp.gsend({ text: '2;Q;0.6.0' }));
  await say(encodeUp.gfollow({ station: 1796000000 }));
  await say(encodeUp.greport({ station: 1796000000, reason: 1 }));
  await say(encodeUp.glist({ req: 9 }));
  handlers.down(link);
  assert.deepEqual(calls, [
    ['publish', STATE],
    ['listen', '2;L;1796000000;1;0.6.0'],
    ['repeat'],
    ['follow', 1796000000],
    ['report', 1796000000, 1],
    ['down'],
  ]);
  const items = link.of('ITEMS');
  assert.equal(items.length, 1);
  assert.equal(parseItemsBody(items[0].body)[0].sender, 'sc42');
});
