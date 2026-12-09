'use strict';

// Pasted YouTube playlists (docs/YOUTUBE.md, section 3): the link, the two
// messages, what the host asks of the window, and what the Controller tells
// the addon as it finds the videos out, with stand-ins for the game's link,
// YouTube's embed service, the player and the clock.

const test = require('node:test');
const assert = require('node:assert/strict');
const { encodeUp, encodeDown, decodeDown, parseItemsBody, RESOLVED, ITEMS } = require('../src/main/messages');
const { Controller } = require('../src/main/controller');
const { YouTubeHost, LOOKUP_TIMEOUT_MS, LINGER_MS } = require('../src/main/youtube-host');
const { classify, isListId, listUrl, oembedListUrl, fetchList, trackOf } = require('../src/main/youtube-url');

const LIST = 'PLx0sYbCqOb8TBPRdmBHs5Iftvv9TPboYG';
const LIST_LINK = `https://www.youtube.com/playlist?list=${LIST}`;
const RICK = 'dQw4w9WgXcQ';
const QUIET_MS = 5000;

/** The id of the nth video of a made-up playlist. */
const vid = (n) => `video${String(n).padStart(3, '0')}abc`;

function settle() {
  return new Promise((resolve) => setImmediate(resolve));
}

// ---------------------------------------------------------------------------
// The link
// ---------------------------------------------------------------------------

test('a link to a playlist is read as one; a video in a playlist stays that video', () => {
  for (const link of [
    LIST_LINK,
    `http://www.youtube.com/playlist?list=${LIST}`,
    `youtube.com/playlist?list=${LIST}`,
    `https://m.youtube.com/playlist?list=${LIST}&si=abc`,
    `https://music.youtube.com/playlist?si=abc&list=${LIST}`,
    `https://www.youtube.com/playlist/?list=${LIST}`,
    `  https://www.youtube.com/playlist?list=${LIST}#top `,
  ]) {
    assert.deepEqual(classify(link), { ok: true, kind: 'playlist', list: LIST }, link);
  }
  assert.deepEqual(classify('https://www.youtube.com/playlist?list=PL'), { ok: true, kind: 'playlist', list: 'PL' }, 'two characters at the least');
  assert.deepEqual(classify(`https://www.youtube.com/playlist?list=${'a'.repeat(64)}`), { ok: true, kind: 'playlist', list: 'a'.repeat(64) });
  assert.deepEqual(classify(`https://www.youtube.com/playlist?list=${LIST}&v=${RICK}`), { ok: true, kind: 'playlist', list: LIST }, 'the page of the playlist is the playlist');
  // A video's page with a list is that one video, as before.
  assert.deepEqual(classify(`https://www.youtube.com/watch?v=${RICK}&list=${LIST}`), { ok: true, kind: 'video', video: RICK });
  assert.deepEqual(classify(`https://youtu.be/${RICK}?list=${LIST}`), { ok: true, kind: 'video', video: RICK });
  // Elsewhere it is no YouTube link at all.
  assert.deepEqual(classify(`https://www.youtube-nocookie.com/playlist?list=${LIST}`), { ok: false, reason: 'notyoutube' });
  assert.deepEqual(classify(`https://evil.example/playlist?list=${LIST}`), { ok: false, reason: 'notyoutube' });
});

test('a playlist\'s id is 2 to 64 of a video id\'s characters, and its addresses are built from it alone', async () => {
  assert.equal(isListId(LIST), true);
  assert.equal(isListId('PL'), true);
  for (const wrong of ['', 'P', 'a'.repeat(65), 'PL abc', 'PL/abc', 'PL&x=1', 'PL%41', null, 42, ['PLabc']]) {
    assert.equal(isListId(wrong), false, String(wrong));
    assert.throws(() => listUrl(wrong), RangeError);
    assert.throws(() => oembedListUrl(wrong), RangeError);
  }
  assert.equal(listUrl(LIST), `https://www.youtube.com/playlist?list=${LIST}`);
  assert.equal(oembedListUrl(LIST), `https://www.youtube.com/oembed?format=json&url=https://www.youtube.com/playlist?list=${LIST}`);
  const asked = [];
  const fetch = async (url) => {
    asked.push(url);
    return { status: 200, json: async () => ({ title: 'Boss fights', author_name: 'Somebody' }) };
  };
  assert.deepEqual(await fetchList(LIST, fetch), { ok: true, title: 'Boss fights', artist: 'Somebody' });
  assert.deepEqual(asked, [oembedListUrl(LIST)]);
  assert.deepEqual(await fetchList(LIST, async () => ({ status: 404, json: async () => ({}) })), { ok: false, reason: 'notfound' });
  await assert.rejects(() => fetchList('no list', fetch), RangeError);
});

