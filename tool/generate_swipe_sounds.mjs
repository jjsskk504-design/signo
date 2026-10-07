// Synthesizes the card swipe sounds (a soft paper "whoosh") as small WAV files:
//   node tool/generate_swipe_sounds.mjs
// Output: assets/sounds/swipe_known.wav, assets/sounds/swipe_unknown.wav
// The web prototype plays the same recipe with the Web Audio API.
import { mkdirSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const RATE = 44100;

/** Seeded noise so the files are identical on every run. */
function rng(seed) {
  let s = seed >>> 0;
  return () => {
    s = (s * 1664525 + 1013904223) >>> 0;
    return s / 4294967296 * 2 - 1;
  };
}

/**
 * Band-passed noise whose centre frequency sweeps from `f0` to `f1`, with a
 * fast attack and exponential decay, plus a faint paper "tick" at the start.
 */
function whoosh({ f0, f1, ms = 210, q = 1.4, gain = .55, seed = 7 }) {
  const n = Math.round(RATE * ms / 1000), out = new Float32Array(n), rand = rng(seed);
  let x1 = 0, x2 = 0, y1 = 0, y2 = 0;
  for (let i = 0; i < n; i++) {
    const t = i / n;
    const f = f0 * Math.pow(f1 / f0, t);
    const w = 2 * Math.PI * f / RATE, alpha = Math.sin(w) / (2 * q), cosw = Math.cos(w);
    const b0 = alpha, b2 = -alpha, a0 = 1 + alpha, a1 = -2 * cosw, a2 = 1 - alpha;
    const x = rand();
    const y = (b0 * x + b2 * x2 - a1 * y1 - a2 * y2) / a0;
    x2 = x1; x1 = x; y2 = y1; y1 = y;
    const env = Math.min(1, i / (RATE * .012)) * Math.exp(-4.2 * t);
    const tick = i < RATE * .004 ? rand() * .35 * (1 - i / (RATE * .004)) : 0;
    out[i] = (y * env * 2.2 + tick) * gain;
  }
  // fade the last 8 ms to avoid a click
  const tail = Math.round(RATE * .008);
  for (let i = 0; i < tail; i++) out[n - 1 - i] *= i / tail;
  return out;
}

function wav(samples) {
  const data = Buffer.alloc(samples.length * 2);
  samples.forEach((s, i) => data.writeInt16LE(Math.max(-32768, Math.min(32767, Math.round(s * 32767))), i * 2));
  const h = Buffer.alloc(44);
  h.write('RIFF', 0); h.writeUInt32LE(36 + data.length, 4); h.write('WAVE', 8);
  h.write('fmt ', 12); h.writeUInt32LE(16, 16); h.writeUInt16LE(1, 20); h.writeUInt16LE(1, 22);
  h.writeUInt32LE(RATE, 24); h.writeUInt32LE(RATE * 2, 28); h.writeUInt16LE(2, 32); h.writeUInt16LE(16, 34);
  h.write('data', 36); h.writeUInt32LE(data.length, 40);
  return Buffer.concat([h, data]);
}

const dir = join(root, 'assets', 'sounds');
mkdirSync(dir, { recursive: true });
writeFileSync(join(dir, 'swipe_known.wav'), wav(whoosh({ f0: 900, f1: 3200, seed: 7 })));
writeFileSync(join(dir, 'swipe_unknown.wav'), wav(whoosh({ f0: 700, f1: 1900, seed: 11 })));
console.log('wrote', dir);
