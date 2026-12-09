'use strict';

// The companion app: a tray program that plays SoundCloud for the Guild
// Listening Party addon. It finds the game folder, installs the addon and
// its helper addons there and keeps them up to date (addon.js, helpers.js),
// talks to the addon through the character's AddOns.txt (bridge.js), plays
// what the addon says in a hidden window holding SoundCloud's own player
// (src/player/) and, for YouTube videos, in a window the listener can see
// holding YouTube's own player (src/video/, docs/YOUTUBE.md), signs in to
// SoundCloud when the player asks (auth.js), and updates itself from the
// project's GitHub releases (updates.js).
//
// It never touches the game's process, memory or input, and it reads or
// writes nothing in the game folder but AddOns.txt, the addon's folder and
// the helper addons.

const path = require('node:path');
const fs = require('node:fs');
const { app, BrowserWindow, Tray, Menu, ipcMain, shell, safeStorage, dialog, nativeImage, protocol, net, session, screen } = require('electron');

const { Bridge } = require('./bridge');
const { Controller } = require('./controller');
const { GlobalRoom } = require('./global');
const { Programme } = require('./programme');
const { Auth } = require('./auth');
const { SoundCloudApi } = require('./soundcloud-api');
const { PlayerHost } = require('./player-host');
const { YouTubeHost, ASK_MS, LOOKUP_ASK_MS } = require('./youtube-host');
const { loadBuildConfig, UserSettings } = require('./config');
const { findGameDirs, normalizeChoice, isGameDir } = require('./wow');
const { installHelpers, helpersInstalled } = require('./helpers');
const { ADDON, readAddonVersion, inspectAddon, needsInstall, installAddon } = require('./addon');
const { Updates } = require('./updates');
const { buildOverview } = require('./overview');
const { isSoundCloudPage } = require('./soundcloud-url');
const { isYouTubePage, isYouTubeTrack } = require('./youtube-url');
const { PLAYER } = require('./messages');

const SCHEME = 'glp-app';
const PROTOCOL = 'glparty';
const ROOT = path.join(__dirname, '..');
// The video window (docs/YOUTUBE.md, section 4). It has a session of its
// own, so that what is done for YouTube is done there and nowhere else.
const VIDEO_PARTITION = 'persist:video';
// YouTube refuses an embed that does not say who embeds it: every request
// the video window makes of these hosts names the project's site.
const VIDEO_REFERER = 'https://www.guildlisteningparty.com/';
const VIDEO_HOSTS = ['https://*.youtube.com/*', 'https://*.youtube-nocookie.com/*', 'https://*.ytimg.com/*', 'https://*.googlevideo.com/*'];
const VIDEO_SIZE = { width: 480, height: 300 }; // of the page: YouTube's player is never smaller
const SELF_TEST = process.env.GLP_SELF_TEST === '1';
// For checking the window by hand: draws it into a PNG file and quits
// (GLP_SNAPSHOT_NEXT clicks "Next" that many times first).
const SNAPSHOT = process.env.GLP_SNAPSHOT || '';
// Started by Windows at sign-in: stays in the tray unless something is wrong.
const HIDDEN_START = process.argv.includes('--hidden');

if (process.env.GLP_USER_DATA) {
  app.setPath('userData', process.env.GLP_USER_DATA);
}

// One clock for everything that measures time: the bridge stamps what it
// reads with it, and the realm clock and the programme compare against it.
const monotonicMs = () => Number(process.hrtime.bigint() / 1000000n);

// The player is never clicked: SoundCloud's widget must be allowed to start
// without a gesture, and must not be slowed down while hidden.
app.commandLine.appendSwitch('autoplay-policy', 'no-user-gesture-required');
app.commandLine.appendSwitch('disable-renderer-backgrounding');
protocol.registerSchemesAsPrivileged([{ scheme: SCHEME, privileges: { standard: true, secure: true } }]);

if (!SELF_TEST && !app.requestSingleInstanceLock()) {
  app.quit();
}

