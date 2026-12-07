'use strict';

// The status window: what the app knows, and the few things a player can do
// here. The main process sends a plain description (`view`) whenever
// something changes; buttons send an action name back. Text from outside
// (names, titles) is only ever set as text, never as markup.

/* global statusApi */

(function () {
  const $ = (id) => document.getElementById(id);

  function setText(id, text, tone) {
    const element = $(id);
    element.textContent = text || '';
    element.className = tone || (element.classList.contains('dim') ? 'dim' : '');
  }

  function render(view) {
    if (view.gameDir) {
      setText('game', `Game folder: ${view.gameDir}`, 'good');
    } else {
      setText('game', 'The game folder was not found. Choose it: the folder named _forever_ inside World of Warcraft.', 'bad');
    }
    if (!view.gameDir) {
      setText('helpers', '', 'dim');
    } else if (view.helpersInstalled) {
      setText('helpers', 'Helper addons installed.', 'dim');
    } else {
      setText('helpers', 'The helper addons are missing: install them, then restart the game completely.', 'bad');
    }
    $('install').disabled = !view.gameDir;

    if (view.connected) {
      setText('link', `Connected to ${view.character || 'the game'}${view.addonVersion ? ` (addon ${view.addonVersion})` : ''}.`, 'good');
    } else {
      setText('link', 'Not connected yet. Log in to a character with the addon.', '');
    }
    setText('playing', view.playing || '', 'dim');

    if (!view.signInAvailable) {
      setText('account', 'SoundCloud sign-in is not set up in this copy of the app. Pasted links still play.', 'dim');
      $('sign').disabled = true;
      $('sign').textContent = 'Sign in';
    } else if (view.signedIn) {
      setText('account', view.username ? `Signed in as ${view.username}.` : 'Signed in.', 'good');
      $('sign').disabled = false;
      $('sign').textContent = 'Sign out';
    } else {
      setText('account', 'Not signed in. Sign in to browse your playlists and likes in the game.', '');
      $('sign').disabled = false;
      $('sign').textContent = 'Sign in';
    }

    const volume = $('volume');
    if (document.activeElement !== volume) {
      volume.value = String(view.masterVolume);
    }
    $('volumeText').textContent = String(view.masterVolume);
  }

  $('choose').addEventListener('click', () => statusApi.action('chooseGame'));
  $('install').addEventListener('click', () => statusApi.action('installHelpers'));
  $('sign').addEventListener('click', () => statusApi.action('toggleSignIn'));
  $('player').addEventListener('click', () => statusApi.action('showPlayer'));
  $('volume').addEventListener('input', (event) => {
    $('volumeText').textContent = event.target.value;
    statusApi.action('masterVolume', Number(event.target.value));
  });

  statusApi.onView(render);
  statusApi.action('hello');
})();
