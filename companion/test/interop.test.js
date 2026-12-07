'use strict';

// The two real implementations of docs/BRIDGE.md against each other: the
// addon's Lua (run in the mocked game client by tests/interop/driver.lua,
// reading and writing a real AddOns.txt and running a real Inbox.lua) and
// this app's bridge, controller and programme. Skipped when the repository's
// Lua 5.1 is not installed (scripts/setup-dev.ps1 puts it in .tools).

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { spawn } = require('node:child_process');
const { Bridge } = require('../src/main/bridge');
const { Controller } = require('../src/main/controller');
const { Programme } = require('../src/main/programme');
const { tempDir, removeDir, makeGame } = require('./support');

const REPO = path.join(__dirname, '..', '..');
const LUA = path.join(REPO, '.tools', 'lua', process.platform === 'win32' ? 'lua5.1.exe' : 'lua5.1');
const DRIVER = path.join(REPO, 'tests', 'interop', 'driver.lua');
const monotonic = () => Number(process.hrtime.bigint() / 1000000n);

/** The game, running the addon, driven one command at a time. */
function startGame(game) {
  const child = spawn(LUA, [DRIVER, REPO, game.stateFile, game.inboxFile], { cwd: REPO });
  let buffer = '';
  let lines = [];
  let waiting = null;
  child.stdout.setEncoding('latin1');
  child.stdout.on('data', (chunk) => {
    buffer += chunk;
    let end;
    while ((end = buffer.indexOf('\n')) >= 0) {
      const line = buffer.slice(0, end).replace(/\r$/, '');
      buffer = buffer.slice(end + 1);
      if (line === 'END') {
        const done = waiting;
        const output = lines;
        waiting = null;
        lines = [];
        if (done) {
          done(output);
        }
      } else {
        lines.push(line);
      }
    }
  });
  let stderr = '';
  child.stderr.on('data', (chunk) => {
    stderr += chunk;
  });
  const ready = new Promise((resolve) => {
    waiting = resolve;
  });
  return {
    ready,
    stderr: () => stderr,
    send(command) {
      return new Promise((resolve) => {
        waiting = resolve;
        child.stdin.write(`${command}\n`);
      });
    },
    async quit() {
      child.stdin.end('quit\n');
      await new Promise((resolve) => child.on('exit', resolve));
    },
  };
}

function recordingDeck() {
  const deck = { calls: [] };
  for (const name of ['load', 'play', 'pause', 'seekTo', 'setVolume']) {
    deck[name] = (value) => deck.calls.push([name, value]);
  }
  return deck;
}

test('the addon and the app, both real, through a real file', { skip: !fs.existsSync(LUA) && 'Lua 5.1 is not installed in .tools' }, async () => {
  const root = tempDir('interop');
  const game = makeGame(root);
  const lua = startGame(game);
  let bridge;
  try {
    await lua.ready;
    const decks = [recordingDeck(), recordingDeck()];
    let controller;
    const programme = new Programme({
      decks,
      realmNow: () => controller.realmNow(),
      localNow: monotonic,
      onStatus: (status) => controller.onPlayerStatus(status),
    });
    const resolver = {
      resolve: async () => ({
        ok: true,
        kind: 'track',
        track: { id: 293, durationMs: 213000, title: 'Flickermood', artist: 'Forss', permalink: 'https://soundcloud.com/forss/flickermood' },
      }),
    };
    const likes = [];
    for (let index = 1; index <= 120; index++) {
      likes.push({ kind: 'track', id: 5000 + index, durationS: 200, access: 0, title: `Liked song ${index}`, artist: 'Someone' });
    }
    const auth = { signedIn: true, configured: true };
    const api = { me: async () => ({ username: 'Sorgie' }), likedTracks: async () => likes };
    controller = new Controller({ programme, resolver, auth, api, version: '0.1.0', localNow: monotonic });
    bridge = new Bridge({ gameDir: root, hello: () => controller.hello(), now: monotonic, pollMs: 1000000 });
    controller.attach(bridge);
    await bridge.start();

    // Lockstep: a tenth of a second of game, then the app looks at the file.
    const run = async (seconds) => {
      const out = [];
      for (let elapsed = 0; elapsed < seconds; elapsed += 0.1) {
        out.push(...(await lua.send('step 0.1')));
        bridge.kick(game.stateFile);
        await bridge.settle();
      }
      return out;
    };
    const waitFor = async (prefix, seconds) => {
      const out = await run(seconds);
      return out.find((line) => line.startsWith(prefix));
    };

    await run(5);
    let view = (await lua.send('view'))[0];
    assert.match(view, /^VIEW ready 0\.1\.0 /, `the addon sees the app: ${view}`);
    assert.ok(bridge.active, 'the app sees the addon');
    assert.equal(bridge.active.addonVersion, '0.1.0');
    assert.ok(controller.realmNow() !== null, 'the app learned the realm time');

    // The account the app reports reaches the addon.
    await controller.accountChanged();
    await run(2);
    view = (await lua.send('view'))[0];
    assert.match(view, /^VIEW ready 0\.1\.0 true Sorgie /, view);

    // A pasted link: through the app and back.
    await lua.send('resolve https://soundcloud.com/forss/flickermood');
    const resolved = await waitFor('RESOLVED', 3);
    assert.equal(resolved, 'RESOLVED track 293 213 Flickermood');

    // On air with a SoundCloud track: the app gets the programme the addon announced.
    await lua.send('onair');
    await run(5);
    assert.match((await lua.send('save 293 213 Flickermood'))[0], /^SAVED 1000000000293$/);
    const played = (await lua.send('play 293'))[0].split(' ');
    assert.equal(played[1], 'true', played.join(' '));
    const startAt = Number(played[3]);
    await run(2);
    const wanted = controller.bridge.active.data.state;
    const slot = wanted.next || wanted.current;
    assert.deepEqual(
      { track: slot.track, startAtMs: slot.startAtMs, durationS: slot.durationS, offsetS: slot.offsetS },
      { track: 293, startAtMs: startAt * 1000, durationS: 213, offsetS: 0 },
    );
    assert.deepEqual(decks[0].calls[0], ['load', 293], 'a deck loads it');

    // A long list: the bulk way, through the real Inbox.lua that the "game" runs.
    await lua.send('likes');
    const listed = await waitFor('LIKES', 6);
    assert.equal(listed, 'LIKES 120 Liked song 120');
    view = (await lua.send('view'))[0];
    assert.match(view, /slots=127 errors=0$/, view);
  } finally {
    if (bridge) {
      await bridge.stop();
    }
    await lua.quit();
    if (lua.stderr()) {
      console.error(lua.stderr());
    }
    removeDir(root);
  }
});
