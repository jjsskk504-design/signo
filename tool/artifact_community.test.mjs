// node --test tool/artifact_community.test.mjs
// The Artifact page's own community (tool/artifact_community.js) run against
// an in-memory store: sign-up for a new Claude account, a second sign-up from
// the same Claude account, and a name another account has.
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { test } from 'node:test';
import vm from 'node:vm';

const source = readFileSync(new URL('./artifact_community.js', import.meta.url), 'utf8');

/** A small stand-in for the `db` capability: docs by path, simple queries. */
function memoryDb(docs) {
  const snap = (path) => ({ id: path.split('/').pop(), exists: docs.has(path), data: () => structuredClone(docs.get(path)) });
  const doc = (path) => ({
    get: async () => snap(path),
    set: async (data) => void docs.set(path, structuredClone(data)),
    update: async (data) => void docs.set(path, { ...docs.get(path), ...structuredClone(data) }),
    delete: async () => void docs.delete(path),
  });
  const collection = (name, filters = [], max = Infinity) => ({
    where: (f, op, v) => collection(name, [...filters, [f, op, v]], max),
    orderBy: () => collection(name, filters, max),
    limit: (n) => collection(name, filters, n),
    get: async () => {
      const found = [...docs.keys()]
        .filter((k) => k.startsWith(name + '/') && k.split('/').length === name.split('/').length + 1)
        .filter((k) => filters.every(([f, op, v]) => (op === 'in' ? v.includes(docs.get(k)[f]) : docs.get(k)[f] === v)))
        .slice(0, max)
        .map(snap);
      return { empty: found.length === 0, docs: found };
    },
  });
  return { doc, collection };
}

/** The page's community as seen by Claude account [viewer]. */
function pageFor(viewer, docs) {
  const db = memoryDb(docs);
  const window = {
    claude: { use: async (n) => (n === 'db' ? db : n === 'user' ? { id: async () => viewer } : null) },
  };
  const ctx = vm.createContext({ window, location: new URL('https://claude.test/'), crypto, TextEncoder, Blob, URL, URLSearchParams, console, Date, Math, JSON, structuredClone });
  vm.runInContext(source, ctx);
  return async (method, url, body) => {
    const r = await window.signoCommunity.request(method, url, null, body == null ? null : JSON.stringify(body));
    return { status: r.status, body: JSON.parse(r.body) };
  };
}

test('a new Claude account signs up', async () => {
  const docs = new Map();
  const r = await pageFor('u_new', docs)('POST', '/api/auth/signup', { name: 'dhdhwh', password: 'secret1' });
  assert.equal(r.status, 201);
  assert.equal(r.body.user.name, 'dhdhwh');
  assert.ok(r.body.recoveryCode);
  assert.equal(docs.get('members/u_new').name, 'dhdhwh');
});

test('the same Claude account again: refused, naming the account it has, nothing changed', async () => {
  const docs = new Map();
  const page = pageFor('u_me', docs);
  await page('POST', '/api/auth/signup', { name: '강재석', password: 'secret1' });
  const before = structuredClone([...docs.entries()]);
  const r = await page('POST', '/api/auth/signup', { name: 'dhdhwh', password: 'secret2' });
  assert.equal(r.status, 409);
  assert.deepEqual(r.body, { error: 'one_account', name: '강재석' });
  assert.deepEqual([...docs.entries()], before, 'the existing account and its sign-ins stay as they were');
  // And signing in with that name still works.
  const login = await page('POST', '/api/auth/login', { name: '강재석', password: 'secret1' });
  assert.equal(login.status, 200);
});

test("another Claude account's name: name_taken, which tells no more", async () => {
  const docs = new Map();
  await pageFor('u_a', docs)('POST', '/api/auth/signup', { name: 'mina', password: 'secret1' });
  const r = await pageFor('u_b', docs)('POST', '/api/auth/signup', { name: 'Mina', password: 'secret1' });
  assert.equal(r.status, 409);
  assert.deepEqual(r.body, { error: 'name_taken' });
  assert.equal(docs.has('members/u_b'), false);
});

test('password reset by email: not on a page, said so, nothing changed', async () => {
  const docs = new Map();
  const page = pageFor('u_mail', docs);
  await page('POST', '/api/auth/signup', { name: 'mailless', password: 'secret1' });
  const before = JSON.stringify([...docs]);
  for (const [url, body] of [
    ['/api/auth/forgot', { email: 'a@example.com' }],
    ['/api/auth/forgot/verify', { email: 'a@example.com', code: 'AAAA-AAAA' }],
    ['/api/auth/forgot/reset', { resetToken: 'f'.repeat(64), password: 'newpass1' }],
    ['/api/auth/email', { email: 'a@example.com', password: 'secret1' }],
  ]) {
    const r = await page('POST', url, body);
    assert.deepEqual([r.status, r.body.error], [503, 'email_not_configured'], url);
  }
  assert.equal(JSON.stringify([...docs]), before);
});