// ---------------------------------------------------------------------------
// The messages
// ---------------------------------------------------------------------------

test('RESOLVED 9 carries the playlist\'s id at the end; a video of it is a Y line; a list can say that more follows', () => {
  const resolved = encodeDown.resolved({ req: 9, status: RESOLVED.VIDEO_LIST, title: 'Boss fights', artist: 'Somebody', list: LIST });
  assert.equal(RESOLVED.VIDEO_LIST, 9);
  assert.deepEqual(decodeDown(resolved), { type: 'RESOLVED', req: 9, status: 9, track: 0, durationS: 0, title: 'Boss fights', artist: 'Somebody', list: LIST });
  assert.deepEqual([...resolved.subarray(3, 12)], [0, 0, 0, 0, 0, 0, 0, 0, 0], 'track and durationS are 0');
  assert.throws(() => encodeDown.resolved({ req: 9, status: 9, list: 'x' }), RangeError);
  assert.equal(decodeDown(resolved.subarray(0, resolved.length - 1)), null, 'cut short');
  // Nameless, when YouTube does not say.
  assert.deepEqual(decodeDown(encodeDown.resolved({ req: 1, status: 9, list: LIST })).title, '');

  const items = [
    { kind: 'video', video: RICK, durationS: 213, access: 0, title: 'Never Gonna\tGive You Up\n', artist: 'Rick Astley' },
    { kind: 'video', video: vid(1), durationS: 1, access: 2, title: '', artist: '' },
    { kind: 'video', video: 'not a video', durationS: 5, access: 0, title: 'left out', artist: '' },
    { kind: 'video', video: vid(2), durationS: 0, access: 0, title: 'no length: left out', artist: '' },
    { kind: 'video', video: vid(3), durationS: 30, access: 1, title: 'a video is playable or it is not', artist: 'x' },
  ];
  const whole = encodeDown.items({ req: 4, items });
  assert.equal(whole.length, 1);
  const message = decodeDown(whole[0]);
  assert.equal(message.status, ITEMS.OK);
  assert.equal(message.body, `Y\t${RICK}\t213\t0\tNever Gonna Give You Up\tRick Astley\nY\t${vid(1)}\t1\t2\t\t\nY\t${vid(3)}\t30\t0\ta video is playable or it is not\tx\n`);
  assert.deepEqual(parseItemsBody(message.body), [
    { kind: 'video', video: RICK, durationS: 213, access: 0, title: 'Never Gonna Give You Up', artist: 'Rick Astley' },
    { kind: 'video', video: vid(1), durationS: 1, access: 2, title: '', artist: '' },
    { kind: 'video', video: vid(3), durationS: 30, access: 0, title: 'a video is playable or it is not', artist: 'x' },
  ]);
  // "More follows", also for the last message of this part, and for nothing at all.
  assert.equal(decodeDown(encodeDown.items({ req: 4, items, more: true })[0]).status, ITEMS.MORE);
  assert.deepEqual(decodeDown(encodeDown.items({ req: 4, items: [], more: true })[0]), { type: 'ITEMS', req: 4, status: 3, body: '' });
  assert.deepEqual([...encodeDown.items({ req: 4, items: [], more: true })[0]], [0x86, 4, 3]);
  // The lists there were are what they were.
  const tracks = [{ kind: 'track', id: 293, durationS: 213, access: 0, title: 'Flickermood', artist: 'Forss' }];
  assert.deepEqual(encodeDown.items({ req: 9, items: tracks }), encodeDown.items({ req: 9, items: tracks, more: false }));
  assert.equal(decodeDown(encodeDown.items({ req: 9, items: tracks })[0]).status, ITEMS.OK);
});

// ---------------------------------------------------------------------------
// Stand-ins
// ---------------------------------------------------------------------------

/** Timers moved by hand. */
function manualTimers() {
  const timers = [];
  return {
    timers,
    setTimeout(fn, ms) {
      const timer = { fn, ms, cleared: false, fired: false };
      timers.push(timer);
      return timer;
    },
    clearTimeout(timer) {
      if (timer) {
        timer.cleared = true;
      }
    },
    /** The delays of the timers that are waiting. */
    waiting(ms) {
      return timers.filter((timer) => !timer.cleared && !timer.fired && (ms === undefined || timer.ms === ms)).map((timer) => timer.ms);
    },
    /** Lets the waiting timers of that delay run. */
    async fire(ms) {
      for (const timer of timers.filter((entry) => !entry.cleared && !entry.fired && entry.ms === ms)) {
        timer.fired = true;
        timer.fn();
      }
      await settle();
    },
  };
}

