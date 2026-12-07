// Guild Listening Party: the song library tool.
//
// The addon can only play songs that ship inside it, and it cannot look into
// a folder, so every song has to be converted, numbered and written into a
// list the addon loads. This script does all of that.
//
//   node scripts/library.mjs inbox
//       Add every audio file in songs-inbox/ (mp3, ogg, wav, flac, m4a ...),
//       then move the originals to songs-inbox/done/.
//   node scripts/library.mjs add <file> [--title T] [--artist A] [--license L] [--source URL]
//       Add one file, naming it yourself.
//   node scripts/library.mjs list
//   node scripts/library.mjs set <number> [--title T] [--artist A] [--license L] [--source URL]
//       Correct the details of a song that is already in the library.
//   node scripts/library.mjs remove <number>
//   node scripts/library.mjs rebuild
//       Rewrite the addon's song list and credits from library/library.json.
//   node scripts/library.mjs parts [all]
//       Cut the join pieces (see below) for songs that lack them, or for all.
//   node scripts/library.mjs playlist
//       List the playlists. A playlist is a named group of songs the DJ can
//       pick in the booth; "after each song" then plays through it.
//   node scripts/library.mjs playlist new "Name" 4 5 6
//   node scripts/library.mjs playlist add <playlist> 7 8
//   node scripts/library.mjs playlist remove <playlist> 7
//   node scripts/library.mjs playlist rename <playlist> "New name"
//   node scripts/library.mjs playlist delete <playlist>
//       <playlist> is its number or its name. Songs are given by number, in
//       the order they should play. `add` and `inbox` take --playlist "Name"
//       to put the new songs straight into a playlist (made if missing).
//   node scripts/library.mjs check
//       Verify that the list, the audio files and the addon agree.
//
// What it writes:
//   library/library.json                      the source of truth (commit it)
//   GuildListeningParty/Music/NNN-title.ogg   the audio the game plays
//   GuildListeningParty/Music/parts/NNN-KKKK.ogg   the same song again, from
//                                             every tenth second to ten seconds
//                                             later: what a late listener joins with
//   GuildListeningParty/Music/CREDITS.txt     who made what, under which licence
//   GuildListeningParty/Data/Library.lua      the list the addon loads
//
// Join pieces: the game can only play a file from its beginning, so a
// listener who arrives mid-song cannot be put "at 2:30" of the song's file.
// Instead every song is also stored as overlapping ten-second pieces. The
// late listener waits for the next piece (ten seconds at most) and then
// plays piece after piece, in step with everybody else. Each piece fades in
// over its first tenth of a second and out over an extra tenth at its end,
// so two pieces in a row cross-fade instead of clicking. This roughly
// doubles the size of the library.
//
// A song keeps its number for good. Numbers are never reused, because the DJ
// tells listeners "play song 12" and their copy may be older or newer.
//
// Needs Node.js and ffmpeg/ffprobe on PATH. Every guild member must install
// the new version of the addon AND restart the game before they can hear a
// newly added song.
//
// Only add music you are allowed to redistribute: shipping a song in the
// addon hands a copy of the file to everyone who installs it.

import { spawnSync } from "node:child_process";
import {
  existsSync, mkdirSync, mkdtempSync, readFileSync, readdirSync, renameSync, rmSync, statSync, writeFileSync,
} from "node:fs";
import { tmpdir } from "node:os";
import { basename, dirname, extname, join, resolve } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";

const root = join(dirname(fileURLToPath(import.meta.url)), "..");
export const paths = {
  root,
  json: join(root, "library", "library.json"),
  music: join(root, "GuildListeningParty", "Music"),
  parts: join(root, "GuildListeningParty", "Music", "parts"),
  lua: join(root, "GuildListeningParty", "Data", "Library.lua"),
  credits: join(root, "GuildListeningParty", "Music", "CREDITS.txt"),
  inbox: join(root, "songs-inbox"),
};

const AUDIO_EXTENSIONS = new Set([".mp3", ".ogg", ".oga", ".wav", ".flac", ".m4a", ".aac", ".opus", ".wma", ".aiff", ".aif"]);
const MAX_SECONDS = 7200; // the addon refuses longer "songs"
const LOUDNESS = { I: -16, TP: -1.5, LRA: 11 }; // one level for the whole library
const PART_LENGTH = 10; // seconds between two join points
const PART_OVERLAP = 0.1; // seconds two pieces in a row cross-fade over
const PART_MIN_TAIL = 5; // no join point this close to the end of a song

