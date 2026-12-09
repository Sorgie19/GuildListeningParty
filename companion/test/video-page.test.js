'use strict';

// The video window's page itself (src/video/video.js), run here with
// stand-ins for the document, for YouTube's player and for the bridge to the
// main process. Every timer a page could set is a stand-in that fails the
// test: a page that cannot be seen has its timers slowed down, so this one
// must work without any, only ever answering what the main process asks and
// passing on what YouTube's player reports by itself.

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const { YouTubeHost, LOOKUP_TIMEOUT_MS, ASK_MS } = require('../src/main/youtube-host');
const { Programme } = require('../src/main/programme');
const { PLAYER, REASON, RESOLVED, ITEMS, encodeUp, decodeDown, parseItemsBody } = require('../src/main/messages');
const { Controller } = require('../src/main/controller');
const { trackOf } = require('../src/main/youtube-url');

const SOURCE = fs.readFileSync(path.join(__dirname, '..', 'src', 'video', 'video.js'), 'utf8');
const RICK = 'dQw4w9WgXcQ';
const DEMO = 'M7lc1UVf-VE';
const REALM = 1796000000000;

/** What came out of the page's own world, as plain values of this one. */
function plain(value) {
  return JSON.parse(JSON.stringify(value));
}

/** What a promise has resolved to by now, or 'pending': a test never waits on an answer that may not come. */
async function soFar(promise) {
  let result = 'pending';
  promise.then((value) => {
    result = value;
  });
  await new Promise((resolve) => setImmediate(resolve));
  return result;
}

/**
 * The page, with nothing real around it. `now` (optional) is the clock a
 * playing stand-in player moves by.
 */
function makePage(now = () => 0) {
  const sent = []; // what the page told the main process
  const players = []; // every player of YouTube's it made
  const scripts = [];
  const timers = []; // every attempt to set a timer
  let onCommand = null;

  function element(tag) {
    const node = {
      tag,
      className: '',
      children: [],
      parent: null,
      appendChild(child) {
        child.parent = node;
        node.children.push(child);
        return child;
      },
      insertBefore(child, before) {
        child.parent = node;
        const index = before ? node.children.indexOf(before) : -1;
        if (index >= 0) {
          node.children.splice(index, 0, child);
        } else {
          node.children.push(child);
        }
        return child;
      },
      remove() {
        if (node.parent) {
          node.parent.children.splice(node.parent.children.indexOf(node), 1);
          node.parent = null;
        }
      },
      get firstChild() {
        return node.children[0] || null;
      },
    };
    return node;
  }
  const holder = element('main');

  /** YouTube's player: what the page asks of it is written down, and it does nothing by itself. */
  class Player {
    constructor(target, options) {
      this.target = target;
      this.options = options;
      this.calls = [];
      this.state = -1;
      this.time = 0;
      this.since = null; // { at, time } while it plays
      this.duration = 0;
      this.videoId = options.videoId;
      this.playlist = null; // what getPlaylist() gives: nothing, until YouTube's player knows
      players.push(this);
    }

    // What YouTube's player does by itself, when the test says so.
    ready() {
      this.state = 5;
      this.options.events.onReady({ target: this });
    }

    change(state) {
      if (this.since && state !== 1) {
        this.time = this.getCurrentTime();
        this.since = null;
      }
      if (state === 1 && !this.since) {
        this.since = { at: now(), time: this.time };
      }
      this.state = state;
      this.options.events.onStateChange({ data: state, target: this });
    }

    fail(code) {
      this.options.events.onError({ data: code, target: this });
    }

    // YouTube's API, as the page uses it.
    cueVideoById(what) {
      this.calls.push(['cueVideoById', plain(what)]);
      this.videoId = what.videoId;
      this.time = what.startSeconds || 0;
      this.since = null;
      this.state = -1;
    }

    seekTo(seconds, allowSeekAhead) {
      this.calls.push(['seekTo', seconds, allowSeekAhead]);
      this.time = seconds;
      if (this.since) {
        this.since = { at: now(), time: seconds };
      }
    }

    getCurrentTime() {
      return this.since ? this.since.time + (now() - this.since.at) / 1000 : this.time;
    }

    getPlayerState() {
      return this.state;
    }

    getDuration() {
      return this.duration;
    }

    getVideoData() {
      return { video_id: this.videoId };
    }

    getPlaylist() {
      return this.playlist;
    }
  }
  for (const name of ['playVideo', 'pauseVideo', 'stopVideo', 'setVolume', 'mute', 'unMute', 'destroy']) {
    Player.prototype[name] = function (...args) {
      this.calls.push([name, ...args]);
    };
  }

  const forbidden = (name) => () => {
    timers.push(name);
    throw new Error(`the page set a timer: ${name}`);
  };
  const window = {};
  vm.runInNewContext(
    SOURCE,
    {
      window,
      document: {
        getElementById: (id) => (id === 'players' ? holder : null),
        createElement: element,
        head: { appendChild: (tag) => scripts.push(tag) },
      },
      glp: {
        onCommand: (callback) => {
          onCommand = callback;
        },
        send: (message) => sent.push(plain(message)),
      },
      YT: { Player },
      setInterval: forbidden('setInterval'),
      setTimeout: forbidden('setTimeout'),
      setImmediate: forbidden('setImmediate'),
      requestAnimationFrame: forbidden('requestAnimationFrame'),
      requestIdleCallback: forbidden('requestIdleCallback'),
    },
    { filename: 'video.js' },
  );

  const page = {
    sent,
    players,
    scripts,
    timers,
    holder,
    silent: false, // a page that is silent does not even hear the main process
    command(command) {
      if (!page.silent) {
        onCommand(command);
      }
    },
    scriptLoaded: () => window.onYouTubeIframeAPIReady(),
    scriptFailed: () => scripts[0].onerror(),
    /** What the page said since the last look. */
    said: () => sent.splice(0),
    /** A video cued in the programme's player, YouTube's script in and the player ready. */
    cued(video, startS = 0) {
      page.command({ op: 'cue', video, startS });
      page.scriptLoaded();
      const player = players[players.length - 1];
      player.ready();
      return player;
    },
  };
  return page;
}

