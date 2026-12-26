import { createHmac } from 'node:crypto';
import { describe, expect, it, vi } from 'vitest';
import { deliverLoginEmails } from '../src/services/login-emails';

const env = {
  SUPABASE_URL: 'https://supabase.example',
  SUPABASE_SERVICE_ROLE_KEY: 'local-test-supabase-secret',
  LOGIN_EMAIL_SCRIPT_URL: 'https://script.google.com/macros/s/test-app/exec',
  LOGIN_EMAIL_SHARED_SECRET: 'a1'.repeat(32),
};
const job = {
  session_id: 'b1000000-0000-0000-0000-000000000001',
  user_id: 'b1000000-0000-0000-0000-000000000002',
  signed_in_at: '2026-12-26T12:00:00Z',
  attempts: 1,
};

function transport({ confirmed = true, sendStatus = 'sent', existingAccount = true } = {}) {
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
    if (url.host === 'script.google.com') {
      sent.push(init!);
      return Response.json({ status: sendStatus });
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
    await deliverLoginEmails({...env, LOGIN_EMAIL_SCRIPT_URL: undefined}, fetcher);
    expect(fetcher).not.toHaveBeenCalled();
  });

  it('authenticates the delivery request and uses the confirmed email and session ID', async () => {
    const {fetcher, sent, updates} = transport();
    await deliverLoginEmails(env, fetcher);
    expect(sent).toHaveLength(1);
    const { payload, signature } = JSON.parse(String(sent[0].body));
    expect(JSON.parse(payload)).toMatchObject({
      sessionId: job.session_id,
      to: 'client@example.test',
      signedInAt: job.signed_in_at,
    });
    expect(signature).toBe(createHmac('sha256', env.LOGIN_EMAIL_SHARED_SECRET).update(payload).digest('hex'));
    expect(updates[0].outcome).toBe('sent');
  });

  it.each([{existingAccount: false}, {confirmed: false}])('skips an ineligible account %o', async (options) => {
    const {fetcher, sent, updates} = transport(options);
    await deliverLoginEmails(env, fetcher);
    expect(sent).toHaveLength(0);
    expect(updates[0].outcome).toBe('skipped');
  });

  it('retries temporary failures with the same key and records no successful send', async () => {
    const {fetcher, sent, updates} = transport({sendStatus: 'quota'});
    await deliverLoginEmails(env, fetcher);
    await deliverLoginEmails(env, fetcher);
    expect(sent).toHaveLength(2);
    const keys = sent.map(init => JSON.parse(JSON.parse(String(init.body)).payload).sessionId);
    expect(keys[0]).toEqual(keys[1]);
    expect(updates[0]).toHaveProperty('available_at');
    expect(updates[0]).not.toHaveProperty('finished_at');
  });
});
