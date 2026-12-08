'use strict';

// Glue: what the addon says through the bridge, and what the app does about
// it. Everything it needs is passed in, so the tests run it without Electron.
//
//   bridge      Bridge (events: message, active, down)
//   programme   Programme
//   resolver    { resolve(url, kind) } -> Promise of
//                 { ok: true, kind: 'track', track: { id, durationMs, title, artist, permalink } }
//                 { ok: true, kind: 'playlist', title, tracks: [ the same ] }
//                 { ok: false, reason: 'notfound' | 'failed' }
//   auth        Auth        api   SoundCloudApi
//   global      GlobalRoom (global.js): the global room; optional
//   openExternal(url)       fetch (short links, oEmbed)
//   version     "0.1.0"     localNow () => monotonic ms

const {
  encodeDown,
  decodeUp,
  parseVersion,
  PROTOCOL,
  RESOLVED,
  ITEMS,
  LIST,
  PLAYER,
  REASON,
  MAX_LANE_MESSAGE,
  MAX_BULK_MESSAGE,
  validId,
} = require('./messages');
const { classify, resolveShort, isSoundCloudPage, fetchProfile, fetchPlaylist, playlistNameFromUrl, likesWidgetUrl } = require('./soundcloud-url');

const MAX_PERMALINKS = 1000;

class Controller {
  constructor(options) {
    this.programme = options.programme;
    this.resolver = options.resolver;
    this.auth = options.auth;
    this.api = options.api;
    this.global = options.global || null;
    this.openExternal = options.openExternal || (() => {});
    this.fetch = options.fetch;
    this.version = parseVersion(options.version);
    this.localNow = options.localNow;
    this.onChange = options.onChange || (() => {});
    this.bridge = null;
    this.username = '';
    this.permalinks = new Map(); // track id -> its page, as the widget reported it
    this.playerStatus = { player: PLAYER.IDLE, track: 0, reason: REASON.NONE };
    this.lastClockKnown = false;
  }

  /** The HELLO for a link; given to the Bridge as its `hello` option. */
  hello() {
    return encodeDown.hello({
      ...this.version,
      signedIn: this.signedIn,
      signInAvailable: Boolean(this.auth && this.auth.configured),
      globalAvailable: Boolean(this.global && this.global.available),
    });
  }

  get signedIn() {
    return Boolean(this.auth && this.auth.signedIn);
  }

  attach(bridge) {
    this.bridge = bridge;
    bridge.on('message', (link, bytes, seenAt) => {
      this._onMessage(link, bytes, seenAt).catch(() => {});
    });
    bridge.on('active', (link) => this._onActive(link));
    bridge.on('down', (link) => {
      if (this.global) {
        this.global.linkDown(link);
      }
      this.onChange();
    });
    bridge.on('up', () => this.onChange());
  }

  /** Realm time for the programme: that of the link being played. */
  realmNow() {
    const link = this.bridge && this.bridge.active;
    return link ? link.clock.realmNow(this.localNow()) : null;
  }

  // -------------------------------------------------------------------------
  // Out
  // -------------------------------------------------------------------------

  _sendStatus(link) {
    if (!link || link.state === 'down') {
      return;
    }
    const mine = link === this.bridge.active;
    const status = mine ? this.playerStatus : { player: PLAYER.IDLE, track: 0, reason: REASON.NONE };
    link.send(encodeDown.status({ ...status, signedIn: this.signedIn, clockKnown: link.clock.known }), { key: 'status' });
  }

  _sendAccount(link) {
    if (!link || link.state === 'down') {
      return;
    }
    link.send(encodeDown.account({ signedIn: this.signedIn, username: this.username }), { key: 'account' });
  }

  _everyLink(action) {
    if (!this.bridge) {
      return;
    }
    for (const link of this.bridge.links.values()) {
      if (link.alive) {
        action(link);
      }
    }
  }

  /** The player's status changed (Programme.onStatus). */
  onPlayerStatus(status) {
    this.playerStatus = status;
    this._sendStatus(this.bridge && this.bridge.active);
    this.onChange();
  }

  /** Signed in or out: tell every game that is listening. */
  async accountChanged() {
    if (this.signedIn) {
      try {
        const me = await this.api.me();
        this.username = me.username || '';
      } catch {
        this.username = this.username || '';
      }
    } else {
      this.username = '';
      if (this.api && this.api.forget) {
        this.api.forget();
      }
    }
    this._everyLink((link) => {
      this._sendAccount(link);
      this._sendStatus(link);
    });
    this.onChange();
  }

  /** The browser came back from SoundCloud's sign-in page. */
  async handleRedirect(url) {
    const result = await this.auth.handleRedirect(url);
    await this.accountChanged();
    return result;
  }

  _sendItems(link, req, items) {
    const whole = encodeDown.items({ req, items, maxBytes: MAX_BULK_MESSAGE });
    const inPieces = () => {
      for (const piece of encodeDown.items({ req, items, maxBytes: MAX_LANE_MESSAGE })) {
        link.send(piece);
      }
    };
    if (whole.length === 1) {
      return link.sendLarge(whole[0], inPieces);
    }
    inPieces();
    return Promise.resolve('lane');
  }

