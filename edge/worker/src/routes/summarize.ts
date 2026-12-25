import { Hono } from 'hono';
import { zValidator } from '@hono/zod-validator';
import type { Bindings } from '../env';
import { SummaryRequestSchema } from '../schemas/summary';
import { AiService } from '../services/ai_service';
import {
  logSummarizeCache,
  maybeAlertQuota,
  recordFallback,
  recordKvWrite,
  recordSummarizeOutcome,
} from '../services/metrics';
import { requireAuth, type AuthVariables } from '../middleware/auth';
import { rateLimit } from '../middleware/rate_limit';
import { redactPii } from '../middleware/pii_redactor';
import { statuteFetcherFromRequest } from '../services/statutes';
import { ApiError } from '../errors';

export const summarizeRoutes = new Hono<{ Bindings: Bindings; Variables: AuthVariables }>();

async function sha256Hex(input: string): Promise<string> {
  const hash = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(input));
  return Array.from(new Uint8Array(hash)).map((b) => b.toString(16).padStart(2, '0')).join('');
}

summarizeRoutes.post(
  '/v1/ai/summarize',
  requireAuth,
  rateLimit('summary'),
  zValidator('json', SummaryRequestSchema, (result) => {
    if (!result.success) {
      throw new ApiError(400, 'invalid_request', 'Request body is invalid', 'অনুরোধটি সঠিক নয়।');
    }
  }),
  async (c) => {
    const startMs = Date.now();
    const input = c.req.valid('json');

    // PII redaction: phone before NID (fail-closed). Never send raw PII to Gemini.
    let redactedNotes: string;
    try {
      const { redacted } = redactPii(input.raw_notes, []);
      redactedNotes = redacted;
    } catch {
      throw new Error('PII redaction failed');
    }

    // KV cache key: preserve model + prompt_version + redacted input determinism,
    // isolating case_type/language collisions (S5-6). The `:c1` namespace bump
    // (PR #84) keeps pre-citations cached payloads from being conflated with
    // grounded responses that carry `citations`.
    const cacheKey = `summarize:v1:c1:${await sha256Hex(
      `gemini-3.5-flash-lite|summary_v1|${input.case_type ?? ''}|${input.language}|${redactedNotes}`,
    )}`;

    const cache = c.env.SUMMARIZE_CACHE;
    if (cache) {
      try {
        const hit = await cache.get(cacheKey);
        if (hit) {
          const cached = JSON.parse(hit) as {
            draft_bn: string;
            model: string;
            prompt_version: string;
            tokens: number;
            fallback_used: boolean;
            disclaimer_bn: string;
            cached: boolean;
          };
          // S6-4: exactly one metric line per request; no KV write on hits.
          logSummarizeCache({
            hit: true,
            latency_ms: Date.now() - startMs,
            model: cached.model,
            prompt_version: cached.prompt_version,
            case_type: input.case_type ?? '',
          });
          recordSummarizeOutcome(true);
          maybeAlertQuota(c.env);
          return c.json({ ...cached, cached: true });
        }
      } catch {
        // Cache read failure → fail open, generate fresh.
      }
    }

    const service = new AiService(c.env, {
      // PR #84: same caller-JWT grounding as triage; statutes are fetched
      // inside the service ONLY when a valid case_type is present.
      statuteFetcher: statuteFetcherFromRequest(c.env, c.req.header('authorization')),
    });
    const result = await service.summarize({
      raw_notes: redactedNotes,
      case_type: input.case_type,
      language: input.language,
    });

    // Only cache live (non-fallback) responses (S5-6).
    if (result.fallback_used) recordFallback();
    if (!result.fallback_used && cache) {
      try {
        await cache.put(cacheKey, JSON.stringify(result), { expirationTtl: 86400 });
        recordKvWrite();
      } catch {
        // Cache write failure → non-fatal, still return the result.
      }
    }

    logSummarizeCache({
      hit: false,
      latency_ms: Date.now() - startMs,
      model: result.model,
      prompt_version: result.prompt_version,
      case_type: input.case_type ?? '',
    });
    recordSummarizeOutcome(false);
    maybeAlertQuota(c.env);

    return c.json({ ...result, cached: false });
  },
);
