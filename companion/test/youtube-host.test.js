'use strict';

// The main process's side of the video window (docs/YOUTUBE.md, section 4):
// when the window is there, what its page is told, and what is believed of
// what it reports.

const test = require('node:test');
const assert = require('node:assert/strict');
const { YouTubeHost, reasonOf, LOOKUP_TIMEOUT_MS, LINGER_MS, ASK_MS, LOOKUP_ASK_MS } = require('../src/main/youtube-host');
const { REASON } = require('../src/main/messages');

const RICK = 'dQw4w9WgXcQ';
const DEMO = 'M7lc1UVf-VE';

/**
 * A window that writes down what is done with it, and can do nothing but
 * be made (shown, or minimised as the listener last had it), be closed and
 * be sent a command: asking it for anything else (to hide, to restore, to
 * move, to fade) fails the test.
 */
function rig() {
  const calls = [];
  const events = [];
  const timers = [];
  const real = {
    open: (minimized) => calls.push(['open', minimized]),
    close: () => calls.push(['close']),
    send: (command) => calls.push(['send', command]),
  };
  const window = new Proxy(real, {
    get(target, name) {
      if (!(name in target)) {
        throw new Error(`the window was asked to ${String(name)}`);
      }
      return target[name];
    },
  });
  const host = new YouTubeHost({
    window,
    onEvent: (event) => events.push(event),
    timers: {
      setTimeout: (fn, ms) => {
        const timer = { fn, ms, cleared: false };
        timers.push(timer);
        return timer;
      },
      clearTimeout: (timer) => {
        timer.cleared = true;
      },
    },
  });
  return {
    host,
    calls,
    events,
    timers,
    names: () => calls.map((call) => call[0]),
    sent: () => calls.filter((call) => call[0] === 'send').map((call) => call[1]),
    count: (name) => calls.filter((call) => call[0] === name).length,
    /** Runs the timers that are waiting now. */
    fire(ms) {
      for (const timer of timers.filter((entry) => !entry.cleared && !entry.fired && (ms === undefined || entry.ms === ms))) {
        timer.fired = true;
        timer.fn();
      }
    },
    waitingTimers: () => timers.filter((entry) => !entry.cleared && !entry.fired).map((entry) => entry.ms),
    pageReady: () => host.receive({ kind: 'ready' }),
    report: (event) => host.receive({ kind: 'player', event }),
  };
}

test('cueing a video makes the window first, shown, and its page is told once it is ready', () => {
  const r = rig();
  r.host.player.cue(RICK, 30400);
  r.host.player.setVolume(140, false);
  assert.deepEqual(r.calls, [['open', false]], 'made, and shown; the commands wait for the page');
  r.pageReady();
  assert.deepEqual(r.sent(), [
    { op: 'cue', video: RICK, startS: 30.4 },
    { op: 'volume', value: 100, muted: false },
  ]);
  r.host.player.play(61250);
  r.host.player.seekTo(-5);
  r.host.player.setVolume(35.4, true);
  r.host.player.pause();
  assert.deepEqual(r.sent().slice(2), [
    { op: 'play', atS: 61.25 },
    { op: 'seek', atS: 0 },
    { op: 'volume', value: 35, muted: true },
    { op: 'pause' },
  ]);
  assert.equal(r.count('open'), 1);
});

test('what is not a video id is never loaded, and without a window nothing is said', () => {
  const r = rig();
  r.host.player.cue('https://evil.example/x', 0);
  r.host.player.cue('', 0);
  r.host.player.play(1000);
  r.host.player.pause();
  r.host.player.seekTo(5);
  r.host.player.setVolume(50, false);
  r.host.player.clear();
  assert.deepEqual(r.calls, [], 'no window is opened for these');
});

