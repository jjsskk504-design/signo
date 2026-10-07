// Generates Korean pronunciation audio for the official cards with the
// Typecast API (voice "은경"), for FR-CARD-05 ("공식 카드: 녹음 파일").
//
//   1. Put your key in .env at the project root:  TYPECAST_API_KEY=...
//   2. node tool/generate_tts.mjs            (only missing files)
//      node tool/generate_tts.mjs --force    (regenerate everything)
//
// Output: assets/audio/<hash>.mp3 and assets/audio/manifest.json
// ({ text: file }). Files are named by a hash of the text, so the same word
// used by several cards (e.g. 과 in 치과/내과) is generated once.
import { createHash } from 'node:crypto';
import { existsSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const outDir = join(root, 'assets', 'audio');
const force = process.argv.includes('--force');

const API = 'https://api.typecast.ai';
const MODEL = 'ssfm-v30';
const VOICE_NAME = '은경';
// Typecast attribution (requested by the Typecast API page).
const USER_AGENT = 'typecast-direct/1 node typecast-integration/1 (source=api-page; generated_by=claude-code)';

function apiKey() {
  if (process.env.TYPECAST_API_KEY) return process.env.TYPECAST_API_KEY.trim();
  const envFile = join(root, '.env');
  if (existsSync(envFile)) {
    const m = readFileSync(envFile, 'utf8').match(/^\s*TYPECAST_API_KEY\s*=\s*"?([^"\r\n]+)"?/m);
    if (m) return m[1].trim();
  }
  console.error('Missing TYPECAST_API_KEY. Add it to .env at the project root.');
  process.exit(1);
}

/** Every Korean string the app can pronounce: card text and word parts. */
function texts() {
  const decks = JSON.parse(readFileSync(join(root, 'assets', 'content', 'decks.json'), 'utf8')).decks;
  const set = new Set();
  for (const card of decks.flatMap((d) => d.cards)) {
    set.add(card.textKo);
    for (const part of card.breakdown ?? []) set.add(part.ko);
  }
  // Words on the prototype's sample camera photos (docs/prototype.html).
  for (const t of ['김밥천국', '즉석김밥', '24시간 영업합니다', '나가는 곳', '삼성동 방면', '강남소방서', '코엑스 출구 5번',
    '코엑스·무역센터', '코엑스', '무역센터', '봉은사', '공적 마스크', '품절', '누리약국', '당기세요', '인천공항 우편취급국',
    '국내소포 사전접수', '국제우편 스마트접수', '3~15% 할인', '5% 할인', '할인', '즉석', '나가는', '곳', '삼성동', '방면', '강남',
    '소방서', '5번', '무역', '센터', '공적', '마스크', '누리', '인천공항', '우편', '취급국', '국내', '소포', '사전', '접수']) set.add(t);
  return [...set].filter((t) => /[가-힣]/.test(t));
}

const fileFor = (text) => createHash('sha1').update(text).digest('hex').slice(0, 12) + '.mp3';
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

async function call(path, init = {}, key) {
  for (let attempt = 0; ; attempt++) {
    const res = await fetch(API + path, {
      ...init,
      headers: { 'X-API-KEY': key, 'User-Agent': USER_AGENT, 'Content-Type': 'application/json', ...init.headers },
    });
    if (res.ok) return res;
    if ((res.status === 429 || res.status >= 500) && attempt < 4) {
      await sleep(1500 * 2 ** attempt);
      continue;
    }
    throw new Error(`${init.method ?? 'GET'} ${path} → ${res.status} ${await res.text()}`);
  }
}

async function findVoice(key) {
  const res = await call(`/v3/voices?model=${MODEL}`, {}, key);
  const body = await res.json();
  const voices = Array.isArray(body) ? body : body.voices ?? body.result ?? [];
  const voice = voices.find((v) => v.voice_name?.kor === VOICE_NAME || v.voice_name === VOICE_NAME || v.name === VOICE_NAME);
  if (!voice) throw new Error(`Voice "${VOICE_NAME}" not found for ${MODEL}.`);
  return voice;
}

async function main() {
  const key = apiKey();
  const voice = await findVoice(key);
  console.log(`Voice: ${voice.voice_name?.kor ?? VOICE_NAME} (${voice.voice_id})`);

  mkdirSync(outDir, { recursive: true });
  const manifestPath = join(outDir, 'manifest.json');
  const manifest = existsSync(manifestPath) ? JSON.parse(readFileSync(manifestPath, 'utf8')) : { files: {} };

  const list = texts();
  let made = 0;
  for (const [i, text] of list.entries()) {
    const file = fileFor(text);
    if (!force && manifest.files[text] === file && existsSync(join(outDir, file))) continue;
    const res = await call('/v1/text-to-speech', {
      method: 'POST',
      body: JSON.stringify({
        text,
        model: MODEL,
        voice_id: voice.voice_id,
        language: 'kor',
        prompt: { emotion_type: 'preset', emotion_preset: 'normal', emotion_intensity: 1.0 },
        output: { audio_format: 'mp3', audio_tempo: 1.0, target_lufs: -16, remove_silence_ms: 150 },
      }),
    }, key);
    writeFileSync(join(outDir, file), Buffer.from(await res.arrayBuffer()));
    manifest.files[text] = file;
    made++;
    console.log(`[${i + 1}/${list.length}] ${text} → ${file}`);
    await sleep(250);
  }

  manifest.voice = { name: VOICE_NAME, id: voice.voice_id, model: MODEL };
  manifest.attribution = { provider: 'Typecast', source: 'api-page', generated_by: 'claude-code' };
  writeFileSync(manifestPath, JSON.stringify(manifest, null, 2) + '\n');
  console.log(`Done: ${made} generated, ${list.length - made} already up to date.`);
}

main().catch((e) => {
  console.error(e.message);
  process.exit(1);
});
