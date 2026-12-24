import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import app from '../src/index';
import {
  getHitRate,
  getMetricsSnapshot,
  maybeAlertQuota,
  quotaThresholdsFrom,
  recordGeminiCall,
  recordKvWrite,
  resetMetricsForTests,
} from '../src/services/metrics';
import { MemoryKV, authEnv, token } from './helpers';

type Json = any;

const geminiEnv = (kv: unknown = new MemoryKV(), extra: Record<string, unknown> = {}) =>
  authEnv(kv, {
    AI_PROVIDER: 'gemini',
    GOOGLE_API_KEY: 'test-key',
    HF_BASE_URL: 'https://generativelanguage.googleapis.com/v1beta',
    ...extra,
  });

const validText =
  '{"draft_bn":"সারাংশ।","model":"gemini-3.5-flash-lite","prompt_version":"summary_v1","tokens":42,"fallback_used":false,"disclaimer_bn":"এটি আপনার আইনজীবীর অনুমোদন সাপেক্ষ।"}';

function geminiPayload(text: string, extra: Record<string, unknown> = {}) {
  return { candidates: [{ content: { parts: [{ text }] } }], ...extra };
}

async function summarize(body: unknown, env: Json, jwt?: string) {
  const headers: Record<string, string> = { 'content-type': 'application/json' };
  headers.authorization = `Bearer ${jwt ?? (await token('client-a'))}`;
  const res = await app.request('/v1/ai/summarize', { method: 'POST', headers, body: JSON.stringify(body) }, env);
  return { status: res.status, body: (await res.json()) as Json };
}

let logs: string[];

function parsedLogs() {
  return logs
    .map((line) => {
      try {
        return JSON.parse(line) as Json;
      } catch {
        return null;
      }
    })
    .filter((o): o is Json => o !== null);
}

const cacheLogs = () => parsedLogs().filter((o) => o.event === 'summarize_cache');
const alertLogs = () => parsedLogs().filter((o) => o.event === 'quota_alert');

beforeEach(() => {
  resetMetricsForTests();
  logs = [];
  vi.spyOn(console, 'log').mockImplementation((...args: unknown[]) => {
    logs.push(args.map((a) => (typeof a === 'string' ? a : JSON.stringify(a))).join(' '));
  });
});

afterEach(() => {
  vi.restoreAllMocks();
  vi.unstubAllGlobals();
  vi.useRealTimers();
});