  _sendItemsStatus(link, req, status) {
    link.send(encodeDown.itemsRaw({ req, status, body: '' }));
  }

  notePermalink(track, permalink) {
    if (!validId(track) || typeof permalink !== 'string' || !isSoundCloudPage(permalink)) {
      return;
    }
    this.permalinks.delete(track);
    this.permalinks.set(track, permalink);
    while (this.permalinks.size > MAX_PERMALINKS) {
      this.permalinks.delete(this.permalinks.keys().next().value);
    }
  }

  // -------------------------------------------------------------------------
  // In
  // -------------------------------------------------------------------------

  _onActive(link) {
    this.programme.setState(link && link.data.state ? link.data.state : null);
    this._sendStatus(link);
    this.onChange();
  }

  async _onMessage(link, bytes, seenAt) {
    const message = decodeUp(bytes);
    if (!message) {
      return; // unknown or malformed: ignored
    }
    switch (message.type) {
      case 'HELLO':
        link.addonVersion = `${message.major}.${message.minor}.${message.patch}`;
        link.slotsLeft = message.proto === PROTOCOL ? message.slotsLeft : 0;
        // A new session of the addon says again which global station it
        // follows, if any.
        if (this.global) {
          this.global.linkReset(link);
        }
        // What was playing plays on (an interface reload must not cut the
        // music): the new session's first STATE says what it wants.
        this._sendAccount(link);
        this._sendStatus(link);
        this.onChange();
        break;
      case 'PING': {
        const before = link.clock.known;
        link.clock.addPing({ stampMs: message.realmMs, localMs: seenAt, calibrated: message.calibrated });
        if (link.clock.known !== before) {
          this._sendStatus(link);
        }
        if (link === this.bridge.active) {
          this.programme.tick();
        }
        break;
      }
      case 'STATE':
        link.data.state = message;
        if (link === this.bridge.active) {
          this.programme.setState(message);
        }
        break;
      case 'RESOLVE':
        await this._resolve(link, message);
        break;
      case 'OPEN': {
        const page = this.permalinks.get(message.track);
        if (page && isSoundCloudPage(page)) {
          this.openExternal(page);
        }
        break;
      }
      case 'BULKACK':
        this.bridge.bulk.onAck(link, message);
        break;
      case 'SIGNIN':
        if (this.auth && this.auth.configured) {
          this.auth.begin();
        } else {
          this._sendAccount(link);
        }
        break;
      case 'SIGNOUT':
        if (this.auth) {
          await this.auth.signOut();
        }
        await this.accountChanged();
        break;
      case 'LIST':
        await this._list(link, message);
        break;
      case 'SEARCH':
        await this._answerWithItems(link, message.req, () => this.api.searchTracks(message.query));
        break;
      case 'GSEND':
        this._globalSend(link, message.text);
        break;
      case 'GFOLLOW':
        if (this.global) {
          this.global.follow(link, message.station);
          this.onChange();
        }
        break;
      case 'GLIST': {
        const items = this.global ? await this.global.list() : null;
        if (items === null) {
          this._sendItemsStatus(link, message.req, ITEMS.FAILED);
        } else {
          await this._sendItems(link, message.req, items);
        }
        break;
      }
      case 'GREPORT':
        if (this.global) {
          await this.global.report(message.station, message.reason);
        }
        break;
      default:
        break;
    }
  }

  /** A station-protocol message for the global room (docs/GLOBAL.md, section 2). */
  _globalSend(link, text) {
    if (!this.global) {
      return;
    }
    const type = text.split(';')[1];
    if (type === 'L') {
      this.global.listen(text);
    } else if (type === 'Q') {
      this.global.repeat(link);
    } else {
      this.global.publish(link, text);
    }
  }

  async _resolve(link, { req, url }) {
    const refuse = (status) => link.send(encodeDown.resolved({ req, status }));
    let target = classify(url);
    try {
      if (target.ok && target.kind === 'short') {
        target = await resolveShort(target.url, this.fetch);
      }
    } catch {
      refuse(RESOLVED.FAILED);
      return;
    }
    if (!target.ok) {
      refuse(target.reason === 'notsoundcloud' ? RESOLVED.NOT_SOUNDCLOUD : RESOLVED.NOT_PLAYABLE);
      return;
    }
    if (target.kind === 'likes') {
      await this._resolveLikes(link, req, target.url);
      return;
    }
    // SoundCloud's player does not say what a playlist is called: its name
    // and number come from the embed service, looked up meanwhile.
    const about = target.kind === 'playlist' ? this._aboutPlaylist(target.url) : null;
    let result;
    try {
      result = await this.resolver.resolve(target.url, target.kind);
    } catch {
      result = { ok: false, reason: 'failed' };
    }
    if (!result || !result.ok) {
      refuse(result && result.reason === 'notfound' ? RESOLVED.NOT_FOUND : RESOLVED.FAILED);
      return;
    }
    const describe = (track) => ({
      kind: 'track',
      id: track.id,
      durationS: Math.max(1, Math.ceil((track.durationMs || 0) / 1000)),
      access: 0,
      title: track.title || '',
      artist: track.artist || '',
    });
    if (result.kind === 'playlist') {
      const tracks = (result.tracks || []).filter((track) => track && validId(track.id) && track.durationMs > 0);
      for (const track of tracks) {
        this.notePermalink(track.id, track.permalink);
      }
      if (tracks.length === 0) {
        refuse(RESOLVED.NOT_FOUND);
        return;
      }
      const info = (await about) || {};
      // `track` carries the playlist's own number, so that the addon knows
      // it again whatever it is called (older addons ignore it).
      link.sendLarge(
        encodeDown.resolved({
          req,
          status: RESOLVED.PLAYLIST,
          track: info.id || 0,
          title: result.title || info.title || playlistNameFromUrl(target.url),
        }),
      );
      this._sendItems(link, req, tracks.map(describe));
      return;
    }
    const track = result.track;
    if (!track || !validId(track.id) || !(track.durationMs > 0)) {
      refuse(RESOLVED.NOT_FOUND);
      return;
    }
    this.notePermalink(track.id, track.permalink);
    const item = describe(track);
    link.sendLarge(
      encodeDown.resolved({
        req,
        status: RESOLVED.TRACK,
        track: item.id,
        durationS: item.durationS,
        title: item.title,
        artist: item.artist,
      }),
    );
  }

