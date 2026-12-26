import { afterEach, describe, expect, it, vi } from 'vitest';
import app from '../src/index';
import type { Bindings } from '../src/env';

const id = '11111111-1111-1111-1111-111111111111';
const base = 'https://test-project.supabase.co';

function signIn(env: Partial<Bindings> = {}) {
  return app.request('/v1/auth/name-sign-in', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ name: ' Registered_Name ', password: 'password ' }),
  }, {
    SUPABASE_URL: base,
    SUPABASE_SERVICE_ROLE_KEY: 'test-service',
    SUPABASE_ANON_KEY: 'test-public',
    NAME_LOGIN_LIMIT: { limit: async () => ({ success: true }) },
    ...env,
  });
}

afterEach(() => vi.unstubAllGlobals());

describe('name sign-in', () => {
  it('uses an exact case-insensitive name and returns only the verified session token', async () => {
    const fetcher = vi.fn()
      .mockResolvedValueOnce(Response.json([{ id }]))
      .mockResolvedValueOnce(Response.json({ email: 'private@example.test' }))
      .mockResolvedValueOnce(Response.json({ refresh_token: 'session-token', user: { id } }));
    vi.stubGlobal('fetch', fetcher);

    const response = await signIn();
    expect(response.status).toBe(200);
    expect(response.headers.get('Cache-Control')).toBe('no-store');
    expect(await response.json()).toEqual({ refresh_token: 'session-token' });
    expect(fetcher.mock.calls[0][0].searchParams.get('full_name')).toBe('ilike.Registered\\_Name');
    expect(fetcher.mock.calls[1][0].pathname).toBe('/auth/v1/admin/users/' + id);
    expect(fetcher.mock.calls[2][1].headers.apikey).toBe('test-public');
    expect(JSON.parse(fetcher.mock.calls[2][1].body)).toEqual({
      email: 'private@example.test',
      password: 'password ',
    });
  });

  it.each([{ rows: [] }, { rows: [{ id }, { id }] }])('rejects missing or duplicate names without looking up emails', async ({ rows }) => {
    const fetcher = vi.fn().mockResolvedValueOnce(Response.json(rows));
    vi.stubGlobal('fetch', fetcher);
    const response = await signIn();
    expect(response.status).toBe(401);
    expect(await response.json()).toEqual({ error: 'invalid_credentials' });
    expect(fetcher).toHaveBeenCalledTimes(1);
  });

  it('does not disclose account details on a password failure', async () => {
    const fetcher = vi.fn()
      .mockResolvedValueOnce(Response.json([{ id }]))
      .mockResolvedValueOnce(Response.json({ email: 'private@example.test' }))
      .mockResolvedValueOnce(Response.json({ message: 'Invalid password' }, { status: 400 }));
    vi.stubGlobal('fetch', fetcher);
    const response = await signIn();
    expect(response.status).toBe(401);
    expect(await response.json()).toEqual({ error: 'invalid_credentials' });
  });

  it('does not follow an upstream redirect with credentials', async () => {
    const fetcher = vi.fn()
      .mockResolvedValueOnce(Response.json([{ id }]))
      .mockResolvedValueOnce(Response.json({ email: 'private@example.test' }))
      .mockResolvedValueOnce(Response.redirect('https://other.example.test/', 307));
    vi.stubGlobal('fetch', fetcher);

    const response = await signIn();
    expect(response.status).toBe(503);
    expect(fetcher).toHaveBeenCalledTimes(3);
    for (const [, options] of fetcher.mock.calls) {
      expect(options.redirect).toBe('manual');
    }
  });

  it('blocks rate-limited requests before querying Supabase', async () => {
    const fetcher = vi.fn();
    vi.stubGlobal('fetch', fetcher);
    const response = await signIn({ NAME_LOGIN_LIMIT: { limit: async () => ({ success: false }) } });
    expect(response.status).toBe(429);
    expect(fetcher).not.toHaveBeenCalled();
  });
});
