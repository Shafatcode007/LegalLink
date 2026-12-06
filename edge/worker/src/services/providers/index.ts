import type { Bindings } from '../../env';
import { HttpChatProvider } from './http';
import { MockTriageProvider } from './mock';
import type { TriageProvider } from './types';

/** HF or local model when configured; null means template-only. */
export function selectHttpProvider(env: Bindings): HttpChatProvider | null {
  if (env.AI_PROVIDER === 'huggingface' && env.HF_API_KEY) return new HttpChatProvider('huggingface', env);
  if (env.AI_PROVIDER === 'local' && env.LOCAL_LLM_URL) return new HttpChatProvider('local', env);
  return null;
}

/** W3: the mock answers triage unless AI_PROVIDER names a real provider. */
export function selectTriageProvider(env: Bindings): TriageProvider | null {
  if (!env.AI_PROVIDER || env.AI_PROVIDER === 'mock') return new MockTriageProvider();
  return selectHttpProvider(env);
}
