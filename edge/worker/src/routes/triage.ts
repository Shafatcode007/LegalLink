import { Hono } from 'hono';
import { zValidator } from '@hono/zod-validator';
import type { Bindings } from '../env';
import { ApiError } from '../errors';
import { requireAuth, type AuthVariables } from '../middleware/auth';
import { rateLimit } from '../middleware/rate_limit';
import { TriageRequestSchema } from '../schemas/triage';
import { AiService } from '../services/ai_service';

export const triageRoutes = new Hono<{ Bindings: Bindings; Variables: AuthVariables }>();

// TRD §6.4 pipeline: JWT → rate limit → body validation → redact → provider → validate.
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
    return c.json(await new AiService(c.env).triage(input));
  },
);