// ---------------------------------------------------------------------------
// Small helpers
// ---------------------------------------------------------------------------

function fail(message) {
  console.error(`error: ${message}`);
  process.exit(1);
}

function run(program, args) {
  const result = spawnSync(program, args, { encoding: "utf8", maxBuffer: 64 * 1024 * 1024 });
  if (result.error) {
    if (result.error.code === "ENOENT") fail(`${program} was not found. Install ffmpeg and make sure it is on PATH.`);
    throw result.error;
  }
  return result;
}

/** Text safe to show in the game and to write into the list: one line, no UI escape character. */
export function cleanText(text, maxLength = 80) {
  const cleaned = String(text ?? "")
    .replace(/[\u0000-\u001f\u007f]/g, " ")
    .replace(/\|/g, "/")
    .replace(/\s+/g, " ")
    .trim();
  return cleaned.length > maxLength ? cleaned.slice(0, maxLength).trim() : cleaned;
}

function slug(text) {
  const ascii = text
    .normalize("NFKD")
    .replace(/[^\x20-\x7e]/g, "")
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, "-")
    .replace(/^-+|-+$/g, "")
    .slice(0, 40)
    .replace(/-+$/, "");
  return ascii || "song";
}

function luaString(text) {
  return `"${text.replace(/\\/g, "\\\\").replace(/"/g, '\\"')}"`;
}

function today() {
  return new Date().toISOString().slice(0, 10);
}

// ---------------------------------------------------------------------------
// The library file
// ---------------------------------------------------------------------------

export function loadLibrary() {
  const empty = {
    revision: 0, nextId: 1, partLength: PART_LENGTH, partOverlap: PART_OVERLAP, tracks: [], playlists: [], nextPlaylistId: 1,
  };
  if (!existsSync(paths.json)) return empty;
  const library = JSON.parse(readFileSync(paths.json, "utf8"));
  if (!Array.isArray(library.tracks) || !Number.isInteger(library.nextId)) fail(`${paths.json} is not a library file.`);
  library.partLength ??= PART_LENGTH;
  library.partOverlap ??= PART_OVERLAP;
  library.playlists ??= [];
  library.nextPlaylistId ??= library.playlists.reduce((most, playlist) => Math.max(most, playlist.id), 0) + 1;
  return library;
}

export function saveLibrary(library) {
  library.revision = (library.revision ?? 0) + 1;
  mkdirSync(dirname(paths.json), { recursive: true });
  writeFileSync(paths.json, `${JSON.stringify(library, null, 2)}\n`);
  writeGenerated(library);
}

function renderLua(library) {
  const lines = [
    "-- GENERATED by scripts/library.mjs from library/library.json. Do not edit by hand:",
    "-- add, change and remove songs with that script, which also writes the audio.",
    "--",
    "-- id        the song's number; never changes and is never reused",
    "-- file      the audio file in the Music folder",
    "-- duration  length in seconds, which the addon cannot measure by itself",
    "-- parts     how many join pieces the song has in Music/parts: piece K is",
    "--           the file NNN-KKKK.ogg and starts K * partLength seconds in",
    "-- playlists named groups of songs, by song number, in playing order",
    "",
    "local _, ns = ...",
    "",
    "ns.LibraryData = {",
    `    revision = ${library.revision},`,
    `    partLength = ${library.partLength},`,
    `    partOverlap = ${library.partOverlap},`,
    "    tracks = {",
  ];
  for (const track of library.tracks) {
    lines.push(
      `        { id = ${track.id}, file = ${luaString(track.file)}, title = ${luaString(track.title)}, ` +
        `artist = ${luaString(track.artist)}, duration = ${track.duration.toFixed(2)}, parts = ${track.parts ?? 0} },`,
    );
  }
  lines.push("    },", "    playlists = {");
  for (const playlist of library.playlists) {
    lines.push(`        { id = ${playlist.id}, name = ${luaString(playlist.name)}, tracks = { ${playlist.tracks.join(", ")} } },`);
  }
  lines.push("    },", "}", "");
  return lines.join("\n");
}