test('the window is closed only when no video is loaded, a moment after the last one', () => {
  const r = rig();
  r.host.player.cue(RICK, 0);
  r.pageReady();
  r.fire();
  assert.equal(r.count('close'), 0, 'a video is loaded: nothing closes it');
  assert.deepEqual(r.waitingTimers(), []);
  r.host.player.clear();
  assert.deepEqual(r.sent().pop(), { op: 'clear' });
  assert.equal(r.count('close'), 0, 'not at once');
  assert.deepEqual(r.waitingTimers(), [LINGER_MS]);
  r.fire();
  assert.equal(r.count('close'), 1);
  assert.equal(r.names().includes('hide'), false);
  // Closed by the app: nothing is reported, and later commands go nowhere.
  assert.deepEqual(r.events, []);
  const before = r.calls.length;
  r.host.player.pause();
  r.host.player.clear();
  assert.equal(r.calls.length, before);
});

test('a video that follows shortly keeps the window, and a new one opens it again', () => {
  const r = rig();
  r.host.player.cue(RICK, 0);
  r.pageReady();
  r.host.player.clear();
  r.host.player.cue(DEMO, 0); // within the moment the window lingers
  r.fire();
  assert.equal(r.count('close'), 0);
  assert.equal(r.count('open'), 1, 'the window that is there is asked nothing');
  assert.deepEqual(r.sent().slice(-2), [{ op: 'clear' }, { op: 'cue', video: DEMO, startS: 0 }]);
  r.host.player.clear();
  r.fire();
  assert.equal(r.count('close'), 1);
  // Later: a new window, whose page has to say it is ready again.
  r.host.player.cue(RICK, 5000);
  assert.deepEqual(r.calls.slice(-1), [['open', false]]);
  assert.equal(r.count('open'), 2);
  assert.equal(r.sent().length, 4, 'the cue waits');
  r.pageReady();
  assert.deepEqual(r.sent().pop(), { op: 'cue', video: RICK, startS: 5 });
});

test('looking a link up asks a player of its own, and leaves the loaded video and the window alone', async () => {
  const r = rig();
  r.host.player.cue(DEMO, 0);
  r.pageReady();
  const before = r.sent().length;
  const length = r.host.lengthOf(RICK);
  assert.deepEqual(r.sent().slice(before), [{ op: 'lookup', id: 1, video: RICK }], 'nothing is said to the player that plays');
  r.host.receive({ kind: 'lookup', id: 1, durationS: 213.4 });
  assert.deepEqual(await length, { ok: true, durationS: 213.4 });
  r.fire();
  assert.equal(r.count('close'), 0, 'the video is still loaded');
});

test('a link looked up with nothing loaded opens the window, and it closes again afterwards', async () => {
  const r = rig();
  const length = r.host.lengthOf(RICK);
  assert.deepEqual(r.calls, [['open', false]]);
  r.pageReady();
  assert.deepEqual(r.sent(), [{ op: 'lookup', id: 1, video: RICK }]);
  assert.equal(r.count('close'), 0);
  r.host.receive({ kind: 'lookup', id: 1, durationS: 214 });
  assert.deepEqual(await length, { ok: true, durationS: 214 });
  assert.equal(r.count('close'), 0);
  r.fire(LINGER_MS);
  assert.equal(r.count('close'), 1);
});

test('a lookup gives up after ten seconds, and tells a video that may not be played from one that failed', async () => {
  const r = rig();
  assert.equal(LOOKUP_TIMEOUT_MS, 10000);
  const silent = r.host.lengthOf(RICK);
  r.pageReady();
  assert.deepEqual(r.waitingTimers(), [LOOKUP_TIMEOUT_MS]);
  r.fire(LOOKUP_TIMEOUT_MS);
  assert.deepEqual(await silent, { ok: false, reason: 'timeout' });
  assert.deepEqual(r.sent().pop(), { op: 'forget', id: 1 }, 'the page is told to drop it');
  r.host.receive({ kind: 'lookup', id: 1, durationS: 213 }); // too late: nobody waits

  const outcomes = [];
  for (const error of [100, 101, 150, 2, 5, 153, 'offline', undefined]) {
    const asked = r.host.lengthOf(RICK);
    r.host.receive({ kind: 'lookup', id: r.host.lastRequest, error });
    outcomes.push((await asked).reason);
  }
  assert.deepEqual(outcomes, ['unplayable', 'unplayable', 'unplayable', 'failed', 'failed', 'failed', 'offline', 'failed']);

  for (const durationS of [0, -1, NaN, Infinity, '213', null, 2 ** 24]) {
    const asked = r.host.lengthOf(RICK);
    r.host.receive({ kind: 'lookup', id: r.host.lastRequest, durationS });
    assert.deepEqual(await asked, { ok: false, reason: 'failed' }, `a length of ${durationS}`);
  }
  assert.deepEqual(await r.host.lengthOf('not a video'), { ok: false, reason: 'failed' });
});

