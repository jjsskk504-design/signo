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

import { RegionError, createRegionLookup } from './region_lookup.mjs';
import { AiError, createSignAi } from './sign_ai.mjs';

const project = join(fileURLToPath(new URL('.', import.meta.url)), '..');

/** Regions users pick from (Korean provinces and metropolitan cities). */
export const REGIONS = ['서울', '부산', '대구', '인천', '광주', '대전', '울산', '세종', '경기', '강원', '충북', '충남', '전북', '전남', '경북', '경남', '제주'];

/** What a post is: a question, a call for help, information, or anything. */
export const CATEGORIES = ['question', 'help', 'info', 'free'];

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
  // One line per sign analysis: its outcome and time, never the image, the
  // key or who asked.
  log = console.log,
} = {}) {
  const db = openStore(dataDir);
  const uploads = join(dataDir, 'uploads');

  const q = {
    userByName: db.prepare('SELECT * FROM users WHERE name = ?'),
    userById: db.prepare('SELECT * FROM users WHERE id = ?'),
    setPassword: db.prepare('UPDATE users SET salt = ?, hash = ? WHERE id = ?'),
    setRecovery: db.prepare('UPDATE users SET recovery_salt = ?, recovery_hash = ? WHERE id = ?'),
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
    comments: db.prepare(`SELECT c.id, c.body, c.created, c.user_id, u.name AS author FROM comments c
      JOIN users u ON u.id = c.user_id WHERE c.post_id = ? ORDER BY c.created, c.id`),
    insertComment: db.prepare('INSERT INTO comments (post_id, user_id, body, created) VALUES (?, ?, ?, ?)'),
    comment: db.prepare('SELECT * FROM comments WHERE id = ?'),
    deleteComment: db.prepare('DELETE FROM comments WHERE id = ?'),
  };

  const postColumns = (me) => `
    p.id, p.text, p.meaning, p.region, p.image, p.created, p.user_id, u.name AS author, p.category, p.body, p.views,
    (SELECT COUNT(*) FROM likes l WHERE l.post_id = p.id) AS likes,
    (SELECT COUNT(*) FROM comments c WHERE c.post_id = p.id) AS comments,
    EXISTS(SELECT 1 FROM likes l WHERE l.post_id = p.id AND l.user_id = ${me}) AS liked,
    EXISTS(SELECT 1 FROM saves s WHERE s.post_id = p.id AND s.user_id = ${me}) AS saved`;

  function present(row, me) {
    return {
      id: row.id, text: row.text, meaning: row.meaning, region: row.region ?? null,
      image: `/uploads/${row.image}`, created: row.created, author: row.author,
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
        const { usage, ...reading } = await signAi.analyze(bytes.toString('base64'), lang, req.socket.remoteAddress ?? '', explainLang);
        const tokens = usage ? `, tokens in ${usage.input} / out ${usage.output} / thinking ${usage.thinking}` : '';
        log(`[analyze-sign] Gemini ${signAi.model} answered: ${reading.status} (${Date.now() - start} ms${tokens})`);
        // Marks a live Gemini reading, apart from the app's saved ones.
        return [200, { ...reading, source: 'gemini', model: signAi.model }];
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
        id: Number(c.id), body: c.body, created: c.created, author: c.author, mine: me !== 0 && Number(c.user_id) === me,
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
      return [201, { comment: { id: cid, body: text_, created: q.comment.get(cid).created, author: u.name, mine: true } }];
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
    console.log(signAi ? `Sign analysis: on, Gemini model ${signAi.model}, thinking ${signAi.thinkingLevel}` : 'Sign analysis: off (GEMINI_API_KEY is not set)');
  });
}
