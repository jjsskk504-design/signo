// Builds the app's photo content from the prototype's data, so both use the
// same Commons photos, areas and translations:
//   node tool/build_photo_content.mjs
// Reads docs/prototype.html (PHOTOS, CARD_PHOTO, PHOTO_REGIONS, EXTRA_REGIONS,
// SCENES, SIGN_TR) and tool/content/area_notes.mjs, and writes
//   assets/photos/<key>.jpg          the card photos
//   assets/content/photos.json       credits, size and readable areas per photo
//   assets/content/decks.json        each card with a photo gets "photo": <key>,
//                                    and each card with a picture in
//                                    assets/cards/<deck>/<card id>.jpg gets
//                                    "imageAsset" (shown whole instead of the
//                                    drawn signboard). Pictures with marked
//                                    text in tool/content/card_photos.mjs
//                                    become photos instead, so they can be
//                                    explored like the Commons photos.
import { copyFileSync, existsSync, mkdirSync, readFileSync, readdirSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

import { AREA_NOTES } from './content/area_notes.mjs';
import { CARD_PHOTOS, CARD_TR, cardPhotoFile } from './content/card_photos.mjs';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const html = readFileSync(join(root, 'docs', 'prototype.html'), 'utf8');

/** The object/array literal that starts at [from] (a "{" or "["). */
function literalAt(from) {
  const open = html[from], close = open === '{' ? '}' : ']';
  let depth = 0, quote = null;
  for (let i = from; i < html.length; i++) {
    const c = html[i];
    if (quote) {
      if (c === '\\') i++;
      else if (c === quote) quote = null;
      continue;
    }
    if (c === '"' || c === "'" || c === '`') quote = c;
    else if (c === open) depth++;
    else if (c === close && --depth === 0) return html.slice(from, i + 1);
  }
  throw new Error('unterminated literal');
}
const evalLiteral = src => new Function(`return (${src});`)();
function constant(name) {
  const at = html.indexOf(`const ${name}=`);
  if (at < 0) throw new Error(`missing ${name}`);
  return evalLiteral(literalAt(html.indexOf('=', at) + 1));
}
function assigned(name) {
  const at = html.indexOf(`Object.assign(${name},`);
  return at < 0 ? {} : evalLiteral(literalAt(html.indexOf(',', at) + 1));
}

const PHOTOS = { ...constant('PHOTOS'), ...assigned('PHOTOS') };
const CARD_PHOTO = constant('CARD_PHOTO');
const PHOTO_REGIONS = constant('PHOTO_REGIONS');
const EXTRA_REGIONS = constant('EXTRA_REGIONS');
const SCENES = constant('SCENES');
const SIGN_TR = { ...constant('SIGN_TR'), ...assigned('SIGN_TR') };

/** Width and height of a JPEG (SOF marker) or PNG (IHDR); some Commons
 *  files keep a .jpg name but are PNG. */
function imageSize(file) {
  const b = readFileSync(file);
  if (b.readUInt32BE(0) === 0x89504e47) return [b.readUInt32BE(16), b.readUInt32BE(20)];
  let i = 2;
  while (i < b.length) {
    if (b[i] !== 0xff) { i++; continue; }
    const m = b[i + 1];
    if (m >= 0xc0 && m <= 0xcf && m !== 0xc4 && m !== 0xc8 && m !== 0xcc) return [b.readUInt16BE(i + 7), b.readUInt16BE(i + 5)];
    i += 2 + b.readUInt16BE(i + 2);
  }
  throw new Error('no size: ' + file);
}

/** Same rule as the prototype's signLang and the app's languageFromScript. */
function langOf(t, kana) {
  if (/[가-힣]/.test(t)) return 'ko';
  if (/[぀-ヿ]/.test(t)) return 'ja';
  if (/[一-鿿]/.test(t)) return kana ? 'ja' : 'zh';
  if (SIGN_TR[t]) return SIGN_TR[t][0];
  return /\p{L}/u.test(t) ? 'en' : null;
}

const keys = [...new Set(Object.values(CARD_PHOTO).map(c => c.p))];
mkdirSync(join(root, 'assets', 'photos'), { recursive: true });
const photos = {};
for (const key of keys) {
  const src = join(root, 'docs', 'photos', PHOTOS[key].file);
  copyFileSync(src, join(root, 'assets', 'photos', PHOTOS[key].file));
  const [w, h] = imageSize(src);
  const scene = SCENES.find(s => s.p === key && !s.blur);
  const raw = [...(PHOTO_REGIONS[key] || scene?.boxes || []), ...(EXTRA_REGIONS[key] || [])];
  const kana = raw.some(r => r.t && /[぀-ヿ]/.test(r.t));
  const r4 = v => Math.round(v * 1e4) / 1e4;
  const areas = raw
    .map(r => {
      const box = [r4(r.b[0] / w), r4(r.b[1] / h), r4(r.b[2] / w), r4(r.b[3] / h)];
      if (r.sym) return { symbol: r.sym, box };
      const lang = langOf(r.t, kana);
      const tr = SIGN_TR[r.t]?.[1];
      const note = AREA_NOTES[r.t];
      return { text: r.t, ...(lang ? { lang } : {}), ...(tr ? { tr } : {}), ...(note ? { note } : {}), box };
    })
    .sort((a, b) => a.box[1] - b.box[1] || a.box[0] - b.box[0]);
  const p = PHOTOS[key];
  photos[key] = {
    asset: `assets/photos/${p.file}`,
    width: w,
    height: h,
    credit: { title: p.title, artist: p.artist, license: p.license, licenseUrl: p.licenseUrl, page: p.page },
    areas,
  };
}
// Supplied study-card pictures with their marked text (no credit: not
// from Commons, so they stay off the credits list). A line that is exactly
// a card's sign takes that card's meaning as its translation.
const cardMeaning = {};
for (const d of JSON.parse(readFileSync(join(root, 'assets', 'content', 'decks.json'), 'utf8')).decks) {
  for (const c of d.cards) cardMeaning[c.textKo.replace(/ /g, '')] = c.meaning;
}
for (const [key, raw] of Object.entries(CARD_PHOTOS)) {
  const asset = cardPhotoFile(key);
  const [w, h] = imageSize(join(root, asset));
  const kana = raw.some(r => r.t && /[぀-ヿ]/.test(r.t));
  const r4 = v => Math.round(v * 1e4) / 1e4;
  const areas = raw
    .map(r => {
      const box = [r4(r.b[0] / w), r4(r.b[1] / h), r4(r.b[2] / w), r4(r.b[3] / h)];
      if (r.sym) return { symbol: r.sym, box };
      const lang = langOf(r.t, kana);
      const tr = CARD_TR[r.t] ?? SIGN_TR[r.t]?.[1] ?? cardMeaning[r.t.replace(/ /g, '')];
      const note = AREA_NOTES[r.t];
      return { text: r.t, ...(lang ? { lang } : {}), ...(tr ? { tr } : {}), ...(note ? { note } : {}), box };
    })
    .sort((a, b) => a.box[1] - b.box[1] || a.box[0] - b.box[0]);
  photos[key] = { asset, width: w, height: h, areas };
}
writeFileSync(join(root, 'assets', 'content', 'photos.json'), JSON.stringify({ version: 1, photos }, null, 1) + '\n');

const decksPath = join(root, 'assets', 'content', 'decks.json');
// Edit the text in place so the hand-kept layout of decks.json stays as is.
const cardsDir = join(root, 'assets', 'cards');
const pictures = {};
if (existsSync(cardsDir)) {
  for (const deck of readdirSync(cardsDir)) {
    for (const file of readdirSync(join(cardsDir, deck))) {
      const m = file.match(/^(.+)\.(jpe?g|png|webp)$/i);
      if (m) pictures[m[1]] = `assets/cards/${deck}/${file}`;
    }
  }
}
let linked = 0, pictured = 0;
const text = readFileSync(decksPath, 'utf8')
  .replace(/"photo": "[^"]*", /g, '')
  .replace(/"imageAsset": "[^"]*", /g, '')
  .replace(/"id": "([^"]+)", /g, (m, id) => {
    let out = m;
    if (CARD_PHOTO[id]) {
      linked++;
      out += `"photo": "${CARD_PHOTO[id].p}", `;
    } else if (CARD_PHOTOS[id]) {
      linked++;
      out += `"photo": "${id}", `;
    } else if (pictures[id]) {
      pictured++;
      out += `"imageAsset": "${pictures[id]}", `;
    }
    return out;
  });
writeFileSync(decksPath, text);
console.log(`${keys.length} photos, ${linked} cards linked, ${pictured} card pictures`);
