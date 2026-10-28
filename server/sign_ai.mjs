// Sign analysis with Gemini: the app sends the part of a photo the learner
// dragged out; Gemini reads the sign in it (its text, reading, meaning, the
// kind of sign, a learner's note) or says why it can't. The server checks
// the answer and builds the quiz from what was read, never from a guess.
//
// The API key lives only here, in the environment:
//   GEMINI_API_KEY   required to turn analysis on
//   GEMINI_MODEL     optional, default gemini-3.8-flash
//   GEMINI_BASE_URL  optional, default https://generativelanguage.googleapis.com/v1beta
//   GEMINI_TIMEOUT_MS optional, default 15000 (the main model; then the fallback)
//   GEMINI_FALLBACK_MODEL optional, default gemini-3.5-flash-lite, 'none' for no fallback:
//                    answers when the main model is slow or busy, and for 5 minutes after
//   GEMINI_FALLBACK_TIMEOUT_MS optional, default 20000
//   GEMINI_THINKING_LEVEL optional, default low (reading one sign needs little
//                    reasoning; higher levels are slower and cost more)
//   GEMINI_MAX_OUTPUT_TOKENS optional, default 2048 (a reading is a few hundred;
//                    the cap stops a runaway answer and bounds its cost)
//   GEMINI_DIAGNOSTICS optional, 1 to log how each answer was shaped (its
//                    finish reason, sizes, which check it failed), never
//                    what it says
// The key is never logged and never sent anywhere but Gemini (in a header).

/** Why a reading was not given. */
export const PROBLEMS = ['blurry', 'too_small', 'no_text', 'not_a_sign'];

/** An error the app is told about, by code. */
export class AiError extends Error {
  constructor(status, code, message) {
    super(message);
    this.status = status;
    this.code = code;
  }
}

/** Languages the explanation can be written in (the app's languages). */
const LANGUAGES = { en: 'English', ja: 'Japanese', zh: 'Simplified Chinese', vi: 'Vietnamese', ko: 'Korean' };

/** Below this sureness the reading is not given (no made-up answers). */
export const MIN_CONFIDENCE = 0.6;

/** The answer's fields, in the order asked. */
const FIELDS = ['status', 'confidence', 'text', 'reading', 'hangul', 'meaning', 'signType', 'name', 'knownPlace', 'placeType', 'offerings', 'explanation', 'distractors'];

const SCHEMA = {
  type: 'OBJECT',
  properties: {
    status: { type: 'STRING', enum: ['ok', ...PROBLEMS] },
    confidence: { type: 'NUMBER', minimum: 0, maximum: 1 },
    text: { type: 'STRING' },
    reading: { type: 'STRING' },
    meaning: { type: 'STRING' },
    signType: { type: 'STRING' },
    explanation: { type: 'STRING' },
    name: { type: 'STRING' },
    hangul: { type: 'STRING' },
    knownPlace: { type: 'BOOLEAN' },
    placeType: { type: 'STRING' },
    // maxItems, minimum and maximum are enforced by the API; string lengths
    // are not (maxLength is ignored), so the prompt asks and checkReading cuts.
    offerings: { type: 'ARRAY', items: { type: 'STRING' }, maxItems: 4 },
    distractors: { type: 'ARRAY', items: { type: 'STRING' }, maxItems: 3 },
  },
  // Every field, each on its own (empty when it doesn't apply), so nothing is
  // left out or folded into another field; in this order.
  required: FIELDS,
  propertyOrdering: FIELDS,
};

/** The longest sign text and meaning taken as a reading; longer is not one. */
export const MAX_TEXT = 60;
export const MAX_MEANING = 120;

