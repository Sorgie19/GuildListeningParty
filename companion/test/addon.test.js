'use strict';

// Installing and updating the addon itself from the copy bundled with the app.

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const {
  ADDON,
  DEV_MARKER,
  tocVersion,
  compareVersions,
  inspectAddon,
  needsInstall,
  installAddon,
  listFiles,
} = require('../src/main/addon');
const { tempDir, removeDir } = require('./support');

function toc(version) {
  return `## Interface: 16001\n## Title: Guild Listening Party\n## Version: ${version}\n\nCore\\Bootstrap.lua\n`;
}

/** Writes `files` ({ relative path: text }) under `root`. */
function write(root, files) {
  for (const [relative, text] of Object.entries(files)) {
    const file = path.join(root, relative);
    fs.mkdirSync(path.dirname(file), { recursive: true });
    fs.writeFileSync(file, text);
  }
}

function bundle(root, version, extra = {}) {
  const dir = path.join(root, 'bundle', ADDON);
  write(dir, { [`${ADDON}.toc`]: toc(version), 'Core/Bootstrap.lua': `-- ${version}\n`, ...extra });
  return dir;
}

test('reads the version from a TOC', () => {
  assert.equal(tocVersion(toc('0.3.0')), '0.3.0');
  assert.equal(tocVersion('## Version:   1.2.3-beta.2  \r\n'), '1.2.3-beta.2');
  assert.equal(tocVersion('## Title: x\n'), null);
});

test('orders versions as semantic versions do', () => {
  assert.equal(compareVersions('0.3.0', '0.3.0'), 0);
  assert.equal(compareVersions('0.2.0', '0.3.0'), -1);
  assert.equal(compareVersions('0.10.0', '0.9.9'), 1);
  assert.equal(compareVersions('1.0.0-beta', '1.0.0'), -1);
  assert.equal(compareVersions('1.0.0', '1.0.0-rc.1'), 1);
  assert.equal(compareVersions('1.0.0-beta.2', '1.0.0-beta.10'), -1);
  assert.equal(compareVersions('1.0.0-alpha', '1.0.0-beta'), -1);
  assert.equal(compareVersions('1.0.0-1', '1.0.0-alpha'), -1);
  assert.equal(compareVersions('1.0.0-beta', '1.0.0-beta.1'), -1);
  assert.equal(compareVersions('dev', '0.3.0'), null);
  assert.equal(compareVersions('0.3', '0.3.0'), null);
});

test('tells what the AddOns folder holds', async () => {
  const root = tempDir('addon-inspect');
  try {
    const addons = path.join(root, 'AddOns');
    fs.mkdirSync(addons);
    const target = path.join(addons, ADDON);
    assert.deepEqual(await inspectAddon(addons, '0.3.0'), { state: 'missing', version: null });

    fs.mkdirSync(target);
    assert.equal((await inspectAddon(addons, '0.3.0')).state, 'broken', 'a folder without a TOC');

    write(target, { [`${ADDON}.toc`]: toc('0.2.0') });
    assert.deepEqual(await inspectAddon(addons, '0.3.0'), { state: 'outdated', version: '0.2.0' });
    assert.deepEqual(await inspectAddon(addons, '0.2.0'), { state: 'current', version: '0.2.0' });
    assert.deepEqual(await inspectAddon(addons, '0.1.0'), { state: 'newer', version: '0.2.0' });
    assert.equal((await inspectAddon(addons, 'x')).state, 'unknown');

    write(target, { [DEV_MARKER]: 'Created by scripts/install-dev.ps1\n' });
    assert.deepEqual(await inspectAddon(addons, '0.3.0'), { state: 'development', version: '0.2.0' });

    assert.ok(needsInstall('missing') && needsInstall('broken') && needsInstall('outdated'));
    assert.ok(!['current', 'newer', 'development', 'unknown'].some(needsInstall));
  } finally {
    removeDir(root);
  }
});

test('a linked development copy is left alone', async (t) => {
  const root = tempDir('addon-link');
  try {
    const addons = path.join(root, 'AddOns');
    const repo = bundle(root, '0.1.0');
    fs.mkdirSync(addons);
    try {
      fs.symlinkSync(repo, path.join(addons, ADDON), 'junction');
    } catch {
      t.skip('this system cannot make links');
      return;
    }
    assert.deepEqual(await inspectAddon(addons, '0.3.0'), { state: 'development', version: '0.1.0' });
  } finally {
    removeDir(root);
  }
});

