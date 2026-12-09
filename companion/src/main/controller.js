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
//   video       the YouTube player (youtube-host.js); optional. Without one
//                 the app does not say it plays YouTube, and a YouTube link
//                 is no link.
//                 lengthOf(video) -> Promise of { ok: true, durationS } or
//                   { ok: false, reason }; videosOf(list) -> Promise of
//                   { ok: true, videos } or { ok: false, reason };
//                   cancel(promise) gives a lookup up (optional)
//   openExternal(url)       fetch (short links, oEmbed)
//   version     "0.1.0"     localNow () => monotonic ms
//   timers      { setTimeout, clearTimeout }: for a playlist's five seconds

const {
  encodeDown,
  decodeUp,
  parseVersion,
  PROTOCOL,
  RESOLVED,
  ITEMS,
  LIST,
  ACCESS,
  PLAYER,
  REASON,
  MAX_LANE_MESSAGE,
  MAX_BULK_MESSAGE,
  validId,
} = require('./messages');
const { classify, resolveShort, isSoundCloudPage, fetchProfile, fetchPlaylist, playlistNameFromUrl, likesWidgetUrl } = require('./soundcloud-url');
const youtube = require('./youtube-url');

const MAX_PERMALINKS = 1000;
const MAX_VIDEOS = 256;
// A YouTube playlist (docs/YOUTUBE.md, section 3): its first hundred videos,
// told ten at a time, and never more than five seconds without a word.
const MAX_LIST_VIDEOS = 100;
const LIST_BATCH = 10;
const LIST_QUIET_MS = 5000;
const FAILED = Object.freeze({ ok: false, reason: 'failed' });

