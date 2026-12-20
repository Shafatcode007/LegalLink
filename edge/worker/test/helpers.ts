import { exportJWK, generateKeyPair, SignJWT, type JWK } from 'jose';

export const SUPABASE_URL = 'https://test-project.supabase.co';
export const ISSUER = `${SUPABASE_URL}/auth/v1`;
export const HOUR = 60 * 60 * 1000;

export class MemoryKV {
  readonly store = new Map<string, string>();
  async get(key: string) {
    return this.store.get(key) ?? null;
  }
  async put(key: string, value: string) {
    this.store.set(key, value);
  }
}

export class BrokenKV {
  async get(): Promise<string | null> {
    throw new Error('kv down');
  }
  async put(): Promise<void> {
    throw new Error('kv down');
  }
}

export interface TestKeys {
  signingKey: CryptoKey;
  otherKey: CryptoKey;
  jwks: string;
}

let cached: Promise<TestKeys> | undefined;

/** One ES256 key pair per test file, published as a static SUPABASE_JWKS. */
export function testKeys(): Promise<TestKeys> {
  cached ??= (async () => {
    const pair = await generateKeyPair('ES256');
    const otherKey = (await generateKeyPair('ES256')).privateKey;
    const publicJwk: JWK = { ...(await exportJWK(pair.publicKey)), kid: 'test-key', alg: 'ES256' };
    return { signingKey: pair.privateKey, otherKey, jwks: JSON.stringify({ keys: [publicJwk] }) };
  })();
  return cached;
}

export interface TokenOptions {
  key?: CryptoKey;
  exp?: string | number;
  aud?: string;
  iss?: string;
}

export async function token(sub: string, opts: TokenOptions = {}) {
  const { signingKey } = await testKeys();
  return new SignJWT({ role: 'authenticated' })
    .setProtectedHeader({ alg: 'ES256', kid: 'test-key' })
    .setSubject(sub)
    .setAudience(opts.aud ?? 'authenticated')
    .setIssuer(opts.iss ?? ISSUER)
    .setIssuedAt()
    .setExpirationTime(opts.exp ?? '15m')
    .sign(opts.key ?? signingKey);
}

export async function authEnv(kv: unknown = new MemoryKV(), extra: Record<string, unknown> = {}) {
  const { jwks } = await testKeys();
  return { SUPABASE_URL, SUPABASE_JWKS: jwks, RATE_LIMIT: kv, SUMMARIZE_CACHE: kv, ...extra };
}