const about = (video, type, more) => ({ kind: 'player', event: { type, video, ...more } });

// ---------------------------------------------------------------------------
// The page by itself
// ---------------------------------------------------------------------------

test('the page asks for YouTube\'s script, says it is ready, and sets no timer', () => {
  const page = makePage();
  assert.equal(page.scripts.length, 1);
  assert.equal(page.scripts[0].src, 'https://www.youtube.com/iframe_api');
  assert.deepEqual(page.said(), [{ kind: 'ready' }]);
  assert.deepEqual(page.timers, []);
  // And none is written in it, whatever a test happens to reach.
  for (const timer of ['setInterval', 'setTimeout', 'requestAnimationFrame', 'requestIdleCallback', 'setImmediate']) {
    assert.equal(SOURCE.includes(`${timer}(`), false, `video.js uses ${timer}`);
  }
});

test('a cued video is a player of YouTube\'s with its own controls, and is announced once the player holds it', () => {
  const page = makePage();
  page.said();
  page.command({ op: 'cue', video: RICK, startS: 30.4 });
  assert.equal(page.players.length, 0, 'YouTube\'s script is not in yet');
  page.scriptLoaded();
  assert.equal(page.players.length, 1);
  const player = page.players[0];
  assert.deepEqual(plain({ ...player.options, events: undefined }), {
    width: '100%',
    height: '100%',
    videoId: RICK,
    playerVars: { autoplay: 0, controls: 1, playsinline: 1, rel: 0, start: 30 },
  });
  assert.deepEqual(page.holder.children.map((box) => box.className), ['player'], 'the page holds the player and nothing else');
  assert.deepEqual(page.said(), [], 'not cued yet');
  player.ready();
  assert.deepEqual(page.said(), [about(RICK, 'cued')]);
  player.change(5);
  assert.deepEqual(page.said(), [about(RICK, 'state', { state: 'cued', positionS: 0 })], 'said once');
  assert.deepEqual(page.timers, []);
});

