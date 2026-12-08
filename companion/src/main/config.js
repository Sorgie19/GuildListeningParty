'use strict';

// Settings. Two files:
//   - config.json beside the app: the SoundCloud client id, the address of
//     the sign-in broker and the redirect address. Not secrets.
//   - settings.json in the user's data folder: the game folder, the app's
//     own volume, whether the first-run setup was finished and whether the
//     app starts with Windows. Whatever cannot be read is replaced by the
//     default.

const fs = require('node:fs');
const path = require('node:path');

const BUILD_DEFAULTS = Object.freeze({
  soundcloudClientId: '',
  brokerUrl: '',
  redirectUri: 'glparty://soundcloud/callback',
});

const USER_DEFAULTS = Object.freeze({
  gameDir: '',
  masterVolume: 100,
  setupDone: false,
  startWithWindows: true,
});

function readJson(file) {
  try {
    const value = JSON.parse(fs.readFileSync(file, 'utf8'));
    return value && typeof value === 'object' && !Array.isArray(value) ? value : {};
  } catch {
    return {};
  }
}

function loadBuildConfig(file) {
  const raw = readJson(file);
  const text = (value, fallback) => (typeof value === 'string' ? value.trim() : fallback);
  return {
    soundcloudClientId: text(raw.soundcloudClientId, BUILD_DEFAULTS.soundcloudClientId),
    brokerUrl: text(raw.brokerUrl, BUILD_DEFAULTS.brokerUrl),
    redirectUri: text(raw.redirectUri, '') || BUILD_DEFAULTS.redirectUri,
  };
}

function cleanUserSettings(raw) {
  const volume = Number(raw.masterVolume);
  return {
    gameDir: typeof raw.gameDir === 'string' ? raw.gameDir : USER_DEFAULTS.gameDir,
    masterVolume: Number.isFinite(volume) ? Math.max(0, Math.min(100, Math.round(volume))) : USER_DEFAULTS.masterVolume,
    setupDone: typeof raw.setupDone === 'boolean' ? raw.setupDone : USER_DEFAULTS.setupDone,
    startWithWindows: typeof raw.startWithWindows === 'boolean' ? raw.startWithWindows : USER_DEFAULTS.startWithWindows,
  };
}

class UserSettings {
  constructor(file) {
    this.file = file;
    this.values = cleanUserSettings(readJson(file));
  }

  get(key) {
    return this.values[key];
  }

  set(key, value) {
    this.values = cleanUserSettings({ ...this.values, [key]: value });
    try {
      fs.mkdirSync(path.dirname(this.file), { recursive: true });
      const temporary = `${this.file}.tmp`;
      fs.writeFileSync(temporary, `${JSON.stringify(this.values, null, 2)}\n`, 'utf8');
      fs.renameSync(temporary, this.file);
    } catch {
      // Not saved this time; the value still holds while the app runs.
    }
    return this.values[key];
  }
}

module.exports = { loadBuildConfig, cleanUserSettings, UserSettings, BUILD_DEFAULTS, USER_DEFAULTS };