/** A link as the controller sees it: what was sent, decoded. */
function fakeLink() {
  return {
    state: 'live',
    alive: true,
    slotsLeft: 0,
    data: {},
    clock: { known: true, realmNow: (local) => local, addPing() {} },
    sent: [],
    send(bytes) {
      this.sent.push(decodeDown(Buffer.from(bytes)));
    },
    sendLarge(bytes) {
      this.send(bytes);
      return Promise.resolve('lane');
    },
  };
}

/**
 * YouTube's embed service. `answers[video]`, or `answers.list` for the
 * playlist, is [status, body], or an Error to throw; a video not named
 * answers 200 with "Title n" by "Channel n". Requests are kept.
 */
function fakeOembed(answers = {}) {
  const asked = [];
  const fetch = async (url) => {
    asked.push(url);
    const isList = url.includes('/playlist?list=');
    const video = url.slice(-11);
    let answer = isList ? answers.list || [200, { title: 'Boss fights', author_name: 'Somebody' }] : answers[video];
    if (answer === undefined) {
      const n = Number(video.slice(5, 8));
      answer = [200, { title: `Title ${n}`, author_name: `Channel ${n}` }];
    }
    if (answer instanceof Error) {
      throw answer;
    }
    return { status: answer[0], json: async () => answer[1] };
  };
  return { fetch, asked };
}

/**
 * The app's YouTube player, as the Controller sees it. `videos` is what
 * videosOf resolves to. `lengths[video]` is what lengthOf resolves to; a
 * video not named is 100 + n seconds long. With `wait`, every length waits
 * until the test gives it with `give(video, answer)`.
 */
function fakePlayer({ videos, lengths = {}, wait = false }) {
  const pending = new Map();
  const player = {
    lists: [],
    asked: [],
    cancelled: [],
    promises: new Map(),
    videosOf(list) {
      player.lists.push(list);
      if (videos instanceof Error) {
        return Promise.reject(videos);
      }
      return Promise.resolve(Array.isArray(videos) ? { ok: true, videos } : videos);
    },
    lengthOf(video) {
      player.asked.push(video);
      const known = lengths[video] || { ok: true, durationS: 100 + Number(video.slice(5, 8)) };
      const promise = wait
        ? new Promise((resolve) => pending.set(video, resolve))
        : known instanceof Error
          ? Promise.reject(known)
          : Promise.resolve(known);
      player.promises.set(promise, video);
      return promise;
    },
    cancel(promise) {
      player.cancelled.push(player.promises.get(promise));
    },
    /** Gives the length the test was made to wait for. */
    async give(video, answer) {
      const resolve = pending.get(video);
      assert.ok(resolve, `nobody asked for the length of ${video}`);
      pending.delete(video);
      resolve(answer || lengths[video] || { ok: true, durationS: 100 + Number(video.slice(5, 8)) });
      await settle();
    },
    waitingFor: () => [...pending.keys()],
  };
  return player;
}

/** A Controller with one live link, a made-up playlist of `count` videos and a clock moved by hand. */
function rig(options = {}) {
  const count = options.count === undefined ? 3 : options.count;
  const ids = Array.from({ length: count }, (_, n) => vid(n));
  const site = fakeOembed(options.oembed);
  const player = fakePlayer({ videos: options.videos === undefined ? ids : options.videos, lengths: options.lengths, wait: options.wait });
  const clock = manualTimers();
  const resolved = [];
  const controller = new Controller({
    programme: { setState() {}, tick() {} },
    video: player,
    resolver: {
      async resolve(url, kind) {
        resolved.push(url);
        return { ok: true, kind, track: { id: 293, durationMs: 213000, title: 'Flickermood', artist: 'Forss', permalink: 'https://soundcloud.com/forss/flickermood' } };
      },
    },
    auth: { signedIn: false, configured: false },
    api: {},
    fetch: site.fetch,
    version: '0.8.0',
    localNow: () => 0,
    timers: clock,
  });
  const link = fakeLink();
  const handlers = {};
  controller.attach({ on: (event, handler) => (handlers[event] = handler), active: link, links: new Map([['one', link]]) });
  return {
    controller,
    link,
    site,
    player,
    clock,
    ids,
    resolved,
    async say(bytes) {
      handlers.message(link, bytes, 0);
      await settle();
    },
    paste: (req) => encodeUp.resolve({ req, url: LIST_LINK }),
    /** The ITEMS messages sent so far, as [status, the videos of its lines]. */
    lists: () => link.sent.filter((message) => message.type === 'ITEMS').map((message) => [message.status, parseItemsBody(message.body).map((item) => item.video)]),
  };
}

