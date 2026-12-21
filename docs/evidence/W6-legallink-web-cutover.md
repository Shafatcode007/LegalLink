# W6 — Web cutover to `legallink-web`: deploy, CORS & auth verification

**Purpose:** record the 2026-12-21 cutover of Flutter Web from the legacy `legallink` Pages project to **`legallink-web`**, and the verifications that followed.
**Status:** COMPLETE — all three lanes verified (CI runs + live probes + manual browser test).
**Resolves:** the W6 Pages-deploy blocker (Cloudflare `Authentication error [code: 10000]`) — root cause was token/slot mismatch in the CI secrets; fixed by rotating both Cloudflare slots to repo-owner tokens (details below). The diagnostic runbook authored during that investigation (`docs/pages-deploy-diagnostic` branch) can be closed against this document when it lands on `main`.

---

## Changes shipped (2026-12-21 UTC)

| # | Item | Change | Where |
|---|---|---|---|
| 1 | Pages project target | Repo secret `CLOUDFLARE_PAGES_PROJECT_NAME` pinned to `legallink-web`. The workflow already read `secrets.CLOUDFLARE_PAGES_PROJECT_NAME \|\| 'legallink'` since #67 — no code change needed. | `.github/workflows/deploy-web.yml:74` |
| 2 | Worker CORS allowlist | Added exact origin `https://legallink-web.pages.dev` + regex `/^https:\/\/[a-z0-9-]+\.legallink-web\.pages\.dev$/` (covers Cloudflare preview `<hash>.<project>.pages.dev` and branch aliases `<branch>.<project>.pages.dev`). Existing entries (`legallink.bd`, localhost) untouched. | `edge/worker/src/index.ts` — PR #71, merged as `d48f0a5`; tests `edge/worker/test/cors.test.ts` (4 cases; full suite 117/117 green) |
| 3 | Supabase Auth redirects | Dashboard-only configuration (no CLI/API path exists): added `https://legallink-web.pages.dev` and `https://legallink-web.pages.dev/` to Redirect URLs. | supabase.com/dashboard → project `pxfbrapkosgwvplztfxk` → Auth → URL Configuration |
| — | Credential rotation | Both Cloudflare GitHub-secret slots now hold repo-owner tokens: `CLOUDFLARE_WORKERS_API_TOKEN` (permissions edited: Workers Scripts/KV Edit on account `611aa8ccc4046ff976a72c38b01b230f`) and `CLOUDFLARE_API_TOKEN` (Pages). Tokens formerly issued by Mehedi are retired; `CLOUDFLARE_ACCOUNT_ID` unchanged (both lanes resolve against it). | GitHub repo secrets (values never logged/pasted anywhere) |

## Verification evidence

### Pages lane

| Check | Result |
|---|---|
| Re-run of previously failing run `50799814338` after secret pin | ✅ success — deploy step completed at 14:03:57Z (`✨ Deployment complete!`); production branch = `main` |
| `GET https://legallink-web.pages.dev/` | HTTP **200**, page contains `flutter_bootstrap.js` |
| Bundle `main.dart.js` (5,151,290 bytes) | contains `pxfbrapkosgwvplztfxk` and `legallink-llm-gateway-prod` → confirms the **live-auth** build (`--dart-define=USE_SUPABASE_AUTH=true`, `deploy-web.yml:56`), not demo mode |

### Worker lane

After the token-permission fix, re-run `50817995691` → ✅ success (typecheck + tests + prod deploy + health probe). Live CORS probes against `https://legallink-llm-gateway-prod.atauz-shafat.workers.dev/v1/ai/health` (2026-12-21, UTC):

| Origin | `access-control-allow-origin` | Verdict |
|---|---|---|
| `https://legallink-web.pages.dev` | echoed | ✅ allowed (new prod origin) |
| `https://373f31e2.legallink-web.pages.dev` | echoed | ✅ allowed (preview hash alias) |
| `https://fix-api.legallink-web.pages.dev` | echoed | ✅ allowed (branch alias) |
| `http://localhost:3000` | echoed | ✅ preserved |
| `https://legallink.bd` | echoed | ✅ preserved |
| `https://evil.example.com` | *(none)* | 🚫 denied |
| `https://legallink-web.pages.dev.evil.com` | *(none)* | 🚫 denied (suffix spoof) |

Auth enforcement spot-check: `POST /v1/ai/triage` without JWT → HTTP **401**.

Pre-cutover probes (same day, before redeploy) showed empty ACAO for the new origins — confirming the fix was necessary and landed correctly.

### Auth lane

| Check | Result |
|---|---|
| Hosted GoTrue liveness (fake credentials via `/auth/v1/token?grant_type=password`) | HTTP **400** invalid credentials → auth validating against the real hosted DB |
| Manual browser test (repo owner, 2026-12-21) | Sign-in redirect lands on `https://legallink-web.pages.dev`; **Google OAuth ("Continue with Google") fully working** end-to-end |

## Residual notes

- Legacy `https://legallink.pages.dev` still returns HTTP 200 serving a stale (demo-era) bundle — retire the old Pages project or redirect it so rehearsal/demo traffic uses the new link only.
- GitHub secret `SUPABASE_URL` remains unset → the `deploy-web.yml` PostgREST smoke step is still skipped (unchanged behavior, freeze §0.2).
- The external check *"Workers Builds: legallink-llm-gateway-prod — failure (Preview creation failed: Authentication error)"* on pushes is Cloudflare GitHub-app integration noise; the API-token deploy lanes (`deploy-worker` / `deploy-web`) are authoritative and green. Not required by the `main` ruleset.