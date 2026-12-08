'use strict';

// The whole app side, for real, against a stand-in addon that does what the
// game does with AddOns.txt: the Bridge on a temporary game folder, the
// Controller, the Programme with recording decks, and a fake player window
// for looking up links.

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const { Bridge } = require('../src/main/bridge');
const { Controller } = require('../src/main/controller');
const { Programme } = require('../src/main/programme');
const { encodeUp, PLAYER, LIST, parseItemsBody } = require('../src/main/messages');
const { tempDir, removeDir, makeGame, FakeAddon, until, sids } = require('./support');

const monotonic = () => Number(process.hrtime.bigint() / 1000000n);

function recordingDeck() {
  const deck = { calls: [], trackId: 0 };
  for (const name of ['load', 'play', 'pause', 'seekTo', 'setVolume']) {
    deck[name] = (value) => {
      deck.calls.push([name, value]);
      if (name === 'load') {
        deck.trackId = value;
      }
    };
  }
  return deck;
}

async function rig(options = {}) {
  const root = tempDir('e2e');
  const game = makeGame(root);
  const decks = [recordingDeck(), recordingDeck()];
  let controller;
  const programme = new Programme({
    decks,
    realmNow: () => controller.realmNow(),
    localNow: monotonic,
    onStatus: (status) => controller.onPlayerStatus(status),
  });
  const resolved = [];
  const resolver = {
    async resolve(url, kind) {
      resolved.push([url, kind]);
      if (url.endsWith('/favorites')) {
        return { ok: true, kind, title: '', tracks: [{ id: 41, durationMs: 90000, title: 'Liked', artist: 'Other', permalink: 'https://soundcloud.com/other/liked' }] };
      }
      if (kind === 'playlist') {
        // SoundCloud's player never says what a playlist is called: '' as in the app.
        const title = options.playlistTitle === undefined ? 'Night' : options.playlistTitle;
        return { ok: true, kind, title, tracks: [{ id: 1, durationMs: 60000, title: 'One', artist: 'A' }] };
      }
      return { ok: true, kind, track: { id: 293, durationMs: 213000, title: 'Flickermood', artist: 'Forss', permalink: 'https://soundcloud.com/forss/flickermood' } };
    },
  };
  const opened = [];
  const auth = options.auth || { signedIn: false, configured: false };
  const api = options.api || {};
  controller = new Controller({ programme, resolver, auth, api, fetch: options.fetch, openExternal: (url) => opened.push(url), version: '0.1.0', localNow: monotonic });
  const bridge = new Bridge({ gameDir: root, hello: () => controller.hello(), now: monotonic, pollMs: 50, random: sids(200, 201, 202, 203) });
  controller.attach(bridge);
  const addon = new FakeAddon(game, { now: monotonic, sid: 7 });
  const step = async () => {
    addon.pump();
    await bridge.settle();
  };
  await bridge.start();
  return { root, game, bridge, controller, programme, decks, addon, step, resolved, opened, done: async () => { await bridge.stop(); removeDir(root); } };
}

test('they meet, greet each other, and the app learns the realm time', async () => {
  const r = await rig();
  try {
    assert.ok(await until(() => r.addon.messages('HELLO').length === 1, r.step), 'the addon got the app\'s hello');
    assert.ok(await until(() => r.bridge.active !== null, r.step), 'the link is live and played');
    assert.equal(r.bridge.active.addonVersion, '0.2.0');
    const realm = Date.now();
    r.addon.send(encodeUp.ping({ calibrated: true, realmMs: realm }));
    assert.ok(await until(() => r.controller.realmNow() !== null, r.step));
    assert.ok(Math.abs(r.controller.realmNow() - Date.now()) < 1000, 'the realm clock is about right');
    assert.ok(await until(() => r.addon.messages('ACCOUNT').length >= 1, r.step), 'the account was said');
    assert.ok(await until(() => r.addon.messages('STATUS').length >= 1, r.step), 'and the status of the player');
    const text = fs.readFileSync(r.game.stateFile, 'latin1');
    assert.ok(text.includes('AtlasLootClassic: enabled') && text.includes('Questie: disabled'), 'other addons are untouched');
  } finally {
    await r.done();
  }
});

