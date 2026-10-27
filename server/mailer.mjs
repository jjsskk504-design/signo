// Email for account recovery: sends one plain-text message through the
// Resend HTTP API (https://resend.com/docs/api-reference/emails/send-email).
// Off (null) until it is set up; nothing is ever pretended to be sent.
//
// The key lives only in the environment (or the project's .env):
//   RESEND_API_KEY   required to turn email on
//   MAIL_FROM        required: the sender, an address on a domain verified
//                    with Resend, e.g. "Signo <no-reply@example.com>"
//   RESEND_BASE_URL  optional, default https://api.resend.com (tests)
// The key, the addresses and the codes in messages are never logged.

/** Why a message could not be sent. */
export class MailError extends Error {
  constructor(code, message) {
    super(message);
    this.code = code;
  }
}

/** The mailer from the environment (or [options] in tests); null when not set up. */
export function createMailer({
  apiKey = process.env.RESEND_API_KEY,
  from = process.env.MAIL_FROM,
  baseUrl = process.env.RESEND_BASE_URL || 'https://api.resend.com',
  fetchImpl = fetch,
  timeoutMs = 15000,
} = {}) {
  if (!apiKey || !from) return null;
  return {
    /** Sends [text] to [to] with [subject]; throws MailError when it was not accepted. */
    async send(to, subject, text) {
      const abort = new AbortController();
      const timer = setTimeout(() => abort.abort(), timeoutMs);
      let res;
      try {
        res = await fetchImpl(`${baseUrl}/emails`, {
          method: 'POST',
          headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${apiKey}` },
          body: JSON.stringify({ from, to: [to], subject, text }),
          signal: abort.signal,
        });
      } catch (e) {
        throw new MailError('mail_failed', abort.signal.aborted ? 'The email service took too long' : 'The email service could not be reached');
      } finally {
        clearTimeout(timer);
      }
      if (!res.ok) throw new MailError('mail_failed', `The email service answered ${res.status}`);
    },
  };
}
