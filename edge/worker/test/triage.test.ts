import { readFileSync } from 'node:fs';
import { afterEach, describe, expect, it, vi } from 'vitest';
import app from '../src/index';
import { AiService, TemplateAIService } from '../src/services/ai_service';
import { MockTriageProvider } from '../src/services/providers/mock';
import type { TriageProvider } from '../src/services/providers/types';
import {
  CASE_TYPES,
  DISCLAIMER_TRIAGE,
  TEMPLATES,
  TEMPLATE_ITEMS,
  TriageResponseSchema,
  type CaseType,
} from '../src/schemas/triage';
import { BrokenKV, MemoryKV, authEnv, token } from './helpers';

type Json = Record<string, any>;

async function triage(body: unknown, opts: { jwt?: string | null; env?: Json } = {}) {
  const headers: Record<string, string> = { 'content-type': 'application/json' };
  const jwt = opts.jwt === undefined ? await token('client-a') : opts.jwt;
  if (jwt) headers.authorization = `Bearer ${jwt}`;
  const res = await app.request(
    '/v1/ai/triage',
    { method: 'POST', headers, body: typeof body === 'string' ? body : JSON.stringify(body) },
    opts.env ?? (await authEnv()),
  );
  return { status: res.status, body: (await res.json()) as Json };
}

/** A provider that replays canned outputs and records what it was sent. */
function scripted(outputs: Array<string | Error>): TriageProvider & { calls: string[] } {
  const calls: string[] = [];
  return {
    model: 'scripted',
    calls,
    async complete(_system: string, user: string) {
      calls.push(user);
      const next = outputs[Math.min(calls.length - 1, outputs.length - 1)];
      if (next instanceof Error) throw next;
      return next;
    },
  };
}

const service = (provider: TriageProvider | null) => new AiService({}, { triageProvider: provider });

function validOutput(overrides: Json = {}): string {
  return JSON.stringify({
    case_type: 'bail',
    urgency: 'high',
    overview_bn: 'জামিনের আবেদনের জন্য কাগজপত্র প্রস্তুত করুন।',
    actions_bn: ['এফআইআর কপি সংগ্রহ করুন'],
    checklist: [{ template_id: null, item_name_bn: 'এফআইআর কপি', importance: 'high', reason_bn: 'মূল দলিল' }],
    questions_to_ask_lawyer_bn: ['পরবর্তী শুনানি কবে?'],
    disclaimer_bn: DISCLAIMER_TRIAGE,
    ...overrides,
  });
}

/** checklist_templates rows parsed from db/seed.sql (read-only; Lane A owns it). */
function seedTemplates(): Record<string, Array<[string, string, string]>> {
  const sql = readFileSync(new URL('../../../db/seed.sql', import.meta.url), 'utf8');
  const block = sql.slice(sql.indexOf('insert into checklist_templates'));
  const rows = block.slice(0, block.indexOf(';'));
  const out: Record<string, Array<[string, string, string]>> = {};
  const row = /\(\s*'(\w+)',\s*'([^']+)',\s*'[^']*',\s*'(high|medium|low)',\s*'([^']*)',\s*\d+\s*\)/g;
  for (const [, caseType, name, importance, purpose] of rows.matchAll(row)) {
    (out[caseType] ??= []).push([name, importance, purpose]);
  }
  return out;
}

afterEach(() => {
  vi.useRealTimers();
  vi.restoreAllMocks();
});

