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

/** A page with an asset store that can upload (or [canUpload] false: a reader). */
function profilePage(viewer, docs, canUpload = true) {
  const db = memoryDb(docs);
  const uploaded = [], removed = [];
  const assets = canUpload ? { upload: async () => { const id = 'a' + (uploaded.length + 1); uploaded.push(id); return { id }; }, delete: async (id) => void removed.push(id) } : null;
  const window = { claude: { use: async (n) => (n === 'db' ? db : n === 'user' ? { id: async () => viewer } : n === 'assets' ? assets : null) } };
  const ctx = vm.createContext({ window, location: new URL('https://claude.test/'), crypto, TextEncoder, Blob, URL, URLSearchParams, console, Date, Math, JSON, structuredClone, atob });
  vm.runInContext(source, ctx);
  const call = async (method, url, body, token) => {
    const r = await window.signoCommunity.request(method, url, token ? `Bearer ${token}` : null, body == null ? null : JSON.stringify(body));
    return { status: r.status, body: JSON.parse(r.body) };
  };
  return { call, uploaded, removed };
}

const tinyJpeg = Buffer.from([0xff, 0xd8, 0xff, 0xdb, 0x00, 0x04, 1, 1, 0xff, 0xda, 0x00, 0x02, 0xff, 0xd9]).toString('base64');

test('profiles on a page: own edits only, latest name and photo on posts and comments, nothing private shown', async () => {
  const docs = new Map();
  const mina = profilePage('u_mina', docs);
  const jun = profilePage('u_jun', docs);
  const mt = (await mina.call('POST', '/api/auth/signup', { name: 'mina', password: 'secret1' })).body.token;
  const jt = (await jun.call('POST', '/api/auth/signup', { name: 'jun', password: 'secret1' })).body.token;
  const minaNum = docs.get('members/u_mina').num;
  assert.deepEqual((await mina.call('GET', '/api/profile', null, mt)).body.profile, { id: minaNum, name: 'mina', nickname: null, displayName: 'mina', bio: '', avatar: null });
  assert.equal((await mina.call('PUT', '/api/profile', { nickname: 'Hacker' })).status, 401, 'signed in only');
  for (const [body, code] of [[{ nickname: '   ' }, 'nickname'], [{ nickname: 'JUN' }, 'nickname_taken'], [{ bio: '가'.repeat(151) }, 'bio']]) {
    assert.equal((await mina.call('PUT', '/api/profile', body, mt)).body.error, code, JSON.stringify(body));
  }
  // An old post and comment carry the name as it was; they show the new one.
  docs.set('posts/9', { id: 9, text: 't', meaning: 'm', image: 'img9', created: '2026-10-28', author: 'mina', authorNum: minaNum });
  docs.set('comments/91', { id: 91, post: 9, body: 'hi', created: '2026-10-28', author: 'mina', authorNum: minaNum });
  const saved = (await mina.call('PUT', '/api/profile', { nickname: 'Sign Hunter', bio: '안녕', userId: 999 }, mt)).body.profile;
  assert.deepEqual([saved.nickname, saved.displayName, saved.name, saved.bio], ['Sign Hunter', 'Sign Hunter', 'mina', '안녕']);
  // A photo: only a JPEG; the old one is deleted when replaced.
  assert.equal((await mina.call('PUT', '/api/profile/avatar', { image: btoa('not a picture') }, mt)).body.error, 'image');
  const first = (await mina.call('PUT', '/api/profile/avatar', { image: tinyJpeg }, mt)).body.profile.avatar;
  const second = (await mina.call('PUT', '/api/profile/avatar', { image: tinyJpeg }, mt)).body.profile.avatar;
  assert.deepEqual([first, second, mina.removed], ['/_blob/a1', '/_blob/a2', ['a1']]);
  const post = (await jun.call('GET', '/api/posts/9', null, jt)).body.post;
  assert.deepEqual([post.author, post.authorAvatar], ['Sign Hunter', '/_blob/a2']);
  const comments = (await jun.call('GET', '/api/posts/9/comments', null, jt)).body.comments;
  assert.deepEqual([comments[0].author, comments[0].authorAvatar], ['Sign Hunter', '/_blob/a2']);
  assert.equal(docs.get('posts/9').author, 'mina', 'the stored post itself is untouched');
  // jun edits only jun: mina's doc is not his to write.
  await jun.call('PUT', '/api/profile', { nickname: 'Jun Reads', id: minaNum }, jt);
  assert.equal(docs.get('members/u_mina').nickname, 'Sign Hunter');
  // The public profile: nothing from the secret doc.
  const pub = (await jun.call('GET', `/api/users/${minaNum}/profile`)).body.profile;
  assert.deepEqual(Object.keys(pub).sort(), ['avatar', 'bio', 'displayName', 'id', 'name', 'nickname']);
  // Back to the default picture.
  assert.equal((await mina.call('DELETE', '/api/profile/avatar', null, mt)).body.profile.avatar, null);
  assert.deepEqual(mina.removed, ['a1', 'a2']);
});

test('a page viewer who may not upload: no photo, said so; nickname and bio still work', async () => {
  const docs = new Map();
  const reader = profilePage('u_reader', docs, false);
  const t = (await reader.call('POST', '/api/auth/signup', { name: 'reader', password: 'secret1' })).body.token;
  const r = await reader.call('PUT', '/api/profile/avatar', { image: tinyJpeg }, t);
  assert.deepEqual([r.status, r.body.error], [403, 'read_only']);
  assert.equal((await reader.call('PUT', '/api/profile', { nickname: 'Quiet One' }, t)).body.profile.nickname, 'Quiet One');
});
