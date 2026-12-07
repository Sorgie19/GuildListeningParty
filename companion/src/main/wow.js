'use strict';

// Finding the game folder (the one holding WTF and Interface: "_forever_").
// It looks in the saved place and a handful of usual ones and nowhere else:
// no walking through drives, no looking at running programs.

const path = require('node:path');
const fs = require('node:fs');

const FOREVER = '_forever_';

function defaultExists(target) {
  try {
    fs.accessSync(target);
    return true;
  } catch {
    return false;
  }
}

/** True for a folder that looks like the game's: it has Wow.exe or Interface\AddOns. */
function isGameDir(dir, exists = defaultExists) {
  if (typeof dir !== 'string' || dir === '') {
    return false;
  }
  return exists(path.join(dir, 'Wow.exe')) || exists(path.join(dir, 'Interface', 'AddOns'));
}

/**
 * Turns what a person picked into the game folder: the folder itself, or
 * its "_forever_" child when they picked "World of Warcraft". Null when
 * neither looks like the game.
 */
function normalizeChoice(dir, exists = defaultExists) {
  if (typeof dir !== 'string' || dir === '') {
    return null;
  }
  const inside = path.join(dir, FOREVER);
  if (isGameDir(inside, exists)) {
    return inside;
  }
  if (path.basename(dir).toLowerCase() === FOREVER && isGameDir(dir, exists)) {
    return dir;
  }
  return null;
}

/** The usual places, most likely first. */
function candidates(drives = ['C', 'D', 'E', 'F', 'G']) {
  const list = [
    path.win32.join('C:\\', 'Program Files (x86)', 'World of Warcraft', FOREVER),
    path.win32.join('C:\\', 'Program Files', 'World of Warcraft', FOREVER),
  ];
  for (const drive of drives) {
    list.push(path.win32.join(`${drive}:\\`, 'World of Warcraft', FOREVER));
    list.push(path.win32.join(`${drive}:\\`, 'Games', 'World of Warcraft', FOREVER));
  }
  return list;
}

/**
 * Every game folder found: the saved one first (when it is still there),
 * then the usual places. No duplicates.
 */
function findGameDirs(options = {}) {
  const exists = options.exists || defaultExists;
  const found = [];
  const seen = new Set();
  const consider = (dir) => {
    if (typeof dir !== 'string' || dir === '') {
      return;
    }
    const key = dir.toLowerCase();
    if (!seen.has(key) && isGameDir(dir, exists)) {
      seen.add(key);
      found.push(dir);
    }
  };
  consider(options.saved);
  for (const dir of candidates(options.drives)) {
    consider(dir);
  }
  return found;
}

module.exports = { isGameDir, normalizeChoice, candidates, findGameDirs, FOREVER };