const line = (n, more = {}) => ({ kind: 'video', video: vid(n), durationS: 100 + n, access: 0, title: `Title ${n}`, artist: `Channel ${n}`, ...more });

// ---------------------------------------------------------------------------
// The Controller
// ---------------------------------------------------------------------------

test('a pasted playlist: RESOLVED 9 first, then its videos in its order as Y lines, ten to a message, the last saying so', async () => {
  const r = rig({
    count: 23,
    oembed: {
      [vid(3)]: [401, 'Unauthorized'], // its owner does not let it be embedded
      [vid(8)]: [404, 'Not Found'], // gone
      [vid(9)]: [500, 'oops'], // YouTube does not say what it is called
    },
    lengths: {
      [vid(5)]: { ok: false, reason: 'timeout' }, // its length did not come
      [vid(7)]: { ok: false, reason: 'unplayable' }, // the player refuses it
    },
  });
  await r.say(r.paste(9));
  assert.deepEqual(r.link.sent[0], { type: 'RESOLVED', req: 9, status: 9, track: 0, durationS: 0, title: 'Boss fights', artist: 'Somebody', list: LIST });
  assert.equal(r.link.sent.length, 4);
  const [first, second, last] = r.link.sent.slice(1);
  assert.deepEqual([first.type, first.req, first.status], ['ITEMS', 9, ITEMS.MORE]);
  assert.deepEqual([second.type, second.req, second.status], ['ITEMS', 9, ITEMS.MORE]);
  assert.deepEqual([last.type, last.req, last.status], ['ITEMS', 9, ITEMS.OK]);
  // The lines, exactly.
  assert.equal(
    first.body,
    [
      `Y\t${vid(0)}\t100\t0\tTitle 0\tChannel 0`,
      `Y\t${vid(1)}\t101\t0\tTitle 1\tChannel 1`,
      `Y\t${vid(2)}\t102\t0\tTitle 2\tChannel 2`,
      `Y\t${vid(3)}\t1\t2\t\t`,
      `Y\t${vid(4)}\t104\t0\tTitle 4\tChannel 4`,
      `Y\t${vid(5)}\t1\t2\tTitle 5\tChannel 5`,
      `Y\t${vid(6)}\t106\t0\tTitle 6\tChannel 6`,
      `Y\t${vid(7)}\t1\t2\tTitle 7\tChannel 7`,
      `Y\t${vid(8)}\t1\t2\t\t`,
      `Y\t${vid(9)}\t109\t0\t\t`,
      '',
    ].join('\n'),
  );
  assert.deepEqual(parseItemsBody(second.body), Array.from({ length: 10 }, (_, n) => line(10 + n)));
  assert.deepEqual(parseItemsBody(last.body), [line(20), line(21), line(22)]);
  assert.deepEqual(r.lists().flatMap(([, videos]) => videos), r.ids, 'every video, in the playlist\'s order');
  // What was asked, and of whom.
  assert.deepEqual(r.player.lists, [LIST]);
  assert.equal(r.site.asked[0], `https://www.youtube.com/oembed?format=json&url=https://www.youtube.com/playlist?list=${LIST}`);
  assert.deepEqual(r.site.asked.slice(1), r.ids.map((video) => `https://www.youtube.com/oembed?format=json&url=https://www.youtube.com/watch?v=${video}`));
  assert.deepEqual(r.player.asked, r.ids, 'one length after the other, in order');
  assert.deepEqual(r.player.cancelled, [vid(3), vid(8)], 'the length of a video YouTube refuses is given up');
  assert.deepEqual(r.clock.waiting(), [], 'no timer is left');
  assert.equal(r.controller.videoOf(trackOf(vid(0))), null, 'looking a playlist up names no video: the addon does that');
});

