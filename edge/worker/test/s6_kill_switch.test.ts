import { afterEach, describe, expect, it, vi } from 'vitest';
import app from '../src/index';
import { AiService } from '../src/services/ai_service';
import { DISCLAIMER_SUMMARY, SummaryResponseSchema } from '../src/schemas/summary';
import { DISCLAIMER_TRIAGE, TriageResponseSchema } from '../src/schemas/triage';
import { MemoryKV, authEnv, token } from './helpers';

type Json = any;

const geminiEnv = (kv: unknown = new MemoryKV()) =>
  authEnv(kv, {
    AI_PROVIDER: 'gemini',
    GOOGLE_API_KEY: 'test-key',
    HF_BASE_URL: 'https://generativelanguage.googleapis.com/v1beta',
  });

const httpFault =
  (status: number) =>
  async () =>
    ({ ok: false, status, text: async () => `{"error":{"message":"drill fault ${status}"}}` }) as any;

const throwingFault =
  (error: Error) =>
  async () => {
    throw error;
  };

const abortFault = async () => {
  const err = new Error('The operation was aborted');
  err.name = 'AbortError';
  throw err;
};

const FAULTS: Array<{ name: string; impl: () => Promise<any> }> = [
  { name: 'upstream 401 (invalid/revoked key)', impl: httpFault(401) },
  { name: 'upstream 403 (forbidden)', impl: httpFault(403) },
  { name: 'upstream 429 RESOURCE_EXHAUSTED', impl: httpFault(429) },
  { name: 'upstream 500 (outage)', impl: httpFault(500) },
  { name: 'upstream 503 (outage)', impl: httpFault(503) },
  { name: 'network reject', impl: throwingFault(new TypeError('network')) },
  { name: 'AbortError timeout', impl: abortFault },
];

async function post(route: string, body: unknown, env: Json, uid = 'client-drill') {
  const res = await app.request(route, {
    method: 'POST',
    headers: { 'content-type': 'application/json', authorization: `Bearer ${await token(uid)}` },
    body: JSON.stringify(body),
  }, env);
  return { status: res.status, body: (await res.json()) as Json };
}

function cacheWrites(kv: MemoryKV): string[] {
  return [...kv.store.keys()].filter((k) => k.startsWith('summarize:v1:'));
}

afterEach(() => {
  vi.restoreAllMocks();
  vi.unstubAllGlobals();
  vi.useRealTimers();
});

describe('S6-3 kill-switch — summarize degrades to template under every provider-down fault', () => {
  for (const fault of FAULTS) {
    it(`${fault.name} → HTTP 200 template fallback, schema-valid, never cached`, async () => {
      vi.stubGlobal('fetch', fault.impl);
      const kv = new MemoryKV();
      const { status, body } = await post(
        '/v1/ai/summarize',
        { raw_notes: 'কিল-সুইচ ড্রিল নোট', case_type: 'bail', language: 'bn' },
        await geminiEnv(kv),
      );
      expect(status).toBe(200);
      expect(() => SummaryResponseSchema.parse(body)).not.toThrow();
      expect(body.model).toBe('template');
      expect(body.fallback_used).toBe(true);
      expect(body.cached).toBe(false);
      expect(body.disclaimer_bn).toBe(DISCLAIMER_SUMMARY);
      expect(body.draft_bn.length).toBeGreaterThan(0);
      expect(cacheWrites(kv)).toHaveLength(0);
    });
  }

  it('missing GOOGLE_API_KEY and GEMINI_API_KEY → template with zero provider calls', async () => {
    const fetchSpy = vi.fn(abortFault);
    vi.stubGlobal('fetch', fetchSpy);
    const kv = new MemoryKV();
    const env = await authEnv(kv, { AI_PROVIDER: 'gemini' });
    const { status, body } = await post(
      '/v1/ai/summarize',
      { raw_notes: 'কী নেই', case_type: 'bail', language: 'bn' },
      env,
    );
    expect(status).toBe(200);
    expect(body.model).toBe('template');
    expect(body.fallback_used).toBe(true);
    expect(fetchSpy).not.toHaveBeenCalled();
    expect(cacheWrites(kv)).toHaveLength(0);
  });

  it('blank (whitespace) keys degrade via upstream rejection to template', async () => {
    vi.stubGlobal('fetch', httpFault(401));
    const kv = new MemoryKV();
    const env = await authEnv(kv, {
      AI_PROVIDER: 'gemini',
      GOOGLE_API_KEY: '   ',
      HF_BASE_URL: 'https://generativelanguage.googleapis.com/v1beta',
    });
    const { status, body } = await post(
      '/v1/ai/summarize',
      { raw_notes: 'কী ফাঁকা', case_type: 'bail', language: 'bn' },
      env,
    );
    expect(status).toBe(200);
    expect(body.model).toBe('template');
    expect(body.fallback_used).toBe(true);
    expect(cacheWrites(kv)).toHaveLength(0);
  });

  it('AiService hard timeout (never-resolving provider) → template fallback', async () => {
    vi.stubGlobal('fetch', () => new Promise(() => {}));
    const env = await geminiEnv();
    const service = new AiService(env as any, { timeoutMs: 5 });
    const result = await service.summarize({ raw_notes: 'টাইমআউট', case_type: 'bail', language: 'bn' });
    expect(result.model).toBe('template');
    expect(result.fallback_used).toBe(true);
    expect(() => SummaryResponseSchema.parse(result)).not.toThrow();
  });
});

