'use strict';

// Keeping the app up to date, and with it the addon it carries.
//
// Every release on GitHub holds the installer and electron-builder's
// latest.yml (its version and SHA-512). electron-updater reads that file,
// downloads a newer installer in the background and checks it, then installs
// it at once: the app closes, updates and starts again by itself (the
// owner's choice: everyone on the new version as soon as it is out). Music
// the app is playing stops for the few seconds that takes, then carries on
// at the live position.
//
// After the restart the app finds the addon it carries newer than the one in
// the game folder and updates that too (main.js, addon.js).

const FIRST_CHECK_MS = 15 * 1000;
// Often enough that a release reaches everyone within minutes of being
// published. Each check reads one small file from GitHub (a few kilobytes);
// the installer is only downloaded when there is a newer version.
const CHECK_EVERY_MS = 5 * 60 * 1000;
// A moment between "downloaded" and the restart, so the window can say so.
const INSTALL_DELAY_MS = 3 * 1000;

class Updates {
  /**
   * @param {object} options
   * @param {object|null} options.updater electron-updater's autoUpdater, or null when updates are off
   * @param {() => void} [options.beforeInstall] called just before the app quits to install
   * @param {(fn: Function, ms: number) => any} [options.setTimeout]
   * @param {(fn: Function, ms: number) => any} [options.setInterval]
   * @param {() => void} [options.onChange]
   */
  constructor(options) {
    this.updater = options.updater || null;
    this.beforeInstall = options.beforeInstall || (() => {});
    this.setTimeout = options.setTimeout || setTimeout;
    this.setInterval = options.setInterval || setInterval;
    this.onChange = options.onChange || (() => {});
    this.state = { status: this.updater ? 'idle' : 'off', version: null, percent: 0, error: '' };
    this.installing = false;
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
    on('update-downloaded', (info) => {
      this.set({ status: 'ready', version: info && info.version, percent: 100 });
      this.setTimeout(() => this.installNow(), INSTALL_DELAY_MS);
    });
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

  /** Checks soon after the start, then every 5 minutes. */
  start() {
    if (!this.updater) {
      return;
    }
    this.setTimeout(() => this.check(), FIRST_CHECK_MS);
    this.setInterval(() => this.check(), CHECK_EVERY_MS);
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
    if (this.state.status !== 'ready' || this.installing) {
      return false;
    }
    this.installing = true;
    this.beforeInstall();
    // Silently, and start the app again afterwards.
    this.updater.quitAndInstall(true, true);
    return true;
  }
}

module.exports = { Updates, FIRST_CHECK_MS, CHECK_EVERY_MS, INSTALL_DELAY_MS };
