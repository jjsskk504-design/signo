// Builds assets/content/decks.json from tool/content/decks.src.mjs:
//   node tool/build_content.mjs && node tool/build_photo_content.mjs
// Romanization comes from the prototype's port of lib/domain/romanizer.dart;
// test/content_test.dart checks it again against the Dart converter.
import { readFileSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

import { decks } from './content/decks.src.mjs';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const html = readFileSync(join(root, 'docs', 'prototype.html'), 'utf8');
const start = html.indexOf('const romanize=(()=>{');
const end = html.indexOf('\n})();', start) + '\n})();'.length;
if (start < 0 || end < start) throw new Error('romanizer not found in docs/prototype.html');
const romanize = new Function(`${html.slice(start, end)}\nreturn romanize;`)();

const LANGS = ['en', 'ja', 'zh', 'vi'];
/** "en|ja|zh|vi" → { en, ja, zh, vi } (missing parts are left out). */
function langs(text, order = LANGS) {
  const parts = text.split('|');
  if (parts.length > order.length) throw new Error(`too many parts: ${text}`);
  const out = {};
  parts.forEach((p, i) => { if (p.trim()) out[order[i]] = p.trim(); });
  if (!out.en) throw new Error(`missing English: ${text}`);
  return out;
}

const problems = [];
const json = decks.map(d => ({
  id: d.id,
  title: langs(d.title, [...LANGS, 'ko']),
  category: d.id,
  level: d.level,
  icon: d.icon,
  cards: d.cards.map(c => {
    const spelled = c.parts.map(p => p[0]).join('');
    if (spelled !== c.ko.replace(/ /g, '')) problems.push(`${c.id}: parts "${spelled}" ≠ "${c.ko}"`);
    for (const l of LANGS) if (!langs(c.meaning)[l]) problems.push(`${c.id}: meaning lacks ${l}`);
    return {
      id: c.id,
      textKo: c.ko,
      romanization: romanize(c.ko),
      level: c.level,
      style: c.style,
      ...(c.color ? { color: c.color } : {}),
      meaning: langs(c.meaning),
      breakdown: c.parts.map(([ko, gloss]) => ({ ko, roman: romanize(ko), gloss: langs(gloss) })),
      ...(c.tip ? { tip: langs(c.tip) } : {}),
    };
  }),
}));
if (problems.length) throw new Error(problems.join('\n'));

// One line per card header, nested fields indented: easy to diff and review.
const lines = ['{', '  "version": 2,', '  "decks": ['];
json.forEach((d, di) => {
  lines.push('    {');
  lines.push(`      "id": ${JSON.stringify(d.id)}, "title": ${JSON.stringify(d.title)},`);
  lines.push(`      "category": ${JSON.stringify(d.category)}, "level": ${d.level}, "icon": ${JSON.stringify(d.icon)},`);
  lines.push('      "cards": [');
  d.cards.forEach((c, ci) => {
    const { meaning, breakdown, tip, ...head } = c;
    const headText = JSON.stringify(head).slice(1, -1).replace(/","/g, '", "').replace(/,"/g, ', "').replace(/":/g, '": ');
    lines.push('        {');
    lines.push(`          ${headText},`);
    lines.push(`          "meaning": ${JSON.stringify(meaning)},`);
    lines.push('          "breakdown": [');
    breakdown.forEach((m, mi) => lines.push(`            ${JSON.stringify(m)}${mi < breakdown.length - 1 ? ',' : ''}`));
    lines.push(`          ]${tip ? ',' : ''}`);
    if (tip) lines.push(`          "tip": ${JSON.stringify(tip)}`);
    lines.push(`        }${ci < d.cards.length - 1 ? ',' : ''}`);
  });
  lines.push('      ]');
  lines.push(`    }${di < json.length - 1 ? ',' : ''}`);
});
lines.push('  ]', '}', '');
writeFileSync(join(root, 'assets', 'content', 'decks.json'), lines.join('\n'));
const total = json.reduce((n, d) => n + d.cards.length, 0);
console.log(`${json.length} decks, ${total} cards`);
for (const d of json) console.log(`  ${d.id}: ${d.cards.length}`);