test('the last ten go with the message that says it is the last; only the first hundred are looked up', async () => {
  const twenty = rig({ count: 20 });
  await twenty.say(twenty.paste(1));
  assert.deepEqual(twenty.lists(), [[ITEMS.MORE, twenty.ids.slice(0, 10)], [ITEMS.OK, twenty.ids.slice(10)]]);
  const one = rig({ count: 1 });
  await one.say(one.paste(1));
  assert.deepEqual(one.lists(), [[ITEMS.OK, [vid(0)]]]);
  const many = rig({ count: 130 });
  await many.say(many.paste(1));
  const lists = many.lists();
  assert.equal(lists.length, 10);
  assert.deepEqual(lists.map(([status]) => status), [3, 3, 3, 3, 3, 3, 3, 3, 3, 0]);
  assert.deepEqual(lists.flatMap(([, videos]) => videos), many.ids.slice(0, 100));
  assert.equal(many.player.asked.length, 100);
  assert.equal(many.site.asked.length, 101);
});

test('what is no video id in what the player gives is left out; a playlist YouTube does not name goes on nameless', async () => {
  const r = rig({ videos: [vid(0), 'not a video', '', 42, null, vid(1)], oembed: { list: [404, 'Not Found'] } });
  await r.say(r.paste(2));
  assert.deepEqual(r.link.sent[0], { type: 'RESOLVED', req: 2, status: 9, track: 0, durationS: 0, title: '', artist: '', list: LIST });
  assert.deepEqual(r.lists(), [[ITEMS.OK, [vid(0), vid(1)]]]);
  const unreachable = rig({ oembed: { list: new Error('offline') } });
  await unreachable.say(unreachable.paste(2));
  assert.deepEqual([unreachable.link.sent[0].status, unreachable.link.sent[0].title, unreachable.link.sent[0].artist], [9, '', '']);
  assert.equal(unreachable.lists().length, 1);
});

test('an empty or unknown playlist is "not found"; YouTube out of reach is "failed"; nothing else is said', async () => {
  const named = [200, { title: 'Boss fights', author_name: 'Somebody' }];
  const cases = [
    ['no videos', [], named, RESOLVED.NOT_FOUND],
    ['nothing that is a video', ['x', 'y'], named, RESOLVED.NOT_FOUND],
    ['the player refuses the list', { ok: false, reason: 'refused' }, named, RESOLVED.NOT_FOUND],
    ['the player says nothing, and YouTube knows no such list', { ok: false, reason: 'timeout' }, [404, 'Not Found'], RESOLVED.NOT_FOUND],
    ['the player says nothing of a list YouTube knows (an empty one)', { ok: false, reason: 'timeout' }, named, RESOLVED.NOT_FOUND],
    ['the player says nothing of a private list', { ok: false, reason: 'timeout' }, [403, 'Forbidden'], RESOLVED.NOT_FOUND],
    ['the player says nothing and YouTube cannot be reached', { ok: false, reason: 'timeout' }, new Error('offline'), RESOLVED.FAILED],
    ['the player says nothing and YouTube is unwell', { ok: false, reason: 'timeout' }, [500, 'oops'], RESOLVED.FAILED],
    ['YouTube\'s script could not be fetched', { ok: false, reason: 'offline' }, named, RESOLVED.FAILED],
    ['the window was closed', { ok: false, reason: 'closed' }, named, RESOLVED.FAILED],
    ['the player broke', new Error('boom'), new Error('offline'), RESOLVED.FAILED],
  ];
  for (const [why, videos, about, status] of cases) {
    const r = rig({ videos, oembed: { list: about } });
    await r.say(r.paste(6));
    assert.deepEqual(r.link.sent, [{ type: 'RESOLVED', req: 6, status, track: 0, durationS: 0, title: '', artist: '' }], why);
    assert.deepEqual(r.player.asked, [], `${why}: no video is looked up`);
    assert.deepEqual(r.clock.waiting(), [], `${why}: no timer is left`);
  }
});