test('the main process asks the page: where the loaded video is, and what it knows of each link looked up', async () => {
  const r = rig();
  assert.equal(ASK_MS, 500);
  r.host.ask();
  assert.deepEqual(r.calls, [], 'no window: nothing to ask, and none is made for it');
  r.host.player.cue(RICK, 0);
  r.host.ask();
  assert.deepEqual(r.calls, [['open', false]], 'the page is not ready: questions do not queue up');
  r.pageReady();
  const before = r.sent().length;
  r.host.ask();
  assert.deepEqual(r.sent().slice(before), [{ op: 'time' }]);
  const first = r.host.lengthOf(DEMO);
  const second = r.host.lengthOf(RICK);
  r.host.ask();
  assert.deepEqual(r.sent().slice(-3), [{ op: 'time' }, { op: 'tell', id: 1 }, { op: 'tell', id: 2 }]);
  r.host.receive({ kind: 'lookup', id: 1, durationS: 1344 });
  assert.deepEqual(await first, { ok: true, durationS: 1344 });
  r.host.player.clear();
  const asked = r.sent().length;
  r.host.ask();
  assert.deepEqual(r.sent().slice(asked), [{ op: 'tell', id: 2 }], 'nothing loaded: only the lookup still waiting');
  r.host.receive({ kind: 'lookup', id: 2, durationS: 214 });
  assert.deepEqual(await second, { ok: true, durationS: 214 });
  const quiet = r.sent().length;
  r.host.ask();
  r.host.askLookups();
  assert.equal(r.sent().length, quiet, 'nothing loaded and nothing looked up: nothing is asked');
  // Lookups are asked about oftener than the time, by a timer of their own in main.js.
  assert.equal(LOOKUP_ASK_MS, 100);
  r.host.player.cue(RICK, 0);
  const third = r.host.lengthOf(DEMO);
  const mark = r.sent().length;
  r.host.askLookups();
  r.host.askLookups();
  assert.deepEqual(r.sent().slice(mark), [{ op: 'tell', id: 3 }, { op: 'tell', id: 3 }], 'the lookup, and not the time');
  r.host.receive({ kind: 'lookup', id: 3, durationS: 5 });
  assert.deepEqual(await third, { ok: true, durationS: 5 });
  // The host sets no timer for asking: main.js runs it. Its own timers are the two limits.
  assert.deepEqual([...new Set(r.timers.map((timer) => timer.ms))].sort((a, b) => a - b), [LINGER_MS, LOOKUP_TIMEOUT_MS]);
});