const state = {
  config: null,
  settings: null,
  auth: null,
  api: null,
  host: null,
  programme: null,
  controller: null,
  bridge: null,
  gameDir: '',
  helpersInstalled: false,
  helpersChanged: false,
  helperError: '',
  bundled: { dir: '', version: null },
  addon: { state: null, version: null, busy: false, error: '', changed: null },
  updates: null,
  playerWindow: null,
  playerReady: false,
  playerQueue: [],
  video: null,
  videoWindow: null,
  videoBounds: null,
  statusWindow: null,
  tray: null,
  quitting: false,
};

// ---------------------------------------------------------------------------
// Pages: served from the app's own folders only
// ---------------------------------------------------------------------------

function servePages() {
  const allowed = {
    player: path.join(ROOT, 'player'),
    video: path.join(ROOT, 'video'),
    ui: path.join(ROOT, 'ui'),
    assets: path.join(ROOT, '..', 'assets'),
  };
  const types = { '.html': 'text/html', '.js': 'text/javascript', '.css': 'text/css', '.png': 'image/png' };
  const serve = (request) => {
    const url = new URL(request.url);
    const base = allowed[url.host];
    const file = base && path.normalize(path.join(base, decodeURIComponent(url.pathname)));
    if (!file || !file.startsWith(base + path.sep) || !types[path.extname(file)]) {
      return new Response('not found', { status: 404 });
    }
    try {
      return new Response(fs.readFileSync(file), { headers: { 'content-type': types[path.extname(file)] } });
    } catch {
      return new Response('not found', { status: 404 });
    }
  };
  protocol.handle(SCHEME, serve);
  prepareVideoSession(serve);
}

/**
 * The video window's session: the app's own pages, the Referer YouTube
 * asks of an embed (on what is asked of YouTube's hosts, and of nobody
 * else), and no permission but the full screen of YouTube's own button.
 */
function prepareVideoSession(serve) {
  const videoSession = session.fromPartition(VIDEO_PARTITION);
  videoSession.protocol.handle(SCHEME, serve);
  videoSession.webRequest.onBeforeSendHeaders({ urls: VIDEO_HOSTS }, (details, done) => {
    // Only where the request names nobody: what the app's own page asks
    // (its scheme sends no Referer YouTube takes). What YouTube's player
    // asks of YouTube carries YouTube's own Referer, and keeps it.
    const headers = details.requestHeaders;
    let named = false;
    for (const name of Object.keys(headers)) {
      if (name.toLowerCase() === 'referer') {
        if (String(headers[name]).toLowerCase().startsWith('https://')) {
          named = true;
        } else {
          delete headers[name];
        }
      }
    }
    if (!named) {
      headers.Referer = VIDEO_REFERER;
    }
    done({ requestHeaders: headers });
  });
  videoSession.setPermissionRequestHandler((_contents, permission, done) => done(permission === 'fullscreen'));
}

/**
 * No page of the app may open windows or go anywhere else. A link to
 * `mayOpen`'s own site (SoundCloud's, or for the video window YouTube's)
 * is shown in the player's browser instead.
 */
function lockDown(window, mayOpen) {
  window.webContents.setWindowOpenHandler(({ url }) => {
    if (mayOpen(url)) {
      shell.openExternal(url);
    }
    return { action: 'deny' };
  });
  window.webContents.on('will-navigate', (event) => event.preventDefault());
}

function secureWindow(options, preload, extra = {}) {
  const window = new BrowserWindow({
    ...options,
    icon: iconPath(),
    autoHideMenuBar: true,
    webPreferences: {
      preload,
      contextIsolation: true,
      sandbox: true,
      nodeIntegration: false,
      webSecurity: true,
      spellcheck: false,
      // Off, a page in the background runs its timers at full speed, and is
      // told it can be seen even when it cannot: what SoundCloud's player
      // needs in its hidden window. The video window leaves it at Electron's
      // default, on (`extra.truthful`, see openVideoWindow).
      backgroundThrottling: extra.truthful === true,
      ...(extra.partition ? { partition: extra.partition } : {}),
    },
  });
  lockDown(window, extra.mayOpen || isSoundCloudPage);
  return window;
}

function iconPath() {
  return path.join(ROOT, '..', 'assets', 'icon.png');
}

