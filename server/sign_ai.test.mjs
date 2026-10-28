// node --test server/
import assert from 'node:assert/strict';
import { createServer } from 'node:http';
import { mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { after, test } from 'node:test';

import { createApp } from './community_server.mjs';
import { checkReading, createSignAi, describeAnswer } from './sign_ai.mjs';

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
  assert.match(line, /^\[analyze-sign\] Gemini gemini-test answered: ok \(\d+ ms, \d+ bytes\)$/);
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

test('every field asked for on its own, in order; text only the letters read', async () => {
  const g = fakeGemini(() => said(reading));
  const post = await serve(createSignAi({ apiKey: 'k', fetchImpl: g.fetchImpl }));
  await post({ image: jpeg });
  const { body } = g.calls[0];
  const schema = body.generationConfig.responseSchema;
  const fields = ['status', 'confidence', 'text', 'reading', 'hangul', 'meaning', 'signType', 'name', 'knownPlace', 'placeType', 'offerings', 'explanation', 'distractors'];
  assert.deepEqual(schema.required, fields, 'nothing optional, nothing left out');
  assert.deepEqual(schema.propertyOrdering, fields);
  assert.deepEqual(Object.keys(schema.properties).sort(), [...fields].sort());
  const text = body.contents[0].parts[0].text;
  assert.match(text, /each in its own field. Never put one field's content into another/);
  assert.match(text, /- text: only the letters read on the sign.*at most 60 characters. No reading, meaning, explanation or other words in it./);
  assert.match(text, /- meaning: .*Always given when status is "ok"/);
});

test('a reading given wrongly is a failure, not shown and not patched up', async () => {
  const malformed = [
    // What really came back once: the text, 789 characters, and nothing else.
    { status: 'ok', confidence: 0.99, text: '커피숍 COFFEE SHOP '.repeat(45) },
    { ...reading, meaning: '' },
    { ...reading, text: '' },
    { ...reading, text: 42 },
    { ...reading, meaning: ['No smoking'] },
    { ...reading, text: '유양수산 — Yuyang Seafood: a seafood shop, 수산 means seafood and the sign is seen at markets.' },
    { ...reading, meaning: 'm'.repeat(121) },
  ];
  for (const r of malformed) assert.throws(() => checkReading(r), (e) => e.code === 'ai_malformed' && e.status === 502, JSON.stringify(r).slice(0, 60));
  const g = fakeGemini(() => said(malformed[0]));
  const post = await serve(createSignAi({ apiKey: 'k', fetchImpl: g.fetchImpl }));
  const res = await post({ image: jpeg });
  assert.equal(res.status, 502);
  assert.equal((await res.json()).error, 'ai_malformed');
  assert.match(logged.at(-1), /failed: ai_malformed: The answer left out its meaning/);
  assert.ok(!logged.at(-1).includes('커피숍'), 'the failure line names no content');
  // The longest text and meaning still taken; other fields of the wrong type are just left empty.
  const edge = checkReading({ ...reading, text: '가'.repeat(60), meaning: 'm'.repeat(120), signType: 7, offerings: [1, 'x'], knownPlace: 'yes', explanation: null });
  assert.equal(edge.text.length, 60);
  assert.equal(edge.signType, '');
  assert.equal(edge.explanation, '');
  assert.equal(edge.knownPlace, false);
  assert.deepEqual(edge.offerings, [], 'no products for a place not known');
  // A Hangul reading may have a space; Latin letters never pass as one.
  const brand = { ...reading, text: 'THE FACE SHOP', meaning: 'The Face Shop (cosmetics)' };
  assert.equal(checkReading({ ...brand, hangul: '더페이스 샵' }).hangul, '더페이스 샵');
  assert.equal(checkReading({ ...brand, hangul: 'shop' }).hangul, '');
});

test('unsure, blurry, too small, not a sign: no made-up reading', async () => {
  assert.deepEqual(checkReading({ ...reading, confidence: 0.4 }), { status: 'no_text' });
  for (const status of ['blurry', 'too_small', 'not_a_sign', 'no_text']) {
    assert.deepEqual(checkReading({ status, confidence: 0.9, text: '가짜', meaning: 'fake' }), { status });
  }
  const g = fakeGemini(() => said({ status: 'blurry', confidence: 0.2 }));
  const post = await serve(createSignAi({ apiKey: 'k', fetchImpl: g.fetchImpl }));
  const { timing, ...blurry } = await (await post({ image: jpeg })).json();
  assert.deepEqual(blurry, { status: 'blurry', source: 'gemini', model: 'gemini-3.8-flash' });
  assert.ok(timing.serverMs >= 0 && timing.geminiMs >= 0, 'how long it took, for the app to log');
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
    const post = await serve(createSignAi({ apiKey: 'k', fetchImpl: g.fetchImpl, timeoutMs: 200, fallbackModel: null }));
    const r = await post({ image: jpeg });
    assert.equal(r.status, status, code);
    assert.equal((await r.json()).error, code);
  }
});

test('an answer held back, cut off or empty is a failure, not "no text there"', async () => {
  const answer = (finishReason, text) => ({ body: { candidates: [{ finishReason, content: { parts: text == null ? [] : [{ text }] } }] } });
  const cases = [
    [() => ({ body: { promptFeedback: { blockReason: 'SAFETY' } } }), 'ai_blocked'],
    [() => answer('SAFETY'), 'ai_blocked'],
    [() => answer('IMAGE_SAFETY'), 'ai_blocked'],
    [() => answer('RECITATION', '{"status":'), 'ai_blocked'],
    // Cut off at the output cap: the half answer is not read.
    [() => answer('MAX_TOKENS', '{"status":"ok","confidence":0.9,"text":"커피숍","explanation":"' + 'a'.repeat(500)), 'ai_incomplete'],
    [() => answer('MALFORMED_RESPONSE', '{}'), 'ai_incomplete'],
    [() => answer('STOP', ''), 'ai_incomplete'],
    [() => ({ body: {} }), 'ai_incomplete'],
  ];
  for (const [reply, code] of cases) {
    const g = fakeGemini(reply);
    const post = await serve(createSignAi({ apiKey: 'k', fetchImpl: g.fetchImpl }));
    const r = await post({ image: jpeg });
    assert.equal(r.status, 502, code);
    assert.equal((await r.json()).error, code);
  }
});

test('the request caps the output and the lists; the server cuts what comes back', async () => {
  const g = fakeGemini(() => said({ ...reading, distractors: Array.from({ length: 12 }, (_, i) => `wrong ${i}`), offerings: ['a', 'b', 'c', 'd', 'e', 'f'], knownPlace: true, explanation: 'x'.repeat(5000) }));
  const post = await serve(createSignAi({ apiKey: 'k', fetchImpl: g.fetchImpl }));
  const out = await (await post({ image: jpeg })).json();
  const config = g.calls[0].body.generationConfig;
  assert.equal(config.maxOutputTokens, 2048);
  const props = config.responseSchema.properties;
  assert.deepEqual([props.distractors.maxItems, props.offerings.maxItems], [3, 4]);
  assert.deepEqual([props.confidence.minimum, props.confidence.maximum], [0, 1]);
  assert.ok(!JSON.stringify(config.responseSchema).includes('maxLength'), 'only options the API enforces');
  assert.match(g.calls[0].body.contents[0].parts[0].text, /explanation at most 200 characters/);
  assert.equal(out.quiz.choices.length, 4, 'the meaning and three wrong ones');
  assert.equal(out.offerings.length, 4);
  assert.equal(out.explanation.length, 400);
  // A JSON answer padded with whitespace still reads.
  const padded = fakeGemini(() => ({ body: { candidates: [{ finishReason: 'STOP', content: { parts: [{ text: JSON.stringify(reading) + ' \n'.repeat(3000) }] } }] } }));
  const post2 = await serve(createSignAi({ apiKey: 'k', fetchImpl: padded.fetchImpl }));
  assert.equal((await (await post2({ image: jpeg })).json()).text, '유양수산');
});

test('diagnostics, only with GEMINI_DIAGNOSTICS=1: the shape of each answer, never its words', async () => {
  const secret = { ...reading, text: '비밀간판', meaning: 'Secret Sign', explanation: '아주 긴 설명 '.repeat(50), confidence: 0.4 };
  const lines = [];
  const g = fakeGemini(() => ({ body: { candidates: [{ finishReason: 'STOP', content: { parts: [{ text: JSON.stringify(secret) }] } }] } }));
  const post = await serve(createSignAi({ apiKey: 'diag-key-123', fetchImpl: g.fetchImpl, diagnostics: true, log: (l) => lines.push(l) }));
  assert.equal((await (await post({ image: jpeg })).json()).status, 'no_text');
  assert.equal(lines.length, 1);
  const line = lines[0];
  assert.match(line, /^\[analyze-sign diag\] finish STOP, block none, candidates 1, parts 1, chars \d+, whitespace \d+%, json ok, status ok, confidence 0\.4, missing none, sizes \[.*explanation \d+.*\], unknown keys 0, verdict low_confidence$/);
  for (const word of ['비밀간판', 'Secret Sign', '아주 긴 설명', 'diag-key-123', jpeg.slice(0, 20), 'Bakery']) assert.ok(!line.includes(word), word);
  // Each reason a reading is turned down, told apart.
  const shape = (o, finishReason = 'STOP') => describeAnswer({ candidates: [{ finishReason, content: { parts: [{ text: o }] } }] }, o);
  assert.match(shape(JSON.stringify({ status: 'no_text', confidence: 0.9 })), /verdict status_no_text$/);
  assert.match(shape(JSON.stringify({ status: 'weird', confidence: 0.9 })), /status other.*verdict status_other$/);
  assert.match(shape(JSON.stringify({ status: 'ok', confidence: 0.9, text: '가' })), /missing meaning.*verdict missing_field$/);
  assert.match(shape(JSON.stringify({ status: 'ok', confidence: 0.9, text: '가'.repeat(61), meaning: 'm' })), /verdict too_long$/);
  assert.match(shape('{"status":"ok"', 'MAX_TOKENS'), /^finish MAX_TOKENS.*json error, verdict not_json$/);
  assert.match(describeAnswer({ promptFeedback: { blockReason: 'SAFETY' } }, undefined), /block SAFETY.*verdict empty$/);
  assert.match(describeAnswer({ candidates: [{ finishReason: 'free text from somewhere' }] }, ''), /^finish other/);
  // Off by default: nothing logged.
  const quiet = [];
  const post2 = await serve(createSignAi({ apiKey: 'k', fetchImpl: fakeGemini(() => said(reading)).fetchImpl, log: (l) => quiet.push(l) }));
  await post2({ image: jpeg });
  assert.deepEqual(quiet, []);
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

test('the main model slow or busy: the quick one answers, and keeps answering for a while', async () => {
  const g = fakeGemini((n) => n === 1 ? { status: 503, body: { error: { message: 'high demand' } } } : said(reading));
  const post = await serve(createSignAi({ apiKey: 'k', model: 'main-model', fallbackModel: 'quick-model', fetchImpl: g.fetchImpl, cooldownMs: 150, log: (l) => logged.push(l) }));
  const first = await (await post({ image: jpeg })).json();
  assert.equal(first.status, 'ok');
  assert.equal(first.model, 'quick-model', 'says which model read it');
  assert.deepEqual(g.calls.map((c) => c.url.match(/models\/([^:]+)/)[1]), ['main-model', 'quick-model']);
  assert.ok(logged.some((l) => /main-model ai_busy .*using quick-model/.test(l)));
  // Straight to the quick one while the main one is passed over.
  await post({ image: jpeg });
  assert.equal(g.calls.at(-1).url.match(/models\/([^:]+)/)[1], 'quick-model');
  assert.equal(g.calls.length, 3);
  // Then the main one is asked again.
  await new Promise((r) => setTimeout(r, 200));
  await post({ image: jpeg });
  assert.equal(g.calls.at(-1).url.match(/models\/([^:]+)/)[1], 'main-model');
});

test('the main model not answering in time: the quick one, within its own limit', async () => {
  const g = fakeGemini((n) => (n === 1 ? 'hang' : said(reading)));
  const post = await serve(createSignAi({ apiKey: 'k', model: 'main-model', fallbackModel: 'quick-model', fetchImpl: g.fetchImpl, timeoutMs: 100, fallbackTimeoutMs: 1000 }));
  const t = Date.now();
  const r = await (await post({ image: jpeg })).json();
  assert.equal(r.model, 'quick-model');
  assert.ok(Date.now() - t < 1000, 'not waiting out the main model');
});

test('no fallback, or the fallback failing too: the failure is told', async () => {
  const busy = () => ({ status: 503, body: {} });
  let r = await (await (await serve(createSignAi({ apiKey: 'k', fetchImpl: fakeGemini(busy).fetchImpl, fallbackModel: null })))({ image: jpeg })).json();
  assert.equal(r.error, 'ai_busy');
  const both = fakeGemini(busy);
  r = await (await (await serve(createSignAi({ apiKey: 'k', model: 'a', fallbackModel: 'b', fetchImpl: both.fetchImpl })))({ image: jpeg })).json();
  assert.equal(r.error, 'ai_busy');
  assert.equal(both.calls.length, 2, 'each model once, no endless retries');
  // A wrong answer from the main model is not passed on to another.
  const bad = fakeGemini(() => ({ status: 400, body: { error: { message: 'bad request' } } }));
  r = await (await (await serve(createSignAi({ apiKey: 'k', model: 'a', fallbackModel: 'b', fetchImpl: bad.fetchImpl })))({ image: jpeg })).json();
  assert.equal(r.error, 'ai_failed');
  assert.equal(bad.calls.length, 1);
});
