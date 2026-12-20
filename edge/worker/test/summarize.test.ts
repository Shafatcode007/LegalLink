import { afterEach, describe, expect, it, vi } from 'vitest';
import app from '../src/index';
import { SummaryResponseSchema } from '../src/schemas/summary';
import { DISCLAIMER_SUMMARY } from '../src/schemas/summary';
import { BrokenKV, MemoryKV, authEnv, token } from './helpers';

type Json = Record<string, any>;

const geminiEnv = (kv: unknown = new MemoryKV()) =>
  authEnv(kv, { AI_PROVIDER: 'gemini', GOOGLE_API_KEY: 'test-key', HF_BASE_URL: 'https://generativelanguage.googleapis.com/v1beta' });

async function summarize(body: unknown, opts: { jwt?: string | null; env?: Json } = {}) {
  const headers: Record<string, string> = { 'content-type': 'application/json' };
  const jwt = opts.jwt === undefined ? await token('client-a') : opts.jwt;
  if (jwt) headers.authorization = `Bearer ${jwt}`;
  const res = await app.request(
    '/v1/ai/summarize',
    { method: 'POST', headers, body: typeof body === 'string' ? body : JSON.stringify(body) },
    opts.env ?? (await geminiEnv()),
  );
  return { status: res.status, body: (await res.json()) as Json };
}

const validText = '{"draft_bn":"সারাংশ।","model":"gemini-3.5-flash-lite","prompt_version":"summary_v1","tokens":42,"fallback_used":false,"disclaimer_bn":"এটি আপনার আইনজীবীর অনুমোদন সাপেক্ষ।"}';

function makeBody(text: string) {
  const part = { text };
  const parts = [part];
  const content = { parts };
  const candidate = { content };
  return { candidates: [candidate] };
}

afterEach(() => {
  vi.useRealTimers();
  vi.restoreAllMocks();
});

describe('POST /v1/ai/summarize — S5-1 contract (W5-contract-freeze.md §1)', () => {
  it('401 unauthenticated without a token', async () => {
    const { status, body } = await summarize({ raw_notes: 'টেস্ট নোট', case_type: 'bail' }, { jwt: null });
    expect(status).toBe(401);
    expect(body.error).toMatchObject({ code: 'unauthenticated', retryable: false });
  });

  it('400 invalid_request envelope for invalid body', async () => {
    const { status, body } = await summarize({ raw_notes: '', case_type: 'bail' });
    expect(status).toBe(400);
    expect(body.error).toMatchObject({
      code: 'invalid_request',
      message_bn: 'অনুরোধটি সঠিক নয়।',
      retryable: false,
    });
    expect(body.error.request_id).toBeTruthy();
  });
    expect(body.request_id).toBeTruthy();
  });

  it('200 with exact contract keys', async () => {
    vi.stubGlobal('fetch', async () => ({ ok: true, json: async () => makeBody(validText) }) as any);
    const env = await geminiEnv(new MemoryKV());
    const { status, body } = await summarize(
      { raw_notes: 'টেস্ট hearing নোট', case_type: 'bail', language: 'bn' },
      { env },
    );
    vi.unstubAllGlobals();
    expect(status).toBe(200);
    expect(() => SummaryResponseSchema.parse(body)).not.toThrow();
    expect(body).toMatchObject({
      model: 'gemini-3.5-flash-lite',
      prompt_version: 'summary_v1',
      fallback_used: false,
      cached: false,
      disclaimer_bn: DISCLAIMER_SUMMARY,
    });
    expect(typeof body.draft_bn).toBe('string');
    expect(body.draft_bn.length).toBeGreaterThan(0);
    expect(typeof body.tokens).toBe('number');
    expect(typeof body.cached).toBe('boolean');
  });
});

