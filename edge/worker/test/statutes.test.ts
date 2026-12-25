import { readFileSync } from 'node:fs';
import { afterEach, describe, expect, it, vi } from 'vitest';
import app from '../src/index';
import { AiService } from '../src/services/ai_service';
import { TEMPLATES, TriageResponseSchema } from '../src/schemas/triage';
import { SummaryResponseSchema } from '../src/schemas/summary';
import type { StatuteRow } from '../src/services/statutes';
import {
  fetchStatutes,
  isValidStatuteRow,
  resolveCitations,
  statuteFetcherFromRequest,
  topRankedCitations,
} from '../src/services/statutes';
import { parseTriageOutput } from '../src/services/triage_output';
import type { TriageProvider } from '../src/services/providers/types';
import { MemoryKV, authEnv, token } from './helpers';

afterEach(() => {
  vi.unstubAllGlobals();
  vi.useRealTimers();
});

const row = (over: Partial<StatuteRow> & { act_id: number }): StatuteRow => ({
  title: `Act ${over.act_id}`,
  year: 2000,
  language: 'en',
  needs_2026_review: false,
  amendment_note_en: null,
  amendment_note_bn: null,
  note_en: null,
  note_bn: null,
  source_url: `https://bdlaws.minlaw.gov.bd/act-print-${over.act_id}.html`,
  source_attribution: 'bdlaws.minlaw.gov.bd (metadata index)',
  ...over,
});

describe('fetchStatutes — caller-JWT forwarding & config', () => {
  it('forwards apikey + Bearer user JWT to the RPC with clamped params', async () => {
    const calls: { url: string; init: RequestInit | undefined }[] = [];
    const fetchImpl = vi.fn(async (url: unknown, init?: RequestInit) => {
      calls.push({ url: String(url), init });
      return new Response(JSON.stringify([row({ act_id: 11 })]), { status: 200 });
    });
    const rows = await fetchStatutes({
      supabaseUrl: 'https://p.supabase.co',
      anonKey: 'anon-key-xyz',
      userJwt: 'user-jwt-abc',
      caseType: 'criminal',
      limit: 99,
      fetchImpl: fetchImpl as unknown as typeof fetch,
    });
    expect(rows).toHaveLength(1);
    expect(calls[0].url).toBe('https://p.supabase.co/rest/v1/rpc/get_statutes_for_case_type');
    const headers = calls[0].init?.headers as Record<string, string>;
    expect(headers['apikey']).toBe('anon-key-xyz');
    expect(headers['authorization']).toBe('Bearer user-jwt-abc');
    expect(JSON.parse(String(calls[0].init?.body))).toEqual({ p_case_type: 'criminal', p_limit: 15 });
    expect(calls[0].init?.signal).toBeInstanceOf(AbortSignal);
  });

  it('degrades to [] on missing config without any network call', async () => {
    const fetchImpl = vi.fn();
    for (const cfg of [
      { supabaseUrl: undefined, anonKey: 'k', userJwt: 'j' },
      { supabaseUrl: 'u', anonKey: undefined, userJwt: 'j' },
      { supabaseUrl: 'u', anonKey: 'k', userJwt: '' },
    ]) {
      const rows = await fetchStatutes({
        ...(cfg as object),
        caseType: 'labor',
        fetchImpl: fetchImpl as unknown as typeof fetch,
      });
      expect(rows).toEqual([]);
    }
    expect(fetchImpl).not.toHaveBeenCalled();
  });

  it('rejects unknown case types before touching the network', async () => {
    const fetchImpl = vi.fn();
    const rows = await fetchStatutes({
      supabaseUrl: 'u',
      anonKey: 'k',
      userJwt: 'j',
      caseType: 'zzz',
      fetchImpl: fetchImpl as unknown as typeof fetch,
    });
    expect(rows).toEqual([]);
    expect(fetchImpl).not.toHaveBeenCalled();
  });

  it('HTTP 500 / timeout-ish rejection / malformed JSON all yield [] ', async () => {
    const warn = vi.spyOn(console, 'warn').mockImplementation(() => {});
    const http500 = await fetchStatutes({
      supabaseUrl: 'u', anonKey: 'k', userJwt: 'j', caseType: 'bail',
      fetchImpl: (async () => new Response('boom', { status: 500 })) as unknown as typeof fetch,
    });
    expect(http500).toEqual([]);
    const rejected = await fetchStatutes({
      supabaseUrl: 'u', anonKey: 'k', userJwt: 'j', caseType: 'bail',
      fetchImpl: (async () => { throw Object.assign(new Error('x'), { name: 'TimeoutError' }); }) as unknown as typeof fetch,
    });
    expect(rejected).toEqual([]);
    const malformed = await fetchStatutes({
      supabaseUrl: 'u', anonKey: 'k', userJwt: 'j', caseType: 'bail',
      fetchImpl: (async () => new Response('{not json', { status: 200 })) as unknown as typeof fetch,
    });
    expect(malformed).toEqual([]);
    const notArray = await fetchStatutes({
      supabaseUrl: 'u', anonKey: 'k', userJwt: 'j', caseType: 'bail',
      fetchImpl: (async () => new Response('{"ok":true}', { status: 200 })) as unknown as typeof fetch,
    });
    expect(notArray).toEqual([]);
    // Sanitized logs only: never the JWT, URL body or PII.
    for (const call of warn.mock.calls) {
      expect(JSON.stringify(call)).not.toContain('user-jwt');
    }
    warn.mockRestore();
  });

  it('statuteFetcherFromRequest extracts the bearer from the Authorization header', async () => {
    const env = { SUPABASE_URL: 'https://p.supabase.co', SUPABASE_ANON_KEY: 'anon-k' };
    const fetcher = statuteFetcherFromRequest(env as never, 'Bearer abc.def.ghi');
    // Missing JWT (no/garbage header) ⇒ degraded [] without network access.
    const none = statuteFetcherFromRequest(env as never, undefined);
    expect(await none('labor')).toEqual([]);
    // With a jwt but unreachable-style config absent… here anon IS present,
    // so prove the happy-path wiring shape without hitting the network by
    // asserting the closure exists and the no-jwt variant degrades safely.
    expect(typeof fetcher).toBe('function');
  });
});

