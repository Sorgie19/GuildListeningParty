'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { classify, isSoundCloudPage, apiTrackUrl, widgetSrc, resolveShort } = require('../src/main/soundcloud-url');

test('tracks, playlists and short links are told apart, and rebuilt from what was checked', () => {
  assert.deepEqual(classify('https://soundcloud.com/forss/flickermood'), { ok: true, kind: 'track', url: 'https://soundcloud.com/forss/flickermood' });
  assert.deepEqual(classify(' https://www.soundcloud.com/forss/flickermood?si=abc&utm_source=clipboard#t=0:30 '), {
    ok: true, kind: 'track', url: 'https://soundcloud.com/forss/flickermood',
  });
  assert.deepEqual(classify('https://m.soundcloud.com/forss/sets/soulhack'), { ok: true, kind: 'playlist', url: 'https://soundcloud.com/forss/sets/soulhack' });
  assert.deepEqual(classify('https://on.soundcloud.com/AbC123xyz'), { ok: true, kind: 'short', url: 'https://on.soundcloud.com/AbC123xyz' });
  assert.deepEqual(classify('https://soundcloud.com/someone/private-mix/s-Tok3n'), { ok: true, kind: 'track', url: 'https://soundcloud.com/someone/private-mix/s-Tok3n' });
});

test('an address typed without https, or copied with http, is opened with https', () => {
  assert.equal(classify('soundcloud.com/forss/flickermood').url, 'https://soundcloud.com/forss/flickermood');
  assert.equal(classify('http://soundcloud.com/forss/flickermood').url, 'https://soundcloud.com/forss/flickermood');
});

test('anything that is not SoundCloud is refused', () => {
  const refused = [
    'https://example.com/forss/flickermood',
    'https://soundcloud.com.evil.example/forss/flickermood',
    'https://evil.example/?u=https://soundcloud.com/forss/flickermood',
    'https://user:pw@soundcloud.com/forss/flickermood',
    'https://soundcloud.com:8443/forss/flickermood',
    'https://api.soundcloud.com/tracks/293',
    'javascript:alert(1)',
    'file:///C:/Windows/win.ini',
    'ftp://soundcloud.com/forss/flickermood',
    'not a link at all',
    '',
    'x'.repeat(400),
    null,
  ];
  for (const text of refused) {
    assert.deepEqual(classify(text), { ok: false, reason: 'notsoundcloud' }, String(text));
  }
});

test('SoundCloud pages that are not something to play are told apart from tracks', () => {
  const pages = [
    'https://soundcloud.com/',
    'https://soundcloud.com/forss/sets',
    'https://soundcloud.com/forss/tracks',
    'https://soundcloud.com/discover',
    'https://soundcloud.com/search?q=flickermood',
    'https://soundcloud.com/you/library',
    'https://soundcloud.com/forss/flickermood/extra/parts',
    'https://on.soundcloud.com/a/b',
  ];
  for (const text of pages) {
    assert.deepEqual(classify(text), { ok: false, reason: 'notplayable' }, text);
  }
});

test('the widget is only ever given an address built from a number, or one that was checked', () => {
  assert.equal(apiTrackUrl(293), 'https://api.soundcloud.com/tracks/293');
  for (const bad of [0, -1, 1.5, NaN, '293', 2 ** 48, null]) {
    assert.throws(() => apiTrackUrl(bad), RangeError);
  }
  const src = new URL(widgetSrc(apiTrackUrl(293)));
  assert.equal(src.origin, 'https://w.soundcloud.com');
  assert.equal(src.searchParams.get('url'), 'https://api.soundcloud.com/tracks/293');
  assert.equal(src.searchParams.get('auto_play'), 'false');
  assert.throws(() => widgetSrc('https://example.com/x'), RangeError);
  assert.throws(() => widgetSrc('http://soundcloud.com/a/b'), RangeError);
});

test('pages that may be shown in the browser', () => {
  assert.equal(isSoundCloudPage('https://soundcloud.com/forss/flickermood'), true);
  assert.equal(isSoundCloudPage('http://soundcloud.com/forss/flickermood'), false);
  assert.equal(isSoundCloudPage('https://soundcloud.example/forss'), false);
  assert.equal(isSoundCloudPage('nonsense'), false);
});