test('reports are passed on only about the video that is loaded, checked', () => {
  const r = rig();
  r.host.player.cue(RICK, 0);
  r.pageReady();
  r.report({ type: 'cued', video: RICK, anything: 'else' });
  r.report({ type: 'state', video: RICK, state: 'playing', positionS: 30.5 });
  r.report({ type: 'state', video: RICK, state: 'buffering' });
  r.report({ type: 'time', video: RICK, state: 'playing', positionS: 31.0004 });
  r.report({ type: 'error', video: RICK, code: 150 });
  assert.deepEqual(r.events, [
    { type: 'cued', video: RICK },
    { type: 'state', video: RICK, state: 'playing', positionMs: 30500 },
    { type: 'state', video: RICK, state: 'buffering' },
    { type: 'time', video: RICK, state: 'playing', positionMs: 31000 },
    { type: 'error', video: RICK, reason: REASON.NOT_ALLOWED },
  ]);
  const before = r.events.length;
  for (const event of [
    null,
    'text',
    { type: 'state', video: DEMO, state: 'playing', positionS: 1 },
    { type: 'state', state: 'playing', positionS: 1 },
    { type: 'state', video: RICK, state: 'exploding', positionS: 1 },
    { type: 'time', video: RICK, state: 'playing' },
    { type: 'time', video: RICK, state: 'playing', positionS: -3 },
    { type: 'time', video: RICK, state: 'playing', positionS: 'soon' },
    { type: 'time', video: RICK, state: 'playing', positionS: Infinity },
    { type: 'minimized', video: RICK },
    { type: 'closed', video: RICK },
    { type: 'explode', video: RICK },
  ]) {
    r.report(event);
  }
  r.host.receive(null);
  r.host.receive({ kind: 'nonsense' });
  assert.equal(r.events.length, before, 'none of these reach the programme');
  // Once it is cleared, late reports about it are dropped too.
  r.host.player.clear();
  r.report({ type: 'time', video: RICK, state: 'playing', positionS: 40 });
  assert.equal(r.events.length, before);
});

test('YouTube\'s error numbers become the reasons the addon knows', () => {
  assert.equal(reasonOf(100), REASON.NOT_FOUND, 'gone or private');
  assert.equal(reasonOf(2), REASON.NOT_FOUND, 'no such video');
  assert.equal(reasonOf(101), REASON.NOT_ALLOWED);
  assert.equal(reasonOf(150), REASON.NOT_ALLOWED);
  assert.equal(reasonOf('offline'), REASON.OFFLINE, 'YouTube\'s script could not be fetched');
  assert.equal(reasonOf(5), REASON.NO_START);
  assert.equal(reasonOf(153), REASON.NO_START);
  assert.equal(reasonOf('anything'), REASON.NO_START);
  assert.equal(reasonOf(undefined), REASON.NO_START);
});

test('minimised by the listener, the window is left alone: nothing is paused, nothing restores it, a cue and a lookup still work', async () => {
  const r = rig();
  r.host.player.cue(RICK, 0);
  r.pageReady();
  const before = r.calls.length;
  r.host.windowEvent('minimized');
  assert.equal(r.calls.length, before, 'nothing is done to the window, and nothing is said to its page: no pause');
  assert.deepEqual(r.events, [], 'and the programme is not told: the video plays on');
  // The programme goes on as if nothing had happened.
  r.report({ type: 'time', video: RICK, state: 'playing', positionS: 12 });
  r.host.player.seekTo(15000);
  r.host.player.cue(DEMO, 0);
  const length = r.host.lengthOf(RICK);
  r.host.receive({ kind: 'lookup', id: 1, durationS: 214 });
  assert.deepEqual(await length, { ok: true, durationS: 214 });
  assert.deepEqual(r.calls.slice(before), [
    ['send', { op: 'seek', atS: 15 }],
    ['send', { op: 'cue', video: DEMO, startS: 0 }],
    ['send', { op: 'lookup', id: 1, video: RICK }],
  ], 'commands for the page, and nothing for the window: it stays minimised');
  assert.deepEqual(r.events, [{ type: 'time', video: RICK, state: 'playing', positionMs: 12000 }]);
  r.host.windowEvent('restored');
  assert.equal(r.calls.length, before + 3);
  assert.equal(r.events.length, 1);
});

test('closed by the listener: everything asked of the window is void, and the next video opens it again', async () => {
  const r = rig();
  r.host.player.cue(RICK, 0);
  r.pageReady();
  const length = r.host.lengthOf(DEMO);
  r.host.windowEvent('closed');
  assert.deepEqual(r.events, [{ type: 'closed' }]);
  assert.deepEqual(await length, { ok: false, reason: 'closed' });
  assert.equal(r.count('close'), 0, 'the app did not close it, and does not try to');
  const before = r.calls.length;
  r.host.player.pause();
  r.host.player.clear(); // the programme lets go of the video that failed
  r.report({ type: 'time', video: RICK, state: 'playing', positionS: 9 });
  r.fire();
  assert.equal(r.calls.length, before, 'nothing is said, shown or closed for the video that was in it');
  assert.equal(r.events.length, 1);
  r.host.player.cue(DEMO, 0);
  assert.deepEqual(r.calls.slice(before), [['open', false]], 'the next video opens the window again, shown');
  r.pageReady();
  assert.deepEqual(r.sent().pop(), { op: 'cue', video: DEMO, startS: 0 });
});

