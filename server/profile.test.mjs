// node --test server/
// Profiles: a nickname (shown instead of the account name, which still
// signs in), a bio and a photo, edited only by the signed-in member for
// their own account; public profiles show nothing private; posts and
// comments show the latest nickname and photo. Test accounts only.
import assert from 'node:assert/strict';
import { createServer } from 'node:http';
import { existsSync, mkdtempSync, readdirSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { after, test } from 'node:test';

import { cleanBio, cleanNickname, createApp } from './community_server.mjs';

/** A tiny JPEG, with an EXIF segment that must not be kept. */
function jpeg(fill = 1) {
  const exif = Buffer.concat([Buffer.from([0xff, 0xe1, 0x00, 0x12]), Buffer.from('Exif\0\0GPS 37.5N\0')]);
  return Buffer.concat([
    Buffer.from([0xff, 0xd8]),
    exif,
    Buffer.from([0xff, 0xdb, 0x00, 0x43]),
    Buffer.alloc(65, fill),
    Buffer.from([0xff, 0xda, 0x00, 0x08, 1, 1, 0, 0, 0x3f, 0, 0x12, 0x34, 0x56, 0xff, 0xd9]),
  ]);
}

const cleanups = [];
after(() => Promise.all(cleanups.map(c => c())));

async function serve(dir = mkdtempSync(join(tmpdir(), 'signo-profile-'))) {
  const { handler, db } = createApp({ dataDir: dir, webRoot: dir, signAi: null, regionLookup: null, mailer: null, log: () => {} });
  const server = createServer(handler);
  await new Promise(r => server.listen(0, r));
  const close = async () => {
    await new Promise(r => server.close(r));
    db.close();
  };
  cleanups.push(async () => {
    await close().catch(() => {});
    rmSync(dir, { recursive: true, force: true });
  });
  const base = `http://localhost:${server.address().port}`;
  async function call(method, path, { token, body } = {}) {
    const res = await fetch(base + path, {
      method,
      headers: { 'Content-Type': 'application/json', ...(token ? { Authorization: `Bearer ${token}` } : {}) },
      body: body === undefined ? undefined : JSON.stringify(body),
    });
    return { status: res.status, json: await res.json().catch(() => null) };
  }
  const signup = async name => (await call('POST', '/api/auth/signup', { body: { name, password: 'secret123' } })).json;
  const files = () => readdirSync(join(dir, 'uploads')).filter(f => f.startsWith('avatar-'));
  return { call, signup, files, dir, db, close, base };
}

test('nicknames and bios are checked', () => {
  assert.equal(cleanNickname('  Sign  Hunter '), 'Sign Hunter');
  assert.equal(cleanNickname(''), '');
  assert.equal(cleanNickname(null), '');
  assert.equal(cleanNickname('간판_러버.v2'), '간판_러버.v2');
  for (const bad of ['   ', 'a', 'x'.repeat(21), 'bad<script>', 'tab\there', 42]) assert.throws(() => cleanNickname(bad), e => e.code === 'nickname', String(bad));
  assert.equal(cleanBio('  hello\r\nthere\u0007 '), 'hello\nthere');
  assert.throws(() => cleanBio('가'.repeat(151)), e => e.code === 'bio');
});

test('a new member: no nickname, the account name shows; nothing private in any profile', async () => {
  const s = await serve();
  const mina = await s.signup('mina');
  await s.call('POST', '/api/auth/email', { token: mina.token, body: { email: 'mina@example.com', password: 'secret123' } });
  const own = (await s.call('GET', '/api/profile', { token: mina.token })).json.profile;
  assert.deepEqual(own, { id: mina.user.id, name: 'mina', nickname: null, displayName: 'mina', bio: '', avatar: null });
  const pub = await s.call('GET', `/api/users/${mina.user.id}/profile`);
  assert.equal(pub.status, 200, 'no sign-in needed');
  assert.deepEqual(Object.keys(pub.json.profile).sort(), ['avatar', 'bio', 'displayName', 'id', 'name', 'nickname']);
  for (const secret of ['salt', 'hash', 'email', 'recovery', 'token']) assert.ok(!JSON.stringify(pub.json).includes(secret), secret);
  assert.equal((await s.call('GET', '/api/users/999/profile')).status, 404);
  assert.equal((await s.call('GET', '/api/profile')).status, 401, 'one\'s own needs sign-in');
});

test('editing: nickname and bio saved; the account name and password unchanged; kept after a restart', async () => {
  const dir = mkdtempSync(join(tmpdir(), 'signo-profile-'));
  const s = await serve(dir);
  const mina = await s.signup('mina');
  const r = await s.call('PUT', '/api/profile', { token: mina.token, body: { nickname: ' 간판 사냥꾼 ', bio: '서울에서 간판을 읽어요.' } });
  assert.equal(r.status, 200);
  assert.deepEqual([r.json.profile.nickname, r.json.profile.displayName, r.json.profile.name, r.json.profile.bio], ['간판 사냥꾼', '간판 사냥꾼', 'mina', '서울에서 간판을 읽어요.']);
  // The account name still signs in, the nickname does not.
  assert.equal((await s.call('POST', '/api/auth/login', { body: { name: 'mina', password: 'secret123' } })).status, 200);
  assert.equal((await s.call('POST', '/api/auth/login', { body: { name: '간판 사냥꾼', password: 'secret123' } })).status, 401);
  // Only what is sent changes; an empty nickname goes back to the account name.
  await s.call('PUT', '/api/profile', { token: mina.token, body: { bio: '바꿈' } });
  assert.equal((await s.call('GET', '/api/profile', { token: mina.token })).json.profile.nickname, '간판 사냥꾼');
  // Kept after the server starts again.
  await s.close();
  const again = await serve(dir);
  const token = (await again.call('POST', '/api/auth/login', { body: { name: 'mina', password: 'secret123' } })).json.token;
  const kept = (await again.call('GET', '/api/profile', { token })).json.profile;
  assert.deepEqual([kept.nickname, kept.bio], ['간판 사냥꾼', '바꿈']);
  const cleared = (await again.call('PUT', '/api/profile', { token, body: { nickname: '' } })).json.profile;
  assert.deepEqual([cleared.nickname, cleared.displayName], [null, 'mina']);
});

test('wrong input and taken nicknames: refused, nothing changed', async () => {
  const s = await serve();
  const mina = await s.signup('mina'), jun = await s.signup('jun');
  await s.call('PUT', '/api/profile', { token: jun.token, body: { nickname: 'Reader' } });
  for (const [body, code] of [
    [{ nickname: '   ' }, 'nickname'],
    [{ nickname: 'x' }, 'nickname'],
    [{ nickname: 'x'.repeat(21) }, 'nickname'],
    [{ bio: '가'.repeat(151) }, 'bio'],
    [{ nickname: 'reader' }, 'nickname_taken'],
    [{ nickname: 'JUN' }, 'nickname_taken'],
    [{ nickname: 'deleted account' }, 'nickname_taken'],
  ]) {
    const r = await s.call('PUT', '/api/profile', { token: mina.token, body });
    assert.equal(r.json.error, code, JSON.stringify(body));
  }
  // One's own account name is fine as a nickname.
  assert.equal((await s.call('PUT', '/api/profile', { token: mina.token, body: { nickname: 'MINA' } })).status, 200);
  assert.equal((await s.call('GET', `/api/users/${jun.user.id}/profile`)).json.profile.nickname, 'Reader');
});

test("no one edits another's profile: not signed in, or naming another id", async () => {
  const s = await serve();
  const mina = await s.signup('mina'), jun = await s.signup('jun');
  for (const [method, path, body] of [
    ['PUT', '/api/profile', { nickname: 'Hacker' }],
    ['PUT', '/api/profile/avatar', { image: jpeg().toString('base64') }],
    ['DELETE', '/api/profile/avatar', undefined],
  ]) assert.equal((await s.call(method, path, { body })).status, 401, `${method} ${path}`);
  // Sending jun's id changes only mina's own profile.
  await s.call('PUT', '/api/profile', { token: mina.token, body: { id: jun.user.id, userId: jun.user.id, nickname: 'Mina Here' } });
  assert.equal((await s.call('GET', `/api/users/${jun.user.id}/profile`)).json.profile.nickname, null);
  assert.equal((await s.call('GET', `/api/users/${mina.user.id}/profile`)).json.profile.nickname, 'Mina Here');
  assert.equal((await s.call('PUT', `/api/users/${jun.user.id}/profile`, { token: mina.token, body: { nickname: 'X' } })).status, 404, 'no such route');
});

test('the photo: a JPEG only, size-limited, metadata removed; replaced, then back to the default', async () => {
  const s = await serve();
  const mina = await s.signup('mina');
  const put = image => s.call('PUT', '/api/profile/avatar', { token: mina.token, body: { image } });
  assert.equal((await put(Buffer.from('not a picture at all, just some text bytes here').toString('base64'))).json.error, 'image');
  assert.equal((await put(Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]).toString('base64'))).json.error, 'image', 'PNG: the app sends JPEG');
  assert.equal((await put('')).json.error, 'image');
  const big = Buffer.concat([jpeg().subarray(0, -2), Buffer.alloc(1024 * 1024 + 10, 7), Buffer.from([0xff, 0xd9])]);
  assert.equal((await put(big.toString('base64'))).status, 413);
  assert.deepEqual(s.files(), [], 'nothing kept from refused photos');

  const first = (await put(jpeg(1).toString('base64'))).json.profile.avatar;
  assert.match(first, /^\/uploads\/avatar-[0-9a-f]{24}\.jpg$/);
  const stored = await (await fetch(s.base + first)).arrayBuffer();
  assert.ok(!Buffer.from(stored).includes(Buffer.from('GPS')), 'no location data kept');
  const second = (await put(jpeg(2).toString('base64'))).json.profile.avatar;
  assert.notEqual(second, first);
  assert.deepEqual(s.files(), [second.slice('/uploads/'.length)], 'the old file goes');
  const back = (await s.call('DELETE', '/api/profile/avatar', { token: mina.token })).json.profile;
  assert.equal(back.avatar, null);
  assert.deepEqual(s.files(), []);
});

