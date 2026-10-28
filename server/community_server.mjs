// SignSwipe community server: accounts, sign photo posts, likes, comments
// and saved posts, stored in SQLite (node:sqlite, Node 22.5+), plus the web
// build so the app and its API share one address.
//
//   node server/community_server.mjs [port]          (default 8080)
//
// Data lives in server/data/ (community.sqlite and uploads/), outside git.
// Set SIGNSWIPE_DATA to keep it elsewhere (the tests use a temp folder).
// Keys (GEMINI_API_KEY, KAKAO_REST_API_KEY) come from the environment, or
// from a .env file in the project folder (kept out of git); never logged.
import { createHash, randomBytes, scryptSync, timingSafeEqual } from 'node:crypto';
import { createServer } from 'node:http';
import { mkdirSync } from 'node:fs';
import { readFile, stat, unlink, writeFile } from 'node:fs/promises';
import { extname, join, normalize } from 'node:path';
import { DatabaseSync } from 'node:sqlite';
import { fileURLToPath } from 'node:url';
import { gzipSync } from 'node:zlib';

import { MailError, createMailer } from './mailer.mjs';
import { RegionError, createRegionLookup } from './region_lookup.mjs';
import { AiError, createSignAi } from './sign_ai.mjs';

const project = join(fileURLToPath(new URL('.', import.meta.url)), '..');

/** Regions users pick from (Korean provinces and metropolitan cities). */
export const REGIONS = ['서울', '부산', '대구', '인천', '광주', '대전', '울산', '세종', '경기', '강원', '충북', '충남', '전북', '전남', '경북', '경남', '제주'];

/** What a post is: a question, a call for help, information, or anything. */
export const CATEGORIES = ['question', 'help', 'info', 'free'];

/**
 * The author shown on posts kept after their author left (others had
 * commented on, liked or saved them). A name no one can take (it has a
 * space) or sign in as (no password matches).
 */
export const GONE_AUTHOR = 'deleted account';

/** Profile limits: a nickname of 2–20 characters, a bio up to 150, a photo up to 1 MB (the app sends 512 px JPEGs). */
export const PROFILE_LIMITS = { nickname: [2, 20], bio: 150, avatarBytes: 1024 * 1024 };

/**
 * A nickname as kept: trimmed, inner runs of spaces made one; letters,
 * numbers, spaces and _ . - only. '' clears it (the account name shows).
 * Throws a 400 for anything else, spaces only included.
 */
export function cleanNickname(value) {
  if (value == null) return '';
  if (typeof value !== 'string') throw new HttpError(400, 'nickname', 'A nickname must be text');
  if (value.length && !value.trim()) throw new HttpError(400, 'nickname', 'A nickname cannot be only spaces');
  if (/[\u0000-\u001F\u007F]/.test(value)) throw new HttpError(400, 'nickname', 'No tabs, line breaks or control characters');
  const n = value.trim().replace(/\s+/g, ' ');
  if (!n) return '';
  const [min, max] = PROFILE_LIMITS.nickname;
  if ([...n].length < min || [...n].length > max) throw new HttpError(400, 'nickname', `nickname: ${min}–${max} characters`);
  if (!/^[\p{L}\p{N}_.\- ]+$/u.test(n)) throw new HttpError(400, 'nickname', 'Letters, numbers, spaces and _ . - only');
  return n;
}

/** A bio as kept: trimmed, no control characters but line breaks, at most 150 characters. */
export function cleanBio(value) {
  if (value == null) return '';
  if (typeof value !== 'string') throw new HttpError(400, 'bio', 'A bio must be text');
  const b = value.replace(/\r\n?/g, '\n').replace(/[\u0000-\u0009\u000B-\u001F\u007F]/g, '').trim();
  if ([...b].length > PROFILE_LIMITS.bio) throw new HttpError(400, 'bio', `bio: up to ${PROFILE_LIMITS.bio} characters`);
  return b;
}

// A post's sign text and its own words are each optional, but not both.
const LIMITS = { name: [2, 20], password: [6, 72], text: [0, 60], body: [0, 500], meaning: [0, 200], comment: [1, 500], imageBytes: 6 * 1024 * 1024 };

// ---------------------------------------------------------------------------
// Privacy: photos are stored without metadata.

/**
 * A JPEG without its metadata: drops APP1–APP15 segments (EXIF with GPS
 * position, XMP, maker notes…) and comments, keeping APP0 (JFIF) and all
 * image data. Throws when [buf] is not a JPEG.
 */
export function stripJpegMetadata(buf) {
  if (buf.length < 4 || buf[0] !== 0xff || buf[1] !== 0xd8) throw new Error('not a JPEG');
  const out = [buf.subarray(0, 2)];
  let i = 2;
  while (i + 4 <= buf.length) {
    if (buf[i] !== 0xff) throw new Error('bad JPEG marker');
    const marker = buf[i + 1];
    if (marker === 0xd9) break;
    if (marker === 0xda) {
      // Start of scan: the rest is image data.
      out.push(buf.subarray(i));
      return Buffer.concat(out);
    }
    const len = buf.readUInt16BE(i + 2);
    const end = i + 2 + len;
    if (end > buf.length) throw new Error('truncated JPEG');
    const metadata = (marker >= 0xe1 && marker <= 0xef) || marker === 0xfe;
    if (!metadata) out.push(buf.subarray(i, end));
    i = end;
  }
  throw new Error('JPEG has no image data');
}

// ---------------------------------------------------------------------------
// Storage