test('where the video is, is said when the main process asks, and never by itself', () => {
  const page = makePage();
  page.command({ op: 'time' });
  const player = page.cued(RICK, 30);
  page.said();
  player.state = 1;
  player.time = 31.5;
  assert.deepEqual(page.said(), [], 'the page has no way to tell by itself: it has no timer');
  page.command({ op: 'time' });
  assert.deepEqual(page.said(), [about(RICK, 'time', { state: 'playing', positionS: 31.5 })]);
  player.time = 32;
  page.command({ op: 'time' });
  page.command({ op: 'time' });
  assert.equal(page.said().length, 2, 'one answer for each time it is asked');
  player.state = 3;
  page.command({ op: 'time' });
  assert.deepEqual(page.said(), [about(RICK, 'time', { state: 'buffering', positionS: 32 })]);
  assert.deepEqual(page.timers, []);
});

test('what YouTube\'s player reports by itself is passed on as it comes', () => {
  const page = makePage();
  const player = page.cued(RICK);
  page.said();
  player.time = 12;
  for (const state of [-1, 3, 1, 2, 0]) {
    player.since = null;
    player.change(state);
  }
  assert.deepEqual(page.said().map((message) => message.event.state), ['unstarted', 'buffering', 'playing', 'paused', 'ended']);
  player.fail(150);
  assert.deepEqual(page.said(), [about(RICK, 'error', { code: 150 })]);
});

test('play, pause, jump and volume reach the player, and only once it holds the video', () => {
  const page = makePage();
  page.command({ op: 'cue', video: RICK, startS: 0 });
  page.command({ op: 'volume', value: 35.2, muted: true });
  page.scriptLoaded();
  const player = page.players[0];
  page.command({ op: 'play', atS: 5 });
  page.command({ op: 'pause' });
  page.command({ op: 'seek', atS: 9 });
  assert.deepEqual(player.calls, [], 'the player is not ready');
  player.ready();
  assert.deepEqual(player.calls, [['setVolume', 35.2], ['mute']], 'the volume it was told meanwhile');
  player.calls.length = 0;
  page.command({ op: 'play', atS: 61.25 });
  page.command({ op: 'pause' });
  page.command({ op: 'seek', atS: 90 });
  page.command({ op: 'seek', atS: -4 });
  page.command({ op: 'volume', value: 140, muted: false });
  page.command({ op: 'nonsense' });
  page.command(null);
  assert.deepEqual(player.calls, [
    ['seekTo', 61.25, true],
    ['playVideo'],
    ['pauseVideo'],
    ['seekTo', 90, true],
    ['seekTo', 0, true],
    ['setVolume', 100],
    ['unMute'],
  ]);
});

test('another video goes into the same player; the same one cued again is announced when the page is asked', () => {
  const page = makePage();
  const player = page.cued(RICK);
  page.said();
  page.command({ op: 'cue', video: DEMO, startS: 12 });
  assert.equal(page.players.length, 1);
  assert.deepEqual(player.calls.slice(-1), [['cueVideoById', { videoId: DEMO, startSeconds: 12 }]]);
  page.command({ op: 'time' });
  assert.deepEqual(page.said(), [], 'the player has not said that it holds it');
  player.change(5);
  assert.deepEqual(page.said(), [about(DEMO, 'cued'), about(DEMO, 'state', { state: 'cued', positionS: 12 })]);
  // The same video again, for a new slot: YouTube's player may say nothing at all.
  page.command({ op: 'cue', video: DEMO, startS: 0 });
  assert.deepEqual(page.said(), []);
  player.state = 5;
  page.command({ op: 'time' });
  assert.deepEqual(page.said(), [about(DEMO, 'cued')], 'found cued when asked');
  page.command({ op: 'time' });
  assert.deepEqual(page.said(), [about(DEMO, 'time', { state: 'cued', positionS: 0 })]);
  // A player that says it holds another video is not believed.
  page.command({ op: 'cue', video: RICK, startS: 0 });
  player.videoId = DEMO;
  player.state = 5;
  page.command({ op: 'time' });
  assert.deepEqual(page.said(), []);
});