describe('S6-4 summarize_cache structured log (W6-contract-freeze.md §1.2)', () => {
  it('emits exactly one log line with the six frozen keys on a live miss', async () => {
    vi.stubGlobal('fetch', async () => ({ ok: true, json: async () => geminiPayload(validText) }) as any);
    const { status, body } = await summarize(
      { raw_notes: 'হিয়ারিং নোট এক', case_type: 'bail', language: 'bn' },
      await geminiEnv(),
    );
    expect(status).toBe(200);
    expect(body.cached).toBe(false);
    expect(cacheLogs()).toHaveLength(1);
    const entry = cacheLogs()[0];
    expect(Object.keys(entry).sort()).toEqual(['case_type', 'event', 'hit', 'latency_ms', 'model', 'prompt_version']);
    expect(entry.event).toBe('summarize_cache');
    expect(entry.hit).toBe(false);
    expect(typeof entry.latency_ms).toBe('number');
    expect(entry.model).toBe('gemini-3.5-flash-lite');
    expect(entry.prompt_version).toBe('summary_v1');
    expect(entry.case_type).toBe('bail');
  });

  it('emits exactly one log line with hit: true on a cache hit', async () => {
    vi.stubGlobal('fetch', async () => ({ ok: true, json: async () => geminiPayload(validText) }) as any);
    const env = await geminiEnv();
    const bodyIn = { raw_notes: 'হিয়ারিং নোট দুই', case_type: 'criminal', language: 'bn' };
    await summarize(bodyIn, env);
    await summarize(bodyIn, env);
    expect(cacheLogs()).toHaveLength(2);
    expect(cacheLogs()[1].hit).toBe(true);
    expect(cacheLogs()[1].case_type).toBe('criminal');
  });

  it('emits exactly one log line with hit: false and model template on fallback', async () => {
    vi.stubGlobal('fetch', async () => {
      throw new TypeError('provider down');
    }) as any;
    const kv = new MemoryKV();
    const { status, body } = await summarize(
      { raw_notes: 'হিয়ারিং নোট তিন', case_type: 'bail', language: 'bn' },
      await geminiEnv(kv),
    );
    expect(status).toBe(200);
    expect(body.model).toBe('template');
    expect(body.fallback_used).toBe(true);
    expect(cacheLogs()).toHaveLength(1);
    expect(cacheLogs()[0]).toMatchObject({ hit: false, model: 'template' });
    expect([...kv.store.keys()].filter((k) => k.startsWith('summarize:v1:'))).toHaveLength(0);
  });

  it('log line carries zero PII, zero uid, zero notes text, zero API keys', async () => {
    vi.stubGlobal('fetch', async () => ({ ok: true, json: async () => geminiPayload(validText) }) as any);
    await summarize(
      {
        raw_notes: 'গ্রেপ্তার: ফোন 01712345678, নিড 1234567890123, গুপ্ত তথ্য হিয়ারিং-নোট',
        case_type: 'bail',
        language: 'bn',
      },
      await geminiEnv(),
    );
    expect(cacheLogs()).toHaveLength(1);
    const joined = logs.join('\n');
    expect(joined).not.toContain('01712345678');
    expect(joined).not.toContain('1234567890123');
    expect(joined).not.toContain('client-a');
    expect(joined).not.toContain('test-key');
    expect(joined).not.toContain('হিয়ারিং');
    expect(joined).not.toContain('raw_notes');
    expect(joined).not.toContain('draft_bn');
  });
});

describe('S6-4 in-memory hit-rate tracking (zero per-hit KV write amplification)', () => {
  it('computes hit_rate = hits/total and counts only real KV writes', async () => {
    vi.stubGlobal('fetch', async () => ({ ok: true, json: async () => geminiPayload(validText) }) as any);
    const env = await geminiEnv();
    const a = { raw_notes: 'নোট এ', case_type: 'bail', language: 'bn' };
    const b = { raw_notes: 'নোট বি', case_type: 'family', language: 'bn' };
    await summarize(a, env);
    await summarize(a, env);
    await summarize(b, env);
    expect(getHitRate()).toBeCloseTo(1 / 3, 10);
    const snap = getMetricsSnapshot();
    expect(snap.summarize_total).toBe(3);
    expect(snap.summarize_hits).toBe(1);
    expect(snap.kv_writes_today).toBe(2);
    expect(snap.gemini_calls_today).toBe(2);
  });

  it('health exposes additive metrics without breaking S5-8 fields', async () => {
    vi.stubGlobal('fetch', async () => ({ ok: true, json: async () => geminiPayload(validText) }) as any);
    const env = await geminiEnv();
    const a = { raw_notes: 'নোট সি', case_type: 'bail', language: 'bn' };
    await summarize(a, env);
    await summarize(a, env);
    const res = await app.request('/v1/ai/health', {}, await authEnv());
    const body = (await res.json()) as Json;
    expect(res.status).toBe(200);
    expect(body.provider).toBe('gemini');
    expect(typeof body.reachable).toBe('boolean');
    expect(typeof body.latency_ms).toBe('number');
    expect(body.latency_ms).toBeLessThan(2000);
    expect(body.cache_hit_rate).toBeCloseTo(0.5, 10);
    expect(typeof body.kv_writes_today).toBe('number');
    expect(typeof body.gemini_calls_today).toBe('number');
  });
});

