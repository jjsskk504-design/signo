// One photo per study card, and each card's difficulty from how hard its
// word is to read on that photo:
//   node tool/photo_levels.mjs
// 1. A photo used by more than one card stays with the card whose word is
//    largest on it; the other cards leave the study list (a sign is never
//    shown again under another card or level).
// 2. Every card gets a score: its word's letter size on the photo (larger
//    is easier), the other text around it and the word's length (more is
//    harder), and a soft photo (SOFT) counts as hard. The cards are ranked
//    by score and cut into thirds: easy (level 1), medium (2), hard (3).
// decks.json keeps its layout. Prints what changed.
import { readFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

import { writeDecks } from './real_photo_cards.mjs';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const decks = JSON.parse(readFileSync(join(root, 'assets', 'content', 'decks.json'), 'utf8'));
const photos = JSON.parse(readFileSync(join(root, 'assets', 'content', 'photos.json'), 'utf8')).photos;

/** Photos whose sign the photo check calls blurry (test/scan/region_test.dart). */
export const SOFT = new Set(['notice-wiheom', 'med-yakguk']);

const plain = (s) => s.replace(/\s/g, '');

/** The card's own word on its photo: the largest area showing it. */
function ownArea(card) {
  const p = photos[card.photo];
  const word = plain(card.textKo);
  const own = p.areas.filter((a) => a.text && plain(a.text).includes(word));
  return own.reduce((a, b) => (a.box[2] * a.box[3] >= b.box[2] * b.box[3] ? a : b));
}

/** How easy the word is to read: higher is easier. */
export function readability(card) {
  const p = photos[card.photo];
  const [, , w, h] = ownArea(card).box;
  // Letter size: the area's short side (a line's height, a column's
  // width), as a share of the photo's long side.
  const letters = Math.min(w * p.width, h * p.height) / Math.max(p.width, p.height);
  const others = p.areas.filter((a) => a.text).length - 1;
  const length = plain(card.textKo).length;
  return Math.log(letters) - 0.06 * others - 0.04 * length - (SOFT.has(card.id) ? 10 : 0);
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  // 1. One card per photo.
  const byPhoto = new Map();
  for (const d of decks.decks) for (const c of d.cards) (byPhoto.get(c.photo) ?? byPhoto.set(c.photo, []).get(c.photo)).push(c);
  const dropped = [];
  for (const [key, cards] of byPhoto) {
    if (cards.length < 2) continue;
    const size = (c) => { const [, , w, h] = ownArea(c).box; return w * h; };
    const keep = cards.reduce((a, b) => (size(a) >= size(b) ? a : b));
    for (const c of cards) if (c !== keep) dropped.push(`${c.id} (${c.textKo}, photo ${key} stays with ${keep.id})`);
  }
  const droppedIds = new Set(dropped.map((d) => d.split(' ')[0]));
  for (const d of decks.decks) d.cards = d.cards.filter((c) => !droppedIds.has(c.id));

  // 2. Levels by readability, in thirds.
  const all = decks.decks.flatMap((d) => d.cards);
  const ranked = [...all].sort((a, b) => readability(b) - readability(a));
  const third = ranked.length / 3;
  const moved = [];
  ranked.forEach((c, i) => {
    const level = i < third ? 1 : i < 2 * third ? 2 : 3;
    if (c.level !== level) moved.push(`${c.id} ${c.level}→${level}`);
    c.level = level;
  });
  writeDecks(decks);

  const count = [1, 2, 3].map((l) => all.filter((c) => c.level === l).length);
  console.log(`${dropped.length} cards off the list (their photo stays with another card):\n  ${dropped.join('\n  ')}`);
  console.log(`${all.length} cards, ${new Set(all.map((c) => c.photo)).size} photos; easy ${count[0]}, medium ${count[1]}, hard ${count[2]}`);
  console.log(`${moved.length} levels changed`);
  for (const l of [1, 2, 3]) console.log(`  level ${l}: ${ranked.filter((c) => c.level === l).map((c) => c.textKo).join(', ')}`);
}
