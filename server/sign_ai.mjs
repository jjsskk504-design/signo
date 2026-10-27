// Sign analysis with Gemini: the app sends the part of a photo the learner
// dragged out; Gemini reads the sign in it (its text, reading, meaning, the
// kind of sign, a learner's note) or says why it can't. The server checks
// the answer and builds the quiz from what was read, never from a guess.
//
// The API key lives only here, in the environment:
//   GEMINI_API_KEY   required to turn analysis on
//   GEMINI_MODEL     optional, default gemini-3.8-flash
//   GEMINI_BASE_URL  optional, default https://generativelanguage.googleapis.com/v1beta
//   GEMINI_TIMEOUT_MS optional, default 90000 (a thinking model can take a while)
//   GEMINI_THINKING_LEVEL optional, default low (reading one sign needs little
//                    reasoning; higher levels are slower and cost more)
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

const SCHEMA = {
  type: 'OBJECT',
  properties: {
    status: { type: 'STRING', enum: ['ok', ...PROBLEMS] },
    confidence: { type: 'NUMBER' },
    text: { type: 'STRING' },
    reading: { type: 'STRING' },
    meaning: { type: 'STRING' },
    signType: { type: 'STRING' },
    explanation: { type: 'STRING' },
    name: { type: 'STRING' },
    hangul: { type: 'STRING' },
    knownPlace: { type: 'BOOLEAN' },
    placeType: { type: 'STRING' },
    offerings: { type: 'ARRAY', items: { type: 'STRING' } },
    distractors: { type: 'ARRAY', items: { type: 'STRING' } },
  },
  required: ['status', 'confidence'],
};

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
    'Only when status is "ok", also give:',
    '- text: exactly the text on the sign as written, in its own script (Hangul, or Latin letters for a sign like "ILLIYOON"), nothing added.',
    '- reading: its romanization (Revised Romanization of Korean) when the text is Korean; empty otherwise.',
    '- hangul: only when the text is not in Hangul (an English brand name, say): how it is written and said in Korean, in Hangul (e.g. ILLIYOON → 일리윤), and only if you are sure; empty otherwise.',
    '- name: the shop or brand name the sign shows, as written; empty when the sign names no shop or brand (a warning, a direction).',
    '- knownPlace: true only if you recognize this very brand or shop for certain; false if you are not sure.',
    `- placeType: what kind of shop or brand it is, in ${notes} (e.g. cosmetics brand, pharmacy, cafe), only when knownPlace is true or the sign itself says it; empty otherwise.`,
    `- offerings: only when knownPlace is true, up to four of its main products or services, in ${notes}, each a few words; empty when you are not sure. Never invent them.`,
    `- meaning: what it means, in ${language}, short (a few words).`,
    `- signType: the kind of sign in ${notes}, one or two words (e.g. shop name, warning, direction, menu, opening hours).`,
    `- explanation: one or two sentences in ${notes} a learner needs: what the words mean and when the sign is seen.`,
    `- distractors: three wrong but plausible meanings in ${language}, different from the meaning and from each other.`,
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
  if (!r || typeof r !== 'object') throw new AiError(502, 'ai_failed', 'Empty answer');
  const str = (v, max) => (typeof v === 'string' ? v.trim().slice(0, max) : '');
  const status = PROBLEMS.includes(r.status) ? r.status : r.status === 'ok' ? 'ok' : 'no_text';
  if (status !== 'ok') return { status };
  const confidence = Number(r.confidence);
  const text = str(r.text, 80), meaning = str(r.meaning, 120);
  if (!(confidence >= MIN_CONFIDENCE) || !text || !meaning) return { status: 'no_text' };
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
    hangul: /[가-힣]/.test(text) ? '' : [str(r.hangul, 80)].filter((h) => /^[가-힣s·-]+$/.test(h))[0] ?? '',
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
  timeoutMs = Number(process.env.GEMINI_TIMEOUT_MS) || 90000,
  thinkingLevel = process.env.GEMINI_THINKING_LEVEL || 'low',
  fetchImpl = fetch,
  perMinute = 20,
} = {}) {
  if (!apiKey) return null;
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
    /** Reads [jpegBase64] (the selection): the meaning in [lang], notes in [explainLang]. */
    async analyze(jpegBase64, lang, who = '', explainLang = lang) {
      if (!allow(who)) throw new AiError(429, 'ai_rate_limited', 'Too many analyses; wait a minute');
      const abort = new AbortController();
      const timer = setTimeout(() => abort.abort(), timeoutMs);
      let res;
      try {
        res = await fetchImpl(`${baseUrl}/models/${encodeURIComponent(model)}:generateContent`, {
          method: 'POST',
          // The key in a header, never in the URL (which ends up in logs).
          headers: { 'Content-Type': 'application/json', 'x-goog-api-key': apiKey },
          body: JSON.stringify({
            contents: [{ role: 'user', parts: [{ text: prompt(lang, explainLang) }, { inline_data: { mime_type: 'image/jpeg', data: jpegBase64 } }] }],
            // Gemini 3 models are meant to run at their default temperature
            // (1.0; lower can make them loop); the schema and the prompt keep
            // the answer to what is read. Little thinking: one sign, quickly.
            generationConfig: { responseMimeType: 'application/json', responseSchema: SCHEMA, thinkingConfig: { thinkingLevel } },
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
      const text = body?.candidates?.[0]?.content?.parts?.find((p) => typeof p.text === 'string')?.text;
      // Token counts for the log (what the call cost); not sent to the app.
      const u = body?.usageMetadata;
      const usage = u ? { input: u.promptTokenCount ?? 0, output: u.candidatesTokenCount ?? 0, thinking: u.thoughtsTokenCount ?? 0 } : null;
      // Blocked or empty: no reading to give.
      if (!text) return { status: 'no_text', usage };
      return { ...checkReading(text), usage };
    },
  };
}