function redirecting(map) {
  const calls = [];
  const fetchFn = async (url, options) => {
    calls.push({ url, options });
    const location = map[url];
    return { status: location ? 302 : 200, headers: { get: (name) => (name === 'location' ? location || null : null) } };
  };
  fetchFn.calls = calls;
  return fetchFn;
}

test('a short link is followed to the page it stands for, never leaving SoundCloud', async () => {
  const fetchFn = redirecting({ 'https://on.soundcloud.com/abc': 'https://soundcloud.com/forss/flickermood?si=1' });
  assert.deepEqual(await resolveShort('https://on.soundcloud.com/abc', fetchFn), {
    ok: true, kind: 'track', url: 'https://soundcloud.com/forss/flickermood',
  });
  assert.equal(fetchFn.calls[0].options.redirect, 'manual');
  const away = redirecting({ 'https://on.soundcloud.com/abc': 'https://evil.example/forss/flickermood' });
  assert.deepEqual(await resolveShort('https://on.soundcloud.com/abc', away), { ok: false, reason: 'notsoundcloud' });
  const nowhere = redirecting({});
  assert.deepEqual(await resolveShort('https://on.soundcloud.com/abc', nowhere), { ok: false, reason: 'notplayable' });
});

test('at most three redirects are followed', async () => {
  const loop = redirecting({
    'https://on.soundcloud.com/a': 'https://on.soundcloud.com/b',
    'https://on.soundcloud.com/b': 'https://on.soundcloud.com/c',
    'https://on.soundcloud.com/c': 'https://on.soundcloud.com/d',
    'https://on.soundcloud.com/d': 'https://soundcloud.com/forss/flickermood',
  });
  assert.deepEqual(await resolveShort('https://on.soundcloud.com/a', loop), { ok: false, reason: 'notplayable' });
  assert.equal(loop.calls.length, 3);
});

const { profileFromOembed, fetchProfile, likesWidgetUrl } = require('../src/main/soundcloud-url');

test('a profile, or its likes page, means what that person liked', () => {
  for (const text of ['https://soundcloud.com/forss', 'soundcloud.com/forss/', 'https://m.soundcloud.com/forss/likes', 'https://soundcloud.com/forss/likes?si=1']) {
    assert.deepEqual(classify(text), { ok: true, kind: 'likes', url: 'https://soundcloud.com/forss' }, text);
  }
  assert.deepEqual(classify('https://soundcloud.com/discover'), { ok: false, reason: 'notplayable' });
  assert.deepEqual(classify('https://soundcloud.com/forss/likes/more'), { ok: false, reason: 'notplayable' });
});

test('reads a person from what oEmbed says, and refuses what is not one', () => {
  // As SoundCloud sends it: width="100%" is no valid escape, so the html cannot be decoded as a whole.
  const html = '<iframe width="100%" height="450" scrolling="no" frameborder="no" src="https://w.soundcloud.com/player/?visual=true&url=https%3A%2F%2Fapi.soundcloud.com%2Fusers%2F183&show_artwork=true"></iframe>';
  assert.deepEqual(profileFromOembed({ title: 'Forss', author_name: 'Forss', html }), { id: 183, name: 'Forss' });
  assert.deepEqual(profileFromOembed({ author_name: 'Forss', html: 'url=https://api.soundcloud.com/users/183' }), { id: 183, name: 'Forss' }, 'or written plainly');
  assert.deepEqual(profileFromOembed({ title: 'Only a title', html }), { id: 183, name: 'Only a title' });
  assert.equal(profileFromOembed({ html: 'api.soundcloud.com%2Ftracks%2F293' }), null, 'a track is not a person');
  assert.equal(profileFromOembed({ html: 42 }), null);
  assert.equal(profileFromOembed(null), null);
});

