// node --test tool/cjk_font_pieces.test.mjs
// The bundled Japanese and Chinese font pieces still hold every character
// the app's own text uses: new or changed text with a character outside
// them would show as a box on the web (in the Claude artifact above all).
// Fix by running: node tool/cjk_font_pieces.mjs (after flutter build web).
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { test } from 'node:test';

import { appCharacters, woff2CodePoints } from './cjk_font_pieces.mjs';

const root = new URL('../', import.meta.url);
const generated = readFileSync(new URL('lib/ui/cjk_fonts.g.dart', root), 'utf8');

/** Code points of every piece in one bundled font file. */
function covered(name) {
  const m = new RegExp(`'${name}': \\(asset: '([^']+)', sizes: \\[([\\d, ]+)\\]\\)`).exec(generated);
  assert.ok(m, `${name} is listed in lib/ui/cjk_fonts.g.dart`);
  const bin = readFileSync(new URL(m[1], root));
  const sizes = m[2].split(',').map(Number);
  assert.equal(sizes.reduce((a, b) => a + b, 0), bin.length, `${m[1]}: the listed sizes add up to the file`);
  const points = new Set();
  let offset = 0;
  for (const size of sizes) {
    for (const c of woff2CodePoints(bin.subarray(offset, offset + size))) points.add(c);
    offset += size;
  }
  return points;
}

test('every Japanese and Chinese character of the app is in the bundled fonts', () => {
  const need = appCharacters();
  const jp = covered('jp'), sc = covered('sc');
  const missing = (set, font) => [...set].filter((c) => !font.has(c)).map((c) => String.fromCodePoint(c));
  assert.deepEqual(missing(need.ja, jp), [], 'Japanese text: run node tool/cjk_font_pieces.mjs');
  assert.deepEqual(missing(need.zh, sc), [], 'Chinese text and Han: run node tool/cjk_font_pieces.mjs');
});