// ---------------------------------------------------------------------------
// The player window
// ---------------------------------------------------------------------------

function sendToPlayer(command) {
  if (state.playerReady && state.playerWindow && !state.playerWindow.isDestroyed()) {
    state.playerWindow.webContents.send('player:command', command);
  } else {
    state.playerQueue.push(command);
  }
}

function createPlayerWindow() {
  const window = secureWindow(
    { width: 520, height: 520, show: false, title: 'Guild Listening Party: player' },
    path.join(ROOT, 'player', 'preload.js'),
  );
  state.playerWindow = window;
  state.playerReady = false;
  window.on('close', (event) => {
    if (!state.quitting) {
      event.preventDefault(); // closing only hides it: the music plays on
      window.hide();
    }
  });
  window.webContents.on('render-process-gone', () => {
    state.playerReady = false;
    state.host.reset();
    window.reload();
  });
  window.loadURL(`${SCHEME}://player/player.html`);
}

ipcMain.on('player:event', (event, message) => {
  if (!state.playerWindow || event.sender !== state.playerWindow.webContents) {
    return;
  }
  if (message && message.kind === 'ready') {
    state.playerReady = true;
    const queued = state.playerQueue;
    state.playerQueue = [];
    for (const command of queued) {
      sendToPlayer(command);
    }
    return;
  }
  state.host.receive(message);
});

// ---------------------------------------------------------------------------
// The video window (docs/YOUTUBE.md, section 4)
// ---------------------------------------------------------------------------
//
// The window holds YouTube's player, so there is nothing here that hides
// it, moves it off the screen, makes it see-through or puts anything over
// it: it is made when a video is cued or looked up, and closed when none is
// loaded (youtube-host.js decides both). What the listener does with it is
// theirs. Minimised, the video plays on, and the app never brings the window
// back by itself: it even makes the next one minimised again. Closed, the
// video stops (programme.js), and the next one is shown.

/** Where the listener last had the window, when that is still wholly on a screen. */
function videoPlace() {
  const bounds = state.videoBounds;
  if (!bounds) {
    return null;
  }
  const area = screen.getDisplayMatching(bounds).workArea;
  const inside =
    bounds.x >= area.x &&
    bounds.y >= area.y &&
    bounds.x + bounds.width <= area.x + area.width &&
    bounds.y + bounds.height <= area.y + area.height;
  return inside ? bounds : null;
}

/**
 * Makes the video window: shown without taking the keyboard from the game,
 * or, when the listener had the last one minimised, minimised again. One
 * that is there is left exactly as the listener has it.
 */
function openVideoWindow(minimized) {
  const existing = state.videoWindow;
  if (existing && !existing.isDestroyed()) {
    return;
  }
  const window = secureWindow(
    {
      ...VIDEO_SIZE,
      minWidth: VIDEO_SIZE.width,
      minHeight: VIDEO_SIZE.height,
      useContentSize: true,
      show: false,
      title: 'Guild Listening Party: video',
      backgroundColor: '#000000',
    },
    path.join(ROOT, 'video', 'preload.js'),
    // truthful: this window alone keeps Electron's default for a page that
    // cannot be seen. Minimised or covered, its page is told that it is
    // hidden (document.visibilityState), because the app does nothing to
    // make YouTube's player believe it can be seen. The price is that the
    // page's own timers are slowed down then, so the app uses none of them:
    // the main process asks the page instead (ASK_MS, below).
    { partition: VIDEO_PARTITION, mayOpen: isYouTubePage, truthful: true },
  );
  state.videoWindow = window;
  const place = videoPlace();
  if (place) {
    window.setBounds(place);
  }
  window.on('minimize', () => state.video.windowEvent('minimized'));
  window.on('restore', () => state.video.windowEvent('restored'));
  if (minimized) {
    // Into the taskbar, as the listener had the last one: it is never drawn
    // on the screen first, and the game keeps the keyboard.
    window.minimize();
  } else {
    // Shown at once, before anything is loaded into it, and without being
    // made the active window: the game keeps the keyboard.
    window.showInactive();
  }
  window.on('close', () => {
    state.videoBounds = window.getNormalBounds();
  });
  window.on('closed', () => {
    if (state.videoWindow === window) {
      // Not the app's doing: the listener closed it.
      state.videoWindow = null;
      if (!state.quitting) {
        state.video.windowEvent('closed');
      }
    }
  });
  window.webContents.on('render-process-gone', () => {
    if (state.videoWindow === window) {
      state.video.windowEvent('gone');
      window.reload();
    }
  });
  window.loadURL(`${SCHEME}://video/video.html`);
}

