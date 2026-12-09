'use strict';

// YouTube links and a video's song number (docs/YOUTUBE.md, sections 2 and 3).

const test = require('node:test');
const assert = require('node:assert/strict');
const {
  ALPHABET,
  YOUTUBE_BASE,
  TRACK_BASE,
  isVideoId,
  songNumber,
  trackOf,
  isYouTubeTrack,
  classify,
  watchUrl,
  oembedUrl,
  isYouTubePage,
  fetchVideo,
} = require('../src/main/youtube-url');

// The table of docs/YOUTUBE.md, section 2.
const NUMBERS = [
  ['dQw4w9WgXcQ', 1965064667316],
  ['M7lc1UVf-VE', 1951376167577],
  ['AAAAAAAAAAA', 1500000000000],
  ['___________', 1797937259455],
  ['-_-_-_-_-_-', 1749569009248],
  ['jNQXAC9IVRw', 1601437937837],
  ['9bZkp7q19f0', 1629408463173],
  ['aaaaaaaaaab', 1995974107062],
];

test('a video\'s song number is worked out from its id', () => {
  for (const [video, number] of NUMBERS) {
    assert.equal(songNumber(video), number, video);
    assert.equal(trackOf(video), number - 1000000000000, `${video} on the bridge`);
    assert.ok(isYouTubeTrack(trackOf(video)));
  }
  assert.equal(ALPHABET.length, 64);
  assert.equal(ALPHABET.indexOf('A'), 0);
  assert.equal(ALPHABET.indexOf('_'), 63);
  assert.equal(YOUTUBE_BASE - TRACK_BASE, 1000000000000);
});

test('every video\'s number is in the videos\' own range, clear of SoundCloud\'s', () => {
  // 499999999979 numbers from the base up: the last is the prime less one.
  let video = '';
  let seed = 12345;
  for (let round = 0; round < 2000; round++) {
    video = '';
    for (let i = 0; i < 11; i++) {
      seed = (seed * 1103515245 + 12345) % 2147483648;
      video += ALPHABET[seed % 64];
    }
    const number = songNumber(video);
    assert.ok(Number.isSafeInteger(number) && number >= 1500000000000 && number <= 1999999999978, `${video}: ${number}`);
  }
  assert.equal(isYouTubeTrack(499999999999), false, 'the highest SoundCloud track');
  assert.equal(isYouTubeTrack(500000000000), true);
  assert.equal(isYouTubeTrack(293), false);
  assert.equal(isYouTubeTrack(500000000000.5), false);
  assert.equal(isYouTubeTrack('500000000000'), false);
});

test('an id is exactly eleven of the sixty-four characters', () => {
  assert.equal(isVideoId('dQw4w9WgXcQ'), true);
  assert.equal(isVideoId('-_-_-_-_-_-'), true);
  for (const wrong of ['', 'dQw4w9WgXc', 'dQw4w9WgXcQQ', 'dQw4w9WgXc!', 'dQw4w9WgXc ', 'dQw4w9 gXcQ', 'dQw4w9WgXc\n', 'dQw4w9WgXc\u00e9', null, undefined, 12345678901, ['dQw4w9WgXcQ']]) {
    assert.equal(isVideoId(wrong), false, String(wrong));
    assert.throws(() => songNumber(wrong), RangeError);
    assert.throws(() => trackOf(wrong), RangeError);
  }
});

test('a link to one video is read, whatever else it carries', () => {
  const video = 'dQw4w9WgXcQ';
  for (const link of [
    'https://www.youtube.com/watch?v=dQw4w9WgXcQ',
    'http://www.youtube.com/watch?v=dQw4w9WgXcQ',
    'www.youtube.com/watch?v=dQw4w9WgXcQ',
    'youtube.com/watch?v=dQw4w9WgXcQ',
    'https://youtube.com/watch?v=dQw4w9WgXcQ',
    'https://m.youtube.com/watch?v=dQw4w9WgXcQ',
    'https://music.youtube.com/watch?v=dQw4w9WgXcQ&si=abc',
    'HTTPS://WWW.YOUTUBE.COM/watch?v=dQw4w9WgXcQ',
    '  https://www.youtube.com/watch?v=dQw4w9WgXcQ  ',
    'https://www.youtube.com/watch?v=dQw4w9WgXcQ&t=42s',
    'https://www.youtube.com/watch?t=42&v=dQw4w9WgXcQ',
    'https://www.youtube.com/watch?v=dQw4w9WgXcQ&list=PLrAXtmErZgOeiKm4sgNOknGvNjby9efdf&index=3',
    'https://www.youtube.com/watch/?v=dQw4w9WgXcQ',
    'https://www.youtube.com/watch?v=dQw4w9WgXcQ#t=10',
    'https://www.youtube.com/shorts/dQw4w9WgXcQ',
    'https://www.youtube.com/shorts/dQw4w9WgXcQ?feature=share',
    'https://www.youtube.com/live/dQw4w9WgXcQ?si=xyz',
    'https://www.youtube.com/embed/dQw4w9WgXcQ',
    'https://www.youtube.com/embed/dQw4w9WgXcQ/',
    'https://youtu.be/dQw4w9WgXcQ',
    'youtu.be/dQw4w9WgXcQ?si=abc&t=30',
    'http://youtu.be/dQw4w9WgXcQ',
  ]) {
    assert.deepEqual(classify(link), { ok: true, kind: 'video', video }, link);
  }
  assert.deepEqual(classify('https://youtu.be/-_-_-_-_-_-'), { ok: true, kind: 'video', video: '-_-_-_-_-_-' });
});