test('clear removes the player, and nothing more is said about its video', () => {
  const page = makePage();
  const player = page.cued(RICK);
  page.said();
  page.command({ op: 'clear' });
  assert.deepEqual(player.calls.slice(-1), [['destroy']]);
  assert.deepEqual(page.holder.children, []);
  page.command({ op: 'time' });
  page.command({ op: 'play', atS: 3 });
  player.change(1);
  player.fail(5);
  assert.deepEqual(page.said(), []);
  assert.equal(player.calls.length, 1, 'and nothing is asked of a player that is gone');
  // The next video gets a player of its own.
  page.command({ op: 'cue', video: DEMO, startS: 0 });
  assert.equal(page.players.length, 2);
});

test('a lookup: a second player, only ever cued, answered when its length is known', () => {
  const page = makePage();
  const playing = page.cued(DEMO);
  page.said();
  page.command({ op: 'lookup', id: 7, video: RICK });
  assert.equal(page.players.length, 2);
  const lookup = page.players[1];
  assert.deepEqual(plain(lookup.options.playerVars), { autoplay: 0, controls: 1, playsinline: 1, rel: 0 });
  assert.equal(lookup.options.videoId, RICK);
  assert.deepEqual(page.holder.children.map((box) => box.className), ['player', 'player'], 'side by side, the one that plays first');
  lookup.ready();
  page.command({ op: 'tell', id: 7 });
  assert.deepEqual(page.said(), [], 'YouTube\'s player does not know the length yet');
  lookup.duration = 213.4;
  assert.deepEqual(page.said(), [], 'and the page does not look by itself: it has no timer');
  page.command({ op: 'tell', id: 8 });
  assert.deepEqual(page.said(), [], 'asked about another lookup');
  page.command({ op: 'tell', id: 7 });
  assert.deepEqual(page.said(), [{ kind: 'lookup', id: 7, durationS: 213.4 }]);
  assert.deepEqual(lookup.calls, [['destroy']], 'never played, and gone');
  assert.equal(page.holder.children.length, 1);
  assert.deepEqual(playing.calls.filter((call) => call[0] !== 'setVolume' && call[0] !== 'unMute'), [], 'the video that plays was left alone');
  assert.deepEqual(page.timers, []);
});

test('a lookup is answered at once when the player already knows, or says something; started by hand, it is stopped', () => {
  const page = makePage();
  page.said();
  page.command({ op: 'lookup', id: 1, video: RICK });
  page.command({ op: 'lookup', id: 2, video: DEMO });
  page.scriptLoaded();
  assert.equal(page.players.length, 1, 'one at a time');
  const first = page.players[0];
  first.duration = 214;
  first.ready();
  assert.deepEqual(page.said(), [{ kind: 'lookup', id: 1, durationS: 214 }]);
  assert.equal(page.players.length, 2, 'then the next');
  const second = page.players[1];
  second.ready();
  second.change(1); // the listener pressed play on it
  assert.deepEqual(second.calls, [['stopVideo']]);
  second.duration = 1344;
  second.change(5);
  assert.deepEqual(page.said(), [{ kind: 'lookup', id: 2, durationS: 1344 }]);
  assert.deepEqual(page.holder.children, []);
});

test('a lookup the player refuses says why; one that is given up is dropped without a word', () => {
  const page = makePage();
  page.scriptLoaded();
  page.said();
  page.command({ op: 'lookup', id: 3, video: RICK });
  page.players[0].fail(150);
  assert.deepEqual(page.said(), [{ kind: 'lookup', id: 3, error: 150 }]);
  page.command({ op: 'lookup', id: 4, video: RICK });
  page.command({ op: 'lookup', id: 5, video: DEMO });
  page.command({ op: 'forget', id: 4 });
  assert.deepEqual(page.players[1].calls, [['destroy']]);
  assert.equal(page.players[2].options.videoId, DEMO, 'the next one is taken up');
  page.players[1].duration = 214;
  page.command({ op: 'tell', id: 4 });
  assert.deepEqual(page.said(), []);
  page.command({ op: 'lookup', id: 6, video: 'not a video' });
  assert.equal(page.players.length, 3);
});