describe('S6-3 kill-switch — triage degrades to template under every provider-down fault', () => {
  for (const fault of FAULTS) {
    it(`${fault.name} → HTTP 200 template fallback, schema-valid`, async () => {
      vi.stubGlobal('fetch', fault.impl);
      const { status, body } = await post(
        '/v1/ai/triage',
        { case_type: 'bail', answers: { arrested: 'হ্যাঁ' } },
        await geminiEnv(),
      );
      expect(status).toBe(200);
      expect(() => TriageResponseSchema.parse(body)).not.toThrow();
      expect(body.model).toBe('template');
      expect(body.fallback_used).toBe(true);
      expect(body.disclaimer_bn).toBe(DISCLAIMER_TRIAGE);
      expect(body.checklist.length).toBeGreaterThan(0);
    });
  }

  it('missing keys → triage template with zero provider calls', async () => {
    const fetchSpy = vi.fn(abortFault);
    vi.stubGlobal('fetch', fetchSpy);
    const env = await authEnv(new MemoryKV(), { AI_PROVIDER: 'gemini' });
    const { status, body } = await post('/v1/ai/triage', { case_type: 'criminal' }, env);
    expect(status).toBe(200);
    expect(body.model).toBe('template');
    expect(body.fallback_used).toBe(true);
    expect(fetchSpy).not.toHaveBeenCalled();
  });

  it('labor case_type: populated template checklist (DEF-002 fix) stays schema-valid under provider-down', async () => {
    vi.stubGlobal('fetch', throwingFault(new TypeError('provider down')));
    const { status, body } = await post(
      '/v1/ai/triage',
      { case_type: 'labor', answers: {} },
      await geminiEnv(),
    );
    expect(status).toBe(200);
    expect(() => TriageResponseSchema.parse(body)).not.toThrow();
    expect(body.case_type).toBe('labor');
    expect(body.checklist.length).toBeGreaterThan(0);
    expect(body.model).toBe('template');
    expect(body.fallback_used).toBe(true);
    expect(body.disclaimer_bn).toBe(DISCLAIMER_TRIAGE);
    expect(body.actions_bn.length).toBeGreaterThan(0);
  });

  it('AiService hard timeout on triage → template fallback', async () => {
    vi.stubGlobal('fetch', () => new Promise(() => {}));
    const env = await geminiEnv();
    const service = new AiService(env as any, { timeoutMs: 5 });
    const result = await service.triage({ case_type: 'bail', answers: {} });
    expect(result.model).toBe('template');
    expect(result.fallback_used).toBe(true);
    expect(() => TriageResponseSchema.parse(result)).not.toThrow();
  });
});

