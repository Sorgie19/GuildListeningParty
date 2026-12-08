'use strict';

// Web addresses: what a player may paste, and the only addresses the app
// builds itself. Pure, apart from resolveShort, whose fetch is passed in.

const HOSTS = new Set(['soundcloud.com', 'www.soundcloud.com', 'm.soundcloud.com', 'on.soundcloud.com']);
const SHORT_HOST = 'on.soundcloud.com';
const MAX_TEXT = 300;
const MAX_ID = 2 ** 48 - 1;

// First path parts that are pages of the site, not people.
const SITE_PAGES = new Set([
  'discover', 'search', 'you', 'stream', 'upload', 'settings', 'pages', 'charts', 'people', 'tags', 'jobs',
  'terms-of-use', 'messages', 'notifications', 'feed', 'library', 'stations', 'signin', 'login', 'logout',
  'connect', 'imprint', 'popular', 'mobile', 'pro', 'go', 'checkout', 'press', 'community-guidelines',
  'system-playlists', 'for', 'creators', 'artists',
]);

// Second path parts that are lists on a profile, not a track.
const PROFILE_PAGES = new Set([
  'tracks', 'albums', 'sets', 'reposts', 'likes', 'followers', 'following', 'popular-tracks', 'comments',
  'toptracks', 'spotlight', 'stats',
]);

/**
 * Looks at pasted text. Returns
 *   { ok: true, kind: 'track' | 'playlist' | 'likes' | 'short', url }   an address that may be opened
 *     ('likes': a person's profile or likes page; `url` is the profile)
 *   { ok: false, reason: 'notsoundcloud' | 'notplayable' }
 * `url` is rebuilt from the parts that were checked: https, the plain host,
 * the path, nothing else.
 */