/** The app's own closing of the video window, when no video is loaded. */
function closeVideoWindow() {
  const window = state.videoWindow;
  state.videoWindow = null;
  if (window && !window.isDestroyed()) {
    state.videoBounds = window.getNormalBounds();
    window.destroy();
  }
}

function sendToVideo(command) {
  if (state.videoWindow && !state.videoWindow.isDestroyed()) {
    state.videoWindow.webContents.send('video:command', command);
  }
}

ipcMain.on('video:event', (event, message) => {
  if (!state.videoWindow || event.sender !== state.videoWindow.webContents) {
    return;
  }
  state.video.receive(message);
});

// ---------------------------------------------------------------------------
// The status window and the tray
// ---------------------------------------------------------------------------

function describePlaying() {
  const status = state.programme ? state.programme.status() : null;
  if (!status || status.player === PLAYER.IDLE) {
    return '';
  }
  const words = {
    [PLAYER.LOADING]: 'Loading',
    [PLAYER.PLAYING]: 'Playing',
    [PLAYER.BUFFERING]: 'Waiting for SoundCloud',
    [PLAYER.FAILED]: 'Could not play',
    [PLAYER.FINISHED]: 'Finished',
  };
  if (isYouTubeTrack(status.track)) {
    if (state.programme.videoHeld() === 'paused') {
      return 'The YouTube video is paused in its window: press play there to hear it again.';
    }
    if (status.player === PLAYER.BUFFERING) {
      return 'Waiting for YouTube.';
    }
    return `${words[status.player] || 'Playing'} a YouTube video.`;
  }
  return `${words[status.player] || 'Playing'} SoundCloud track ${status.track}.`;
}

/** The facts overview.js turns into the window's checks. */
function overviewFacts() {
  const active = state.bridge && state.bridge.active;
  return {
    gameDir: state.gameDir,
    addon: { ...state.addon, bundledVersion: state.bundled.version },
    helpers: { installed: state.helpersInstalled, error: state.helperError, changed: state.helpersChanged },
    link: {
      connected: Boolean(active),
      character: active ? path.basename(path.dirname(active.file)) : '',
      addonVersion: active ? active.addonVersion : null,
    },
    playing: describePlaying(),
    account: { available: state.auth.configured, signedIn: state.auth.signedIn, username: state.controller.username },
    updates: state.updates ? state.updates.state : { status: 'off' },
    appVersion: app.getVersion(),
  };
}

function statusView() {
  return {
    overview: buildOverview(overviewFacts()),
    setupDone: state.settings.get('setupDone'),
    masterVolume: state.settings.get('masterVolume'),
    startWithWindows: state.settings.get('startWithWindows'),
    canStartWithWindows: app.isPackaged,
    appVersion: app.getVersion(),
  };
}

function refreshStatus() {
  if (state.statusWindow && !state.statusWindow.isDestroyed()) {
    state.statusWindow.webContents.send('status:view', statusView());
  }
  if (state.tray) {
    state.tray.setToolTip(state.bridge && state.bridge.active ? 'Guild Listening Party: connected' : 'Guild Listening Party');
  }
}

function showStatus() {
  if (!state.statusWindow || state.statusWindow.isDestroyed()) {
    state.statusWindow = secureWindow(
      { width: 540, height: 690, title: 'Guild Listening Party', resizable: false, show: !SNAPSHOT, backgroundColor: '#121214' },
      path.join(ROOT, 'ui', 'preload.js'),
    );
    state.statusWindow.loadURL(`${SCHEME}://ui/status.html`);
  }
  if (!SNAPSHOT) {
    state.statusWindow.show();
    state.statusWindow.focus();
  }
}