test('when YouTube\'s script cannot be fetched, a video and a lookup fail at once', () => {
  const page = makePage();
  page.said();
  page.command({ op: 'cue', video: RICK, startS: 0 });
  page.command({ op: 'lookup', id: 1, video: DEMO });
  page.scriptFailed();
  assert.deepEqual(page.said(), [about(RICK, 'error', { code: 'offline' }), { kind: 'lookup', id: 1, error: 'offline' }]);
  page.command({ op: 'cue', video: DEMO, startS: 0 });
  assert.deepEqual(page.said(), [about(DEMO, 'error', { code: 'offline' })]);
  assert.equal(page.players.length, 0);
});

// ---------------------------------------------------------------------------
// The page, the host and the programme together
// ---------------------------------------------------------------------------

/**
 * The real page, the real host and the real programme, with a clock moved by
 * hand. The main process's two timers are the only ones there are: the
 * programme's tick (250 ms) and the host's ask (ASK_MS). The page still
 * fails the test if it sets a timer of its own.
 */
function chain() {
  let local = 1000;
  const page = makePage(() => local);
  const hostTimers = [];
  const statuses = [];
  let programme;
  const host = new YouTubeHost({
    window: { open() {}, close() {}, send: (command) => page.command(command) },
    onEvent: (event) => programme.videoEvent(event),
    timers: { setTimeout: (fn, ms) => hostTimers.push({ fn, ms }) && hostTimers[hostTimers.length - 1], clearTimeout: (timer) => (timer.cleared = true) },
  });
  programme = new Programme({
    decks: [],
    video: host.player,
    videoOf: (track) => (track === trackOf(RICK) ? RICK : track === trackOf(DEMO) ? DEMO : null),
    realmNow: () => REALM + local,
    localNow: () => local,
    onStatus: (status) => statuses.push(status),
  });
  /** What the page says goes to the host, as the preload and main.js pass it on. */
  const deliver = () => {
    for (const message of page.said()) {
      host.receive(message);
    }
  };
  let asking = true;
  return {
    page,
    host,
    programme,
    hostTimers,
    statuses,
    realm: () => REALM + local,
    deliver,
    /** The main process's timers, for `ms`: the tick every 250 ms, the ask every ASK_MS. */
    run(ms) {
      for (let passed = 0; passed < ms; passed += 50) {
        local += 50;
        if (local % 250 === 0) {
          programme.tick();
        }
        if (asking && local % ASK_MS === 0) {
          host.ask();
          deliver();
        }
      }
    },
    stopAsking: () => (asking = false),
    askAgain: () => (asking = true),
    status: () => statuses[statuses.length - 1],
    place: (slot) => REALM + local - slot.startAtMs,
    /** The video of `slot` cued and playing in YouTube's (stand-in) player, started as the programme asked. */
    start(slot) {
      programme.setState({ current: slot, next: null, muted: false, volume: 70 });
      deliver(); // the page is ready
      page.scriptLoaded();
      const player = page.players[page.players.length - 1];
      player.ready();
      deliver(); // cued: the programme asks it to play
      player.change(1); // YouTube's player plays, from where it was put
      deliver();
      return player;
    },
  };
}

test('with the page only ever answering, the video is kept in step and STATUS is what it was', () => {
  const c = chain();
  const slot = { track: trackOf(RICK), startAtMs: c.realm() - 60000, durationS: 600, offsetS: 0 };
  const player = c.start(slot);
  assert.deepEqual(player.calls.filter((call) => call[0] === 'seekTo' || call[0] === 'playVideo'), [['seekTo', 60, true], ['playVideo']]);
  assert.deepEqual(c.status(), { player: PLAYER.PLAYING, track: trackOf(RICK), reason: REASON.NONE });
  c.run(6000);
  assert.equal(player.calls.filter((call) => call[0] === 'seekTo').length, 1, 'in step: left alone');
  assert.deepEqual(c.status(), { player: PLAYER.PLAYING, track: trackOf(RICK), reason: REASON.NONE });
  assert.equal(c.statuses.some((status) => status.player === PLAYER.BUFFERING), false, 'a report every half second: never "buffering"');
  // Knocked ten seconds ahead, as by a hand on YouTube's own bar: put back within two seconds and a half.
  player.since = { at: player.since.at, time: player.since.time + 10 };
  c.run(2500);
  const jumps = player.calls.filter((call) => call[0] === 'seekTo');
  assert.equal(jumps.length, 2);
  assert.ok(Math.abs(player.getCurrentTime() * 1000 - c.place(slot)) <= 750, `back in step, ${player.getCurrentTime() * 1000 - c.place(slot)} ms off`);
  c.run(4000);
  assert.equal(player.calls.filter((call) => call[0] === 'seekTo').length, 2);
  assert.deepEqual(c.page.timers, [], 'and the page never set a timer');
});

