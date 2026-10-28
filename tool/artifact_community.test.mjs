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

/** The page's community for [viewer], signed in with [token] when given, and a stand-in asset store. */
function signedPage(viewer, docs, deletable = true) {
  const db = memoryDb(docs);
  const removed = [];
  const assets = { delete: async (id) => { if (!deletable) throw new Error('not_writer'); removed.push(id); } };
  const window = { claude: { use: async (n) => (n === 'db' ? db : n === 'user' ? { id: async () => viewer } : n === 'assets' ? assets : null) } };
  const ctx = vm.createContext({ window, location: new URL('https://claude.test/'), crypto, TextEncoder, Blob, URL, URLSearchParams, console, Date, Math, JSON, structuredClone });
  vm.runInContext(source, ctx);
  const call = async (method, url, body, token) => {
    const r = await window.signoCommunity.request(method, url, token ? `Bearer ${token}` : null, body == null ? null : JSON.stringify(body));
    return { status: r.status, body: JSON.parse(r.body) };
  };
  return { call, removed };
}

/** mina (num 1) with four posts and jun (num 2)'s comment, like and save on three; jun's own post and comment. */
async function leavingScene(deletable = true) {
  const docs = new Map();
  const mina = signedPage('u_mina', docs, deletable);
  const token = (await mina.call('POST', '/api/auth/signup', { name: 'mina', password: 'secret1' })).body.token;
  const num = docs.get('members/u_mina').num;
  const jun = 2;
  const post = (id, authorNum, author) => docs.set(`posts/${id}`, { id, text: 't', meaning: 'm', image: `img${id}`, created: '2026-10-28', author, authorNum });
  post(1, num, 'mina'); post(2, num, 'mina'); post(3, num, 'mina'); post(4, num, 'mina'); post(5, jun, 'jun');
  docs.set('comments/11', { id: 11, post: 2, body: 'jun on mina', author: 'jun', authorNum: jun });
  docs.set('comments/12', { id: 12, post: 5, body: 'mina on jun', author: 'mina', authorNum: num });
  docs.set('comments/13', { id: 13, post: 5, body: 'jun on his own', author: 'jun', authorNum: jun });
  docs.set('likes/3_2', { post: 3, member: jun });
  docs.set('saves/4_2', { post: 4, member: jun });
  docs.set('likes/1_' + num, { post: 1, member: num });
  docs.set('likes/5_' + num, { post: 5, member: num });
  docs.set('saves/5_' + num, { post: 5, member: num });
  docs.set('members/u_jun', { num: jun, name: 'jun', nameKey: 'jun' });
  return { docs, mina, token, num };
}

test('leaving on a page: a wrong password deletes nothing', async () => {
  const { docs, mina, token } = await leavingScene();
  const before = JSON.stringify([...docs]);
  const r = await mina.call('POST', '/api/account/delete', { password: 'wrong' }, token);
  assert.deepEqual([r.status, r.body.error], [401, 'bad_password']);
  assert.equal((await mina.call('POST', '/api/account/delete', { password: 'secret1' })).status, 401, 'signed in only');
  assert.equal(JSON.stringify([...docs]), before);
});

test("leaving on a page: hers gone, posts others touched kept as the gone author, jun's untouched", async () => {
  const { docs, mina, token } = await leavingScene();
  const r = await mina.call('POST', '/api/account/delete', { password: 'secret1' }, token);
  assert.deepEqual(r.body, { ok: true, postsDeleted: 1, postsKept: 3, photosLeft: 0 });
  assert.deepEqual(mina.removed, ['img1'], 'the untouched post\'s photo');
  assert.ok(!docs.has('members/u_mina') && !docs.has('data/users/u_mina/secret'));
  assert.ok(!docs.has('posts/1'));
  for (const id of [2, 3, 4]) assert.deepEqual([docs.get(`posts/${id}`).author, docs.get(`posts/${id}`).authorNum], ['deleted account', 0]);
  assert.ok(!docs.has('comments/12') && !docs.has('likes/5_1') && !docs.has('saves/5_1'));
  for (const k of ['comments/11', 'comments/13', 'likes/3_2', 'saves/4_2', 'posts/5', 'members/u_jun']) assert.ok(docs.has(k), k);
  // Signed out: the token no longer works; a new account may be made.
  assert.equal((await mina.call('GET', '/api/me', null, token)).status, 401);
  assert.equal((await mina.call('POST', '/api/auth/signup', { name: 'mina2', password: 'secret1' })).status, 201);
});

test('leaving on a page where photos cannot be deleted: counted, never said to be gone', async () => {
  const { mina, token } = await leavingScene(false);
  const r = await mina.call('POST', '/api/account/delete', { password: 'secret1' }, token);
  assert.deepEqual(r.body, { ok: true, postsDeleted: 1, postsKept: 3, photosLeft: 1 });
});
