// Per-user limit inside an AI route (TRD §6.4 step [2], §6.8).
import { createMiddleware } from 'hono/factory';
import type { Bindings } from '../env';
import { ApiError } from '../errors';
import { consumeOrFailOpen, type RateAction } from '../services/rate_limiter';
import type { AuthVariables } from './auth';

/** Blocks with 429 `rate_limited` and `error.reset_at`; runs after requireAuth. */
export const rateLimit = (action: RateAction) =>
  createMiddleware<{ Bindings: Bindings; Variables: AuthVariables }>(async (c, next) => {
    const decision = await consumeOrFailOpen(c.env.RATE_LIMIT, c.get('uid'), action, Date.now());
    if (!decision.allowed) {
      throw new ApiError(
        429,
        'rate_limited',
        'Too many requests',
        'অনেক বেশি অনুরোধ। কিছুক্ষণ পরে আবার চেষ্টা করুন।',
        true,
        { reset_at: decision.reset_at },
      );
    }
    await next();
  });