/** Windows starts the app at sign-in, in the tray, when the player wants it to. */
function applyStartWithWindows() {
  if (!app.isPackaged) {
    return; // a development copy would register Electron itself
  }
  app.setLoginItemSettings({ openAtLogin: state.settings.get('startWithWindows'), args: ['--hidden'] });
}


function showPlayer() {
  if (state.playerWindow && !state.playerWindow.isDestroyed()) {
    state.playerWindow.show();
    state.playerWindow.focus();
  }
}

function quit() {
  state.quitting = true;
  app.quit();
}

function createTray() {
  const image = nativeImage.createFromPath(iconPath());
  state.tray = new Tray(image.isEmpty() ? nativeImage.createEmpty() : image.resize({ width: 16, height: 16 }));
  state.tray.setToolTip('Guild Listening Party');
  state.tray.setContextMenu(
    Menu.buildFromTemplate([
      { label: 'Open Guild Listening Party', click: showStatus },
      { label: 'Show player', click: showPlayer },
      { type: 'separator' },
      { label: 'Quit', click: quit },
    ]),
  );
  state.tray.on('click', showStatus);
}

ipcMain.on('status:action', async (event, name, value) => {
  if (!state.statusWindow || event.sender !== state.statusWindow.webContents) {
    return;
  }
  try {
    switch (name) {
      case 'hello':
        break;
      case 'chooseGame': {
        const picked = await dialog.showOpenDialog(state.statusWindow, {
          title: 'Choose the World of Warcraft folder',
          properties: ['openDirectory'],
        });
        const dir = picked.canceled ? null : normalizeChoice(picked.filePaths[0]);
        if (dir) {
          state.settings.set('gameDir', dir);
          await useGameDir(dir);
        } else if (!picked.canceled) {
          dialog.showMessageBox(state.statusWindow, {
            type: 'warning',
            message: 'That does not look like the game folder.',
            detail: 'Pick the World of Warcraft folder, or the _forever_ folder inside it.',
          });
        }
        break;
      }
      case 'installHelpers':
        await ensureHelpers(true);
        break;
      case 'installAddon':
        await ensureAddon(true);
        break;
      case 'checkUpdates':
        if (state.updates) {
          await state.updates.check();
        }
        break;
      case 'installUpdate':
        if (state.updates && state.updates.installNow()) {
          state.quitting = true;
        }
        break;
      case 'finishSetup':
        state.settings.set('setupDone', true);
        break;
      case 'restartSetup':
        state.settings.set('setupDone', false);
        break;
      case 'startWithWindows':
        state.settings.set('startWithWindows', value === true);
        applyStartWithWindows();
        break;
      case 'toggleSignIn':
        if (state.auth.signedIn) {
          await state.auth.signOut();
          await state.controller.accountChanged();
        } else if (state.auth.configured) {
          state.auth.begin();
        }
        break;
      case 'showPlayer':
        showPlayer();
        break;
      case 'masterVolume':
        state.programme.setMasterVolume(state.settings.set('masterVolume', Number(value)));
        break;
      default:
        break;
    }
  } catch (error) {
    console.error(error);
  }
  refreshStatus();
});

// ---------------------------------------------------------------------------
// Signing in
// ---------------------------------------------------------------------------

/** The tokens, encrypted with the operating system's key for this user. */
function tokenStorage() {
  const file = path.join(app.getPath('userData'), 'soundcloud.bin');
  return {
    load() {
      if (!safeStorage.isEncryptionAvailable() || !fs.existsSync(file)) {
        return null;
      }
      return JSON.parse(safeStorage.decryptString(fs.readFileSync(file)));
    },
    save(tokens) {
      if (!safeStorage.isEncryptionAvailable()) {
        return; // kept in memory only: signed in until the app closes
      }
      fs.mkdirSync(path.dirname(file), { recursive: true });
      fs.writeFileSync(file, safeStorage.encryptString(JSON.stringify(tokens)));
    },
    clear() {
      fs.rmSync(file, { force: true });
    },
  };
}

