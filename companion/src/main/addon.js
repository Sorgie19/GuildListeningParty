'use strict';

// The addon itself. The app carries a copy of the addon (bundled into the
// installer from the same release zip that goes to CurseForge) and keeps the
// one in the game's AddOns folder up to date:
//
//   missing or unreadable   install it
//   older than the bundle   update it
//   the same version        leave it
//   newer than the bundle   leave it (CurseForge can be ahead of the app)
//   a development copy      leave it (a link, or a copy made by
//                           scripts/install-dev.ps1, which marks it)
//
// Installing mirrors the bundle into AddOns\GuildListeningParty: changed
// files are copied, files the bundle no longer has are removed, and the TOC
// is written last, so a copy that was interrupted never claims the new
// version. Nothing outside that folder is touched.

const fsp = require('node:fs/promises');
const path = require('node:path');

const ADDON = 'GuildListeningParty';
const TOC = `${ADDON}.toc`;
const DEV_MARKER = '.guildlisteningparty-dev-install';

/** The `## Version:` of a TOC's text, or null. */
function tocVersion(text) {
  const match = /^##\s*Version:\s*(\S+)\s*$/m.exec(String(text));
  return match ? match[1] : null;
}

function parseVersion(text) {
  const match = /^(\d+)\.(\d+)\.(\d+)(?:-([0-9A-Za-z.-]+))?$/.exec(String(text || '').trim());
  if (!match) {
    return null;
  }
  return { main: [Number(match[1]), Number(match[2]), Number(match[3])], pre: match[4] ? match[4].split('.') : [] };
}

/**
 * Orders two versions as semantic versions do (1.2.0-beta < 1.2.0 < 1.10.0):
 * -1, 0 or 1, or null when either cannot be read.
 */
function compareVersions(a, b) {
  const x = parseVersion(a);
  const y = parseVersion(b);
  if (!x || !y) {
    return null;
  }
  for (let i = 0; i < 3; i++) {
    if (x.main[i] !== y.main[i]) {
      return x.main[i] < y.main[i] ? -1 : 1;
    }
  }
  if (x.pre.length === 0 || y.pre.length === 0) {
    return x.pre.length === y.pre.length ? 0 : x.pre.length === 0 ? 1 : -1;
  }
  for (let i = 0; i < Math.max(x.pre.length, y.pre.length); i++) {
    const p = x.pre[i];
    const q = y.pre[i];
    if (p === undefined || q === undefined) {
      return p === undefined ? -1 : 1;
    }
    if (p === q) {
      continue;
    }
    const pn = /^\d+$/.test(p);
    const qn = /^\d+$/.test(q);
    if (pn && qn) {
      return Number(p) < Number(q) ? -1 : 1;
    }
    if (pn !== qn) {
      return pn ? -1 : 1;
    }
    return p < q ? -1 : 1;
  }
  return 0;
}

async function exists(file, fs) {
  try {
    await fs.access(file);
    return true;
  } catch {
    return false;
  }
}

/** The version of the addon in `dir`, or null when it has no readable TOC. */
async function readAddonVersion(dir, fs = fsp) {
  try {
    return tocVersion(await fs.readFile(path.join(dir, TOC), 'utf8'));
  } catch {
    return null;
  }
}

/**
 * What is in the game's AddOns folder, compared with the bundled version:
 * { state, version }, state one of missing, broken, outdated, current,
 * newer, development, unknown (a version that cannot be compared).
 */
async function inspectAddon(addonsDir, bundledVersion, fs = fsp) {
  const target = path.join(addonsDir, ADDON);
  let stat;
  try {
    stat = await fs.lstat(target);
  } catch (error) {
    if (error.code === 'ENOENT') {
      return { state: 'missing', version: null };
    }
    throw error;
  }
  // Windows reports a junction as a symbolic link too.
  if (stat.isSymbolicLink()) {
    return { state: 'development', version: await readAddonVersion(target, fs) };
  }
  if (!stat.isDirectory()) {
    return { state: 'broken', version: null };
  }
  const version = await readAddonVersion(target, fs);
  if (await exists(path.join(target, DEV_MARKER), fs)) {
    return { state: 'development', version };
  }
  if (!version) {
    return { state: 'broken', version: null };
  }
  const order = compareVersions(version, bundledVersion);
  if (order === null) {
    return { state: 'unknown', version };
  }
  return { state: order < 0 ? 'outdated' : order > 0 ? 'newer' : 'current', version };
}

/** Whether the app installs over what `inspectAddon` found. */
function needsInstall(state) {
  return state === 'missing' || state === 'broken' || state === 'outdated';
}

/** Every file under `root`, as paths relative to it. */
async function listFiles(root, fs = fsp, prefix = '') {
  const found = [];
  let entries;
  try {
    entries = await fs.readdir(path.join(root, prefix), { withFileTypes: true });
  } catch (error) {
    if (error.code === 'ENOENT') {
      return found;
    }
    throw error;
  }
  for (const entry of entries) {
    const relative = prefix ? path.join(prefix, entry.name) : entry.name;
    if (entry.isDirectory()) {
      found.push(...(await listFiles(root, fs, relative)));
    } else if (entry.isFile()) {
      found.push(relative);
    }
  }
  return found;
}

async function sameFile(a, b, fs) {
  try {
    const [x, y] = await Promise.all([fs.stat(a), fs.stat(b)]);
    if (x.size !== y.size) {
      return false;
    }
    const [p, q] = await Promise.all([fs.readFile(a), fs.readFile(b)]);
    return p.equals(q);
  } catch {
    return false;
  }
}

/**
 * Makes AddOns\GuildListeningParty an exact copy of `sourceDir`. Returns
 * { copied, removed, failed }: `failed` lists files that could not be
 * written or removed (the game may hold one open), and the TOC is then left
 * as it was, so the old version is still the one the folder claims.
 */
async function installAddon(addonsDir, sourceDir, fs = fsp) {
  const target = path.join(addonsDir, ADDON);
  const wanted = await listFiles(sourceDir, fs);
  if (!wanted.includes(TOC)) {
    throw new Error(`the bundled addon has no ${TOC}`);
  }
  await fs.mkdir(target, { recursive: true });
  const result = { copied: 0, removed: 0, failed: [] };
  const copy = async (relative) => {
    const from = path.join(sourceDir, relative);
    const to = path.join(target, relative);
    if (await sameFile(from, to, fs)) {
      return;
    }
    try {
      await fs.mkdir(path.dirname(to), { recursive: true });
      await fs.copyFile(from, to);
      result.copied++;
    } catch {
      result.failed.push(relative);
    }
  };
  for (const relative of wanted) {
    if (relative !== TOC) {
      await copy(relative);
    }
  }
  const keep = new Set(wanted.map((relative) => relative.toLowerCase()));
  for (const relative of await listFiles(target, fs)) {
    if (!keep.has(relative.toLowerCase())) {
      try {
        await fs.rm(path.join(target, relative), { force: true });
        result.removed++;
      } catch {
        result.failed.push(relative);
      }
    }
  }
  if (result.failed.length === 0) {
    await copy(TOC);
  }
  return result;
}

module.exports = {
  ADDON,
  DEV_MARKER,
  tocVersion,
  compareVersions,
  readAddonVersion,
  inspectAddon,
  needsInstall,
  installAddon,
  listFiles,
};