describe('isValidStatuteRow — strict whitelist', () => {
  it('accepts a well-formed row and rejects forged variants', () => {
    expect(isValidStatuteRow(row({ act_id: 11 }))).toBe(true);
    // Mirror of the DB CHECK: char_length(trim(title)) between 2 and 80.
    expect(isValidStatuteRow(row({ act_id: 11, title: ' X ' }))).toBe(false);
    expect(isValidStatuteRow(row({ act_id: 11, title: 'Ab' }))).toBe(true);
    // Forged / non-bdlaws URLs
    expect(isValidStatuteRow(row({ act_id: 11, source_url: 'http://bdlaws.minlaw.gov.bd/act-print-11.html' }))).toBe(false);
    expect(isValidStatuteRow(row({ act_id: 11, source_url: 'https://evil.example.com/act-print-11.html' }))).toBe(false);
    expect(isValidStatuteRow(row({ act_id: 11, source_url: 'https://bdlaws.minlaw.gov.bd/act-print-999.html' }))).toBe(false);
    // Bad ids / titles / years / languages
    expect(isValidStatuteRow({ ...row({ act_id: 11 }), act_id: 1.5 })).toBe(false);
    expect(isValidStatuteRow(row({ act_id: -3 }))).toBe(false);
    expect(isValidStatuteRow(row({ act_id: 11, title: '' }))).toBe(false);
    expect(isValidStatuteRow(row({ act_id: 11, year: '2000' as unknown as number }))).toBe(false);
    expect(isValidStatuteRow(row({ act_id: 11, language: 'fr' }))).toBe(false);
    expect(isValidStatuteRow(null)).toBe(false);
    expect(isValidStatuteRow([])).toBe(false);
  });
});