describe('S6-3 — triage parse-failure retry (TRD §7.5: one stricter-prompt retry)', () => {
  const VALID = JSON.stringify({
    case_type: 'bail',
    urgency: 'high',
    overview_bn: 'জামিনের আবেদনের জন্য কাগজপত্র প্রস্তুত করুন।',
    actions_bn: ['এফআইআর কপি সংগ্রহ করুন'],
    checklist: [{ template_id: null, item_name_bn: 'এফআইআর কপি', importance: 'high', reason_bn: 'মূল দলিল' }],
    questions_to_ask_lawyer_bn: ['পরবর্তী শুনানি কবে?'],
    disclaimer_bn: DISCLAIMER_TRIAGE,
  });
  const BAD_URGENCY = JSON.stringify({ ...JSON.parse(VALID), urgency: 'extreme' });

  function scriptedProvider(outputs: string[]) {
    const systems: string[] = [];
    const provider = {
      model: 'scripted',
      async complete(system: string) {
        systems.push(system);
        return outputs[Math.min(systems.length - 1, outputs.length - 1)];
      },
    };
    return { provider, systems };
  }

  it('schema_invalid then valid output → recovered live result after the stricter-prompt retry', async () => {
    const { provider, systems } = scriptedProvider([BAD_URGENCY, VALID]);
    const result = await new AiService({}, { triageProvider: provider }).triage({ case_type: 'bail', answers: {} });
    expect(systems).toHaveLength(2);
    expect(systems[1]).not.toBe(systems[0]);
    expect(systems[1]).toContain('high');
    expect(result.fallback_used).toBe(false);
    expect(result.model).toBe('scripted');
    expect(() => TriageResponseSchema.parse(result)).not.toThrow();
  });

  it('schema_invalid twice → template fallback with reason schema_invalid', async () => {
    vi.spyOn(console, 'warn').mockImplementation(() => {});
    const { provider } = scriptedProvider([BAD_URGENCY, BAD_URGENCY]);
    const result = await new AiService({}, { triageProvider: provider }).triage({ case_type: 'bail', answers: {} });
    expect(result.model).toBe('template');
    expect(result.fallback_used).toBe(true);
    expect(result.fallback_reason).toBe('schema_invalid');
  });

  it('provider/network errors do NOT retry → single call, immediate fallback', async () => {
    vi.spyOn(console, 'warn').mockImplementation(() => {});
    let calls = 0;
    const provider = {
      model: 'boom',
      async complete() {
        calls++;
        throw new Error('boom');
      },
    };
    const result = await new AiService({}, { triageProvider: provider }).triage({ case_type: 'bail', answers: {} });
    expect(calls).toBe(1);
    expect(result.model).toBe('template');
    expect(result.fallback_reason).toBe('provider_error');
  });

  it('normalizes urgency case/whitespace (" HIGH " → high) instead of falling back', async () => {
    const messy = JSON.stringify({ ...JSON.parse(VALID), urgency: ' HIGH ' });
    const { provider } = scriptedProvider([messy]);
    const result = await new AiService({}, { triageProvider: provider }).triage({ case_type: 'bail', answers: {} });
    expect(result.fallback_used).toBe(false);
    expect(result.urgency).toBe('high');
  });
});

describe('S6-3 kill-switch — health reports provider-down quickly', () => {
  it('missing keys → reachable: false within the 2000 ms budget', async () => {
    const start = Date.now();
    const res = await app.request(
      '/v1/ai/health',
      {},
      await authEnv(new MemoryKV(), { AI_PROVIDER: 'gemini' }),
    );
    const body = (await res.json()) as Json;
    expect(res.status).toBe(200);
    expect(body.provider).toBe('gemini');
    expect(body.reachable).toBe(false);
    expect(body.latency_ms).toBeLessThan(2000);
    expect(Date.now() - start).toBeLessThan(2000);
  });
});