function handleArgv(argv) {
  const url = argv.find((arg) => typeof arg === 'string' && arg.startsWith(`${PROTOCOL}://`));
  if (url) {
    state.controller
      .handleRedirect(url)
      .catch((error) => console.error('sign-in did not finish:', error.code || error.message))
      .finally(refreshStatus);
  }
}

app.on('second-instance', (_event, argv) => {
  handleArgv(argv);
  showStatus();
});

// ---------------------------------------------------------------------------
// The game
// ---------------------------------------------------------------------------

function problem(error) {
  return error.code === 'EPERM' || error.code === 'EACCES' ? 'no permission' : error.message;
}

async function ensureHelpers(force) {
  state.helperError = '';
  if (!state.gameDir) {
    state.helpersInstalled = false;
    return;
  }
  const addons = path.join(state.gameDir, 'Interface', 'AddOns');
  try {
    const before = await helpersInstalled(addons);
    state.helpersInstalled = before;
    if (!before || force) {
      await installHelpers(addons);
      state.helpersInstalled = await helpersInstalled(addons);
      state.helpersChanged = state.helpersChanged || (!before && state.helpersInstalled);
    }
  } catch (error) {
    state.helpersInstalled = false;
    state.helperError = problem(error);
  }
}

/**
 * Installs the addon the app carries when the game folder has none or an
 * older one (or always, when the player asks for a repair). A newer copy,
 * from CurseForge or a developer, is left alone (addon.js).
 */
async function ensureAddon(force) {
  state.addon = { state: null, version: null, busy: false, error: '', changed: state.addon.changed };
  if (!state.gameDir || !state.bundled.version) {
    if (!state.bundled.version) {
      state.addon.error = 'the app could not read the addon it carries';
    }
    return;
  }
  const addons = path.join(state.gameDir, 'Interface', 'AddOns');
  try {
    const found = await inspectAddon(addons, state.bundled.version);
    state.addon = { ...state.addon, ...found };
    const repair = force && !['newer', 'development', 'unknown'].includes(found.state);
    if (!needsInstall(found.state) && !repair) {
      return;
    }
    state.addon.busy = true;
    refreshStatus();
    const result = await installAddon(addons, state.bundled.dir);
    const after = await inspectAddon(addons, state.bundled.version);
    state.addon = { ...state.addon, ...after, busy: false };
    if (result.failed.length > 0) {
      state.addon.error = `${result.failed.length} file(s) were in use`;
    } else if (found.state !== after.state || result.copied > 0) {
      state.addon.changed = found.state === 'missing' ? 'installed' : found.state === 'current' ? 'repaired' : 'updated';
    }
  } catch (error) {
    state.addon = { ...state.addon, busy: false, error: problem(error) };
  }
}

async function useGameDir(dir) {
  if (state.bridge) {
    await state.bridge.stop();
    state.bridge = null;
  }
  state.gameDir = dir || '';
  await ensureAddon(false);
  await ensureHelpers(false);
  if (!state.gameDir) {
    refreshStatus();
    return;
  }
  const bridge = new Bridge({ gameDir: state.gameDir, hello: () => state.controller.hello(), now: monotonicMs });
  bridge.on('error', (error) => console.error('bridge:', error.message));
  bridge.on('active', refreshStatus);
  bridge.on('up', refreshStatus);
  bridge.on('down', refreshStatus);
  state.controller.attach(bridge);
  state.bridge = bridge;
  await bridge.start();
  refreshStatus();
}

// ---------------------------------------------------------------------------
// Start
// ---------------------------------------------------------------------------

