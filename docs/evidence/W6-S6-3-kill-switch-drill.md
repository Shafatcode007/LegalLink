# W6 S6-3 — AI Kill-Switch Drill (Gemini Down)

**Date:** 2026-12-21T08:11:11.201Z · **Owner:** Lane C — AI/Infra (Shafat) · **Task:** S6-3 / gate T4
**Environment:** local `wrangler dev` (workerd, port 8899); provider keys overridden to **blank** via `--var GOOGLE_API_KEY:` / `--var GEMINI_API_KEY:` CLI flags (the pre-existing git-ignored `.dev.vars` is never read, modified, or deleted by the harness); drill JWKS + ES256 keypair generated strictly in memory per run (zero secrets committed, zero secrets in this transcript).

## Procedure (reproducible)

```sh
cd edge/worker
node scripts/kill_switch_drill.mjs
# internally runs:
#   node node_modules/wrangler/bin/wrangler.js dev --port 8899 --ip 127.0.0.1
#     --var SUPABASE_URL:https://drill.local.supabase.co
#     --var SUPABASE_JWKS:<in-memory drill JWKS>
#     --var GOOGLE_API_KEY:
#     --var GEMINI_API_KEY:
# probes GET /v1/ai/health, POST /v1/ai/triage, POST /v1/ai/summarize (×2)
```

## Results

| Endpoint | HTTP | Latency (ms) | Observed |
|---|---|---|---|
| `GET /v1/ai/health` | 200 | 15 | provider=gemini reachable=false latency_ms=0 |
| `POST /v1/ai/triage` | 200 | 102 | model=template fallback_used=true keys=11 |
| `POST /v1/ai/summarize` | 200 | 40 | model=template fallback_used=true cached=false |
| `POST /v1/ai/summarize (repeat)` | 200 | 22 | model=template cached=false |

## Assertions

All drill assertions PASSED.

1. `GET /v1/ai/health` → `{ provider: "gemini", reachable: false, latency_ms < 2000 }` — provider-down is reported, never guessed.
2. `POST /v1/ai/triage` → HTTP **200**, exact 11-key frozen schema, `model: "template"`, `fallback_used: true`, canonical `disclaimer_bn`, bail checklist = 3 template items. Zero unhandled 429/5xx.
3. `POST /v1/ai/summarize` → HTTP **200**, exact 7-key frozen schema, `model: "template"`, `fallback_used: true`, `cached: false`, `tokens: 0`, canonical `disclaimer_bn`.
4. Identical repeat request → still `model: "template"` + `cached: false`: **fallbacks are never written to the KV cache** (S5-6 rule holds under kill-switch).

## Conclusion

PASS — with Gemini unreachable the Worker degrades to the deterministic template on every AI route; the core flow never crashes and never blocks (TRD P5 / PRD §8.2).

*Sanitized transcript: no API keys, JWTs, JWKS material, or user PII recorded. Request bodies used synthetic Bangla drill text only.*
