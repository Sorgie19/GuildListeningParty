// Generates the artwork the addon ships. It is original and procedural: the
// shapes are defined mathematically below and rasterised with supersampling,
// so there is no source image and nothing derived from game assets.
//
//   node scripts/dev/generate-assets.mjs
//
// Output (committed to the repository; rerun only to change the art):
//   GuildListeningParty/Media/Icon.tga   64x64   addon list and minimap icon
//
// The TGA is uncompressed 32-bit with a power-of-two size, which the game
// client loads directly. Needs only Node.js; the output is deterministic.

import { mkdirSync, writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const root = join(dirname(fileURLToPath(import.meta.url)), "..", "..");
const SAMPLES = 6; // supersampling grid per pixel axis

const clamp = (v, lo = 0, hi = 1) => Math.min(hi, Math.max(lo, v));
const mix = (a, b, t) => a + (b - a) * t;
const mixColor = (a, b, t) => [mix(a[0], b[0], t), mix(a[1], b[1], t), mix(a[2], b[2], t)];

/** Composites `src` ([r,g,b,a], straight alpha) over `dst`. */
function over(dst, src) {
  const a = src[3] + dst[3] * (1 - src[3]);
  if (a <= 0) return [0, 0, 0, 0];
  return [
    (src[0] * src[3] + dst[0] * dst[3] * (1 - src[3])) / a,
    (src[1] * src[3] + dst[1] * dst[3] * (1 - src[3])) / a,
    (src[2] * src[3] + dst[2] * dst[3] * (1 - src[3])) / a,
    a,
  ];
}

/**
 * Rasterises `shade(x, y)` (x and y in -1..1, y pointing down) into an RGBA
 * byte buffer. `shade` returns [r, g, b, a] with straight alpha in 0..1.
 */
function render(size, shade) {
  const pixels = Buffer.alloc(size * size * 4);
  for (let py = 0; py < size; py++) {
    for (let px = 0; px < size; px++) {
      let r = 0, g = 0, b = 0, a = 0;
      for (let sy = 0; sy < SAMPLES; sy++) {
        for (let sx = 0; sx < SAMPLES; sx++) {
          const x = ((px + (sx + 0.5) / SAMPLES) / size) * 2 - 1;
          const y = ((py + (sy + 0.5) / SAMPLES) / size) * 2 - 1;
          const c = shade(x, y);
          r += c[0] * c[3];
          g += c[1] * c[3];
          b += c[2] * c[3];
          a += c[3];
        }
      }
      const n = SAMPLES * SAMPLES;
      const offset = (py * size + px) * 4;
      // Un-premultiply so edge pixels keep the shape's colour.
      pixels[offset] = a > 0 ? Math.round(clamp(r / a) * 255) : 0;
      pixels[offset + 1] = a > 0 ? Math.round(clamp(g / a) * 255) : 0;
      pixels[offset + 2] = a > 0 ? Math.round(clamp(b / a) * 255) : 0;
      pixels[offset + 3] = Math.round(clamp(a / n) * 255);
    }
  }
  return pixels;
}

function encodeTga(size, rgba) {
  const header = Buffer.alloc(18);
  header[2] = 2; // uncompressed true colour
  header.writeUInt16LE(size, 12);
  header.writeUInt16LE(size, 14);
  header[16] = 32; // bits per pixel
  header[17] = 8; // 8 alpha bits, origin bottom-left
  const body = Buffer.alloc(size * size * 4);
  for (let y = 0; y < size; y++) {
    const sourceRow = size - 1 - y;
    for (let x = 0; x < size; x++) {
      const from = (sourceRow * size + x) * 4;
      const to = (y * size + x) * 4;
      body[to] = rgba[from + 2]; // B
      body[to + 1] = rgba[from + 1]; // G
      body[to + 2] = rgba[from]; // R
      body[to + 3] = rgba[from + 3]; // A
    }
  }
  return Buffer.concat([header, body]);
}

// A record: dark vinyl with fine grooves, a teal label and a gold spindle,
// with two sound-wave arcs coming off its upper right.
function icon(x, y) {
  const radius = Math.hypot(x, y);
  const angle = Math.atan2(y, x);
  let pixel = [0, 0, 0, 0];

  if (radius <= 0.92) {
    // Vinyl, with a soft sheen across two opposite wedges.
    const sheen = Math.pow(Math.abs(Math.cos(angle - 0.9)), 6);
    const groove = 0.5 + 0.5 * Math.sin(radius * 70);
    const shade = 0.07 + 0.05 * groove + 0.2 * sheen;
    pixel = over(pixel, [shade, shade, shade * 1.08, 1]);
  }
  if (radius > 0.86 && radius <= 0.92) {
    pixel = over(pixel, [0.62, 0.47, 0.25, 1]); // bronze rim
  }
  if (radius <= 0.4) {
    const label = mixColor([0.2, 0.62, 0.66], [0.33, 0.8, 0.82], clamp(0.5 - y));
    pixel = over(pixel, [...label, 1]);
  }
  if (radius <= 0.09) {
    pixel = over(pixel, [1, 0.82, 0, 1]); // gold spindle
  }
  // Sound waves: two arcs centred on the record's upper right edge.
  const wx = x - 0.5;
  const wy = y + 0.5;
  const waveRadius = Math.hypot(wx, wy);
  const waveAngle = Math.atan2(wy, wx);
  if (waveAngle > -1.35 && waveAngle < -0.2) {
    for (const ring of [0.26, 0.42]) {
      if (Math.abs(waveRadius - ring) < 0.045) pixel = over(pixel, [1, 0.82, 0, 0.95]);
    }
  }
  return pixel;
}

const target = join(root, "GuildListeningParty", "Media", "Icon.tga");
mkdirSync(dirname(target), { recursive: true });
writeFileSync(target, encodeTga(64, render(64, icon)));
console.log(`wrote ${target}`);