function build() {
  state.config = loadBuildConfig(path.join(ROOT, '..', 'config.json'));
  state.settings = new UserSettings(path.join(app.getPath('userData'), 'settings.json'));
  const fetch = (url, options) => net.fetch(url, options);
  state.auth = new Auth({ config: state.config, storage: tokenStorage(), fetch, openExternal: (url) => shell.openExternal(url) });
  state.host = new PlayerHost({
    send: sendToPlayer,
    onDeckEvent: (index, event) => state.programme.deckEvent(index, event),
    onPermalink: (id, page) => state.controller.notePermalink(id, page),
  });
  state.video = new YouTubeHost({
    window: { open: openVideoWindow, close: closeVideoWindow, send: sendToVideo },
    onEvent: (event) => state.programme.videoEvent(event),
  });
  state.programme = new Programme({
    decks: state.host.decks,
    video: state.video.player,
    videoOf: (track) => state.controller.videoOf(track),
    realmNow: () => state.controller.realmNow(),
    localNow: monotonicMs,
    onStatus: (status) => state.controller.onPlayerStatus(status),
  });
  state.api = new SoundCloudApi({
    fetch,
    getToken: (options) => state.auth.getAccessToken(options),
    onTrack: (item) => state.controller.notePermalink(item.id, item.permalink),
  });
  // The global room (docs/GLOBAL.md): carried through the same website
  // that signs players in to SoundCloud.
  state.global = new GlobalRoom({
    baseUrl: state.config.brokerUrl,
    fetch,
    getToken: (options) => state.auth.getAccessToken(options),
    now: monotonicMs,
    onChange: refreshStatus,
  });
  state.controller = new Controller({
    global: state.global,
    programme: state.programme,
    resolver: state.host.resolver,
    video: state.video,
    auth: state.auth,
    api: state.api,
    openExternal: (url) => shell.openExternal(url),
    fetch,
    version: app.getVersion(),
    localNow: monotonicMs,
    onChange: refreshStatus,
  });
  state.programme.setMasterVolume(state.settings.get('masterVolume'));
  state.updates = new Updates({
    updater: loadUpdater(),
    onChange: refreshStatus,
    beforeInstall: () => {
      state.quitting = true; // the windows close instead of hiding
    },
  });
}

/**
 * electron-updater, reading the GitHub releases named in package.json.
 * Off in a development copy and in the self-test. GLP_UPDATE_FEED points it
 * at another address, for trying an update by hand.
 */
function loadUpdater() {
  if (SELF_TEST || (SNAPSHOT && !process.env.GLP_UPDATE_FEED) || (!app.isPackaged && !process.env.GLP_UPDATE_FEED)) {
    return null;
  }
  const { autoUpdater } = require('electron-updater');
  autoUpdater.logger = null;
  if (process.env.GLP_UPDATE_FEED) {
    autoUpdater.forceDevUpdateConfig = !app.isPackaged;
    autoUpdater.setFeedURL({ provider: 'generic', url: process.env.GLP_UPDATE_FEED });
  }
  return autoUpdater;
}

/** The addon the app carries: beside the app once installed, the repository's own folder in development. */
async function findBundledAddon() {
  const dir = app.isPackaged ? path.join(process.resourcesPath, 'addon', ADDON) : path.join(ROOT, '..', '..', ADDON);
  state.bundled = { dir, version: await readAddonVersion(dir) };
}

/** Draws the window into GLP_SNAPSHOT (a PNG), after GLP_SNAPSHOT_NEXT clicks on "Next", and quits. */
async function snapshot() {
  const contents = state.statusWindow.webContents;
  await new Promise((resolve) => (contents.isLoading() ? contents.once('did-finish-load', resolve) : resolve()));
  const wait = (ms) => new Promise((resolve) => setTimeout(resolve, ms));
  await wait(1500);
  refreshStatus();
  await wait(300);
  if (state.updates.updater) {
    // With GLP_UPDATE_FEED: check now and wait for the answer.
    await state.updates.check();
    for (let waited = 0; waited < 120000 && ['checking', 'downloading'].includes(state.updates.state.status); waited += 500) {
      await wait(500);
    }
    console.log(JSON.stringify({ updates: state.updates.state }));
    await wait(500);
  }
  for (let i = 0; i < Number(process.env.GLP_SNAPSHOT_NEXT || 0); i++) {
    await contents.executeJavaScript("document.getElementById('next').click()");
    await wait(200);
  }
  const image = await contents.capturePage();
  fs.writeFileSync(SNAPSHOT, image.toPNG());
  console.log(JSON.stringify({ snapshot: SNAPSHOT, view: statusView().overview.headline }));
  quit();
}