test('the addon hears something at least every five seconds, be it nothing new; ten ready go at once', async () => {
  const r = rig({ count: 12, wait: true });
  await r.say(r.paste(3));
  assert.equal(r.link.sent.length, 1, 'RESOLVED 9, and the first length is asked');
  assert.deepEqual(r.player.asked, [vid(0)], 'one lookup at a time');
  assert.deepEqual(r.clock.waiting(), [QUIET_MS], 'five seconds from the last word');
  // Five seconds, and nothing found out yet: a message all the same.
  await r.clock.fire(QUIET_MS);
  assert.deepEqual(r.link.sent[1], { type: 'ITEMS', req: 3, status: ITEMS.MORE, body: '' });
  assert.deepEqual(r.clock.waiting(), [QUIET_MS], 'and five seconds again from that one');
  await r.clock.fire(QUIET_MS);
  assert.equal(r.link.sent.length, 3, 'a slow video does not leave the addon in silence');
  // One video found out: not worth a message yet, until the five seconds are up.
  await r.player.give(vid(0));
  assert.equal(r.link.sent.length, 3);
  assert.deepEqual(r.player.asked, [vid(0), vid(1)]);
  await r.clock.fire(QUIET_MS);
  assert.deepEqual(r.lists().slice(-1), [[ITEMS.MORE, [vid(0)]]]);
  // Ten ready: told at once, and the five seconds start again.
  for (let n = 1; n <= 9; n++) {
    await r.player.give(vid(n));
  }
  assert.equal(r.link.sent.length, 4, 'nine are not ten');
  await r.player.give(vid(10));
  assert.deepEqual(r.lists().slice(-1), [[ITEMS.MORE, r.ids.slice(1, 11)]]);
  assert.deepEqual(r.clock.waiting(), [QUIET_MS], 'one timer, not one for every message');
  // The last video: the list ends, and no timer is left behind.
  await r.player.give(vid(11));
  assert.deepEqual(r.lists().slice(-1), [[ITEMS.OK, [vid(11)]]]);
  assert.deepEqual(r.clock.waiting(), []);
  assert.deepEqual(r.lists().flatMap(([, videos]) => videos), r.ids);
  assert.equal(r.clock.timers.every((timer) => timer.ms === QUIET_MS), true, 'the five seconds are the only timer the Controller sets');
});

test('when it fails partway the list ends with what there is, or with "failed" when there is nothing', async () => {
  // The listener closes the window while the fourth video is looked up.
  const closed = rig({ count: 6, lengths: { [vid(3)]: { ok: false, reason: 'closed' } } });
  await closed.say(closed.paste(4));
  assert.deepEqual(closed.lists(), [[ITEMS.OK, [vid(0), vid(1), vid(2)]]]);
  assert.deepEqual(closed.player.asked, [vid(0), vid(1), vid(2), vid(3)], 'no further video is looked up: the window is not opened again for them');
  assert.deepEqual(closed.clock.waiting(), []);
  // YouTube goes out of reach: nothing is said of the video, and its length does not come.
  const lost = rig({ count: 6, oembed: { [vid(2)]: new Error('offline') }, lengths: { [vid(2)]: { ok: false, reason: 'timeout' } } });
  await lost.say(lost.paste(4));
  assert.deepEqual(lost.lists(), [[ITEMS.OK, [vid(0), vid(1)]]]);
  assert.deepEqual(lost.player.asked, [vid(0), vid(1), vid(2)]);
  // YouTube's script cannot be fetched.
  const offline = rig({ count: 6, lengths: { [vid(1)]: { ok: false, reason: 'offline' } } });
  await offline.say(offline.paste(4));
  assert.deepEqual(offline.lists(), [[ITEMS.OK, [vid(0)]]]);
  // Nothing at all: RESOLVED 9 was said, so the list is ended as failed.
  const nothing = rig({ count: 6, lengths: { [vid(0)]: { ok: false, reason: 'closed' } } });
  await nothing.say(nothing.paste(4));
  assert.deepEqual(nothing.link.sent.map((message) => [message.type, message.status]), [['RESOLVED', 9], ['ITEMS', ITEMS.FAILED]]);
  assert.equal(nothing.link.sent[1].body, '');
  // After a message that said "more follows": the end is an empty message that says it is the end.
  const later = rig({ count: 15, lengths: { [vid(10)]: { ok: false, reason: 'closed' } } });
  await later.say(later.paste(4));
  assert.deepEqual(later.lists(), [[ITEMS.MORE, later.ids.slice(0, 10)], [ITEMS.OK, []]]);
  // A video that only has no length, or no title, does not end it.
  const patchy = rig({ count: 3, oembed: { [vid(1)]: new Error('offline') }, lengths: { [vid(2)]: { ok: false, reason: 'timeout' } } });
  await patchy.say(patchy.paste(4));
  assert.deepEqual(parseItemsBody(patchy.link.sent[1].body), [line(0), line(1, { title: '', artist: '' }), line(2, { durationS: 1, access: 2 })]);
});

