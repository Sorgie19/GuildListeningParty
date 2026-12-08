// Puts the addon into the installer: unpacks the release zip that
// scripts/build.ps1 made (the same one that goes to GitHub and CurseForge)
// into build/addon, which electron-builder copies beside the app
// (package.json, build.extraResources). The app installs it from there.
//
// The app and the addon share one version number: this stops when they
// differ, so a release can never carry an addon other than its own.
//
//   node scripts/bundle-addon.mjs        (run by "npm run dist")

import { existsSync, mkdirSync, readFileSync, rmSync } from 'node:fs';
import { spawnSync } from 'node:child_process';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const here = dirname(fileURLToPath(import.meta.url));
const companion = join(here, '..');
const repo = join(companion, '..');
const addon = 'GuildListeningParty';

function fail(message) {
  console.error(`bundle-addon: ${message}`);
  process.exit(1);
}

function tocVersion(file) {
  const match = /^##\s*Version:\s*(\S+)\s*$/m.exec(readFileSync(file, 'utf8'));
  return match ? match[1] : null;
}

const version = tocVersion(join(repo, addon, `${addon}.toc`));
if (!version) {
  fail(`${addon}.toc has no "## Version:" line`);
}
const appVersion = JSON.parse(readFileSync(join(companion, 'package.json'), 'utf8')).version;
if (appVersion !== version) {
  fail(`the app is ${appVersion} but the addon is ${version}: give companion/package.json the addon's version`);
}

const zip = join(repo, 'dist', `${addon}-${version}.zip`);
if (!existsSync(zip)) {
  fail(`${zip} is missing: run scripts\\build.ps1 first`);
}

const out = join(companion, 'build', 'addon');
rmSync(out, { recursive: true, force: true });
mkdirSync(out, { recursive: true });
const result = spawnSync(
  'powershell',
  ['-NoProfile', '-NonInteractive', '-Command', 'Expand-Archive -LiteralPath $env:GLP_ZIP -DestinationPath $env:GLP_OUT -Force'],
  { env: { ...process.env, GLP_ZIP: zip, GLP_OUT: out }, stdio: 'inherit' },
);
if (result.status !== 0) {
  fail('could not unpack the zip');
}

const unpacked = join(out, addon, `${addon}.toc`);
if (!existsSync(unpacked) || tocVersion(unpacked) !== version) {
  fail(`the zip did not hold ${addon}\\${addon}.toc for version ${version}`);
}
console.log(`bundle-addon: ${addon} ${version} is in build/addon`);