  /** What oEmbed says about a playlist: { id, title }, or null. Never fails. */
  async _aboutPlaylist(url) {
    try {
      const info = await fetchPlaylist(url, this.fetch);
      return info && validId(info.id) ? info : null;
    } catch {
      return null;
    }
  }

  /**
   * Somebody's likes, from a link to their profile: through the API when
   * the player is signed in, and otherwise through oEmbed and SoundCloud's
   * player, which may only give their most recent likes.
   */
  async _likes(profileUrl) {
    if (this.signedIn && this.api && this.api.userLikes) {
      try {
        const { id, name, items } = await this.api.userLikes(profileUrl);
        for (const item of items) {
          this.notePermalink(item.id, item.permalink);
        }
        return { ok: true, id, name, items };
      } catch (error) {
        if (error && error.code === 'notfound') {
          return { ok: false, reason: 'notfound' };
        }
        // Signed out meanwhile, or over the budget: the player way still works.
      }
    }
    let profile = null;
    try {
      profile = await fetchProfile(profileUrl, this.fetch);
    } catch {
      return { ok: false, reason: 'failed' };
    }
    if (!profile) {
      return { ok: false, reason: 'notfound' };
    }
    let result;
    try {
      result = await this.resolver.resolve(likesWidgetUrl(profile.id), 'playlist');
    } catch {
      result = { ok: false, reason: 'failed' };
    }
    if (!result || !result.ok) {
      return { ok: false, reason: result && result.reason === 'notfound' ? 'notfound' : 'failed' };
    }
    const items = [];
    for (const track of result.tracks || []) {
      if (track && validId(track.id) && track.durationMs > 0) {
        this.notePermalink(track.id, track.permalink);
        items.push({
          kind: 'track',
          id: track.id,
          durationS: Math.max(1, Math.ceil(track.durationMs / 1000)),
          access: 0,
          title: track.title || '',
          artist: track.artist || '',
        });
      }
    }
    return { ok: true, id: profile.id, name: profile.name, items };
  }

  async _resolveLikes(link, req, profileUrl) {
    const result = await this._likes(profileUrl);
    const tracks = result.ok ? result.items.filter((item) => item.kind === 'track') : [];
    if (!result.ok || tracks.length === 0) {
      link.send(encodeDown.resolved({ req, status: result.ok || result.reason === 'notfound' ? RESOLVED.NOT_FOUND : RESOLVED.FAILED }));
      return;
    }
    // `track` carries the person's own number, as for a playlist.
    const id = validId(result.id) ? result.id : 0;
    link.sendLarge(encodeDown.resolved({ req, status: RESOLVED.LIKES, track: id, title: result.name || '' }));
    await this._sendItems(link, req, tracks);
  }

  async _answerWithItems(link, req, fetchItems) {
    if (!this.signedIn) {
      this._sendItemsStatus(link, req, ITEMS.NOT_SIGNED_IN);
      return;
    }
    let items;
    try {
      items = await fetchItems();
    } catch (error) {
      if (error && error.code === 'signedout') {
        await this.accountChanged();
        this._sendItemsStatus(link, req, ITEMS.NOT_SIGNED_IN);
      } else {
        this._sendItemsStatus(link, req, ITEMS.FAILED);
      }
      return;
    }
    await this._sendItems(link, req, items);
  }

  _list(link, { req, kind, playlist }) {
    const sources = {
      [LIST.PLAYLISTS]: () => this.api.myPlaylists(),
      [LIST.LIKES]: () => this.api.likedTracks(),
      [LIST.UPLOADS]: () => this.api.myTracks(),
      [LIST.PLAYLIST_TRACKS]: () => this.api.playlistTracks(playlist),
      [LIST.FOLLOWING]: () => this.api.followingTracks(),
    };
    return this._answerWithItems(link, req, sources[kind]);
  }
}

module.exports = { Controller };
