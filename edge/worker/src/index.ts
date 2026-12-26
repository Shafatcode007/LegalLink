import { Hono } from 'hono';
import { cors } from 'hono/cors';
import { HTTPException } from 'hono/http-exception';
import type { Bindings } from './env';
import { ApiError } from './errors';
import { nameSignInRoutes } from './routes/name-sign-in';
import { healthRoutes } from './routes/health';
import { triageRoutes } from './routes/triage';
import { summarizeRoutes } from './routes/summarize';
import { rateRoutes } from './routes/rate';
import { deliverLoginEmails } from './services/login-emails';

const app = new Hono<{ Bindings: Bindings }>();

app.use(
  '*',
  cors({
    origin: (origin) => {
      if (!origin) return origin;
      if (origin === 'https://legallink.bd') return origin;
      if (origin === 'https://legallink-web.pages.dev') return origin;
      // Pages preview + branch aliases: <hash|branch>.legallink-web.pages.dev
      if (/^https:\/\/[a-z0-9-]+\.legallink-web\.pages\.dev$/.test(origin)) return origin;
      if (/^http:\/\/localhost(:\d+)?$/.test(origin)) return origin;
      return undefined;
    },
    allowMethods: ['GET', 'POST', 'OPTIONS'],
    allowHeaders: ['Content-Type', 'Authorization'],
  }),
);

app.route('/', healthRoutes);
app.route('/', nameSignInRoutes);
app.route('/', triageRoutes);
app.route('/', summarizeRoutes);
app.route('/', rateRoutes);

app.onError((err, c) => {
  const requestId = c.req.header('cf-ray') ?? crypto.randomUUID();

  if (err instanceof ApiError) {
    return c.json(
      {
        error: {
          code: err.code,
          message: err.message,
          message_bn: err.messageBn,
          retryable: err.retryable,
          request_id: requestId,
          ...err.extra,
        },
      },
      err.status,
    );
  }

  // Malformed JSON is rejected by the validator before any route hook runs.
  if (err instanceof HTTPException && err.status === 400) {
    return c.json(
      {
        error: {
          code: 'invalid_request',
          message: 'Request body is invalid',
          message_bn: 'অনুরোধটি সঠিক নয়।',
          retryable: false,
          request_id: requestId,
        },
      },
      400,
    );
  }

  console.error('unhandled_worker_error', err);
  return c.json(
    {
      error: {
        code: 'internal_error',
        message: 'Unexpected error',
        message_bn: 'অপ্রত্যাশিত ত্রুটি ঘটেছে।',
        retryable: true,
        request_id: requestId,
      },
    },
    500,
  );
});

export default Object.assign(app, {
  async scheduled(_event: ScheduledEvent, env: Bindings) {
    await deliverLoginEmails(env);
  },
});
export { app };