test('no report for 2.5 s is "buffering": when the page really is silent, and when nobody asks', () => {
  const c = chain();
  const slot = { track: trackOf(RICK), startAtMs: c.realm() - 60000, durationS: 600, offsetS: 0 };
  c.start(slot);
  c.run(3000);
  assert.equal(c.status().player, PLAYER.PLAYING);
  // The page hangs: it is asked, and says nothing.
  c.page.silent = true;
  c.run(2500);
  assert.equal(c.status().player, PLAYER.PLAYING, 'two seconds and a half are allowed');
  c.run(500);
  assert.deepEqual(c.status(), { player: PLAYER.BUFFERING, track: trackOf(RICK), reason: REASON.NONE });
  c.page.silent = false;
  c.run(500);
  assert.equal(c.status().player, PLAYER.PLAYING, 'the first answer puts it right');
  // Nobody asks (the main process's timer is what brings the reports): the page says nothing by itself.
  const before = c.statuses.length;
  c.stopAsking();
  c.run(3000);
  assert.deepEqual(c.page.said(), [], 'the page had nothing to say unasked');
  assert.equal(c.status().player, PLAYER.BUFFERING);
  c.askAgain();
  c.run(500);
  assert.equal(c.status().player, PLAYER.PLAYING);
  assert.equal(c.statuses.length, before + 2);
});

test('the listener\'s own pause is still heard at once, and their play puts the video back in step', () => {
  const c = chain();
  const slot = { track: trackOf(RICK), startAtMs: c.realm() - 60000, durationS: 600, offsetS: 0 };
  const player = c.start(slot);
  c.run(3000);
  player.change(2); // paused with YouTube's own controls: the player says so by itself
  c.deliver();
  assert.deepEqual(c.status(), { player: PLAYER.BUFFERING, track: trackOf(RICK), reason: REASON.NONE });
  assert.equal(c.programme.videoHeld(), 'paused');
  const asked = player.calls.length;
  c.run(6000);
  assert.equal(player.calls.length, asked, 'nothing is asked of the player while they have it paused');
  player.change(1);
  c.deliver();
  assert.equal(c.status().player, PLAYER.PLAYING);
  c.run(500);
  assert.deepEqual(player.calls.slice(asked).map((call) => call[0]), ['seekTo'], 'six seconds behind: it jumps');
  assert.ok(Math.abs(player.getCurrentTime() * 1000 - c.place(slot)) <= 750);
});

test('a lookup is answered because the main process asks, and its ten seconds are the main process\'s', async () => {
  const c = chain();
  const slot = { track: trackOf(DEMO), startAtMs: c.realm() - 60000, durationS: 600, offsetS: 0 };
  c.start(slot);
  const length = c.host.lengthOf(RICK);
  c.deliver();
  const lookup = c.page.players[1];
  lookup.ready(); // cued, but YouTube's player does not know the length yet
  c.deliver();
  c.run(1000);
  assert.equal(await soFar(length), 'pending', 'asked twice meanwhile, and it had no answer');
  lookup.duration = 213.4; // now it does, and says nothing of it
  assert.equal(await soFar(length), 'pending', 'nobody has asked since');
  c.run(500); // the next ask
  assert.deepEqual(await soFar(length), { ok: true, durationS: 213.4 });
  // One the page never answers: given up by the host's own timer, not the page's.
  c.page.silent = true;
  const silent = c.host.lengthOf(RICK);
  c.run(3000);
  assert.equal(await soFar(silent), 'pending');
  const limit = c.hostTimers.filter((timer) => !timer.cleared && timer.ms === LOOKUP_TIMEOUT_MS);
  assert.equal(limit.length, 1);
  limit[0].fn();
  assert.deepEqual(await soFar(silent), { ok: false, reason: 'timeout' });
  assert.deepEqual(c.page.timers, []);
});

