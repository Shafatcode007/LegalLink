import { describe, expect, it } from 'vitest';
import app from '../src/index';

/** Echoed `access-control-allow-origin` for a request carrying `origin`, or null. */
async function echoed(origin: string): Promise<string | null> {
  const res = await app.request('/v1/ai/health', { method: 'GET', headers: { origin } }, {});
  expect(res.status).toBe(200);
  return res.headers.get('access-control-allow-origin');
}

describe('worker CORS allowlist', () => {
  it('allows the production Pages origin legallink-web.pages.dev', async () => {
    expect(await echoed('https://legallink-web.pages.dev')).toBe('https://legallink-web.pages.dev');
  });

  it('allows Pages preview and branch-alias subdomains', async () => {
    // Docs: previews are <hash>.<project>.pages.dev, branch aliases are
    // <branch>.<project>.pages.dev (lowercase alphanumerics + hyphens).
    for (const origin of [
      'https://373f31e2.legallink-web.pages.dev',
      'https://fix-api.legallink-web.pages.dev',
    ]) {
      expect(await echoed(origin)).toBe(origin);
    }
  });

  it('keeps the legacy custom domain and localhost allowlisted', async () => {
    expect(await echoed('https://legallink.bd')).toBe('https://legallink.bd');
    expect(await echoed('http://localhost:3000')).toBe('http://localhost:3000');
    expect(await echoed('http://localhost')).toBe('http://localhost');
  });

  it('rejects unrelated and spoofed-suffix origins', async () => {
    for (const origin of [
      'https://evil.example.com',
      'https://legallink-web.pages.dev.evil.com',
      'https://legallink-web.pages.dev.attacker.io',
      'http://legallink-web.pages.dev',
    ]) {
      expect(await echoed(origin), origin).toBeNull();
    }
  });
});