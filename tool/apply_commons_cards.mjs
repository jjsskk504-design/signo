// Puts the Commons sign photos of tool/content/commons_cards.mjs on their
// study cards:
//   node tool/apply_commons_cards.mjs
// Each card keeps its photo key; assets/content/photos.json gets the new
// picture (assets/photos/commons-<card id>.jpg), its credit and its areas,
// and the generated picture it replaces in assets/cards/ is deleted when
// nothing else in the app or its tests uses it. Run it again after editing
// the areas: it only rewrites the cards listed there.
import { existsSync, readFileSync, readdirSync, statSync, unlinkSync, writeFileSync } from 'node:fs';
import { dirname, join, relative } from 'node:path';
import { fileURLToPath } from 'node:url';

import { COMMONS_CARDS } from './content/commons_cards.mjs';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const photosPath = join(root, 'assets', 'content', 'photos.json');
const photos = JSON.parse(readFileSync(photosPath, 'utf8'));
const cards = {};
for (const d of JSON.parse(readFileSync(join(root, 'assets', 'content', 'decks.json'), 'utf8')).decks) {
  for (const c of d.cards) cards[c.id] = c;
}

/** Width and height of a JPEG (SOF marker). */
function imageSize(file) {
  const b = readFileSync(file);
  let i = 2;
  while (i < b.length) {
    if (b[i] !== 0xff) { i++; continue; }
    const m = b[i + 1];
    if (m >= 0xc0 && m <= 0xcf && m !== 0xc4 && m !== 0xc8 && m !== 0xcc) return [b.readUInt16BE(i + 7), b.readUInt16BE(i + 5)];
    i += 2 + b.readUInt16BE(i + 2);
  }
  throw new Error('no size: ' + file);
}

/** Same rule as the app's languageFromScript, with Vietnamese marks. */
function langOf(t) {
  if (/[가-힣]/.test(t)) return 'ko';
  if (/[぀-ヿ]/.test(t)) return 'ja';
  if (/[一-鿿]/.test(t)) return 'zh';
  if (/[ăâđêôơưàảãạằẳẵặầẩẫậèẻẽẹềểễệìỉĩịòỏõọồổỗộờởỡợùủũụừửữựỳỷỹỵ]/i.test(t)) return 'vi';
  return /\p{L}/u.test(t) ? 'en' : null;
}

/** Source files outside assets/ that name [asset] (tests, screens). */
function usedElsewhere(asset) {
  const hits = [];
  const walk = dir => {
    for (const f of readdirSync(dir)) {
      const p = join(dir, f);
      if (statSync(p).isDirectory()) walk(p);
      else if (/\.(dart|mjs|js)$/.test(f) && readFileSync(p, 'utf8').includes(asset)) hits.push(relative(root, p));
    }
  };
  for (const d of ['lib', 'test', 'server']) if (existsSync(join(root, d))) walk(join(root, d));
  return hits;
}

const r4 = v => Math.round(v * 1e4) / 1e4;
for (const [id, { credit, areas }] of Object.entries(COMMONS_CARDS)) {
  const card = cards[id];
  if (!card) throw new Error('no card ' + id);
  const asset = `assets/photos/commons-${id}.jpg`;
  if (!existsSync(join(root, asset))) throw new Error('missing ' + asset);
  const sign = card.textKo.replace(/ /g, '');
  if (!areas.some(a => a.text?.replace(/ /g, '').includes(sign))) throw new Error(`${id}: no area shows ${card.textKo}`);
  const { ko, ...meaning } = card.meaning;
  const old = photos.photos[card.photo];
  const [width, height] = imageSize(join(root, asset));
  photos.photos[card.photo] = {
    asset,
    width,
    height,
    credit: { title: credit[0], artist: credit[1], license: credit[2], licenseUrl: credit[3], page: credit[4] },
    areas: areas
      .map(a => {
        const box = a.box.map(r4);
        if (a.symbol) return { symbol: a.symbol, box };
        const own = a.text.replace(/ /g, '').includes(sign);
        const note = own ? old?.areas.find(o => o.text?.replace(/ /g, '').includes(sign))?.note : undefined;
        const lang = langOf(a.text);
        return { text: a.text, ...(lang ? { lang } : {}), tr: a.tr ?? meaning, ...(note ? { note } : {}), box };
      })
      .sort((a, b) => a.box[1] - b.box[1] || a.box[0] - b.box[0]),
  };
  if (old && old.asset !== asset && old.asset.startsWith('assets/cards/') && existsSync(join(root, old.asset))) {
    const users = usedElsewhere(old.asset);
    if (users.length) console.log(`kept ${old.asset}: used by ${users.join(', ')}`);
    else unlinkSync(join(root, old.asset));
  }
}
writeFileSync(photosPath, JSON.stringify(photos, null, 1) + '\n');
console.log(`${Object.keys(COMMONS_CARDS).length} cards now show a Commons photo`);
