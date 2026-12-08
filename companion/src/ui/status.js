'use strict';

// The app's window. The first time, a short setup in four steps; after
// that, an overview: one line saying whether all is well, then a check for
// each part (the game folder, the addon, its helper addons, the game, the
// SoundCloud account, the app itself), each with at most one button.
//
// The main process sends a plain description (`view`, see overview.js)
// whenever something changes; buttons send an action name back. Text from
// outside (names, folders) is only ever set as text, never as markup.

/* global statusApi */

(function () {
  const $ = (id) => document.getElementById(id);
  const STEPS = 4;
  let step = 1;
  let view = null;

  function checkRow(check) {
    const row = document.createElement('li');
    row.className = `check ${check.tone}`;
    const mark = document.createElement('span');
    mark.className = 'mark';
    mark.setAttribute('aria-hidden', 'true');
    const body = document.createElement('div');
    body.className = 'body';
    const title = document.createElement('strong');
    title.textContent = check.title;
    const detail = document.createElement('span');
    detail.className = 'detail';
    detail.textContent = check.detail;
    body.append(title, detail);
    row.append(mark, body);
    if (check.action) {
      const button = document.createElement('button');
      button.textContent = check.action.label;
      button.addEventListener('click', () => statusApi.action(check.action.name));
      row.append(button);
    }
    return row;
  }

  function fillChecks(root) {
    const byId = Object.fromEntries(view.overview.checks.map((check) => [check.id, check]));
    for (const list of root.querySelectorAll('.checks')) {
      list.replaceChildren(
        ...list.dataset.checks
          .split(' ')
          .filter((id) => byId[id])
          .map((id) => checkRow(byId[id])),
      );
    }
  }

  /** The game, the addon and its helpers are all in order. */
  function gameReady() {
    return view.overview.checks
      .filter((check) => ['game', 'addon', 'helpers'].includes(check.id))
      .every((check) => check.tone === 'good');
  }

  function renderWizard() {
    for (const section of document.querySelectorAll('.step')) {
      section.hidden = Number(section.dataset.step) !== step;
    }
    for (const item of document.querySelectorAll('.steps li')) {
      const n = Number(item.dataset.step);
      item.className = n === step ? 'current' : n < step ? 'done' : '';
    }
    $('stepText').textContent = `Step ${step} of ${STEPS}`;
    $('back').hidden = step === 1;
    $('later').hidden = step === STEPS;
    $('next').textContent = step === 1 ? 'Get started' : step === STEPS ? 'Finish' : 'Next';
    $('next').disabled = step === 2 && !gameReady();
    $('readyText').textContent =
      view.overview.headline.tone === 'good'
        ? 'Everything is in place. Start WoW (or exit it completely and start it again), log in, and type /glp.'
        : view.overview.headline.text;
    fillChecks($('wizard'));
  }

  function renderOverview() {
    const headline = $('headline');
    headline.textContent = view.overview.headline.text;
    headline.className = `headline ${view.overview.headline.tone}`;
    fillChecks($('overview'));
    const volume = $('volume');
    if (document.activeElement !== volume) {
      volume.value = String(view.masterVolume);
    }
    $('volumeText').textContent = String(view.masterVolume);
  }

  function render() {
    if (!view) {
      return;
    }
    $('version').textContent = `Companion app ${view.appVersion}`;
    $('wizard').hidden = view.setupDone;
    $('overview').hidden = !view.setupDone;
    for (const box of document.querySelectorAll('.startWithWindows')) {
      box.checked = view.startWithWindows;
      box.disabled = !view.canStartWithWindows;
    }
    if (view.setupDone) {
      renderOverview();
    } else {
      renderWizard();
    }
  }

  $('next').addEventListener('click', () => {
    if (step < STEPS) {
      step++;
      render();
    } else {
      statusApi.action('finishSetup');
    }
  });
  $('back').addEventListener('click', () => {
    step = Math.max(1, step - 1);
    render();
  });
  $('later').addEventListener('click', () => statusApi.action('finishSetup'));
  $('guide').addEventListener('click', () => {
    step = 1;
    statusApi.action('restartSetup');
  });
  $('player').addEventListener('click', () => statusApi.action('showPlayer'));
  for (const box of document.querySelectorAll('.startWithWindows')) {
    box.addEventListener('change', (event) => statusApi.action('startWithWindows', event.target.checked));
  }
  $('volume').addEventListener('input', (event) => {
    $('volumeText').textContent = event.target.value;
    statusApi.action('masterVolume', Number(event.target.value));
  });

  statusApi.onView((next) => {
    view = next;
    render();
  });
  statusApi.action('hello');
})();
