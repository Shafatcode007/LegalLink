import type { Bindings } from '../env';

interface LoginJob {
  session_id: string;
  user_id: string;
  signed_in_at: string;
  attempts: number;
}

interface AccountProfile {
  created_at: string;
}

interface AuthAccount {
  email?: string;
  email_confirmed_at?: string;
}

type Outcome = 'sent' | 'skipped' | 'failed';

export async function deliverLoginEmails(env: Bindings, request = fetch): Promise<void> {
  const { SUPABASE_URL: base, SUPABASE_SERVICE_ROLE_KEY: supabaseKey,
    LOGIN_EMAIL_SCRIPT_URL: sender, LOGIN_EMAIL_SHARED_SECRET: secret } = env;
  if (!base || !supabaseKey || !sender || !secret) return;
  if (!/^https:\/\/script\.google\.com\/macros\/s\/[A-Za-z0-9_-]+\/exec$/.test(sender)
      || !/^[a-f0-9]{64}$/.test(secret)) throw new Error('login_email_sender_configuration_invalid');
  const signer = await crypto.subtle.importKey(
    'raw', new TextEncoder().encode(secret), { name: 'HMAC', hash: 'SHA-256' }, false, ['sign'],
  );

  const supabase = (path: string, init: RequestInit = {}) => request(
    new URL(path, base).toString(),
    {
      ...init,
      headers: {
        apikey: supabaseKey,
        authorization: `Bearer ${supabaseKey}`,
        'content-type': 'application/json',
      },
      signal: AbortSignal.timeout(8000),
    },
  );
  const claimed = await supabase('/rest/v1/rpc/claim_login_email_jobs', {
    method: 'POST',
    body: '{}',
  });
  if (!claimed.ok) throw new Error(`login_email_claim_http_${claimed.status}`);
  const jobs = await claimed.json<LoginJob[]>();

  for (const job of jobs) {
    let outcome: Outcome | undefined;
    try {
      const email = await recipient(supabase, job);
      outcome = email ? await deliver(request, sender, signer, email, job) : 'skipped';
    } catch {
      // Leave network and provider failures eligible for retry.
    }

    const update = outcome
      ? { outcome, finished_at: new Date().toISOString() }
      : { available_at: new Date(Date.now() + backoff(job.attempts)).toISOString() };

    // The attempt number keeps an expired lease from overwriting a newer worker's result.
    const where = new URLSearchParams({
      session_id: `eq.${job.session_id}`,
      attempts: `eq.${job.attempts}`,
      finished_at: 'is.null',
    });
    try {
      const result = await supabase(`/rest/v1/login_email_jobs?${where}`, {
        method: 'PATCH',
        body: JSON.stringify(update),
      });
      if (!result.ok) console.warn('login_email_status_update_failed', result.status);
    } catch {
      // An expired lease can be retried with the same delivery key.
      console.warn('login_email_status_update_failed');
    }
  }
}

async function recipient(
  supabase: (path: string) => Promise<Response>, job: LoginJob,
): Promise<string | undefined> {
  const query = new URLSearchParams({
    select: 'created_at', id: `eq.${job.user_id}`, limit: '1',
  });
  const profile = await supabase(`/rest/v1/profiles?${query}`);
  if (!profile.ok) throw new Error('login_email_profile_lookup_failed');
  const [record] = await profile.json<AccountProfile[]>();
  // Initial signup has no completed profile at the time the session starts.
  if (!record || Date.parse(record.created_at) > Date.parse(job.signed_in_at)) return;

  const account = await supabase(`/auth/v1/admin/users/${encodeURIComponent(job.user_id)}`);
  if (account.status === 404) return;
  if (!account.ok) throw new Error('login_email_account_lookup_failed');
  const user = await account.json<AuthAccount>();
  return user.email_confirmed_at ? user.email : undefined;
}

function backoff(attempt: number): number {
  return 60_000 * Math.min(60, 2 ** Math.max(0, attempt - 1));
}

async function deliver(
  request: typeof fetch,
  sender: string,
  signer: CryptoKey,
  email: string,
  job: LoginJob,
): Promise<Outcome | undefined> {
  const payload = JSON.stringify({
    sessionId: job.session_id,
    signedInAt: job.signed_in_at,
    issuedAt: Date.now(),
    to: email,
  });
  const digest = await crypto.subtle.sign('HMAC', signer, new TextEncoder().encode(payload));
  const signature = Array.from(new Uint8Array(digest), byte => byte.toString(16).padStart(2, '0')).join('');
  const response = await request(sender, {
    method: 'POST',
    headers: { 'content-type': 'application/json' },
    signal: AbortSignal.timeout(15000),
    body: JSON.stringify({ payload, signature }),
  });
  if (!response.ok) return undefined;
  const { status } = await response.json<{ status: string }>();
  if (status === 'sent') return 'sent';
  if (status === 'uncertain') return 'failed';
  if (status === 'denied' || status === 'sender_mismatch') {
    console.warn('login_email_sender_rejected_request', status);
  }
  return undefined;
}