describe('S6-4 quota alerts (80% threshold, dedup, UTC day rollover)', () => {
  it('defaults: QUOTA_WARN_PCT 80, GEMINI_DAILY_QUOTA 1500, KV_DAILY_WRITE_QUOTA 1000', () => {
    expect(quotaThresholdsFrom(undefined)).toEqual({ warnPct: 80, geminiDailyQuota: 1500, kvDailyWriteQuota: 1000 });
    expect(quotaThresholdsFrom({})).toEqual({ warnPct: 80, geminiDailyQuota: 1500, kvDailyWriteQuota: 1000 });
    expect(quotaThresholdsFrom({ QUOTA_WARN_PCT: '55', GEMINI_DAILY_QUOTA: '200', KV_DAILY_WRITE_QUOTA: '300' })).toEqual({
      warnPct: 55,
      geminiDailyQuota: 200,
      kvDailyWriteQuota: 300,
    });
    expect(quotaThresholdsFrom({ QUOTA_WARN_PCT: 'abc', GEMINI_DAILY_QUOTA: '0', KV_DAILY_WRITE_QUOTA: '-5' })).toEqual({
      warnPct: 80,
      geminiDailyQuota: 1500,
      kvDailyWriteQuota: 1000,
    });
  });

  it('gemini_daily alert fires at >= 80% with the frozen fields, deduped per day', async () => {
    vi.stubGlobal('fetch', async () => ({ ok: true, json: async () => geminiPayload(validText) }) as any);
    const env = await geminiEnv(new MemoryKV(), { GEMINI_DAILY_QUOTA: '2' });
    await summarize({ raw_notes: 'কোটা এক', case_type: 'bail', language: 'bn' }, env);
    expect(alertLogs()).toHaveLength(0);
    await summarize({ raw_notes: 'কোটা দুই', case_type: 'bail', language: 'bn' }, env);
    expect(alertLogs()).toHaveLength(1);
    expect(alertLogs()[0]).toMatchObject({
      event: 'quota_alert',
      severity: 'warning',
      resource: 'gemini_daily',
      used: 2,
      limit: 2,
      usage_pct: 100,
      threshold_pct: 80,
    });
    await summarize({ raw_notes: 'কোটা তিন', case_type: 'bail', language: 'bn' }, env);
    expect(alertLogs()).toHaveLength(1);
  });

  it('summarize_kv alert fires at >= 80% of KV_DAILY_WRITE_QUOTA', async () => {
    vi.stubGlobal('fetch', async () => ({ ok: true, json: async () => geminiPayload(validText) }) as any);
    const env = await geminiEnv(new MemoryKV(), { KV_DAILY_WRITE_QUOTA: '1' });
    await summarize({ raw_notes: 'কেভি এক', case_type: 'bail', language: 'bn' }, env);
    expect(alertLogs()).toHaveLength(1);
    expect(alertLogs()[0]).toMatchObject({
      event: 'quota_alert',
      severity: 'warning',
      resource: 'summarize_kv',
      used: 1,
      limit: 1,
      usage_pct: 100,
      threshold_pct: 80,
    });
  });

  it('honors a custom QUOTA_WARN_PCT (fires at 50, silent at 90)', async () => {
    vi.stubGlobal('fetch', async () => ({ ok: true, json: async () => geminiPayload(validText) }) as any);
    const env50 = await geminiEnv(new MemoryKV(), { QUOTA_WARN_PCT: '50', GEMINI_DAILY_QUOTA: '4' });
    await summarize({ raw_notes: 'বাহন এক', case_type: 'bail', language: 'bn' }, env50);
    await summarize({ raw_notes: 'বাহন দুই', case_type: 'bail', language: 'bn' }, env50);
    expect(alertLogs()).toHaveLength(1);
    expect(alertLogs()[0]).toMatchObject({ resource: 'gemini_daily', used: 2, limit: 4, usage_pct: 50, threshold_pct: 50 });

    resetMetricsForTests();
    logs = [];
    const env90 = await geminiEnv(new MemoryKV(), { QUOTA_WARN_PCT: '90', GEMINI_DAILY_QUOTA: '4' });
    await summarize({ raw_notes: 'বাহন তিন', case_type: 'bail', language: 'bn' }, env90);
    await summarize({ raw_notes: 'বাহন চার', case_type: 'bail', language: 'bn' }, env90);
    expect(alertLogs()).toHaveLength(0);
  });

  it('dedupes per (resource, utc_day, threshold) and resets counters on UTC day rollover', () => {
    const env = { GEMINI_DAILY_QUOTA: '2' };
    const day1 = Date.UTC(2026, 11, 21, 10, 0, 0);
    const day2 = day1 + 25 * 60 * 60 * 1000;

    recordGeminiCall(day1);
    recordGeminiCall(day1);
    maybeAlertQuota(env, day1);
    maybeAlertQuota(env, day1);
    expect(alertLogs()).toHaveLength(1);

    maybeAlertQuota(env, day2);
    expect(alertLogs()).toHaveLength(1);
    expect(getMetricsSnapshot(day2).gemini_calls_today).toBe(0);

    recordGeminiCall(day2);
    recordGeminiCall(day2);
    maybeAlertQuota(env, day2);
    expect(alertLogs()).toHaveLength(2);
    expect(alertLogs()[1]).toMatchObject({ resource: 'gemini_daily', used: 2, limit: 2 });

    recordKvWrite(day2);
    expect(getMetricsSnapshot(day2).kv_writes_today).toBe(1);
  });
});

