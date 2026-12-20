import { Hono } from 'hono';
import type { Bindings } from '../env';

export const healthRoutes = new Hono<{ Bindings: Bindings }>();

healthRoutes.get('/v1/ai/health', async (c) => {
  const provider = 'gemini';
  const start = Date.now();
  let reachable = false;

  try {
    const apiKey = c.env.GOOGLE_API_KEY ?? c.env.GEMINI_API_KEY;
    const baseUrl = c.env.HF_BASE_URL ?? 'https://generativelanguage.googleapis.com/v1beta';
    const model = c.env.HF_MODEL ?? 'gemini-3.5-flash-lite';

    if (!apiKey) {
      return c.json({ provider, reachable: false, latency_ms: Date.now() - start });
    }

    const cleanKey = apiKey.trim().replace(/^["']|["']$/g, '');
    const url = `${baseUrl.replace(/\/+$/, '')}/models/${model}`;

    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(), 1800);

    try {
      const response = await fetch(url, {
        method: 'GET',
        headers: {
          'x-goog-api-key': cleanKey,
          'user-agent': 'LegalLink-Worker/1.0',
        },
        signal: controller.signal,
      });
      reachable = response.ok;
    } finally {
      clearTimeout(timer);
    }
  } catch {
    reachable = false;
  }

  return c.json({
    provider,
    reachable,
    latency_ms: Date.now() - start,
  });
});