test('a YouTube link that is neither a video nor a playlist cannot be played', () => {
  for (const link of [
    'https://www.youtube.com/',
    'youtube.com',
    'https://www.youtube.com/@RickAstleyYT',
    'https://www.youtube.com/channel/UCuAXFkgsw1L7xaCfnd5JJOw',
    'https://www.youtube.com/results?search_query=never+gonna',
    'https://www.youtube.com/playlist',
    'https://www.youtube.com/playlist?list=',
    'https://www.youtube.com/playlist?list=x',
    'https://www.youtube.com/playlist?list=PL%21abc',
    `https://www.youtube.com/playlist?list=${'a'.repeat(65)}`,
    'https://www.youtube.com/playlist/PLrAXtmErZgOeiKm4sgNOknGvNjby9efdf',
    'https://youtu.be/playlist?list=PLrAXtmErZgOeiKm4sgNOknGvNjby9efdf',
    'https://www.youtube.com/watch?list=PLrAXtmErZgOeiKm4sgNOknGvNjby9efdf',
    'https://www.youtube.com/watch',
    'https://www.youtube.com/watch?v=',
    'https://www.youtube.com/watch?v=dQw4w9WgXc',
    'https://www.youtube.com/watch?v=dQw4w9WgXcQQ',
    'https://www.youtube.com/watch?v=dQw4w9WgXc%21',
    'https://www.youtube.com/watch/dQw4w9WgXcQ',
    'https://www.youtube.com/Watch?v=dQw4w9WgXcQ',
    'https://www.youtube.com/v/dQw4w9WgXcQ',
    'https://www.youtube.com/shorts/',
    'https://www.youtube.com/shorts/dQw4w9WgXcQ/more',
    // Eleven valid characters each, and still no video: YouTube's own words.
    'https://www.youtube.com/embed/videoseries?list=PLrAXtmErZgOeiKm4sgNOknGvNjby9efdf',
    'https://www.youtube.com/embed/live_stream?channel=UCuAXFkgsw1L7xaCfnd5JJOw',
    'https://www.youtube.com/feed/subscriptions',
    'https://youtu.be/',
    'https://youtu.be/dQw4w9WgXc',
    'https://youtu.be/dQw4w9WgXcQ/extra',
  ]) {
    assert.deepEqual(classify(link), { ok: false, reason: 'notplayable' }, link);
  }
});

test('anything else is not a YouTube link', () => {
  for (const text of [
    '',
    '   ',
    null,
    undefined,
    42,
    'hello',
    'dQw4w9WgXcQ',
    'https://soundcloud.com/forss/flickermood',
    'https://example.com/watch?v=dQw4w9WgXcQ',
    'https://www.youtube.com.evil.example/watch?v=dQw4w9WgXcQ',
    'https://notyoutube.com/watch?v=dQw4w9WgXcQ',
    'https://evil.example/https://www.youtube.com/watch?v=dQw4w9WgXcQ',
    'https://www.youtube-nocookie.com/embed/dQw4w9WgXcQ',
    'https://gaming.youtube.com/watch?v=dQw4w9WgXcQ',
    'https://www.youtu.be/dQw4w9WgXcQ',
    'https://user@www.youtube.com/watch?v=dQw4w9WgXcQ',
    'https://user:secret@www.youtube.com/watch?v=dQw4w9WgXcQ',
    'https://www.youtube.com:8443/watch?v=dQw4w9WgXcQ',
    'ftp://www.youtube.com/watch?v=dQw4w9WgXcQ',
    'javascript:alert(1)//www.youtube.com/watch?v=dQw4w9WgXcQ',
    'file:///C:/watch?v=dQw4w9WgXcQ',
    'https://www.youtube.com/watch?v=dQw4w9WgXcQ and more',
    'https://www.youtube.com/watch?v=dQw4w9WgXcQ"onload="x',
    `https://www.youtube.com/watch?v=dQw4w9WgXcQ&x=${'a'.repeat(300)}`,
  ]) {
    assert.deepEqual(classify(text), { ok: false, reason: 'notyoutube' }, String(text).slice(0, 80));
  }
});