function classify(text) {
  if (typeof text !== 'string') {
    return { ok: false, reason: 'notsoundcloud' };
  }
  let candidate = text.trim();
  if (candidate.length === 0 || candidate.length > MAX_TEXT || /[\s<>"'`\\^{}|]/.test(candidate)) {
    return { ok: false, reason: 'notsoundcloud' };
  }
  // "soundcloud.com/a/b" as people type it, and a plain-http copy, become https.
  if (/^http:\/\//i.test(candidate)) {
    candidate = `https://${candidate.slice(7)}`;
  } else if (!/^[a-z][a-z0-9+.-]*:/i.test(candidate)) {
    candidate = `https://${candidate}`;
  }
  let parsed;
  try {
    parsed = new URL(candidate);
  } catch {
    return { ok: false, reason: 'notsoundcloud' };
  }
  const host = parsed.hostname.toLowerCase();
  if (parsed.protocol !== 'https:' || !HOSTS.has(host) || parsed.username || parsed.password || parsed.port) {
    return { ok: false, reason: 'notsoundcloud' };
  }
  const parts = parsed.pathname.split('/').filter((part) => part !== '');
  if (parts.some((part) => part === '.' || part === '..' || !/^[A-Za-z0-9._~%-]+$/.test(part))) {
    return { ok: false, reason: 'notplayable' };
  }
  if (host === SHORT_HOST) {
    if (parts.length !== 1) {
      return { ok: false, reason: 'notplayable' };
    }
    return { ok: true, kind: 'short', url: `https://${SHORT_HOST}/${parts[0]}` };
  }
  const first = (parts[0] || '').toLowerCase();
  if (parts.length === 0 || SITE_PAGES.has(first)) {
    return { ok: false, reason: 'notplayable' }; // the front page or a site page
  }
  const base = `https://soundcloud.com/${parts[0]}`;
  if (parts.length === 1 || (parts.length === 2 && parts[1].toLowerCase() === 'likes')) {
    return { ok: true, kind: 'likes', url: base }; // somebody's profile: what they liked
  }
  const second = parts[1].toLowerCase();
  if (second === 'sets') {
    if (parts.length === 3 || (parts.length === 4 && /^s-/.test(parts[3]))) {
      return { ok: true, kind: 'playlist', url: `${base}/sets/${parts.slice(2).join('/')}` };
    }
    return { ok: false, reason: 'notplayable' };
  }
  if (PROFILE_PAGES.has(second)) {
    return { ok: false, reason: 'notplayable' };
  }
  if (parts.length === 2 || (parts.length === 3 && /^s-/.test(parts[2]))) {
    return { ok: true, kind: 'track', url: `${base}/${parts.slice(1).join('/')}` };
  }
  return { ok: false, reason: 'notplayable' };
}

/** True for an address on SoundCloud's own site that may be shown in the browser. */
function isSoundCloudPage(text) {
  try {
    const parsed = new URL(text);
    return parsed.protocol === 'https:' && HOSTS.has(parsed.hostname.toLowerCase()) && !parsed.username && !parsed.port;
  } catch {
    return false;
  }
}

function validTrackId(id) {
  return Number.isInteger(id) && id >= 1 && id <= MAX_ID;
}

/** The address the widget is given for a track: built from the number alone. */
function apiTrackUrl(id) {
  if (!validTrackId(id)) {
    throw new RangeError('not a track id');
  }
  return `https://api.soundcloud.com/tracks/${id}`;
}

/** The widget page for an address this module produced (apiTrackUrl or classify). */
function widgetSrc(url, options = {}) {
  const parsed = new URL(url);
  const allowed =
    parsed.protocol === 'https:' && (parsed.hostname === 'api.soundcloud.com' || parsed.hostname === 'soundcloud.com');
  if (!allowed) {
    throw new RangeError('not an address the widget may load');
  }
  const query = new URLSearchParams({
    url,
    auto_play: 'false',
    show_artwork: 'true',
    show_user: 'true',
    show_comments: 'false',
    buying: 'false',
    sharing: 'false',
    download: 'false',
    single_active: 'false',
    visual: options.visual ? 'true' : 'false',
  });
  return `https://w.soundcloud.com/player/?${query.toString()}`;
}

/**
 * Follows a short link (on.soundcloud.com/...) to the page it stands for:
 * at most three redirects, every one of which must stay on SoundCloud.
 * Returns what classify() says about the page it ends at.
 */
async function resolveShort(url, fetchFn) {
  let current = classify(url);
  for (let hop = 0; hop < 3 && current.ok && current.kind === 'short'; hop++) {
    const response = await fetchFn(current.url, { method: 'GET', redirect: 'manual' });
    const location = response.headers && response.headers.get ? response.headers.get('location') : null;
    if (response.status < 300 || response.status > 399 || !location) {
      return { ok: false, reason: 'notplayable' };
    }
    let next;
    try {
      next = new URL(location, current.url).toString();
    } catch {
      return { ok: false, reason: 'notplayable' };
    }
    current = classify(next);
  }
  if (current.ok && current.kind === 'short') {
    return { ok: false, reason: 'notplayable' };
  }
  return current;
}

/**
 * The number in oEmbed's player address, "api.soundcloud.com/<kind>/<number>",
 * written plainly or URL-encoded (as SoundCloud sends it); NaN when there is
 * none. The html is never decoded as a whole: it holds text such as
 * width="100%" that is no valid escape.
 */
function numberInPlayer(html, kind) {
  const match = new RegExp(`api\\.soundcloud\\.com(?:/|%2F)${kind}(?:/|%2F)(\\d+)`, 'i').exec(html);
  return match ? Number(match[1]) : NaN;
}

/**
 * A person, from what SoundCloud's public embed service (oEmbed) says about
 * their profile: { id, name }, or null. The number is read from the player
 * address in its `html`, which names the user by it.
 */
function profileFromOembed(data) {
  if (!data || typeof data !== 'object' || typeof data.html !== 'string') {
    return null;
  }
  const id = numberInPlayer(data.html, 'users');
  if (!validTrackId(id)) {
    return null;
  }
  const name = typeof data.author_name === 'string' && data.author_name ? data.author_name : typeof data.title === 'string' ? data.title : '';
  return { id, name: name.slice(0, 200) };
}

/** Looks a profile up through oEmbed, which needs no key. Resolves to { id, name } or null. */
async function fetchProfile(profileUrl, fetchFn) {
  const checked = classify(profileUrl);
  if (!checked.ok || checked.kind !== 'likes') {
    return null;
  }
  const query = new URLSearchParams({ format: 'json', url: checked.url });
  const response = await fetchFn(`https://soundcloud.com/oembed?${query.toString()}`, { headers: { accept: 'application/json' } });
  if (!response.ok) {
    return null;
  }
  return profileFromOembed(await response.json());
}

/**
 * A playlist, from what oEmbed says about it: { id, title }, or null. The
 * number is read from the player address in its `html`; the title comes as
 * "<name> by <owner>", and only the name is kept.
 */
function playlistFromOembed(data) {
  if (!data || typeof data !== 'object' || typeof data.html !== 'string') {
    return null;
  }
  const id = numberInPlayer(data.html, 'playlists');
  if (!validTrackId(id)) {
    return null;
  }
  let title = typeof data.title === 'string' ? data.title.trim() : '';
  const owner = typeof data.author_name === 'string' ? data.author_name.trim() : '';
  const by = owner ? ` by ${owner}` : '';
  if (by && title.length > by.length && title.endsWith(by)) {
    title = title.slice(0, -by.length).trim();
  }
  return { id, title: title.slice(0, 200) };
}

/** Looks a playlist up through oEmbed, which needs no key. Resolves to { id, title } or null. */
async function fetchPlaylist(playlistUrl, fetchFn) {
  const checked = classify(playlistUrl);
  if (!checked.ok || checked.kind !== 'playlist') {
    return null;
  }
  const query = new URLSearchParams({ format: 'json', url: checked.url });
  const response = await fetchFn(`https://soundcloud.com/oembed?${query.toString()}`, { headers: { accept: 'application/json' } });
  if (!response.ok) {
    return null;
  }
  return playlistFromOembed(await response.json());
}

/**
 * A name for a playlist from its address alone, for when SoundCloud does
 * not say: ".../sets/4-insta-ppl" is "4 insta ppl". "" for anything else.
 */
function playlistNameFromUrl(playlistUrl) {
  const checked = classify(playlistUrl);
  if (!checked.ok || checked.kind !== 'playlist') {
    return '';
  }
  const slug = new URL(checked.url).pathname.split('/')[3] || '';
  let words = slug;
  try {
    words = decodeURIComponent(slug);
  } catch {
    // keep it as it is
  }
  return words.replace(/[-_\s]+/g, ' ').trim().slice(0, 200);
}

/** The player address that lists a person's likes, built from their number alone. */
function likesWidgetUrl(userId) {
  if (!validTrackId(userId)) {
    throw new RangeError('not a user number');
  }
  return `https://api.soundcloud.com/users/${userId}/favorites`;
}

module.exports = {
  classify,
  isSoundCloudPage,
  validTrackId,
  apiTrackUrl,
  widgetSrc,
  resolveShort,
  profileFromOembed,
  fetchProfile,
  playlistFromOembed,
  fetchPlaylist,
  playlistNameFromUrl,
  likesWidgetUrl,
  HOSTS,
};