function renderCredits(library) {
  const lines = [
    "Guild Listening Party: song credits",
    "===================================",
    "",
    "Every song that ships with this addon, who made it, and the licence it is",
    "shared under. Generated by scripts/library.mjs.",
    "",
  ];
  if (library.tracks.length === 0) lines.push("(no songs yet)", "");
  for (const track of library.tracks) {
    lines.push(`${track.id}. ${track.title}`);
    lines.push(`   Artist:  ${track.artist || "unknown"}`);
    lines.push(`   Licence: ${track.license || "NOT RECORDED - do not publish until this is filled in"}`);
    if (track.source) lines.push(`   Source:  ${track.source}`);
    lines.push(`   File:    ${track.file}`);
    lines.push("");
  }
  return lines.join("\n");
}

/** Writes the addon's song list and the credits file. */
export function writeGenerated(library) {
  mkdirSync(dirname(paths.lua), { recursive: true });
  mkdirSync(paths.music, { recursive: true });
  writeFileSync(paths.lua, renderLua(library));
  writeFileSync(paths.credits, renderCredits(library));
}

// ---------------------------------------------------------------------------
// Audio
// ---------------------------------------------------------------------------

function probe(file) {
  const result = run("ffprobe", [
    "-v", "error", "-show_entries", "format=duration:format_tags:stream=codec_type,codec_name:stream_tags",
    "-of", "json", file,
  ]);
  if (result.status !== 0) return null;
  try {
    return JSON.parse(result.stdout);
  } catch {
    return null;
  }
}

function tagOf(info, name) {
  const pools = [info?.format?.tags, ...(info?.streams ?? []).map((stream) => stream.tags)];
  for (const tags of pools) {
    if (!tags) continue;
    for (const [key, value] of Object.entries(tags)) {
      if (key.toLowerCase() === name && String(value).trim() !== "") return String(value);
    }
  }
  return null;
}

/** Title and artist from the file's tags, else from an "Artist - Title" file name. */
function guessDetails(file, info) {
  let title = tagOf(info, "title");
  let artist = tagOf(info, "artist");
  if (!title) {
    const stem = basename(file, extname(file)).replace(/_/g, " ");
    const split = stem.match(/^(.+?)\s+-\s+(.+)$/);
    if (split) {
      artist = artist ?? split[1];
      title = split[2];
    } else {
      title = stem;
    }
  }
  return { title: cleanText(title), artist: cleanText(artist ?? "") };
}

/**
 * Converts any audio file to what the game plays: Ogg Vorbis, stereo,
 * 44.1 kHz, brought to the library's common loudness in two passes (measure,
 * then apply a fixed gain) so no song is squashed or pumped.
 */
export function convert(source, destination) {
  const target = `I=${LOUDNESS.I}:TP=${LOUDNESS.TP}:LRA=${LOUDNESS.LRA}`;
  let filter = `loudnorm=${target}`;
  const measure = run("ffmpeg", [
    "-hide_banner", "-nostats", "-i", source, "-vn", "-af", `loudnorm=${target}:print_format=json`, "-f", "null", "-",
  ]);
  const report = measure.stderr.match(/\{[^{}]*"input_i"[^{}]*\}/);
  if (measure.status === 0 && report) {
    try {
      const m = JSON.parse(report[0]);
      const finite = [m.input_i, m.input_tp, m.input_lra, m.input_thresh, m.target_offset].every((v) => Number.isFinite(Number(v)));
      if (finite) {
        filter =
          `loudnorm=${target}:measured_I=${m.input_i}:measured_TP=${m.input_tp}:measured_LRA=${m.input_lra}` +
          `:measured_thresh=${m.input_thresh}:offset=${m.target_offset}:linear=true`;
      }
    } catch {
      // keep the single-pass filter
    }
  }
  mkdirSync(dirname(destination), { recursive: true });
  const result = run("ffmpeg", [
    "-y", "-hide_banner", "-loglevel", "error", "-i", source, "-vn", "-map_metadata", "-1", "-map_chapters", "-1",
    "-af", filter, "-ac", "2", "-ar", "44100", "-c:a", "libvorbis", "-q:a", "4", destination,
  ]);
  if (result.status !== 0) {
    rmSync(destination, { force: true });
    return { ok: false, error: result.stderr.trim() || "ffmpeg failed" };
  }
  const info = probe(destination);
  const duration = Number(info?.format?.duration);
  const codec = (info?.streams ?? []).find((stream) => stream.codec_type === "audio")?.codec_name;
  if (!Number.isFinite(duration) || duration <= 0 || codec !== "vorbis") {
    rmSync(destination, { force: true });
    return { ok: false, error: "the converted file could not be read back" };
  }
  return { ok: true, duration: Math.round(duration * 100) / 100 };
}