// ---------------------------------------------------------------------------
// Playlists
// ---------------------------------------------------------------------------

const LIST = 'PLx0sYbCqOb8TBPRdmBHs5Iftvv9TPboYG';
const vid = (n) => `video${String(n).padStart(3, '0')}abc`;

test('a playlist is looked up in a player of its own, only ever cued, and its videos are told when the page is asked', () => {
  const page = makePage();
  const playing = page.cued(DEMO);
  page.said();
  page.command({ op: 'lookup', id: 4, list: LIST });
  assert.equal(page.players.length, 2, 'never the player that plays');
  const lookup = page.players[1];
  assert.deepEqual(plain({ ...lookup.options, events: undefined }), {
    width: '100%',
    height: '100%',
    playerVars: { autoplay: 0, controls: 1, playsinline: 1, rel: 0, listType: 'playlist', list: LIST },
  });
  assert.equal('videoId' in lookup.options, false);
  lookup.ready();
  page.command({ op: 'tell', id: 4 });
  assert.deepEqual(page.said(), [], 'YouTube\'s player does not know the videos yet');
  lookup.playlist = [];
  page.command({ op: 'tell', id: 4 });
  assert.deepEqual(page.said(), [], 'an empty answer may yet fill: the main process\'s ten seconds decide');
  lookup.playlist = [vid(0), vid(1), vid(2)];
  assert.deepEqual(page.said(), [], 'and the page does not look by itself: it has no timer');
  page.command({ op: 'tell', id: 4 });
  assert.deepEqual(page.said(), [{ kind: 'lookup', id: 4, videos: [vid(0), vid(1), vid(2)] }]);
  assert.deepEqual(lookup.calls, [['destroy']], 'never played, and gone');
  assert.equal(page.holder.children.length, 1);
  assert.deepEqual(playing.calls.filter((call) => call[0] !== 'setVolume' && call[0] !== 'unMute'), [], 'the video that plays was left alone');
  assert.deepEqual(page.timers, []);
});

test('a playlist\'s videos are told at once when the player says something; started by hand, it is stopped; refused, it says why', () => {
  const page = makePage();
  page.scriptLoaded();
  page.said();
  page.command({ op: 'lookup', id: 1, list: LIST });
  const first = page.players[0];
  first.ready();
  first.playlist = Array.from({ length: 300 }, (_, n) => vid(n));
  first.change(1); // the listener pressed play on it
  assert.deepEqual(first.calls, [['stopVideo'], ['destroy']]);
  const said = page.said();
  assert.equal(said.length, 1);
  assert.deepEqual([said[0].kind, said[0].id, said[0].videos.length, said[0].videos[199]], ['lookup', 1, 200, vid(199)], 'what YouTube\'s player gives of a playlist at most');
  page.command({ op: 'lookup', id: 2, list: LIST });
  page.players[1].fail(2);
  assert.deepEqual(page.said(), [{ kind: 'lookup', id: 2, error: 2 }]);
  page.command({ op: 'lookup', id: 3, list: 'x' });
  page.command({ op: 'lookup', id: 3, list: 'PL bad' });
  page.command({ op: 'lookup', id: 3 });
  assert.equal(page.players.length, 2, 'what is no playlist id is not looked up');
  assert.deepEqual(page.holder.children, []);
});