test('one lookup at a time: a link pasted while a playlist is looked up waits its turn', async () => {
  const r = rig({ count: 2, wait: true, oembed: { [RICK]: [200, { title: 'Never Gonna Give You Up', author_name: 'Rick Astley' }] } });
  await r.say(r.paste(1));
  assert.equal(r.link.sent.length, 1);
  // A video, and the same playlist again, pasted meanwhile.
  await r.say(encodeUp.resolve({ req: 2, url: `https://youtu.be/${RICK}` }));
  await r.say(r.paste(3));
  assert.equal(r.link.sent.length, 1, 'nothing is said about them yet');
  assert.deepEqual(r.player.asked, [vid(0)], 'and nothing is asked of the player for them');
  assert.deepEqual(r.player.lists, [LIST]);
  assert.equal(r.site.asked.some((url) => url.endsWith(RICK)), false, 'nor of YouTube');
  // What is no YouTube lookup does not wait: a SoundCloud link, and a link that is nothing.
  await r.say(encodeUp.resolve({ req: 4, url: 'https://soundcloud.com/forss/flickermood' }));
  await r.say(encodeUp.resolve({ req: 5, url: 'https://www.youtube.com/@somebody' }));
  assert.deepEqual(r.link.sent.slice(1).map((message) => [message.req, message.status]), [[4, RESOLVED.TRACK], [5, RESOLVED.NOT_PLAYABLE]]);
  // The playlist is finished: then the video, then the second playlist.
  await r.player.give(vid(0));
  assert.deepEqual(r.player.asked, [vid(0), vid(1)]);
  await r.player.give(vid(1));
  assert.deepEqual(r.player.asked, [vid(0), vid(1), RICK], 'now the video\'s turn has come');
  await r.player.give(RICK, { ok: true, durationS: 213 });
  assert.deepEqual(r.player.lists, [LIST, LIST], 'and then the playlist\'s');
  await r.player.give(vid(0));
  await r.player.give(vid(1));
  assert.deepEqual(
    r.link.sent.map((message) => [message.type, message.req, message.status]),
    [
      ['RESOLVED', 1, 9],
      ['RESOLVED', 4, 0],
      ['RESOLVED', 5, 5],
      ['ITEMS', 1, 0],
      ['RESOLVED', 2, 7],
      ['RESOLVED', 3, 9],
      ['ITEMS', 3, 0],
    ],
  );
  assert.deepEqual(r.clock.waiting(), []);
});

test('a lookup that failed does not hold up the next', async () => {
  const r = rig({ videos: new Error('boom'), oembed: { list: new Error('offline'), [RICK]: [200, { title: 'x', author_name: 'y' }] }, lengths: { [RICK]: { ok: true, durationS: 213 } } });
  await r.say(r.paste(1));
  await r.say(encodeUp.resolve({ req: 2, url: `https://youtu.be/${RICK}` }));
  assert.deepEqual(r.link.sent.map((message) => [message.req, message.status]), [[1, RESOLVED.FAILED], [2, RESOLVED.VIDEO]]);
});

test('nobody listens any more: a new session of the addon, or a link that went down, ends the lookup without a word', async () => {
  const reloaded = rig({ count: 5, wait: true });
  await reloaded.say(reloaded.paste(1));
  await reloaded.player.give(vid(0));
  await reloaded.say(encodeUp.hello({ major: 0, minor: 8, patch: 0, slotsLeft: 0, calibrated: true })); // the interface was loaded again
  const before = reloaded.link.sent.filter((message) => message.type === 'ITEMS' || message.type === 'RESOLVED').length;
  await reloaded.player.give(vid(1));
  assert.equal(reloaded.link.sent.filter((message) => message.type === 'ITEMS' || message.type === 'RESOLVED').length, before, 'nothing about a request of the session that is gone');
  assert.deepEqual(reloaded.player.asked, [vid(0), vid(1)], 'and no further video is looked up');
  assert.deepEqual(reloaded.clock.waiting(), []);
  const down = rig({ count: 5, wait: true });
  await down.say(down.paste(1));
  down.link.state = 'down';
  await down.player.give(vid(0));
  assert.equal(down.link.sent.length, 1);
  assert.deepEqual(down.player.asked, [vid(0)]);
  assert.deepEqual(down.clock.waiting(), []);
  // And the next lookup has its turn.
  down.link.state = 'live';
  await down.say(down.paste(2));
  assert.equal(down.link.sent[1].req, 2);
});

// ---------------------------------------------------------------------------
// The host
// ---------------------------------------------------------------------------

function hostRig() {
  const calls = [];
  const clock = manualTimers();
  const host = new YouTubeHost({
    window: { open: (minimized) => calls.push(['open', minimized]), close: () => calls.push(['close']), send: (command) => calls.push(['send', command]) },
    timers: clock,
  });
  return { host, calls, clock, sent: () => calls.filter((call) => call[0] === 'send').map((call) => call[1]) };
}

