// node --test server/
import assert from 'node:assert/strict';
import { createServer } from 'node:http';
import { mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { after, test } from 'node:test';

import { createApp } from './community_server.mjs';
import { createRegionLookup } from './region_lookup.mjs';

/** A stand-in for Kakao Local: records each request and answers [reply]. */
function fakeKakao(reply) {
  const calls = [];
  const fetchImpl = async (url, init) => {
    calls.push({ url, init });
    const r = reply();
    return new Response(JSON.stringify(r.body ?? {}), { status: r.status ?? 200 });
  };
  return { calls, fetchImpl };
}

const incheon = {
  documents: [
    { region_type: 'B', region_1depth_name: '인천광역시', region_2depth_name: '미추홀구', region_3depth_name: '용현동' },
    { region_type: 'H', region_1depth_name: '인천광역시', region_2depth_name: '미추홀구', region_3depth_name: '용현1.4동' },
  ],
};

const dirs = [];
const servers = [];
async function serve(regionLookup) {
  const dir = mkdtempSync(join(tmpdir(), 'signo-region-'));
  dirs.push(dir);
  const { handler, db } = createApp({ dataDir: dir, webRoot: dir, signAi: null, regionLookup });
  const server = createServer(handler);
  await new Promise((r) => server.listen(0, r));
  servers.push({ server, db });
  const url = `http://localhost:${server.address().port}/api/region`;
  return (body) => fetch(url, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body) });
}
after(() => {
  for (const { server, db } of servers) {
    server.close();
    db.close();
  }
  for (const d of dirs) rmSync(d, { recursive: true, force: true });
});

test('without KAKAO_REST_API_KEY the lookup is off: 503 region_not_configured', async () => {
  assert.equal(createRegionLookup({ apiKey: '' }), null);
  const post = await serve(null);
  const r = await post({ lat: 37.45, lng: 126.65 });
  assert.equal(r.status, 503);
  assert.equal((await r.json()).error, 'region_not_configured');
});

test('a position in Korea: 시·도 as the app names it, and the 시·군·구', async () => {
  const k = fakeKakao(() => ({ body: incheon }));
  const post = await serve(createRegionLookup({ apiKey: 'test-key', baseUrl: 'https://kakao.test/region.json', fetchImpl: k.fetchImpl }));
  const r = await post({ lat: 37.450123456, lng: 126.656789123 });
  assert.equal(r.status, 200);
  assert.deepEqual(await r.json(), { region: '인천', sido: '인천광역시', district: '미추홀구' });
  assert.equal(k.calls[0].url, 'https://kakao.test/region.json?x=126.657&y=37.450', 'rounded to about 100 m');
  assert.equal(k.calls[0].init.headers.Authorization, 'KakaoAK test-key');
  assert.ok(!k.calls[0].url.includes('test-key'), 'the key is never in the URL');
});

test('outside Korea (or at sea): no region, not an error', async () => {
  const k = fakeKakao(() => ({ body: { documents: [] } }));
  const post = await serve(createRegionLookup({ apiKey: 'k', fetchImpl: k.fetchImpl }));
  assert.deepEqual(await (await post({ lat: 35.68, lng: 139.76 })).json(), { region: null });
});

test('Kakao failing, a refused key, a bad position', async () => {
  for (const [reply, status, code] of [
    [() => ({ status: 500 }), 502, 'region_failed'],
    [() => ({ status: 401 }), 503, 'region_not_configured'],
    [() => ({ status: 429 }), 429, 'region_rate_limited'],
  ]) {
    const post = await serve(createRegionLookup({ apiKey: 'k', fetchImpl: fakeKakao(reply).fetchImpl }));
    const r = await post({ lat: 37.5, lng: 127 });
    assert.equal(r.status, status, code);
    assert.equal((await r.json()).error, code);
  }
  const post = await serve(createRegionLookup({ apiKey: 'k', fetchImpl: fakeKakao(() => ({ body: incheon })).fetchImpl }));
  assert.equal((await post({ lat: 'here' })).status, 400);
  assert.equal((await post({ lat: 91, lng: 0 })).status, 400);
});
