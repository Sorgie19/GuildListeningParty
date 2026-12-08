'use strict';

// The app keeping itself up to date, with a stand-in for electron-updater.

const test = require('node:test');
const assert = require('node:assert/strict');
const { EventEmitter } = require('node:events');
const { Updates, FIRST_CHECK_MS, CHECK_EVERY_MS, INSTALL_DELAY_MS } = require('../src/main/updates');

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

test('follows a download through, and installs it by itself a moment later', () => {
  const updater = fakeUpdater();
  const clock = timers();
  const seen = [];
  let prepared = 0;
  const updates = new Updates({
    updater,
    onChange: (state) => seen.push(state.status),
    beforeInstall: () => prepared++,
    ...clock,
  });
  updater.emit('checking-for-update');
  updater.emit('update-available', { version: '0.3.1' });
  updater.emit('download-progress', { percent: 41.6 });
  assert.deepEqual({ ...updates.state }, { status: 'downloading', version: '0.3.1', percent: 42, error: '' });
  updater.emit('update-downloaded', { version: '0.3.1' });
  assert.equal(updates.state.status, 'ready');
  assert.deepEqual(seen, ['checking', 'downloading', 'downloading', 'ready']);
  clock.advance(INSTALL_DELAY_MS - 1);
  assert.equal(updater.installs.length, 0, 'the window says so first');
  clock.advance(1);
  assert.deepEqual(updater.installs, [[true, true]], 'silently, and starts the app again');
  assert.equal(prepared, 1, 'the app is told first, so its windows close');
  assert.equal(updates.installNow(), false, 'once only');
  assert.equal(updater.installs.length, 1);
});

test('installs at once whatever the app is doing: nothing waits for the game or the music', () => {
  const updater = fakeUpdater();
  const clock = timers();
  const updates = new Updates({ updater, ...clock });
  updates.start();
  clock.advance(FIRST_CHECK_MS);
  updater.emit('update-downloaded', { version: '0.4.3' });
  clock.advance(INSTALL_DELAY_MS);
  assert.equal(updater.installs.length, 1);
});

test('a failed check is reported, and does not lose a downloaded update', async () => {
  const updater = fakeUpdater();
  const clock = timers();
  const updates = new Updates({ updater, ...clock });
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
  clock.advance(INSTALL_DELAY_MS);
  assert.equal(updater.installs.length, 1, 'and still installs it');
});
