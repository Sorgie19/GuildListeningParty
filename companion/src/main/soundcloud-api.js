'use strict';

// The signed-in player's own lists, from SoundCloud's public API.
//
// Every request carries `Authorization: OAuth <token>`. Lists are fetched in
// pages (linked_partitioning) by following next_href, which must stay on the
// API's own host. What comes back is turned into the plain items the addon
// is sent: { kind: 'track', id, durationS, access, title, artist } and
// { kind: 'playlist', id, trackCount, title }.
//
// The API's object shapes were read from its documentation, not seen live:
// everything is read defensively, and an entry that cannot be understood is
// left out.

const { ACCESS, MAX_ITEMS, validId } = require('./messages');

const API = 'https://api.soundcloud.com';
const PAGE = 200;
const MAX_PAGES = 5;
const LIKES_CACHE_MS = 30 * 60 * 1000;
const LIST_CACHE_MS = 2 * 60 * 1000;
// SoundCloud allows an app 500 like-list requests a day in all. One copy of
// the app keeps far below that.
const LIKES_REQUESTS_PER_DAY = 40;
const DAY_MS = 24 * 60 * 60 * 1000;

function fail(code, message) {
  const error = new Error(message || code);
  error.code = code;
  return error;
}

/** The number at the end of "soundcloud:tracks:123", or of a plain id. */
function idOf(thing) {
  if (!thing) {
    return null;
  }
  const source = thing.urn !== undefined ? thing.urn : thing.id;
  const match = /(\d+)$/.exec(String(source === undefined ? '' : source));
  const id = match ? Number(match[1]) : NaN;
  return validId(id) ? id : null;
}

function accessOf(track) {
  if (track.access === 'preview') {
    return ACCESS.PREVIEW;
  }
  if (track.access === 'blocked') {
    return ACCESS.BLOCKED;
  }
  return ACCESS.PLAYABLE;
}

function toTrack(entry) {
  // A like may come wrapped: { track: {...}, liked_at }.
  const track = entry && typeof entry.track === 'object' && entry.track ? entry.track : entry;
  const id = idOf(track);
  const durationMs = track ? Number(track.duration) : NaN;
  if (id === null || !(durationMs > 0)) {
    return null;
  }
  return {
    kind: 'track',
    id,
    durationS: Math.max(1, Math.ceil(durationMs / 1000)),
    access: accessOf(track),
    title: typeof track.title === 'string' ? track.title : '',
    artist: track.user && typeof track.user.username === 'string' ? track.user.username : '',
    permalink: typeof track.permalink_url === 'string' ? track.permalink_url : '',
  };
}

function toPlaylist(entry) {
  const playlist = entry && typeof entry.playlist === 'object' && entry.playlist ? entry.playlist : entry;
  const id = idOf(playlist);
  if (id === null) {
    return null;
  }
  const count = Number(playlist.track_count);
  return {
    kind: 'playlist',
    id,
    trackCount: Number.isInteger(count) && count >= 0 ? count : Array.isArray(playlist.tracks) ? playlist.tracks.length : 0,
    title: typeof playlist.title === 'string' ? playlist.title : '',
  };
}

class SoundCloudApi {
  /**
   * options: fetch, getToken({ force }) -> Promise<string>, now() in ms,
   * onTrack(item) called for every track seen (to remember its page).
   */
  constructor(options) {
    this.fetch = options.fetch;
    this.getToken = options.getToken;
    this.now = options.now || (() => Date.now());
    this.onTrack = options.onTrack || (() => {});
    this.cache = new Map(); // key -> { at, items }
    this.likeRequests = []; // times of like-list requests in the last day
  }

  forget() {
    this.cache.clear();
  }

  async _get(url, retried = false) {
    const token = await this.getToken({ force: retried });
    let response;
    try {
      response = await this.fetch(url, { headers: { authorization: `OAuth ${token}`, accept: 'application/json; charset=utf-8' } });
    } catch {
      throw fail('network', 'SoundCloud could not be reached');
    }
    if (response.status === 401 && !retried) {
      return this._get(url, true); // the token ended early: refresh once
    }
    if (response.status === 401) {
      throw fail('signedout', 'SoundCloud no longer accepts the sign-in');
    }
    if (response.status === 429) {
      throw fail('rate', 'SoundCloud asks to slow down');
    }
    if (response.status === 404) {
      throw fail('notfound', 'SoundCloud has nothing there');
    }
    if (!response.ok) {
      throw fail('failed', `SoundCloud answered ${response.status}`);
    }
    try {
      return await response.json();
    } catch {
      throw fail('failed', 'SoundCloud sent something unreadable');
    }
  }

