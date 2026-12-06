import { Hono } from 'hono';
import { zValidator } from '@hono/zod-validator';
import { z } from 'zod';
import type { Bindings } from '../env';
import { ApiError } from '../errors';
import { requireAuth, type AuthVariables } from '../middleware/auth';
import { consumeOrFailOpen, RATE_ACTIONS } from '../services/rate_limiter';

const RateRequestSchema = z.object({ action: z.enum(RATE_ACTIONS) });

export const rateRoutes = new Hono<{ Bindings: Bindings; Variables: AuthVariables }>();

rateRoutes.post(
  '/v1/rate/check',
  requireAuth,
  zValidator('json', RateRequestSchema, (result) => {
    if (!result.success) {
      throw new ApiError(400, 'invalid_action', `action must be one of ${RATE_ACTIONS.join(', ')}`, 'অনুরোধটি সঠিক নয়।');
    }
  }),
  async (c) => {
    const { action } = c.req.valid('json');
    return c.json(await consumeOrFailOpen(c.env.RATE_LIMIT, c.get('uid'), action, Date.now()));
  },
);
