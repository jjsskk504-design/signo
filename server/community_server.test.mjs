// node --test server/
import assert from 'node:assert/strict';
import { createServer } from 'node:http';
import { mkdtempSync, readdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { after, before, test } from 'node:test';

import { createApp, stripJpegMetadata } from './community_server.mjs';

/** A tiny JPEG with an EXIF segment holding a GPS position and a comment. */
function jpegWithGps() {
  const seg = (marker, payload) => {
    const b = Buffer.alloc(4);
    b[0] = 0xff;
    b[1] = marker;
    b.writeUInt16BE(payload.length + 2, 2);
    return Buffer.concat([b, payload]);
  };
  const exif = Buffer.concat([Buffer.from('Exif\0\0'), Buffer.from('GPSLatitude 37.5665 N GPSLongitude 126.9780 E')]);
  return Buffer.concat([
    Buffer.from([0xff, 0xd8]),
    seg(0xe0, Buffer.from('JFIF\0\x01\x01\0\0\x01\0\x01\0\0', 'binary')),
    seg(0xe1, exif),
    seg(0xfe, Buffer.from('home address 123')),
    seg(0xdb, Buffer.alloc(65, 1)),
    Buffer.from([0xff, 0xda, 0x00, 0x08, 1, 1, 0, 0, 0x3f, 0, 0x12, 0x34, 0x56, 0xff, 0xd9]),
  ]);
}

let dir, server, base, db;

before(async () => {
  dir = mkdtempSync(join(tmpdir(), 'signswipe-'));
  const app = createApp({ dataDir: dir, webRoot: dir });
  db = app.db;
  const { handler } = app;
  server = createServer(handler);
  await new Promise(r => server.listen(0, r));
  base = `http://localhost:${server.address().port}`;
});

after(async () => {
  await new Promise(r => server.close(r));
  db.close();
  rmSync(dir, { recursive: true, force: true });
});

async function call(method, path, { token, body } = {}) {
  const res = await fetch(base + path, {
    method,
    headers: { 'Content-Type': 'application/json', ...(token ? { Authorization: `Bearer ${token}` } : {}) },
    body: body === undefined ? undefined : JSON.stringify(body),
  });
  return { status: res.status, json: await res.json().catch(() => null) };
}

const signup = async name => (await call('POST', '/api/auth/signup', { body: { name, password: 'secret123' } })).json.token;

test('metadata stripping keeps the image and drops EXIF and comments', () => {
  const src = jpegWithGps();
  const out = stripJpegMetadata(src);
  assert.ok(src.includes('GPSLatitude'));
  assert.ok(!out.includes('GPSLatitude'));
  assert.ok(!out.includes('Exif'));
  assert.ok(!out.includes('home address'));
  assert.ok(out.includes('JFIF'));
  assert.deepEqual([...out.subarray(-2)], [0xff, 0xd9]);
  assert.throws(() => stripJpegMetadata(Buffer.from('not a jpeg')));
});

test('accounts: sign up, log in, wrong password, taken name', async () => {
  const s = await call('POST', '/api/auth/signup', { body: { name: 'mina', password: 'pass1234' } });
  assert.equal(s.status, 201);
  assert.equal(s.json.user.name, 'mina');
  assert.equal((await call('POST', '/api/auth/signup', { body: { name: 'MINA', password: 'pass1234' } })).status, 409);
  assert.equal((await call('POST', '/api/auth/login', { body: { name: 'mina', password: 'nope' } })).status, 401);
  const l = await call('POST', '/api/auth/login', { body: { name: 'mina', password: 'pass1234' } });
  assert.equal(l.status, 200);
  assert.equal((await call('GET', '/api/me', { token: l.json.token })).json.user.name, 'mina');
  await call('POST', '/api/auth/logout', { token: l.json.token });
  assert.equal((await call('GET', '/api/me', { token: l.json.token })).status, 401);
  assert.equal((await call('POST', '/api/auth/signup', { body: { name: 'x', password: 'pass1234' } })).status, 400);
  assert.equal((await call('POST', '/api/auth/signup', { body: { name: 'shortpw', password: '123' } })).status, 400);
});

test('posts: write, like, comment, save, list, delete with owner checks', async () => {
  const a = await signup('alice'), b = await signup('bob');
  const image = jpegWithGps().toString('base64');

  assert.equal((await call('POST', '/api/posts', { body: { text: '약국', meaning: 'Pharmacy', image } })).status, 401);
  assert.equal((await call('POST', '/api/posts', { token: a, body: { text: '', meaning: '', image } })).status, 400);
  assert.equal((await call('POST', '/api/posts', { token: a, body: { text: '약국', image: 'aGVsbG8=' } })).status, 400);

  const p1 = await call('POST', '/api/posts', { token: a, body: { text: '약국', meaning: 'Pharmacy', region: '서울', image } });
  assert.equal(p1.status, 201);
  const id = p1.json.post.id;
  assert.equal(p1.json.post.author, 'alice');
  assert.equal(p1.json.post.region, '서울');
  assert.equal(p1.json.post.mine, true);
  const p2 = await call('POST', '/api/posts', { token: b, body: { text: '품절', meaning: 'Sold out', region: '부산', image } });

  // The stored photo has no location data.
  const stored = readFileSync(join(dir, 'uploads', p1.json.post.image.split('/').pop()));
  assert.ok(!stored.includes('GPSLatitude'));
  assert.ok(!stored.includes('Exif'));
  const served = await fetch(base + p1.json.post.image);
  assert.equal(served.headers.get('content-type'), 'image/jpeg');
  assert.ok(!Buffer.from(await served.arrayBuffer()).includes('GPSLatitude'));

  // Likes and comments.
  assert.equal((await call('PUT', `/api/posts/${id}/like`, { token: b })).json.post.likes, 1);
  assert.equal((await call('PUT', `/api/posts/${id}/like`, { token: b })).json.post.likes, 1, 'liking twice counts once');
  const c = await call('POST', `/api/posts/${id}/comments`, { token: b, body: { body: '우리 동네에도 있어요' } });
  assert.equal(c.status, 201);
  const view = (await call('GET', `/api/posts/${id}`, { token: b })).json.post;
  assert.equal(view.likes, 1);
  assert.equal(view.comments, 1);
  assert.equal(view.liked, true);
  assert.equal(view.mine, false);
  assert.equal((await call('DELETE', `/api/comments/${c.json.comment.id}`, { token: a })).status, 403);
  assert.equal((await call('DELETE', `/api/posts/${id}/like`, { token: b })).json.post.likes, 0);

  // Popular puts the post with more activity first; region filters.
  await call('PUT', `/api/posts/${p2.json.post.id}/like`, { token: a });
  await call('PUT', `/api/posts/${p2.json.post.id}/like`, { token: b });
  const popular = (await call('GET', '/api/posts?sort=popular')).json.posts;
  assert.equal(popular[0].text, '품절');
  const latest = (await call('GET', '/api/posts')).json.posts;
  assert.equal(latest[0].text, '품절');
  assert.deepEqual((await call('GET', '/api/posts?region=서울')).json.posts.map(p => p.text), ['약국']);

  // Saved posts are per user.
  await call('PUT', `/api/posts/${id}/save`, { token: b });
  assert.deepEqual((await call('GET', '/api/posts?saved=1', { token: b })).json.posts.map(p => p.id), [id]);
  assert.deepEqual((await call('GET', '/api/posts?saved=1', { token: a })).json.posts, []);
  assert.equal((await call('GET', '/api/posts?saved=1')).status, 401);

  // Only the author can delete; the photo file goes with the post.
  assert.equal((await call('DELETE', `/api/posts/${id}`, { token: b })).status, 403);
  const files = readdirSync(join(dir, 'uploads')).length;
  assert.equal((await call('DELETE', `/api/posts/${id}`, { token: a })).status, 200);
  assert.equal(readdirSync(join(dir, 'uploads')).length, files - 1);
  assert.equal((await call('GET', `/api/posts/${id}`)).status, 404);
  assert.equal((await call('GET', `/api/posts/${id}/comments`)).status, 404);
});

test('posts: categories, their own words, views', async () => {
  const a = await signup('carol');
  const image = jpegWithGps().toString('base64');

  // A question needs no sign text, only words; nothing at all is refused.
  const q = await call('POST', '/api/posts', { token: a, body: { category: 'question', body: '이 간판 무슨 뜻인가요?', image } });
  assert.equal(q.status, 201);
  assert.equal(q.json.post.category, 'question');
  assert.equal(q.json.post.body, '이 간판 무슨 뜻인가요?');
  assert.equal(q.json.post.text, '');
  assert.equal(q.json.post.views, 0);
  assert.equal((await call('POST', '/api/posts', { token: a, body: { category: 'question', body: ' ', text: '', image } })).json.error, 'content');
  assert.equal((await call('POST', '/api/posts', { token: a, body: { category: 'gossip', body: 'hi', image } })).json.error, 'category');
  // No category: a free post.
  const free = await call('POST', '/api/posts', { token: a, body: { text: '영업중', image } });
  assert.equal(free.json.post.category, 'free');

  // Filtered by category.
  assert.deepEqual((await call('GET', '/api/posts?category=question')).json.posts.map(p => p.id), [q.json.post.id]);
  assert.equal((await call('GET', '/api/posts?category=gossip')).status, 400);

  // Each opening counts, signed in or not.
  assert.equal((await call('POST', `/api/posts/${q.json.post.id}/view`)).json.post.views, 1);
  assert.equal((await call('POST', `/api/posts/${q.json.post.id}/view`, { token: a })).json.post.views, 2);
  assert.equal((await call('GET', `/api/posts/${q.json.post.id}`)).json.post.views, 2);
  assert.equal((await call('POST', '/api/posts/999999/view')).status, 404);
});

test('forgotten password: the recovery code sets a new one, once', async () => {
  const s = await call('POST', '/api/auth/signup', { body: { name: 'forgetful', password: 'first-pass' } });
  const code = s.json.recoveryCode;
  assert.match(code, /^[A-Z2-9]{4}(-[A-Z2-9]{4}){3}$/);
  const oldToken = s.json.token;

  // Wrong code: refused; the password stays.
  const wrong = await call('POST', '/api/auth/reset', { body: { name: 'forgetful', recoveryCode: 'AAAA-AAAA-AAAA-AAAA', password: 'second-pass' } });
  assert.equal(wrong.status, 401);
  assert.equal((await call('POST', '/api/auth/login', { body: { name: 'forgetful', password: 'first-pass' } })).status, 200);

  // Right code, typed loosely: new password, old sign-ins end, a new code is given.
  const r = await call('POST', '/api/auth/reset', {
    body: { name: 'FORGETFUL', recoveryCode: code.toLowerCase().replaceAll('-', ' '), password: 'second-pass' },
  });
  assert.equal(r.status, 200);
  assert.equal(r.json.user.name, 'forgetful');
  assert.notEqual(r.json.recoveryCode, code);
  assert.equal((await call('GET', '/api/me', { token: oldToken })).status, 401);
  assert.equal((await call('GET', '/api/me', { token: r.json.token })).status, 200);
  assert.equal((await call('POST', '/api/auth/login', { body: { name: 'forgetful', password: 'first-pass' } })).status, 401);
  assert.equal((await call('POST', '/api/auth/login', { body: { name: 'forgetful', password: 'second-pass' } })).status, 200);

  // The used code doesn't work again.
  const again = await call('POST', '/api/auth/reset', { body: { name: 'forgetful', recoveryCode: code, password: 'third-pass' } });
  assert.equal(again.status, 401);

  // Signed in, a new code needs the current password.
  assert.equal((await call('POST', '/api/auth/recovery-code', { token: r.json.token, body: { password: 'nope' } })).status, 401);
  const fresh = await call('POST', '/api/auth/recovery-code', { token: r.json.token, body: { password: 'second-pass' } });
  assert.equal(fresh.status, 200);
  assert.equal((await call('POST', '/api/auth/reset', { body: { name: 'forgetful', recoveryCode: r.json.recoveryCode, password: 'x-pass-1' } })).status, 401,
    'issuing a new code retires the previous one');
  assert.equal((await call('POST', '/api/auth/reset', { body: { name: 'forgetful', recoveryCode: fresh.json.recoveryCode, password: 'x-pass-1' } })).status, 200);
});

test('recovery code guessing is limited', async () => {
  await call('POST', '/api/auth/signup', { body: { name: 'guarded', password: 'guarded-1' } });
  for (let i = 0; i < 5; i++) {
    assert.equal((await call('POST', '/api/auth/reset', { body: { name: 'guarded', recoveryCode: `WRONG${i}`, password: 'new-pass-1' } })).status, 401);
  }
  assert.equal((await call('POST', '/api/auth/reset', { body: { name: 'guarded', recoveryCode: 'WRONG9', password: 'new-pass-1' } })).status, 429);
});

test('app files go out gzipped when the browser accepts it', async () => {
  const code = 'console.log("sign");\n'.repeat(2000);
  writeFileSync(join(dir, 'app.js'), code);
  const zipped = await fetch(base + '/app.js');
  assert.equal(zipped.headers.get('content-encoding'), 'gzip');
  assert.equal(await zipped.text(), code);
  const plain = await fetch(base + '/app.js', { headers: { 'Accept-Encoding': 'identity' } });
  assert.equal(plain.headers.get('content-encoding'), null);
  assert.equal(await plain.text(), code);
  // A missing file is a 404 either way, and the server keeps running.
  assert.equal((await fetch(base + '/nope.png')).status, 404);
  assert.equal((await fetch(base + '/nope.js')).status, 404);
  assert.equal((await fetch(base + '/app.js')).status, 200);
});
