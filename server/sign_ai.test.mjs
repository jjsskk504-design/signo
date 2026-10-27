// node --test server/
import assert from 'node:assert/strict';
import { createServer } from 'node:http';
import { mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { after, test } from 'node:test';

import { createApp } from './community_server.mjs';
import { checkReading, createSignAi } from './sign_ai.mjs';

/** A small JPEG-looking image (the server checks the JPEG start only). */
const jpeg = Buffer.concat([Buffer.from([0xff, 0xd8, 0xff, 0xe0]), Buffer.alloc(200, 7), Buffer.from([0xff, 0xd9])]).toString('base64');

/** A stand-in for Gemini: records each request and answers [reply]. */
function fakeGemini(reply) {
  const calls = [];
  const fetchImpl = async (url, init) => {
    calls.push({ url, init, body: JSON.parse(init.body) });
    const r = await reply(calls.length);
    if (r === 'hang') {
      return new Promise((_, reject) => init.signal.addEventListener('abort', () => reject(new Error('aborted'))));
    }
    return new Response(JSON.stringify(r.body ?? {}), { status: r.status ?? 200, headers: { 'Content-Type': 'application/json' } });
  };
  return { calls, fetchImpl };
}

const said = (o) => ({ body: { candidates: [{ content: { parts: [{ text: JSON.stringify(o) }] } }] } });

const reading = {
  status: 'ok', confidence: 0.94, text: '유양수산', reading: 'yuyangsusan', meaning: 'Yuyang Seafood',
  signType: 'shop name', explanation: '수산 means a seafood shop.', distractors: ['Bakery', 'Pharmacy', 'Yuyang Seafood'],
};

const dirs = [];
const servers = [];
/** The server's log lines, to check what they say and what they keep out. */
const logged = [];
async function serve(signAi) {
  const dir = mkdtempSync(join(tmpdir(), 'signo-ai-'));
  dirs.push(dir);
  const { handler, db } = createApp({ dataDir: dir, webRoot: dir, signAi, log: (line) => logged.push(line) });
  const server = createServer(handler);
  await new Promise((r) => server.listen(0, r));
  servers.push({ server, db });
  const url = `http://localhost:${server.address().port}/api/analyze-sign`;
  const post = (body) => fetch(url, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body) });
  post.status = async () => (await fetch(url)).json();
  return post;
}
after(() => {
  for (const { server, db } of servers) {
    server.close();
    db.close();
  }
  for (const d of dirs) rmSync(d, { recursive: true, force: true });
});

test('without GEMINI_API_KEY analysis is off: 503 ai_not_configured', async () => {
  assert.equal(createSignAi({ apiKey: '' }), null);
  const post = await serve(null);
  assert.deepEqual(await post.status(), { configured: false, model: null });
  const r = await post({ image: jpeg, lang: 'ko' });
  assert.equal(r.status, 503);
  assert.equal((await r.json()).error, 'ai_not_configured');
  assert.match(logged.at(-1), /not configured/);
});

test('a clear sign: Gemini gets the image and the prompt; the quiz answer is the meaning read', async () => {
  const g = fakeGemini(() => said(reading));
  const post = await serve(createSignAi({ apiKey: 'test-key', model: 'gemini-test', baseUrl: 'https://gemini.test/v1beta', fetchImpl: g.fetchImpl }));
  assert.deepEqual(await post.status(), { configured: true, model: 'gemini-test' });
  const r = await post({ image: jpeg, lang: 'en' });
  assert.equal(r.status, 200);
  const out = await r.json();
  assert.equal(out.status, 'ok');
  assert.equal(out.source, 'gemini', 'a live Gemini reading says so');
  assert.equal(out.model, 'gemini-test');
  assert.equal(out.text, '유양수산');
  assert.equal(out.meaning, 'Yuyang Seafood');
  assert.equal(out.quiz.answer, 'Yuyang Seafood');
  assert.deepEqual([...out.quiz.choices].sort(), ['Bakery', 'Pharmacy', 'Yuyang Seafood'], 'the answer once, no duplicates');

  const call = g.calls[0];
  assert.equal(call.url, 'https://gemini.test/v1beta/models/gemini-test:generateContent');
  assert.equal(call.init.headers['x-goog-api-key'], 'test-key');
  assert.ok(!call.url.includes('test-key'), 'the key is never in the URL');
  const parts = call.body.contents[0].parts;
  assert.equal(parts[1].inline_data.mime_type, 'image/jpeg');
  assert.equal(parts[1].inline_data.data, jpeg, 'the selection as sent');
  assert.match(parts[0].text, /Never guess/);
  assert.equal(call.body.generationConfig.responseMimeType, 'application/json');
  assert.deepEqual(call.body.generationConfig.thinkingConfig, { thinkingLevel: 'low' }, 'little thinking: one sign, quickly');
  assert.equal(call.body.generationConfig.temperature, undefined, 'Gemini 3 at its default temperature');
  // The log says what happened, never the key, the image or who asked.
  const line = logged.at(-1);
  assert.match(line, /^\[analyze-sign\] Gemini gemini-test answered: ok \(\d+ ms\)$/);
  for (const secret of ['test-key', jpeg.slice(0, 20), '127.0.0.1', '::1']) assert.ok(!logged.join('\n').includes(secret), secret);
});

