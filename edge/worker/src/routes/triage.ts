import { Hono } from 'hono';
import { zValidator } from '@hono/zod-validator';
import type { Bindings } from '../env';
import { TriageRequestSchema } from '../schemas/triage';
import { AiService } from '../services/ai_service';
import { maybeAlertQuota, recordFallback } from '../services/metrics';
import { statuteFetcherFromRequest } from '../services/statutes';
import { requireAuth, type AuthVariables } from '../middleware/auth';
import { rateLimit } from '../middleware/rate_limit';
import { ApiError } from '../errors';

export const triageRoutes = new Hono<{ Bindings: Bindings; Variables: AuthVariables }>();

triageRoutes.post(
  '/v1/ai/triage',
  requireAuth,
  rateLimit('triage'),
  zValidator('json', TriageRequestSchema, (result) => {
    if (!result.success) {
      throw new ApiError(400, 'invalid_request', 'Request body is invalid', 'অনুরোধটি সঠিক নয়।');
    }
  }),
  async (c) => {
    const input = c.req.valid('json');
    // PR #84: statutes grounded from the caller's OWN Supabase JWT forwarded
    // to PostgREST (no service-role key anywhere in this path).
    const service = new AiService(c.env, {
      statuteFetcher: statuteFetcherFromRequest(c.env, c.req.header('authorization')),
    });
    const result = await service.triage({
      case_type: input.case_type,
      answers: input.answers ?? {},
      names: input.names ?? [],
    });
    // S6-4: upstream failures (incl. 429) already degraded to the template
    // above; count the fallback and keep quota telemetry current.
    if (result.fallback_used) recordFallback();
    maybeAlertQuota(c.env);
    return c.json(result);
  },
);