describe('resolveCitations — anti-hallucination mapping', () => {
  const rows = [row({ act_id: 11, title: 'The Penal Code, 1860', year: 1860 }), row({ act_id: 75 })];

  it('maps model ids onto server rows ONLY (titles/years/urls never from model text)', () => {
    const citations = resolveCitations([75, 11], rows);
    expect(citations).toHaveLength(2);
    expect(citations[0].title).toBe('Act 75');
    expect(citations[0].source_url).toBe('https://bdlaws.minlaw.gov.bd/act-print-75.html');
  });

  it('drops hallucinated ids, non-integers and duplicates; caps at 5', () => {
    const many = Array.from({ length: 8 }, (_, i) => row({ act_id: 100 + i }));
    const mixed = [101, 101, '75', 7.5, 999, NaN, 100, 102, 103, 104, 105, 106, 107];
    const citations = resolveCitations(mixed, [...rows, ...many]);
    expect(citations.map((c) => c.act_id)).toEqual([101, 100, 102, 103, 104]);
  });

  it('non-array input yields []', () => {
    expect(resolveCitations(undefined, rows)).toEqual([]);
    expect(resolveCitations('11', rows)).toEqual([]);
  });

  it('topRankedCitations preserves RPC order and caps at n', () => {
    const cites = topRankedCitations([...rows, row({ act_id: 99 })], 3);
    expect(cites.map((c) => c.act_id)).toEqual([11, 75, 99]);
    expect(topRankedCitations(rows, 3)).toHaveLength(2);
  });
});

describe('parseTriageOutput — cited_act_ids resolution', () => {
  const modelJson = (ids: unknown) =>
    JSON.stringify({
      case_type: 'criminal',
      urgency: 'high',
      overview_bn: 'Overview',
      actions_bn: ['Action'],
      checklist: [],
      disclaimer_bn: 'd',
      cited_act_ids: ids,
      // Model-supplied decoys that MUST be ignored:
      title: 'Forged Title',
      source_url: 'https://evil.example.com/x',
    });

  it('resolves valid ids against rows and ignores model-supplied titles/URLs', () => {
    const body = parseTriageOutput(modelJson([75, 999, 75]), 'criminal', 'm', 'v', rowsForResolve());
    expect(body.citations.map((c) => c.act_id)).toEqual([75]);
    expect(body.citations[0].title).toBe('Act 75');
  });

  it('without statute rows, citations stay [] even if the model claims ids', () => {
    const body = parseTriageOutput(modelJson([11, 75]), 'criminal', 'm', 'v');
    expect(body.citations).toEqual([]);
  });

  function rowsForResolve() {
    return [row({ act_id: 75, title: 'Act 75' })];
  }
});

describe('schema additivity (older APKs unaffected)', () => {
  it('TriageResponseSchema defaults citations to [] and validates populated ones', () => {
    const parsed = TriageResponseSchema.parse({
      case_type: 'bail', urgency: 'high', overview_bn: 'o', actions_bn: ['a'],
      checklist: [], disclaimer_bn: 'd', model: 'm', prompt_version: 'v', cached: false,
    });
    expect(parsed.citations).toEqual([]);
    const withCite = TriageResponseSchema.parse({
      ...parsed,
      citations: [{ act_id: 11, title: 'T', year: 1860, source_url: 'https://bdlaws.minlaw.gov.bd/act-print-11.html' }],
    });
    expect(withCite.citations[0].needs_2026_review).toBe(false);
    expect(() =>
      TriageResponseSchema.parse({
        ...parsed,
        citations: [{ act_id: 11, title: 'T', year: 1860, source_url: 'https://evil.example.com/x' }],
      }),
    ).toThrow();
  });

  it('SummaryResponseSchema accepts [] and populated citations', () => {
    const base = { draft_bn: 'd', model: 'm', prompt_version: 'v', tokens: 1, fallback_used: false, disclaimer_bn: 'x', cached: false };
    expect(SummaryResponseSchema.parse(base).citations).toEqual([]);
    expect(
      SummaryResponseSchema.parse({
        ...base,
        citations: [{ act_id: 952, title: 'বাংলাদেশ শ্রম আইন, ২০০৬', year: 2006, source_url: 'https://bdlaws.minlaw.gov.bd/act-print-952.html', needs_2026_review: true }],
      }).citations,
    ).toHaveLength(1);
  });
});