test('a STATE makes the right deck load and play at the right spot', async () => {
  const r = await rig();
  try {
    await until(() => r.bridge.active !== null, r.step);
    const realm = Date.now();
    r.addon.send(encodeUp.ping({ calibrated: true, realmMs: realm }));
    await until(() => r.controller.realmNow() !== null, r.step);
    const startAtMs = Math.floor(r.controller.realmNow()) - 30000; // began half a minute ago
    r.addon.send(encodeUp.state({ current: { track: 293, startAtMs, durationS: 213, offsetS: 0 }, next: null, muted: false, volume: 80 }));
    assert.ok(await until(() => r.decks[0].calls.some(([name]) => name === 'load'), r.step));
    assert.deepEqual(r.decks[0].calls[0], ['load', 293]);
    r.programme.deckEvent(0, { type: 'ready', trackId: 293, durationMs: 213000 });
    assert.ok(r.decks[0].calls.some(([name]) => name === 'play'));
    r.programme.deckEvent(0, { type: 'play', trackId: 293 });
    const seek = r.decks[0].calls.find(([name]) => name === 'seekTo');
    assert.ok(seek && Math.abs(seek[1] - 30000) < 1500, `seeks to about half a minute in, got ${seek && seek[1]}`);
    r.programme.deckEvent(0, { type: 'progress', trackId: 293, positionMs: 30500 });
    assert.ok(await until(() => r.addon.messages('STATUS').some((status) => status.player === PLAYER.PLAYING && status.track === 293), r.step));
    // Silence: the deck is let go.
    r.addon.send(encodeUp.state({ current: null, next: null, muted: false, volume: 80 }));
    assert.ok(await until(() => r.decks[0].calls.some(([name]) => name === 'pause'), r.step));
  } finally {
    await r.done();
  }
});

test('a pasted link comes back described, a playlist with its tracks, and OPEN shows the page', async () => {
  const r = await rig();
  try {
    await until(() => r.bridge.active !== null, r.step);
    r.addon.send(encodeUp.resolve({ req: 5, url: 'https://soundcloud.com/forss/flickermood?si=x' }));
    assert.ok(await until(() => r.addon.messages('RESOLVED').length === 1, r.step));
    const answer = r.addon.messages('RESOLVED')[0];
    assert.equal(answer.req, 5);
    assert.equal(answer.track, 293);
    assert.equal(answer.durationS, 213);
    assert.equal(answer.title, 'Flickermood');
    assert.deepEqual(r.resolved[0], ['https://soundcloud.com/forss/flickermood', 'track']);

    r.addon.send(encodeUp.resolve({ req: 6, url: 'soundcloud.com/a/sets/night' }));
    assert.ok(await until(() => r.addon.messages('ITEMS').length >= 1, r.step));
    assert.equal(r.addon.messages('RESOLVED')[1].status, 1);

    r.addon.send(encodeUp.open({ track: 293 }));
    assert.ok(await until(() => r.opened.length === 1, r.step));
    assert.equal(r.opened[0], 'https://soundcloud.com/forss/flickermood');
    r.addon.send(encodeUp.open({ track: 999 }));
    r.addon.send(encodeUp.resolve({ req: 7, url: 'https://evil.example/x' }));
    assert.ok(await until(() => r.addon.messages('RESOLVED').length === 3, r.step));
    assert.equal(r.addon.messages('RESOLVED')[2].status, 3, 'not a SoundCloud link');
    assert.equal(r.opened.length, 1, 'nothing the app did not learn itself is ever opened');
  } finally {
    await r.done();
  }
});

test('a long list goes the bulk way through the inbox file', async () => {
  const items = [];
  for (let index = 1; index <= 300; index++) {
    items.push({ kind: 'track', id: 1000 + index, durationS: 100 + index, access: 0, title: `Song number ${index}`, artist: 'Somebody' });
  }
  const r = await rig({ auth: { signedIn: true, configured: true }, api: { likedTracks: async () => items } });
  try {
    await until(() => r.bridge.active !== null, r.step);
    r.addon.send(encodeUp.list({ req: 9, kind: LIST.LIKES }));
    assert.ok(await until(() => r.addon.messages('ITEMS').length >= 1, r.step, 8000));
    const list = r.addon.messages('ITEMS')[0];
    assert.equal(list.req, 9);
    assert.equal(list.status, 0);
    const parsed = parseItemsBody(list.body);
    assert.equal(parsed.length, 300);
    assert.equal(parsed[299].title, 'Song number 300');
    assert.equal(r.addon.slotsLeft, 127, 'one slot helper was used');
    assert.ok(fs.readFileSync(r.game.inboxFile, 'latin1').includes('receive(1, '));
  } finally {
    await r.done();
  }
});

test('the game saving over the app\'s write loses nothing', async () => {
  const r = await rig();
  try {
    await until(() => r.bridge.active !== null, r.step);
    r.addon.send(encodeUp.resolve({ req: 1, url: 'https://soundcloud.com/forss/flickermood' }));
    // The addon keeps its old copy of the list and saves it over the app's writes, again and again.
    for (let round = 0; round < 5; round++) {
      r.addon.save();
      await new Promise((resolve) => setTimeout(resolve, 30));
    }
    assert.ok(await until(() => r.addon.messages('RESOLVED').length === 1, r.step, 8000));
  } finally {
    await r.done();
  }
});

test('an interface reload is a new session: greeted again, and the music is left alone until it says otherwise', async () => {
  const r = await rig();
  try {
    await until(() => r.bridge.active !== null, r.step);
    r.addon.close();
    await r.bridge.settle();
    r.addon.reload(9);
    assert.ok(await until(() => r.addon.messages('HELLO').length === 1, r.step), 'the new session is greeted');
    assert.equal(r.bridge.active && r.bridge.active.file, r.game.stateFile);
  } finally {
    await r.done();
  }
});

