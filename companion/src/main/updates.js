'use strict';

// Keeping the app up to date, and with it the addon it carries.
//
// Every release on GitHub holds the installer and electron-builder's
// latest.yml (its version and SHA-512). electron-updater reads that file,
// downloads a newer installer in the background and checks it. The update
// is installed when the player clicks "Restart to update", when the app
// quits, or by itself once the game has been quiet for a while: installing
// restarts the app, which would stop the music in the middle of a set.
//
// After the restart the app finds the addon it carries newer than the one in
// the game folder and updates that too (main.js, addon.js).

const FIRST_CHECK_MS = 15 * 1000;
// Often enough that a release reaches everyone within the hour. Each check
// reads one small file from GitHub; the installer is only downloaded when
// there is a newer version.
const CHECK_EVERY_MS = 15 * 60 * 1000;
const QUIET_CHECK_MS = 60 * 1000;
const QUIET_BEFORE_INSTALL_MS = 10 * 60 * 1000;

class Updates {
  /**
   * @param {object} options
   * @param {object|null} options.updater electron-updater's autoUpdater, or null when updates are off
   * @param {() => boolean} options.isBusy true while the game is connected or music plays
   * @param {() => number} [options.now]
   * @param {(fn: Function, ms: number) => any} [options.setTimeout]
   * @param {(fn: Function, ms: number) => any} [options.setInterval]
   * @param {() => void} [options.onChange]
   */
  constructor(options) {
    this.updater = options.updater || null;
    this.isBusy = options.isBusy || (() => false);
    this.now = options.now || Date.now;
    this.setTimeout = options.setTimeout || setTimeout;
    this.setInterval = options.setInterval || setInterval;
    this.onChange = options.onChange || (() => {});
    this.state = { status: this.updater ? 'idle' : 'off', version: null, percent: 0, error: '' };
    this.quietSince = null;
    if (this.updater) {
      this.updater.autoDownload = true;
      this.updater.autoInstallOnAppQuit = true;
      this.updater.allowPrerelease = false;
      this.listen();
    }
  }

  listen() {
    const on = (event, handler) => this.updater.on(event, handler);
    on('checking-for-update', () => this.set({ status: 'checking', error: '' }));
    on('update-available', (info) => this.set({ status: 'downloading', version: info && info.version, percent: 0 }));
    on('download-progress', (progress) => this.set({ percent: Math.round((progress && progress.percent) || 0) }));
    on('update-not-available', () => this.set({ status: 'current', version: null }));
    on('update-downloaded', (info) => this.set({ status: 'ready', version: info && info.version, percent: 100 }));
    on('error', (error) => {
      // A failed check keeps an update that is already downloaded.
      if (this.state.status !== 'ready') {
        this.set({ status: 'failed', error: (error && error.message) || 'unknown error' });
      }
    });
  }

  set(changes) {
    this.state = { ...this.state, ...changes };
    this.onChange(this.state);
  }

  /** Checks soon after the start, then every 15 minutes; watches for a quiet moment to install. */
  start() {
    if (!this.updater) {
      return;
    }
    this.setTimeout(() => this.check(), FIRST_CHECK_MS);
    this.setInterval(() => this.check(), CHECK_EVERY_MS);
    this.setInterval(() => this.installWhenQuiet(), QUIET_CHECK_MS);
  }

  async check() {
    if (!this.updater || this.state.status === 'checking' || this.state.status === 'downloading' || this.state.status === 'ready') {
      return;
    }
    try {
      await this.updater.checkForUpdates();
    } catch (error) {
      this.set({ status: 'failed', error: (error && error.message) || 'unknown error' });
    }
  }

  /** Installs a downloaded update now: the app closes, updates and starts again. */
  installNow() {
    if (this.state.status === 'ready') {
      this.updater.quitAndInstall(true, true);
      return true;
    }
    return false;
  }

  installWhenQuiet() {
    if (this.isBusy()) {
      this.quietSince = null;
      return;
    }
    if (this.quietSince === null) {
      this.quietSince = this.now();
    }
    if (this.state.status === 'ready' && this.now() - this.quietSince >= QUIET_BEFORE_INSTALL_MS) {
      this.installNow();
    }
  }
}

module.exports = { Updates, FIRST_CHECK_MS, CHECK_EVERY_MS, QUIET_CHECK_MS, QUIET_BEFORE_INSTALL_MS };