describe('POST /v1/ai/summarize — S5-5 PII redaction (phone before NID)', () => {
  it('provider never receives raw phone or NID', async () => {
    let providerInput = '';
    vi.stubGlobal('fetch', async (_url: string, opts: any) => {
      if (opts.body) {
        providerInput = typeof opts.body === 'string' ? opts.body : JSON.stringify(opts.body);
      }
      return { ok: true, json: async () => makeBody(validText) };
    }) as any;
    const env = await geminiEnv(new MemoryKV());
    await summarize(
      {
        raw_notes: 'ভাই রহিম গ্রেপ্তার, ফোন 01712345678, নিড 1234567890123',
        case_type: 'bail',
        language: 'bn',
      },
      { env },
    );
    vi.unstubAllGlobals();
    expect(providerInput).not.toContain('01712345678');
    expect(providerInput).not.toContain('1234567890123');
    expect(providerInput).toContain('[PHONE]');
    expect(providerInput).toContain('[NID]');
  });

  it('output contains no raw NID or phone digits', async () => {
    vi.stubGlobal('fetch', async () => ({ ok: true, json: async () => makeBody(validText) }) as any);
    const env = await geminiEnv(new MemoryKV());
    const { body } = await summarize(
      {
        raw_notes: 'ফোন 01712345678 নিড 1234567890123',
        case_type: 'bail',
        language: 'bn',
      },
      { env },
    );
    vi.unstubAllGlobals();
    expect(body.draft_bn).not.toContain('01712345678');
    expect(body.draft_bn).not.toContain('1234567890123');
  });
});

describe('POST /v1/ai/summarize — S5-4 fallback (Gemini down)', () => {
  it('provider throws → 200 with template fallback, fallback_used: true', async () => {
    vi.stubGlobal('fetch', async () => { throw new TypeError('provider down'); }) as any;
    const env = await geminiEnv(new MemoryKV());
    const { status, body } = await summarize(
      { raw_notes: 'টেস্ট নোট', case_type: 'bail', language: 'bn' },
      { env },
    );
    vi.unstubAllGlobals();
    expect(status).toBe(200);
    expect(body).toMatchObject({
      model: 'template',
      fallback_used: true,
      cached: false,
      tokens: 0,
      disclaimer_bn: DISCLAIMER_SUMMARY,
    });
    expect(typeof body.draft_bn).toBe('string');
    expect(body.draft_bn.length).toBeGreaterThan(0);
  });

  it('invalid JSON → fallback_used: true', async () => {
    vi.stubGlobal('fetch', async () => ({ ok: true, json: async () => makeBody('not json') }) as any);
    const env = await geminiEnv(new MemoryKV());
    const { status, body } = await summarize(
      { raw_notes: 'টেস্ট নোট', case_type: 'bail', language: 'bn' },
      { env },
    );
    vi.unstubAllGlobals();
    expect(status).toBe(200);
    expect(body.fallback_used).toBe(true);
    expect(body.model).toBe('template');
  });

  it('banned phrase → retry once, clean result returned', async () => {
    const bannedText = '{"draft_bn":"আপনি জামিন পাবেন","model":"gemini-3.5-flash-lite","prompt_version":"summary_v1","tokens":10,"fallback_used":false,"disclaimer_bn":"এটি আপনার আইনজীবীর অনুমোদন সাপেক্ষ।"}';
    let callCount = 0;
    vi.stubGlobal('fetch', async () => {
      callCount++;
      if (callCount === 1) {
        return { ok: true, json: async () => makeBody(bannedText) };
      }
      return { ok: true, json: async () => makeBody(validText) };
    }) as any;
    const env = await geminiEnv(new MemoryKV());
    const { body } = await summarize(
      { raw_notes: 'টেস্ট নোট', case_type: 'bail', language: 'bn' },
      { env },
    );
    vi.unstubAllGlobals();
    expect(callCount).toBe(2);
    expect(body.fallback_used).toBe(false);
    expect(body.model).toBe('gemini-3.5-flash-lite');
  });

  it('provider error → fallback_used: true, never 5xx', async () => {
    vi.stubGlobal('fetch', async () => {
      throw new TypeError('provider down');
    }) as any;
    const env = await geminiEnv(new MemoryKV());
    const { status, body } = await summarize(
      { raw_notes: 'টেস্ট নোট', case_type: 'bail', language: 'bn' },
      { env },
    );
    vi.unstubAllGlobals();
    expect(status).toBe(200);
    expect(body.fallback_used).toBe(true);
    expect(body.model).toBe('template');
  });
});

