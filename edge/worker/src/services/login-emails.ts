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

const resendUrl = 'https://api.resend.com/emails';

export async function deliverLoginEmails(env: Bindings, request = fetch): Promise<void> {
  const { SUPABASE_URL: base, SUPABASE_SERVICE_ROLE_KEY: supabaseKey,
    RESEND_API_KEY: resendKey, LOGIN_EMAIL_FROM: sender } = env;
  if (!base || !supabaseKey || !resendKey || !sender) return;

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
      outcome = email ? await deliver(request, resendKey, sender, email, job) : 'skipped';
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
  key: string,
  sender: string,
  email: string,
  job: LoginJob,
): Promise<Outcome | undefined> {
  const timestamp = new Date(job.signed_in_at).toISOString();
  const response = await request(resendUrl, {
    method: 'POST',
    headers: {
      authorization: `Bearer ${key}`,
      'content-type': 'application/json',
      'Idempotency-Key': `legallink-sign-in/${job.session_id}`,
    },
    signal: AbortSignal.timeout(8000),
    body: JSON.stringify({
      from: `LegalLink <${sender}>`,
      to: [email],
      subject: 'New sign-in to LegalLink',
      text: [
        `Your LegalLink account was signed in at ${timestamp} (UTC).`,
        'If this was you, no action is needed.',
        'If you do not recognize this sign-in, open LegalLink directly and secure your account.',
        '',
        `আপনার লিগ্যাললিংক অ্যাকাউন্টে ${timestamp} (UTC) সময়ে সাইন ইন করা হয়েছে।`,
        'আপনি সাইন ইন না করে থাকলে, সরাসরি লিগ্যাললিংক খুলে আপনার অ্যাকাউন্ট সুরক্ষিত করুন।',
      ].join('\n'),
    }),
  });
  if (response.ok) return 'sent';
  if ([400, 422].includes(response.status)) return 'failed';
  return undefined;
}