/**
 * For checking an installation by hand, with no window and no sound (the
 * player window is muted): looks up a public track, loads it, starts it
 * without a click, jumps a minute in, prints what happened, and quits.
 */
async function selfTest() {
  createPlayerWindow();
  state.playerWindow.webContents.setAudioMuted(true);
  if (process.env.GLP_PROBE_URL) {
    // What SoundCloud's player makes of an address, read as a list.
    const started = Date.now();
    const result = await state.host.resolve(process.env.GLP_PROBE_URL, 'playlist');
    const tracks = result.tracks || [];
    console.log(JSON.stringify({ probe: process.env.GLP_PROBE_URL, ok: result.ok, reason: result.reason, count: tracks.length, ms: Date.now() - started, first: tracks.slice(0, 3).map((track) => `${track.artist} - ${track.title}`) }));
    quit();
    return;
  }
  const deck = state.host.decks[0];
  const nextEvent = (wanted, ms) =>
    new Promise((resolve) => {
      const timer = setTimeout(() => resolve(null), ms);
      state.host.onDeckEvent = (_index, event) => {
        if (wanted(event)) {
          clearTimeout(timer);
          resolve(event);
        }
      };
    });
  const result = await state.host.resolve('https://soundcloud.com/forss/flickermood', 'track');
  console.log(JSON.stringify({ selfTest: 'resolve', result }));
  if (result.ok) {
    const ready = nextEvent((event) => event.type === 'ready', 20000);
    deck.load(result.track.id);
    console.log(JSON.stringify({ selfTest: 'load', event: await ready }));
    deck.setVolume(0);
    const started = nextEvent((event) => event.type === 'play' || event.type === 'progress', 15000);
    const askedAt = Date.now();
    deck.play();
    const first = await started;
    console.log(JSON.stringify({ selfTest: 'start without a click', event: first, ms: Date.now() - askedAt }));
    if (first) {
      const moved = nextEvent((event) => event.type === 'progress' && event.positionMs > 55000, 15000);
      const seekAt = Date.now();
      deck.seekTo(60000);
      const landed = await moved;
      console.log(JSON.stringify({ selfTest: 'jump to 60 s', event: landed, ms: Date.now() - seekAt }));
    }
    deck.pause();
  }
  quit();
}

app.whenReady().then(async () => {
  servePages();
  build();
  if (SELF_TEST) {
    await selfTest();
    return;
  }
  if (process.defaultApp) {
    app.setAsDefaultProtocolClient(PROTOCOL, process.execPath, [path.resolve(process.argv[1])]);
  } else {
    app.setAsDefaultProtocolClient(PROTOCOL);
  }
  await findBundledAddon();
  if (SNAPSHOT) {
    // Only the saved folder: a snapshot never goes looking for the real game.
    const saved = state.settings.get('gameDir');
    await useGameDir(saved && isGameDir(saved) ? saved : '');
    showStatus();
    await snapshot();
    return;
  }
  createPlayerWindow();
  createTray();
  applyStartWithWindows();
  setInterval(() => state.programme.tick(), 250);
  // Where a video is, is asked from here: a hidden page's own timers are slowed down.
  setInterval(() => state.video.ask(), ASK_MS);
  setInterval(() => state.video.askLookups(), LOOKUP_ASK_MS);

  const saved = state.settings.get('gameDir');
  const dir = findGameDirs({ saved })[0] || '';
  if (dir && dir !== saved) {
    state.settings.set('gameDir', dir);
  }
  await useGameDir(dir);
  if (state.auth.signedIn) {
    state.controller.accountChanged().catch(() => {});
  }
  handleArgv(process.argv);
  state.updates.start();
  const needsAttention = !state.settings.get('setupDone') || !dir || !state.helpersInstalled || Boolean(state.addon.error);
  if (!HIDDEN_START || needsAttention) {
    showStatus();
  }
});

app.on('before-quit', () => {
  state.quitting = true;
});

// The app lives in the tray: closing its windows does not end it.
app.on('window-all-closed', () => {});
