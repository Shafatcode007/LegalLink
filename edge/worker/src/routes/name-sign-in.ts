import { Hono } from 'hono';
import { bodyLimit } from 'hono/body-limit';
import { z } from 'zod';
import type { Bindings } from '../env';

export const nameSignInRoutes = new Hono<{ Bindings: Bindings }>();

const credentials = z.object({
  name: z.string().trim().min(1).max(200).regex(/^[^@*\x00-\x1f\x7f]+$/u),
  password: z.string().min(1).max(1024),
});
const profileList = z.array(z.object({ id: z.string().uuid() }));
const account = z.object({ email: z.string().email() });
const session = z.object({
  refresh_token: z.string().min(1),
  user: z.object({ id: z.string().uuid() }),
});

nameSignInRoutes.post('/v1/auth/name-sign-in', bodyLimit({ maxSize: 8192 }), async (c) => {
  c.header('Cache-Control', 'no-store');
  const { SUPABASE_URL: base, SUPABASE_SERVICE_ROLE_KEY: serviceKey,
    SUPABASE_ANON_KEY: publicKey, NAME_LOGIN_LIMIT: limit } = c.env;
  if (!base || !serviceKey || !publicKey || !limit) {
    return c.json({ error: 'unavailable' }, 503);
  }

  try {
    const ip = c.req.header('CF-Connecting-IP') ?? 'unknown';
    if (!(await limit.limit({ key: ip })).success) {
      return c.json({ error: 'too_many_attempts' }, 429);
    }
    const parsed = credentials.safeParse(await c.req.json().catch(() => null));
    if (!parsed.success) return c.json({ error: 'invalid_credentials' }, 401);

    const { name, password } = parsed.data;
    const serviceHeaders = { apikey: serviceKey, Authorization: 'Bearer ' + serviceKey };
    const url = new URL('/rest/v1/profiles', base);
    url.searchParams.set('select', 'id');
    // Escape SQL pattern characters. PostgREST also reserves * as a wildcard.
    url.searchParams.set('full_name', 'ilike.' + name.replace(/[\\%_]/g, '\\$&'));
    url.searchParams.set('limit', '2');

    const matches = await getJson(url, serviceHeaders);
    const profiles = profileList.parse(matches);
    if (profiles.length !== 1) return c.json({ error: 'invalid_credentials' }, 401);
    const id = profiles[0].id;

    const urlAccount = new URL('/auth/v1/admin/users/' + id, base);
    const user = account.safeParse(await getJson(urlAccount, serviceHeaders));
    if (!user.success) return c.json({ error: 'invalid_credentials' }, 401);

    const token = new URL('/auth/v1/token?grant_type=password', base);
    const authenticated = await fetch(token, {
      method: 'POST',
      headers: { apikey: publicKey, 'Content-Type': 'application/json' },
      body: JSON.stringify({ email: user.data.email, password }),
      redirect: 'manual',
      signal: AbortSignal.timeout(5000),
    });
    if (authenticated.status === 429) return c.json({ error: 'too_many_attempts' }, 429);
    if (authenticated.status >= 500 || (authenticated.status >= 300 && authenticated.status < 400)) return c.json({ error: 'unavailable' }, 503);
    if (!authenticated.ok) return c.json({ error: 'invalid_credentials' }, 401);

    const signedIn = session.parse(await authenticated.json());
    if (signedIn.user.id !== id) return c.json({ error: 'invalid_credentials' }, 401);
    return c.json({ refresh_token: signedIn.refresh_token });
  } catch {
    // Credentials, tokens, and Auth responses must never enter logs.
    return c.json({ error: 'unavailable' }, 503);
  }
});

async function getJson(url: URL, headers: Record<string, string>): Promise<unknown> {
  const response = await fetch(url, {
    headers,
    redirect: 'manual',
    signal: AbortSignal.timeout(5000),
  });
  if (response.status === 404) return null;
  if (!response.ok) throw new Error('Authentication upstream unavailable');
  return response.json();
}