/** Name of the file holding a song from join point `part` on. Services/Library.lua builds the same name. */
export function partFile(id, part) {
  return `${String(id).padStart(3, "0")}-${String(part).padStart(4, "0")}.ogg`;
}

/** How many join points a song of this length gets. */
export function partCount(duration, length) {
  return Math.max(0, Math.floor((duration - PART_MIN_TAIL) / length));
}

function removeParts(id) {
  if (!existsSync(paths.parts)) return;
  const prefix = `${String(id).padStart(3, "0")}-`;
  for (const name of readdirSync(paths.parts)) {
    if (name.startsWith(prefix)) rmSync(join(paths.parts, name), { force: true });
  }
}

/**
 * Cuts the join pieces of a song from its finished audio, so that they hold
 * exactly what the whole file plays. Piece K runs from K * partLength to
 * partLength + partOverlap seconds later (the last one to the end of the
 * song), fading in over the first partOverlap seconds and, except for the
 * last, out over the final partOverlap seconds.
 */
export function buildParts(library, track) {
  const length = library.partLength;
  const overlap = library.partOverlap;
  removeParts(track.id);
  const count = partCount(track.duration, length);
  track.parts = 0;
  if (count === 0) return { ok: true, count };
  mkdirSync(paths.parts, { recursive: true });
  const work = mkdtempSync(join(tmpdir(), "glp-parts-"));
  try {
    // Decode once: cutting a WAV is exact to the sample.
    const wav = join(work, "song.wav");
    let result = run("ffmpeg", [
      "-y", "-hide_banner", "-loglevel", "error", "-i", join(paths.music, track.file), "-c:a", "pcm_s16le", wav,
    ]);
    if (result.status !== 0) return { ok: false, error: result.stderr.trim() || "could not decode the song" };
    for (let part = 1; part <= count; part++) {
      const last = part === count;
      const filters = [`afade=t=in:st=0:d=${overlap}`];
      if (!last) filters.push(`afade=t=out:st=${length}:d=${overlap}`);
      const window = ["-ss", String(part * length)];
      if (!last) window.push("-t", (length + overlap).toFixed(3));
      result = run("ffmpeg", [
        "-y", "-hide_banner", "-loglevel", "error", ...window, "-i", wav, "-af", filters.join(","),
        "-map_metadata", "-1", "-c:a", "libvorbis", "-q:a", "4", join(paths.parts, partFile(track.id, part)),
      ]);
      if (result.status !== 0) {
        removeParts(track.id);
        return { ok: false, error: result.stderr.trim() || `could not write piece ${part}` };
      }
    }
  } finally {
    rmSync(work, { recursive: true, force: true });
  }
  track.parts = count;
  return { ok: true, count };
}

/**
 * Adds one audio file to the library (in memory; call saveLibrary after).
 * `details` may carry title, artist, license, source and, to replace the
 * audio of an existing song while keeping its number, `replaceId`.
 */
export function addTrack(library, source, details = {}) {
  if (!existsSync(source)) return { ok: false, error: `no such file: ${source}` };
  const info = probe(source);
  if (!info || !(info.streams ?? []).some((stream) => stream.codec_type === "audio")) {
    return { ok: false, error: "not an audio file ffmpeg can read" };
  }
  const guessed = guessDetails(source, info);
  const title = cleanText(details.title ?? guessed.title);
  const artist = cleanText(details.artist ?? guessed.artist);
  if (!title) return { ok: false, error: "the song needs a title (--title)" };

  const existing = details.replaceId ? library.tracks.find((track) => track.id === details.replaceId) : null;
  const id = existing ? existing.id : library.nextId;
  const file = `${String(id).padStart(3, "0")}-${slug(title)}.ogg`;
  const converted = convert(source, join(paths.music, file));
  if (!converted.ok) return converted;
  if (converted.duration > MAX_SECONDS) {
    rmSync(join(paths.music, file), { force: true });
    return { ok: false, error: `longer than ${MAX_SECONDS / 60} minutes, which the addon refuses` };
  }

  const track = {
    id,
    file,
    title,
    artist,
    duration: converted.duration,
    license: cleanText(details.license ?? existing?.license ?? "", 120),
    source: cleanText(details.source ?? existing?.source ?? "", 200),
    added: existing?.added ?? today(),
  };
  const pieces = buildParts(library, track);
  if (!pieces.ok) {
    if (!existing || existing.file !== file) rmSync(join(paths.music, file), { force: true });
    return pieces;
  }
  if (existing) {
    if (existing.file !== file) rmSync(join(paths.music, existing.file), { force: true });
    library.tracks[library.tracks.indexOf(existing)] = track;
  } else {
    library.tracks.push(track);
    library.nextId = id + 1;
  }
  return { ok: true, track };
}

