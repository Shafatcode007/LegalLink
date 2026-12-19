import type { Bindings } from '../../env';
import { HttpChatProvider } from './http';
import { MockTriageProvider } from './mock';
import type { TriageProvider } from './types';

/** Configured HTTP provider (Google AI Studio or Hugging Face based on base URL).
 *  null means template-only. */
export function selectHttpProvider(env: Bindings): HttpChatProvider | null {
  const apiKey = env.GOOGLE_API_KEY ?? env.GEMINI_API_KEY ?? env.HF_API_KEY;
  const baseUrl = env.HF_BASE_URL ?? '';
  if (env.AI_PROVIDER === 'huggingface' && apiKey && baseUrl) {
    return new HttpChatProvider(env);
  }
  if (env.AI_PROVIDER === 'local' && env.LOCAL_LLM_URL) {
    return new HttpChatProvider(env);
  }
  return null;
}

/** W3: the mock answers triage unless AI_PROVIDER names a real provider. */
export function selectTriageProvider(env: Bindings): TriageProvider | null {
  if (!env.AI_PROVIDER || env.AI_PROVIDER === 'mock') return new MockTriageProvider();
  return selectHttpProvider(env);
}
