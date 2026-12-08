'use strict';

// What the app's window shows: a headline and a list of checks, each with a
// tone and at most one button. Built from plain facts so that it can be
// tested without Electron; the window only draws it (src/ui/status.js).
//
// Tones: good, warn, bad, busy, dim.

const { compareVersions } = require('./addon');

/** "0.3.0-beta" -> "0.3.0": the game reports only the three numbers. */
function core(version) {
  return String(version || '').split('-')[0];
}

function gameCheck(facts) {
  if (facts.gameDir) {
    return { id: 'game', title: 'World of Warcraft: Forever', detail: facts.gameDir, tone: 'good', action: { name: 'chooseGame', label: 'Change' } };
  }
  return {
    id: 'game',
    title: 'World of Warcraft: Forever',
    detail: 'Not found. Choose the folder named _forever_ inside World of Warcraft.',
    tone: 'bad',
    action: { name: 'chooseGame', label: 'Choose folder' },
  };
}

function addonCheck(facts) {
  const addon = facts.addon || {};
  const bundled = addon.bundledVersion || '?';
  const check = (detail, tone, action = null) => ({ id: 'addon', title: 'Guild Listening Party addon', detail, tone, action });
  if (!facts.gameDir) {
    return check('Installed once the game folder is found.', 'dim');
  }
  if (addon.busy) {
    return check(`Installing version ${bundled}...`, 'busy');
  }
  if (addon.error) {
    return check(`Could not install version ${bundled}: ${addon.error}. Exit WoW and try again.`, 'bad', { name: 'installAddon', label: 'Try again' });
  }
  switch (addon.state) {
    case 'missing':
    case 'broken':
      return check('Not installed.', 'bad', { name: 'installAddon', label: 'Install' });
    case 'outdated':
      return check(`Version ${addon.version} is installed; ${bundled} is ready.`, 'warn', { name: 'installAddon', label: 'Update' });
    case 'current':
      return check(
        addon.changed ? `Version ${addon.version} ${addon.changed} just now.` : `Version ${addon.version} installed.`,
        'good',
        { name: 'installAddon', label: 'Repair' },
      );
    case 'newer':
      return check(`Version ${addon.version} installed, newer than this app's ${bundled}. The app will catch up.`, 'good');
    case 'development':
      return check(`A development copy${addon.version ? ` (${addon.version})` : ''}. The app leaves it alone.`, 'good');
    case 'unknown':
      return check(`Version ${addon.version} installed. The app leaves it alone.`, 'warn');
    default:
      return check('Looking...', 'busy');
  }
}

function helpersCheck(facts) {
  const helpers = facts.helpers || {};
  const check = (detail, tone, action = null) => ({ id: 'helpers', title: 'Helper addons', detail, tone, action });
  if (!facts.gameDir) {
    return check('Installed once the game folder is found.', 'dim');
  }
  if (helpers.installed) {
    return check('Installed. They carry messages between the addon and this app.', 'good');
  }
  if (helpers.error) {
    return check(`Could not install them: ${helpers.error}.`, 'bad', { name: 'installHelpers', label: 'Try again' });
  }
  return check('Missing.', 'bad', { name: 'installHelpers', label: 'Install' });
}

/** True when the game runs an older addon than the folder now holds. */
function restartNeeded(facts) {
  const addon = facts.addon || {};
  const link = facts.link || {};
  if (link.connected) {
    return Boolean(link.addonVersion && addon.version && compareVersions(link.addonVersion, core(addon.version)) === -1);
  }
  return Boolean(addon.changed || (facts.helpers && facts.helpers.changed));
}

function gameLinkCheck(facts) {
  const link = facts.link || {};
  const check = (detail, tone) => ({ id: 'link', title: 'In the game', detail, tone, action: null });
  if (link.connected && restartNeeded(facts)) {
    return check(
      `Connected, but the game is running version ${link.addonVersion}. Exit WoW completely and start it again to load ${core(facts.addon.version)}.`,
      'warn',
    );
  }
  if (link.connected) {
    const who = link.character || 'the game';
    return check(`Connected to ${who}${link.addonVersion ? ` (addon ${link.addonVersion})` : ''}.${facts.playing ? ` ${facts.playing}` : ''}`, 'good');
  }
  if (restartNeeded(facts)) {
    return check('Exit WoW completely and start it again, then log in. The game only finds new addon files when it starts.', 'warn');
  }
  return check('Not connected. Start WoW and log in to a character.', 'dim');
}

function accountCheck(facts) {
  const account = facts.account || {};
  const check = (detail, tone, action = null) => ({ id: 'soundcloud', title: 'SoundCloud (optional)', detail, tone, action });
  if (account.signedIn) {
    return check(account.username ? `Signed in as ${account.username}.` : 'Signed in.', 'good', { name: 'toggleSignIn', label: 'Sign out' });
  }
  if (account.available) {
    return check('Not signed in. Sign in to play your own likes and playlists in the game.', 'dim', { name: 'toggleSignIn', label: 'Sign in' });
  }
  return check('Sign-in is not set up in this version yet. Pasted links still play.', 'dim');
}

function appCheck(facts) {
  const updates = facts.updates || { status: 'off' };
  const version = facts.appVersion || '?';
  const check = (detail, tone, action = null) => ({ id: 'app', title: 'This app', detail, tone, action });
  switch (updates.status) {
    case 'checking':
      return check(`Version ${version}. Checking for updates...`, 'busy');
    case 'downloading':
      return check(`Version ${version}. Downloading version ${updates.version || 'new'} (${updates.percent || 0}%)...`, 'busy');
    case 'ready':
      return check(
        `Version ${updates.version} is ready. It installs by itself when the game has been closed for a while, or now:`,
        'warn',
        { name: 'installUpdate', label: 'Restart to update' },
      );
    case 'failed':
      return check(`Version ${version}. Could not check for updates.`, 'warn', { name: 'checkUpdates', label: 'Try again' });
    case 'off':
      return check(`Version ${version}, a development copy: it does not update itself.`, 'dim');
    case 'current':
      return check(`Version ${version}, up to date. It updates itself, and the addon with it.`, 'good', { name: 'checkUpdates', label: 'Check now' });
    default:
      return check(`Version ${version}. It updates itself, and the addon with it.`, 'good', { name: 'checkUpdates', label: 'Check now' });
  }
}

/** The headline and the checks, from the facts main.js gathers. */
function buildOverview(facts) {
  const checks = [gameCheck(facts), addonCheck(facts), helpersCheck(facts), gameLinkCheck(facts), accountCheck(facts), appCheck(facts)];
  const setupBroken = checks.slice(0, 3).some((check) => check.tone === 'bad');
  const busy = checks.slice(0, 3).some((check) => check.tone === 'busy');
  let headline;
  if (!facts.gameDir) {
    headline = { text: 'Choose the game folder to finish setting up.', tone: 'bad' };
  } else if (busy) {
    headline = { text: 'Setting things up...', tone: 'busy' };
  } else if (setupBroken) {
    headline = { text: 'Setup is not finished: see below.', tone: 'bad' };
  } else if (restartNeeded(facts)) {
    headline = { text: 'Exit WoW completely and start it again to load the new addon.', tone: 'warn' };
  } else if (facts.link && facts.link.connected) {
    headline = { text: 'All set. Type /glp in the game.', tone: 'good' };
  } else {
    headline = { text: 'Ready. Start WoW and type /glp.', tone: 'good' };
  }
  return { headline, checks };
}

module.exports = { buildOverview, restartNeeded };
