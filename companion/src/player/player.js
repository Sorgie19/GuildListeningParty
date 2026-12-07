'use strict';

// The hidden player window. It holds SoundCloud's own embedded player, three
// times: two decks that play the programme (one sounding, one loading the
// next song), and a third that never plays and only looks up what a pasted
// link is. The main process sends commands through `window.glp` (preload.js)
// and gets reports back the same way. Every address loaded here is built
// from a number, or was checked by the main process first.

/* global SC, glp */

(function () {
  const WIDGET = 'https://w.soundcloud.com/player/';
  const TRACK_API = 'https://api.soundcloud.com/tracks/';
  const LOOKUP_MS = 12000;
  const PLAYLIST_FILL_MS = 8000;
  const OPTIONS = {
    auto_play: false,
    buying: false,
    sharing: false,
    download: false,
    show_comments: false,
    show_artwork: true,
    show_user: true,
    single_active: false,
    visual: false,
  };

  function widgetUrl(url) {
    const query = new URLSearchParams({ url });
    for (const [key, value] of Object.entries(OPTIONS)) {
      query.set(key, String(value));
    }
    return `${WIDGET}?${query.toString()}`;
  }

  function trackUrl(id) {
    if (!Number.isSafeInteger(id) || id < 1) {
      throw new RangeError('not a track number');
    }
    return TRACK_API + id;
  }

  /** An iframe for the widget. Created when first needed. */
  function makeFrame(className) {
    const frame = document.createElement('iframe');
    frame.className = className;
    frame.setAttribute('allow', 'autoplay');
    frame.setAttribute('scrolling', 'no');
    frame.setAttribute('title', 'SoundCloud player');
    document.getElementById('decks').appendChild(frame);
    return frame;
  }

  /** What the widget says about a sound; its shape is not documented, so read with care. */
  function describe(sound) {
    if (!sound || typeof sound !== 'object') {
      return null;
    }
    return {
      id: Number(sound.id),
      durationMs: Number(sound.duration),
      title: typeof sound.title === 'string' ? sound.title : '',
      artist: sound.user && typeof sound.user.username === 'string' ? sound.user.username : '',
      permalink: typeof sound.permalink_url === 'string' ? sound.permalink_url : '',
    };
  }

  // -------------------------------------------------------------------------
  // Decks
  // -------------------------------------------------------------------------

  function makeDeck(index) {
    let frame = null;
    let widget = null;
    let trackId = 0;
    let generation = 0;

    function report(type, extra) {
      if (trackId) {
        glp.send({ kind: 'deck', deck: index, event: Object.assign({ type, trackId }, extra || {}) });
      }
    }

    function announceReady(forGeneration) {
      if (forGeneration !== generation) {
        return;
      }
      widget.getDuration((durationMs) => {
        widget.getCurrentSound((sound) => {
          if (forGeneration !== generation) {
            return;
          }
          const info = describe(sound);
          report('ready', { durationMs: Number(durationMs), permalink: info ? info.permalink : '' });
        });
      });
    }

    function bind() {
      const events = SC.Widget.Events;
      widget.bind(events.PLAY, () => report('play'));
      widget.bind(events.PAUSE, () => report('pause'));
      widget.bind(events.FINISH, () => report('finish'));
      widget.bind(events.PLAY_PROGRESS, (data) => {
        report('progress', { positionMs: data && Number(data.currentPosition) });
      });
      widget.bind(events.ERROR, () => report('error', { reason: 2 }));
    }

    return {
      load(id) {
        trackId = id;
        generation += 1;
        const mine = generation;
        const url = trackUrl(id);
        if (!widget) {
          frame = makeFrame('deck');
          frame.src = widgetUrl(url);
          widget = SC.Widget(frame);
          bind();
          widget.bind(SC.Widget.Events.READY, () => announceReady(generation));
        } else {
          widget.load(url, Object.assign({}, OPTIONS, { callback: () => announceReady(mine) }));
        }
        frame.classList.remove('idle');
      },
      play() {
        if (widget) {
          widget.play();
        }
      },
      pause() {
        if (widget) {
          widget.pause();
        }
      },
      seek(ms) {
        if (widget) {
          widget.seekTo(ms);
        }
      },
      volume(value) {
        if (widget) {
          widget.setVolume(value);
        }
      },
    };
  }

  const decks = [makeDeck(0), makeDeck(1)];

  // -------------------------------------------------------------------------
  // Looking up links
  // -------------------------------------------------------------------------

  const lookups = [];
  let resolverFrame = null;
  let resolver = null;
  let busy = false;
  let current = null; // finishes the lookup under way

  function answer(id, result) {
    glp.send({ kind: 'resolved', id, result });
  }

  function readTrack(job, done) {
    resolver.getCurrentSound((sound) => {
      const track = describe(sound);
      done(track && track.id > 0 && track.durationMs > 0 ? { ok: true, kind: 'track', track } : { ok: false, reason: 'notfound' });
    });
  }

  /** A playlist's sounds can arrive a few at a time: wait until they are all described. */
  function readPlaylist(job, done) {
    const started = Date.now();
    const look = () => {
      resolver.getSounds((sounds) => {
        const list = Array.isArray(sounds) ? sounds.map(describe) : [];
        const complete = list.length > 0 && list.every((sound) => sound && sound.title && sound.durationMs > 0);
        if (complete || Date.now() - started > PLAYLIST_FILL_MS) {
          resolver.getCurrentSound(() => {
            const tracks = list.filter((sound) => sound && sound.id > 0 && sound.durationMs > 0);
            done(tracks.length > 0 ? { ok: true, kind: 'playlist', title: job.title || '', tracks } : { ok: false, reason: 'notfound' });
          });
        } else {
          setTimeout(look, 400);
        }
      });
    };
    look();
  }

  function next() {
    if (busy || lookups.length === 0) {
      return;
    }
    busy = true;
    const job = lookups.shift();
    let finished = false;
    const done = (result) => {
      if (finished) {
        return;
      }
      finished = true;
      current = null;
      clearTimeout(timer);
      answer(job.id, result);
      busy = false;
      next();
    };
    const timer = setTimeout(() => done({ ok: false, reason: 'notfound' }), LOOKUP_MS + PLAYLIST_FILL_MS);
    const read = () => (job.kind === 'playlist' ? readPlaylist(job, done) : readTrack(job, done));
    if (!resolver) {
      resolverFrame = makeFrame('resolver');
      resolverFrame.src = widgetUrl(job.url);
      resolver = SC.Widget(resolverFrame);
      resolver.bind(SC.Widget.Events.ERROR, () => {
        if (current) {
          current({ ok: false, reason: 'notfound' });
        }
      });
      resolver.bind(SC.Widget.Events.READY, () => read());
    } else {
      resolver.load(job.url, Object.assign({}, OPTIONS, { callback: read }));
    }
    current = done;
  }

  // -------------------------------------------------------------------------
  // Commands from the main process
  // -------------------------------------------------------------------------

  glp.onCommand((command) => {
    if (!command || typeof command !== 'object') {
      return;
    }
    const deck = decks[command.deck];
    try {
      switch (command.op) {
        case 'load':
          if (deck) {
            deck.load(command.trackId);
          }
          break;
        case 'play':
          if (deck) {
            deck.play();
          }
          break;
        case 'pause':
          if (deck) {
            deck.pause();
          }
          break;
        case 'seek':
          if (deck) {
            deck.seek(command.ms);
          }
          break;
        case 'volume':
          if (deck) {
            deck.volume(command.value);
          }
          break;
        case 'resolve':
          lookups.push({ id: command.id, url: String(command.url), kind: command.kind });
          next();
          break;
        default:
          break;
      }
    } catch (error) {
      if (deck) {
        glp.send({ kind: 'deck', deck: command.deck, event: { type: 'error', trackId: command.trackId, reason: 1 } });
      }
    }
  });

  glp.send({ kind: 'ready' });
})();
