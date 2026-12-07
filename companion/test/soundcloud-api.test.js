'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { SoundCloudApi, idOf, toTrack, toPlaylist } = require('../src/main/soundcloud-api');

const track = (n, extra = {}) => ({
  urn: `soundcloud:tracks:${n}`,
  title: `Track ${n}`,
  duration: 200500,
  access: 'playable',
  user: { username: 'Sorgie' },
  permalink_url: `https://soundcloud.com/sorgie/track-${n}`,
  ...extra,
});

function rig(routes) {
  let now = 5000000;
  const calls = [];
  const tokens = [];
  const fetchFn = async (url, init) => {
    calls.push({ url, init });
    const route = typeof routes === 'function' ? routes(url, calls.length) : routes[url];
    if (route instanceof Error) {
      throw route;
    }
    const answer = route || { status: 404, body: {} };
    return { ok: answer.status >= 200 && answer.status < 300, status: answer.status, json: async () => answer.body };
  };
  const seen = [];
  const api = new SoundCloudApi({
    fetch: fetchFn,
    getToken: async (options) => {
      tokens.push(options && options.force ? 'forced' : 'kept');
      return options && options.force ? 'token-2' : 'token-1';
    },
    now: () => now,
    onTrack: (item) => seen.push(item.id),
  });
  return { api, calls, tokens, seen, advance: (ms) => (now += ms) };
}

test('ids are the number at the end of a URN', () => {
  assert.equal(idOf({ urn: 'soundcloud:tracks:308946187' }), 308946187);
  assert.equal(idOf({ id: 293 }), 293);
  assert.equal(idOf({ urn: 'soundcloud:tracks:' }), null);
  assert.equal(idOf({}), null);
  assert.equal(idOf(null), null);
});

test('a track becomes a plain item: whole seconds, access as a number', () => {
  assert.deepEqual(toTrack(track(7)), {
    kind: 'track', id: 7, durationS: 201, access: 0, title: 'Track 7', artist: 'Sorgie', permalink: 'https://soundcloud.com/sorgie/track-7',
  });
  assert.equal(toTrack(track(7, { access: 'preview' })).access, 1);
  assert.equal(toTrack(track(7, { access: 'blocked' })).access, 2);
  assert.equal(toTrack({ track: track(8), liked_at: 'x' }).id, 8, 'a like that comes wrapped');
  assert.equal(toTrack(track(7, { duration: 0 })), null);
  assert.equal(toTrack({ title: 'no id', duration: 5 }), null);
  assert.equal(toTrack(null), null);
  assert.deepEqual(toTrack({ urn: 'soundcloud:tracks:9', duration: 1000 }), {
    kind: 'track', id: 9, durationS: 1, access: 0, title: '', artist: '', permalink: '',
  });
});

test('a playlist becomes a plain item', () => {
  assert.deepEqual(toPlaylist({ urn: 'soundcloud:playlists:1212781357', title: 'Late night', track_count: 12 }), {
    kind: 'playlist', id: 1212781357, trackCount: 12, title: 'Late night',
  });
  assert.equal(toPlaylist({ urn: 'soundcloud:playlists:5', tracks: [1, 2, 3] }).trackCount, 3);
  assert.equal(toPlaylist({}), null);
});

test('requests carry the OAuth header, and lists are followed page by page on the API host only', async () => {
  const first = 'https://api.soundcloud.com/me/tracks?linked_partitioning=true&limit=200';
  const second = 'https://api.soundcloud.com/me/tracks?cursor=abc&linked_partitioning=true';
  const { api, calls, seen } = rig({
    [first]: { status: 200, body: { collection: [track(1), track(2)], next_href: second } },
    [second]: { status: 200, body: { collection: [track(3)], next_href: 'https://evil.example/me/tracks?cursor=zzz' } },
  });
  const items = await api.myTracks();
  assert.deepEqual(items.map((item) => item.id), [1, 2, 3]);
  assert.deepEqual(calls.map((call) => call.url), [first, second], 'the page on another host was not asked for');
  assert.equal(calls[0].init.headers.authorization, 'OAuth token-1');
  assert.deepEqual(seen, [1, 2, 3]);
});

test('a list is cached for a while', async () => {
  const url = 'https://api.soundcloud.com/me/playlists?show_tracks=false&linked_partitioning=true&limit=200';
  const { api, calls, advance } = rig({ [url]: { status: 200, body: { collection: [{ urn: 'soundcloud:playlists:5', title: 'P', track_count: 2 }] } } });
  assert.equal((await api.myPlaylists()).length, 1);
  await api.myPlaylists();
  assert.equal(calls.length, 1);
  advance(3 * 60 * 1000);
  await api.myPlaylists();
  assert.equal(calls.length, 2);
  api.forget();
  await api.myPlaylists();
  assert.equal(calls.length, 3);
});

