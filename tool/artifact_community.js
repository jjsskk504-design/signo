// The community for the Artifact build, which has no server: the community
// server's API (server/community_server.mjs) answered in the page, as
// window.signoCommunity.request(method, url, auth, body) → {status, body}.
//
// Where things live, in the artifact's capabilities:
//   members/<viewer>          a member's public name and number (each viewer
//                             writes only their own; everyone reads)
//   data/users/<viewer>/secret  the password and recovery-code hashes and the
//                             sign-in tokens: private to that viewer, so no
//                             one else ever reads them
//   posts, likes, saves, comments  shared, like the server's tables
//   views                     one row per post and Claude account that opened it
//   assets                    the photos (as JPEG, metadata stripped)
// An account is tied to the Claude account that made it: the name and
// password sign in again on any device that opens the artifact as the same
// person. Inlined into the page by tool/build_artifact.mjs.
(() => {
  const REGIONS = ['서울', '부산', '대구', '인천', '광주', '대전', '울산', '세종', '경기', '강원', '충북', '충남', '전북', '전남', '경북', '경남', '제주'];
  const CATEGORIES = ['question', 'help', 'info', 'free'];
  // The author shown on posts kept after their author left, as on the server.
  const GONE_AUTHOR = 'deleted account';
  // Profiles, as on the server: a nickname of 2–20, a bio up to 150, a photo up to 1 MB.
  const PROFILE = { nickname: [2, 20], bio: 150, avatarBytes: 1024 * 1024 };

  function cleanNickname(value) {
    if (value == null) return '';
    if (typeof value !== 'string') throw bad('nickname');
    if (value.length && !value.trim()) throw bad('nickname');
    if (/[\u0000-\u001F\u007F]/.test(value)) throw bad('nickname');
    const n = value.trim().replace(/\s+/g, ' ');
    if (!n) return '';
    if ([...n].length < PROFILE.nickname[0] || [...n].length > PROFILE.nickname[1]) throw bad('nickname');
    if (!/^[\p{L}\p{N}_.\- ]+$/u.test(n)) throw bad('nickname');
    return n;
  }
  function cleanBio(value) {
    if (value == null) return '';
    if (typeof value !== 'string') throw bad('bio');
    const b = value.replace(/\r\n?/g, '\n').replace(/[\u0000-\u0009\u000B-\u001F\u007F]/g, '').trim();
    if ([...b].length > PROFILE.bio) throw bad('bio');
    return b;
  }
  const avatarUrl = (id) => (id ? '/_blob/' + id : null);
  /** What anyone may see of member [m]: never the secret (password, recovery code, sign-ins). */
  const publicProfile = (m) => ({ id: m.num, name: m.name, nickname: m.nickname ?? null, displayName: m.nickname ?? m.name, bio: m.bio ?? '', avatar: avatarUrl(m.avatar) });
  // A post's sign text and its own words are each optional, but not both.
  const LIMITS = { name: [2, 20], password: [6, 72], text: [0, 60], body: [0, 500], meaning: [0, 200], comment: [1, 500], imageBytes: 6 * 1024 * 1024 };
  const CODE_ALPHABET = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';

  class HttpError extends Error {
    /** [extra] goes in the answer next to the code. */
    constructor(status, code, extra = {}) {
      super(code);
      this.status = status;
      this.code = code;
      this.extra = extra;
    }
  }
  const bad = (code) => new HttpError(400, code);

  // The capabilities, once: null where this view has none (signed out, an
  // older viewer, a copy of the page outside claude.ai).
  let caps;
  const capabilities = () =>
    (caps ??= (async () => {
      const use = (n) => (window.claude?.use ? window.claude.use(n).catch(() => null) : Promise.resolve(null));
      const [db, assets, user] = await Promise.all([use('db'), use('assets'), use('user')]);
      const viewer = user ? await user.id().catch(() => null) : null;
      return { db, assets, viewer };
    })());

  const enc = new TextEncoder();
  const hex = (buf) => [...new Uint8Array(buf)].map((b) => b.toString(16).padStart(2, '0')).join('');
  const randomHex = (n) => hex(crypto.getRandomValues(new Uint8Array(n)));
  const sha256 = async (s) => hex(await crypto.subtle.digest('SHA-256', enc.encode(s)));
  const now = () => new Date().toISOString();
  // Numbers the app reads as ints: time-based, well inside 2^53.
  const newId = () => Date.now() * 1000 + Math.floor(Math.random() * 1000);

  async function hashPassword(password, salt = randomHex(16)) {
    const key = await crypto.subtle.importKey('raw', enc.encode(password), 'PBKDF2', false, ['deriveBits']);
    const bits = await crypto.subtle.deriveBits({ name: 'PBKDF2', hash: 'SHA-256', salt: enc.encode(salt), iterations: 150000 }, key, 256);
    return { salt, hash: hex(bits) };
  }
  const checkPassword = async (password, salt, hash) => (await hashPassword(password, salt)).hash === hash;

  function newRecoveryCode() {
    const bytes = crypto.getRandomValues(new Uint8Array(16));
    let code = '';
    for (let i = 0; i < 16; i++) {
      if (i && i % 4 === 0) code += '-';
      code += CODE_ALPHABET[bytes[i] % CODE_ALPHABET.length];
    }
    return code;
  }
  const normalizeCode = (c) => String(c ?? '').toUpperCase().replace(/[^A-Z0-9]/g, '');

  function text(value, [min, max], code) {
    const s = typeof value === 'string' ? value.trim() : '';
    if (s.length < min || s.length > max) throw bad(code);
    return s;
  }
  function checkNewPassword(password) {
    const p = typeof password === 'string' ? password : '';
    if (p.length < LIMITS.password[0] || p.length > LIMITS.password[1]) throw bad('password');
    return p;
  }

  /** A JPEG without its metadata (EXIF with GPS position, XMP, comments),
   * as the server stores it. Throws when [b] is not a JPEG. */
  function stripJpegMetadata(b) {
    if (b.length < 4 || b[0] !== 0xff || b[1] !== 0xd8) throw new Error('not a JPEG');
    const out = [b.subarray(0, 2)];
    let i = 2;
    while (i + 4 <= b.length) {
      if (b[i] !== 0xff) throw new Error('bad JPEG marker');
      const marker = b[i + 1];
      if (marker === 0xda) {
        out.push(b.subarray(i));
        return new Blob(out, { type: 'image/jpeg' });
      }
      const end = i + 2 + ((b[i + 2] << 8) | b[i + 3]);
      if (end > b.length) throw new Error('truncated JPEG');
      if (!((marker >= 0xe1 && marker <= 0xef) || marker === 0xfe)) out.push(b.subarray(i, end));
      i = end;
    }
    throw new Error('JPEG has no image data');
  }

  async function need() {
    const c = await capabilities();
    if (!c.db || !c.viewer) throw new HttpError(503, 'community_unavailable');
    return c;
  }
  const secretPath = (viewer) => `data/users/${viewer}/secret`;

  /** The signed-in member behind [auth], or null. */
  async function current(auth) {
    const m = /^Bearer ([0-9a-f]{64})$/.exec(auth ?? '');
    if (!m) return null;
    const { db, viewer } = await need();
    const [member, secret] = await Promise.all([db.doc(`members/${viewer}`).get(), db.doc(secretPath(viewer)).get()]);
    if (!member.exists || !secret.exists) return null;
    if (!(secret.data().tokens ?? []).includes(await sha256(m[1]))) return null;
    return { ...member.data(), token: m[1] };
  }
  async function requireUser(auth) {
    const u = await current(auth);
    if (!u) throw new HttpError(401, 'login_required');
    return u;
  }

  async function issueToken(secret) {
    const token = randomHex(32);
    const tokens = [...(secret.tokens ?? []).slice(-9), await sha256(token)];
    return { token, tokens };
  }

  // Wrong recovery codes: at most 5 tries per 15 minutes on this page.
  const resetFailures = [];
  function checkResetAllowed() {
    const recent = resetFailures.filter((t) => Date.now() - t < 15 * 60 * 1000);
    resetFailures.length = 0;
    resetFailures.push(...recent);
    if (recent.length >= 5) throw new HttpError(429, 'too_many_tries');
    return () => resetFailures.push(Date.now());
  }

  // Wrong passwords when leaving: the same limit.
  const leaveFailures = [];
  function checkLeaveAllowed() {
    const recent = leaveFailures.filter((t) => Date.now() - t < 15 * 60 * 1000);
    leaveFailures.length = 0;
    leaveFailures.push(...recent);
    if (recent.length >= 5) throw new HttpError(429, 'too_many_tries');
    return () => leaveFailures.push(Date.now());
  }

  // ---------------------------------------------------------------------
  // Posts

  /** Likes, comments, views and this member's likes and saves for [ids]. */
  async function countsFor(db, ids, me) {
    const likes = new Map(), comments = new Map(), views = new Map(), liked = new Set(), saved = new Set();
    const add = (map, post) => map.set(post, (map.get(post) ?? 0) + 1);
    for (let i = 0; i < ids.length; i += 30) {
      const chunk = ids.slice(i, i + 30);
      const [l, c, v] = await Promise.all([
        db.collection('likes').where('post', 'in', chunk).limit(1000).get(),
        db.collection('comments').where('post', 'in', chunk).limit(1000).get(),
        db.collection('views').where('post', 'in', chunk).limit(1000).get(),
      ]);
      for (const d of l.docs) {
        const { post, member } = d.data();
        add(likes, post);
        if (member === me) liked.add(post);
      }
      for (const d of c.docs) add(comments, d.data().post);
      for (const d of v.docs) add(views, d.data().post);
    }
    if (me) for (const d of (await db.collection('saves').where('member', '==', me).limit(1000).get()).docs) saved.add(d.data().post);
    return { likes, comments, views, liked, saved };
  }

  /** The current name and photo of each member numbered in [nums]. */
  async function authorsFor(db, nums) {
    const out = new Map();
    const wanted = [...new Set(nums.filter((n) => n))];
    for (let i = 0; i < wanted.length; i += 30) {
      for (const d of (await db.collection('members').where('num', 'in', wanted.slice(i, i + 30)).limit(1000).get()).docs) {
        const m = d.data();
        out.set(m.num, { name: m.nickname ?? m.name, avatar: avatarUrl(m.avatar) });
      }
    }
    return out;
  }

  function present(p, counts, me, authors = new Map()) {
    return {
      id: p.id, text: p.text, meaning: p.meaning, region: p.region ?? null,
      image: `/_blob/${p.image}`, created: p.created, author: authors.get(p.authorNum)?.name ?? p.author, authorAvatar: authors.get(p.authorNum)?.avatar ?? null,
      // Posts from before categories are free posts with only their text.
      category: p.category ?? 'free', body: p.body ?? '', views: counts.views.get(p.id) ?? 0,
      likes: counts.likes.get(p.id) ?? 0, comments: counts.comments.get(p.id) ?? 0,
      liked: counts.liked.has(p.id), saved: counts.saved.has(p.id), mine: me !== 0 && p.authorNum === me,
    };
  }

  async function postDoc(db, id) {
    const d = await db.doc(`posts/${id}`).get();
    if (!d.exists) throw new HttpError(404, 'not_found');
    return d.data();
  }
  async function onePost(db, id, me) {
    const p = await postDoc(db, id);
    return present(p, await countsFor(db, [p.id], me), me, await authorsFor(db, [p.authorNum]));
  }

  async function listPosts(db, { sort, region, category, saved, mine }, me) {
    let q = db.collection('posts');
    if (region) q = q.where('region', '==', region);
    if (category) q = q.where('category', '==', category);
    if (mine) q = q.where('authorNum', '==', me);
    let posts = (await q.orderBy('created', 'desc').limit(sort === 'popular' ? 1000 : 300).get()).docs.map((d) => d.data());
    const counts = await countsFor(db, posts.map((p) => p.id), me);
    if (saved) posts = posts.filter((p) => counts.saved.has(p.id));
    const authors = await authorsFor(db, posts.map((p) => p.authorNum));
    let out = posts.map((p) => present(p, counts, me, authors));
    if (sort === 'popular') out.sort((a, b) => b.likes * 2 + b.comments - (a.likes * 2 + a.comments) || (a.created < b.created ? 1 : -1));
    return out.slice(0, 100);
  }

  async function removeAll(db, collection, field, value) {
    for (const d of (await db.collection(collection).where(field, '==', value).limit(1000).get()).docs) await db.doc(`${collection}/${d.id}`).delete();
  }

  // ---------------------------------------------------------------------
  // Routes, as on the server

  const routes = [
    ['POST', /^\/api\/auth\/signup$/, async (b) => {
      const { db, viewer } = await need();
      const name = text(b.name, LIMITS.name, 'name');
      if (!/^[\p{L}\p{N}_]+$/u.test(name)) throw bad('name');
      const password = checkNewPassword(b.password);
      // One community name per Claude account: say which, so the person can
      // sign in with it (the sign-in kept on a phone can be cleared, and the
      // account with it forgotten).
      const own = await db.doc(`members/${viewer}`).get();
      if (own.exists) throw new HttpError(409, 'one_account', { name: own.data().name });
      if (!(await db.collection('members').where('nameKey', '==', name.toLowerCase()).limit(1).get()).empty) throw new HttpError(409, 'name_taken');
      const num = newId();
      const { salt, hash } = await hashPassword(password);
      const recoveryCode = newRecoveryCode();
      const recovery = await hashPassword(normalizeCode(recoveryCode));
      const { token, tokens } = await issueToken({});
      await db.doc(secretPath(viewer)).set({ salt, hash, recoverySalt: recovery.salt, recoveryHash: recovery.hash, tokens });
      await db.doc(`members/${viewer}`).set({ num, name, nameKey: name.toLowerCase(), created: now() });
      return [201, { token, user: { id: num, name }, recoveryCode }];
    }],
    ['POST', /^\/api\/auth\/login$/, async (b) => {
      const { db, viewer } = await need();
      const name = typeof b.name === 'string' ? b.name.trim().toLowerCase() : '';
      const [member, secret] = await Promise.all([db.doc(`members/${viewer}`).get(), db.doc(secretPath(viewer)).get()]);
      const m = member.exists ? member.data() : null, s = secret.exists ? secret.data() : null;
      if (!m || !s || m.nameKey !== name || !(await checkPassword(String(b.password ?? ''), s.salt, s.hash))) throw new HttpError(401, 'bad_login');
      const { token, tokens } = await issueToken(s);
      await db.doc(secretPath(viewer)).update({ tokens });
      return [200, { token, user: { id: m.num, name: m.name } }];
    }],
    ['POST', /^\/api\/auth\/reset$/, async (b) => {
      const { db, viewer } = await need();
      const failed = checkResetAllowed();
      const password = checkNewPassword(b.password);
      const name = typeof b.name === 'string' ? b.name.trim().toLowerCase() : '';
      const [member, secret] = await Promise.all([db.doc(`members/${viewer}`).get(), db.doc(secretPath(viewer)).get()]);
      const m = member.exists ? member.data() : null, s = secret.exists ? secret.data() : null;
      const ok = m && s && m.nameKey === name && s.recoveryHash && (await checkPassword(normalizeCode(b.recoveryCode), s.recoverySalt, s.recoveryHash));
      if (!ok) {
        failed();
        throw new HttpError(401, 'bad_recovery');
      }
      const { salt, hash } = await hashPassword(password);
      const recoveryCode = newRecoveryCode();
      const recovery = await hashPassword(normalizeCode(recoveryCode));
      // Every other sign-in ends.
      const { token, tokens } = await issueToken({});
      await db.doc(secretPath(viewer)).set({ salt, hash, recoverySalt: recovery.salt, recoveryHash: recovery.hash, tokens });
      return [200, { token, user: { id: m.num, name: m.name }, recoveryCode }];
    }],
    ['POST', /^\/api\/auth\/recovery-code$/, async (b, auth) => {
      await requireUser(auth);
      const { db, viewer } = await need();
      const s = (await db.doc(secretPath(viewer)).get()).data();
      if (!(await checkPassword(String(b.password ?? ''), s.salt, s.hash))) throw new HttpError(401, 'bad_password');
      const recoveryCode = newRecoveryCode();
      const recovery = await hashPassword(normalizeCode(recoveryCode));
      await db.doc(secretPath(viewer)).update({ recoverySalt: recovery.salt, recoveryHash: recovery.hash });
      return [200, { recoveryCode }];
    }],
    ['POST', /^\/api\/auth\/logout$/, async (_b, auth) => {
      const u = await requireUser(auth);
      const { db, viewer } = await need();
      const s = (await db.doc(secretPath(viewer)).get()).data();
      const gone = await sha256(u.token);
      await db.doc(secretPath(viewer)).update({ tokens: (s.tokens ?? []).filter((t) => t !== gone) });
      return [200, { ok: true }];
    }],
    ['GET', /^\/api\/me$/, async (_b, auth) => {
      const u = await requireUser(auth);
      return [200, { user: { id: u.num, name: u.name } }];
    }],
    // No email from a page: password resets by email need the app's server.
    // Said so, never pretended; the recovery code still works here.
    ['GET', /^\/api\/auth\/email$/, async (_b, auth) => {
      await requireUser(auth);
      return [200, { email: null, emailAvailable: false }];
    }],
    ['POST', /^\/api\/auth\/(email|email\/verify|forgot|forgot\/verify|forgot\/reset)$/, async () => {
      throw new HttpError(503, 'email_not_configured');
    }],
    ['GET', /^\/api\/profile$/, async (_b, auth) => [200, { profile: publicProfile(await requireUser(auth)) }]],
    ['PUT', /^\/api\/profile$/, async (b, auth) => {
      const u = await requireUser(auth);
      const { db, viewer } = await need();
      const nickname = 'nickname' in b ? cleanNickname(b.nickname) : u.nickname ?? '';
      const bio = 'bio' in b ? cleanBio(b.bio) : u.bio ?? '';
      const key = nickname ? nickname.toLowerCase() : null;
      if (key && key !== u.nameKey) {
        const [byNick, byName] = await Promise.all([
          db.collection('members').where('nicknameKey', '==', key).limit(2).get(),
          db.collection('members').where('nameKey', '==', key).limit(2).get(),
        ]);
        if (key === GONE_AUTHOR || [...byNick.docs, ...byName.docs].some((d) => d.data().num !== u.num)) throw new HttpError(409, 'nickname_taken');
      }
      await db.doc(`members/${viewer}`).update({ nickname: nickname || null, nicknameKey: key, bio });
      return [200, { profile: publicProfile((await db.doc(`members/${viewer}`).get()).data()) }];
    }],
    // The photo in the artifact's asset store: only a viewer who may upload
    // (as for posts) can set one; replacing tries to delete the old one.
    ['PUT', /^\/api\/profile\/avatar$/, async (b, auth) => {
      const u = await requireUser(auth);
      const { db, assets, viewer } = await need();
      if (typeof b.image !== 'string' || !b.image) throw bad('image');
      let jpeg;
      try {
        jpeg = stripJpegMetadata(Uint8Array.from(atob(b.image), (ch) => ch.charCodeAt(0)));
      } catch {
        throw bad('image');
      }
      if (jpeg.size > PROFILE.avatarBytes) throw new HttpError(413, 'too_large');
      if (!assets) throw new HttpError(403, 'read_only');
      const id = (await assets.upload(jpeg, { type: 'image/jpeg' })).id;
      await db.doc(`members/${viewer}`).update({ avatar: id });
      if (u.avatar) await assets.delete(u.avatar).catch(() => {});
      return [200, { profile: publicProfile((await db.doc(`members/${viewer}`).get()).data()) }];
    }],
    ['DELETE', /^\/api\/profile\/avatar$/, async (_b, auth) => {
      const u = await requireUser(auth);
      const { db, assets, viewer } = await need();
      await db.doc(`members/${viewer}`).update({ avatar: null });
      if (u.avatar) await assets?.delete(u.avatar).catch(() => {});
      return [200, { profile: publicProfile((await db.doc(`members/${viewer}`).get()).data()) }];
    }],
    ['GET', /^\/api\/users\/(\d+)\/profile$/, async (_b, _auth, m) => {
      const { db } = await need();
      const found = (await db.collection('members').where('num', '==', Number(m[1])).limit(1).get()).docs[0];
      if (!found) throw new HttpError(404, 'not_found');
      return [200, { profile: publicProfile(found.data()) }];
    }],
    // Leaving, as on the server: with the password; this member's comments,
    // likes, saves and untouched posts go, posts others reacted to stay under
    // the gone author, then the member and its secret (password, recovery
    // code, sign-ins). The store has no transactions: the account goes last,
    // so a failure part-way leaves it signed in to try again, and says some
    // things may already be gone. A photo the page may not delete (only the
    // artifact's owner can) is counted, never said to be gone.
    ['POST', /^\/api\/account\/delete$/, async (b, auth) => {
      const u = await requireUser(auth);
      const { db, assets, viewer } = await need();
      const failed = checkLeaveAllowed();
      const s = (await db.doc(secretPath(viewer)).get()).data();
      if (!(await checkPassword(String(b.password ?? ''), s.salt, s.hash))) {
        failed();
        throw new HttpError(401, 'bad_password');
      }
      let postsDeleted = 0, postsKept = 0, photosLeft = 0;
      try {
        const mine = (await db.collection('posts').where('authorNum', '==', u.num).limit(1000).get()).docs.map((d) => d.data());
        for (const p of mine) {
          const [c, l, sv] = await Promise.all(['comments', 'likes', 'saves'].map((n) => db.collection(n).where('post', '==', p.id).limit(1000).get()));
          const others = [...c.docs.map((d) => d.data().authorNum), ...[...l.docs, ...sv.docs].map((d) => d.data().member)].some((who) => who !== u.num);
          if (others) {
            await db.doc(`posts/${p.id}`).update({ author: GONE_AUTHOR, authorNum: 0 });
            postsKept++;
          } else {
            await db.doc(`posts/${p.id}`).delete();
            for (const n of ['likes', 'saves', 'comments', 'views']) await removeAll(db, n, 'post', p.id);
            try {
              if (!assets) throw new Error('no assets');
              await assets.delete(p.image);
            } catch {
              photosLeft++;
            }
            postsDeleted++;
          }
        }
        if (u.avatar) {
          try {
            if (!assets) throw new Error('no assets');
            await assets.delete(u.avatar);
          } catch {
            photosLeft++;
          }
        }
        await removeAll(db, 'comments', 'authorNum', u.num);
        await removeAll(db, 'likes', 'member', u.num);
        await removeAll(db, 'saves', 'member', u.num);
        await db.doc(secretPath(viewer)).delete();
        await db.doc(`members/${viewer}`).delete();
      } catch {
        throw new HttpError(500, 'delete_incomplete');
      }
      return [200, { ok: true, postsDeleted, postsKept, photosLeft }];
    }],
    ['GET', /^\/api\/regions$/, async () => [200, { regions: REGIONS }]],
    ['GET', /^\/api\/posts$/, async (_b, auth, _m, url) => {
      const { db } = await need();
      const me = (await current(auth))?.num ?? 0;
      const saved = url.searchParams.get('saved') === '1', mine = url.searchParams.get('mine') === '1';
      if ((saved || mine) && !me) throw new HttpError(401, 'login_required');
      const region = url.searchParams.get('region') || null;
      if (region && !REGIONS.includes(region)) throw bad('region');
      const category = url.searchParams.get('category') || null;
      if (category && !CATEGORIES.includes(category)) throw bad('category');
      return [200, { posts: await listPosts(db, { sort: url.searchParams.get('sort'), region, category, saved, mine }, me) }];
    }],
    ['POST', /^\/api\/posts$/, async (b, auth) => {
      const u = await requireUser(auth);
      const { db, assets } = await need();
      const postText = text(b.text ?? '', LIMITS.text, 'text');
      const body = text(b.body ?? '', LIMITS.body, 'body');
      if (!postText && !body) throw bad('content');
      const category = b.category == null || b.category === '' ? 'free' : String(b.category);
      if (!CATEGORIES.includes(category)) throw bad('category');
      const meaning = text(b.meaning ?? '', LIMITS.meaning, 'meaning');
      const region = b.region == null || b.region === '' ? null : String(b.region);
      if (region && !REGIONS.includes(region)) throw bad('region');
      if (typeof b.image !== 'string') throw bad('image');
      let jpeg;
      try {
        jpeg = stripJpegMetadata(Uint8Array.from(atob(b.image), (ch) => ch.charCodeAt(0)));
      } catch {
        throw bad('image');
      }
      if (jpeg.size > LIMITS.imageBytes) throw new HttpError(413, 'too_large');
      if (!assets) throw new HttpError(403, 'read_only');
      const image = (await assets.upload(jpeg, { type: 'image/jpeg' })).id;
      const id = newId();
      await db.doc(`posts/${id}`).set({ id, category, body, text: postText, meaning, region, image, created: now(), author: u.name, authorNum: u.num });
      return [201, { post: await onePost(db, id, u.num) }];
    }],
    ['GET', /^\/api\/posts\/(\d+)$/, async (_b, auth, m) => {
      const { db } = await need();
      return [200, { post: await onePost(db, Number(m[1]), (await current(auth))?.num ?? 0) }];
    }],
    // The post was opened. Each Claude account counts once per post: the
    // store has no safe counter, so a view is a row of its own.
    ['POST', /^\/api\/posts\/(\d+)\/view$/, async (_b, auth, m) => {
      const { db, viewer } = await need();
      const p = await postDoc(db, Number(m[1]));
      // A viewer who may only read leaves no trace; the post still opens.
      await db.doc(`views/${p.id}_${viewer}`).set({ post: p.id }).catch(() => {});
      return [200, { post: await onePost(db, p.id, (await current(auth))?.num ?? 0) }];
    }],
    ['DELETE', /^\/api\/posts\/(\d+)$/, async (_b, auth, m) => {
      const u = await requireUser(auth);
      const { db, assets } = await need();
      const p = await postDoc(db, Number(m[1]));
      if (p.authorNum !== u.num) throw new HttpError(403, 'not_yours');
      await db.doc(`posts/${p.id}`).delete();
      for (const c of ['likes', 'saves', 'comments', 'views']) await removeAll(db, c, 'post', p.id);
      await assets?.delete(p.image).catch(() => {});
      return [200, { ok: true }];
    }],
    ['PUT', /^\/api\/posts\/(\d+)\/(like|save)$/, async (_b, auth, m) => {
      const u = await requireUser(auth);
      const { db } = await need();
      const p = await postDoc(db, Number(m[1]));
      const collection = m[2] === 'like' ? 'likes' : 'saves';
      await db.doc(`${collection}/${p.id}_${u.num}`).set({ post: p.id, member: u.num });
      return [200, { post: await onePost(db, p.id, u.num) }];
    }],
    ['DELETE', /^\/api\/posts\/(\d+)\/(like|save)$/, async (_b, auth, m) => {
      const u = await requireUser(auth);
      const { db } = await need();
      const p = await postDoc(db, Number(m[1]));
      await db.doc(`${m[2] === 'like' ? 'likes' : 'saves'}/${p.id}_${u.num}`).delete();
      return [200, { post: await onePost(db, p.id, u.num) }];
    }],
    ['GET', /^\/api\/posts\/(\d+)\/comments$/, async (_b, auth, m) => {
      const { db } = await need();
      const me = (await current(auth))?.num ?? 0;
      const p = await postDoc(db, Number(m[1]));
      const list = (await db.collection('comments').where('post', '==', p.id).orderBy('created').limit(1000).get()).docs.map((d) => d.data());
      const authors = await authorsFor(db, list.map((c) => c.authorNum));
      return [200, { comments: list.map((c) => ({ id: c.id, body: c.body, created: c.created, author: authors.get(c.authorNum)?.name ?? c.author, authorAvatar: authors.get(c.authorNum)?.avatar ?? null, mine: me !== 0 && c.authorNum === me })) }];
    }],
    ['POST', /^\/api\/posts\/(\d+)\/comments$/, async (b, auth, m) => {
      const u = await requireUser(auth);
      const { db } = await need();
      const p = await postDoc(db, Number(m[1]));
      const body = text(b.body, LIMITS.comment, 'body');
      const id = newId(), created = now();
      await db.doc(`comments/${id}`).set({ id, post: p.id, body, created, author: u.name, authorNum: u.num });
      return [201, { comment: { id, body, created, author: u.nickname ?? u.name, authorAvatar: avatarUrl(u.avatar), mine: true } }];
    }],
    ['DELETE', /^\/api\/comments\/(\d+)$/, async (_b, auth, m) => {
      const u = await requireUser(auth);
      const { db } = await need();
      const c = await db.doc(`comments/${Number(m[1])}`).get();
      if (!c.exists) throw new HttpError(404, 'not_found');
      if (c.data().authorNum !== u.num) throw new HttpError(403, 'not_yours');
      await db.doc(`comments/${c.id}`).delete();
      return [200, { ok: true }];
    }],
  ];

  async function handle(method, href, auth, body) {
    const url = new URL(href, location.href);
    try {
      for (const [m, re, fn] of routes) {
        const match = re.exec(url.pathname);
        if (match && m === method) {
          let b = {};
          if (body) {
            try {
              b = JSON.parse(body);
            } catch {
              throw bad('bad_json');
            }
          }
          const [status, out] = await fn(b, auth, match, url);
          return { status, body: JSON.stringify(out) };
        }
      }
      throw new HttpError(404, 'not_found');
    } catch (e) {
      if (e instanceof HttpError) return { status: e.status, body: JSON.stringify({ error: e.code, ...e.extra }) };
      // The store's own refusals: a viewer who may only read, a full store.
      const code = e?.code === 'invalid_argument' || e?.code === 'not_granted' ? 'read_only'
        : e?.code === 'quota_exceeded' || e?.code === 'quota_or_state' ? 'quota'
        : 'server_error';
      console.error('Community:', e);
      return { status: code === 'server_error' ? 500 : 403, body: JSON.stringify({ error: code }) };
    }
  }

  window.signoCommunity = { request: (method, url, auth, body) => handle(method, url, auth, body) };
})();