test('posts and comments show the latest nickname and photo; leaving takes the photo', async () => {
  const s = await serve();
  const mina = await s.signup('mina'), jun = await s.signup('jun');
  const image = jpeg().toString('base64');
  const post = (await s.call('POST', '/api/posts', { token: mina.token, body: { text: '약국', meaning: 'Pharmacy', image } })).json.post;
  assert.deepEqual([post.author, post.authorAvatar], ['mina', null]);
  await s.call('POST', `/api/posts/${post.id}/comments`, { token: mina.token, body: { body: 'first' } });
  await s.call('POST', `/api/posts/${post.id}/comments`, { token: jun.token, body: { body: 'hi' } });
  await s.call('PUT', '/api/profile', { token: mina.token, body: { nickname: 'Sign Hunter' } });
  const avatar = (await s.call('PUT', '/api/profile/avatar', { token: mina.token, body: { image } })).json.profile.avatar;
  const seen = (await s.call('GET', `/api/posts/${post.id}`)).json.post;
  assert.deepEqual([seen.author, seen.authorAvatar], ['Sign Hunter', avatar]);
  const list = (await s.call('GET', '/api/posts')).json.posts.find(p => p.id === post.id);
  assert.equal(list.author, 'Sign Hunter');
  const comments = (await s.call('GET', `/api/posts/${post.id}/comments`)).json.comments;
  assert.deepEqual(comments.map(c => [c.author, c.authorAvatar, c.body]), [['Sign Hunter', avatar, 'first'], ['jun', null, 'hi']]);
  const added = (await s.call('POST', `/api/posts/${post.id}/comments`, { token: mina.token, body: { body: 'again' } })).json.comment;
  assert.deepEqual([added.author, added.authorAvatar], ['Sign Hunter', avatar]);
  // Nothing of the posts or comments was lost.
  assert.equal((await s.call('GET', `/api/posts/${post.id}`)).json.post.comments, 3);
  // Leaving takes the photo file too.
  await s.call('POST', '/api/account/delete', { token: mina.token, body: { password: 'secret123' } });
  assert.deepEqual(s.files(), []);
});