test('the host asks the window for a playlist\'s videos in a lookup of its own, and believes only what is a video id', async () => {
  const r = hostRig();
  const videos = r.host.videosOf(LIST);
  assert.deepEqual(r.calls, [['open', false]], 'the window is made for it; the page is not ready yet');
  r.host.receive({ kind: 'ready' });
  assert.deepEqual(r.sent(), [{ op: 'lookup', id: 1, list: LIST }]);
  r.host.ask();
  assert.deepEqual(r.sent().slice(-1), [{ op: 'tell', id: 1 }], 'asked on the main process\'s timer, like a length');
  r.host.receive({ kind: 'lookup', id: 1, videos: [vid(0), 'not a video', vid(1), 7, null, vid(0)] });
  assert.deepEqual(await videos, { ok: true, videos: [vid(0), vid(1), vid(0)] }, 'in the order given, a video twice if it is there twice');
  // At most what YouTube's player gives of a playlist.
  const long = r.host.videosOf(LIST);
  r.host.receive({ kind: 'lookup', id: 2, videos: Array.from({ length: 500 }, (_, n) => vid(n)) });
  assert.equal((await long).videos.length, 200);
  // A loaded video is left alone, and the window is closed again only when nothing is asked of it.
  assert.equal(r.calls.filter((call) => call[0] === 'send' && ['cue', 'play', 'pause', 'seek', 'clear'].includes(call[1].op)).length, 0);
  await r.clock.fire(LINGER_MS);
  assert.deepEqual(r.calls.slice(-1), [['close']]);
  assert.deepEqual(await r.host.videosOf('x'), { ok: false, reason: 'failed' }, 'what is no playlist id is not asked about');
  assert.equal(r.calls.filter((call) => call[0] === 'open').length, 1);
});

test('why a lookup has no answer: refused, nothing in ten seconds, the window closed, YouTube\'s script not to be had', async () => {
  const r = hostRig();
  r.host.receive({ kind: 'ready' });
  const outcomes = [];
  for (const answer of [{ error: 150 }, { error: 2 }, { error: 'offline' }, { videos: [] }, { videos: ['x'] }, { videos: 'nonsense' }, { durationS: 213 }]) {
    const asked = r.host.videosOf(LIST);
    r.host.receive({ kind: 'ready' });
    r.host.receive({ kind: 'lookup', id: r.host.lastRequest, ...answer });
    outcomes.push((await asked).reason);
  }
  assert.deepEqual(outcomes, ['refused', 'refused', 'offline', 'failed', 'failed', 'failed', 'failed']);
  const silent = r.host.videosOf(LIST);
  assert.deepEqual(r.clock.waiting(LOOKUP_TIMEOUT_MS), [LOOKUP_TIMEOUT_MS], 'ten seconds, kept by the main process');
  await r.clock.fire(LOOKUP_TIMEOUT_MS);
  assert.deepEqual(await silent, { ok: false, reason: 'timeout' });
  assert.deepEqual(r.sent().slice(-1), [{ op: 'forget', id: r.host.lastRequest }]);
  const closed = r.host.videosOf(LIST);
  const length = r.host.lengthOf(RICK);
  r.host.windowEvent('closed');
  assert.deepEqual(await closed, { ok: false, reason: 'closed' });
  assert.deepEqual(await length, { ok: false, reason: 'closed' });
});

test('a lookup nobody waits for any more is given up: the page is told, and the player is free for the next', async () => {
  const r = hostRig();
  const first = r.host.lengthOf(vid(0));
  r.host.receive({ kind: 'ready' });
  r.host.cancel(first);
  assert.deepEqual(r.sent().slice(-1), [{ op: 'forget', id: 1 }]);
  assert.deepEqual(await first, { ok: false, reason: 'failed' });
  r.host.cancel(first); // twice, or what was never asked: nothing
  r.host.cancel(Promise.resolve());
  assert.equal(r.sent().length, 2);
  const second = r.host.lengthOf(vid(1));
  r.host.ask();
  assert.deepEqual(r.sent().slice(-2), [{ op: 'lookup', id: 2, video: vid(1) }, { op: 'tell', id: 2 }], 'only the one still wanted is asked about');
  r.host.receive({ kind: 'lookup', id: 1, durationS: 99 }); // a late word about the one given up
  r.host.receive({ kind: 'lookup', id: 2, durationS: 101 });
  assert.deepEqual(await second, { ok: true, durationS: 101 });
  assert.deepEqual(r.clock.waiting(LOOKUP_TIMEOUT_MS), [], 'and its ten seconds are not left running');
});