test('a brand sign: name, Hangul reading, kind and products only when known for sure', async () => {
  const brand = { status: 'ok', confidence: 0.95, text: 'ILLIYOON', meaning: 'ILLIYOON (skincare brand)', name: 'ILLIYOON', hangul: '일리윤', knownPlace: true, placeType: '화장품 브랜드', offerings: ['보습 크림', '바디 로션', '보습 크림', ''] };
  const known = checkReading(brand);
  assert.equal(known.name, 'ILLIYOON');
  assert.equal(known.hangul, '일리윤');
  assert.equal(known.placeType, '화장품 브랜드');
  assert.deepEqual(known.offerings, ['보습 크림', '바디 로션'], 'no repeats, no blanks');
  // Not sure of the brand: no products made up.
  const unsure = checkReading({ ...brand, knownPlace: false });
  assert.equal(unsure.knownPlace, false);
  assert.deepEqual(unsure.offerings, []);
  // A "Hangul reading" that isn't Hangul, or for Hangul text, is dropped.
  assert.equal(checkReading({ ...brand, hangul: 'illiyoon' }).hangul, '');
  assert.equal(checkReading({ ...brand, text: '약국', hangul: '약국' }).hangul, '');
  // The prompt asks for these and says not to invent them.
  const g = fakeGemini(() => said(brand));
  const post = await serve(createSignAi({ apiKey: 'k', fetchImpl: g.fetchImpl }));
  const out = await (await post({ image: jpeg, lang: 'en', explainLang: 'ko' })).json();
  assert.equal(out.hangul, '일리윤');
  const text = g.calls[0].body.contents[0].parts[0].text;
  assert.match(text, /hangul:.*ILLIYOON → 일리윤/);
  assert.match(text, /offerings: only when knownPlace is true.*Never invent them/);
  assert.match(text, /placeType:.* in Korean/);
});

test('unsure, blurry, too small, not a sign: no made-up reading', async () => {
  assert.deepEqual(checkReading({ ...reading, confidence: 0.4 }), { status: 'no_text' });
  assert.deepEqual(checkReading({ ...reading, text: '' }), { status: 'no_text' });
  for (const status of ['blurry', 'too_small', 'not_a_sign', 'no_text']) {
    assert.deepEqual(checkReading({ status, confidence: 0.9, text: '가짜', meaning: 'fake' }), { status });
  }
  const g = fakeGemini(() => said({ status: 'blurry', confidence: 0.2 }));
  const post = await serve(createSignAi({ apiKey: 'k', fetchImpl: g.fetchImpl }));
  assert.deepEqual(await (await post({ image: jpeg })).json(), { status: 'blurry', source: 'gemini', model: 'gemini-3.8-flash' });
});

test('Gemini failing: rate limit 429, busy 503, timeout 504, error 502, a refused key 502', async () => {
  const cases = [
    [() => ({ status: 429, body: { error: { code: 429 } } }), 429, 'ai_rate_limited'],
    [() => ({ status: 503, body: { error: { message: 'This model is currently experiencing high demand.' } } }), 503, 'ai_busy'],
    [() => 'hang', 504, 'ai_timeout'],
    [() => ({ status: 500 }), 502, 'ai_failed'],
    [() => ({ status: 403 }), 502, 'ai_key_refused'],
    [() => ({ status: 401 }), 502, 'ai_key_refused'],
    [() => ({ status: 404, body: { error: { message: 'models/x is not found' } } }), 502, 'ai_failed'],
    [() => ({ body: { candidates: [{ content: { parts: [{ text: 'not json' }] } }] } }), 502, 'ai_failed'],
  ];
  for (const [reply, status, code] of cases) {
    const g = fakeGemini(reply);
    const post = await serve(createSignAi({ apiKey: 'k', fetchImpl: g.fetchImpl, timeoutMs: 200 }));
    const r = await post({ image: jpeg });
    assert.equal(r.status, status, code);
    assert.equal((await r.json()).error, code);
  }
});

test('a blocked or empty answer is no reading, not an error', async () => {
  const g = fakeGemini(() => ({ body: { promptFeedback: { blockReason: 'SAFETY' } } }));
  const post = await serve(createSignAi({ apiKey: 'k', fetchImpl: g.fetchImpl }));
  assert.deepEqual(await (await post({ image: jpeg })).json(), { status: 'no_text', source: 'gemini', model: 'gemini-3.8-flash' });
});

test('only JPEG images, and a few analyses a minute per client', async () => {
  const g = fakeGemini(() => said(reading));
  const post = await serve(createSignAi({ apiKey: 'k', fetchImpl: g.fetchImpl, perMinute: 2 }));
  assert.equal((await post({ image: Buffer.from('hello world, not an image at all, long enough to pass the size check '.repeat(3)).toString('base64') })).status, 400);
  assert.equal((await post({})).status, 400);
  assert.equal((await post({ image: jpeg })).status, 200);
  assert.equal((await post({ image: jpeg })).status, 200);
  const third = await post({ image: jpeg });
  assert.equal(third.status, 429);
  assert.equal((await third.json()).error, 'ai_rate_limited');
  assert.equal(g.calls.length, 2, 'the third never reached Gemini');
});