const oembed = (body, ok = true) => async () => ({ ok, json: async () => body });

test('a profile link brings back what that person liked: by the player when signed out', async () => {
  const r = await rig({ fetch: oembed({ author_name: 'Forss', html: '<iframe width="100%" src="https://w.soundcloud.com/player/?url=https%3A%2F%2Fapi.soundcloud.com%2Fusers%2F183"></iframe>' }) });
  try {
    await until(() => r.bridge.active !== null, r.step);
    r.addon.send(encodeUp.resolve({ req: 3, url: 'https://soundcloud.com/forss' }));
    assert.ok(await until(() => r.addon.messages('ITEMS').length >= 1, r.step));
    const answer = r.addon.messages('RESOLVED')[0];
    assert.deepEqual([answer.req, answer.status, answer.title, answer.track], [3, 6, 'Forss', 183], 'with the person\'s number');
    assert.deepEqual(r.resolved[0], ['https://api.soundcloud.com/users/183/favorites', 'playlist']);
    const items = parseItemsBody(r.addon.messages('ITEMS')[0].body);
    assert.deepEqual(items.map((item) => [item.id, item.title]), [[41, 'Liked']]);
  } finally {
    await r.done();
  }
});

test('a profile link brings back what that person liked: by the API when signed in', async () => {
  const api = {
    userLikes: async (url) => {
      assert.equal(url, 'https://soundcloud.com/forss');
      return { id: 183, name: 'Forss', items: [{ kind: 'track', id: 51, durationS: 100, access: 0, title: 'From the API', artist: 'A', permalink: '' }] };
    },
  };
  const r = await rig({ auth: { signedIn: true, configured: true }, api });
  try {
    await until(() => r.bridge.active !== null, r.step);
    r.addon.send(encodeUp.resolve({ req: 4, url: 'https://soundcloud.com/forss/likes' }));
    assert.ok(await until(() => r.addon.messages('ITEMS').length >= 1, r.step));
    assert.equal(r.addon.messages('RESOLVED')[0].status, 6);
    assert.equal(r.addon.messages('RESOLVED')[0].track, 183);
    assert.deepEqual(parseItemsBody(r.addon.messages('ITEMS')[0].body).map((item) => item.id), [51]);
    assert.equal(r.resolved.length, 0, 'the player was not needed');
  } finally {
    await r.done();
  }
});

test('a playlist link comes back with the name and number SoundCloud gives it', async () => {
  // What SoundCloud's embed service said about a real playlist.
  const r = await rig({
    playlistTitle: '',
    fetch: oembed({
      title: '4 INSTA PPL ❤️ by CHAKA',
      author_name: 'CHAKA',
      html: '<iframe width="100%" height="450" scrolling="no" frameborder="no" allow="autoplay; encrypted-media" src="https://w.soundcloud.com/player/?visual=true&url=https%3A%2F%2Fapi.soundcloud.com%2Fplaylists%2F2320761813&show_artwork=true"></iframe>',
    }),
  });
  try {
    await until(() => r.bridge.active !== null, r.step);
    r.addon.send(encodeUp.resolve({ req: 8, url: 'https://soundcloud.com/user-379305345/sets/4-insta-ppl?si=x' }));
    assert.ok(await until(() => r.addon.messages('ITEMS').length >= 1, r.step));
    const answer = r.addon.messages('RESOLVED')[0];
    assert.deepEqual([answer.status, answer.title, answer.track], [1, '4 INSTA PPL ❤️', 2320761813]);
  } finally {
    await r.done();
  }
});

test('a playlist SoundCloud says nothing about is named after its link', async () => {
  const r = await rig({ playlistTitle: '', fetch: oembed({}, false) });
  try {
    await until(() => r.bridge.active !== null, r.step);
    r.addon.send(encodeUp.resolve({ req: 9, url: 'https://soundcloud.com/user-379305345/sets/4-insta-ppl' }));
    assert.ok(await until(() => r.addon.messages('ITEMS').length >= 1, r.step));
    const answer = r.addon.messages('RESOLVED')[0];
    assert.deepEqual([answer.status, answer.title, answer.track], [1, '4 insta ppl', 0]);
  } finally {
    await r.done();
  }
});

test('a profile nobody is behind is "not found"', async () => {
  const r = await rig({ fetch: oembed({}, false) });
  try {
    await until(() => r.bridge.active !== null, r.step);
    r.addon.send(encodeUp.resolve({ req: 5, url: 'https://soundcloud.com/nobody-here' }));
    assert.ok(await until(() => r.addon.messages('RESOLVED').length === 1, r.step));
    assert.equal(r.addon.messages('RESOLVED')[0].status, 2);
  } finally {
    await r.done();
  }
});