test('the only YouTube addresses the app builds are made from a checked id', () => {
  assert.equal(watchUrl('dQw4w9WgXcQ'), 'https://www.youtube.com/watch?v=dQw4w9WgXcQ');
  assert.equal(oembedUrl('M7lc1UVf-VE'), 'https://www.youtube.com/oembed?format=json&url=https://www.youtube.com/watch?v=M7lc1UVf-VE');
  for (const wrong of ['', 'dQw4w9WgXcQ&x=1', '../../etc', 'dQw4w9WgXc?', null]) {
    assert.throws(() => watchUrl(wrong), RangeError);
    assert.throws(() => oembedUrl(wrong), RangeError);
  }
});

test('only YouTube\'s own pages may be shown in the browser', () => {
  assert.equal(isYouTubePage('https://www.youtube.com/watch?v=dQw4w9WgXcQ'), true);
  assert.equal(isYouTubePage('https://youtu.be/dQw4w9WgXcQ'), true);
  assert.equal(isYouTubePage('https://music.youtube.com/channel/x'), true);
  for (const wrong of ['http://www.youtube.com/', 'https://www.youtube.com.evil.example/', 'https://user@www.youtube.com/', 'https://www.youtube.com:444/', 'javascript:alert(1)', 'nonsense', '', null]) {
    assert.equal(isYouTubePage(wrong), false, String(wrong));
  }
});

/** YouTube's embed service: answers with `status`, and `body` as its JSON. */
function oembed(status, body) {
  const asked = [];
  const fetch = async (url, options) => {
    asked.push([url, options]);
    return {
      status,
      ok: status === 200,
      json: async () => {
        if (body === undefined) {
          throw new SyntaxError('not JSON');
        }
        return body;
      },
    };
  };
  return { fetch, asked };
}

test('the title and the channel\'s name come from YouTube\'s embed service, asked by the id alone', async () => {
  const site = oembed(200, { title: 'Never Gonna Give You Up', author_name: 'Rick Astley', html: '<iframe></iframe>' });
  assert.deepEqual(await fetchVideo('dQw4w9WgXcQ', site.fetch), { ok: true, title: 'Never Gonna Give You Up', artist: 'Rick Astley' });
  assert.equal(site.asked.length, 1);
  assert.equal(site.asked[0][0], 'https://www.youtube.com/oembed?format=json&url=https://www.youtube.com/watch?v=dQw4w9WgXcQ');
  await assert.rejects(() => fetchVideo('not a video', site.fetch), RangeError);
  assert.equal(site.asked.length, 1, 'nothing is asked about what is not an id');
});

test('what the embed service refuses is told apart', async () => {
  const outcome = async (status, body) => fetchVideo('dQw4w9WgXcQ', oembed(status, body).fetch);
  assert.deepEqual(await outcome(401, 'Unauthorized'), { ok: false, reason: 'unplayable' });
  assert.deepEqual(await outcome(403, 'Forbidden'), { ok: false, reason: 'unplayable' });
  assert.deepEqual(await outcome(404, 'Not Found'), { ok: false, reason: 'notfound' });
  assert.deepEqual(await outcome(400, 'Bad Request'), { ok: false, reason: 'notfound' });
  assert.deepEqual(await outcome(500, {}), { ok: false, reason: 'failed' });
  assert.deepEqual(await outcome(429, {}), { ok: false, reason: 'failed' });
  assert.deepEqual(await outcome(302, {}), { ok: false, reason: 'failed' });
  assert.deepEqual(await outcome(200, { title: 'No channel' }), { ok: false, reason: 'failed' }, 'both are needed');
  assert.deepEqual(await outcome(200, { author_name: 'No title' }), { ok: false, reason: 'failed' });
  assert.deepEqual(await outcome(200, null), { ok: false, reason: 'failed' });
  await assert.rejects(() => outcome(200, undefined), SyntaxError);
});