describe('POST /v1/ai/summarize — S5-6 KV cache', () => {
  it('cached: false on first call, cached: true on identical repeat', async () => {
    let fetchCount = 0;
    vi.stubGlobal('fetch', async () => {
      fetchCount++;
      return { ok: true, json: async () => makeBody(validText) };
    }) as any;
    const kv = new MemoryKV();
    const env = await geminiEnv(kv);
    const body1 = await summarize(
      { raw_notes: 'টেস্ট নোট', case_type: 'bail', language: 'bn' },
      { env },
    );
    const body2 = await summarize(
      { raw_notes: 'টেস্ট নোট', case_type: 'bail', language: 'bn' },
      { env },
    );
    vi.unstubAllGlobals();
    expect(body1.cached).toBe(false);
    expect(body2.cached).toBe(true);
    expect(fetchCount).toBe(1);
  });

  it('different input → cached: false, fresh provider call', async () => {
    let fetchCount = 0;
    vi.stubGlobal('fetch', async () => {
      fetchCount++;
      return { ok: true, json: async () => makeBody(validText) };
    }) as any;
    const kv = new MemoryKV();
    const env = await geminiEnv(kv);
    await summarize(
      { raw_notes: 'টেস্ট নোট ১', case_type: 'bail', language: 'bn' },
      { env },
    );
    const body2 = await summarize(
      { raw_notes: 'টেস্ট নোট ২', case_type: 'bail', language: 'bn' },
      { env },
    );
    vi.unstubAllGlobals();
    expect(body2.cached).toBe(false);
    expect(fetchCount).toBe(2);
  });

  it('fallback responses are never cached', async () => {
    vi.stubGlobal('fetch', async () => { throw new TypeError('provider down'); }) as any;
    const kv = new MemoryKV();
    const env = await geminiEnv(kv);
    const body1 = await summarize(
      { raw_notes: 'টেস্ট নোট', case_type: 'bail', language: 'bn' },
      { env },
    );
    const body2 = await summarize(
      { raw_notes: 'টেস্ট নোট', case_type: 'bail', language: 'bn' },
      { env },
    );
    vi.unstubAllGlobals();
    expect(body1.fallback_used).toBe(true);
    expect(body1.cached).toBe(false);
    expect(body2.fallback_used).toBe(true);
    expect(body2.cached).toBe(false);
  });

  it('fails open when KV is missing', async () => {
    vi.stubGlobal('fetch', async () => ({ ok: true, json: async () => makeBody(validText) }) as any);
    const env = await geminiEnv(undefined);
    const { status, body } = await summarize(
      { raw_notes: 'টেস্ট নোট', case_type: 'bail', language: 'bn' },
      { env },
    );
    vi.unstubAllGlobals();
    expect(status).toBe(200);
    expect(body.cached).toBe(false);
  });
});

describe('GET /v1/ai/health — S5-8', () => {
  it('returns provider: "gemini", reachable: boolean, latency_ms < 2000', async () => {
    const res = await app.request('/v1/ai/health', {}, await geminiEnv());
    const body = (await res.json()) as Json;
    expect(res.status).toBe(200);
    expect(body.provider).toBe('gemini');
    expect(typeof body.reachable).toBe('boolean');
    expect(typeof body.latency_ms).toBe('number');
    expect(body.latency_ms).toBeLessThan(2000);
  });
});
