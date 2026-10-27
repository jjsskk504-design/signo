// node --test server/
// Resetting a forgotten password by email: a verified address, a one-time
// code that expires and allows few tries, a short permission to set the new
// password, every sign-in ended, and answers that never tell whether an
// address has an account. Email goes to a stand-in mailer, never out.
import assert from 'node:assert/strict';
import { createServer } from 'node:http';
import { mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { after, test } from 'node:test';

import { createApp, newEmailCode, normalizeEmail } from './community_server.mjs';
import { createMailer } from './mailer.mjs';

const cleanups = [];
after(() => Promise.all(cleanups.map(c => c())));

/** A server with a stand-in mailer (or none), its clock and log in hand. */
async function serve({ mail = true } = {}) {
  const dir = mkdtempSync(join(tmpdir(), 'signo-reset-'));
  const sent = [];
  const logged = [];
  let t = Date.parse('2026-10-28T00:00:00Z');
  const mailer = mail ? { send: async (to, subject, text) => void sent.push({ to, subject, text }) } : null;
  const { handler, db } = createApp({ dataDir: dir, webRoot: dir, signAi: null, regionLookup: null, mailer, log: l => logged.push(l), clock: () => t });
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
  const codeIn = m => /코드: ([A-Z0-9]{4}-[A-Z0-9]{4})/.exec(m.text)[1];
  const minutes = n => { t += n * 60 * 1000; };
  /** An account with a verified [email]; its token. */
  async function member(name, email) {
    const token = (await call('POST', '/api/auth/signup', { body: { name, password: 'secret123' } })).json.token;
    if (email) {
      assert.equal((await call('POST', '/api/auth/email', { token, body: { email, password: 'secret123' } })).status, 200);
      assert.equal((await call('POST', '/api/auth/email/verify', { token, body: { code: codeIn(sent.at(-1)) } })).status, 200);
      minutes(2);
    }
    return token;
  }
  return { call, sent, logged, codeIn, minutes, member };
}

test('codes and addresses', () => {
  assert.match(newEmailCode(), /^[A-HJ-NP-Z2-9]{4}-[A-HJ-NP-Z2-9]{4}$/);
  assert.notEqual(newEmailCode(), newEmailCode());
  assert.equal(normalizeEmail('  Mina@Example.COM '), 'mina@example.com');
  for (const bad of ['', 'mina', 'mina@', '@example.com', 'a b@example.com', 42]) assert.equal(normalizeEmail(bad), '');
  assert.equal(createMailer({ apiKey: '', from: 'x@example.com' }), null, 'no key, no email');
  assert.equal(createMailer({ apiKey: 'k', from: '' }), null, 'no sender, no email');
});

test('without email set up, it says so and pretends nothing', async () => {
  const s = await serve({ mail: false });
  const token = await s.member('nomail');
  assert.deepEqual((await s.call('GET', '/api/auth/email', { token })).json, { email: null, emailAvailable: false });
  const forgot = await s.call('POST', '/api/auth/forgot', { body: { email: 'mina@example.com' } });
  assert.deepEqual([forgot.status, forgot.json.error], [503, 'email_not_configured']);
  const add = await s.call('POST', '/api/auth/email', { token, body: { email: 'mina@example.com', password: 'secret123' } });
  assert.deepEqual([add.status, add.json.error], [503, 'email_not_configured']);
});

test('an email is added only with the password and the code sent to it', async () => {
  const s = await serve();
  const token = await s.member('mina');
  assert.equal((await s.call('POST', '/api/auth/email', { token, body: { email: 'mina@example.com', password: 'wrong' } })).status, 401);
  assert.equal((await s.call('POST', '/api/auth/email', { token, body: { email: 'not an email', password: 'secret123' } })).json.error, 'email');
  assert.equal((await s.call('POST', '/api/auth/email', { body: { email: 'mina@example.com', password: 'secret123' } })).status, 401, 'signed in only');
  const r = await s.call('POST', '/api/auth/email', { token, body: { email: ' Mina@Example.com ', password: 'secret123' } });
  assert.deepEqual(r.json, { sent: true, minutes: 15 });
  assert.equal(s.sent.length, 1);
  assert.equal(s.sent[0].to, 'mina@example.com');
  assert.match(s.sent[0].text, /15분 동안 한 번만/);
  // Not until confirmed.
  assert.equal((await s.call('GET', '/api/auth/email', { token })).json.email, null);
  assert.equal((await s.call('POST', '/api/auth/email/verify', { token, body: { code: 'AAAA-AAAA' } })).json.error, 'bad_code');
  assert.equal((await s.call('POST', '/api/auth/email/verify', { token, body: { code: s.codeIn(s.sent[0]).toLowerCase().replace('-', ' ') } })).status, 200, 'typing style does not matter');
  assert.deepEqual((await s.call('GET', '/api/auth/email', { token })).json, { email: 'mina@example.com', emailAvailable: true });
});

test("another account's address: the same answer, and no code goes to it", async () => {
  const s = await serve();
  await s.member('owner', 'shared@example.com');
  const before = s.sent.length;
  const token = await s.member('other');
  const r = await s.call('POST', '/api/auth/email', { token, body: { email: 'shared@example.com', password: 'secret123' } });
  assert.deepEqual([r.status, r.json], [200, { sent: true, minutes: 15 }]);
  assert.equal(s.sent.length, before, 'nothing sent');
  assert.equal((await s.call('GET', '/api/auth/email', { token })).json.email, null);
});

test('forgot: the same answer for any address; a code only to a verified one', async () => {
  const s = await serve();
  await s.member('mina', 'mina@example.com');
  const before = s.sent.length;
  const known = await s.call('POST', '/api/auth/forgot', { body: { email: 'MINA@example.com' } });
  const unknown = await s.call('POST', '/api/auth/forgot', { body: { email: 'nobody@example.com' } });
  assert.deepEqual([known.status, known.json], [unknown.status, unknown.json]);
  assert.deepEqual(known.json, { sent: true, minutes: 15 });
  assert.equal(s.sent.length, before + 1);
  assert.equal(s.sent.at(-1).to, 'mina@example.com');
  assert.match(s.sent.at(-1).subject, /비밀번호 재설정/);
  // Wrong code, or an address with no account: the same.
  const wrong = await s.call('POST', '/api/auth/forgot/verify', { body: { email: 'mina@example.com', code: 'AAAA-AAAA' } });
  const none = await s.call('POST', '/api/auth/forgot/verify', { body: { email: 'nobody@example.com', code: 'AAAA-AAAA' } });
  assert.deepEqual([wrong.status, wrong.json], [none.status, none.json]);
  assert.equal(wrong.json.error, 'bad_code');
});

test('a reset: code once, then the new password once; every sign-in ends', async () => {
  const s = await serve();
  const oldToken = await s.member('mina', 'mina@example.com');
  await s.call('POST', '/api/auth/forgot', { body: { email: 'mina@example.com' } });
  const code = s.codeIn(s.sent.at(-1));
  const v = await s.call('POST', '/api/auth/forgot/verify', { body: { email: 'mina@example.com', code } });
  assert.equal(v.status, 200);
  assert.match(v.json.resetToken, /^[0-9a-f]{64}$/);
  assert.equal((await s.call('POST', '/api/auth/forgot/verify', { body: { email: 'mina@example.com', code } })).json.error, 'bad_code', 'a code works once');
  // Nothing changes without the permission, or with a made-up one.
  assert.equal((await s.call('POST', '/api/auth/forgot/reset', { body: { resetToken: 'f'.repeat(64), password: 'newpass1' } })).json.error, 'reset_expired');
  assert.equal((await s.call('POST', '/api/auth/forgot/reset', { body: { resetToken: v.json.resetToken, password: '123' } })).json.error, 'password');
  const r = await s.call('POST', '/api/auth/forgot/reset', { body: { resetToken: v.json.resetToken, password: 'newpass1' } });
  assert.deepEqual([r.status, r.json], [200, { ok: true }]);
  assert.equal((await s.call('POST', '/api/auth/forgot/reset', { body: { resetToken: v.json.resetToken, password: 'another1' } })).json.error, 'reset_expired', 'once');
  assert.equal((await s.call('GET', '/api/me', { token: oldToken })).status, 401, 'old sign-ins end');
  assert.equal((await s.call('POST', '/api/auth/login', { body: { name: 'mina', password: 'secret123' } })).status, 401);
  assert.equal((await s.call('POST', '/api/auth/login', { body: { name: 'mina', password: 'newpass1' } })).status, 200);
});

test('codes expire, die after five wrong tries, and a new one retires the old', async () => {
  const s = await serve();
  await s.member('mina', 'mina@example.com');
  const verify = code => s.call('POST', '/api/auth/forgot/verify', { body: { email: 'mina@example.com', code } });
  // Expired after 15 minutes.
  await s.call('POST', '/api/auth/forgot', { body: { email: 'mina@example.com' } });
  const late = s.codeIn(s.sent.at(-1));
  s.minutes(16);
  assert.equal((await verify(late)).json.error, 'bad_code');
  // Five wrong tries: even the right code no longer works.
  await s.call('POST', '/api/auth/forgot', { body: { email: 'mina@example.com' } });
  const tried = s.codeIn(s.sent.at(-1));
  for (let i = 0; i < 5; i++) await verify('AAAA-AAAA');
  assert.equal((await verify(tried)).json.error, 'bad_code');
  // A newer code retires the older one.
  s.minutes(2);
  await s.call('POST', '/api/auth/forgot', { body: { email: 'mina@example.com' } });
  const first = s.codeIn(s.sent.at(-1));
  s.minutes(2);
  await s.call('POST', '/api/auth/forgot', { body: { email: 'mina@example.com' } });
  const second = s.codeIn(s.sent.at(-1));
  assert.equal((await verify(first)).json.error, 'bad_code');
  const ok = await verify(second);
  assert.equal(ok.status, 200);
  // The permission lasts 10 minutes.
  s.minutes(11);
  assert.equal((await s.call('POST', '/api/auth/forgot/reset', { body: { resetToken: ok.json.resetToken, password: 'newpass1' } })).json.error, 'reset_expired');
});

test('asking again: a minute apart, three per quarter hour, for any address alike', async () => {
  const s = await serve();
  await s.member('mina', 'mina@example.com');
  for (const email of ['mina@example.com', 'nobody@example.com']) {
    assert.equal((await s.call('POST', '/api/auth/forgot', { body: { email } })).status, 200);
    assert.equal((await s.call('POST', '/api/auth/forgot', { body: { email } })).json.error, 'too_many_requests', 'a minute apart');
    s.minutes(1);
    assert.equal((await s.call('POST', '/api/auth/forgot', { body: { email } })).status, 200);
    s.minutes(1);
    assert.equal((await s.call('POST', '/api/auth/forgot', { body: { email } })).status, 200);
    s.minutes(1);
    assert.equal((await s.call('POST', '/api/auth/forgot', { body: { email } })).status, 429, 'three per quarter hour');
    s.minutes(15);
  }
});

test('a mail that could not be sent: the same answer, the code retired, the log says so without the address', async () => {
  const dir = mkdtempSync(join(tmpdir(), 'signo-reset-'));
  const logged = [];
  const mailer = { send: async () => { throw Object.assign(new Error('The email service answered 422'), { code: 'mail_failed' }); } };
  const { handler, db } = createApp({ dataDir: dir, webRoot: dir, signAi: null, regionLookup: null, mailer, log: l => logged.push(l) });
  const server = createServer(handler);
  await new Promise(r => server.listen(0, r));
  cleanups.push(async () => { await new Promise(r => server.close(r)); db.close(); rmSync(dir, { recursive: true, force: true }); });
  const base = `http://localhost:${server.address().port}`;
  const post = (path, body, token) => fetch(base + path, { method: 'POST', headers: { 'Content-Type': 'application/json', ...(token ? { Authorization: `Bearer ${token}` } : {}) }, body: JSON.stringify(body) });
  const token = (await (await post('/api/auth/signup', { name: 'mina', password: 'secret123' })).json()).token;
  const r = await post('/api/auth/email', { email: 'mina@example.com', password: 'secret123' }, token);
  assert.equal(r.status, 200);
  assert.match(logged.join('\n'), /\[mail\] verify code not sent/);
  assert.ok(!logged.join('\n').includes('mina@example.com'));
});

test('the log names no address and no code', async () => {
  const s = await serve();
  await s.member('mina', 'mina@example.com');
  await s.call('POST', '/api/auth/forgot', { body: { email: 'mina@example.com' } });
  const all = s.logged.join('\n');
  assert.match(all, /\[mail\] reset code sent/);
  assert.ok(!all.includes('mina@example.com'));
  for (const m of s.sent) assert.ok(!all.includes(s.codeIn(m)));
});

test('the mailer sends through the Resend API with the key in a header', async () => {
  const calls = [];
  const fetchImpl = async (url, init) => { calls.push({ url, init }); return new Response('{"id":"1"}', { status: 200 }); };
  const mailer = createMailer({ apiKey: 're_test_key', from: 'Signo <no-reply@example.com>', baseUrl: 'https://mail.test', fetchImpl });
  await mailer.send('mina@example.com', 'Subject', 'Body');
  assert.equal(calls[0].url, 'https://mail.test/emails');
  assert.equal(calls[0].init.headers.Authorization, 'Bearer re_test_key');
  assert.deepEqual(JSON.parse(calls[0].init.body), { from: 'Signo <no-reply@example.com>', to: ['mina@example.com'], subject: 'Subject', text: 'Body' });
  const refused = createMailer({ apiKey: 'k', from: 'x@example.com', fetchImpl: async () => new Response('{}', { status: 403 }) });
  await assert.rejects(refused.send('a@example.com', 's', 't'), (e) => e.code === 'mail_failed' && !e.message.includes('a@example.com'));
});