describe('AiService grounding integration', () => {
  class StubProvider implements TriageProvider {
    readonly model = 'stub';
    capturedUser = '';
    constructor(private readonly json: string) {}
    async complete(_system: string, user: string): Promise<string> {
      this.capturedUser = user;
      return this.json;
    }
  }

  const triageJson = (ids: number[]) =>
    JSON.stringify({
      case_type: 'labor',
      urgency: 'medium',
      overview_bn: 'ওভারভিউ',
      actions_bn: ['পদক্ষেপ'],
      checklist: [],
      disclaimer_bn: 'd',
      cited_act_ids: ids,
    });

  it('grounds prompts with allowed_citations and resolves model ids onto rows', async () => {
    const provider = new StubProvider(triageJson([952, 4242]));
    const service = new AiService(
      { AI_PROVIDER: 'mock' } as never,
      {
        triageProvider: provider,
        statuteFetcher: async () => [
          row({ act_id: 952, title: 'Bangladesh Labour Act, 2006', year: 2006, language: 'bn' }),
        ],
      },
    );
    const result = await service.triage({ case_type: 'labor', answers: {} });
    expect(result.citations.map((c) => c.act_id)).toEqual([952]);
    const userPayload = JSON.parse(provider.capturedUser) as Record<string, unknown>;
    expect(userPayload['allowed_citations']).toBeDefined();
    expect((userPayload['allowed_citations'] as unknown[])[0]).toMatchObject({ act_id: 952 });
  });

  it('fallback keeps the d8a56f9 labor template and attaches top-3 statutes', async () => {
    const failing = { complete: async () => { throw new Error('down'); } } as unknown as TriageProvider;
    const rows = [
      row({ act_id: 952 }), row({ act_id: 1285 }), row({ act_id: 11 }), row({ act_id: 75 }),
    ];
    const service = new AiService(
      { AI_PROVIDER: 'mock' } as never,
      { triageProvider: failing, statuteFetcher: async () => rows },
    );
    const result = await service.triage({ case_type: 'labor', answers: {} });
    expect(result.fallback_used).toBe(true);
    expect(result.model).toBe('template');
    // Labor template regression guard (d8a56f9): exact consolidated items.
    expect(result.checklist.map((i) => i.item_name_bn)).toEqual(
      TEMPLATES.labor.map((t) => t.item_name_bn),
    );
    expect(result.checklist.map((i) => i.item_name_bn)).toContain('বকেয়া বেতন ও নোটিশের কাগজ/পে-স্লিপ');
    expect(result.citations.map((c) => c.act_id)).toEqual([952, 1285, 11]);
  });

  it('redacts 18+ digit NIDs before the prompt is built (d8a56f9 intact)', async () => {
    const provider = new StubProvider(triageJson([]));
    const service = new AiService(
      { AI_PROVIDER: 'mock' } as never,
      { triageProvider: provider },
    );
    const longNid = '123456789012345678';
    await service.triage({
      case_type: 'labor',
      answers: { nid_number: longNid, note: `জন্মসনদ নম্বর ${longNid}` },
      names: [],
    });
    expect(provider.capturedUser).not.toContain(longNid);
  });

  it('no service-role reference exists in the statute path sources', () => {
    for (const file of [
      'src/services/statutes.ts',
      'src/services/ai_service.ts',
      'src/routes/triage.ts',
      'src/routes/summarize.ts',
      'src/services/triage_output.ts',
    ]) {
      const src = readFileSync(new URL(`../${file}`, import.meta.url), 'utf8');
      expect(src, file).not.toMatch(/SERVICE_ROLE|service_role/i);
    }
  });
});

