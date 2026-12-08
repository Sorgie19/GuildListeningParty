'use strict';

// The app window's headline and checks.

const test = require('node:test');
const assert = require('node:assert/strict');
const { buildOverview } = require('../src/main/overview');

function facts(changes = {}) {
  return {
    gameDir: 'C:\\Games\\World of Warcraft\\_forever_',
    addon: { state: 'current', version: '0.3.0', bundledVersion: '0.3.0' },
    helpers: { installed: true },
    link: { connected: false },
    account: { available: true, signedIn: false },
    updates: { status: 'current' },
    appVersion: '0.3.0',
    playing: '',
    ...changes,
  };
}

const byId = (overview) => Object.fromEntries(overview.checks.map((check) => [check.id, check]));

test('lists the six checks in order', () => {
  const overview = buildOverview(facts());
  assert.deepEqual(
    overview.checks.map((check) => check.id),
    ['game', 'addon', 'helpers', 'link', 'soundcloud', 'app'],
  );
  assert.deepEqual(overview.headline, { text: 'Ready. Start WoW and type /glp.', tone: 'good' });
});

test('without the game folder, everything waits for it', () => {
  const overview = buildOverview(facts({ gameDir: '', helpers: { installed: false } }));
  const checks = byId(overview);
  assert.equal(overview.headline.tone, 'bad');
  assert.deepEqual(checks.game.action, { name: 'chooseGame', label: 'Choose folder' });
  assert.equal(checks.addon.tone, 'dim');
  assert.equal(checks.helpers.tone, 'dim');
});

test('the addon: installing, failed, missing, older, newer, a development copy', () => {
  const addon = (state) => byId(buildOverview(facts({ addon: { bundledVersion: '0.3.0', ...state } }))).addon;
  assert.equal(addon({ busy: true }).tone, 'busy');
  assert.deepEqual(addon({ error: 'a file is in use' }).action, { name: 'installAddon', label: 'Try again' });
  assert.match(addon({ error: 'a file is in use' }).detail, /a file is in use\. Exit WoW and try again\./);
  assert.deepEqual(addon({ state: 'missing' }).action, { name: 'installAddon', label: 'Install' });
  assert.equal(addon({ state: 'outdated', version: '0.2.0' }).detail, 'Version 0.2.0 is installed; 0.3.0 is ready.');
  assert.equal(addon({ state: 'current', version: '0.3.0', changed: 'updated' }).detail, 'Version 0.3.0 updated just now.');
  assert.equal(addon({ state: 'newer', version: '0.4.0' }).tone, 'good');
  assert.equal(addon({ state: 'newer', version: '0.4.0' }).action, null);
  assert.match(addon({ state: 'development', version: '0.3.0' }).detail, /development copy \(0\.3\.0\)/);
  const broken = buildOverview(facts({ addon: { state: 'missing', bundledVersion: '0.3.0' } }));
  assert.deepEqual(broken.headline, { text: 'Setup is not finished: see below.', tone: 'bad' });
});

test('after an install, asks for a full restart of the game until it runs the new addon', () => {
  const installed = { state: 'current', version: '0.3.0', bundledVersion: '0.3.0', changed: 'installed' };
  let overview = buildOverview(facts({ addon: installed }));
  assert.equal(overview.headline.tone, 'warn');
  assert.match(byId(overview).link.detail, /^Exit WoW completely and start it again/);

  overview = buildOverview(facts({ addon: installed, link: { connected: true, character: 'Adannim', addonVersion: '0.2.0' } }));
  assert.equal(overview.headline.text, 'Exit WoW completely and start it again to load the new addon.');
  assert.match(byId(overview).link.detail, /running version 0\.2\.0\. .*to load 0\.3\.0\./);

  overview = buildOverview(
    facts({ addon: installed, link: { connected: true, character: 'Adannim', addonVersion: '0.3.0' }, playing: 'Playing SoundCloud track 293.' }),
  );
  assert.deepEqual(overview.headline, { text: 'All set. Type /glp in the game.', tone: 'good' });
  assert.equal(byId(overview).link.detail, 'Connected to Adannim (addon 0.3.0). Playing SoundCloud track 293.');
});

test('a game running a newer addon than the folder holds is fine', () => {
  const overview = buildOverview(
    facts({ addon: { state: 'newer', version: '0.4.0', bundledVersion: '0.3.0' }, link: { connected: true, addonVersion: '0.4.0' } }),
  );
  assert.equal(overview.headline.tone, 'good');
});

test('SoundCloud: signed in, signed out, not set up', () => {
  const account = (value) => byId(buildOverview(facts({ account: value }))).soundcloud;
  assert.deepEqual(account({ available: true, signedIn: true, username: 'forss' }).action, { name: 'toggleSignIn', label: 'Sign out' });
  assert.equal(account({ available: true, signedIn: true, username: 'forss' }).detail, 'Signed in as forss.');
  assert.deepEqual(account({ available: true }).action, { name: 'toggleSignIn', label: 'Sign in' });
  assert.equal(account({ available: false }).action, null);
});

test('the app: up to date, downloading, ready, failed, a development copy', () => {
  const app = (updates) => byId(buildOverview(facts({ updates }))).app;
  assert.deepEqual(app({ status: 'current' }).action, { name: 'checkUpdates', label: 'Check now' });
  assert.equal(app({ status: 'downloading', version: '0.3.1', percent: 40 }).detail, 'Version 0.3.0. Downloading version 0.3.1 (40%)...');
  assert.equal(app({ status: 'ready', version: '0.3.1' }).detail, 'Version 0.3.1 downloaded. Restarting to install it...');
  assert.equal(app({ status: 'ready', version: '0.3.1' }).action, null, 'nothing to click: it restarts by itself');
  assert.deepEqual(app({ status: 'failed' }).action, { name: 'checkUpdates', label: 'Try again' });
  assert.equal(app({ status: 'off' }).action, null);
});