// ---------------------------------------------------------------------------
// Playlists
// ---------------------------------------------------------------------------

/** Finds a playlist by its number or its name (case does not matter). */
export function findPlaylist(library, reference) {
  const wanted = String(reference ?? "").trim();
  if (wanted === "") return null;
  if (/^\d+$/.test(wanted)) {
    const byId = library.playlists.find((playlist) => playlist.id === Number(wanted));
    if (byId) return byId;
  }
  return library.playlists.find((playlist) => playlist.name.toLowerCase() === wanted.toLowerCase()) ?? null;
}

/** Makes a playlist (in memory; call saveLibrary after). */
export function createPlaylist(library, name) {
  const clean = cleanText(name, 40);
  if (!clean) return { ok: false, error: "a playlist needs a name" };
  if (/^\d+$/.test(clean)) return { ok: false, error: "a playlist's name cannot be just a number" };
  if (findPlaylist(library, clean)) return { ok: false, error: `there already is a playlist called "${clean}"` };
  const playlist = { id: library.nextPlaylistId, name: clean, tracks: [] };
  library.nextPlaylistId += 1;
  library.playlists.push(playlist);
  return { ok: true, playlist };
}

/** Appends songs (by number) to a playlist; a song already in it stays where it is. */
export function addToPlaylist(library, playlist, songs) {
  for (const song of songs) {
    const id = Number(song);
    if (!library.tracks.some((track) => track.id === id)) return { ok: false, error: `there is no song ${song}` };
    if (!playlist.tracks.includes(id)) playlist.tracks.push(id);
  }
  return { ok: true };
}

function printPlaylists(library) {
  if (library.playlists.length === 0) {
    console.log('No playlists yet. Make one with: library.mjs playlist new "Name" 1 2 3');
    return;
  }
  for (const playlist of library.playlists) {
    console.log(`${playlist.id}. ${playlist.name} (${playlist.tracks.length} song(s))`);
    for (const id of playlist.tracks) {
      const track = library.tracks.find((entry) => entry.id === id);
      console.log(`     ${String(id).padStart(3)}. ${track ? track.title : "(missing song)"}`);
    }
  }
}

function playlistCommand(library, positional) {
  const [action, reference, ...rest] = positional;
  if (action === undefined || action === "list") {
    printPlaylists(library);
    return;
  }
  if (action === "new") {
    const made = createPlaylist(library, reference);
    if (!made.ok) fail(made.error);
    const added = addToPlaylist(library, made.playlist, rest);
    if (!added.ok) fail(added.error);
    saveLibrary(library);
    console.log(`Made playlist ${made.playlist.id}. ${made.playlist.name} with ${made.playlist.tracks.length} song(s).`);
    return;
  }
  const playlist = findPlaylist(library, reference);
  if (!playlist) fail(`there is no playlist "${reference ?? ""}". See: library.mjs playlist`);
  if (action === "add") {
    if (rest.length === 0) fail("say which songs, by number");
    const added = addToPlaylist(library, playlist, rest);
    if (!added.ok) fail(added.error);
  } else if (action === "remove") {
    if (rest.length === 0) fail("say which songs, by number");
    const drop = new Set(rest.map(Number));
    playlist.tracks = playlist.tracks.filter((id) => !drop.has(id));
  } else if (action === "rename") {
    const clean = cleanText(rest.join(" "), 40);
    if (!clean) fail("a playlist needs a name");
    if (/^\d+$/.test(clean)) fail("a playlist's name cannot be just a number");
    const other = findPlaylist(library, clean);
    if (other && other !== playlist) fail(`there already is a playlist called "${clean}"`);
    playlist.name = clean;
  } else if (action === "delete") {
    library.playlists.splice(library.playlists.indexOf(playlist), 1);
    saveLibrary(library);
    console.log(`Deleted playlist ${playlist.name}. Its songs stay in the library.`);
    return;
  } else {
    fail(`unknown playlist action '${action}'. Actions: list, new, add, remove, rename, delete.`);
  }
  saveLibrary(library);
  console.log(`${playlist.id}. ${playlist.name}: ${playlist.tracks.length} song(s).`);
}

