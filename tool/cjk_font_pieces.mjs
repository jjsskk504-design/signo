// Which pieces of the Noto Sans JP and SC web fonts hold the Japanese and
// Chinese characters the app itself shows (its UI strings, content and
// code), so the web build can bundle exactly those and never depend on
// fonts.gstatic.com for its own text (the Claude artifact can't reach it).
//   node tool/cjk_font_pieces.mjs        (after flutter build web)
// Copies the pieces to assets/fonts/cjk/ and writes lib/ui/cjk_fonts.g.dart.
// The pieces are the ones Flutter's web engine itself downloads, cached in
// build/font_cache like tool/build_artifact.mjs does.
import { brotliDecompressSync } from 'node:zlib';
import { existsSync, mkdirSync, readFileSync, readdirSync, rmSync, statSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const cache = join(root, 'build', 'font_cache');

/** Code points in a WOFF2 font's cmap. */
export function woff2CodePoints(buf) {
  if (buf.toString('latin1', 0, 4) !== 'wOF2') throw new Error('not WOFF2');
  const numTables = buf.readUInt16BE(12);
  let p = 48;
  const base128 = () => {
    let v = 0;
    for (let i = 0; i < 5; i++) {
      const b = buf[p++];
      v = v * 128 + (b & 0x7f);
      if (!(b & 0x80)) return v;
    }
    throw new Error('bad UIntBase128');
  };
  const tables = [];
  for (let i = 0; i < numTables; i++) {
    const flags = buf[p++];
    const tagIndex = flags & 0x3f, version = flags >> 6;
    if (tagIndex === 63) p += 4;
    const origLength = base128();
    // glyf/loca (10, 11) are transformed at version 0; the rest at 1–3.
    const transformed = tagIndex === 10 || tagIndex === 11 ? version !== 3 : version !== 0;
    const length = transformed ? base128() : origLength;
    tables.push({ tagIndex, length });
  }
  const data = brotliDecompressSync(buf.subarray(p, p + buf.readUInt32BE(20)));
  let off = 0, cmap = null;
  for (const t of tables) {
    if (t.tagIndex === 0) cmap = data.subarray(off, off + t.length);
    off += t.length;
  }
  if (!cmap) throw new Error('no cmap');
  const points = new Set();
  const n = cmap.readUInt16BE(2);
  const subs = [];
  for (let i = 0; i < n; i++) {
    const r = 4 + i * 8;
    subs.push({ platform: cmap.readUInt16BE(r), encoding: cmap.readUInt16BE(r + 2), offset: cmap.readUInt32BE(r + 4) });
  }
  const pick = subs.find((s) => s.platform === 3 && s.encoding === 10) ?? subs.find((s) => s.platform === 0 && cmap.readUInt16BE(s.offset) === 12)
    ?? subs.find((s) => s.platform === 3 && s.encoding === 1) ?? subs.find((s) => s.platform === 0);
  const t = cmap.subarray(pick.offset);
  const format = t.readUInt16BE(0);
  if (format === 12) {
    const groups = t.readUInt32BE(12);
    for (let g = 0; g < groups; g++) {
      const s = t.readUInt32BE(16 + g * 12), e = t.readUInt32BE(20 + g * 12);
      for (let c = s; c <= e; c++) points.add(c);
    }
  } else if (format === 4) {
    const segs = t.readUInt16BE(6) / 2;
    for (let i = 0; i < segs; i++) {
      const end = t.readUInt16BE(14 + i * 2), start = t.readUInt16BE(16 + segs * 2 + i * 2);
      for (let c = start; c <= end && c !== 0xffff; c++) points.add(c);
    }
  } else throw new Error('cmap format ' + format);
  return points;
}

const CJK = /[　-〿぀-ヿㇰ-ㇿ㐀-䶿一-鿿豈-﫿＀-￯]/gu;
const KANA = /[぀-ヿㇰ-ㇿ]/u;

/** Characters the app shows that need a Japanese font (its Japanese text,
 *  and kana anywhere) and a Chinese one (its Chinese text, and Han
 *  elsewhere: on signs, in Korean hanja). */
export function appCharacters() {
  const ja = new Set(), zh = new Set(), any = new Set();
  const add = (set, text) => { for (const m of String(text).matchAll(CJK)) set.add(m[0].codePointAt(0)); };
  // The ja and zh columns of the UI strings: [ja, zh-Hans, vi, ko].
  const strings = readFileSync(join(root, 'lib', 'l10n', 'strings.dart'), 'utf8');
  for (const m of strings.matchAll(/\[\s*'((?:[^'\\]|\\.)*)',\s*'((?:[^'\\]|\\.)*)',/g)) {
    add(ja, m[1]);
    add(zh, m[2]);
  }
  // The "ja" and "zh" values of the content.
  const walkJson = (o) => {
    if (Array.isArray(o)) return o.forEach(walkJson);
    if (!o || typeof o !== 'object') return;
    for (const [k, v] of Object.entries(o)) {
      if (typeof v === 'string' && k === 'ja') add(ja, v);
      else if (typeof v === 'string' && k === 'zh') add(zh, v);
      else walkJson(v);
    }
  };
  // Anything else in the code and the content.
  const walk = (dir, ext) => {
    for (const f of readdirSync(dir)) {
      const p = join(dir, f);
      if (statSync(p).isDirectory()) walk(p, ext);
      else if (ext.some((e) => f.endsWith(e))) {
        const text = readFileSync(p, 'utf8');
        add(any, text);
        if (f.endsWith('.json')) walkJson(JSON.parse(text));
      }
    }
  };
  walk(join(root, 'lib'), ['.dart']);
  walk(join(root, 'assets', 'content'), ['.json']);
  for (const c of any) {
    if (!ja.has(c) && !zh.has(c)) (KANA.test(String.fromCodePoint(c)) ? ja : zh).add(c);
  }
  return { ja, zh };
}

async function pieces(family) {
  const main = readFileSync(join(root, 'build', 'web', 'main.dart.js'), 'utf8');
  const paths = [...new Set(main.match(new RegExp(String.raw`${family}/v\d+/[\w-]+\.\d+\.woff2`, 'g')))];
  const out = [];
  for (const path of paths) {
    const file = join(cache, path);
    if (!existsSync(file)) {
      const res = await fetch('https://fonts.gstatic.com/s/' + path);
      if (!res.ok) throw new Error(`${res.status} for ${path}`);
      mkdirSync(dirname(file), { recursive: true });
      writeFileSync(file, Buffer.from(await res.arrayBuffer()));
    }
    const bytes = readFileSync(file);
    out.push({ path, bytes, points: woff2CodePoints(bytes) });
  }
  return out;
}

/** The fewest pieces (greedy) covering [need]; what no piece has stays out. */
function cover(need, all) {
  const left = new Set(need), chosen = [];
  while (left.size) {
    let best = null, bestN = 0;
    for (const p of all) {
      let n = 0;
      for (const c of left) if (p.points.has(c)) n++;
      if (n > bestN) [best, bestN] = [p, n];
    }
    if (!best) break;
    chosen.push(best);
    for (const c of [...left]) if (best.points.has(c)) left.delete(c);
  }
  return { chosen, missing: left };
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  const need = appCharacters();
  console.log(`characters: ${need.ja.size} for Japanese, ${need.zh.size} for Chinese and other Han`);
  const outDir = join(root, 'assets', 'fonts', 'cjk');
  rmSync(outDir, { recursive: true, force: true });
  mkdirSync(outDir, { recursive: true });
  const families = {};
  let missingAll = 0;
  for (const [name, family, set] of [['jp', 'notosansjp', need.ja], ['sc', 'notosanssc', need.zh]]) {
    const { chosen, missing } = cover(set, await pieces(family));
    // One file per font: its pieces one after another; the app slices them.
    // Named .woff2 so every host serves it (the Claude artifact serves only
    // known types); the app reads it as bytes and cuts it into its pieces.
    const asset = `assets/fonts/cjk/${name}-pieces.woff2`;
    writeFileSync(join(root, asset), Buffer.concat(chosen.map((p) => p.bytes)));
    families[name] = { asset, sizes: chosen.map((p) => p.bytes.length) };
    const kb = Math.round(chosen.reduce((s, p) => s + p.bytes.length, 0) / 1024);
    console.log(`${family}: ${chosen.length} pieces, ${kb} KB; not in it: ${[...missing].map((c) => String.fromCodePoint(c)).join(' ') || 'none'}`);
    missingAll += missing.size;
  }
  writeFileSync(join(root, 'lib', 'ui', 'cjk_fonts.g.dart'), `// Generated by tool/cjk_font_pieces.mjs: do not edit.

/// Pieces of Noto Sans JP and SC holding every Japanese and Chinese
/// character the app's own text uses, bundled for the web build: each
/// asset is its pieces (WOFF2 fonts) one after another, of these sizes.
const cjkFontPieces = <String, ({String asset, List<int> sizes})>{
${Object.entries(families).map(([k, v]) => `  '${k}': (asset: '${v.asset}', sizes: [${v.sizes.join(', ')}]),`).join('\n')}
};
`);
  if (missingAll) console.log('Characters above have no Noto Sans JP/SC glyph; the web engine looks for them elsewhere.');
}
