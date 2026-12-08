'use strict';

// The small modules: the helper addons, finding the game folder, settings.

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { helperFiles, installHelpers, helpersInstalled, linkToc, slotToc } = require('../src/main/helpers');
const { isGameDir, normalizeChoice, candidates, findGameDirs } = require('../src/main/wow');
const { loadBuildConfig, cleanUserSettings, UserSettings } = require('../src/main/config');
const { tempDir, removeDir } = require('./support');

test('the helper TOCs are exactly those of the specification', () => {
  assert.equal(
    linkToc(1),
    [
      '## Interface: 16001',
      '## Title: Guild Listening Party (link 001)',
      '## Notes: Carries messages between Guild Listening Party and its companion app. Holds no code.',
      '## Group: GuildListeningParty',
      '## LoadOnDemand: 1',
      '## Dependencies: GuildListeningParty',
      '',
    ].join('\n'),
  );
  const slot = slotToc(128);
  assert.ok(slot.includes('## Title: Guild Listening Party (slot 128)\n'));
  assert.ok(slot.endsWith('\n\n..\\GuildListeningParty_Inbox\\Inbox.lua\n'));
  assert.ok(!linkToc(448).includes('.lua'), 'a link helper names no file');
});

test('448 link helpers, 128 slot helpers and the inbox are written, and writing again changes nothing', async () => {
  const dir = tempDir('helpers');
  try {
    assert.equal(helperFiles().length, 448 + 128 + 1);
    assert.equal(await helpersInstalled(dir), false);
    assert.deepEqual(await installHelpers(dir), { written: 577, unchanged: 0 });
    assert.equal(await helpersInstalled(dir), true);
    assert.equal(fs.readdirSync(dir).length, 577, 'one folder each');
    assert.equal(fs.readFileSync(path.join(dir, 'GuildListeningParty_Link448', 'GuildListeningParty_Link448.toc'), 'utf8'), linkToc(448));
    const inbox = path.join(dir, 'GuildListeningParty_Inbox', 'Inbox.lua');
    assert.equal(fs.readFileSync(inbox, 'utf8'), 'local receive = GuildListeningParty_Inbox if receive then receive(0, "") end\n');
    assert.deepEqual(fs.readdirSync(path.join(dir, 'GuildListeningParty_Inbox')), ['Inbox.lua'], 'the inbox folder has no TOC');
    // A delivery in the inbox is never overwritten by installing again; a damaged TOC is put right.
    fs.writeFileSync(inbox, 'a delivery\n');
    fs.writeFileSync(path.join(dir, 'GuildListeningParty_Slot001', 'GuildListeningParty_Slot001.toc'), 'damaged');
    assert.deepEqual(await installHelpers(dir), { written: 1, unchanged: 576 });
    assert.equal(fs.readFileSync(inbox, 'utf8'), 'a delivery\n');
  } finally {
    removeDir(dir);
  }
});

test('a game folder is one with Wow.exe or Interface\\AddOns', () => {
  const have = new Set([path.join('X:', 'wow', '_forever_', 'Wow.exe'), path.join('Y:', 'g', '_forever_', 'Interface', 'AddOns')]);
  const exists = (target) => have.has(target);
  assert.equal(isGameDir(path.join('X:', 'wow', '_forever_'), exists), true);
  assert.equal(isGameDir(path.join('Y:', 'g', '_forever_'), exists), true);
  assert.equal(isGameDir(path.join('Z:', 'nothing'), exists), false);
  assert.equal(isGameDir('', exists), false);
  // Picking "World of Warcraft" means its _forever_ folder; picking anything else means nothing.
  assert.equal(normalizeChoice(path.join('X:', 'wow'), exists), path.join('X:', 'wow', '_forever_'));
  assert.equal(normalizeChoice(path.join('X:', 'wow', '_forever_'), exists), path.join('X:', 'wow', '_forever_'));
  assert.equal(normalizeChoice(path.join('X:', 'wow', '_retail_'), exists), null);
  assert.equal(normalizeChoice('', exists), null);
});

test('only the saved place and the usual ones are looked at', () => {
  const usual = candidates(['C', 'D']);
  assert.deepEqual(usual, [
    'C:\\Program Files (x86)\\World of Warcraft\\_forever_',
    'C:\\Program Files\\World of Warcraft\\_forever_',
    'C:\\World of Warcraft\\_forever_',
    'C:\\Games\\World of Warcraft\\_forever_',
    'D:\\World of Warcraft\\_forever_',
    'D:\\Games\\World of Warcraft\\_forever_',
  ]);
  const asked = [];
  const exists = (target) => {
    asked.push(target);
    return target.startsWith('D:\\Games\\World of Warcraft\\_forever_') || target.startsWith('E:\\mine\\_forever_');
  };
  assert.deepEqual(findGameDirs({ saved: 'E:\\mine\\_forever_', drives: ['C', 'D'], exists }), [
    'E:\\mine\\_forever_',
    'D:\\Games\\World of Warcraft\\_forever_',
  ]);
  assert.ok(asked.length <= 2 * 7, 'two questions per place, no walking about');
  assert.deepEqual(findGameDirs({ saved: 'Q:\\gone', drives: [], exists: () => false }), []);
});

test('build settings hold no secret, and anything unreadable becomes the default', () => {
  const shipped = loadBuildConfig(path.join(__dirname, '..', 'config.json'));
  assert.deepEqual(Object.keys(shipped).sort(), ['brokerUrl', 'redirectUri', 'soundcloudClientId']);
  assert.equal(shipped.redirectUri, 'glparty://soundcloud/callback');
  assert.deepEqual(loadBuildConfig(path.join(__dirname, 'no-such-file.json')), {
    soundcloudClientId: '', brokerUrl: '', redirectUri: 'glparty://soundcloud/callback',
  });
  const text = fs.readFileSync(path.join(__dirname, '..', 'config.json'), 'utf8').toLowerCase();
  assert.ok(!text.includes('secret'));
});

test('the player\'s own settings are checked and kept', () => {
  const defaults = { setupDone: false, startWithWindows: true };
  assert.deepEqual(cleanUserSettings({ gameDir: 5, masterVolume: 'loud' }), { gameDir: '', masterVolume: 100, ...defaults });
  assert.deepEqual(cleanUserSettings({ gameDir: 'X:\\g', masterVolume: 250 }), { gameDir: 'X:\\g', masterVolume: 100, ...defaults });
  assert.deepEqual(
    cleanUserSettings({ setupDone: true, startWithWindows: false }),
    { gameDir: '', masterVolume: 100, setupDone: true, startWithWindows: false },
  );
  assert.equal(cleanUserSettings({ setupDone: 'yes' }).setupDone, false, 'only a real true counts');
  const dir = tempDir('settings');
  try {
    const file = path.join(dir, 'nested', 'settings.json');
    const settings = new UserSettings(file);
    assert.equal(settings.get('masterVolume'), 100);
    assert.equal(settings.set('masterVolume', 42.4), 42);
    assert.equal(new UserSettings(file).get('masterVolume'), 42);
    fs.writeFileSync(file, '{ broken');
    assert.equal(new UserSettings(file).get('masterVolume'), 100);
  } finally {
    removeDir(dir);
  }
});
