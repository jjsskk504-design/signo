// Cards taken off the study list (no real photo of their own) take their
// words to the word list, so the photo analysis still knows them word by
// word (lib/domain/glossary.dart reads cards first, then words.json):
//   node tool/keep_card_words.mjs <old decks.json>
// Adds each removed card's sign and its breakdown parts (two letters or
// more) that the cards and the word list don't already have. Keeps the
// one-line-per-word layout of assets/content/words.json.
import { readFileSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const wordsPath = join(root, 'assets', 'content', 'words.json');
const old = JSON.parse(readFileSync(process.argv[2], 'utf8')).decks.flatMap((d) => d.cards);
const now = JSON.parse(readFileSync(join(root, 'assets', 'content', 'decks.json'), 'utf8')).decks.flatMap((d) => d.cards);
const words = JSON.parse(readFileSync(wordsPath, 'utf8'));

// What the cards still teach: their signs and parts.
const known = new Set(Object.keys(words.words));
for (const c of now) {
  known.add(c.textKo.replace(/\s/g, ''));
  for (const m of c.breakdown) known.add(m.ko);
}
const ids = new Set(now.map((c) => c.id));
const added = {};
for (const c of old.filter((c) => !ids.has(c.id))) {
  const sign = c.textKo.replace(/\s/g, '');
  if (!known.has(sign) && /[가-힣]/.test(sign)) {
    added[sign] = { en: c.meaning.en, ja: c.meaning.ja, zh: c.meaning.zh, vi: c.meaning.vi, ko: c.meaning.ko ?? c.textKo };
    known.add(sign);
  }
  for (const m of c.breakdown) {
    if (m.ko.length < 2 || known.has(m.ko) || !/[가-힣]/.test(m.ko)) continue;
    added[m.ko] = { en: m.gloss.en, ja: m.gloss.ja, zh: m.gloss.zh, vi: m.gloss.vi, ko: m.gloss.ko ?? m.ko };
    known.add(m.ko);
  }
}

// Append in the file's own layout.
const text = readFileSync(wordsPath, 'utf8').replace(/\r\n/g, '\n');
const end = text.lastIndexOf('\n  }\n}');
const line = ([k, v]) => `    ${JSON.stringify(k)}: {${Object.entries(v).map(([l, s]) => `${JSON.stringify(l)}: ${JSON.stringify(s)}`).join(', ')}}`;
const extra = Object.entries(added).map(line).join(',\n');
writeFileSync(wordsPath, extra ? `${text.slice(0, end)},\n${extra}${text.slice(end)}` : text);
console.log(`${Object.keys(added).length} words kept: ${Object.keys(added).join(', ')}`);