test('looks a profile up through oEmbed with nothing but the checked address', async () => {
  const calls = [];
  const fetchFn = async (url) => {
    calls.push(url);
    return { ok: true, json: async () => ({ author_name: 'Forss', html: 'url=https%3A%2F%2Fapi.soundcloud.com%2Fusers%2F183' }) };
  };
  assert.deepEqual(await fetchProfile('https://www.soundcloud.com/forss/likes?si=x', fetchFn), { id: 183, name: 'Forss' });
  assert.equal(calls[0], 'https://soundcloud.com/oembed?format=json&url=https%3A%2F%2Fsoundcloud.com%2Fforss');
  assert.equal(await fetchProfile('https://soundcloud.com/forss/flickermood', fetchFn), null, 'a track link is not a profile');
  assert.equal(calls.length, 1);
  assert.equal(await fetchProfile('https://soundcloud.com/x', async () => ({ ok: false })), null);
  assert.equal(likesWidgetUrl(183), 'https://api.soundcloud.com/users/183/favorites');
  assert.throws(() => likesWidgetUrl('183/../tracks'), RangeError);
});

const { playlistFromOembed, fetchPlaylist, playlistNameFromUrl } = require('../src/main/soundcloud-url');

test('reads a playlist\'s name and number from what oEmbed says, without "by" and its owner', () => {
  const html = '<iframe width="100%" height="450" scrolling="no" frameborder="no" allow="autoplay; encrypted-media" src="https://w.soundcloud.com/player/?visual=true&url=https%3A%2F%2Fapi.soundcloud.com%2Fplaylists%2F2320761813&show_artwork=true"></iframe>';
  assert.deepEqual(playlistFromOembed({ title: '4 INSTA PPL ❤️ by CHAKA', author_name: 'CHAKA', html }), { id: 2320761813, title: '4 INSTA PPL ❤️' });
  assert.deepEqual(playlistFromOembed({ title: 'Songs by Forss', author_name: 'Somebody', html }), { id: 2320761813, title: 'Songs by Forss' }, 'only the owner is taken off');
  assert.deepEqual(playlistFromOembed({ title: ' by CHAKA', author_name: 'CHAKA', html }).title, 'by CHAKA', 'never all of it');
  assert.deepEqual(playlistFromOembed({ html }), { id: 2320761813, title: '' });
  assert.equal(playlistFromOembed({ title: 'A person', html: 'api.soundcloud.com%2Fusers%2F183' }), null, 'a person is not a playlist');
  assert.equal(playlistFromOembed({ html: 42 }), null);
  assert.equal(playlistFromOembed(null), null);
});

test('looks a playlist up through oEmbed with nothing but the checked address', async () => {
  const calls = [];
  const fetchFn = async (url) => {
    calls.push(url);
    return { ok: true, json: async () => ({ title: 'Night by Forss', author_name: 'Forss', html: 'url=https%3A%2F%2Fapi.soundcloud.com%2Fplaylists%2F77' }) };
  };
  assert.deepEqual(await fetchPlaylist('https://m.soundcloud.com/forss/sets/night?si=x', fetchFn), { id: 77, title: 'Night' });
  assert.equal(calls[0], 'https://soundcloud.com/oembed?format=json&url=https%3A%2F%2Fsoundcloud.com%2Fforss%2Fsets%2Fnight');
  assert.equal(await fetchPlaylist('https://soundcloud.com/forss/flickermood', fetchFn), null, 'a track link is not a playlist');
  assert.equal(calls.length, 1);
  assert.equal(await fetchPlaylist('https://soundcloud.com/forss/sets/x', async () => ({ ok: false })), null);
});

test('names a playlist after its link when SoundCloud says nothing', () => {
  assert.equal(playlistNameFromUrl('https://soundcloud.com/user-379305345/sets/4-insta-ppl?si=abc'), '4 insta ppl');
  assert.equal(playlistNameFromUrl('https://soundcloud.com/forss/sets/late_night--drive/s-Tok3n'), 'late night drive', 'not the secret part');
  assert.equal(playlistNameFromUrl('https://soundcloud.com/forss/sets/caf%C3%A9'), 'café');
  assert.equal(playlistNameFromUrl('https://soundcloud.com/forss/flickermood'), '');
  assert.equal(playlistNameFromUrl('https://example.com/a/sets/b'), '');
});
