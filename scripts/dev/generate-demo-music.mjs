// Generates the demo songs that ship with the addon, so the station can be
// tried before any real music has been added: three calm ones and three for
// a dungeon fight.
//
//   node scripts/dev/generate-demo-music.mjs          add the songs that are not in the library yet
//   node scripts/dev/generate-demo-music.mjs --all    render every demo song again
//
// Every note is written out below and turned into sound by the small
// synthesizer in this file: nothing is sampled, recorded or derived from
// anyone else's music, so the results are original works that belong to the
// project. Output is deterministic. The songs are registered through
// scripts/library.mjs, which converts them and writes the addon's song list.
// A song that is rendered again keeps its number.
//
// Needs Node.js and ffmpeg on PATH.

import { mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { addTrack, loadLibrary, saveLibrary } from "../library.mjs";

const RATE = 44100;
const DEMO_ARTIST = "Guild Listening Party (generated demo)";
const DEMO_LICENSE = "Original work generated for this addon; free to use and share with it";
const DEMO_SOURCE = "scripts/dev/generate-demo-music.mjs";

// ---------------------------------------------------------------------------
// Synthesizer
// ---------------------------------------------------------------------------

const hz = (note) => 440 * 2 ** ((note - 69) / 12);

/** Deterministic noise source (mulberry32). */
function noiseSource(seed) {
  let state = seed >>> 0;
  return () => {
    state = (state + 0x6d2b79f5) >>> 0;
    let t = state;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return (((t ^ (t >>> 14)) >>> 0) / 4294967296) * 2 - 1;
  };
}

function createMix(seconds) {
  const length = Math.ceil(seconds * RATE);
  return { left: new Float32Array(length), right: new Float32Array(length), send: new Float32Array(length), length };
}

const waves = {
  sine: (phase) => Math.sin(2 * Math.PI * phase),
  triangle: (phase) => 4 * Math.abs(phase - Math.floor(phase + 0.5)) - 1,
  saw: (phase) => 2 * (phase - Math.floor(phase + 0.5)),
  square: (phase) => (phase - Math.floor(phase) < 0.5 ? 1 : -1),
};

/**
 * Adds one note. Envelope times are in seconds; `cutoff` (Hz) runs a
 * one-pole low-pass over the oscillators, optionally sweeping down to
 * `cutoffEnd` over the note; `partials` is a list of [ratio, gain] sines
 * added on top (bells); `reverb` is how much goes to the shared reverb.
 */
function note(mix, options) {
  const {
    at, length, pitch, gain = 0.2, pan = 0, wave = "triangle", attack = 0.005, decay = 0.1, sustain = 0.7,
    release = 0.1, cutoff = 0, cutoffEnd = 0, detune = 0, vibrato = 0, vibratoRate = 5, partials = null, reverb = 0.2,
  } = options;
  const frequency = hz(pitch);
  const start = Math.floor(at * RATE);
  const held = Math.floor(length * RATE);
  const total = held + Math.floor(release * RATE);
  const oscillator = waves[wave];
  const leftGain = gain * Math.cos(((pan + 1) * Math.PI) / 4);
  const rightGain = gain * Math.sin(((pan + 1) * Math.PI) / 4);
  let phaseA = 0;
  let phaseB = 0.37;
  let filtered = 0;
  for (let index = 0; index < total; index++) {
    const position = start + index;
    if (position >= mix.length) break;
    const time = index / RATE;
    let envelope;
    if (time < attack) envelope = time / attack;
    else if (time < attack + decay) envelope = 1 - (1 - sustain) * ((time - attack) / decay);
    else envelope = sustain;
    if (index >= held) envelope *= 1 - (index - held) / (total - held);

    const bend = vibrato ? 1 + vibrato * Math.sin(2 * Math.PI * vibratoRate * time) * Math.min(1, time * 3) : 1;
    phaseA += (frequency * bend) / RATE;
    let sample = oscillator(phaseA);
    if (detune) {
      phaseB += (frequency * bend * (1 + detune)) / RATE;
      sample = (sample + oscillator(phaseB)) * 0.5;
    }
    if (cutoff) {
      const now = cutoffEnd ? cutoff + (cutoffEnd - cutoff) * Math.min(1, index / held) : cutoff;
      const coefficient = 1 - Math.exp((-2 * Math.PI * now) / RATE);
      filtered += coefficient * (sample - filtered);
      sample = filtered;
    }
    if (partials) {
      for (const [ratio, level] of partials) sample += level * Math.sin(2 * Math.PI * frequency * ratio * time);
    }
    sample *= envelope;
    mix.left[position] += sample * leftGain;
    mix.right[position] += sample * rightGain;
    mix.send[position] += sample * gain * reverb;
  }
}

function kick(mix, at, gain = 0.5) {
  const start = Math.floor(at * RATE);
  const total = Math.floor(0.3 * RATE);
  let phase = 0;
  for (let index = 0; index < total && start + index < mix.length; index++) {
    const time = index / RATE;
    phase += (45 + 90 * Math.exp(-time * 28)) / RATE;
    const sample = Math.sin(2 * Math.PI * phase) * Math.exp(-time * 11) * gain;
    mix.left[start + index] += sample;
    mix.right[start + index] += sample;
  }
}

function noiseHit(mix, at, random, { gain, decay, tone, pan = 0, reverb = 0.15 }) {
  const start = Math.floor(at * RATE);
  const total = Math.floor(decay * 6 * RATE);
  const leftGain = Math.cos(((pan + 1) * Math.PI) / 4);
  const rightGain = Math.sin(((pan + 1) * Math.PI) / 4);
  let low = 0;
  for (let index = 0; index < total && start + index < mix.length; index++) {
    const time = index / RATE;
    const white = random();
    low += tone * (white - low); // tone near 1 keeps the hiss, near 0 the thud
    const sample = (white - low * 0.9) * Math.exp(-time / decay) * gain;
    mix.left[start + index] += sample * leftGain;
    mix.right[start + index] += sample * rightGain;
    mix.send[start + index] += sample * reverb;
  }
}

/** A small Schroeder reverb fed from the shared send. */
function addReverb(mix, amount, size = 1) {
  const combs = [0.0297, 0.0371, 0.0411, 0.0437].map((seconds) => Math.floor(seconds * size * RATE));
  const allpasses = [0.005, 0.0017].map((seconds) => Math.floor(seconds * RATE));
  for (const [channel, spread] of [[mix.left, 0], [mix.right, 23]]) {
    const wet = new Float32Array(mix.length);
    for (const delay of combs) {
      const buffer = new Float32Array(delay + spread);
      let cursor = 0;
      let damp = 0;
      for (let index = 0; index < mix.length; index++) {
        const out = buffer[cursor];
        damp = out * 0.7 + damp * 0.3;
        buffer[cursor] = mix.send[index] + damp * 0.8;
        cursor = (cursor + 1) % buffer.length;
        wet[index] += out * 0.25;
      }
    }
    for (const delay of allpasses) {
      const buffer = new Float32Array(delay + spread);
      let cursor = 0;
      for (let index = 0; index < mix.length; index++) {
        const delayed = buffer[cursor];
        const input = wet[index];
        buffer[cursor] = input + delayed * 0.5;
        wet[index] = delayed - input * 0.5;
        cursor = (cursor + 1) % buffer.length;
      }
    }
    for (let index = 0; index < mix.length; index++) channel[index] += wet[index] * amount;
  }
}

/**
 * Fades the ends, tames peaks, and writes a 16-bit stereo WAV. With `drive`,
 * the mix is first scaled so its loudest sample reaches that level, which
 * sets how hard the soft clipper below bites (above 1: some grit).
 */
function writeWav(mix, file, fadeOut = 3, drive = 0) {
  if (drive > 0) {
    let raw = 0;
    for (let index = 0; index < mix.length; index++) {
      raw = Math.max(raw, Math.abs(mix.left[index]), Math.abs(mix.right[index]));
    }
    const scale = raw > 0 ? drive / raw : 1;
    for (let index = 0; index < mix.length; index++) {
      mix.left[index] *= scale;
      mix.right[index] *= scale;
    }
  }
  const fadeIn = Math.floor(0.02 * RATE);
  const fadeLength = Math.floor(fadeOut * RATE);
  let peak = 0;
  for (let index = 0; index < mix.length; index++) {
    let scale = 1;
    if (index < fadeIn) scale = index / fadeIn;
    const remaining = mix.length - index;
    if (remaining < fadeLength) scale *= remaining / fadeLength;
    mix.left[index] = Math.tanh(mix.left[index] * scale);
    mix.right[index] = Math.tanh(mix.right[index] * scale);
    peak = Math.max(peak, Math.abs(mix.left[index]), Math.abs(mix.right[index]));
  }
  const normalise = peak > 0 ? 0.89 / peak : 1;
  const data = Buffer.alloc(mix.length * 4);
  for (let index = 0; index < mix.length; index++) {
    data.writeInt16LE(Math.round(Math.max(-1, Math.min(1, mix.left[index] * normalise)) * 32767), index * 4);
    data.writeInt16LE(Math.round(Math.max(-1, Math.min(1, mix.right[index] * normalise)) * 32767), index * 4 + 2);
  }
  const header = Buffer.alloc(44);
  header.write("RIFF", 0);
  header.writeUInt32LE(36 + data.length, 4);
  header.write("WAVEfmt ", 8);
  header.writeUInt32LE(16, 16);
  header.writeUInt16LE(1, 20); // PCM
  header.writeUInt16LE(2, 22); // stereo
  header.writeUInt32LE(RATE, 24);
  header.writeUInt32LE(RATE * 4, 28);
  header.writeUInt16LE(4, 32);
  header.writeUInt16LE(16, 34);
  header.write("data", 36);
  header.writeUInt32LE(data.length, 40);
  writeFileSync(file, Buffer.concat([header, data]));
}

// ---------------------------------------------------------------------------
// Instruments
// ---------------------------------------------------------------------------

const lute = (mix, at, pitch, length, gain = 0.16, pan = 0) =>
  note(mix, { at, pitch, length, gain, pan, wave: "saw", attack: 0.003, decay: 0.35, sustain: 0.12, release: 0.25, cutoff: 3200, cutoffEnd: 700, reverb: 0.3 });

const pad = (mix, at, pitch, length, gain = 0.07, pan = 0) =>
  note(mix, { at, pitch, length, gain, pan, wave: "saw", attack: 0.9, decay: 0.5, sustain: 0.85, release: 1.4, cutoff: 950, detune: 0.004, reverb: 0.5 });

const bass = (mix, at, pitch, length, gain = 0.3) =>
  note(mix, { at, pitch, length, gain, wave: "triangle", attack: 0.01, decay: 0.2, sustain: 0.7, release: 0.12, cutoff: 500, reverb: 0.03 });

const flute = (mix, at, pitch, length, gain = 0.13, pan = 0.15) =>
  note(mix, { at, pitch, length, gain, pan, wave: "sine", attack: 0.06, decay: 0.1, sustain: 0.85, release: 0.25, vibrato: 0.006, partials: [[2, 0.12], [3, 0.04]], reverb: 0.45 });

const bell = (mix, at, pitch, gain = 0.1, pan = 0) =>
  note(mix, { at, pitch, length: 0.05, gain, pan, wave: "sine", attack: 0.002, decay: 0.05, sustain: 1, release: 3.2, partials: [[2.76, 0.35], [5.4, 0.18], [8.9, 0.06]], reverb: 0.7 });

// ---------------------------------------------------------------------------
// Song 1: Hearthside. 76 bpm, A minor, a lute over a slow pad, then a flute.
// ---------------------------------------------------------------------------

function hearthside() {
  const beat = 60 / 76;
  const bar = beat * 4;
  const bars = 21;
  const mix = createMix(bars * bar + 4);
  const chords = [
    { arp: [57, 60, 64, 69, 64, 60, 64, 60], pad: [57, 60, 64], root: 45, fifth: 52 }, // Am
    { arp: [53, 57, 60, 65, 60, 57, 60, 57], pad: [53, 57, 60], root: 41, fifth: 48 }, // F
    { arp: [60, 64, 67, 72, 67, 64, 67, 64], pad: [55, 60, 64], root: 48, fifth: 43 }, // C
    { arp: [55, 59, 62, 67, 62, 59, 62, 59], pad: [55, 59, 62], root: 43, fifth: 50 }, // G
  ];
  // [beat, pitch, beats] per bar, four bars to a phrase.
  const phraseA = [
    [[0, 76, 2], [2, 74, 1], [3, 72, 1]],
    [[0, 69, 3], [3, 72, 1]],
    [[0, 76, 1.5], [1.5, 79, 0.5], [2, 76, 2]],
    [[0, 74, 3]],
  ];
  const phraseB = [
    [[0, 81, 2], [2, 79, 1], [3, 76, 1]],
    [[0, 77, 2], [2, 76, 1], [3, 72, 1]],
    [[0, 79, 1.5], [1.5, 76, 0.5], [2, 72, 2]],
    [[0, 71, 2], [2, 74, 2]],
  ];
  for (let index = 0; index < bars; index++) {
    const start = index * bar;
    const cycle = Math.floor(index / 4);
    const last = index === bars - 1;
    const chord = last ? chords[0] : chords[index % 4];
    chord.pad.forEach((pitch, voice) => pad(mix, start, pitch, last ? bar * 1.5 : bar, 0.065, (voice - 1) * 0.5));
    if (last) {
      [57, 60, 64, 69].forEach((pitch, step) => lute(mix, start + step * 0.09, pitch, bar, 0.17, -0.2 + step * 0.13));
      bass(mix, start, 45, bar, 0.3);
      break;
    }
    chord.arp.forEach((pitch, step) => {
      const accent = step === 0 ? 1.25 : step % 2 === 0 ? 1 : 0.8;
      lute(mix, start + step * beat * 0.5, pitch, beat * 0.5, 0.15 * accent, step % 2 === 0 ? -0.25 : 0.25);
    });
    if (cycle >= 1) {
      bass(mix, start, chord.root, beat * 2, 0.3);
      bass(mix, start + beat * 2, cycle >= 3 ? chord.fifth : chord.root, beat * 2, 0.26);
    }
    const phrase = cycle === 2 ? phraseA : cycle === 3 ? phraseB : cycle === 4 ? phraseA : null;
    if (phrase) {
      for (const [at, pitch, length] of phrase[index % 4]) {
        flute(mix, start + at * beat, cycle === 4 ? pitch - 12 : pitch, length * beat * 0.95, cycle === 4 ? 0.1 : 0.13);
      }
    }
  }
  addReverb(mix, 0.55, 1.2);
  return mix;
}

// ---------------------------------------------------------------------------
// Song 2: Market Day. 112 bpm, D major, a quick tune with a light beat.
// ---------------------------------------------------------------------------

function marketDay() {
  const beat = 60 / 112;
  const bar = beat * 4;
  const bars = 33;
  const mix = createMix(bars * bar + 3);
  const random = noiseSource(20261204);
  const D = { tones: [50, 57, 62, 66], root: 38 };
  const G = { tones: [55, 62, 67, 71], root: 43 };
  const A = { tones: [57, 64, 69, 73], root: 45 };
  const Bm = { tones: [59, 66, 71, 74], root: 47 };
  const progression = [D, D, G, A, Bm, G, A, D];
  const tune = [
    [[0, 78, 0.5], [0.5, 81, 0.5], [1, 78, 0.5], [1.5, 74, 0.5], [2, 76, 0.5], [2.5, 78, 0.5], [3, 74, 1]],
    [[0, 69, 0.5], [0.5, 74, 0.5], [1, 78, 0.5], [1.5, 74, 0.5], [2, 76, 0.5], [2.5, 74, 0.5], [3, 71, 1]],
    [[0, 79, 0.5], [0.5, 83, 0.5], [1, 79, 0.5], [1.5, 74, 0.5], [2, 76, 0.5], [2.5, 79, 0.5], [3, 74, 1]],
    [[0, 76, 0.5], [0.5, 81, 0.5], [1, 76, 0.5], [1.5, 73, 0.5], [2, 71, 0.5], [2.5, 73, 0.5], [3, 76, 1]],
    [[0, 78, 0.5], [0.5, 74, 0.5], [1, 71, 0.5], [1.5, 74, 0.5], [2, 78, 0.5], [2.5, 83, 0.5], [3, 78, 1]],
    [[0, 79, 0.5], [0.5, 76, 0.5], [1, 74, 0.5], [1.5, 71, 0.5], [2, 74, 0.5], [2.5, 76, 0.5], [3, 79, 1]],
    [[0, 81, 0.5], [0.5, 76, 0.5], [1, 73, 0.5], [1.5, 76, 0.5], [2, 81, 0.5], [2.5, 83, 0.5], [3, 81, 1]],
    [[0, 78, 0.5], [0.5, 74, 0.5], [1, 69, 0.5], [1.5, 74, 0.5], [2, 74, 2]],
  ];
  for (let index = 0; index < bars; index++) {
    const start = index * bar;
    const cycle = Math.floor(index / 8);
    if (index === bars - 1) {
      // One last chord, let it ring.
      D.tones.forEach((pitch, step) => lute(mix, start + step * 0.03, pitch + 12, bar, 0.16, -0.3 + step * 0.2));
      bass(mix, start, 38, bar, 0.32);
      kick(mix, start, 0.5);
      break;
    }
    const chord = progression[index % 8];
    // Accompaniment: low string on the beat, chord on the off-beat.
    for (let step = 0; step < 4; step++) {
      lute(mix, start + step * beat, chord.tones[0] + (step % 2 === 0 ? 0 : 7), beat * 0.5, 0.13, -0.35);
      lute(mix, start + (step + 0.5) * beat, chord.tones[2], beat * 0.4, 0.09, 0.35);
      lute(mix, start + (step + 0.5) * beat, chord.tones[3], beat * 0.4, 0.08, 0.45);
    }
    bass(mix, start, chord.root, beat * 1.5, 0.3);
    bass(mix, start + beat * 2, chord.root + 7, beat * 1.5, 0.26);
    // Percussion builds up cycle by cycle.
    for (let step = 0; step < 8; step++) {
      noiseHit(mix, start + step * beat * 0.5, random, { gain: step % 2 === 0 ? 0.05 : 0.03, decay: 0.012, tone: 0.9, pan: 0.3 });
    }
    if (cycle >= 1) {
      kick(mix, start, 0.5);
      kick(mix, start + beat * 2, 0.45);
    }
    if (cycle >= 2) {
      noiseHit(mix, start + beat, random, { gain: 0.16, decay: 0.035, tone: 0.5, pan: -0.1 });
      noiseHit(mix, start + beat * 3, random, { gain: 0.16, decay: 0.035, tone: 0.5, pan: -0.1 });
    }
    if (cycle >= 1) {
      for (const [at, pitch, length] of tune[index % 8]) {
        flute(mix, start + at * beat, pitch, length * beat * 0.85, 0.12, 0.1);
        if (cycle === 3) lute(mix, start + at * beat, pitch - 12, length * beat * 0.8, 0.07, -0.1);
      }
    }
  }
  addReverb(mix, 0.35, 0.9);
  return mix;
}

// ---------------------------------------------------------------------------
// Song 3: Starlit Watch. 60 bpm, E minor, slow pads and far-off bells.
// ---------------------------------------------------------------------------

function starlitWatch() {
  const beat = 1;
  const bar = beat * 4;
  const bars = 16;
  const mix = createMix(bars * bar + 6);
  const chords = [
    { pad: [52, 55, 59, 64], root: 40 }, // Em
    { pad: [48, 52, 55, 64], root: 36 }, // C
    { pad: [50, 55, 59, 62], root: 43 }, // G
    { pad: [50, 54, 57, 62], root: 38 }, // D
  ];
  const bells = [
    [[0, 83], [2.5, 88]],
    [[1, 79], [3, 76]],
    [[0.5, 86], [2, 83]],
    [[1.5, 81], [3.5, 78]],
  ];
  for (let index = 0; index < bars; index++) {
    const start = index * bar;
    const cycle = Math.floor(index / 4);
    const chord = chords[index % 4];
    chord.pad.forEach((pitch, voice) => pad(mix, start, pitch, bar * 1.05, 0.075, (voice - 1.5) * 0.45));
    note(mix, { at: start, pitch: chord.root, length: bar, gain: 0.22, wave: "sine", attack: 0.6, decay: 0.4, sustain: 0.9, release: 1.2, reverb: 0.1 });
    if (cycle >= 1) {
      bells[index % 4].forEach(([at, pitch], which) => {
        // The third time round the bells answer an octave lower.
        const shifted = cycle === 2 && which === 1 ? pitch - 12 : pitch;
        bell(mix, start + at * beat, shifted, 0.085, which === 0 ? -0.4 : 0.4);
      });
    }
    if (cycle === 3 && index % 2 === 0) {
      flute(mix, start + beat, chord.pad[3] + 12, beat * 2.5, 0.07, 0);
    }
  }
  addReverb(mix, 0.8, 1.6);
  return mix;
}

// ---------------------------------------------------------------------------
// Instruments for the fight songs
// ---------------------------------------------------------------------------

/** Short, hard string stroke: the engine of an ostinato. */
const stab = (mix, at, pitch, length, gain = 0.1, pan = 0) =>
  note(mix, { at, pitch, length, gain: gain * 1.5, pan, wave: "saw", attack: 0.004, decay: 0.08, sustain: 0.3, release: 0.05, cutoff: 3600, cutoffEnd: 1900, detune: 0.006, reverb: 0.22 });

/** Brass that opens up while it is held. */
const brass = (mix, at, pitch, length, gain = 0.1, pan = 0) =>
  note(mix, { at, pitch, length, gain: gain * 1.9, pan, wave: "saw", attack: 0.045, decay: 0.2, sustain: 0.8, release: 0.16, cutoff: 1000, cutoffEnd: 3600, detune: 0.005, reverb: 0.32 });

/** Gritty low bass. */
const growl = (mix, at, pitch, length, gain = 0.22) =>
  note(mix, { at, pitch, length, gain: gain * 0.5, wave: "saw", attack: 0.004, decay: 0.07, sustain: 0.65, release: 0.04, cutoff: 700, detune: 0.004, reverb: 0.02 });

/** A lead that cuts through. */
const lead = (mix, at, pitch, length, gain = 0.1, pan = 0.1) =>
  note(mix, { at, pitch, length, gain: gain * 2.2, pan, wave: "square", attack: 0.01, decay: 0.12, sustain: 0.7, release: 0.1, cutoff: 4200, detune: 0.004, vibrato: 0.005, vibratoRate: 5.5, reverb: 0.3 });

/** A tuned drum (tom, timpani): a sine that drops into its pitch. */
function drum(mix, at, pitch, gain = 0.4, pan = 0, decay = 8) {
  const start = Math.floor(at * RATE);
  const total = Math.floor(0.7 * RATE);
  const base = hz(pitch);
  const leftGain = Math.cos(((pan + 1) * Math.PI) / 4) * 1.4;
  const rightGain = Math.sin(((pan + 1) * Math.PI) / 4) * 1.4;
  let phase = 0;
  for (let index = 0; index < total && start + index < mix.length; index++) {
    const time = index / RATE;
    phase += (base * (1 + 0.7 * Math.exp(-time * 35))) / RATE;
    const sample = Math.sin(2 * Math.PI * phase) * Math.exp(-time * decay) * gain * 0.6;
    mix.left[start + index] += sample * leftGain;
    mix.right[start + index] += sample * rightGain;
    mix.send[start + index] += sample * 0.2;
  }
}

/** The kick of the fight songs: the same drum, held back to leave room for the tune. */
const thump = (mix, at, gain = 0.5) => kick(mix, at, gain * 0.6);

function snare(mix, at, random, gain = 0.26, pan = -0.05) {
  noiseHit(mix, at, random, { gain, decay: 0.05, tone: 0.5, pan, reverb: 0.22 });
  note(mix, { at, pitch: 55, length: 0.03, gain: gain * 0.6, pan, wave: "sine", attack: 0.001, decay: 0.04, sustain: 0.2, release: 0.05, reverb: 0.1 });
}

const hat = (mix, at, random, gain = 0.04, pan = 0.3) => noiseHit(mix, at, random, { gain, decay: 0.012, tone: 0.9, pan });

const crash = (mix, at, random, gain = 0.1) => noiseHit(mix, at, random, { gain, decay: 0.3, tone: 0.85, pan: 0.1, reverb: 0.5 });

// ---------------------------------------------------------------------------
// Song 4: Into the Depths. 132 bpm, D minor. A string ostinato that never
// lets up, drums and brass joining in, a theme over the top, one breath in
// the middle.
// ---------------------------------------------------------------------------

function intoTheDepths() {
  const beat = 60 / 132;
  const bar = beat * 4;
  const bars = 41;
  const mix = createMix(bars * bar + 3);
  const random = noiseSource(4104);
  // i - i - VI - V. `third` is the chord's third above the root, in semitones.
  const chords = [
    { root: 38, third: 3, tones: [50, 53, 57] }, // Dm
    { root: 38, third: 3, tones: [50, 53, 57] }, // Dm
    { root: 34, third: 4, tones: [46, 50, 53] }, // Bb
    { root: 33, third: 4, tones: [45, 49, 52] }, // A
  ];
  const themeA = [
    [[0, 74, 1.5], [1.5, 77, 0.5], [2, 76, 1], [3, 74, 1]],
    [[0, 81, 2], [2, 79, 1], [3, 77, 1]],
    [[0, 77, 1.5], [1.5, 79, 0.5], [2, 77, 1], [3, 74, 1]],
    [[0, 76, 2], [2, 73, 1], [3, 76, 1]],
  ];
  const themeB = [
    [[0, 81, 1.5], [1.5, 82, 0.5], [2, 81, 1], [3, 77, 1]],
    [[0, 86, 2], [2, 84, 1], [3, 81, 1]],
    [[0, 82, 1.5], [1.5, 81, 0.5], [2, 79, 1], [3, 77, 1]],
    [[0, 81, 3], [3, 85, 1]],
  ];
  const themes = { 3: themeA, 4: themeB, 6: themeA, 7: themeB, 8: themeA, 9: themeB };
  for (let index = 0; index < bars; index++) {
    const start = index * bar;
    const cycle = Math.floor(index / 4);
    if (index === bars - 1) {
      // The last blow.
      growl(mix, start, 38, bar * 1.2, 0.3);
      [50, 57, 62, 69].forEach((pitch, voice) => brass(mix, start, pitch, bar * 1.2, 0.09, (voice - 1.5) * 0.4));
      thump(mix, start, 0.8);
      drum(mix, start, 38, 0.5, 0, 5);
      crash(mix, start, random, 0.16);
      break;
    }
    const chord = chords[index % 4];
    const breath = cycle === 5; // the breakdown
    const full = cycle >= 1 && !breath;

    // The ostinato: root, root, octave, root, third, root, fifth, root.
    [0, 0, 12, 0, chord.third, 0, 7, 0].forEach((offset, step) => {
      const accent = step === 0 ? 1.3 : step % 2 === 0 ? 1.05 : 0.8;
      stab(mix, start + step * beat * 0.5, chord.root + 12 + offset, beat * 0.42, 0.11 * accent * (breath ? 0.75 : 1), step % 2 === 0 ? -0.3 : 0.3);
    });

    if (full) {
      for (let step = 0; step < 8; step++) {
        growl(mix, start + step * beat * 0.5, chord.root, beat * 0.4, step % 2 === 0 ? 0.24 : 0.16);
      }
      for (const at of index % 2 === 0 ? [0, 1.5, 2] : [0, 1.5, 2, 3.5]) thump(mix, start + at * beat, 0.7);
      snare(mix, start + beat, random);
      snare(mix, start + beat * 3, random);
      const hats = cycle >= 3 ? 16 : 8;
      for (let step = 0; step < hats; step++) {
        hat(mix, start + (step * bar) / hats, random, step % (hats / 4) === 0 ? 0.05 : 0.028);
      }
      if (index % 4 === 3) {
        // A fill down the toms into the next cycle.
        [50, 47, 43, 40].forEach((pitch, step) => drum(mix, start + (3 + step * 0.25) * beat, pitch, 0.34, -0.4 + step * 0.27, 10));
      }
      if (index % 4 === 0 && cycle >= 2) crash(mix, start, random);
    } else {
      growl(mix, start, chord.root, bar * 0.98, 0.17);
      if (breath) {
        drum(mix, start, 38, 0.42, -0.2, 5);
        drum(mix, start + beat * 2.5, 45, 0.3, 0.2, 6);
        if (index % 4 === 3) {
          // A roll that swells back into the fight.
          for (let step = 0; step < 16; step++) {
            snare(mix, start + step * beat * 0.25, random, 0.06 + step * 0.014);
          }
        }
      } else {
        thump(mix, start, 0.6); // a heartbeat
        thump(mix, start + beat * 2.5, 0.4);
      }
    }

    if (cycle >= 2 && !breath) {
      chord.tones.forEach((pitch, voice) => brass(mix, start, pitch, bar * 0.95, 0.07, (voice - 1) * 0.5));
      brass(mix, start, chord.root + 12, bar * 0.95, 0.08, 0);
    }
    if (breath) {
      chord.tones.forEach((pitch, voice) => pad(mix, start, pitch + 12, bar, 0.06, (voice - 1) * 0.5));
    }

    const theme = themes[cycle];
    if (theme) {
      for (const [at, pitch, length] of theme[index % 4]) {
        lead(mix, start + at * beat, pitch, length * beat * 0.92, 0.1);
        if (cycle >= 8) brass(mix, start + at * beat, pitch - 12, length * beat * 0.9, 0.06, -0.2);
      }
    }
  }
  addReverb(mix, 0.4, 1.1);
  return mix;
}

// ---------------------------------------------------------------------------
// Song 5: Boss Pull. 160 bpm, E minor. A galloping riff, four on the floor,
// brass power chords and a theme that climbs.
// ---------------------------------------------------------------------------

function bossPull() {
  const beat = 60 / 160;
  const bar = beat * 4;
  const bars = 49;
  const mix = createMix(bars * bar + 3);
  const random = noiseSource(5160);
  const Em = { root: 40, tones: [52, 55, 59] };
  const C = { root: 36, tones: [48, 52, 55] };
  const D = { root: 38, tones: [50, 54, 57] };
  const G = { root: 43, tones: [55, 59, 62] };
  const Am = { root: 45, tones: [57, 60, 64] };
  const B = { root: 47, tones: [59, 63, 66] };
  const progression = [Em, Em, C, D, Em, G, Am, B];
  const theme = [
    [[0, 71, 1], [1, 76, 1], [2, 79, 1], [3, 78, 1]],
    [[0, 76, 2], [2, 71, 1], [3, 74, 1]],
    [[0, 72, 1], [1, 76, 1], [2, 79, 1], [3, 76, 1]],
    [[0, 78, 2], [2, 81, 1], [3, 78, 1]],
    [[0, 79, 1], [1, 83, 1], [2, 81, 1], [3, 79, 1]],
    [[0, 83, 2], [2, 86, 1], [3, 83, 1]],
    [[0, 84, 1], [1, 83, 1], [2, 81, 1], [3, 76, 1]],
    [[0, 78, 1.5], [1.5, 75, 0.5], [2, 78, 1], [3, 83, 1]],
  ];
  for (let index = 0; index < bars; index++) {
    const start = index * bar;
    const section = Math.floor(index / 8);
    if (index === bars - 1) {
      growl(mix, start, 40, bar * 1.5, 0.32);
      [52, 59, 64, 71].forEach((pitch, voice) => brass(mix, start, pitch, bar * 1.5, 0.09, (voice - 1.5) * 0.4));
      thump(mix, start, 0.85);
      drum(mix, start, 40, 0.5, 0, 4);
      crash(mix, start, random, 0.17);
      break;
    }
    const chord = progression[index % 8];
    const inBar = index % 8;
    const breakdown = section === 4;

    if (breakdown && inBar < 4) {
      // Half time: the riff holds its breath.
      growl(mix, start, chord.root, bar * 0.97, 0.26);
      chord.tones.forEach((pitch, voice) => brass(mix, start, pitch, bar * 0.95, 0.075, (voice - 1) * 0.5));
      drum(mix, start, 40, 0.45, -0.3, 5);
      drum(mix, start + beat * 1.5, 47, 0.3, 0.1, 7);
      drum(mix, start + beat * 2, 40, 0.4, -0.3, 5);
      drum(mix, start + beat * 3, 45, 0.3, 0.3, 7);
      drum(mix, start + beat * 3.5, 43, 0.3, 0.3, 7);
      continue;
    }

    // The gallop: an eighth and two sixteenths on every beat.
    for (let count = 0; count < 4; count++) {
      const pitch = count === 3 ? chord.root + 7 : chord.root;
      for (const [offset, level] of [[0, 1], [0.5, 0.7], [0.75, 0.8]]) {
        const at = start + (count + offset) * beat;
        growl(mix, at, pitch, beat * 0.2, 0.24 * level);
        stab(mix, at, pitch + 12, beat * 0.18, 0.1 * level, offset === 0 ? -0.3 : 0.3);
      }
    }

    if (breakdown) {
      // The second half of the breakdown: a roll that winds the spring.
      const strokes = inBar < 6 ? 8 : 16;
      for (let step = 0; step < strokes; step++) {
        snare(mix, start + (step * bar) / strokes, random, 0.07 + ((inBar - 4) * strokes + step) * 0.0035);
      }
      thump(mix, start, 0.7);
      thump(mix, start + beat * 2, 0.7);
      continue;
    }

    for (let count = 0; count < 4; count++) thump(mix, start + count * beat, 0.72);
    if (index % 2 === 1) thump(mix, start + beat * 3.75, 0.6);
    const hats = section >= 3 ? 16 : 8;
    for (let step = 0; step < hats; step++) {
      hat(mix, start + (step * bar) / hats, random, step % (hats / 4) === 0 ? 0.05 : 0.028);
    }
    if (section >= 1) {
      snare(mix, start + beat, random, 0.28);
      snare(mix, start + beat * 3, random, 0.28);
      chord.tones.forEach((pitch, voice) => brass(mix, start, pitch, beat * 3, 0.07, (voice - 1) * 0.5));
    }
    if (inBar === 0 && section >= 1) crash(mix, start, random, 0.12);
    if (section === 5 && inBar % 2 === 0) crash(mix, start, random, 0.09);
    if (inBar === 7) {
      [52, 50, 47, 45, 43, 40].forEach((pitch, step) => drum(mix, start + (2.5 + step * 0.25) * beat, pitch, 0.3, -0.5 + step * 0.2, 11));
    }

    if (section === 2 || section === 3 || section === 5) {
      for (const [at, pitch, length] of theme[inBar]) {
        lead(mix, start + at * beat, pitch, length * beat * 0.92, 0.1);
        if (section >= 3) lead(mix, start + at * beat, pitch + 12, length * beat * 0.9, 0.045, -0.3);
        if (section === 5) brass(mix, start + at * beat, pitch - 12, length * beat * 0.9, 0.055, 0.3);
      }
    }
  }
  addReverb(mix, 0.35, 1.0);
  return mix;
}

// ---------------------------------------------------------------------------
// Song 6: Last Stand. A war march in twelve-eight, C minor: big drums,
// strings in triplets, and brass carrying the tune.
// ---------------------------------------------------------------------------

function lastStand() {
  const beat = 0.6; // a dotted quarter: three triplet eighths
  const third = beat / 3;
  const bar = beat * 4;
  const bars = 33;
  const mix = createMix(bars * bar + 4);
  const random = noiseSource(6128);
  const Cm = { root: 36, tones: [60, 63, 67] };
  const Ab = { root: 44, tones: [56, 60, 63] };
  const Eb = { root: 39, tones: [58, 63, 67] };
  const G = { root: 43, tones: [59, 62, 67] };
  const Fm = { root: 41, tones: [60, 65, 68] };
  const progression = [Cm, Ab, Eb, G, Cm, Fm, G, G];
  const theme = [
    [[0, 67, 2], [2, 72, 1], [3, 75, 1]],
    [[0, 75, 2], [2, 72, 1], [3, 68, 1]],
    [[0, 70, 2], [2, 75, 1], [3, 79, 1]],
    [[0, 79, 1.5], [1.5, 77, 0.5], [2, 74, 1], [3, 71, 1]],
    [[0, 72, 2], [2, 75, 1], [3, 79, 1]],
    [[0, 80, 2], [2, 79, 1], [3, 77, 1]],
    [[0, 74, 1], [1, 79, 1], [2, 83, 2]],
    [[0, 86, 3], [3, 83, 1]],
  ];
  for (let index = 0; index < bars; index++) {
    const start = index * bar;
    const cycle = Math.floor(index / 8);
    if (index === bars - 1) {
      growl(mix, start, 36, bar * 1.4, 0.3);
      [48, 55, 60, 63, 67].forEach((pitch, voice) => brass(mix, start, pitch, bar * 1.4, 0.08, (voice - 2) * 0.35));
      drum(mix, start, 36, 0.6, 0, 3.5);
      thump(mix, start, 0.8);
      crash(mix, start, random, 0.16);
      break;
    }
    const chord = progression[index % 8];
    const inBar = index % 8;

    // War drums: two great blows a bar, the smaller drums answering.
    drum(mix, start, 36, 0.55, -0.1, 5);
    drum(mix, start + beat * 2, 36, 0.48, -0.1, 5);
    for (const step of [3, 9, 10, 11]) drum(mix, start + step * third, step === 3 ? 43 : 41 + (step - 9) * 2, 0.26, 0.35, 9);
    if (cycle >= 1) {
      thump(mix, start, 0.7);
      thump(mix, start + beat * 2, 0.65);
      snare(mix, start + beat, random, 0.22);
      snare(mix, start + beat * 3, random, 0.22);
    }
    if (cycle >= 2) {
      for (let step = 0; step < 12; step++) hat(mix, start + step * third, random, step % 3 === 0 ? 0.045 : 0.025);
      if (inBar === 0 || inBar === 4) crash(mix, start, random, 0.11);
    }
    if (inBar === 7 && cycle >= 1) {
      // A roll on the low drum into the next cycle.
      for (let step = 0; step < 6; step++) drum(mix, start + (9 + step * 0.5) * third, 36, 0.2 + step * 0.05, 0, 12);
    }

    // Strings in triplets: up on the strong beats, down on the weak ones.
    for (let count = 0; count < 4; count++) {
      const order = count % 2 === 0 ? [0, 1, 2] : [2, 1, 0];
      order.forEach((voice, step) => {
        const level = (cycle >= 2 ? 0.1 : 0.075) * (step === 0 ? 1.25 : 0.85);
        stab(mix, start + count * beat + step * third, chord.tones[voice], third * 0.8, level, step === 1 ? 0.3 : -0.3);
      });
    }

    growl(mix, start, chord.root, beat * 1.9, 0.24);
    growl(mix, start + beat * 2, chord.root, beat * 1.9, 0.21);
    chord.tones.forEach((pitch, voice) => pad(mix, start, pitch - 12, bar, 0.05, (voice - 1) * 0.5));

    if (cycle >= 1) {
      for (const [at, pitch, length] of theme[inBar]) {
        brass(mix, start + at * beat, pitch - 12, length * beat * 0.94, cycle >= 3 ? 0.12 : 0.1, -0.15);
        if (cycle >= 2) lead(mix, start + at * beat, pitch, length * beat * 0.92, 0.07, 0.25);
        if (cycle >= 3) brass(mix, start + at * beat, pitch - 24, length * beat * 0.94, 0.07, 0.1);
      }
    }
  }
  addReverb(mix, 0.45, 1.3);
  return mix;
}

// ---------------------------------------------------------------------------
// Build
// ---------------------------------------------------------------------------

// `drive` sets how hard a song is pushed into the soft clipper; the calm
// songs are left as they are.
const songs = [
  { title: "Hearthside (demo)", render: hearthside },
  { title: "Market Day (demo)", render: marketDay },
  { title: "Starlit Watch (demo)", render: starlitWatch },
  { title: "Into the Depths (demo)", render: intoTheDepths, drive: 1.5 },
  { title: "Boss Pull (demo)", render: bossPull, drive: 1.6 },
  { title: "Last Stand (demo)", render: lastStand, drive: 1.4 },
];

const everything = process.argv.includes("--all");
const work = mkdtempSync(join(tmpdir(), "glp-demo-"));
try {
  const library = loadLibrary();
  let changed = 0;
  for (const song of songs) {
    const existing = library.tracks.find((track) => track.title === song.title);
    if (existing && !everything) {
      console.log(`Kept ${existing.id}. ${existing.title} (already in the library; --all renders it again)`);
      continue;
    }
    const wav = join(work, "demo.wav");
    writeWav(song.render(), wav, 3, song.drive ?? 0);
    const result = addTrack(library, wav, {
      title: song.title,
      artist: DEMO_ARTIST,
      license: DEMO_LICENSE,
      source: DEMO_SOURCE,
      replaceId: existing?.id,
    });
    if (!result.ok) {
      console.error(`error: ${song.title}: ${result.error}`);
      process.exit(1);
    }
    changed++;
    console.log(`${existing ? "Replaced" : "Added"} ${result.track.id}. ${result.track.title} (${result.track.duration}s)`);
  }
  if (changed > 0) saveLibrary(library);
} finally {
  rmSync(work, { recursive: true, force: true });
}