describe('POST /v1/ai/triage — pipeline order (TRD §6.4)', () => {
  it('401 unauthenticated without a token', async () => {
    const { status, body } = await triage({ case_type: 'bail' }, { jwt: null });
    expect(status).toBe(401);
    expect(body.error).toMatchObject({ code: 'unauthenticated', retryable: false });
  });

  it('200 with a valid token and a schema-valid mock result', async () => {
    const { status, body } = await triage({ case_type: 'bail', answers: { arrested: true } });
    expect(status).toBe(200);
    expect(() => TriageResponseSchema.parse(body)).not.toThrow();
    expect(body).toMatchObject({ model: 'mock', fallback_used: false, cached: false });
  });

  it.each([
    ['unknown case_type', { case_type: 'nope' }],
    ['array answers', { case_type: 'bail', answers: ['a'] }],
    ['string answers', { case_type: 'bail', answers: 'x' }],
    ['malformed JSON', '{"case_type":'],
  ])('400 invalid_request envelope for %s', async (_label, body) => {
    const { status, body: res } = await triage(body);
    expect(status).toBe(400);
    expect(res.error).toMatchObject({
      code: 'invalid_request',
      message_bn: 'অনুরোধটি সঠিক নয়।',
      retryable: false,
    });
    expect(res.error.request_id).toBeTruthy();
  });

  it('the 11th call in 24 h is 429 rate_limited with a future reset_at', async () => {
    const env = await authEnv(new MemoryKV());
    const jwt = await token('client-limit');
    for (let i = 0; i < 10; i++) {
      expect((await triage({ case_type: 'bail' }, { jwt, env })).status).toBe(200);
    }
    const { status, body } = await triage({ case_type: 'bail' }, { jwt, env });
    expect(status).toBe(429);
    expect(body.error).toMatchObject({ code: 'rate_limited', retryable: true });
    expect(Date.parse(body.error.reset_at)).toBeGreaterThan(Date.now());
  });

  it('fails open when KV is down or missing', async () => {
    vi.spyOn(console, 'warn').mockImplementation(() => {});
    expect((await triage({ case_type: 'bail' }, { env: await authEnv(new BrokenKV()) })).status).toBe(200);
    expect((await triage({ case_type: 'bail' }, { env: await authEnv(undefined) })).status).toBe(200);
  });

  it('never returns 5xx when the real provider fails', async () => {
    vi.spyOn(console, 'warn').mockImplementation(() => {});
    vi.stubGlobal('fetch', async () => {
      throw new TypeError('provider down');
    });
    const env = await authEnv(new MemoryKV(), { AI_PROVIDER: 'local', LOCAL_LLM_URL: 'http://localhost:8080' });
    const { status, body } = await triage({ case_type: 'family' }, { env });
    vi.unstubAllGlobals();
    expect(status).toBe(200);
    expect(body).toMatchObject({ model: 'template', fallback_used: true, case_type: 'family' });
  });
});

describe('AiService.triage — output guards (TRD §7.2, §7.5)', () => {
  it('mock output: non-template and invalid-importance items are dropped', async () => {
    const result = await service(new MockTriageProvider()).triage({ case_type: 'bail', answers: {} });
    expect(() => TriageResponseSchema.parse(result)).not.toThrow();
    expect(result.checklist.map((i) => i.item_name_bn)).toEqual(TEMPLATE_ITEMS.bail);
    for (const item of result.checklist) expect(['high', 'medium', 'low']).toContain(item.importance);
    expect(result).toMatchObject({ model: 'mock', fallback_used: false, disclaimer_bn: DISCLAIMER_TRIAGE });
    expect(result.flagged).toBeUndefined();
  });

  it('the mock really emits one non-template and one invalid item', async () => {
    const raw = JSON.parse(await new MockTriageProvider().complete('', JSON.stringify({ case_type: 'bail' })));
    const names = raw.checklist.map((i: Json) => i.item_name_bn);
    expect(names.some((n: string) => !TEMPLATE_ITEMS.bail.includes(n))).toBe(true);
    expect(raw.checklist.some((i: Json) => !['high', 'medium', 'low'].includes(i.importance))).toBe(true);
  });

  it('injects the disclaimer and caps actions at 5 and items at 15', async () => {
    const many = Array.from({ length: 20 }, (_, i) => `ধাপ ${i}`);
    const items = Array.from({ length: 20 }, () => ({
      template_id: null, item_name_bn: 'অতিরিক্ত', importance: 'low', reason_bn: 'কারণ', ai_extra: true,
    }));
    const result = await service(scripted([validOutput({ disclaimer_bn: '', actions_bn: many, checklist: items })]))
      .triage({ case_type: 'bail', answers: {} });
    expect(result.disclaimer_bn).toBe(DISCLAIMER_TRIAGE);
    expect(result.actions_bn).toHaveLength(5);
    expect(result.checklist).toHaveLength(15);
  });

  it.each([
    ['provider throws', [new Error('boom')]],
    ['non-JSON output', ['not json']],
    ['schema failure', [validOutput({ urgency: 'extreme' })]],
    ['missing overview', [validOutput({ overview_bn: undefined })]],
  ])('%s gives the template fallback', async (_label, outputs) => {
    vi.spyOn(console, 'warn').mockImplementation(() => {});
    const result = await service(scripted(outputs as Array<string | Error>)).triage({ case_type: 'bail', answers: {} });
    expect(result).toMatchObject(new TemplateAIService().triage('bail'));
    expect(result.fallback_used).toBe(true);
    expect(result.fallback_reason).toBeDefined();
  });

  it('a provider slower than 30 s gives the template fallback', async () => {
    vi.useFakeTimers();
    vi.spyOn(console, 'warn').mockImplementation(() => {});
    const never: TriageProvider = { model: 'slow', complete: () => new Promise(() => {}) };
    const pending = service(never).triage({ case_type: 'bail', answers: {} });
    await vi.advanceTimersByTimeAsync(30_000);
    const result = await pending;
    expect(result).toMatchObject({ model: 'template', fallback_used: true });
  });

  it('a banned phrase once is regenerated; the clean result is returned', async () => {
    const provider = scripted([validOutput({ overview_bn: 'আপনি জামিন পাবেন' }), validOutput()]);
    const result = await service(provider).triage({ case_type: 'bail', answers: {} });
    expect(provider.calls).toHaveLength(2);
    expect(result).toMatchObject({ model: 'scripted', fallback_used: false });
    expect(result.flagged).toBeUndefined();
  });

  it('a banned phrase twice returns the template with flagged: true', async () => {
    vi.spyOn(console, 'warn').mockImplementation(() => {});
    const provider = scripted([validOutput({ actions_bn: ['আপনার করা উচিত আপস'] })]);
    const result = await service(provider).triage({ case_type: 'bail', answers: {} });
    expect(provider.calls).toHaveLength(2);
    expect(result).toMatchObject({ model: 'template', fallback_used: true, flagged: true });
  });
});