function prompt(lang, explainLang = lang) {
  const language = LANGUAGES[lang] ?? 'English';
  const notes = LANGUAGES[explainLang] ?? language;
  return [
    'You help learners of Korean read real street signs. The image is the part of a photo the learner selected.',
    'First decide whether the text in it can be read with certainty. Never guess and never invent text.',
    'status:',
    '- "blurry": the image is too blurred or shaky to read the letters for sure.',
    '- "too_small": the letters are too small or cut off to read for sure.',
    '- "not_a_sign": there is no sign or written text in the image (a face, a car, a plain wall).',
    '- "no_text": there is a sign but no readable text in the selection.',
    '- "ok": the text can be read with certainty.',
    'confidence: 0 to 1, how sure you are of every letter of "text".',
    'Give every field below, each in its own field. Never put one field\'s content into another. When status is not "ok", or a field does not apply, give an empty string ("") or an empty list ([]).',
    'When status is "ok":',
    `- text: only the letters read on the sign, as written, in its own script (Hangul, or Latin letters for a sign like "ILLIYOON"); at most ${MAX_TEXT} characters. No reading, meaning, explanation or other words in it.`,
    '- reading: its romanization (Revised Romanization of Korean) when the text is Korean; empty otherwise.',
    '- hangul: only when the text is not in Hangul (an English brand name, say): how it is written and said in Korean, in Hangul (e.g. ILLIYOON → 일리윤), and only if you are sure; empty otherwise.',
    '- name: the shop or brand name the sign shows, as written; empty when the sign names no shop or brand (a warning, a direction).',
    '- knownPlace: true only if you recognize this very brand or shop for certain; false if you are not sure.',
    `- placeType: what kind of shop or brand it is, in ${notes} (e.g. cosmetics brand, pharmacy, cafe), only when knownPlace is true or the sign itself says it; empty otherwise.`,
    `- offerings: only when knownPlace is true, up to four of its main products or services, in ${notes}, each a few words; empty when you are not sure. Never invent them.`,
    `- meaning: what the text means, in ${language}, a few words. Always given when status is "ok".`,
    `- signType: the kind of sign in ${notes}, one or two words (e.g. shop name, warning, direction, menu, opening hours).`,
    `- explanation: one or two sentences in ${notes} a learner needs: what the words mean and when the sign is seen.`,
    `- distractors: three wrong but plausible meanings in ${language}, different from the meaning and from each other.`,
    'Keep the whole answer short: each field a few words, the explanation at most 200 characters. Never repeat words, add padding or extra fields.',
  ].join('\n');
}

/**
 * What Gemini said, checked: a reading (status ok, the text, its meaning and
 * a quiz whose answer is that meaning) or the problem. Low sureness or a
 * missing text or meaning is "no_text": nothing is made up.
 */
export function checkReading(raw) {
  let r;
  try {
    r = typeof raw === 'string' ? JSON.parse(raw) : raw;
  } catch {
    throw new AiError(502, 'ai_failed', 'The answer was not JSON');
  }
  if (!r || typeof r !== 'object' || Array.isArray(r)) throw new AiError(502, 'ai_failed', 'Empty answer');
  const str = (v, max) => (typeof v === 'string' ? v.trim().slice(0, max) : '');
  const status = PROBLEMS.includes(r.status) ? r.status : r.status === 'ok' ? 'ok' : 'no_text';
  // Not readable for sure (Gemini's word, or not sure enough): no reading.
  if (status !== 'ok') return { status };
  const confidence = Number(r.confidence);
  if (!(confidence >= MIN_CONFIDENCE)) return { status: 'no_text' };
  // Read, but not given as a reading should be: the text or its meaning
  // missing, or something else folded into them. Not shown, never patched up.
  const rawText = typeof r.text === 'string' ? r.text.trim() : '';
  const rawMeaning = typeof r.meaning === 'string' ? r.meaning.trim() : '';
  if (!rawText || !rawMeaning) throw new AiError(502, 'ai_malformed', `The answer left out ${!rawText ? 'the text' : 'its meaning'}`);
  if (rawText.length > MAX_TEXT || rawMeaning.length > MAX_MEANING) {
    throw new AiError(502, 'ai_malformed', `The answer's ${rawText.length > MAX_TEXT ? 'text' : 'meaning'} was too long to be a sign's (${Math.max(rawText.length, rawMeaning.length)} characters)`);
  }
  const text = rawText, meaning = rawMeaning;
  const distractors = [...new Set((Array.isArray(r.distractors) ? r.distractors : []).map((d) => str(d, 120)))]
    .filter((d) => d && d.toLowerCase() !== meaning.toLowerCase())
    .slice(0, 3);
  const choices = shuffle([meaning, ...distractors]);
  return {
    status: 'ok',
    confidence: Math.round(confidence * 100) / 100,
    text,
    reading: str(r.reading, 120),
    meaning,
    signType: str(r.signType, 40),
    explanation: str(r.explanation, 400),
    // About the shop or brand: only what was read or is known for sure.
    name: str(r.name, 80),
    // A Hangul spelling only for text that is not Hangul already.
    hangul: /[가-힣]/.test(text) ? '' : [str(r.hangul, 80)].filter((h) => /^[가-힣\s·-]+$/.test(h))[0] ?? '',
    knownPlace: r.knownPlace === true,
    placeType: str(r.placeType, 60),
    // Products or services only for a brand or shop known for certain.
    offerings: r.knownPlace === true && Array.isArray(r.offerings) ? [...new Set(r.offerings.map((o) => str(o, 60)))].filter(Boolean).slice(0, 4) : [],
    // The quiz: what the text read means; the answer is always that meaning.
    quiz: { text, answer: meaning, choices },
  };
}