// ---------------------------------------------------------------------------
// Checks
// ---------------------------------------------------------------------------

/** Returns a list of problems; empty when the library, the audio and the addon agree. */
export function checkLibrary(library) {
  const problems = [];
  const ids = new Set();
  const files = new Set();
  const partFiles = new Set();
  for (const track of library.tracks) {
    if (!Number.isInteger(track.id) || track.id < 1) problems.push(`song has a bad number: ${JSON.stringify(track.id)}`);
    if (ids.has(track.id)) problems.push(`number ${track.id} is used twice`);
    ids.add(track.id);
    if (track.id >= library.nextId) problems.push(`song ${track.id} is not below nextId (${library.nextId})`);
    if (!/^[a-z0-9][a-z0-9-]*\.ogg$/.test(track.file ?? "")) problems.push(`song ${track.id} has an unsafe file name: ${track.file}`);
    if (files.has(track.file)) problems.push(`file ${track.file} is used twice`);
    files.add(track.file);
    if (!track.title || track.title !== cleanText(track.title)) problems.push(`song ${track.id} has an unusable title`);
    if (!(track.duration > 0 && track.duration <= MAX_SECONDS)) problems.push(`song ${track.id} has a bad duration`);
    const audio = join(paths.music, track.file ?? "");
    if (!existsSync(audio)) {
      problems.push(`song ${track.id}: ${track.file} is missing from the Music folder`);
    } else {
      const info = probe(audio);
      const real = Number(info?.format?.duration);
      const codec = (info?.streams ?? []).find((stream) => stream.codec_type === "audio")?.codec_name;
      if (codec !== "vorbis") problems.push(`song ${track.id}: ${track.file} is not Ogg Vorbis`);
      if (!(Math.abs(real - track.duration) <= 0.25)) problems.push(`song ${track.id}: recorded ${track.duration}s, the file is ${real}s`);
    }
    const pieces = track.parts ?? 0;
    if (pieces !== partCount(track.duration, library.partLength)) {
      problems.push(`song ${track.id} has ${pieces} join piece(s) recorded, should have ${partCount(track.duration, library.partLength)}: run \`node scripts/library.mjs parts\``);
    }
    for (let part = 1; part <= pieces; part++) {
      partFiles.add(partFile(track.id, part));
      if (!existsSync(join(paths.parts, partFile(track.id, part)))) {
        problems.push(`song ${track.id}: join piece ${partFile(track.id, part)} is missing: run \`node scripts/library.mjs parts\``);
        break;
      }
    }
    if (!track.license) problems.push(`song ${track.id} (${track.title}) has no licence recorded: fine for testing, not for publishing`);
  }
  if (existsSync(paths.parts)) {
    for (const name of readdirSync(paths.parts)) {
      if (!partFiles.has(name)) problems.push(`${name} is in Music/parts but belongs to no song`);
    }
  }
  const playlistIds = new Set();
  const playlistNames = new Set();
  for (const playlist of library.playlists) {
    if (!Number.isInteger(playlist.id) || playlist.id < 1 || playlist.id >= library.nextPlaylistId) {
      problems.push(`playlist "${playlist.name}" has a bad number`);
    }
    if (playlistIds.has(playlist.id)) problems.push(`playlist number ${playlist.id} is used twice`);
    playlistIds.add(playlist.id);
    if (!playlist.name || playlist.name !== cleanText(playlist.name, 40)) problems.push(`playlist ${playlist.id} has an unusable name`);
    if (playlistNames.has(String(playlist.name).toLowerCase())) problems.push(`two playlists are called "${playlist.name}"`);
    playlistNames.add(String(playlist.name).toLowerCase());
    for (const id of playlist.tracks ?? []) {
      if (!ids.has(id)) problems.push(`playlist "${playlist.name}" names song ${id}, which is not in the library`);
    }
    if (new Set(playlist.tracks).size !== playlist.tracks.length) problems.push(`playlist "${playlist.name}" lists a song twice`);
  }
  if (existsSync(paths.music)) {
    for (const name of readdirSync(paths.music)) {
      if (AUDIO_EXTENSIONS.has(extname(name).toLowerCase()) && !files.has(name)) {
        problems.push(`${name} is in the Music folder but not in the library`);
      }
    }
  }
  if (!existsSync(paths.lua) || readFileSync(paths.lua, "utf8") !== renderLua(library)) {
    problems.push("GuildListeningParty/Data/Library.lua is out of date: run `node scripts/library.mjs rebuild`");
  }
  if (!existsSync(paths.credits) || readFileSync(paths.credits, "utf8") !== renderCredits(library)) {
    problems.push("GuildListeningParty/Music/CREDITS.txt is out of date: run `node scripts/library.mjs rebuild`");
  }
  return problems;
}

