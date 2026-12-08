'use strict';

// The app keeping itself up to date, with a stand-in for electron-updater.

const test = require('node:test');
const assert = require('node:assert/strict');
const { EventEmitter } = require('node:events');
const { Updates, FIRST_CHECK_MS, CHECK_EVERY_MS, QUIET_CHECK_MS, QUIET_BEFORE_INSTALL_MS } = require('../src/main/updates');

function fakeUpdater() {
  const updater = new EventEmitter();
  updater.checks = 0;
  updater.installs = [];
  updater.checkForUpdates = async () => {
    updater.checks++;
  };
  updater.quitAndInstall = (...args) => updater.installs.push(args);
  return updater;
}

/** Timers moved by hand. */
function timers() {
  let now = 0;
  const pending = [];
  return {
    now: () => now,
    setTimeout: (fn, ms) => pending.push({ fn, at: now + ms, every: 0 }),
    setInterval: (fn, ms) => pending.push({ fn, at: now + ms, every: ms }),
    advance(ms) {
      const end = now + ms;
      for (;;) {
        const next = pending.filter((timer) => timer.at <= end).sort((a, b) => a.at - b.at)[0];
        if (!next) {
          break;
        }
        now = next.at;
        if (next.every) {
          next.at += next.every;
        } else {
          pending.splice(pending.indexOf(next), 1);
        }
        next.fn();
      }
      now = end;
    },
  };
}

test('is off without an updater (a development copy)', async () => {
  const updates = new Updates({ updater: null });
  updates.start();
  await updates.check();
  assert.equal(updates.state.status, 'off');
  assert.equal(updates.installNow(), false);
});

test('checks soon after the start, then every 15 minutes', () => {
  assert.equal(CHECK_EVERY_MS, 15 * 60 * 1000);
  const updater = fakeUpdater();
  const clock = timers();
  const updates = new Updates({ updater, ...clock });
  assert.equal(updater.autoDownload, true);
  assert.equal(updater.autoInstallOnAppQuit, true);
  assert.equal(updater.allowPrerelease, false);
  updates.start();
  clock.advance(FIRST_CHECK_MS - 1);
  assert.equal(updater.checks, 0);
  clock.advance(1);
  assert.equal(updater.checks, 1);
  updater.emit('update-not-available', {});
  clock.advance(CHECK_EVERY_MS);
  assert.equal(updater.checks, 2);
});

test('follows a download through to "ready", and installs on request', () => {
  const updater = fakeUpdater();
  const seen = [];
  const updates = new Updates({ updater, onChange: (state) => seen.push(state.status) });
  updater.emit('checking-for-update');
  updater.emit('update-available', { version: '0.3.1' });
  updater.emit('download-progress', { percent: 41.6 });
  assert.deepEqual({ ...updates.state }, { status: 'downloading', version: '0.3.1', percent: 42, error: '' });
  updater.emit('update-downloaded', { version: '0.3.1' });
  assert.equal(updates.state.status, 'ready');
  assert.deepEqual(seen, ['checking', 'downloading', 'downloading', 'ready']);
  assert.equal(updates.installNow(), true);
  assert.deepEqual(updater.installs, [[true, true]], 'silently, and starts the app again');
});

test('a failed check is reported, and does not lose a downloaded update', async () => {
  const updater = fakeUpdater();
  const updates = new Updates({ updater });
  updater.emit('error', new Error('offline'));
  assert.deepEqual([updates.state.status, updates.state.error], ['failed', 'offline']);
  updater.checkForUpdates = async () => {
    throw new Error('still offline');
  };
  await updates.check();
  assert.equal(updates.state.error, 'still offline');
  updater.emit('update-downloaded', { version: '0.3.1' });
  updater.emit('error', new Error('offline again'));
  assert.equal(updates.state.status, 'ready');
});

test('installs by itself only after the game has been quiet for ten minutes', () => {
  const updater = fakeUpdater();
  const clock = timers();
  let busy = true;
  const updates = new Updates({ updater, isBusy: () => busy, ...clock });
  updates.start();
  updater.emit('update-downloaded', { version: '0.3.1' });
  clock.advance(QUIET_BEFORE_INSTALL_MS * 3);
  assert.equal(updater.installs.length, 0, 'not while the game is connected or music plays');
  busy = false;
  clock.advance(QUIET_BEFORE_INSTALL_MS - QUIET_CHECK_MS);
  busy = true;
  clock.advance(QUIET_CHECK_MS);
  busy = false;
  clock.advance(QUIET_BEFORE_INSTALL_MS - QUIET_CHECK_MS);
  assert.equal(updater.installs.length, 0, 'the quiet time starts again after the game was back');
  clock.advance(QUIET_CHECK_MS * 2);
  assert.equal(updater.installs.length, 1);
});
