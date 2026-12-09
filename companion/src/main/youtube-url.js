'use strict';

// YouTube videos (docs/YOUTUBE.md): what a pasted link is, the song number
// of a video, and the only YouTube addresses the app builds itself. Pure,
// apart from fetchVideo and fetchList, whose fetch is passed in.

// A video's id is 11 of these, each worth its place in the line.
const ALPHABET = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_';
const VIDEO_ID = /^[A-Za-z0-9_-]{11}$/;
const LIST_ID = /^[A-Za-z0-9_-]{2,64}$/; // a playlist's id: the same characters, 2 to 64 of them
const PRIME = 499999999979; // the largest prime below 500000000000
const YOUTUBE_BASE = 1500000000000; // song numbers from here up are videos
const TRACK_BASE = 500000000000; // the same on the bridge: a track is its song number less 1000000000000

const HOSTS = new Set(['youtube.com', 'www.youtube.com', 'm.youtube.com', 'music.youtube.com']);
const SHORT_HOST = 'youtu.be';
const VIDEO_PATHS = new Set(['shorts', 'live', 'embed']);
// Two of YouTube's own words under /embed/ are eleven valid characters long,
// and are no video: a playlist's player and a channel's live stream.
const EMBED_WORDS = new Set(['videoseries', 'live_stream']);
const MAX_TEXT = 300;
const LOOKUP_MS = 10000;

function isVideoId(text) {
  return typeof text === 'string' && VIDEO_ID.test(text);
}

function isListId(text) {
  return typeof text === 'string' && LIST_ID.test(text);
}

/** A video's place among the 499999999979 numbers videos share (docs/YOUTUBE.md, section 2). */
function hashOf(video) {
  if (!isVideoId(video)) {
    throw new RangeError('not a video id');
  }
  let hash = 0;
  for (const character of video) {
    hash = (hash * 64 + ALPHABET.indexOf(character)) % PRIME;
  }
  return hash;
}

/** A video's song number, as stations say it. */
function songNumber(video) {
  return YOUTUBE_BASE + hashOf(video);
}

/** A video's track, as the bridge says it (6 bytes). */
function trackOf(video) {
  return TRACK_BASE + hashOf(video);
}

/** True for a bridge track that is a YouTube video, not a SoundCloud track. */
function isYouTubeTrack(track) {
  return Number.isInteger(track) && track >= TRACK_BASE;
}

/**
 * Looks at pasted text. Returns
 *   { ok: true, kind: 'video', video }    a link to one video: its id
 *   { ok: true, kind: 'playlist', list }  a link to a playlist (/playlist?list=...): its id
 *   { ok: false, reason: 'notplayable' }  on YouTube, but neither (a channel, a search)
 *   { ok: false, reason: 'notyoutube' }   anything else
 * A link to a video in a playlist (/watch with a `list`) is that one video.
 * Nothing but the id is kept: the address itself is never opened or fetched.
 */