test('installs the bundled addon where there was none', async () => {
  const root = tempDir('addon-install');
  try {
    const addons = path.join(root, 'AddOns');
    const source = bundle(root, '0.3.0', { 'Music/001-demo.ogg': 'ogg', 'Music/parts/001-0001.ogg': 'part' });
    const result = await installAddon(addons, source);
    assert.deepEqual(result, { copied: 4, removed: 0, failed: [] });
    assert.deepEqual((await listFiles(path.join(addons, ADDON))).sort(), (await listFiles(source)).sort());
    assert.deepEqual(await inspectAddon(addons, '0.3.0'), { state: 'current', version: '0.3.0' });
  } finally {
    removeDir(root);
  }
});

test('updates an older copy: changed files, new files, and files no longer shipped', async () => {
  const root = tempDir('addon-update');
  try {
    const addons = path.join(root, 'AddOns');
    const target = path.join(addons, ADDON);
    write(target, {
      [`${ADDON}.toc`]: toc('0.2.0'),
      'Core/Bootstrap.lua': '-- 0.2.0\n',
      'Music/old-song.ogg': 'gone',
      'UI/Same.lua': 'same\n',
    });
    const source = bundle(root, '0.3.0', { 'UI/Same.lua': 'same\n', 'UI/New.lua': 'new\n' });
    const result = await installAddon(addons, source);
    assert.deepEqual(result, { copied: 3, removed: 1, failed: [] }, 'Same.lua is not copied again');
    assert.equal(fs.readFileSync(path.join(target, 'Core', 'Bootstrap.lua'), 'utf8'), '-- 0.3.0\n');
    assert.ok(fs.existsSync(path.join(target, 'UI', 'New.lua')));
    assert.ok(!fs.existsSync(path.join(target, 'Music', 'old-song.ogg')));
    assert.equal((await inspectAddon(addons, '0.3.0')).state, 'current');
    assert.deepEqual(await installAddon(addons, source), { copied: 0, removed: 0, failed: [] }, 'nothing left to do');
  } finally {
    removeDir(root);
  }
});

test('a file that cannot be written leaves the old version in place', async () => {
  const root = tempDir('addon-locked');
  try {
    const addons = path.join(root, 'AddOns');
    const target = path.join(addons, ADDON);
    write(target, { [`${ADDON}.toc`]: toc('0.2.0'), 'Core/Bootstrap.lua': '-- 0.2.0\n' });
    const source = bundle(root, '0.3.0');
    // The game holding a file open: copying over it fails.
    const locked = path.join(target, 'Core', 'Bootstrap.lua');
    const fsLocked = {
      ...fs.promises,
      copyFile: async (from, to) => {
        if (to === locked) {
          throw Object.assign(new Error('busy'), { code: 'EBUSY' });
        }
        return fs.promises.copyFile(from, to);
      },
    };
    const result = await installAddon(addons, source, fsLocked);
    assert.deepEqual(result.failed, [path.join('Core', 'Bootstrap.lua')]);
    assert.deepEqual(await inspectAddon(addons, '0.3.0'), { state: 'outdated', version: '0.2.0' }, 'the TOC still says 0.2.0');
    await installAddon(addons, source);
    assert.equal((await inspectAddon(addons, '0.3.0')).state, 'current', 'a second try finishes it');
  } finally {
    removeDir(root);
  }
});

test('refuses a bundle without its TOC', async () => {
  const root = tempDir('addon-bad');
  try {
    const source = path.join(root, 'bundle');
    write(source, { 'Core/Bootstrap.lua': '-- ?\n' });
    await assert.rejects(installAddon(path.join(root, 'AddOns'), source), /no GuildListeningParty\.toc/);
    assert.ok(!fs.existsSync(path.join(root, 'AddOns')), 'nothing was written');
  } finally {
    removeDir(root);
  }
});

test('the app and the addon it carries share one version', () => {
  // updates.js and the addon's own notices rely on it (docs/RELEASE.md).
  const root = path.join(__dirname, '..', '..');
  const app = JSON.parse(fs.readFileSync(path.join(__dirname, '..', 'package.json'), 'utf8')).version;
  const addon = tocVersion(fs.readFileSync(path.join(root, ADDON, `${ADDON}.toc`), 'utf8'));
  assert.equal(app, addon, 'set companion/package.json "version" to the TOC version');
});
