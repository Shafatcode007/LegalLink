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

---

## Addendum — Post-Merge Deploy Verification (2026-12-21, PR #62 merged @ `5016110`)

**Deploy status: BLOCKED by two infrastructure issues (user action required).**

1. **Repo secret `CLOUDFLARE_WORKERS_API_TOKEN` is NOT set.** `deploy-worker.yml` on `main` completed "success" **without deploying**: the job log (run 50760223181) shows `##[warning]CLOUDFLARE_WORKERS_API_TOKEN is not set; skipping the Worker deploy.` The W5-era "green" deploy (run 50672249895, 2026-12-20) shows the **same skip warning** — **no CI Worker deploy has ever run**. Consequence: the prod Worker (`legallink-llm-gateway-prod`) still serves W5-era code — its `/v1/ai/health` lacks the W6 additive metrics fields, and the triage parse-retry fix is not live yet.
2. **Worker-name mismatch (fixed in this follow-up).** `wrangler.toml`'s top-level `name = "legallink-llm-gateway"` does not match the prod Worker the app actually calls (`apps/legal_link/lib/app/config.dart` → `legallink-llm-gateway-prod.atauz-shafat.workers.dev`; that Worker holds the `GOOGLE_API_KEY` secret + prod KV bindings). The non-prod name 404s (Worker does not exist), so even with the secret set, CI `--env prod` would deploy to the wrong name. **Fix:** `[env.prod] name = "legallink-llm-gateway-prod"` — verified via `wrangler deploy --dry-run --env prod` (exit 0, identical prod KV/vars) plus an invalid-name probe proving wrangler reads and validates the env-section name. Top-level dev target unchanged (preview KV).

**Remediation (needs Cloudflare / GitHub admin access):**
1. GitHub repo → Settings → Secrets and variables → Actions → add **`CLOUDFLARE_WORKERS_API_TOKEN`** (scopes: Workers Scripts:Edit, Workers KV Storage:Edit) — the exact name `deploy-worker.yml` expects (`TOKEN_NAME`).
2. Sanity-check the prod Worker's KV bindings match the config ids (`0b6cf81e09e54fb4811edc4e3c3e10b9` / `5c606351f70e4a6d8b76e0cd370de585`); a rebind only resets cache/rate-limit state (harmless).
3. Secrets are per-Worker: deploying `--env prod` to `legallink-llm-gateway-prod` **preserves** the existing `GOOGLE_API_KEY` (presence proven by `reachable: true`).
4. Trigger any push to `main` touching `edge/worker/**` (or re-run the workflow), then verify: `/v1/ai/health` shows the W6 additive fields (`cache_hit_rate`, `kv_writes_today`, …) and `node edge/worker/scripts/generate_g42_evidence.mjs` exits 0 (triage parity with the retry fix live).
5. Optional, unrelated to Workers: set the `SUPABASE_URL` repo secret to enable the `deploy-web.yml` PostgREST smoke step.

**Interim prod behavior (W5-era code, still safe):** all AI routes degrade to the deterministic template on provider failures (HTTP 200, never 5xx/unhandled 429); the summarize KV cache + `cached` contract was verified live (first call `cached: false`, identical repeat `cached: true`); 401 `unauthenticated` without JWT verified. The W6 triage parse-retry and metrics logging become effective only after the deploy above.

### Resolution (2026-12-21 ~09:45–10:05 UTC) — DEPLOY VERIFIED ✅

1. **Secret added:** `CLOUDFLARE_WORKERS_API_TOKEN` set under the repo's Actions secrets; CI format check passed (`CLOUDFLARE_WORKERS_API_TOKEN length 53`).
2. **Deploy re-run:** the `main` deploy run (`50762072329` @ `021cf6c`) re-executed → both jobs green; deploy log: `Uploaded legallink-llm-gateway-prod (0.78 sec)` + `Deployed legallink-llm-gateway-prod triggers` — **the W6 build is live on the real prod Worker** (the #63 name fix confirmed end-to-end; the previously-targeted `legallink-llm-gateway` name was never needed).
3. **Health markers verified:** `GET /v1/ai/health` now returns the W6 additive shape — `{"provider":"gemini","reachable":true,"latency_ms":169,"cache_hit_rate":0,"summarize_total":0,"summarize_hits":0,"kv_writes_today":0,"gemini_calls_today":0,"fallbacks_today":0}`. (The workflow's own health curl fired 0.2 s post-deploy and caught propagation lag; a follow-up probe confirmed the new shape.)
4. **G-4.2 re-run:** `node edge/worker/scripts/generate_g42_evidence.mjs` → **exit 0, 19/19 PASS** — live triage parity (`gemini-3.5-flash-lite`, `fallback_used: false`, exact 11-key parity vs template), summary `cached: false → true` cycle, 0 banned phrases, 0 PII leaks (phone+NID-bearing input), canonical disclaimers. Regenerated pack committed with this addendum.
5. **Operational finding — Gemini free-tier flakiness:** under back-to-back call bursts the upstream intermittently errors (`provider_error` class). The Worker degraded to template 200 on **every** occurrence — zero crashes, zero unhandled 429s (S6-3/S6-4 contract held live). The evidence script now uses bounded retry (triage ≤5×20 s, summary ≤3×15 s, 15 s phase pause) while a fallback is reported; Worker behavior is unchanged. Sustained traffic should watch the S6-4 `quota_alert` log and free-tier RPM/TPM headroom.