function classify(text) {
  const elsewhere = { ok: false, reason: 'notyoutube' };
  if (typeof text !== 'string') {
    return elsewhere;
  }
  let candidate = text.trim();
  if (candidate.length === 0 || candidate.length > MAX_TEXT || /[\s<>"'`\\^{}|]/.test(candidate)) {
    return elsewhere;
  }
  // "youtu.be/..." as people type it, and a plain-http copy, become https.
  if (/^http:\/\//i.test(candidate)) {
    candidate = `https://${candidate.slice(7)}`;
  } else if (!/^[a-z][a-z0-9+.-]*:/i.test(candidate)) {
    candidate = `https://${candidate}`;
  }
  let parsed;
  try {
    parsed = new URL(candidate);
  } catch {
    return elsewhere;
  }
  const host = parsed.hostname.toLowerCase();
  const known = HOSTS.has(host) || host === SHORT_HOST;
  if (parsed.protocol !== 'https:' || !known || parsed.username || parsed.password || parsed.port) {
    return elsewhere;
  }
  const parts = parsed.pathname.split('/').filter((part) => part !== '');
  if (host !== SHORT_HOST && parts.length === 1 && parts[0] === 'playlist') {
    const list = parsed.searchParams.get('list');
    return isListId(list) ? { ok: true, kind: 'playlist', list } : { ok: false, reason: 'notplayable' };
  }
  let video = null;
  if (host === SHORT_HOST) {
    video = parts.length === 1 ? parts[0] : null;
  } else if (parts.length === 1 && parts[0] === 'watch') {
    video = parsed.searchParams.get('v'); // `t`, `list`, `si` and the rest are ignored
  } else if (parts.length === 2 && VIDEO_PATHS.has(parts[0])) {
    video = parts[0] === 'embed' && EMBED_WORDS.has(parts[1]) ? null : parts[1];
  }
  return isVideoId(video) ? { ok: true, kind: 'video', video } : { ok: false, reason: 'notplayable' };
}

/** A video's page on YouTube: built from the id alone. */
function watchUrl(video) {
  if (!isVideoId(video)) {
    throw new RangeError('not a video id');
  }
  return `https://www.youtube.com/watch?v=${video}`;
}

/** Where YouTube's public embed service (oEmbed) describes a video. It needs no key. */
function oembedUrl(video) {
  return `https://www.youtube.com/oembed?format=json&url=${watchUrl(video)}`;
}

/** A playlist's page on YouTube: built from the id alone. */
function listUrl(list) {
  if (!isListId(list)) {
    throw new RangeError('not a playlist id');
  }
  return `https://www.youtube.com/playlist?list=${list}`;
}

/** Where oEmbed describes a playlist. */
function oembedListUrl(list) {
  return `https://www.youtube.com/oembed?format=json&url=${listUrl(list)}`;
}

/** True for an address on YouTube's own site that may be shown in the browser. */
function isYouTubePage(text) {
  try {
    const parsed = new URL(text);
    const host = parsed.hostname.toLowerCase();
    return parsed.protocol === 'https:' && (HOSTS.has(host) || host === SHORT_HOST) && !parsed.username && !parsed.password && !parsed.port;
  } catch {
    return false;
  }
}

/**
 * What oEmbed says at an address this module built. Resolves to
 *   { ok: true, title, artist }   `artist` is the channel's, or the owner's, name
 *   { ok: false, reason }         'unplayable' (its owner does not let it be embedded, or it is private),
 *                                 'notfound', or 'failed'
 */
async function askOembed(address, fetchFn) {
  const options = { headers: { accept: 'application/json' } };
  if (typeof AbortSignal !== 'undefined' && AbortSignal.timeout) {
    options.signal = AbortSignal.timeout(LOOKUP_MS);
  }
  const response = await fetchFn(address, options);
  if (response.status === 401 || response.status === 403) {
    return { ok: false, reason: 'unplayable' };
  }
  if (response.status === 404 || response.status === 400) {
    return { ok: false, reason: 'notfound' };
  }
  if (response.status !== 200) {
    return { ok: false, reason: 'failed' };
  }
  const data = await response.json();
  if (!data || typeof data !== 'object' || typeof data.title !== 'string' || typeof data.author_name !== 'string') {
    return { ok: false, reason: 'failed' };
  }
  return { ok: true, title: data.title.slice(0, 500), artist: data.author_name.slice(0, 500) };
}

/** What oEmbed says about a video: its title and its channel's name. */
async function fetchVideo(video, fetchFn) {
  return askOembed(oembedUrl(video), fetchFn);
}

/** What oEmbed says about a playlist: its title and its owner's name. */
async function fetchList(list, fetchFn) {
  return askOembed(oembedListUrl(list), fetchFn);
}

module.exports = {
  ALPHABET,
  YOUTUBE_BASE,
  TRACK_BASE,
  HOSTS,
  isVideoId,
  isListId,
  songNumber,
  trackOf,
  isYouTubeTrack,
  classify,
  watchUrl,
  oembedUrl,
  listUrl,
  oembedListUrl,
  isYouTubePage,
  fetchVideo,
  fetchList,
};
