'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { PlayerHost, cleanTrack } = require('../src/main/player-host');

function rig() {
  const sent = [];
  const events = [];
  const pages = [];
  const timers = [];
  const host = new PlayerHost({
    send: (command) => sent.push(command),
    onDeckEvent: (index, event) => events.push([index, event]),
    onPermalink: (id, page) => pages.push([id, page]),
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
  return { host, sent, events, pages, timers };
}

test('a deck turns the programme\'s calls into commands for the window', () => {
  const { host, sent } = rig();
  const deck = host.decks[1];
  deck.load(293);
  deck.play();
  deck.seekTo(1234.6);
  deck.setVolume(140);
  deck.pause();
  assert.deepEqual(sent, [
    { op: 'load', deck: 1, trackId: 293 },
    { op: 'play', deck: 1 },
    { op: 'seek', deck: 1, ms: 1235 },
    { op: 'volume', deck: 1, value: 100 },
    { op: 'pause', deck: 1 },
  ]);
});

test('passes on what a deck reports about its own track, checked', () => {
  const { host, events, pages } = rig();
  host.decks[0].load(293);
  host.receive({ kind: 'deck', deck: 0, event: { type: 'ready', trackId: 293, durationMs: 213000, permalink: 'https://soundcloud.com/forss/flickermood' } });
  host.receive({ kind: 'deck', deck: 0, event: { type: 'progress', trackId: 293, positionMs: 5000 } });
  host.receive({ kind: 'deck', deck: 0, event: { type: 'error', trackId: 293, reason: 9 } });
  assert.deepEqual(events, [
    [0, { type: 'ready', trackId: 293, durationMs: 213000 }],
    [0, { type: 'progress', trackId: 293, positionMs: 5000 }],
    [0, { type: 'error', trackId: 293, reason: 2 }],
  ]);
  assert.deepEqual(pages, [[293, 'https://soundcloud.com/forss/flickermood']]);
});

test('drops reports about another track, another deck, or that make no sense', () => {
  const { host, events, pages } = rig();
  host.decks[0].load(293);
  for (const message of [
    null,
    'text',
    { kind: 'deck', deck: 0, event: { type: 'play', trackId: 294 } },
    { kind: 'deck', deck: 5, event: { type: 'play', trackId: 293 } },
    { kind: 'deck', deck: 1, event: { type: 'play', trackId: 293 } },
    { kind: 'deck', deck: 0, event: { type: 'explode', trackId: 293 } },
    { kind: 'deck', deck: 0, event: { type: 'progress', trackId: 293, positionMs: -5 } },
    { kind: 'deck', deck: 0, event: { type: 'progress', trackId: 293, positionMs: 'soon' } },
    { kind: 'deck', deck: 0, event: { type: 'ready', trackId: 293, permalink: 'https://evil.example/x' } },
  ]) {
    host.receive(message);
  }
  assert.deepEqual(events, [[0, { type: 'ready', trackId: 293, durationMs: undefined }]]);
  assert.deepEqual(pages, [], 'a page that is not on SoundCloud is never remembered');
});

test('looks up a link and gets a checked answer', async () => {
  const { host, sent } = rig();
  const answer = host.resolve('https://soundcloud.com/forss/flickermood', 'track');
  assert.deepEqual(sent[0], { op: 'resolve', id: 1, url: 'https://soundcloud.com/forss/flickermood', kind: 'track' });
  host.receive({
    kind: 'resolved',
    id: 1,
    result: { ok: true, kind: 'track', track: { id: 293, durationMs: 213456.2, title: 'Flickermood', artist: 'Forss', permalink: 'javascript:alert(1)' } },
  });
  assert.deepEqual(await answer, {
    ok: true,
    kind: 'track',
    track: { id: 293, durationMs: 213456, title: 'Flickermood', artist: 'Forss', permalink: '' },
  });
});

test('a playlist keeps only the tracks that make sense', async () => {
  const { host } = rig();
  const answer = host.resolve('https://soundcloud.com/a/sets/b', 'playlist');
  host.receive({
    kind: 'resolved',
    id: 1,
    result: {
      ok: true,
      kind: 'playlist',
      title: 'Night',
      tracks: [{ id: 1, durationMs: 60000, title: 'One' }, { id: 0, durationMs: 1 }, { id: 2 }, 'x', { id: 3, durationMs: 1000, title: 'Three' }],
    },
  });
  const result = await answer;
  assert.equal(result.title, 'Night');
  assert.deepEqual(result.tracks.map((track) => track.id), [1, 3]);
});

test('says "not found" or "failed", and gives up after a while', async () => {
  const { host, timers } = rig();
  const missing = host.resolve('https://soundcloud.com/a/b', 'track');
  host.receive({ kind: 'resolved', id: 1, result: { ok: false, reason: 'notfound' } });
  assert.deepEqual(await missing, { ok: false, reason: 'notfound' });
  const silent = host.resolve('https://soundcloud.com/a/c', 'track');
  timers[timers.length - 1].fn();
  assert.deepEqual(await silent, { ok: false, reason: 'failed' });
  const answeredLate = host.resolve('https://soundcloud.com/a/d', 'track');
  host.reset();
  assert.deepEqual(await answeredLate, { ok: false, reason: 'failed' });
  host.receive({ kind: 'resolved', id: 3, result: { ok: true, kind: 'track', track: { id: 1, durationMs: 1 } } });
});

test('cleanTrack refuses what is not a track', () => {
  assert.equal(cleanTrack(null), null);
  assert.equal(cleanTrack({ id: 'abc', durationMs: 5 }), null);
  assert.equal(cleanTrack({ id: 2 ** 49, durationMs: 5 }), null);
  assert.equal(cleanTrack({ id: 5, durationMs: Infinity }), null);
  assert.equal(cleanTrack({ id: 5, durationMs: 5, title: 'x'.repeat(900) }).title.length, 500);
});