describe('S6-4 zero unhandled 429 crashes + worker rate-limit envelope', () => {
  it('upstream Gemini 429 on summarize → 200 template, fallback counted, never cached', async () => {
    let calls = 0;
    vi.stubGlobal('fetch', async () => {
      calls++;
      return { ok: false, status: 429, text: async () => '{"error":{"status":"RESOURCE_EXHAUSTED"}}' } as any;
    });
    const kv = new MemoryKV();
    const { status, body } = await summarize(
      { raw_notes: 'কোটা চার', case_type: 'bail', language: 'bn' },
      await geminiEnv(kv),
    );
    expect(status).toBe(200);
    expect(calls).toBe(2);
    expect(body).toMatchObject({ model: 'template', fallback_used: true, cached: false });
    expect(getMetricsSnapshot().fallbacks_today).toBe(1);
    expect([...kv.store.keys()].filter((k) => k.startsWith('summarize:v1:'))).toHaveLength(0);
    expect(cacheLogs()).toHaveLength(1);
    expect(cacheLogs()[0]).toMatchObject({ hit: false, model: 'template' });
  });

  it('worker rateLimit breach returns the TRD §6.7 429 envelope', async () => {
    const kv = new MemoryKV();
    kv.store.set('rate:client-a:summary', JSON.stringify(Array.from({ length: 20 }, () => Date.now())));
    const { status, body } = await summarize(
      { raw_notes: 'সীমা পরীক্ষা', case_type: 'bail', language: 'bn' },
      await geminiEnv(kv),
    );
    expect(status).toBe(429);
    expect(body.error.code).toBe('rate_limited');
    expect(body.error.retryable).toBe(true);
    expect(typeof body.error.reset_at).toBe('string');
    expect(body.error.request_id).toBeTruthy();
    expect(body.error.message_bn).toBeTruthy();
  });
});

