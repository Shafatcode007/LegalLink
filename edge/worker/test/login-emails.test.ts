import { describe, expect, it, vi } from 'vitest';
import { deliverLoginEmails } from '../src/services/login-emails';

const env = {
  SUPABASE_URL: 'https://supabase.example',
  SUPABASE_SERVICE_ROLE_KEY: 'local-test-supabase-secret',
  RESEND_API_KEY: 'local-test-email-secret',
  LOGIN_EMAIL_FROM: 'security@example.test',
};
const job = {
  session_id: 'b1000000-0000-0000-0000-000000000001',
  user_id: 'b1000000-0000-0000-0000-000000000002',
  signed_in_at: '2026-12-26T12:00:00Z',
  attempts: 1,
};

function transport({ confirmed = true, sendStatus = 200, existingAccount = true } = {}) {
  const sent: RequestInit[] = [];
  const updates: Record<string, unknown>[] = [];
  const fetcher = vi.fn(async (input, init?: RequestInit) => {
    const url = new URL(String(input));
    if (url.pathname.endsWith('/claim_login_email_jobs')) return Response.json([job]);
    if (url.pathname.endsWith('/profiles')) {
      return Response.json([{ created_at: existingAccount ? '2026-12-01T12:00:00Z' : '2026-12-26T12:00:02Z' }]);
    }
    if (url.pathname.startsWith('/auth/v1/admin/users/')) {
      return Response.json({
        email: 'client@example.test',
        email_confirmed_at: confirmed ? '2026-12-01T12:00:00Z' : null,
      });
    }
    if (url.host === 'api.resend.com') {
      sent.push(init!);
      return new Response(null, {status: sendStatus});
    }
    if (url.pathname.endsWith('/login_email_jobs')) {
      expect(url.searchParams.get('attempts')).toBe('eq.1');
      updates.push(JSON.parse(String(init?.body)));
      return new Response(null, { status: 204 });
    }
    throw new Error('Unexpected request');
  });
  return {fetcher: fetcher as unknown as typeof fetch, sent, updates};
}

describe('login email delivery', () => {
  it('does no work when a sender is not configured', async () => {
    const {fetcher} = transport();
    await deliverLoginEmails({...env, LOGIN_EMAIL_FROM: undefined}, fetcher);
    expect(fetcher).not.toHaveBeenCalled();
  });

  it('sends from LegalLink to the confirmed account email with one key per session', async () => {
    const {fetcher, sent, updates} = transport();
    await deliverLoginEmails(env, fetcher);
    expect(sent).toHaveLength(1);
    expect(new Headers(sent[0].headers).get('idempotency-key')).toBe(`legallink-sign-in/${job.session_id}`);
    expect(JSON.parse(String(sent[0].body))).toMatchObject({
      from: 'LegalLink <security@example.test>',
      to: ['client@example.test'],
      subject: 'New sign-in to LegalLink',
    });
    expect(updates[0].outcome).toBe('sent');
  });

  it.each([{existingAccount: false}, {confirmed: false}])('skips an ineligible account %o', async (options) => {
    const {fetcher, sent, updates} = transport(options);
    await deliverLoginEmails(env, fetcher);
    expect(sent).toHaveLength(0);
    expect(updates[0].outcome).toBe('skipped');
  });

  it('retries temporary failures with the same key and records no successful send', async () => {
    const {fetcher, sent, updates} = transport({sendStatus: 429});
    await deliverLoginEmails(env, fetcher);
    await deliverLoginEmails(env, fetcher);
    expect(sent).toHaveLength(2);
    const keys = sent.map(init => new Headers(init.headers).get('idempotency-key'));
    expect(keys[0]).toEqual(keys[1]);
    expect(updates[0]).toHaveProperty('available_at');
    expect(updates[0]).not.toHaveProperty('finished_at');
  });
});