// ---------------------------------------------------------------------------
// Command line
// ---------------------------------------------------------------------------

function parseArguments(argv) {
  const positional = [];
  const options = {};
  for (let index = 0; index < argv.length; index++) {
    const argument = argv[index];
    if (argument.startsWith("--")) {
      const name = argument.slice(2);
      const value = argv[index + 1];
      if (value === undefined || value.startsWith("--")) fail(`--${name} needs a value`);
      options[name] = value;
      index++;
    } else {
      positional.push(argument);
    }
  }
  return { positional, options };
}

function formatDuration(seconds) {
  const whole = Math.floor(seconds);
  return `${Math.floor(whole / 60)}:${String(whole % 60).padStart(2, "0")}`;
}

function totalSize(library) {
  let bytes = 0;
  for (const track of library.tracks) {
    const audio = join(paths.music, track.file);
    if (existsSync(audio)) bytes += statSync(audio).size;
    for (let part = 1; part <= (track.parts ?? 0); part++) {
      const piece = join(paths.parts, partFile(track.id, part));
      if (existsSync(piece)) bytes += statSync(piece).size;
    }
  }
  return bytes;
}

function printList(library) {
  if (library.tracks.length === 0) {
    console.log("The library is empty.");
    return;
  }
  for (const track of library.tracks) {
    const artist = track.artist ? ` - ${track.artist}` : "";
    const license = track.license ? ` [${track.license}]` : " [NO LICENCE RECORDED]";
    console.log(`${String(track.id).padStart(3)}. ${track.title}${artist} (${formatDuration(track.duration)})${license}`);
  }
  const seconds = library.tracks.reduce((sum, track) => sum + track.duration, 0);
  console.log(`${library.tracks.length} song(s), ${formatDuration(seconds)} in all, ${(totalSize(library) / 1048576).toFixed(1)} MB of audio (join pieces included).`);
}

function listAudioFiles(folder) {
  return readdirSync(folder)
    .filter((name) => AUDIO_EXTENSIONS.has(extname(name).toLowerCase()))
    .sort((a, b) => a.localeCompare(b))
    .map((name) => join(folder, name));
}

function reminder() {
  console.log("\nGuild members hear a new song only after they install this version AND restart the game.");
}

