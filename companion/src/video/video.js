'use strict';

// The video window. It holds YouTube's own embedded player (the IFrame
// Player API) with YouTube's own controls, filling the window, and nothing
// else: nothing is drawn over it and it is never hidden. One player plays
// the programme's video. A second one appears beside it only while a
// pasted link is looked up (a video's length, a playlist's videos) and a
// video is loaded; that one is only ever cued, never played, and goes as
// soon as it has answered. The main
// process sends commands through `window.glp` (preload.js) and gets reports
// back the same way. Every video loaded here is named by an id the main
// process checked; no address comes from anywhere else.
//
// This page sets no timer of its own. A page that cannot be seen (its
// window minimised, or covered) is told so, and its timers are slowed down
// to one a second and less. So the page only ever answers: where the video
// is and how long a looked-up one is are asked by the main process, on the
// main process's timer, and what YouTube's player reports by itself is
// passed on as it comes.

/* global YT, glp */

(function () {
  const API = 'https://www.youtube.com/iframe_api';
  const STATES = { '-1': 'unstarted', 0: 'ended', 1: 'playing', 2: 'paused', 3: 'buffering', 5: 'cued' };
  const VIDEO_ID = /^[A-Za-z0-9_-]{11}$/;
  const LIST_ID = /^[A-Za-z0-9_-]{2,64}$/;
  const MAX_LIST = 200; // what YouTube's player gives of a playlist at most
  const holder = document.getElementById('players');
  const isVideo = (text) => typeof text === 'string' && VIDEO_ID.test(text);

  // -------------------------------------------------------------------------
  // YouTube's script
  // -------------------------------------------------------------------------

  let api = 'loading'; // then 'ready', or 'failed' when it could not be fetched
  const waiting = [];

  /** Runs `action` once YouTube's script is in, or is known to have failed. */
  function whenApi(action) {
    if (api === 'loading') {
      waiting.push(action);
    } else {
      action();
    }
  }

  function apiSettled(outcome) {
    api = outcome;
    for (const action of waiting.splice(0)) {
      action();
    }
  }

  window.onYouTubeIframeAPIReady = () => apiSettled('ready');

  /** A player of YouTube's, with its own controls, holding `video` cued, or the playlist `list`. */
  function makePlayer(video, startS, events, first, list) {
    const box = document.createElement('div');
    box.className = 'player';
    const target = document.createElement('div');
    box.appendChild(target);
    holder.insertBefore(box, first ? holder.firstChild : null);
    const vars = { autoplay: 0, controls: 1, playsinline: 1, rel: 0 };
    if (startS >= 1) {
      vars.start = Math.floor(startS);
    }
    const options = { width: '100%', height: '100%', playerVars: vars, events };
    if (list) {
      vars.listType = 'playlist';
      vars.list = list;
    } else {
      options.videoId = video;
    }
    const player = new YT.Player(target, options);
    return { player, box };
  }

  function removePlayer(made) {
    try {
      made.player.destroy();
    } catch {
      // it was not whole yet
    }
    made.box.remove();
  }

  // -------------------------------------------------------------------------
  // The programme's player
  // -------------------------------------------------------------------------

  let deck = null; // { player, box, ready, first }
  let current = null; // { video, startS, announced }: what it should hold
  let volume = null; // { value, muted }, as last told

  function report(type, more) {
    if (current) {
      glp.send({ kind: 'player', event: Object.assign({ type, video: current.video }, more || {}) });
    }
  }

  /** False when the player says it holds another video than the one wanted. */
  function holds(player, video) {
    try {
      const data = player.getVideoData();
      return !data || !data.video_id || data.video_id === video;
    } catch {
      return true;
    }
  }

  function applyVolume() {
    if (deck && deck.ready && volume) {
      deck.player.setVolume(volume.value);
      if (volume.muted) {
        deck.player.mute();
      } else {
        deck.player.unMute();
      }
    }
  }

  /** Says once, for each video, that the player holds it cued. */
  function announce() {
    if (!deck || !deck.ready || !current || current.announced || !holds(deck.player, current.video)) {
      return;
    }
    current.announced = true;
    applyVolume();
    report('cued');
  }

  function cueCurrent() {
    deck.player.cueVideoById({ videoId: current.video, startSeconds: current.startS });
  }

  function createDeck() {
    const mine = { ready: false, first: current.video };
    deck = mine;
    Object.assign(
      mine,
      makePlayer(
        mine.first,
        current.startS,
        {
          onReady: () => {
            if (deck !== mine) {
              return;
            }
            mine.ready = true;
            if (current.video === mine.first) {
              announce();
            } else {
              cueCurrent(); // another video was asked for while this one loaded
            }
          },
          onStateChange: (event) => {
            if (deck !== mine || !mine.ready) {
              return;
            }
            if (event.data === 5) {
              announce();
            }
            report('state', { state: STATES[event.data], positionS: Number(mine.player.getCurrentTime()) });
          },
          onError: (event) => {
            if (deck === mine) {
              report('error', { code: event.data });
            }
          },
        },
        true,
      ),
    );
  }

  function cue(video, startS) {
    current = { video, startS: Number.isFinite(startS) && startS > 0 ? startS : 0, announced: false };
    if (deck) {
      if (deck.ready) {
        cueCurrent();
      }
      return; // a player still being made cues what is wanted when it is ready
    }
    whenApi(() => {
      if (!current || deck) {
        return;
      }
      if (api === 'failed') {
        report('error', { code: 'offline' });
      } else {
        createDeck();
      }
    });
  }

  function clear() {
    current = null;
    if (deck) {
      removePlayer(deck);
      deck = null;
    }
  }

  /** True once the video that is wanted is in the player. */
  function live() {
    return Boolean(deck && deck.ready && current && current.announced);
  }

  /** Where the video is: said when the main process asks, which it does twice a second. */
  function tellTime() {
    if (live()) {
      report('time', { state: STATES[deck.player.getPlayerState()], positionS: Number(deck.player.getCurrentTime()) });
    } else if (deck && deck.ready && current && deck.player.getPlayerState() === 5) {
      announce(); // cued, though the player did not say so (the same video cued again)
    }
  }

  // -------------------------------------------------------------------------
  // What a pasted link is: a video's length, a playlist's videos
  // -------------------------------------------------------------------------

  const lookups = [];
  let looking = null; // { id, video or list, made, ready }: the lookup under way

  function drop(job) {
    if (job.made) {
      removePlayer(job.made);
    }
  }

  function answer(job, result) {
    if (looking !== job) {
      return;
    }
    looking = null;
    drop(job);
    glp.send(Object.assign({ kind: 'lookup', id: job.id }, result));
    nextLookup();
  }

  /**
   * Answers a lookup once the player knows: a video's length, or the videos
   * of a playlist, which is a moment after it is cued. Looked at when the
   * player reports something, and whenever the main process asks.
   */
  function tell(job) {
    if (looking !== job || !job.ready) {
      return;
    }
    if (job.list) {
      const videos = job.made.player.getPlaylist();
      if (Array.isArray(videos) && videos.length > 0) {
        answer(job, { videos: videos.slice(0, MAX_LIST).map(String) });
      }
      return;
    }
    const durationS = Number(job.made.player.getDuration());
    if (durationS > 0) {
      answer(job, { durationS });
    }
  }

  function nextLookup() {
    if (looking || lookups.length === 0) {
      return;
    }
    const job = lookups.shift();
    looking = job;
    whenApi(() => {
      if (looking !== job) {
        return; // given up meanwhile
      }
      if (api === 'failed') {
        answer(job, { error: 'offline' });
        return;
      }
      const events = {
        onReady: () => {
          job.ready = true;
          tell(job);
        },
        onStateChange: (event) => {
          if (looking === job && (event.data === 1 || event.data === 3)) {
            job.made.player.stopVideo(); // this player is only ever cued
          }
          tell(job);
        },
        onError: (event) => answer(job, { error: event.data }),
      };
      job.made = makePlayer(job.video, 0, events, false, job.list);
    });
  }

  function forget(id) {
    const index = lookups.findIndex((job) => job.id === id);
    if (index >= 0) {
      lookups.splice(index, 1);
    }
    if (looking && looking.id === id) {
      const job = looking;
      looking = null;
      drop(job);
      nextLookup();
    }
  }

  // -------------------------------------------------------------------------
  // Commands from the main process
  // -------------------------------------------------------------------------

  glp.onCommand((command) => {
    if (!command || typeof command !== 'object') {
      return;
    }
    const at = Number.isFinite(command.atS) && command.atS >= 0 ? command.atS : 0;
    try {
      switch (command.op) {
        case 'cue':
          if (isVideo(command.video)) {
            cue(command.video, command.startS);
          }
          break;
        case 'play':
          if (live()) {
            // From cued, moving to a place starts it; said twice to be sure.
            deck.player.seekTo(at, true);
            deck.player.playVideo();
          }
          break;
        case 'pause':
          if (live()) {
            deck.player.pauseVideo();
          }
          break;
        case 'seek':
          if (live()) {
            deck.player.seekTo(at, true);
          }
          break;
        case 'volume':
          volume = { value: Math.max(0, Math.min(100, Number(command.value) || 0)), muted: command.muted === true };
          applyVolume();
          break;
        case 'clear':
          clear();
          break;
        case 'lookup':
          if (isVideo(command.video)) {
            lookups.push({ id: command.id, video: command.video, list: '', made: null, ready: false });
            nextLookup();
          } else if (typeof command.list === 'string' && LIST_ID.test(command.list)) {
            lookups.push({ id: command.id, video: '', list: command.list, made: null, ready: false });
            nextLookup();
          }
          break;
        case 'forget':
          forget(command.id);
          break;
        case 'time':
          tellTime();
          break;
        case 'tell':
          if (looking && looking.id === command.id) {
            tell(looking);
          }
          break;
        default:
          break;
      }
    } catch {
      report('error', { code: 'page' });
    }
  });

  const tag = document.createElement('script');
  tag.src = API;
  tag.onerror = () => apiSettled('failed');
  document.head.appendChild(tag);

  glp.send({ kind: 'ready' });
})();
