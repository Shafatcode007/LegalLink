import { Hono } from 'hono';
import type { Bindings } from '../env';

export const healthRoutes = new Hono<{ Bindings: Bindings }>();

healthRoutes.get('/v1/ai/health', async (c) => {
  const provider = (c.env.AI_PROVIDER ?? 'local') as 'local' | 'huggingface';
  const start = Date.now();
  let reachable = false;

  try {
    const url =
      provider === 'huggingface'
        ? (c.env.HF_BASE_URL ?? 'https://router.huggingface.co/v1/chat/completions')
        : (c.env.LOCAL_LLM_URL ?? 'http://localhost:8080/v1/chat/completions');

    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(), 2000);

    try {
      const authHeaders: Record<string, string> = {};
      if (provider === 'huggingface') {
        const apiKey = c.env.GOOGLE_API_KEY ?? c.env.GEMINI_API_KEY ?? c.env.HF_API_KEY;
        if (apiKey) {
          if (url.includes('generativelanguage.googleapis.com')) {
            authHeaders['x-goog-api-key'] = apiKey;
          } else {
            authHeaders.authorization = `Bearer ${apiKey}`;
          }
        }
      }
      const response = await fetch(url, {
        method: 'POST',
        headers: {
          'content-type': 'application/json',
          'user-agent': 'LegalLink-Worker/1.0',
          ...authHeaders,
        },
        body: JSON.stringify({
          model: provider === 'huggingface' ? (c.env.HF_MODEL ?? 'qwen2.5-7b-instruct') : 'qwen2.5-3b',
          temperature: 0.2,
          response_format: { type: 'json_object' },
          messages: [{ role: 'user', content: '{}' }],
        }),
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
    hasApiKey: !!(c.env.GOOGLE_API_KEY ?? c.env.GEMINI_API_KEY ?? c.env.HF_API_KEY),
    envKeys: Object.keys(c.env).filter(k => k.includes('AI') || k.includes('HF') || k.includes('GOOGLE')),
  });
});