function shuffle(a) {
  const out = [...a];
  for (let i = out.length - 1; i > 0; i--) {
    const j = Math.floor(Math.random() * (i + 1));
    [out[i], out[j]] = [out[j], out[i]];
  }
  return out;
}

/** Finish reasons that mean Gemini held the answer back (safety and the like). */
const BLOCKED = new Set(['SAFETY', 'RECITATION', 'BLOCKLIST', 'PROHIBITED_CONTENT', 'SPII', 'IMAGE_SAFETY', 'IMAGE_PROHIBITED_CONTENT', 'IMAGE_RECITATION']);

/** A Gemini enum value as given, or "other": codes only, never free text. */
const code = (v) => (typeof v === 'string' && /^[A-Z_]{1,40}$/.test(v) ? v : v == null ? 'none' : 'other');

/**
 * How an answer was shaped, for the diagnostics log: finish and block
 * reasons, sizes, whether it parsed, the status and sureness given, what was
 * missing and which check turned it down. Numbers, codes and the schema's own
 * field names only: never the text of the answer or any field.
 */
export function describeAnswer(body, text) {
  const c = body?.candidates?.[0];
  const parts = [
    `finish ${code(c?.finishReason)}`,
    `block ${code(body?.promptFeedback?.blockReason)}`,
    `candidates ${body?.candidates?.length ?? 0}`,
    `parts ${c?.content?.parts?.length ?? 0}`,
  ];
  if (typeof text !== 'string' || !text) return [...parts, 'chars 0', 'verdict empty'].join(', ');
  const spaces = (text.match(/\s/g) ?? []).length;
  parts.push(`chars ${text.length}`, `whitespace ${Math.round((spaces / text.length) * 100)}%`);
  let r;
  try {
    r = JSON.parse(text);
  } catch {
    return [...parts, 'json error', 'verdict not_json'].join(', ');
  }
  if (!r || typeof r !== 'object' || Array.isArray(r)) return [...parts, 'json not an object', 'verdict not_json'].join(', ');
  const status = ['ok', ...PROBLEMS].includes(r.status) ? r.status : 'other';
  const confidence = Number(r.confidence);
  const sizes = Object.keys(SCHEMA.properties)
    .filter((k) => k in r && k !== 'status' && k !== 'confidence' && k !== 'knownPlace')
    .map((k) => (Array.isArray(r[k]) ? `${k} ${r[k].length} items/${r[k].join('').length} chars` : `${k} ${String(r[k]).length}`));
  const extra = Object.keys(r).filter((k) => !(k in SCHEMA.properties)).length;
  const missing = ['text', 'meaning'].filter((k) => typeof r[k] !== 'string' || !r[k].trim());
  const verdict =
    status !== 'ok'
      ? `status_${status}`
      : !(confidence >= MIN_CONFIDENCE)
        ? 'low_confidence'
        : missing.length
          ? 'missing_field'
          : r.text.trim().length > MAX_TEXT || r.meaning.trim().length > MAX_MEANING
            ? 'too_long'
            : 'ok';
  parts.push(
    'json ok',
    `status ${status}`,
    `confidence ${Number.isFinite(confidence) ? Math.round(confidence * 100) / 100 : 'none'}`,
    `missing ${missing.join('+') || 'none'}`,
    `sizes [${sizes.join('; ')}]`,
    `unknown keys ${extra}`,
    `verdict ${verdict}`,
  );
  return parts.join(', ');
}