class Controller {
  constructor(options) {
    this.programme = options.programme;
    this.resolver = options.resolver;
    this.auth = options.auth;
    this.api = options.api;
    this.global = options.global || null;
    this.video = options.video || null;
    this.openExternal = options.openExternal || (() => {});
    this.fetch = options.fetch;
    this.version = parseVersion(options.version);
    this.localNow = options.localNow;
    this.timers = options.timers || { setTimeout, clearTimeout };
    this.onChange = options.onChange || (() => {});
    this.bridge = null;
    this.username = '';
    this.permalinks = new Map(); // track id -> its page, as the widget reported it
    this.videos = new Map(); // a YouTube track -> its video, as the addon named it (VIDEO)
    this.lookups = Promise.resolve(); // YouTube links are looked up one after the other
    this.sessions = new WeakMap(); // a link -> how many sessions of the addon it has seen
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
      youtubeAvailable: Boolean(this.video),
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

  /**
   * "This number is that video" (docs/YOUTUBE.md): believed only when the
   * number is that video's, so nobody can make a number mean another video.
   * The newest 256 are kept; saying one again is harmless.
   */
  noteVideo(track, video) {
    if (!youtube.isVideoId(video) || youtube.trackOf(video) !== track) {
      return false;
    }
    this.videos.delete(track);
    this.videos.set(track, video);
    while (this.videos.size > MAX_VIDEOS) {
      this.videos.delete(this.videos.keys().next().value);
    }
    return true;
  }

  /** The video the addon named for a track, or null. Given to the Programme. */
  videoOf(track) {
    return this.videos.get(track) || null;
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
        this.sessions.set(link, (this.sessions.get(link) || 0) + 1);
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
      case 'VIDEO':
        // A STATE that names the track may have come first (on the lane a
        // waiting STATE is replaced by a newer one): the newest STATE is
        // looked at again, so that the video starts as soon as it is known.
        if (this.noteVideo(message.track, message.video)) {
          this.programme.tick();
        }
        break;
      case 'OPEN': {
        if (youtube.isYouTubeTrack(message.track)) {
          // Only an address built here, from an id that was checked.
          const video = this.videos.get(message.track);
          if (video) {
            this.openExternal(youtube.watchUrl(video));
          }
          break;
        }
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
    if (this.video) {
      const pasted = youtube.classify(url);
      if (pasted.ok) {
        // One at a time: the player looks one thing up at once, and a playlist
        // takes a while. A link pasted meanwhile waits its turn.
        const lookUp = () => (pasted.kind === 'playlist' ? this._resolveList(link, req, pasted.list) : this._resolveVideo(link, req, pasted.video));
        const turn = this.lookups.then(lookUp).catch(() => {});
        this.lookups = turn;
        await turn;
        return;
      }
      if (pasted.reason === 'notplayable') {
        refuse(RESOLVED.NOT_PLAYABLE); // on YouTube, but neither a video nor a playlist
        return;
      }
    }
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

  /**
   * A pasted YouTube link: its title and its channel's name from YouTube's
   * embed service, its length from the app's own player, which cues it and
   * plays nothing (docs/YOUTUBE.md, sections 3 and 4). Both are asked at
   * once; neither is given more than ten seconds.
   */
  async _resolveVideo(link, req, video) {
    const refuse = (status) => link.send(encodeDown.resolved({ req, status }));
    const length = this._lengthOf(video);
    const about = await this._aboutVideo(video);
    if (!about.ok) {
      this._giveUp(length); // nobody waits for its length any more
      const statuses = { unplayable: RESOLVED.VIDEO_UNPLAYABLE, notfound: RESOLVED.NOT_FOUND };
      refuse(statuses[about.reason] || RESOLVED.FAILED);
      return;
    }
    const measured = await length.answer;
    if (!measured || !measured.ok) {
      refuse(measured && measured.reason === 'unplayable' ? RESOLVED.VIDEO_UNPLAYABLE : RESOLVED.FAILED);
      return;
    }
    const durationS = Math.ceil(measured.durationS);
    if (!Number.isInteger(durationS) || durationS < 1 || durationS > 0xffffff) {
      refuse(RESOLVED.FAILED);
      return;
    }
    link.sendLarge(
      encodeDown.resolved({
        req,
        status: RESOLVED.VIDEO,
        track: youtube.trackOf(video),
        durationS,
        title: about.title,
        artist: about.artist,
        video,
      }),
    );
  }

  /** What YouTube's embed service says about a video. Never throws. */
  async _aboutVideo(video) {
    try {
      return await youtube.fetchVideo(video, this.fetch);
    } catch {
      return FAILED;
    }
  }

  /** Asks the player how long a video is: `answer` never throws, `asked` is what to give it up by. */
  _lengthOf(video) {
    try {
      const asked = this.video.lengthOf(video);
      return { asked, answer: Promise.resolve(asked).catch(() => FAILED) };
    } catch {
      return { asked: null, answer: Promise.resolve(FAILED) };
    }
  }

  _giveUp(length) {
    if (length.asked && typeof this.video.cancel === 'function') {
      this.video.cancel(length.asked);
    }
  }

  /**
   * A pasted YouTube playlist (docs/YOUTUBE.md, section 3). Its videos come
   * from the app's player, which cues the playlist and plays nothing; its
   * name from YouTube's embed service, and it goes on nameless without one.
   * The addon is told at once that it is a playlist (RESOLVED 9), and then
   * its first hundred videos as they are found out, one after the other:
   * ten to a message, and a message at least every five seconds, so that
   * the addon, which gives up after fifteen seconds of silence, always
   * hears something. The last message says that it is the last.
   */
  async _resolveList(link, req, list) {
    const refuse = (status) => link.send(encodeDown.resolved({ req, status }));
    const session = this.sessions.get(link);
    const naming = Promise.resolve()
      .then(() => youtube.fetchList(list, this.fetch))
      .catch(() => FAILED);
    let found;
    try {
      found = await this.video.videosOf(list);
    } catch {
      found = FAILED;
    }
    const name = await naming;
    const videos = found && found.ok && Array.isArray(found.videos) ? found.videos.filter(youtube.isVideoId).slice(0, MAX_LIST_VIDEOS) : [];
    if (videos.length === 0) {
      // No videos, or the player refuses the list: not found. Failed, when
      // it is YouTube that cannot be reached (or the window was closed).
      const reason = found && !found.ok ? found.reason : '';
      const silent = reason === 'timeout' || reason === 'failed';
      const unreachable = reason === 'offline' || reason === 'closed' || (silent && !name.ok && name.reason === 'failed');
      refuse(unreachable ? RESOLVED.FAILED : RESOLVED.NOT_FOUND);
      return;
    }
    link.sendLarge(
      encodeDown.resolved({ req, status: RESOLVED.VIDEO_LIST, title: name.ok ? name.title : '', artist: name.ok ? name.artist : '', list }),
    );
    const ready = []; // found out, and not told yet
    let told = 0;
    let quiet = null;
    const tell = (last) => {
      if (quiet !== null) {
        this.timers.clearTimeout(quiet);
        quiet = null;
      }
      const items = ready.splice(0);
      told += items.length;
      for (const message of encodeDown.items({ req, items, maxBytes: MAX_LANE_MESSAGE, more: !last })) {
        link.sendLarge(message);
      }
      if (!last) {
        // Five seconds on, whatever there is by then is told, be it nothing.
        quiet = this.timers.setTimeout(() => {
          quiet = null;
          tell(false);
        }, LIST_QUIET_MS);
      }
    };
    quiet = this.timers.setTimeout(() => {
      quiet = null;
      tell(false);
    }, LIST_QUIET_MS);
    let listening = true;
    for (let index = 0; index < videos.length; index++) {
      const item = await this._listItem(videos[index]);
      listening = link.state !== 'down' && this.sessions.get(link) === session;
      if (item === null || !listening) {
        break; // it cannot go on, or nobody listens any more: the list ends with what there is
      }
      ready.push(item);
      if (ready.length >= LIST_BATCH && index < videos.length - 1) {
        tell(false); // the last ones go with the message that says it is the last
      }
    }
    if (quiet !== null) {
      this.timers.clearTimeout(quiet);
      quiet = null;
    }
    if (!listening) {
      return;
    }
    if (told + ready.length === 0) {
      link.sendLarge(encodeDown.itemsRaw({ req, status: ITEMS.FAILED }));
    } else {
      tell(true);
    }
  }

  /**
   * One video of a playlist, as a line of its list: its title and channel
   * from YouTube's embed service, its length from the player, both asked at
   * once. A video that cannot be played outside YouTube, or whose length
   * does not come, is listed as blocked, a second long, with whatever title
   * is known. null when the lookup cannot go on: the window was closed, or
   * YouTube cannot be reached.
   */
  async _listItem(video) {
    const blocked = { kind: 'video', video, durationS: 1, access: ACCESS.BLOCKED, title: '', artist: '' };
    const length = this._lengthOf(video);
    const about = await this._aboutVideo(video);
    if (!about.ok && about.reason !== 'failed') {
      this._giveUp(length); // refused: its length is of no use, and the player is free for the next
      return blocked;
    }
    const measured = await length.answer;
    const reason = measured && !measured.ok ? measured.reason : '';
    if (reason === 'closed' || reason === 'offline' || (reason === 'timeout' && !about.ok)) {
      return null;
    }
    const title = about.ok ? about.title : '';
    const artist = about.ok ? about.artist : '';
    const durationS = measured && measured.ok ? Math.ceil(measured.durationS) : 0;
    if (!Number.isInteger(durationS) || durationS < 1 || durationS > 0xffffff) {
      return { ...blocked, title, artist };
    }
    return { kind: 'video', video, durationS, access: ACCESS.PLAYABLE, title, artist };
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
