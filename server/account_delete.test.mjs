// node --test server/
// Leaving the community: only with the password; the account, its
// sign-ins, codes and email gone; its comments, likes, saves and untouched
// posts (with their photos) gone; posts others reacted to kept under a gone
// author; no one else's data touched. Test accounts and data only.
import assert from 'node:assert/strict';
import { createServer } from 'node:http';
import { existsSync, mkdtempSync, readdirSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { after, test } from 'node:test';

import { GONE_AUTHOR, createApp } from './community_server.mjs';

/** A tiny JPEG. */
const image = Buffer.concat([
  Buffer.from([0xff, 0xd8, 0xff, 0xdb, 0x00, 0x43]),
  Buffer.alloc(65, 1),
  Buffer.from([0xff, 0xda, 0x00, 0x08, 1, 1, 0, 0, 0x3f, 0, 0x12, 0x34, 0x56, 0xff, 0xd9]),
]).toString('base64');

const cleanups = [];
after(() => Promise.all(cleanups.map(c => c())));

async function serve() {
  const dir = mkdtempSync(join(tmpdir(), 'signo-leave-'));
  const sent = [];
  const logged = [];
  const mailer = { send: async (to, subject, text) => void sent.push({ to, text }) };
  const { handler, db } = createApp({ dataDir: dir, webRoot: dir, signAi: null, regionLookup: null, mailer, log: l => logged.push(l) });
  const server = createServer(handler);
  await new Promise(r => server.listen(0, r));
  cleanups.push(async () => {
    await new Promise(r => server.close(r));
    db.close();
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
  const signup = async name => (await call('POST', '/api/auth/signup', { body: { name, password: 'secret123' } })).json.token;
  const post = async (token, text) => (await call('POST', '/api/posts', { token, body: { text, meaning: text, image } })).json.post.id;
  const photos = () => readdirSync(join(dir, 'uploads')).length;
  const count = (table, where = '1 = 1', ...args) => Number(db.prepare(`SELECT COUNT(*) AS n FROM ${table} WHERE ${where}`).get(...args).n);
  return { call, signup, post, photos, count, db, sent, logged, dir };
}

/** mina's posts: one untouched, one jun commented on, one he liked, one he saved;
 *  jun's post, which mina commented on, liked and saved. */
async function scene(s) {
  const mina = await s.signup('mina'), jun = await s.signup('jun');
  const alone = await s.post(mina, '혼자');
  const commented = await s.post(mina, '댓글');
  const liked = await s.post(mina, '좋아요');
  const saved = await s.post(mina, '저장');
  const juns = await s.post(jun, '준의글');
  await s.call('POST', `/api/posts/${commented}/comments`, { token: jun, body: { body: 'jun on mina' } });
  await s.call('POST', `/api/posts/${commented}/comments`, { token: mina, body: { body: 'mina on her own' } });
  await s.call('PUT', `/api/posts/${liked}/like`, { token: jun });
  await s.call('PUT', `/api/posts/${saved}/save`, { token: jun });
  await s.call('PUT', `/api/posts/${alone}/like`, { token: mina });
  await s.call('POST', `/api/posts/${juns}/comments`, { token: mina, body: { body: 'mina on jun' } });
  await s.call('POST', `/api/posts/${juns}/comments`, { token: jun, body: { body: 'jun on his own' } });
  await s.call('PUT', `/api/posts/${juns}/like`, { token: mina });
  await s.call('PUT', `/api/posts/${juns}/save`, { token: mina });
  return { mina, jun, alone, commented, liked, saved, juns };
}

test('a wrong password, or no sign-in: nothing is deleted', async () => {
  const s = await serve();
  const { mina, alone } = await scene(s);
  const before = ['users', 'posts', 'comments', 'likes', 'saves', 'sessions'].map(t => s.count(t));
  assert.equal((await s.call('POST', '/api/account/delete', { token: mina, body: { password: 'wrong' } })).json.error, 'bad_password');
  assert.equal((await s.call('POST', '/api/account/delete', { token: mina, body: {} })).status, 401);
  assert.equal((await s.call('POST', '/api/account/delete', { body: { password: 'secret123' } })).json.error, 'login_required');
  assert.deepEqual(['users', 'posts', 'comments', 'likes', 'saves', 'sessions'].map(t => s.count(t)), before);
  assert.equal((await s.call('GET', '/api/me', { token: mina })).status, 200);
  assert.equal((await s.call('GET', `/api/posts/${alone}`)).status, 200);
  assert.equal((await s.call('POST', '/api/auth/login', { body: { name: 'mina', password: 'secret123' } })).status, 200);
});

test('wrong passwords are limited: five per quarter hour', async () => {
  const s = await serve();
  const mina = await s.signup('mina');
  for (let i = 0; i < 5; i++) await s.call('POST', '/api/account/delete', { token: mina, body: { password: 'wrong' } });
  assert.equal((await s.call('POST', '/api/account/delete', { token: mina, body: { password: 'secret123' } })).json.error, 'too_many_tries');
  assert.equal((await s.call('GET', '/api/me', { token: mina })).status, 200, 'still there');
});

test('deleted: the account and all tied to it; posts others reacted to kept, author gone; others untouched', async () => {
  const s = await serve();
  const ids = await scene(s);
  const { mina, jun } = ids;
  // An email and a code for mina, so they must go too.
  await s.call('POST', '/api/auth/email', { token: mina, body: { email: 'mina@example.com', password: 'secret123' } });
  const minaId = Number(s.db.prepare("SELECT id FROM users WHERE name = 'mina'").get().id);
  const junBefore = {
    posts: s.count('posts', 'user_id = (SELECT id FROM users WHERE name = ?)', 'jun'),
    comments: s.count('comments', 'user_id = (SELECT id FROM users WHERE name = ?)', 'jun'),
    likes: s.count('likes', 'user_id = (SELECT id FROM users WHERE name = ?)', 'jun'),
    saves: s.count('saves', 'user_id = (SELECT id FROM users WHERE name = ?)', 'jun'),
  };
  const photosBefore = s.photos();

  const r = await s.call('POST', '/api/account/delete', { token: mina, body: { password: 'secret123' } });
  assert.deepEqual(r.json, { ok: true, postsDeleted: 1, postsKept: 3 });

  // Signed out everywhere, can't sign in, the name is free again.
  assert.equal((await s.call('GET', '/api/me', { token: mina })).status, 401);
  assert.equal((await s.call('POST', '/api/auth/login', { body: { name: 'mina', password: 'secret123' } })).status, 401);
  for (const t of ['sessions', 'email_codes', 'reset_grants', 'comments', 'likes', 'saves']) assert.equal(s.count(t, 'user_id = ?', minaId), 0, t);
  assert.equal(s.count('users', 'id = ?', minaId), 0);
  // The untouched post and its photo are gone.
  assert.equal((await s.call('GET', `/api/posts/${ids.alone}`)).status, 404);
  assert.equal(s.photos(), photosBefore - 1);
  // Posts others reacted to stay, under the gone author, theirs no more.
  for (const id of [ids.commented, ids.liked, ids.saved]) {
    const p = (await s.call('GET', `/api/posts/${id}`, { token: jun })).json.post;
    assert.equal(p.author, GONE_AUTHOR);
    assert.equal(p.mine, false);
  }
  const kept = (await s.call('GET', `/api/posts/${ids.commented}/comments`)).json.comments;
  assert.deepEqual(kept.map(c => c.body), ['jun on mina'], "jun's comment stays; hers went");
  assert.equal((await s.call('GET', `/api/posts/${ids.liked}`)).json.post.likes, 1, "jun's like stays");
  assert.equal((await s.call('GET', `/api/posts/${ids.saved}`, { token: jun })).json.post.saved, true, "jun's save stays");
  // jun's own post: her comment, like and save gone, his comment there.
  const juns = (await s.call('GET', `/api/posts/${ids.juns}`, { token: jun })).json.post;
  assert.deepEqual([juns.likes, juns.comments, juns.author], [0, 1, 'jun']);
  assert.deepEqual(
    {
      posts: s.count('posts', 'user_id = (SELECT id FROM users WHERE name = ?)', 'jun'),
      comments: s.count('comments', 'user_id = (SELECT id FROM users WHERE name = ?)', 'jun'),
      likes: s.count('likes', 'user_id = (SELECT id FROM users WHERE name = ?)', 'jun'),
      saves: s.count('saves', 'user_id = (SELECT id FROM users WHERE name = ?)', 'jun'),
    },
    junBefore,
    "none of jun's data touched",
  );
  assert.equal((await s.call('GET', '/api/me', { token: jun })).status, 200);
  // The gone author is no account anyone can take or sign in as.
  assert.equal((await s.call('POST', '/api/auth/signup', { body: { name: GONE_AUTHOR, password: 'secret123' } })).status, 400);
  assert.equal((await s.call('POST', '/api/auth/login', { body: { name: GONE_AUTHOR, password: '' } })).status, 401);
  // A new account may take the name; it sees none of the old one.
  const again = await s.signup('mina');
  assert.deepEqual((await s.call('GET', '/api/posts?mine=1', { token: again })).json.posts, []);
  // The log says it happened, and nothing more.
  assert.ok(s.logged.includes('[account] deleted'));
  assert.ok(!s.logged.join('\n').includes('mina'));
});

test('a second account leaving later shares the gone author; a member with nothing leaves cleanly', async () => {
  const s = await serve();
  const a = await s.signup('ann'), b = await s.signup('bob'), c = await s.signup('cat');
  const pa = await s.post(a, '가'), pb = await s.post(b, '나');
  await s.call('PUT', `/api/posts/${pa}/like`, { token: c });
  await s.call('PUT', `/api/posts/${pb}/like`, { token: c });
  assert.equal((await s.call('POST', '/api/account/delete', { token: a, body: { password: 'secret123' } })).status, 200);
  assert.equal((await s.call('POST', '/api/account/delete', { token: b, body: { password: 'secret123' } })).status, 200);
  assert.equal(s.count('users', 'name = ?', GONE_AUTHOR), 1);
  const nobody = await s.signup('dan');
  assert.deepEqual((await s.call('POST', '/api/account/delete', { token: nobody, body: { password: 'secret123' } })).json, { ok: true, postsDeleted: 0, postsKept: 0 });
});

test('a failure part-way changes nothing and says so', async () => {
  const s = await serve();
  const { mina, alone } = await scene(s);
  // Make the last step fail: a trigger refusing to delete users.
  s.db.exec("CREATE TRIGGER no_delete BEFORE DELETE ON users BEGIN SELECT RAISE(ABORT, 'refused'); END;");
  const before = ['users', 'posts', 'comments', 'likes', 'saves', 'sessions'].map(t => s.count(t));
  const r = await s.call('POST', '/api/account/delete', { token: mina, body: { password: 'secret123' } });
  assert.deepEqual([r.status, r.json.error], [500, 'delete_failed']);
  assert.deepEqual(['users', 'posts', 'comments', 'likes', 'saves', 'sessions'].map(t => s.count(t)), before);
  assert.equal((await s.call('GET', `/api/posts/${alone}`)).status, 200);
  assert.equal((await s.call('GET', '/api/me', { token: mina })).status, 200);
});