/** Gemini's own words on a failed call (a wrong model name, say), short. */
async function geminiError(res) {
  const body = await res.json().catch(() => null);
  const message = typeof body?.error?.message === 'string' ? body.error.message : '';
  return message ? `: ${message.slice(0, 200)}` : '';
}

/**
 * The analyzer, from the environment (or [options] in tests). Null when no
 * key is set: analysis is off and the app uses its own readers.
 */
export function createSignAi({
  apiKey = process.env.GEMINI_API_KEY,
  model = process.env.GEMINI_MODEL || 'gemini-3.8-flash',
  baseUrl = process.env.GEMINI_BASE_URL || 'https://generativelanguage.googleapis.com/v1beta',
  timeoutMs = Number(process.env.GEMINI_TIMEOUT_MS) || 15000,
  // A quicker model that answers when the main one is slow or busy; 'none' turns it off.
  fallbackModel = process.env.GEMINI_FALLBACK_MODEL === 'none' ? null : process.env.GEMINI_FALLBACK_MODEL || 'gemini-3.5-flash-lite',
  fallbackTimeoutMs = Number(process.env.GEMINI_FALLBACK_TIMEOUT_MS) || 20000,
  // How long the main model is skipped after it was slow or busy.
  cooldownMs = 5 * 60 * 1000,
  thinkingLevel = process.env.GEMINI_THINKING_LEVEL || 'low',
  maxOutputTokens = Number(process.env.GEMINI_MAX_OUTPUT_TOKENS) || 2048,
  diagnostics = process.env.GEMINI_DIAGNOSTICS === '1',
  log = console.log,
  fetchImpl = fetch,
  perMinute = 20,
} = {}) {
  if (!apiKey) return null;
  if (fallbackModel === model) fallbackModel = null;
  // Until when the main model is passed over (it was slow or busy).
  let mainDownUntil = 0;
  // A few readings a minute per address, so one client can't use up the quota.
  const recent = new Map();
  function allow(who) {
    const now = Date.now();
    const times = (recent.get(who) ?? []).filter((t) => now - t < 60000);
    if (times.length >= perMinute) {
      recent.set(who, times);
      return false;
    }
    times.push(now);
    recent.set(who, times);
    return true;
  }

  return {
    model,
    thinkingLevel,
    fallbackModel,
    /** Reads [jpegBase64] (the selection): the meaning in [lang], notes in [explainLang]. */
    async analyze(jpegBase64, lang, who = '', explainLang = lang) {
      if (!allow(who)) throw new AiError(429, 'ai_rate_limited', 'Too many analyses; wait a minute');
      // The main model, unless it was slow or busy a moment ago; then (or
      // when it is slow or busy now) the quick one, so no one waits long.
      const skipMain = fallbackModel && Date.now() < mainDownUntil;
      const tries = skipMain ? [[fallbackModel, fallbackTimeoutMs]] : [[model, timeoutMs], ...(fallbackModel ? [[fallbackModel, fallbackTimeoutMs]] : [])];
      for (let i = 0; i < tries.length; i++) {
        const [name, limit] = tries[i];
        const start = Date.now();
        try {
          const answer = await ask(name, limit, jpegBase64, lang, explainLang);
          return { ...answer, model: name, geminiMs: Date.now() - start, fellBack: name !== model };
        } catch (e) {
          const passing = e instanceof AiError && ['ai_timeout', 'ai_busy', 'ai_rate_limited'].includes(e.code);
          if (name === model && passing && i < tries.length - 1) {
            mainDownUntil = Date.now() + cooldownMs;
            log(`[analyze-sign] Gemini ${name} ${e.code} after ${Date.now() - start} ms; using ${fallbackModel} for ${Math.round(cooldownMs / 60000)} min`);
            continue;
          }
          throw e;
        }
      }
      throw new AiError(502, 'ai_failed', 'No model answered');
    },
  };

  /** One call to [name], given [limit] ms. */
  async function ask(name, limit, jpegBase64, lang, explainLang) {
    const abort = new AbortController();
    const timer = setTimeout(() => abort.abort(), limit);
    let res;
    try {
      res = await fetchImpl(`${baseUrl}/models/${encodeURIComponent(name)}:generateContent`, {
        method: 'POST',
        // The key in a header, never in the URL (which ends up in logs).
        headers: { 'Content-Type': 'application/json', 'x-goog-api-key': apiKey },
        body: JSON.stringify({
          contents: [{ role: 'user', parts: [{ text: prompt(lang, explainLang) }, { inline_data: { mime_type: 'image/jpeg', data: jpegBase64 } }] }],
          // Gemini 3 models are meant to run at their default temperature
          // (1.0; lower can make them loop); the schema and the prompt keep
          // the answer to what is read. Little thinking: one sign, quickly.
          // The output cap counts thinking too; a reading needs far less.
          generationConfig: { responseMimeType: 'application/json', responseSchema: SCHEMA, thinkingConfig: { thinkingLevel }, maxOutputTokens },
        }),
        signal: abort.signal,
      });
    } catch (e) {
      if (abort.signal.aborted) throw new AiError(504, 'ai_timeout', 'Gemini took too long');
      throw new AiError(502, 'ai_failed', `Gemini could not be reached: ${e.message}`);
    } finally {
      clearTimeout(timer);
    }
    if (res.status === 429) throw new AiError(429, 'ai_rate_limited', 'Gemini usage limit reached');
    // Overloaded for now ("high demand"): busy, to try again later.
    if (res.status === 503) throw new AiError(503, 'ai_busy', `Gemini is busy (HTTP 503)${await geminiError(res)}`);
    // A key that is set but refused is a failure to show, not "no analysis".
    if (res.status === 401 || res.status === 403) throw new AiError(502, 'ai_key_refused', `The Gemini key was refused (HTTP ${res.status})`);
    if (!res.ok) throw new AiError(502, 'ai_failed', `Gemini answered ${res.status}${await geminiError(res)}`);
    const body = await res.json().catch(() => null);
    const candidate = body?.candidates?.[0];
    const text = candidate?.content?.parts?.find((p) => typeof p.text === 'string' && !p.thought)?.text;
    if (diagnostics) log(`[analyze-sign diag] ${describeAnswer(body, text)}`);
    // Token counts for the log (what the call cost); not sent to the app.
    const u = body?.usageMetadata;
    const usage = u ? { input: u.promptTokenCount ?? 0, output: u.candidatesTokenCount ?? 0, thinking: u.thoughtsTokenCount ?? 0 } : null;
    // An answer held back or cut short is a failure, not "no text there".
    const blockReason = body?.promptFeedback?.blockReason;
    if (blockReason) throw new AiError(502, 'ai_blocked', `Gemini blocked the request (${code(blockReason)})`);
    const finish = candidate?.finishReason;
    if (BLOCKED.has(finish)) throw new AiError(502, 'ai_blocked', `Gemini held the answer back (${finish})`);
    if (finish === 'MAX_TOKENS') throw new AiError(502, 'ai_incomplete', `The answer was cut off at ${maxOutputTokens} output tokens (MAX_TOKENS)`);
    if (finish && finish !== 'STOP' && finish !== 'FINISH_REASON_UNSPECIFIED') {
      throw new AiError(502, 'ai_incomplete', `Gemini stopped early (${code(finish)})`);
    }
    if (!text) throw new AiError(502, 'ai_incomplete', 'Gemini gave an empty answer');
    return { ...checkReading(text), usage };
  }
}
