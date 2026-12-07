'use strict';

// The companion app: a tray program that plays SoundCloud for the Guild
// Listening Party addon. It finds the game folder, installs the addon's
// helper addons there, talks to the addon through the character's
// AddOns.txt (bridge.js), plays what the addon says in a hidden window
// holding SoundCloud's own player (src/player/), and signs in to SoundCloud
// when the player asks (auth.js).
//
// It never touches the game's process, memory or input, and it reads or
// writes nothing in the game folder but AddOns.txt and the helper addons.

const path = require('node:path');
const fs = require('node:fs');
const { app, BrowserWindow, Tray, Menu, ipcMain, shell, safeStorage, dialog, nativeImage, protocol, net } = require('electron');

const { Bridge } = require('./bridge');
const { Controller } = require('./controller');
const { Programme } = require('./programme');
const { Auth } = require('./auth');
const { SoundCloudApi } = require('./soundcloud-api');
const { PlayerHost } = require('./player-host');
const { loadBuildConfig, UserSettings } = require('./config');
const { findGameDirs, normalizeChoice } = require('./wow');
const { installHelpers, helpersInstalled } = require('./helpers');
const { isSoundCloudPage } = require('./soundcloud-url');
const { PLAYER } = require('./messages');

const SCHEME = 'glp-app';
const PROTOCOL = 'glparty';
const ROOT = path.join(__dirname, '..');
const SELF_TEST = process.env.GLP_SELF_TEST === '1';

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
  helperError: '',
  playerWindow: null,
  playerReady: false,
  playerQueue: [],
  statusWindow: null,
  tray: null,
  quitting: false,
};

// ---------------------------------------------------------------------------
// Pages: served from the app's own folders only
// ---------------------------------------------------------------------------

function servePages() {
  const allowed = { player: path.join(ROOT, 'player'), ui: path.join(ROOT, 'ui') };
  const types = { '.html': 'text/html', '.js': 'text/javascript', '.css': 'text/css', '.png': 'image/png' };
  protocol.handle(SCHEME, (request) => {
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
  });
}

/** No page of the app may open windows or go anywhere else. */
function lockDown(window) {
  window.webContents.setWindowOpenHandler(({ url }) => {
    if (isSoundCloudPage(url)) {
      shell.openExternal(url);
    }
    return { action: 'deny' };
  });
  window.webContents.on('will-navigate', (event) => event.preventDefault());
}

function secureWindow(options, preload) {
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
      backgroundThrottling: false,
    },
  });
  lockDown(window);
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
  return `${words[status.player] || 'Playing'} SoundCloud track ${status.track}.`;
}

function statusView() {
  const active = state.bridge && state.bridge.active;
  const character = active ? path.basename(path.dirname(active.file)) : '';
  return {
    gameDir: state.gameDir,
    helpersInstalled: state.helpersInstalled,
    helperError: state.helperError,
    connected: Boolean(active),
    character,
    addonVersion: active ? active.addonVersion : null,
    playing: describePlaying(),
    signInAvailable: state.auth.configured,
    signedIn: state.auth.signedIn,
    username: state.controller.username,
    masterVolume: state.settings.get('masterVolume'),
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
      { width: 460, height: 600, title: 'Guild Listening Party', resizable: false },
      path.join(ROOT, 'ui', 'preload.js'),
    );
    state.statusWindow.loadURL(`${SCHEME}://ui/status.html`);
  }
  state.statusWindow.show();
  state.statusWindow.focus();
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

async function ensureHelpers(force) {
  state.helperError = '';
  if (!state.gameDir) {
    state.helpersInstalled = false;
    return;
  }
  const addons = path.join(state.gameDir, 'Interface', 'AddOns');
  try {
    state.helpersInstalled = await helpersInstalled(addons);
    if (!state.helpersInstalled || force) {
      await installHelpers(addons);
      state.helpersInstalled = await helpersInstalled(addons);
    }
  } catch (error) {
    state.helpersInstalled = false;
    state.helperError = error.code === 'EPERM' || error.code === 'EACCES' ? 'no permission' : error.message;
  }
}

async function useGameDir(dir) {
  if (state.bridge) {
    await state.bridge.stop();
    state.bridge = null;
  }
  state.gameDir = dir || '';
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
  state.programme = new Programme({
    decks: state.host.decks,
    realmNow: () => state.controller.realmNow(),
    localNow: monotonicMs,
    onStatus: (status) => state.controller.onPlayerStatus(status),
  });
  state.api = new SoundCloudApi({
    fetch,
    getToken: (options) => state.auth.getAccessToken(options),
    onTrack: (item) => state.controller.notePermalink(item.id, item.permalink),
  });
  state.controller = new Controller({
    programme: state.programme,
    resolver: state.host.resolver,
    auth: state.auth,
    api: state.api,
    openExternal: (url) => shell.openExternal(url),
    fetch,
    version: app.getVersion(),
    localNow: monotonicMs,
    onChange: refreshStatus,
  });
  state.programme.setMasterVolume(state.settings.get('masterVolume'));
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
  createPlayerWindow();
  createTray();
  setInterval(() => state.programme.tick(), 250);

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
  if (!dir || !state.helpersInstalled) {
    showStatus(); // something needs the player's attention
  }
});

app.on('before-quit', () => {
  state.quitting = true;
});

// The app lives in the tray: closing its windows does not end it.
app.on('window-all-closed', () => {});
