import { createHmac } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { runInNewContext } from 'node:vm';
import { describe, expect, it, vi } from 'vitest';

const source = readFileSync(new URL('../email-sender/Code.gs', import.meta.url), 'utf8');
const secret = 'a1'.repeat(32);

function script({ owner = 'LegalLink0001@gmail.com', quota = 100 } = {}) {
  const data = new Map([['LOGIN_EMAIL_SHARED_SECRET', secret]]);
  const send = vi.fn();
  const context = {
    Session: { getEffectiveUser: () => ({ getEmail: () => owner }) },
    PropertiesService: { getScriptProperties: () => ({
      getProperty: (key: string) => data.get(key),
      getProperties: () => Object.fromEntries(data),
      setProperty: (key: string, value: string) => data.set(key, value),
      deleteProperty: (key: string) => data.delete(key),
    }) },
    MailApp: { sendEmail: send, getRemainingDailyQuota: () => quota },
    Utilities: {
      Charset: { UTF_8: 'utf8' },
      computeHmacSha256Signature: (body: string, key: string) =>
        [...createHmac('sha256', key).update(body).digest()],
    },
    LockService: { getScriptLock: () => ({ tryLock: () => true, releaseLock: () => {} }) },
    ContentService: {
      createTextOutput: (text: string) => ({ setMimeType: () => text }),
      MimeType: { JSON: 'json' },
    },
  };
  const handler = runInNewContext(source + '\ndoPost', context) as
    (event: { postData: { contents: string } }) => string;
  return { send, post: (payload: string, signature = sign(payload)) =>
    JSON.parse(handler({ postData: { contents: JSON.stringify({ payload, signature }) } })) };
}

function sign(payload: string) {
  return createHmac('sha256', secret).update(payload).digest('hex');
}

function job(to = 'recipient@example.test') {
  return JSON.stringify({
    sessionId: 'b1000000-0000-0000-0000-000000000001',
    to,
    signedInAt: '2026-12-26T12:00:00Z',
    issuedAt: Date.now(),
  });
}

describe('the Gmail Apps Script sender', () => {
  it('sends a LegalLink message once per session', () => {
    const {post, send} = script();
    const payload = job();
    expect(post(payload).status).toBe('sent');
    expect(post(payload).status).toBe('sent');
    expect(send).toHaveBeenCalledTimes(1);
    expect(send).toHaveBeenCalledWith(expect.objectContaining({
      name: 'LegalLink',
      to: 'recipient@example.test',
      subject: 'New sign-in to LegalLink',
    }));
  });

  it('rejects tampering, multiple recipients, and the wrong Gmail account', () => {
    const {post, send} = script();
    expect(post(job('other@example.test'), sign(job())).status).toBe('denied');
    expect(post(job('one@example.test,two@example.test')).status).toBe('denied');
    expect(send).not.toHaveBeenCalled();
    const other = script({ owner: 'other@gmail.com' });
    expect(other.post(job()).status).toBe('sender_mismatch');
    expect(other.send).not.toHaveBeenCalled();
  });

  it('reports exhausted quota without attempting delivery', () => {
    const {post, send} = script({quota: 0});
    expect(post(job()).status).toBe('quota');
    expect(send).not.toHaveBeenCalled();
  });

  it('does not resend after an ambiguous Gmail failure', () => {
    const {post, send} = script();
    send.mockImplementation(() => { throw new Error('Unexpected Gmail response'); });
    const payload = job();
    expect(post(payload).status).toBe('uncertain');
    expect(post(payload).status).toBe('uncertain');
    expect(send).toHaveBeenCalledTimes(1);
  });
});