describe('S6-4 R3 usageMetadata telemetry (tokens) without breaking the word-count contract', () => {
  it('parses tokens from usageMetadata.totalTokenCount', async () => {
    vi.stubGlobal(
      'fetch',
      async () => ({ ok: true, json: async () => geminiPayload(validText, { usageMetadata: { totalTokenCount: 999 } }) }) as any,
    );
    const { body } = await summarize(
      { raw_notes: 'টোকেন এক', case_type: 'bail', language: 'bn' },
      await geminiEnv(),
    );
    expect(body.tokens).toBe(999);
    expect(body.fallback_used).toBe(false);
  });

  it('falls back to candidatesTokenCount, then to the model JSON tokens, then 0', async () => {
    vi.stubGlobal(
      'fetch',
      async () => ({ ok: true, json: async () => geminiPayload(validText, { usageMetadata: { candidatesTokenCount: 77 } }) }) as any,
    );
    const first = await summarize({ raw_notes: 'টোকেন দুই', case_type: 'bail', language: 'bn' }, await geminiEnv());
    expect(first.body.tokens).toBe(77);

    resetMetricsForTests();
    vi.stubGlobal('fetch', async () => ({ ok: true, json: async () => geminiPayload(validText) }) as any);
    const second = await summarize({ raw_notes: 'টোকেন তিন', case_type: 'bail', language: 'bn' }, await geminiEnv());
    expect(second.body.tokens).toBe(42);

    const noTokensText =
      '{"draft_bn":"স।","model":"gemini-3.5-flash-lite","prompt_version":"summary_v1","fallback_used":false,"disclaimer_bn":"এটি আপনার আইনজীবীর অনুমোদন সাপেক্ষ।"}';
    resetMetricsForTests();
    vi.stubGlobal('fetch', async () => ({ ok: true, json: async () => geminiPayload(noTokensText) }) as any);
    const third = await summarize({ raw_notes: 'টোকেন চার', case_type: 'bail', language: 'bn' }, await geminiEnv());
    expect(third.body.tokens).toBe(0);
  });

  it('enforces word_count <= 120 even when usageMetadata is present', async () => {
    const longDraft = Array.from({ length: 130 }, (_, i) => `শব্দ${i + 1}`).join(' ');
    const longText = JSON.stringify({
      draft_bn: longDraft,
      model: 'gemini-3.5-flash-lite',
      prompt_version: 'summary_v1',
      tokens: 10,
      fallback_used: false,
      disclaimer_bn: 'এটি আপনার আইনজীবীর অনুমোদন সাপেক্ষ।',
    });
    let calls = 0;
    vi.stubGlobal(
      'fetch',
      async () => {
        calls++;
        return { ok: true, json: async () => geminiPayload(longText, { usageMetadata: { totalTokenCount: 500 } }) } as any;
      },
    );
    const { status, body } = await summarize(
      { raw_notes: 'দীর্ঘ নোট', case_type: 'bail', language: 'bn' },
      await geminiEnv(),
    );
    expect(status).toBe(200);
    expect(calls).toBe(2);
    expect(body.model).toBe('template');
    expect(body.fallback_used).toBe(true);
  });

  it('prefers totalTokenCount over candidatesTokenCount when both present', async () => {
    vi.stubGlobal(
      'fetch',
      async () => ({ ok: true, json: async () => geminiPayload(validText, { usageMetadata: { totalTokenCount: 999, candidatesTokenCount: 77 } }) }) as any,
    );
    const { body } = await summarize(
      { raw_notes: 'টোকেন অগ্রাধিকার পরীক্ষা', case_type: 'bail', language: 'bn' },
      await geminiEnv(),
    );
    expect(body.tokens).toBe(999);
  });

  it('malformed usageMetadata never throws and falls through to the model-JSON tokens chain', async () => {
    vi.stubGlobal(
      'fetch',
      async () => ({ ok: true, json: async () => geminiPayload(validText, { usageMetadata: { totalTokenCount: 'oops', candidatesTokenCount: -5 } }) }) as any,
    );
    const first = await summarize(
      { raw_notes: 'টোকেন ভুল এক', case_type: 'bail', language: 'bn' },
      await geminiEnv(),
    );
    expect(first.status).toBe(200);
    expect(first.body.tokens).toBe(42);

    resetMetricsForTests();
    vi.stubGlobal(
      'fetch',
      async () => ({ ok: true, json: async () => geminiPayload(validText, { usageMetadata: 'junk' }) }) as any,
    );
    const second = await summarize(
      { raw_notes: 'টোকেন ভুল দুই', case_type: 'bail', language: 'bn' },
      await geminiEnv(),
    );
    expect(second.body.tokens).toBe(42);
  });
});