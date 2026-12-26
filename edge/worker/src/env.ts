export interface Bindings {
  /** `gemini` (Google AI Studio) is the only production provider; `mock`/`local`
   *  are retained for test doubles and W3 stubs. */
  AI_PROVIDER?: 'mock' | 'local' | 'gemini';
  GOOGLE_API_KEY?: string;
  GEMINI_API_KEY?: string;
  /** Cloud upstream base URL for the Gemini API. */
  HF_BASE_URL?: string;
  /** Model name for Gemini. */
  HF_MODEL?: string;
  SUPABASE_URL?: string;
  /** Optional static JWKS JSON; defaults to `${SUPABASE_URL}/auth/v1/.well-known/jwks.json`. */
  SUPABASE_JWKS?: string;
  /** Public-by-design anon/publishable key used as the PostgREST `apikey`
   *  header alongside the CALLER's user JWT (PR #84 statute fetch). Deploy
   *  via `wrangler secret put SUPABASE_ANON_KEY --env prod` (or vars); the
   *  value is never committed here. Missing ⇒ citations degrade to []. */
  SUPABASE_ANON_KEY?: string;
  /** KV namespace for rate limiting (TRD §6.8). */
  RATE_LIMIT?: KVNamespace;
  NAME_LOGIN_LIMIT?: { limit(options: { key: string }): Promise<{ success: boolean }> };
  /** KV namespace for summarize response caching (24h TTL, S5-6). */
  SUMMARIZE_CACHE?: KVNamespace;
  /** Supabase service role key for logging triage/summary sessions (server-side only). */
  SUPABASE_SERVICE_ROLE_KEY?: string;
  /** Apps Script web app and its server-side request signing secret. */
  LOGIN_EMAIL_SCRIPT_URL?: string;
  LOGIN_EMAIL_SHARED_SECRET?: string;
  /** S6-4 quota alert tuning (optional). Defaults: 80 / 1500 / 1000. */
  QUOTA_WARN_PCT?: string;
  GEMINI_DAILY_QUOTA?: string;
  KV_DAILY_WRITE_QUOTA?: string;
}