test('likes are cached for half an hour, and one copy of the app asks for them at most 40 times a day', async () => {
  const url = 'https://api.soundcloud.com/me/likes/tracks?linked_partitioning=true&limit=200';
  const { api, calls, advance } = rig({ [url]: { status: 200, body: { collection: [{ track: track(4), liked_at: '2026' }] } } });
  assert.deepEqual((await api.likedTracks()).map((item) => item.id), [4]);
  advance(10 * 60 * 1000);
  await api.likedTracks();
  assert.equal(calls.length, 1);
  for (let i = 0; i < 60; i++) {
    advance(31 * 60 * 1000);
    await api.likedTracks(); // past the limit the older list is served
  }
  const inLastDay = 40;
  assert.ok(calls.length <= 1 + 60);
  assert.ok(api.likeRequests.length <= inLastDay);
});

test('an expired token is refreshed once; a second refusal means signed out', async () => {
  const url = 'https://api.soundcloud.com/me';
  const once = rig((_url, count) => (count === 1 ? { status: 401, body: {} } : { status: 200, body: { username: 'Sorgie', urn: 'soundcloud:users:5' } }));
  assert.deepEqual(await once.api.me(), { username: 'Sorgie', id: 5 });
  assert.deepEqual(once.tokens, ['kept', 'forced']);
  assert.equal(once.calls[1].init.headers.authorization, 'OAuth token-2');
  const twice = rig({ [url]: { status: 401, body: {} } });
  await assert.rejects(twice.api.me(), { code: 'signedout' });
});

test('failures are told apart', async () => {
  const url = 'https://api.soundcloud.com/me';
  await assert.rejects(rig({ [url]: { status: 429, body: {} } }).api.me(), { code: 'rate' });
  await assert.rejects(rig({ [url]: { status: 500, body: {} } }).api.me(), { code: 'failed' });
  await assert.rejects(rig({ [url]: new Error('offline') }).api.me(), { code: 'network' });
});

test('the tracks of a playlist, a search, and the feed of people followed', async () => {
  const playlist = 'https://api.soundcloud.com/playlists/soundcloud:playlists:77?show_tracks=true';
  const search = 'https://api.soundcloud.com/tracks?q=deep+house&linked_partitioning=true&limit=50&access=playable%2Cpreview';
  const following = 'https://api.soundcloud.com/me/followings/tracks?linked_partitioning=true&limit=200';
  const { api } = rig({
    [playlist]: { status: 200, body: { urn: 'soundcloud:playlists:77', tracks: [track(1), { nonsense: true }, track(2)] } },
    [search]: { status: 200, body: { collection: [track(9, { access: 'preview' })] } },
    [following]: { status: 200, body: [track(5)] },
  });
  assert.deepEqual((await api.playlistTracks(77)).map((item) => item.id), [1, 2]);
  assert.deepEqual((await api.searchTracks('  deep house ')).map((item) => [item.id, item.access]), [[9, 1]]);
  assert.deepEqual(await api.searchTracks('   '), []);
  assert.deepEqual((await api.followingTracks()).map((item) => item.id), [5]);
  await assert.rejects(api.playlistTracks(0), { code: 'failed' });
});

test('a list stops at 500 entries', async () => {
  const page = (n) => `https://api.soundcloud.com/me/tracks?page=${n}`;
  const first = 'https://api.soundcloud.com/me/tracks?linked_partitioning=true&limit=200';
  const body = (from, next) => ({ collection: Array.from({ length: 200 }, (_, i) => track(from + i)), next_href: next });
  const { api, calls } = rig({
    [first]: { status: 200, body: body(1, page(2)) },
    [page(2)]: { status: 200, body: body(201, page(3)) },
    [page(3)]: { status: 200, body: body(401, page(4)) },
    [page(4)]: { status: 200, body: body(601, null) },
  });
  assert.equal((await api.myTracks()).length, 500);
  assert.equal(calls.length, 3);
});

test('somebody\'s likes: the profile link is resolved, then their liked tracks are listed', async () => {
  const resolve = 'https://api.soundcloud.com/resolve?url=https%3A%2F%2Fsoundcloud.com%2Fforss';
  const likes = 'https://api.soundcloud.com/users/soundcloud:users:183/likes/tracks?access=playable%2Cpreview%2Cblocked&linked_partitioning=true&limit=200';
  const { api, calls } = rig({
    [resolve]: { status: 200, body: { kind: 'user', urn: 'soundcloud:users:183', username: 'Forss' } },
    [likes]: { status: 200, body: { collection: [track(7), { track: track(8, { access: 'preview' }) }] } },
  });
  const result = await api.userLikes('https://soundcloud.com/forss');
  assert.equal(result.name, 'Forss');
  assert.deepEqual(result.items.map((item) => [item.id, item.access]), [[7, 0], [8, 1]]);
  assert.equal(calls[0].init.headers.authorization, 'OAuth token-1');
  assert.equal(api.likeRequests.length, 1, 'it counts against the daily budget');
});

test('a link that is not a person, or nobody there, is "not found"', async () => {
  const resolve = 'https://api.soundcloud.com/resolve?url=https%3A%2F%2Fsoundcloud.com%2Fforss';
  const track293 = rig({ [resolve]: { status: 200, body: { kind: 'track', urn: 'soundcloud:tracks:293' } } });
  await assert.rejects(track293.api.userLikes('https://soundcloud.com/forss'), { code: 'notfound' });
  const nobody = rig({});
  await assert.rejects(nobody.api.userLikes('https://soundcloud.com/forss'), { code: 'notfound' });
});