function main() {
  const [command, ...rest] = process.argv.slice(2);
  const { positional, options } = parseArguments(rest);
  const library = loadLibrary();

  if (command === "list" || command === undefined) {
    printList(library);
  } else if (command === "add") {
    if (positional.length !== 1) fail("usage: library.mjs add <file> [--title T] [--artist A] [--license L] [--source URL]");
    const result = addTrack(library, resolve(positional[0]), options);
    if (!result.ok) fail(result.error);
    if (options.playlist) {
      const playlist = findPlaylist(library, options.playlist) ?? createPlaylist(library, options.playlist).playlist;
      if (!playlist) fail(`cannot use "${options.playlist}" as a playlist name`);
      addToPlaylist(library, playlist, [result.track.id]);
    }
    saveLibrary(library);
    console.log(`Added ${result.track.id}. ${result.track.title} (${formatDuration(result.track.duration)})`);
    if (!result.track.license) console.log("No licence recorded. Add one with: library.mjs set " + result.track.id + ' --license "..."');
    reminder();
  } else if (command === "inbox") {
    mkdirSync(paths.inbox, { recursive: true });
    const files = listAudioFiles(paths.inbox);
    if (files.length === 0) {
      console.log(`Nothing to add: put audio files in ${paths.inbox} first.`);
      return;
    }
    const done = join(paths.inbox, "done");
    mkdirSync(done, { recursive: true });
    let added = 0;
    // A title belongs to one song; the other details may apply to the batch.
    const shared = { artist: options.artist, license: options.license, source: options.source };
    let playlist = null;
    if (options.playlist) {
      playlist = findPlaylist(library, options.playlist) ?? createPlaylist(library, options.playlist).playlist;
      if (!playlist) fail(`cannot use "${options.playlist}" as a playlist name`);
    }
    for (const file of files) {
      const result = addTrack(library, file, shared);
      if (result.ok) {
        added++;
        if (playlist) addToPlaylist(library, playlist, [result.track.id]);
        console.log(`Added ${result.track.id}. ${result.track.title}${result.track.artist ? ` - ${result.track.artist}` : ""}`);
        renameSync(file, join(done, basename(file)));
      } else {
        console.log(`Skipped ${basename(file)}: ${result.error}`);
      }
    }
    if (added > 0) {
      saveLibrary(library);
      reminder();
    }
  } else if (command === "set") {
    const id = Number(positional[0]);
    const track = library.tracks.find((entry) => entry.id === id);
    if (!track) fail(`there is no song ${positional[0]}`);
    for (const key of ["title", "artist", "license", "source"]) {
      if (options[key] !== undefined) track[key] = cleanText(options[key], key === "source" ? 200 : key === "license" ? 120 : 80);
    }
    if (!track.title) fail("a song needs a title");
    saveLibrary(library);
    console.log(`Updated ${track.id}. ${track.title}`);
  } else if (command === "remove") {
    const id = Number(positional[0]);
    const index = library.tracks.findIndex((entry) => entry.id === id);
    if (index < 0) fail(`there is no song ${positional[0]}`);
    const [track] = library.tracks.splice(index, 1);
    rmSync(join(paths.music, track.file), { force: true });
    removeParts(track.id);
    for (const playlist of library.playlists) {
      playlist.tracks = playlist.tracks.filter((entry) => entry !== track.id);
    }
    saveLibrary(library);
    console.log(`Removed ${track.id}. ${track.title}. Its number will not be used again.`);
  } else if (command === "playlist" || command === "playlists") {
    playlistCommand(library, positional);
  } else if (command === "parts") {
    const everything = positional[0] === "all";
    let built = 0;
    for (const track of library.tracks) {
      const wanted = partCount(track.duration, library.partLength);
      let complete = (track.parts ?? -1) === wanted;
      for (let part = 1; complete && part <= wanted; part++) {
        complete = existsSync(join(paths.parts, partFile(track.id, part)));
      }
      if (complete && !everything) continue;
      const result = buildParts(library, track);
      if (!result.ok) fail(`song ${track.id}: ${result.error}`);
      built++;
      console.log(`${track.id}. ${track.title}: ${result.count} join piece(s)`);
    }
    if (built > 0) saveLibrary(library);
    else console.log("Every song already has its join pieces.");
  } else if (command === "rebuild") {
    writeGenerated(library);
    console.log("Rewrote the addon's song list and the credits.");
  } else if (command === "check") {
    const problems = checkLibrary(library);
    const blocking = problems.filter((problem) => !problem.includes("no licence recorded"));
    for (const problem of problems) console.log(`${blocking.includes(problem) ? "FAIL" : "note"}  ${problem}`);
    if (blocking.length > 0) process.exit(1);
    console.log(`Library is consistent: ${library.tracks.length} song(s), ${(totalSize(library) / 1048576).toFixed(1)} MB of audio.`);
  } else {
    fail(`unknown command '${command}'. Commands: inbox, add, list, set, remove, playlist, parts, rebuild, check.`);
  }
}

if (process.argv[1] && import.meta.url === pathToFileURL(resolve(process.argv[1])).href) {
  main();
}