test('the app remembers that the listener had the window minimised: the next one is made minimised', async () => {
  const r = rig();
  r.host.player.cue(RICK, 0);
  r.pageReady();
  r.host.windowEvent('minimized');
  r.host.player.clear();
  r.fire(LINGER_MS);
  assert.equal(r.count('close'), 1, 'closed by the app: nothing is loaded');
  // The next video: the window is made as the listener last had it.
  r.host.player.cue(DEMO, 0);
  assert.deepEqual(r.calls.slice(-1), [['open', true]]);
  r.host.windowEvent('minimized'); // the new window saying it is minimised changes nothing
  r.pageReady();
  assert.deepEqual(r.sent().pop(), { op: 'cue', video: DEMO, startS: 0 }, 'and the video is cued in it all the same');
  r.host.player.clear();
  r.fire(LINGER_MS);
  // And the one after that, for a lookup: still remembered.
  const length = r.host.lengthOf(RICK);
  assert.deepEqual(r.calls.slice(-1), [['open', true]]);
  r.pageReady();
  r.host.receive({ kind: 'lookup', id: r.host.lastRequest, durationS: 214 });
  assert.deepEqual(await length, { ok: true, durationS: 214 }, 'a lookup works in a window made minimised');
  assert.equal(r.count('open'), 3);
  assert.deepEqual(r.events, [], 'none of it is the programme\'s business');
});

test('restoring the window is remembered too: the next one is shown', () => {
  const r = rig();
  r.host.player.cue(RICK, 0);
  r.pageReady();
  r.host.windowEvent('minimized');
  r.host.player.clear();
  r.fire(LINGER_MS);
  r.host.player.cue(DEMO, 0);
  assert.deepEqual(r.calls.slice(-1), [['open', true]]);
  r.pageReady();
  r.host.windowEvent('restored'); // the listener brings it back
  r.host.player.clear();
  r.fire(LINGER_MS);
  r.host.player.cue(RICK, 0);
  assert.deepEqual(r.calls.slice(-1), [['open', false]]);
});

test('closed is not minimised: after the listener closes a minimised window, the next one is shown', () => {
  const r = rig();
  r.host.player.cue(RICK, 0);
  r.pageReady();
  r.host.windowEvent('minimized');
  r.host.windowEvent('closed'); // from the taskbar
  assert.deepEqual(r.events, [{ type: 'closed' }]);
  r.host.player.cue(DEMO, 0);
  assert.deepEqual(r.calls.slice(-1), [['open', false]]);
  // What is said about a window that is not there is not remembered either.
  r.host.player.clear();
  r.fire(LINGER_MS);
  r.host.windowEvent('minimized');
  r.host.player.cue(RICK, 0);
  assert.deepEqual(r.calls.slice(-1), [['open', false]]);
});

test('a page that crashed is told everything again, and what was looked up is answered', async () => {
  const r = rig();
  r.host.onEvent = (event) => {
    r.events.push(event);
    if (event.type === 'reset') {
      r.host.player.cue(RICK, 42000); // as the programme does
    }
  };
  r.host.player.cue(RICK, 0);
  r.pageReady();
  const length = r.host.lengthOf(DEMO);
  const before = r.sent().length;
  r.host.windowEvent('gone');
  assert.deepEqual(await length, { ok: false, reason: 'closed' });
  assert.deepEqual(r.events, [{ type: 'reset' }]);
  assert.equal(r.sent().length, before, 'the page is not ready yet');
  r.pageReady();
  assert.deepEqual(r.sent().slice(before), [{ op: 'cue', video: RICK, startS: 42 }]);
  assert.equal(r.count('close'), 0);
});
