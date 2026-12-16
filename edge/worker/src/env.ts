export interface Bindings {
  /** `mock` (default, W3) | `local` | `huggingface`; selects the triage provider. */
  AI_PROVIDER?: 'mock' | 'local' | 'huggingface';
  HF_API_KEY?: string;
  GOOGLE_API_KEY?: string;
  GEMINI_API_KEY?: string;
  /** Cloud upstream base URL for AI_PROVIDER=huggingface. Defaults to Groq OpenAI-compatible endpoint. */
  HF_BASE_URL?: string;
  /** Model name for AI_PROVIDER=huggingface. */
  HF_MODEL?: string;
  LOCAL_LLM_URL?: string;
  SUPABASE_URL?: string;
  /** Optional static JWKS JSON; defaults to `${SUPABASE_URL}/auth/v1/.well-known/jwks.json`. */
  SUPABASE_JWKS?: string;
  /** KV namespace for rate limiting (TRD §6.8). */
  RATE_LIMIT?: KVNamespace;
  /** KV namespace for triage response caching (24h TTL). */
  TRIAGE_CACHE?: KVNamespace;
  /** Supabase service role key for logging triage sessions (server-side only). */
  SUPABASE_SERVICE_ROLE_KEY?: string;
}
