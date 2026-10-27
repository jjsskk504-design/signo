// Checks the sign analysis end to end on a running app server: that the
// server has a Gemini key, then sends a real sign photo and shows what
// Gemini answered. Exits 0 only on a live Gemini reading.
//
//   node server/community_server.mjs 8080            (in another terminal)
//   node tool/check_gemini.mjs [server] [photo.jpg]
//
// Defaults: http://localhost:8080 and the 커피숍 sign photo. The key stays on
// the server; this never sees it.
import { readFileSync } from 'node:fs';
import { dirname, join, relative } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const server = (process.argv[2] ?? 'http://localhost:8080').replace(/\/+$/, '');
const photo = process.argv[3] ?? join(root, 'assets', 'photos', 'keopi.jpg');
const url = `${server}/api/analyze-sign`;

/** Says what went wrong and stops (letting open connections close first). */
class Stop extends Error {}
function fail(message) {
  console.error(`✗ ${message}`);
  process.exitCode = 1;
  throw new Stop();
}

try {
  await check();
} catch (e) {
  if (!(e instanceof Stop)) throw e;
}

async function check() {
  let status;
  try {
    status = await (await fetch(url)).json();
  } catch (e) {
    fail(`No app server at ${server} (${e.cause?.code ?? e.message}). Start it: node server/community_server.mjs 8080`);
  }
  if (!status.configured) {
    fail('The server has no Gemini key: set GEMINI_API_KEY (see README, "사진 분석 AI") and restart it.');
  }
  console.log(`• Server ${server}: Gemini key set, model ${status.model}`);

  const jpeg = readFileSync(photo);
  console.log(`• Sending ${relative(root, photo)} (${Math.round(jpeg.length / 1024)} KB) to Gemini…`);
  const start = Date.now();
  const res = await fetch(url, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ image: jpeg.toString('base64'), lang: 'en', explainLang: 'ko' }),
  });
  const body = await res.json().catch(() => null);
  const ms = Date.now() - start;
  if (!res.ok) fail(`HTTP ${res.status} ${body?.error ?? ''}: ${body?.message ?? 'no answer'} (${ms} ms)`);
  if (body?.source !== 'gemini') fail("The answer is not marked as Gemini's (its content is not printed)");

  console.log(`✓ Live Gemini answer (model ${body.model}, ${ms} ms): status ${body.status}`);
  if (body.status === 'ok') {
    console.log(`  text: ${body.text}`);
    console.log(`  reading: ${body.reading || '(none)'}`);
    console.log(`  meaning: ${body.meaning}`);
    if (body.signType) console.log(`  kind: ${body.signType}`);
    if (body.explanation) console.log(`  note: ${body.explanation}`);
    // The shop or brand: each field only as the server checked it (empty
    // when not given); never the raw answer, the photo or the key.
    const list = Array.isArray(body.offerings) ? body.offerings.filter((o) => typeof o === 'string') : [];
    const field = (v) => (typeof v === 'string' && v ? v : '(none)');
    console.log(`  name: ${field(body.name)}`);
    console.log(`  hangul: ${field(body.hangul)}`);
    console.log(`  known place: ${body.knownPlace === true ? 'yes' : 'no'}`);
    console.log(`  place type: ${field(body.placeType)}`);
    console.log(`  offerings: ${list.length ? list.join(' · ') : '(none)'}`);
  } else {
    console.log('  (Gemini answered but gave no reading for this photo: it says why in the status.)');
  }
}