export function openStore(dataDir) {
  mkdirSync(join(dataDir, 'uploads'), { recursive: true });
  const db = new DatabaseSync(join(dataDir, 'community.sqlite'));
  db.exec(`
    PRAGMA foreign_keys = ON;
    PRAGMA journal_mode = WAL;
    CREATE TABLE IF NOT EXISTS users (
      id INTEGER PRIMARY KEY, name TEXT NOT NULL UNIQUE COLLATE NOCASE,
      salt TEXT NOT NULL, hash TEXT NOT NULL, created TEXT NOT NULL);
    CREATE TABLE IF NOT EXISTS sessions (
      token_hash TEXT PRIMARY KEY, user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
      created TEXT NOT NULL);
    CREATE TABLE IF NOT EXISTS posts (
      id INTEGER PRIMARY KEY, user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
      text TEXT NOT NULL, meaning TEXT NOT NULL, region TEXT, image TEXT NOT NULL, created TEXT NOT NULL);
    CREATE TABLE IF NOT EXISTS likes (
      post_id INTEGER NOT NULL REFERENCES posts(id) ON DELETE CASCADE,
      user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE, PRIMARY KEY (post_id, user_id));
    CREATE TABLE IF NOT EXISTS saves (
      post_id INTEGER NOT NULL REFERENCES posts(id) ON DELETE CASCADE,
      user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE, PRIMARY KEY (post_id, user_id));
    CREATE TABLE IF NOT EXISTS comments (
      id INTEGER PRIMARY KEY, post_id INTEGER NOT NULL REFERENCES posts(id) ON DELETE CASCADE,
      user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE, body TEXT NOT NULL, created TEXT NOT NULL);
    CREATE INDEX IF NOT EXISTS posts_created ON posts(created);
    CREATE INDEX IF NOT EXISTS comments_post ON comments(post_id);
  `);
  // Recovery codes came after the first release: add the columns to older data.
  const columns = db.prepare('PRAGMA table_info(users)').all().map(c => c.name);
  if (!columns.includes('recovery_salt')) db.exec('ALTER TABLE users ADD COLUMN recovery_salt TEXT');
  if (!columns.includes('recovery_hash')) db.exec('ALTER TABLE users ADD COLUMN recovery_hash TEXT');
  // A verified email for resetting a forgotten password came later still.
  // Codes sent by email and the short-lived permission they give to set a
  // new password are kept hashed, with their expiry and use.
  if (!columns.includes('email')) db.exec('ALTER TABLE users ADD COLUMN email TEXT');
  // The public profile came last: a nickname shown instead of the account
  // name (which still signs in), a short bio and a photo file in uploads/.
  if (!columns.includes('nickname')) db.exec('ALTER TABLE users ADD COLUMN nickname TEXT');
  if (!columns.includes('nickname_key')) db.exec('ALTER TABLE users ADD COLUMN nickname_key TEXT');
  if (!columns.includes('bio')) db.exec("ALTER TABLE users ADD COLUMN bio TEXT NOT NULL DEFAULT ''");
  if (!columns.includes('avatar')) db.exec('ALTER TABLE users ADD COLUMN avatar TEXT');
  db.exec('CREATE UNIQUE INDEX IF NOT EXISTS users_nickname ON users(nickname_key) WHERE nickname_key IS NOT NULL');
  db.exec(`
    CREATE UNIQUE INDEX IF NOT EXISTS users_email ON users(email) WHERE email IS NOT NULL;
    CREATE TABLE IF NOT EXISTS email_codes (
      id INTEGER PRIMARY KEY, user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
      purpose TEXT NOT NULL, email TEXT NOT NULL, salt TEXT NOT NULL, hash TEXT NOT NULL,
      expires INTEGER NOT NULL, used INTEGER NOT NULL DEFAULT 0, attempts INTEGER NOT NULL DEFAULT 0, created TEXT NOT NULL);
    CREATE TABLE IF NOT EXISTS reset_grants (
      token_hash TEXT PRIMARY KEY, user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
      expires INTEGER NOT NULL, used INTEGER NOT NULL DEFAULT 0);
  `);
  // Categories, the post's own words and view counts came later too; older
  // posts become "free" posts with only their sign text.
  const postColumns = db.prepare('PRAGMA table_info(posts)').all().map(c => c.name);
  if (!postColumns.includes('category')) db.exec("ALTER TABLE posts ADD COLUMN category TEXT NOT NULL DEFAULT 'free'");
  if (!postColumns.includes('body')) db.exec("ALTER TABLE posts ADD COLUMN body TEXT NOT NULL DEFAULT ''");
  if (!postColumns.includes('views')) db.exec('ALTER TABLE posts ADD COLUMN views INTEGER NOT NULL DEFAULT 0');
  return db;
}

const now = () => new Date().toISOString();
const sha256 = s => createHash('sha256').update(s).digest('hex');

function hashPassword(password, salt = randomBytes(16).toString('hex')) {
  return { salt, hash: scryptSync(password, salt, 64).toString('hex') };
}

function checkPassword(password, salt, hash) {
  const a = scryptSync(password, salt, 64), b = Buffer.from(hash, 'hex');
  return a.length === b.length && timingSafeEqual(a, b);
}

/** Letters and digits that can't be confused (no 0/O, 1/I/L). */
const CODE_ALPHABET = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';

/**
 * A recovery code like "K7QF-2M9X-HR4D-8WPA": 16 random characters (about
 * 79 bits), shown to the user once; only its hash is stored.
 */
export function newRecoveryCode() {
  const bytes = randomBytes(16);
  let code = '';
  for (let i = 0; i < 16; i++) {
    if (i && i % 4 === 0) code += '-';
    code += CODE_ALPHABET[bytes[i] % CODE_ALPHABET.length];
  }
  return code;
}

/** "k7qf 2m9x-hr4d8wpa" → "K7QF2M9XHR4D8WPA", so typing style doesn't matter. */
const normalizeCode = c => String(c ?? '').toUpperCase().replace(/[^A-Z0-9]/g, '');

/**
 * A one-time code sent by email, like "K7QF-2M9X": 8 random characters
 * (about 40 bits); only its hash is kept, and it is good for a few tries
 * within minutes.
 */
export function newEmailCode() {
  const bytes = randomBytes(8);
  let code = '';
  for (let i = 0; i < 8; i++) {
    if (i === 4) code += '-';
    code += CODE_ALPHABET[bytes[i] % CODE_ALPHABET.length];
  }
  return code;
}

/** An email address as kept: trimmed and lower case; '' when it isn't one. */
export function normalizeEmail(value) {
  const e = typeof value === 'string' ? value.trim().toLowerCase() : '';
  return e.length <= 254 && /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(e) ? e : '';
}

/** How long a code sent by email, and the permission it gives, last. */
export const EMAIL_CODE_MINUTES = 15;
const GRANT_MINUTES = 10;
/** Wrong tries a code allows before it stops working. */
const CODE_TRIES = 5;

class HttpError extends Error {
  constructor(status, code, message) {
    super(message);
    this.status = status;
    this.code = code;
  }
}

const bad = (code, message) => new HttpError(400, code, message);

function text(value, [min, max], code) {
  const s = typeof value === 'string' ? value.trim() : '';
  if (s.length < min || s.length > max) throw bad(code, `${code}: ${min}–${max} characters`);
  return s;
}

// ---------------------------------------------------------------------------
// API