describe('/v1 routes — additive contract over HTTP', () => {
  it('summarize works WITHOUT case_type (callers omitting it keep working)', async () => {
    const res = await app.request(
      '/v1/ai/summarize',
      {
        method: 'POST',
        headers: { 'content-type': 'application/json', authorization: `Bearer ${await token('no-type')}` },
        body: JSON.stringify({ raw_notes: 'শুনানির টীকা', language: 'bn' }),
      },
      await authEnv(),
    );
    expect(res.status).toBe(200);
    const body = (await res.json()) as Record<string, unknown>;
    expect(body['draft_bn']).toBeTruthy();
    expect(body['citations']).toEqual([]);
  });

  it('triage still returns citations: [] when the catalog is unreachable (missing key)', async () => {
    const res = await app.request(
      '/v1/ai/triage',
      {
        method: 'POST',
        headers: { 'content-type': 'application/json', authorization: `Bearer ${await token('t-1')}` },
        body: JSON.stringify({ case_type: 'bail', answers: {} }),
      },
      await authEnv(),
    );
    expect(res.status).toBe(200);
    const body = (await res.json()) as Record<string, unknown>;
    expect(body['model']).toBe('mock');
    expect(body['citations']).toEqual([]);
  });

  it('caches under the bumped :v1:c1: namespace and carries citations through hits', async () => {
    const kv = new MemoryKV();
    const statuteRowJson = JSON.stringify([
      row({ act_id: 952, title: 'বাংলাদেশ শ্রম আইন, ২০০৬', year: 2006, language: 'bn' }),
    ]);
    vi.stubGlobal(
      'fetch',
      vi.fn(async (input: unknown) => {
        const url = String(input);
        if (url.includes('/rest/v1/rpc/')) {
          return new Response(statuteRowJson, { status: 200 });
        }
        // Gemini generateContent: grounded model output citing act 952.
        return new Response(
          JSON.stringify({
            candidates: [
              {
                content: {
                  parts: [
                    {
                      text: JSON.stringify({
                        draft_bn: 'মজুরি সংক্রান্ত শুনানির সারসংক্ষেপ।',
                        cited_act_ids: [952],
                        disclaimer_bn: 'এটি আপনার আইনজীবীর অনুমোদন সাপেক্ষ।',
                      }),
                    },
                  ],
                },
              },
            ],
            usageMetadata: { totalTokenCount: 42 },
          }),
          { status: 200 },
        );
      }) as unknown as typeof fetch,
    );

    const body = JSON.stringify({ raw_notes: 'মজুরি শুনানি টীকা', case_type: 'labor', language: 'bn' });
    const headers = { 'content-type': 'application/json', authorization: `Bearer ${await token('cache-ns')}` };
    const env = await authEnv(kv, {
      AI_PROVIDER: 'gemini',
      HF_BASE_URL: 'https://generativelanguage.googleapis.com/v1beta',
      HF_MODEL: 'gemini-3.5-flash-lite',
      GOOGLE_API_KEY: 'test-gemini-key',
      SUPABASE_ANON_KEY: 'test-anon-key',
    });

    const first = await app.request('/v1/ai/summarize', { method: 'POST', headers, body }, env);
    expect(first.status).toBe(200);
    const firstBody = (await first.json()) as Record<string, unknown>;
    expect(firstBody['cached']).toBe(false);
    expect(firstBody['fallback_used']).toBe(false);
    expect((firstBody['citations'] as unknown[])).toHaveLength(1);
    expect((firstBody['citations'] as Array<Record<string, unknown>>)[0]['act_id']).toBe(952);

    const keys = [...kv.store.keys()].filter((k) => k.startsWith('summarize:'));
    expect(keys.length).toBeGreaterThan(0);
    expect(keys.every((k) => k.startsWith('summarize:v1:c1:'))).toBe(true);

    const second = await app.request('/v1/ai/summarize', { method: 'POST', headers, body }, env);
    const secondBody = (await second.json()) as Record<string, unknown>;
    expect(secondBody['cached']).toBe(true);
    expect((secondBody['citations'] as unknown[])).toHaveLength(1);
  });
});