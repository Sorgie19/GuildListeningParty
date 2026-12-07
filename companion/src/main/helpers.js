'use strict';

// The helper addons of the bridge (docs/BRIDGE.md, section 1): 448 link
// helpers, 128 slot helpers and the inbox file. Writing them twice changes
// nothing, and an Inbox.lua that is already there is left alone (the game
// may be about to read it).

const path = require('node:path');
const fsp = require('node:fs/promises');
const { LINK_COUNT, SLOT_COUNT, INBOX_FOLDER, INBOX_FILE, linkName, slotName } = require('./addons-file');
const { EMPTY_INBOX } = require('./bulk');

const INTERFACE = 16001;

function pad3(n) {
  return String(n).padStart(3, '0');
}

function tocLines(title) {
  return [
    `## Interface: ${INTERFACE}`,
    `## Title: Guild Listening Party (${title})`,
    '## Notes: Carries messages between Guild Listening Party and its companion app. Holds no code.',
    '## Group: GuildListeningParty',
    '## LoadOnDemand: 1',
    '## Dependencies: GuildListeningParty',
  ];
}

function linkToc(n) {
  return `${tocLines(`link ${pad3(n)}`).join('\n')}\n`;
}

function slotToc(n) {
  return `${tocLines(`slot ${pad3(n)}`).join('\n')}\n\n..\\${INBOX_FOLDER}\\${INBOX_FILE}\n`;
}

/** Every file the helpers consist of: [{ relative, content, keep }]. */
function helperFiles() {
  const files = [];
  for (let n = 1; n <= LINK_COUNT; n++) {
    files.push({ relative: path.join(linkName(n), `${linkName(n)}.toc`), content: linkToc(n) });
  }
  for (let n = 1; n <= SLOT_COUNT; n++) {
    files.push({ relative: path.join(slotName(n), `${slotName(n)}.toc`), content: slotToc(n) });
  }
  // `keep`: never overwritten once it exists.
  files.push({ relative: path.join(INBOX_FOLDER, INBOX_FILE), content: EMPTY_INBOX, keep: true });
  return files;
}

/**
 * Writes the helpers into an AddOns folder. Returns { written, unchanged }.
 * `fs` is node:fs/promises unless the caller passes its own.
 */
async function installHelpers(addonsDir, fs = fsp) {
  let written = 0;
  let unchanged = 0;
  for (const file of helperFiles()) {
    const target = path.join(addonsDir, file.relative);
    let current = null;
    try {
      current = await fs.readFile(target, 'utf8');
    } catch {
      current = null;
    }
    if (current !== null && (file.keep || current === file.content)) {
      unchanged += 1;
      continue;
    }
    await fs.mkdir(path.dirname(target), { recursive: true });
    await fs.writeFile(target, file.content, 'utf8');
    written += 1;
  }
  return { written, unchanged };
}

/** True when the first and last helper of each kind and the inbox are there. */
async function helpersInstalled(addonsDir, fs = fsp) {
  const needed = [
    path.join(linkName(1), `${linkName(1)}.toc`),
    path.join(linkName(LINK_COUNT), `${linkName(LINK_COUNT)}.toc`),
    path.join(slotName(1), `${slotName(1)}.toc`),
    path.join(slotName(SLOT_COUNT), `${slotName(SLOT_COUNT)}.toc`),
    path.join(INBOX_FOLDER, INBOX_FILE),
  ];
  for (const relative of needed) {
    try {
      await fs.access(path.join(addonsDir, relative));
    } catch {
      return false;
    }
  }
  return true;
}

module.exports = { helperFiles, installHelpers, helpersInstalled, linkToc, slotToc };