test('a playlist from end to end: the page, the host and the controller, with every page timer forbidden', async () => {
  const page = makePage();
  const settle = () => new Promise((resolve) => setImmediate(resolve));
  const timers = [];
  const clock = { setTimeout: (fn, ms) => timers.push({ fn, ms }) && timers[timers.length - 1], clearTimeout: (timer) => timer && (timer.cleared = true) };
  const windowCalls = [];
  const host = new YouTubeHost({
    window: { open: (minimized) => windowCalls.push(['open', minimized]), close: () => windowCalls.push(['close']), send: (command) => page.command(command) },
    timers: clock,
  });
  const fetched = [];
  const fetch = async (url) => {
    fetched.push(url);
    if (url.includes('/playlist?list=')) {
      return { status: 200, json: async () => ({ title: 'Boss fights', author_name: 'Somebody' }) };
    }
    if (url.endsWith(vid(1))) {
      return { status: 401, json: async () => 'Unauthorized' };
    }
    return { status: 200, json: async () => ({ title: `About ${url.slice(-11)}`, author_name: 'A channel' }) };
  };
  const sent = [];
  const link = {
    state: 'live',
    alive: true,
    slotsLeft: 0,
    data: {},
    clock: { known: true, realmNow: (local) => local, addPing() {} },
    send: (bytes) => sent.push(decodeDown(Buffer.from(bytes))),
    sendLarge(bytes) {
      this.send(bytes);
      return Promise.resolve('lane');
    },
  };
  const controller = new Controller({ programme: { setState() {}, tick() {} }, video: host, auth: { signedIn: false, configured: false }, api: {}, fetch, version: '0.8.0', localNow: () => 0, timers: clock });
  const handlers = {};
  controller.attach({ on: (event, handler) => (handlers[event] = handler), active: link, links: new Map([['one', link]]) });
  /** One turn of the main process's timer: the page is asked, and what it says goes to the host. */
  const turn = async () => {
    for (const message of page.said()) {
      host.receive(message);
    }
    host.ask();
    for (const message of page.said()) {
      host.receive(message);
    }
    await settle();
  };

  handlers.message(link, encodeUp.resolve({ req: 9, url: `https://www.youtube.com/playlist?list=${LIST}&si=abc` }), 0);
  await settle();
  assert.deepEqual(windowCalls, [['open', false]], 'the window is made for the lookup');
  await turn(); // the page is ready, and is told what to look up
  page.scriptLoaded();
  assert.equal(page.players.length, 1);
  const list = page.players[0];
  assert.equal(list.options.playerVars.list, LIST);
  list.ready();
  await turn();
  assert.deepEqual(sent, [], 'the player does not know the playlist\'s videos yet');
  list.playlist = [vid(0), vid(1), 'not a video', vid(2)];
  await turn(); // nothing came by itself: the main process asked
  assert.deepEqual(sent, [{ type: 'RESOLVED', req: 9, status: RESOLVED.VIDEO_LIST, track: 0, durationS: 0, title: 'Boss fights', artist: 'Somebody', list: LIST }]);
  assert.deepEqual(list.calls, [['destroy']]);
  // Each video in its turn: a player of its own, cued, its length told when the main process asks.
  const lengths = { [vid(0)]: 187.2, [vid(2)]: 64 };
  for (let turns = 0; turns < 12 && sent.length < 2; turns++) {
    const player = page.players[page.players.length - 1];
    if (player !== list && player.state === -1) {
      assert.equal(page.holder.children.length, 1, 'one lookup at a time');
      player.ready();
      player.duration = lengths[player.options.videoId];
    }
    await turn();
  }
  assert.equal(sent.length, 2);
  assert.deepEqual([sent[1].type, sent[1].req, sent[1].status], ['ITEMS', 9, ITEMS.OK]);
  assert.deepEqual(parseItemsBody(sent[1].body), [
    { kind: 'video', video: vid(0), durationS: 188, access: 0, title: `About ${vid(0)}`, artist: 'A channel' },
    { kind: 'video', video: vid(1), durationS: 1, access: 2, title: '', artist: '' },
    { kind: 'video', video: vid(2), durationS: 64, access: 0, title: `About ${vid(2)}`, artist: 'A channel' },
  ]);
  assert.deepEqual(page.players.slice(1).map((player) => player.options.videoId), [vid(0), vid(1), vid(2)], 'in the playlist\'s order');
  assert.equal(page.players.every((player) => player.calls.every((call) => call[0] === 'destroy')), true, 'cued, never played, and gone');
  assert.deepEqual(page.holder.children, []);
  assert.equal(fetched.length, 4, 'the playlist\'s name, and each video\'s');
  assert.deepEqual(page.timers, [], 'the page set no timer');
  assert.deepEqual(timers.filter((timer) => !timer.cleared).map((timer) => timer.ms).filter((ms) => ms !== 3000), [], 'no limit of the main process is left running, but the window\'s moment to linger');
});
