// Synthesizes the card swipe sounds (a soft book page turning) as small WAV files:
//   node tool/generate_swipe_sounds.mjs
// Output: assets/sounds/swipe_known.wav, assets/sounds/swipe_unknown.wav
// The web prototype embeds the code between the <synth> markers verbatim,
// so both play exactly the same sound.
import { mkdirSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const RATE = 44100;

// <synth>
/**
 * A book page turning: paper rustle (low-passed noise with a slow crinkle)
 * that swells and fades, brightest mid-turn, then a soft low "flap" as the
 * page settles. No sharp attack, so it stays gentle when repeated.
 * known = right swipe (a touch brighter), otherwise left swipe.
 */
function pageTurnSamples(rate, known) {
  const ms = 400, n = Math.round(rate * ms / 1000), out = new Float32Array(n);
  let s = (known ? 7 : 11) >>> 0;
  const rand = () => { s = (s * 1664525 + 1013904223) >>> 0; return s / 4294967296 * 2 - 1; };
  const biquad = () => {
    let x1 = 0, x2 = 0, y1 = 0, y2 = 0;
    return (x, type, f, q) => {
      const w = 2 * Math.PI * f / rate, c = Math.cos(w), a = Math.sin(w) / (2 * q);
      const b0 = type === 'lp' ? (1 - c) / 2 : (1 + c) / 2;
      const b1 = type === 'lp' ? 1 - c : -(1 + c);
      const y = (b0 * x + b1 * x1 + b0 * x2 + 2 * c * y1 - (1 - a) * y2) / (1 + a);
      x2 = x1; x1 = x; y2 = y1; y1 = y;
      return y;
    };
  };
  const lp = biquad(), hp = biquad(), flapLp = biquad();
  const lo = known ? 900 : 750, hi = known ? 2600 : 2100;
  let crinkle = .5;
  for (let i = 0; i < n; i++) {
    const t = i / n;
    // paper texture: a slowly wandering loudness, like fibres catching
    crinkle += ((rand() + 1) / 2 - crinkle) * .006;
    const rustle = rand() * (.35 + crinkle * 1.3);
    const cutoff = lo + (hi - lo) * Math.sin(Math.PI * Math.min(1, t * 1.15));
    let y = hp(lp(rustle, 'lp', cutoff, .6), 'hp', 220, .6);
    const env = t < .42 ? .5 - .5 * Math.cos(Math.PI * t / .42) : Math.exp(-(t - .42) * 5.2);
    y *= env;
    // the page settling: a short, very soft low thump
    const ft = (t - .7) / .16;
    if (ft > 0 && ft < 1) y += flapLp(rand() * Math.sin(Math.PI * ft), 'lp', 380, .7) * 1.4;
    out[i] = y;
  }
  let peak = 0;
  for (const v of out) peak = Math.max(peak, Math.abs(v));
  const fade = Math.round(rate * .03);
  for (let i = 0; i < n; i++) {
    out[i] *= .42 / peak;
    if (i >= n - fade) out[i] *= (n - 1 - i) / fade;
  }
  return out;
}
// </synth>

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
writeFileSync(join(dir, 'swipe_known.wav'), wav(pageTurnSamples(RATE, true)));
writeFileSync(join(dir, 'swipe_unknown.wav'), wav(pageTurnSamples(RATE, false)));
console.log('wrote', dir);
