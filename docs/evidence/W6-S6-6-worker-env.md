# W6 S6-6 — Worker Prod/Staging Alignment & Verification

**Date:** 2026-12-21 · **Owner:** Lane C — AI/Infra (Shafat) · **Task:** S6-6 / gate T7 (deploy portion)
**Worker:** `legallink-llm-gateway` · **Prod URL:** `https://legallink-llm-gateway-prod.atauz-shafat.workers.dev`

## 1. Prod vars — verified in `edge/worker/wrangler.toml` (read-only check)

| Setting | Required (W6-contract-freeze.md §1.1) | Actual | Verdict |
|---|---|---|---|
| `[env.prod.vars] AI_PROVIDER` | `gemini` | `gemini` | ✅ |
| `[env.prod.vars] HF_BASE_URL` | `https://generativelanguage.googleapis.com/v1beta` (historical var name; value is the Gemini endpoint — frozen, do not rename) | identical | ✅ |
| `[env.prod.vars] HF_MODEL` | `gemini-3.5-flash-lite` | identical | ✅ |
| `[env.prod.vars] SUPABASE_URL` | hosted project | `https://pxfbrapkosgwvplztfxk.supabase.co` | ✅ |
| `[env.prod.vars] SUPABASE_JWKS` | hosted JWKS | `https://pxfbrapkosgwvplztfxk.supabase.co/auth/v1/.well-known/jwks.json` | ✅ |
| `[env.prod.kv_namespaces] RATE_LIMIT` | real prod KV id | `0b6cf81e09e54fb4811edc4e3c3e10b9` | ✅ |
| `[env.prod.kv_namespaces] SUMMARIZE_CACHE` | real prod KV id | `5c606351f70e4a6d8b76e0cd370de585` | ✅ |

## 2. Prod live health probe (this session, 2026-12-21)

```
GET https://legallink-llm-gateway-prod.atauz-shafat.workers.dev/v1/ai/health
→ {"provider":"gemini","reachable":true,"latency_ms":98}   (probe round-trip 776 ms incl. TLS)
```

`reachable: true` is itself proof that the `GOOGLE_API_KEY`/`GEMINI_API_KEY` secret **exists and is valid in prod**: `routes/health.ts` returns `reachable: false` immediately when no key is present. Latency 98 ms ≪ 2000 ms budget (S5-8).

## 3. Secrets listing — blocked in this environment (honest status)

`npx wrangler secret list --env prod`, `wrangler deployments list`, and `wrangler kv namespace list` all require Cloudflare auth. This machine has **neither** an OAuth session (`wrangler whoami` → "You are not authenticated") **nor** `CLOUDFLARE_API_TOKEN` set. Secret **names** are therefore documented from `edge/worker/.dev.vars.example` + `wrangler.toml` comments (`GOOGLE_API_KEY`, `GEMINI_API_KEY`, `SUPABASE_URL`, `SUPABASE_JWKS`); **values are never printed, committed, or required for this verification**.

## 4. Staging — NOT provisioned (no placeholder IDs committed)

`wrangler.toml` has **no `[env.staging]` environment** (confirmed by read; freeze §1.1 agrees). Per the W6 harness rule, **no fake/placeholder KV IDs were committed** — a bogus ID would break `wrangler deploy --env staging` and pollute the config. Prod remains fully deployable via CI.

Exact provisioning steps when staging is wanted (run from `edge/worker/` with `CLOUDFLARE_API_TOKEN` set or after `wrangler login`):

```sh
# 1) create the two staging KV namespaces (capture the returned ids)
npx wrangler kv namespace create RATE_LIMIT_STAGING
npx wrangler kv namespace create SUMMARIZE_CACHE_STAGING

# 2) add an [env.staging] block to wrangler.toml with those REAL ids, the same
#    frozen vars as [env.prod], and staging secrets:
npx wrangler secret put GOOGLE_API_KEY --env staging

# 3) deploy + verify
npx wrangler deploy --env staging
# → probe: curl https://<staging-host>/v1/ai/health  (expect provider: "gemini")
```

## 5. Deploy path for the W6 Worker change (T7)

Local `wrangler deploy --env prod` is **blocked in this environment** (no `CLOUDFLARE_API_TOKEN`). The sanctioned path — already wired and green on `main` — is `.github/workflows/deploy-worker.yml`: on push to `main` touching `edge/worker/**` it runs typecheck + Vitest, deploys with the repo secret `CLOUDFLARE_WORKERS_API_TOKEN`, and gates on a live `/v1/ai/health` check. Post-merge smoke verification follows in `docs/evidence/W6-G-4.2-gemini-vs-template.md` / the sprint report.

## Verdict

**S6-6 = CLOSED (prod verified)** — prod vars exact, prod health green (98 ms), secrets present (proven by probe; listing blocked without Cloudflare auth). **Staging = NOT provisioned** — documented above; zero placeholder IDs committed.