  /** Follows a paged list to its end, or to 500 entries. */
  async _collect(path, query, convert, beforeRequest) {
    const params = new URLSearchParams({ ...query, linked_partitioning: 'true', limit: String(PAGE) });
    let url = `${API}${path}?${params.toString()}`;
    const items = [];
    for (let page = 0; page < MAX_PAGES && url && items.length < MAX_ITEMS; page++) {
      if (beforeRequest) {
        beforeRequest();
      }
      const data = await this._get(url);
      const collection = Array.isArray(data) ? data : data && Array.isArray(data.collection) ? data.collection : [];
      for (const entry of collection) {
        const item = convert(entry);
        if (item && items.length < MAX_ITEMS) {
          items.push(item);
          if (item.kind === 'track') {
            this.onTrack(item);
          }
        }
      }
      url = null;
      const next = data && typeof data.next_href === 'string' ? data.next_href : '';
      if (next) {
        try {
          const parsed = new URL(next);
          if (parsed.protocol === 'https:' && parsed.hostname === 'api.soundcloud.com') {
            url = parsed.toString();
          }
        } catch {
          url = null;
        }
      }
    }
    return items;
  }

  async _cached(key, lifetime, load) {
    const now = this.now();
    const hit = this.cache.get(key);
    if (hit && now - hit.at < lifetime) {
      return hit.items;
    }
    try {
      const items = await load();
      this.cache.set(key, { at: this.now(), items });
      return items;
    } catch (error) {
      if (hit && (error.code === 'rate' || error.code === 'network')) {
        return hit.items; // better an older list than none
      }
      throw error;
    }
  }

  async me() {
    const data = await this._get(`${API}/me`);
    return { username: data && typeof data.username === 'string' ? data.username : '', id: idOf(data) };
  }

  myPlaylists() {
    return this._cached('playlists', LIST_CACHE_MS, () => this._collect('/me/playlists', { show_tracks: 'false' }, toPlaylist));
  }

  /** Counts a like-list request against the app's daily budget. */
  _countLikeRequest() {
    const now = this.now();
    this.likeRequests = this.likeRequests.filter((at) => now - at < DAY_MS);
    if (this.likeRequests.length >= LIKES_REQUESTS_PER_DAY) {
      throw fail('rate', 'enough like-list requests for today');
    }
    this.likeRequests.push(now);
  }

  likedTracks() {
    return this._cached('likes', LIKES_CACHE_MS, () =>
      this._collect('/me/likes/tracks', {}, toTrack, () => this._countLikeRequest()),
    );
  }

  /**
   * What somebody liked, from a link to their profile: { id, name, items }.
   * Fails with 'notfound' when the link is not a person.
   */
  async userLikes(profileUrl) {
    const user = await this._get(`${API}/resolve?${new URLSearchParams({ url: profileUrl }).toString()}`);
    const id = idOf(user);
    if (id === null || (user.kind !== undefined && user.kind !== 'user')) {
      throw fail('notfound', 'that link is not a person');
    }
    const name = typeof user.username === 'string' ? user.username : '';
    const items = await this._cached(`userlikes:${id}`, LIKES_CACHE_MS, () =>
      this._collect(`/users/soundcloud:users:${id}/likes/tracks`, { access: 'playable,preview,blocked' }, toTrack, () =>
        this._countLikeRequest(),
      ),
    );
    return { id, name, items };
  }

  myTracks() {
    return this._cached('uploads', LIST_CACHE_MS, () => this._collect('/me/tracks', {}, toTrack));
  }

  followingTracks() {
    return this._cached('following', LIST_CACHE_MS, () => this._collect('/me/followings/tracks', {}, toTrack));
  }

  playlistTracks(id) {
    if (!validId(id)) {
      return Promise.reject(fail('failed', 'not a playlist id'));
    }
    return this._cached(`playlist:${id}`, LIST_CACHE_MS, async () => {
      const data = await this._get(`${API}/playlists/soundcloud:playlists:${id}?show_tracks=true`);
      const items = [];
      for (const entry of data && Array.isArray(data.tracks) ? data.tracks : []) {
        const item = toTrack(entry);
        if (item && items.length < MAX_ITEMS) {
          items.push(item);
          this.onTrack(item);
        }
      }
      return items;
    });
  }

  async searchTracks(query) {
    const text = String(query || '').trim().slice(0, 80);
    if (text === '') {
      return [];
    }
    // One page is plenty for a search.
    const params = new URLSearchParams({ q: text, linked_partitioning: 'true', limit: '50', access: 'playable,preview' });
    const data = await this._get(`${API}/tracks?${params.toString()}`);
    const collection = Array.isArray(data) ? data : data && Array.isArray(data.collection) ? data.collection : [];
    const items = [];
    for (const entry of collection) {
      const item = toTrack(entry);
      if (item) {
        items.push(item);
        this.onTrack(item);
      }
    }
    return items;
  }
}

module.exports = { SoundCloudApi, idOf, toTrack, toPlaylist, API };