export function createApp({
  dataDir = process.env.SIGNSWIPE_DATA ?? join(project, 'server', 'data'),
  webRoot = join(project, 'build', 'web'),
  // Gemini sign analysis; off (null) without GEMINI_API_KEY.
  signAi = createSignAi(),
  // 시·도 and 시·군·구 at a position (Kakao); off (null) without KAKAO_REST_API_KEY.
  regionLookup = createRegionLookup(),
  // Email for resetting a forgotten password; off (null) without RESEND_API_KEY and MAIL_FROM.
  mailer = createMailer(),
  // One line per sign analysis: its outcome and time, never the image, the
  // key or who asked.
  log = console.log,
  // The clock, in milliseconds (tests move it on).
  clock = Date.now,
} = {}) {
  const db = openStore(dataDir);
  const uploads = join(dataDir, 'uploads');

  const q = {
    userByName: db.prepare('SELECT * FROM users WHERE name = ?'),
    userById: db.prepare('SELECT * FROM users WHERE id = ?'),
    setPassword: db.prepare('UPDATE users SET salt = ?, hash = ? WHERE id = ?'),
    setRecovery: db.prepare('UPDATE users SET recovery_salt = ?, recovery_hash = ? WHERE id = ?'),
    userByEmail: db.prepare('SELECT * FROM users WHERE email = ?'),
    setEmail: db.prepare('UPDATE users SET email = ? WHERE id = ?'),
    retireCodes: db.prepare('UPDATE email_codes SET used = 1 WHERE user_id = ? AND purpose = ? AND used = 0'),
    insertCode: db.prepare('INSERT INTO email_codes (user_id, purpose, email, salt, hash, expires, created) VALUES (?, ?, ?, ?, ?, ?, ?)'),
    liveCode: db.prepare('SELECT * FROM email_codes WHERE user_id = ? AND purpose = ? AND used = 0 AND expires > ? ORDER BY id DESC LIMIT 1'),
    triedCode: db.prepare('UPDATE email_codes SET attempts = attempts + 1, used = CASE WHEN attempts + 1 >= ? THEN 1 ELSE used END WHERE id = ?'),
    useCode: db.prepare('UPDATE email_codes SET used = 1 WHERE id = ?'),
    insertGrant: db.prepare('INSERT INTO reset_grants (token_hash, user_id, expires) VALUES (?, ?, ?)'),
    grant: db.prepare('SELECT * FROM reset_grants WHERE token_hash = ?'),
    useGrant: db.prepare('UPDATE reset_grants SET used = 1 WHERE token_hash = ?'),
    retireGrants: db.prepare('UPDATE reset_grants SET used = 1 WHERE user_id = ?'),
    deleteSessionsOf: db.prepare('DELETE FROM sessions WHERE user_id = ?'),
    insertUser: db.prepare('INSERT INTO users (name, salt, hash, created) VALUES (?, ?, ?, ?)'),
    insertSession: db.prepare('INSERT INTO sessions (token_hash, user_id, created) VALUES (?, ?, ?)'),
    deleteSession: db.prepare('DELETE FROM sessions WHERE token_hash = ?'),
    sessionUser: db.prepare('SELECT u.id, u.name FROM sessions s JOIN users u ON u.id = s.user_id WHERE s.token_hash = ?'),
    insertPost: db.prepare('INSERT INTO posts (user_id, text, meaning, region, image, created, category, body) VALUES (?, ?, ?, ?, ?, ?, ?, ?)'),
    viewed: db.prepare('UPDATE posts SET views = views + 1 WHERE id = ?'),
    post: db.prepare('SELECT * FROM posts WHERE id = ?'),
    deletePost: db.prepare('DELETE FROM posts WHERE id = ?'),
    like: db.prepare('INSERT OR IGNORE INTO likes (post_id, user_id) VALUES (?, ?)'),
    unlike: db.prepare('DELETE FROM likes WHERE post_id = ? AND user_id = ?'),
    save: db.prepare('INSERT OR IGNORE INTO saves (post_id, user_id) VALUES (?, ?)'),
    unsave: db.prepare('DELETE FROM saves WHERE post_id = ? AND user_id = ?'),
    comments: db.prepare(`SELECT c.id, c.body, c.created, c.user_id, COALESCE(u.nickname, u.name) AS author, u.avatar AS author_avatar FROM comments c
      JOIN users u ON u.id = c.user_id WHERE c.post_id = ? ORDER BY c.created, c.id`),
    insertComment: db.prepare('INSERT INTO comments (post_id, user_id, body, created) VALUES (?, ?, ?, ?)'),
    comment: db.prepare('SELECT * FROM comments WHERE id = ?'),
    deleteComment: db.prepare('DELETE FROM comments WHERE id = ?'),
  };

  const postColumns = (me) => `
    p.id, p.text, p.meaning, p.region, p.image, p.created, p.user_id, COALESCE(u.nickname, u.name) AS author, u.avatar AS author_avatar, p.category, p.body, p.views,
    (SELECT COUNT(*) FROM likes l WHERE l.post_id = p.id) AS likes,
    (SELECT COUNT(*) FROM comments c WHERE c.post_id = p.id) AS comments,
    EXISTS(SELECT 1 FROM likes l WHERE l.post_id = p.id AND l.user_id = ${me}) AS liked,
    EXISTS(SELECT 1 FROM saves s WHERE s.post_id = p.id AND s.user_id = ${me}) AS saved`;

  function present(row, me) {
    return {
      id: row.id, text: row.text, meaning: row.meaning, region: row.region ?? null,
      image: `/uploads/${row.image}`, created: row.created, author: row.author, authorAvatar: avatarUrl(row.author_avatar),
      category: row.category ?? 'free', body: row.body ?? '', views: Number(row.views ?? 0),
      likes: Number(row.likes), comments: Number(row.comments),
      liked: Boolean(row.liked), saved: Boolean(row.saved), mine: me !== 0 && row.user_id === me,
    };
  }

  function listPosts({ sort, region, category, saved, mine }, me) {
    const where = [], args = [];
    if (region) {
      where.push('p.region = ?');
      args.push(region);
    }
    if (category) {
      where.push('p.category = ?');
      args.push(category);
    }
    if (saved) where.push(`EXISTS(SELECT 1 FROM saves s WHERE s.post_id = p.id AND s.user_id = ${me})`);
    if (mine) where.push(`p.user_id = ${me}`);
    const order = sort === 'popular' ? '(likes * 2 + comments) DESC, p.created DESC' : 'p.created DESC, p.id DESC';
    const sql = `SELECT ${postColumns(me)} FROM posts p JOIN users u ON u.id = p.user_id
      ${where.length ? 'WHERE ' + where.join(' AND ') : ''} ORDER BY ${order} LIMIT 100`;
    return db.prepare(sql).all(...args).map(r => present(r, me));
  }

  function onePost(id, me) {
    const row = db.prepare(`SELECT ${postColumns(me)} FROM posts p JOIN users u ON u.id = p.user_id WHERE p.id = ?`).get(id);
    if (!row) throw new HttpError(404, 'not_found', 'No such post');
    return present(row, me);
  }

  /** Gives [userId] a fresh recovery code (the old one stops working). */
  function issueRecoveryCode(userId) {
    const code = newRecoveryCode();
    const { salt, hash } = hashPassword(normalizeCode(code));
    q.setRecovery.run(salt, hash, userId);
    return code;
  }

  // Wrong recovery codes per name: at most 5 tries per 15 minutes.
  const resetFailures = new Map();
  function checkResetAllowed(name) {
    const key = name.toLowerCase();
    const recent = (resetFailures.get(key) ?? []).filter(t => Date.now() - t < 15 * 60 * 1000);
    resetFailures.set(key, recent);
    if (recent.length >= 5) throw new HttpError(429, 'too_many_tries', 'Too many tries; wait 15 minutes');
    return () => recent.push(Date.now());
  }

  function checkNewPassword(password) {
    const p = typeof password === 'string' ? password : '';
    if (p.length < LIMITS.password[0] || p.length > LIMITS.password[1]) throw bad('password', 'password: 6–72 characters');
    return p;
  }

  // Codes by email: who may ask how often. Counted by what was typed (the
  // address, the asker's network address), never by whether an account
  // exists, so the answers give nothing away.
  const asked = new Map();
  /** True when [key] may go once more: at most [max] in [windowMs], and [gapMs] apart. */
  function allowed(key, windowMs, max, gapMs = 0) {
    const t = clock();
    const recent = (asked.get(key) ?? []).filter(s => t - s < windowMs);
    if (recent.length >= max || (gapMs && recent.length && t - recent[recent.length - 1] < gapMs)) {
      asked.set(key, recent);
      return false;
    }
    recent.push(t);
    asked.set(key, recent);
    return true;
  }
  const tooMany = () => new HttpError(429, 'too_many_requests', 'Too many requests; wait a little and try again');

  function requireMailer() {
    if (!mailer) throw new HttpError(503, 'email_not_configured', 'Email is not set up on this server');
  }

  /** A new code for [userId] and [purpose] (older ones stop working), mailed to [email]. */
  async function mailCode(userId, purpose, email) {
    q.retireCodes.run(userId, purpose);
    const code = newEmailCode();
    const { salt, hash } = hashPassword(normalizeCode(code));
    q.insertCode.run(userId, purpose, email, salt, hash, clock() + EMAIL_CODE_MINUTES * 60 * 1000, now());
    const reset = purpose === 'reset';
    const subject = reset ? '[Signo] 비밀번호 재설정 코드 / Password reset code' : '[Signo] 이메일 인증 코드 / Email verification code';
    const what = reset ? ['비밀번호 재설정', "앱의 '비밀번호 찾기' 화면", 'password reset'] : ['이메일 인증', '앱의 이메일 인증 화면', 'email verification'];
    const lines = [
      `Signo ${what[0]} 코드: ${code}`,
      '',
      `${what[1]}에 입력해 주세요. 이 코드는 ${EMAIL_CODE_MINUTES}분 동안 한 번만 쓸 수 있어요.`,
      `요청하지 않았다면 이 메일은 무시해 주세요.${reset ? ' 비밀번호는 바뀌지 않아요.' : ''}`,
      '',
      `Your Signo ${what[2]} code: ${code}`,
      `It works once, for ${EMAIL_CODE_MINUTES} minutes. If you didn't ask for it, ignore this email.`,
    ];
    try {
      await mailer.send(email, subject, lines.join('\n'));
      log(`[mail] ${purpose} code sent`);
      return true;
    } catch (e) {
      q.retireCodes.run(userId, purpose);
      log(`[mail] ${purpose} code not sent: ${e instanceof MailError ? e.message : 'error'}`);
      return false;
    }
  }

  /** The address of a profile photo file, or null for none. */
  const avatarUrl = file => (file ? `/uploads/${file}` : null);

  /** What anyone may see of [u]: never the email, hashes or codes. */
  function publicProfile(u) {
    return { id: Number(u.id), name: u.name, nickname: u.nickname ?? null, displayName: u.nickname ?? u.name, bio: u.bio ?? '', avatar: avatarUrl(u.avatar) };
  }

  /** Whether [code] is [userId]'s live code for [purpose]; a wrong one uses up a try. */
  function checkCode(userId, purpose, code) {
    const row = q.liveCode.get(userId, purpose, clock());
    if (!row) return null;
    if (!checkPassword(normalizeCode(code), row.salt, row.hash)) {
      q.triedCode.run(CODE_TRIES, row.id);
      return null;
    }
    q.useCode.run(row.id);
    return row;
  }

  function issueToken(userId) {
    const token = randomBytes(32).toString('hex');
    q.insertSession.run(sha256(token), userId, now());
    return token;
  }

  function userOf(req) {
    const m = /^Bearer ([0-9a-f]{64})$/.exec(req.headers.authorization ?? '');
    if (!m) return null;
    const u = q.sessionUser.get(sha256(m[1]));
    return u ? { id: Number(u.id), name: u.name, token: m[1] } : null;
  }

  function requireUser(req) {
    const u = userOf(req);
    if (!u) throw new HttpError(401, 'login_required', 'Sign in first');
    return u;
  }

  async function body(req, max = LIMITS.imageBytes * 1.4 + 4096) {
    const chunks = [];
    let size = 0;
    for await (const c of req) {
      size += c.length;
      if (size > max) throw new HttpError(413, 'too_large', 'Request too large');
      chunks.push(c);
    }
    if (!chunks.length) return {};
    try {
      return JSON.parse(Buffer.concat(chunks).toString('utf8'));
    } catch {
      throw bad('bad_json', 'Body must be JSON');
    }
  }

  const routes = [
    // Sign analysis of the area of a photo the learner dragged out: Gemini
    // reads it on the server, so the key never reaches the app.
    // Whether the analysis is on here, and with which model (never the key).
    ['GET', /^\/api\/analyze-sign$/, async () => [200, { configured: !!signAi, model: signAi?.model ?? null }]],
    ['POST', /^\/api\/analyze-sign$/, async (req) => {
      if (!signAi) {
        log('[analyze-sign] not configured: GEMINI_API_KEY is not set');
        throw new HttpError(503, 'ai_not_configured', 'Sign analysis is not set up on this server');
      }
      const b = await body(req, 3 * 1024 * 1024);
      if (typeof b.image !== 'string' || !b.image) throw bad('image', 'An image is required');
      const bytes = Buffer.from(b.image, 'base64');
      if (bytes.length < 100 || bytes[0] !== 0xff || bytes[1] !== 0xd8) throw bad('image', 'A JPEG image is required');
      const lang = typeof b.lang === 'string' ? b.lang.slice(0, 8) : 'en';
      const explainLang = typeof b.explainLang === 'string' ? b.explainLang.slice(0, 8) : lang;
      const start = Date.now();
      try {
        const { usage, model, geminiMs, fellBack, ...reading } = await signAi.analyze(bytes.toString('base64'), lang, req.socket.remoteAddress ?? '', explainLang);
        const used = model ?? signAi.model;
        const serverMs = Date.now() - start;
        const tokens = usage ? `, tokens in ${usage.input} / out ${usage.output} / thinking ${usage.thinking}` : '';
        log(`[analyze-sign] Gemini ${used}${fellBack ? ' (fallback)' : ''} answered: ${reading.status} (${serverMs} ms, ${bytes.length} bytes${tokens})`);
        // Marks a live Gemini reading, apart from the app's saved ones, with
        // which model read it and how long the server spent (for the app's log).
        return [200, { ...reading, source: 'gemini', model: used, timing: { serverMs, geminiMs: geminiMs ?? serverMs } }];
      } catch (e) {
        if (e instanceof AiError) {
          log(`[analyze-sign] Gemini ${signAi.model} failed: ${e.code}: ${e.message} (${Date.now() - start} ms)`);
          throw new HttpError(e.status, e.code, e.message);
        }
        throw e;
      }
    }],
    // The region at the learner's position, for a new post. The position is
    // in the body (not the address, which logs keep) and is never stored.
    ['POST', /^\/api\/region$/, async (req) => {
      if (!regionLookup) throw new HttpError(503, 'region_not_configured', 'Region lookup is not set up on this server');
      const b = await body(req, 1024);
      const lat = Number(b.lat), lng = Number(b.lng);
      if (!Number.isFinite(lat) || !Number.isFinite(lng) || Math.abs(lat) > 90 || Math.abs(lng) > 180) throw bad('position', 'A position is required');
      try {
        return [200, await regionLookup.lookup(lat, lng, req.socket.remoteAddress ?? '')];
      } catch (e) {
        if (e instanceof RegionError) throw new HttpError(e.status, e.code, e.code);
        throw e;
      }
    }],
    ['POST', /^\/api\/auth\/signup$/, async (req) => {
      const b = await body(req);
      const name = text(b.name, LIMITS.name, 'name');
      if (!/^[\p{L}\p{N}_]+$/u.test(name)) throw bad('name', 'Letters, numbers and _ only');
      const password = checkNewPassword(b.password);
      if (q.userByName.get(name)) throw new HttpError(409, 'name_taken', 'That name is taken');
      const { salt, hash } = hashPassword(password);
      const id = Number(q.insertUser.run(name, salt, hash, now()).lastInsertRowid);
      return [201, { token: issueToken(id), user: { id, name }, recoveryCode: issueRecoveryCode(id) }];
    }],
    // Forgot the password: the name and the recovery code set a new one. All
    // old sign-ins end, and the code is replaced by a new one.
    ['POST', /^\/api\/auth\/reset$/, async (req) => {
      const b = await body(req, 16 * 1024);
      const name = typeof b.name === 'string' ? b.name.trim() : '';
      const failed = checkResetAllowed(name);
      const password = checkNewPassword(b.password);
      const u = q.userByName.get(name);
      const ok = u && u.recovery_hash && checkPassword(normalizeCode(b.recoveryCode), u.recovery_salt, u.recovery_hash);
      if (!ok) {
        failed();
        throw new HttpError(401, 'bad_recovery', 'Wrong name or recovery code');
      }
      const id = Number(u.id);
      const { salt, hash } = hashPassword(password);
      q.setPassword.run(salt, hash, id);
      q.deleteSessionsOf.run(id);
      return [200, { token: issueToken(id), user: { id, name: u.name }, recoveryCode: issueRecoveryCode(id) }];
    }],
    // A new recovery code while signed in (lost it, or the account is older
    // than recovery codes). Needs the current password.
    ['POST', /^\/api\/auth\/recovery-code$/, async (req) => {
      const me = requireUser(req);
      const b = await body(req, 16 * 1024);
      const u = q.userById.get(me.id);
      if (!checkPassword(String(b.password ?? ''), u.salt, u.hash)) throw new HttpError(401, 'bad_password', 'Wrong password');
      return [200, { recoveryCode: issueRecoveryCode(me.id) }];
    }],
    ['POST', /^\/api\/auth\/login$/, async (req) => {
      const b = await body(req);
      const u = q.userByName.get(typeof b.name === 'string' ? b.name.trim() : '');
      if (!u || !checkPassword(String(b.password ?? ''), u.salt, u.hash)) throw new HttpError(401, 'bad_login', 'Wrong name or password');
      return [200, { token: issueToken(Number(u.id)), user: { id: Number(u.id), name: u.name } }];
    }],
    ['POST', /^\/api\/auth\/logout$/, async (req) => {
      const u = requireUser(req);
      q.deleteSession.run(sha256(u.token));
      return [200, { ok: true }];
    }],
    ['GET', /^\/api\/me$/, async (req) => {
      const u = requireUser(req);
      return [200, { user: { id: u.id, name: u.name } }];
    }],
    // The signed-in member's own profile. Edits go to the account behind the
    // token only: there is no user id to send, so none can be swapped.
    ['GET', /^\/api\/profile$/, async (req) => {
      const me = requireUser(req);
      return [200, { profile: publicProfile(q.userById.get(me.id)) }];
    }],
    ['PUT', /^\/api\/profile$/, async (req) => {
      const me = requireUser(req);
      const b = await body(req, 16 * 1024);
      const u = q.userById.get(me.id);
      const nickname = 'nickname' in b ? cleanNickname(b.nickname) : u.nickname ?? '';
      const bio = 'bio' in b ? cleanBio(b.bio) : u.bio ?? '';
      const key = nickname ? nickname.toLowerCase() : null;
      // Unique among nicknames and account names, the member's own aside, so
      // no one shows up as someone else.
      if (key && key !== u.name.toLowerCase()) {
        const clash = db.prepare('SELECT id FROM users WHERE id <> ? AND (nickname_key = ? OR name = ?) LIMIT 1').get(me.id, key, nickname);
        if (clash || key === GONE_AUTHOR) throw new HttpError(409, 'nickname_taken', 'That nickname is taken');
      }
      try {
        db.prepare('UPDATE users SET nickname = ?, nickname_key = ?, bio = ? WHERE id = ?').run(nickname || null, key, bio, me.id);
      } catch {
        throw new HttpError(409, 'nickname_taken', 'That nickname is taken');
      }
      return [200, { profile: publicProfile(q.userById.get(me.id)) }];
    }],
    // A new photo: a JPEG (the app makes a 512 px one), metadata removed, up
    // to 1 MB, under a new random name; the old file goes.
    ['PUT', /^\/api\/profile\/avatar$/, async (req) => {
      const me = requireUser(req);
      const b = await body(req, PROFILE_LIMITS.avatarBytes * 1.4 + 4096);
      if (typeof b.image !== 'string' || !b.image) throw bad('image', 'A JPEG photo is required');
      let jpeg;
      try {
        jpeg = stripJpegMetadata(Buffer.from(b.image, 'base64'));
      } catch {
        throw bad('image', 'The photo must be a JPEG');
      }
      if (jpeg.length > PROFILE_LIMITS.avatarBytes) throw new HttpError(413, 'too_large', 'The photo is too large');
      const file = `avatar-${randomBytes(12).toString('hex')}.jpg`;
      await writeFile(join(uploads, file), jpeg);
      const old = q.userById.get(me.id).avatar;
      db.prepare('UPDATE users SET avatar = ? WHERE id = ?').run(file, me.id);
      if (old) await unlink(join(uploads, old)).catch(() => {});
      return [200, { profile: publicProfile(q.userById.get(me.id)) }];
    }],
    // Back to the default picture.
    ['DELETE', /^\/api\/profile\/avatar$/, async (req) => {
      const me = requireUser(req);
      const old = q.userById.get(me.id).avatar;
      db.prepare('UPDATE users SET avatar = NULL WHERE id = ?').run(me.id);
      if (old) await unlink(join(uploads, old)).catch(() => {});
      return [200, { profile: publicProfile(q.userById.get(me.id)) }];
    }],
    // Anyone's public profile, signed in or not: name, nickname, bio and photo only.
    ['GET', /^\/api\/users\/(\d+)\/profile$/, async (_req, m) => {
      const u = q.userById.get(Number(m[1]));
      if (!u || u.name === GONE_AUTHOR) throw new HttpError(404, 'not_found', 'No such member');
      return [200, { profile: publicProfile(u) }];
    }],
    // Leaving: with the password. The account and everything tied to it go
    // (password and recovery hashes, email, codes, every sign-in); so do the
    // member's comments, likes and saves, and posts no one else touched
    // (their photos too). Posts others commented on, liked or saved stay,
    // their author shown as gone, so no one else's data is lost. All of it
    // in one transaction: on any failure nothing changes.
    ['POST', /^\/api\/account\/delete$/, async (req) => {
      const me = requireUser(req);
      const b = await body(req, 16 * 1024);
      if (!allowed(`delete-try:${me.id}`, 15 * 60 * 1000, 5)) throw new HttpError(429, 'too_many_tries', 'Too many tries; wait 15 minutes');
      const u = q.userById.get(me.id);
      if (!checkPassword(String(b.password ?? ''), u.salt, u.hash)) throw new HttpError(401, 'bad_password', 'Wrong password');
      const others = db.prepare(`SELECT id, image FROM posts p WHERE p.user_id = ? AND (
          EXISTS(SELECT 1 FROM comments c WHERE c.post_id = p.id AND c.user_id <> p.user_id)
          OR EXISTS(SELECT 1 FROM likes l WHERE l.post_id = p.id AND l.user_id <> p.user_id)
          OR EXISTS(SELECT 1 FROM saves s WHERE s.post_id = p.id AND s.user_id <> p.user_id))`).all(me.id);
      const kept = new Set(others.map(p => Number(p.id)));
      const own = db.prepare('SELECT id, image FROM posts WHERE user_id = ?').all(me.id).filter(p => !kept.has(Number(p.id)));
      const avatar = u.avatar;
      try {
        db.exec('BEGIN IMMEDIATE');
        let gone = q.userByName.get(GONE_AUTHOR);
        if (kept.size && !gone) {
          const { salt, hash } = hashPassword(randomBytes(32).toString('hex'));
          q.insertUser.run(GONE_AUTHOR, salt, hash, now());
          gone = q.userByName.get(GONE_AUTHOR);
        }
        for (const id of kept) db.prepare('UPDATE posts SET user_id = ? WHERE id = ?').run(gone.id, id);
        for (const p of own) q.deletePost.run(p.id);
        for (const t of ['comments', 'likes', 'saves']) db.prepare(`DELETE FROM ${t} WHERE user_id = ?`).run(me.id);
        // Sessions, email codes and reset permissions go with the row.
        db.prepare('DELETE FROM users WHERE id = ?').run(me.id);
        db.exec('COMMIT');
      } catch (e) {
        try {
          db.exec('ROLLBACK');
        } catch {}
        log(`[account] delete failed: ${e.message}`);
        throw new HttpError(500, 'delete_failed', 'The account could not be deleted; nothing was changed');
      }
      // Photos of the deleted posts, after the rows are gone.
      let left = 0;
      for (const file of [...own.map(p => p.image), ...(avatar ? [avatar] : [])]) await unlink(join(uploads, file)).catch(() => { left++; });
      if (left) log(`[account] ${left} photo file(s) of a deleted account could not be removed`);
      log('[account] deleted');
      return [200, { ok: true, postsDeleted: own.length, postsKept: kept.size }];
    }],
    // The signed-in member's verified email for password resets (their own,
    // so shown in full), and whether this server can send email at all.
    ['GET', /^\/api\/auth\/email$/, async (req) => {
      const me = requireUser(req);
      return [200, { email: q.userById.get(me.id).email ?? null, emailAvailable: !!mailer }];
    }],
    // Add or change that email: the password, then a code sent to the new
    // address. Until it is confirmed the old one (if any) stays. The same
    // answer whether or not another account has the address.
    ['POST', /^\/api\/auth\/email$/, async (req) => {
      const me = requireUser(req);
      requireMailer();
      const b = await body(req, 16 * 1024);
      const u = q.userById.get(me.id);
      if (!checkPassword(String(b.password ?? ''), u.salt, u.hash)) throw new HttpError(401, 'bad_password', 'Wrong password');
      const email = normalizeEmail(b.email);
      if (!email) throw bad('email', 'An email address is required');
      if (!allowed(`verify:${me.id}`, 15 * 60 * 1000, 3, 60 * 1000)) throw tooMany();
      const owner = q.userByEmail.get(email);
      if (!owner || Number(owner.id) === me.id) await mailCode(me.id, 'verify', email);
      return [200, { sent: true, minutes: EMAIL_CODE_MINUTES }];
    }],
    ['POST', /^\/api\/auth\/email\/verify$/, async (req) => {
      const me = requireUser(req);
      const b = await body(req, 16 * 1024);
      if (!allowed(`verify-try:${me.id}`, 15 * 60 * 1000, 10)) throw tooMany();
      const row = checkCode(me.id, 'verify', b.code);
      if (!row) throw new HttpError(400, 'bad_code', 'Wrong or expired code');
      const owner = q.userByEmail.get(row.email);
      if (owner && Number(owner.id) !== me.id) throw new HttpError(400, 'bad_code', 'Wrong or expired code');
      q.setEmail.run(row.email, me.id);
      return [200, { email: row.email }];
    }],
    // Forgot the password: a code to the account's verified email. The same
    // answer whether or not the address belongs to an account.
    ['POST', /^\/api\/auth\/forgot$/, async (req) => {
      requireMailer();
      const b = await body(req, 16 * 1024);
      const email = normalizeEmail(b.email);
      if (!email) throw bad('email', 'An email address is required');
      if (!allowed(`forgot-ip:${req.socket.remoteAddress ?? ''}`, 60 * 60 * 1000, 10)) throw tooMany();
      if (!allowed(`forgot:${email}`, 15 * 60 * 1000, 3, 60 * 1000)) throw tooMany();
      const u = q.userByEmail.get(email);
      if (u) await mailCode(Number(u.id), 'reset', email);
      return [200, { sent: true, minutes: EMAIL_CODE_MINUTES }];
    }],
    // The code from that email: a one-time permission, for a few minutes, to
    // set a new password. Wrong, used up, expired or no such account all
    // answer the same.
    ['POST', /^\/api\/auth\/forgot\/verify$/, async (req) => {
      const b = await body(req, 16 * 1024);
      const email = normalizeEmail(b.email);
      if (!allowed(`forgot-try:${email}`, 15 * 60 * 1000, 10)) throw tooMany();
      const u = email ? q.userByEmail.get(email) : null;
      const row = u ? checkCode(Number(u.id), 'reset', b.code) : null;
      if (!row) throw new HttpError(400, 'bad_code', 'Wrong or expired code');
      const token = randomBytes(32).toString('hex');
      q.insertGrant.run(sha256(token), Number(u.id), clock() + GRANT_MINUTES * 60 * 1000);
      return [200, { resetToken: token, minutes: GRANT_MINUTES }];
    }],
    // The new password, with that permission: used once; every sign-in ends
    // (this device's too) and the member signs in again with it.
    ['POST', /^\/api\/auth\/forgot\/reset$/, async (req) => {
      const b = await body(req, 16 * 1024);
      const token = typeof b.resetToken === 'string' && /^[0-9a-f]{64}$/.test(b.resetToken) ? b.resetToken : '';
      const g = token ? q.grant.get(sha256(token)) : null;
      if (!g || g.used || g.expires <= clock()) throw new HttpError(400, 'reset_expired', 'This reset has expired; ask for a new code');
      const password = checkNewPassword(b.password);
      const id = Number(g.user_id);
      const { salt, hash } = hashPassword(password);
      q.setPassword.run(salt, hash, id);
      q.useGrant.run(sha256(token));
      q.retireGrants.run(id);
      q.retireCodes.run(id, 'reset');
      q.deleteSessionsOf.run(id);
      return [200, { ok: true }];
    }],
    ['GET', /^\/api\/regions$/, async () => [200, { regions: REGIONS }]],
    ['GET', /^\/api\/posts$/, async (req, _m, url) => {
      const me = userOf(req)?.id ?? 0;
      const saved = url.searchParams.get('saved') === '1', mine = url.searchParams.get('mine') === '1';
      if ((saved || mine) && !me) throw new HttpError(401, 'login_required', 'Sign in first');
      const region = url.searchParams.get('region') || null;
      if (region && !REGIONS.includes(region)) throw bad('region', 'Unknown region');
      const category = url.searchParams.get('category') || null;
      if (category && !CATEGORIES.includes(category)) throw bad('category', 'Unknown category');
      return [200, { posts: listPosts({ sort: url.searchParams.get('sort'), region, category, saved, mine }, me) }];
    }],
    ['POST', /^\/api\/posts$/, async (req) => {
      const u = requireUser(req);
      const b = await body(req);
      const postText = text(b.text ?? '', LIMITS.text, 'text');
      const postBody = text(b.body ?? '', LIMITS.body, 'body');
      if (!postText && !postBody) throw bad('content', 'Write what the post is about');
      const category = b.category == null || b.category === '' ? 'free' : String(b.category);
      if (!CATEGORIES.includes(category)) throw bad('category', 'Unknown category');
      const meaning = text(b.meaning ?? '', LIMITS.meaning, 'meaning');
      const region = b.region == null || b.region === '' ? null : String(b.region);
      if (region && !REGIONS.includes(region)) throw bad('region', 'Unknown region');
      if (typeof b.image !== 'string') throw bad('image', 'A JPEG photo is required');
      let jpeg;
      try {
        jpeg = stripJpegMetadata(Buffer.from(b.image, 'base64'));
      } catch {
        throw bad('image', 'The photo must be a JPEG');
      }
      if (jpeg.length > LIMITS.imageBytes) throw new HttpError(413, 'too_large', 'Photo too large');
      const file = `${randomBytes(12).toString('hex')}.jpg`;
      await writeFile(join(uploads, file), jpeg);
      const id = Number(q.insertPost.run(u.id, postText, meaning, region, file, now(), category, postBody).lastInsertRowid);
      return [201, { post: onePost(id, u.id) }];
    }],
    ['GET', /^\/api\/posts\/(\d+)$/, async (req, m) => [200, { post: onePost(Number(m[1]), userOf(req)?.id ?? 0) }]],
    // The post was opened: one more view, whoever opened it.
    ['POST', /^\/api\/posts\/(\d+)\/view$/, async (req, m) => {
      const id = Number(m[1]);
      onePost(id, 0);
      q.viewed.run(id);
      return [200, { post: onePost(id, userOf(req)?.id ?? 0) }];
    }],
    ['DELETE', /^\/api\/posts\/(\d+)$/, async (req, m) => {
      const u = requireUser(req);
      const p = q.post.get(Number(m[1]));
      if (!p) throw new HttpError(404, 'not_found', 'No such post');
      if (Number(p.user_id) !== u.id) throw new HttpError(403, 'not_yours', 'Only the author can delete this post');
      q.deletePost.run(p.id);
      await unlink(join(uploads, p.image)).catch(() => {});
      return [200, { ok: true }];
    }],
    ['PUT', /^\/api\/posts\/(\d+)\/(like|save)$/, async (req, m) => {
      const u = requireUser(req);
      const id = Number(m[1]);
      onePost(id, u.id);
      (m[2] === 'like' ? q.like : q.save).run(id, u.id);
      return [200, { post: onePost(id, u.id) }];
    }],
    ['DELETE', /^\/api\/posts\/(\d+)\/(like|save)$/, async (req, m) => {
      const u = requireUser(req);
      const id = Number(m[1]);
      onePost(id, u.id);
      (m[2] === 'like' ? q.unlike : q.unsave).run(id, u.id);
      return [200, { post: onePost(id, u.id) }];
    }],
    ['GET', /^\/api\/posts\/(\d+)\/comments$/, async (req, m) => {
      const me = userOf(req)?.id ?? 0;
      onePost(Number(m[1]), me);
      const list = q.comments.all(Number(m[1])).map(c => ({
        id: Number(c.id), body: c.body, created: c.created, author: c.author, authorAvatar: avatarUrl(c.author_avatar), mine: me !== 0 && Number(c.user_id) === me,
      }));
      return [200, { comments: list }];
    }],
    ['POST', /^\/api\/posts\/(\d+)\/comments$/, async (req, m) => {
      const u = requireUser(req);
      const id = Number(m[1]);
      onePost(id, u.id);
      const b = await body(req, 16 * 1024);
      const text_ = text(b.body, LIMITS.comment, 'body');
      const cid = Number(q.insertComment.run(id, u.id, text_, now()).lastInsertRowid);
      const who = q.userById.get(u.id);
      return [201, { comment: { id: cid, body: text_, created: q.comment.get(cid).created, author: who.nickname ?? who.name, authorAvatar: avatarUrl(who.avatar), mine: true } }];
    }],
    ['DELETE', /^\/api\/comments\/(\d+)$/, async (req, m) => {
      const u = requireUser(req);
      const c = q.comment.get(Number(m[1]));
      if (!c) throw new HttpError(404, 'not_found', 'No such comment');
      if (Number(c.user_id) !== u.id) throw new HttpError(403, 'not_yours', 'Only the author can delete this comment');
      q.deleteComment.run(c.id);
      return [200, { ok: true }];
    }],
  ];

  const types = {
    '.html': 'text/html; charset=utf-8', '.js': 'text/javascript', '.mjs': 'text/javascript', '.json': 'application/json',
    '.wasm': 'application/wasm', '.png': 'image/png', '.jpg': 'image/jpeg', '.ico': 'image/x-icon', '.otf': 'font/otf',
    '.ttf': 'font/ttf', '.frag': 'application/octet-stream', '.bin': 'application/octet-stream', '.wav': 'audio/wav', '.mp3': 'audio/mpeg',
  };

  // Text and code shrink a lot when gzipped (main.dart.js 4.3 MB → about
  // 1.2 MB), which matters on slow links; photos are already compressed.
  const compressible = new Set(['.html', '.js', '.mjs', '.json', '.wasm', '.otf', '.ttf', '.frag']);
  const gzipped = new Map();

  async function serveFile(req, res, root, path) {
    const file = normalize(join(root, path));
    if (!file.startsWith(normalize(root))) return res.writeHead(403).end();
    try {
      const ext = extname(file).toLowerCase();
      const headers = { 'Content-Type': types[ext] ?? 'application/octet-stream' };
      if (compressible.has(ext) && /\bgzip\b/.test(req.headers['accept-encoding'] ?? '')) {
        const { mtimeMs } = await stat(file);
        let cached = gzipped.get(file);
        if (cached?.mtimeMs !== mtimeMs) {
          cached = { mtimeMs, data: gzipSync(await readFile(file)) };
          gzipped.set(file, cached);
        }
        return res.writeHead(200, { ...headers, 'Content-Encoding': 'gzip', Vary: 'Accept-Encoding' }).end(cached.data);
      }
      // Read first: a missing file must still get its 404.
      const data = await readFile(file);
      res.writeHead(200, headers).end(data);
    } catch {
      res.writeHead(404).end('Not found');
    }
  }

  const handler = async (req, res) => {
    const url = new URL(req.url, 'http://x');
    // The phone app talks to this API from another origin.
    res.setHeader('Access-Control-Allow-Origin', '*');
    res.setHeader('Access-Control-Allow-Headers', 'Authorization, Content-Type');
    res.setHeader('Access-Control-Allow-Methods', 'GET, POST, PUT, DELETE, OPTIONS');
    if (req.method === 'OPTIONS') return res.writeHead(204).end();

    if (url.pathname.startsWith('/api/')) {
      try {
        for (const [method, re, fn] of routes) {
          const m = re.exec(url.pathname);
          if (m && method === req.method) {
            const [status, out] = await fn(req, m, url);
            return res.writeHead(status, { 'Content-Type': 'application/json' }).end(JSON.stringify(out));
          }
        }
        throw new HttpError(404, 'not_found', 'No such endpoint');
      } catch (e) {
        const status = e instanceof HttpError ? e.status : 500;
        if (status === 500) console.error(e);
        return res.writeHead(status, { 'Content-Type': 'application/json' })
          .end(JSON.stringify({ error: e instanceof HttpError ? e.code : 'server_error', message: e.message }));
      }
    }
    if (url.pathname.startsWith('/uploads/')) return serveFile(req, res, uploads, decodeURIComponent(url.pathname.slice(9)));
    const path = decodeURIComponent(url.pathname).replace(/^\/+/, '');
    return serveFile(req, res, webRoot, path || 'index.html');
  };

  return { handler, db };
}

if (process.argv[1] && fileURLToPath(import.meta.url) === normalize(process.argv[1])) {
  // A local .env (in .gitignore) sets keys without typing them into the
  // shell; what the environment already has wins.
  try {
    process.loadEnvFile(join(project, '.env'));
  } catch (e) {
    if (e.code !== 'ENOENT') console.error(`.env could not be read: ${e.message}`);
  }
  const port = Number(process.argv[2] ?? 8080);
  const signAi = createSignAi();
  const { handler } = createApp({ signAi });
  createServer(handler).listen(port, () => {
    console.log(`SignSwipe (app + community) at http://localhost:${port}`);
    console.log(signAi ? `Sign analysis: on, Gemini model ${signAi.model}${signAi.fallbackModel ? `, fallback ${signAi.fallbackModel}` : ''}, thinking ${signAi.thinkingLevel}` : 'Sign analysis: off (GEMINI_API_KEY is not set)');
    console.log(process.env.RESEND_API_KEY && process.env.MAIL_FROM ? 'Password reset email: on (Resend)' : 'Password reset email: off (RESEND_API_KEY and MAIL_FROM are not set)');
  });
}