describe('AiService.triage — PII redaction (TRD §6.4 step 4)', () => {
  const answers = {
    story: 'ভাই রহিম গ্রেপ্তার, ফোন 01712345678',
    nested: { ids: ['NID 1234567890123'], age: 34 },
  };

  it('phones, NIDs and names never reach the provider and are restored', async () => {
    const provider = scripted([
      validOutput({ overview_bn: '[NAME_1] এর জন্য [PHONE] নম্বরে যোগাযোগ করুন।' }),
    ]);
    const result = await service(provider).triage({ case_type: 'bail', answers, names: ['রহিম'] });

    const sent = provider.calls[0];
    for (const pii of ['01712345678', '1234567890123', 'রহিম']) expect(sent).not.toContain(pii);
    expect(sent).toContain('[PHONE]');
    expect(sent).toContain('[NID]');
    expect(sent).toContain('[NAME_1]');
    expect(JSON.parse(sent).answers.nested.age).toBe(34);
    expect(result.overview_bn).toBe('রহিম এর জন্য 01712345678 নম্বরে যোগাযোগ করুন।');
  });

  it('the degraded log carries no answer text or PII', async () => {
    const warn = vi.spyOn(console, 'warn').mockImplementation(() => {});
    await service(scripted([new Error('boom 01712345678')])).triage({ case_type: 'bail', answers });
    expect(warn).toHaveBeenCalledWith('triage_degraded', expect.objectContaining({ case_type: 'bail' }));
    const logged = JSON.stringify(warn.mock.calls);
    for (const pii of ['01712345678', '1234567890123', 'রহিম']) expect(logged).not.toContain(pii);
  });
});

describe('templates — single source of truth (db/seed.sql)', () => {
  const seed = seedTemplates();

  it.each(CASE_TYPES)('%s matches the seeded checklist_templates rows', (caseType: CaseType) => {
    const expected = seed[caseType] ?? [];
    expect(TEMPLATES[caseType].map((t) => [t.item_name_bn, t.importance, t.reason_bn])).toEqual(expected);
  });

  it.each(CASE_TYPES)('%s fallback items are that case type’s template items', (caseType: CaseType) => {
    const fallback = new TemplateAIService().triage(caseType);
    expect(() => TriageResponseSchema.parse(fallback)).not.toThrow();
    expect(fallback.checklist.map((i) => i.item_name_bn)).toEqual(TEMPLATE_ITEMS[caseType]);
    expect(fallback).toMatchObject({ case_type: caseType, model: 'template', fallback_used: true });
  });
});
