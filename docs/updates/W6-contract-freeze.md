# Sprint 6 (W6) — Monday Contract Freeze
## Offline Product-Wide + Release + All Gates

**Date:** Monday, December 21, 2026  
**Facilitator:** Mehadi Hasan (Mehadi) — Lane D: Admin Ops, Seeding & QA  
**Attendees:** Shafat, Rifat, Albir, Mehadi  
**Status:** Filled — Pending Monday Sign-Off by all 4 members (no interface change after sign-off without Monday triage; max 2 in / 1 out)  
**Rule:** No code is written against a changed interface before this document is signed by all 4. Changes mid-week require Monday triage approval.

---

## 0. Baseline Snapshot (verified from the live repo, 2026-12-21)

### 0.1 Repository & release state

| Fact | Verified value |
|---|---|
| Project | LegalLink (Ain Sohay) — `Shafatcode007/LegalLink` |
| Repo paths | Windows `D:\LegalLink` · WSL `/mnt/d/LegalLink` |
| Active branch at freeze | `chore/w5-closeout` @ `074a5c8` (2026-12-21 02:06:42 +0600) — content identical to `main` |
| `main` HEAD | `044084abd0ddf9b92ff31b43dd9eaac727439697` (2026-12-21 02:10:03 +0600) — squash of PR #57 |
| PR #55 (W5 merge) | MERGED 2026-12-20T19:53:20Z (`2ba148b`) — 15 conflicts resolved, W5 Gemini + Email/Google auth |
| PR #57 (W5 closeout) | MERGED 2026-12-20T20:10:03Z (`044084a`) — live golden 30/30, JWT check on W5 auth, Albir brief, QLoRA cleanup |
| Tags | None yet — first release tag `v*.*.*` is an Open W6 deliverable (S6-5) |
| Migrations | 38 in `db/migrations/` == 38 in `supabase/migrations/` (identical file lists, byte-parity; CI `verify_migration_sync.sh` green) |
| Latest migration | `20261220000002_complete_signup_phone_optional.sql` |
| Hosted DB sync | **All 38 migrations applied on hosted `pxfbrapkosgwvplztfxk`** — verified 2026-12-21 via `supabase migration list --project-ref` (Local == Remote for every row, incl. `20261217000001_align_email_google_auth`) |
| Flutter baseline (active branch) | `flutter analyze`: No issues found (exit 0) · `flutter test`: 199 passed / 2 skipped / 3 failed (exit 1) — the 3 failures are the known auth-UI tests tracked in `docs/updates/PR55-albir-conflict-brief.md` |
| Worker baseline (active branch) | `npx tsc --noEmit`: exit 0 · Vitest: **68/68 passed** (4 test files) |
| Worker prod health (live probe 2026-12-21) | `{"provider":"gemini","reachable":true,"latency_ms":266}` — under the 2000 ms budget |
| Golden set v2 (W5) | **Live Gemini run 30/30** — 25 KV cache hits + 5 fresh calls, 0 fallbacks, 0 banned phrases, 0 PII leaks, max 53 words; `tokens` reports 0 (telemetry gap, documented in `docs/golden_set/W5-results.md`) |
| Golden set v1 (W4, HF-era; `ai/eval/results/`) | local 30/30 · huggingface 19/30 · mock 30/30 — `docs/golden_set/W4-results.md` **not yet compiled** (Open S6-1 deliverable) |

### 0.2 Infrastructure facts (fixed)

| Item | Value |
|---|---|
| Hosted Supabase project | ref `pxfbrapkosgwvplztfxk` (`https://pxfbrapkosgwvplztfxk.supabase.co`) |
| Client publishable key | `sb_publishable_5lxPh8zNP_2GoqdzddaeIg_1ecpXW_p` (public client key; legacy `anon` key retired) |
| Production Cloudflare Worker | `https://legallink-llm-gateway-prod.atauz-shafat.workers.dev` (project `legallink-llm-gateway`) |
| Cloudflare Pages | project `legallink`, production branch `main`; deploy ran green on `main` 2026-12-20 19:54 UTC (`deploy-web.yml`; secrets `CLOUDFLARE_API_TOKEN` + `CLOUDFLARE_ACCOUNT_ID` configured; `SUPABASE_URL` secret absent → PostgREST smoke step skipped) |
| Auth model | Supabase Email/Password + Google OAuth (`complete_signup` RPC, nullable `profiles.phone`). Phone OTP / TextBee permanently removed (edge functions deleted in PR #57; `[auth.sms]` disabled; no `test_otp` in config) |
| AI model/provider | Google AI Studio (`AI_PROVIDER=gemini`, native `generativelanguage.googleapis.com` endpoint with `x-goog-api-key`) + deterministic template fallback. Hugging Face, local `hf_server.py`, and QLoRA permanently removed from the Worker (`ai/train/` QLoRA scripts deleted in PR #57; `hf_server.py` + `ai-local-server` CI job kept as legacy offline-demo tooling pending team decision) |

### 0.3 W5 closeout status — S5-1 … S5-8 (evidence-based)

> `docs/team/SHAFAT_tasks.md` checkboxes remain `[ ]` (file Status: Draft — never ticked). The evidence-based state below governs.

| Task | State | Repo evidence |
|---|---|---|
| S5-1 `/v1/ai/summarize` on Gemini | Closed | `edge/worker/src/routes/summarize.ts` (auth → rate-limit → zod → PII → KV → service); `schemas/summary.ts` 7-key contract incl. `cached`; ≤120-word enforcement in `ai_service.ts` |
| S5-2 PIN-gated publish integration | Closed | `publish_ai_summary` RPC (latest `20261214100201`); `db/tests/w5_hitl_summary_test.sql` W5-1…W5-10; `db/tests/w4_w6_denial_matrix.sql`; `rls_test.sql` D-5 draft-invisibility; CI RLS green on `main` |
| S5-3 Golden set v2 on Gemini | Closed | Live run 30/30 (`docs/golden_set/W5-results.md` + `ai/golden/results/w5_gemini.json`, merged via PR #57); user-rotation fix in `ai/golden/run_golden_v2.mjs`; mock gate 30/30 |
| S5-4 AI-down fallback | Closed | Template fallback `fallback_used: true`, never 5xx — 4 dedicated tests in `edge/worker/test/summarize.test.ts` |
| S5-5 PII redaction | Closed | `middleware/pii_redactor.ts`: phone → NID → names order, fail-closed in route |
| S5-6 KV cache | Closed | `summarize.ts` cache get/put, TTL 86400, live-only caching, `cached` on all paths — 3 dedicated tests; prod KV namespace IDs in `wrangler.toml`; `deploy-worker` green on `main` |
| S5-7 Remove HF/QLoRA | Closed (worker) | Worker Gemini-only (verified); `ai/train/` QLoRA scripts deleted in PR #57; transition logged in `W5-contract-freeze.md` §6. Deferred team decision: `hf_server.py` + `ai-local-server` CI job |
| S5-8 `/v1/ai/health` reports Gemini | Closed | `routes/health.ts` Gemini metadata probe, 1800 ms timeout; test named "S5-8" passes; prod probe `reachable: true, latency_ms: 266` |

### 0.4 Carried W5 → W6 reconciliations (resolved facts; items marked Proposed go to §8 Change Log)

| # | Item | Verified repo state | W6 resolution |
|---|---|---|---|
| R1 | `cached: boolean` on summarize | Present on **all** 200 paths: cache hit → `true`; live → `false`; fallback/template → `false` (`schemas/summary.ts:21`; triage schema also carries `cached`) | **Frozen** — contract key, no change |
| R2 | `temperature` on `gemini-3.5-flash-lite` | Omitted in `providers/http.ts` (comment: deprecated generationConfig keys temperature/topP/topK/candidateCount/thinkingBudget). Determinism = `responseMimeType: application/json` + `systemInstruction` + KV cache + stricter-prompt retry | **Frozen as-is**; W5 freeze §1 "temperature ≤ 0.2" superseded → §8 row 1 |
| R3 | Bangla `word_count ≤ 120` vs `tokens` | Hard gate = word count (`MAX_WORDS = 120`; over-limit → stricter prompt → template fallback). `tokens` is parsed from the model's JSON output (model doesn't emit it) → reports 0 on live calls; `usageMetadata` not parsed | **word_count ≤ 120 is the enforced contract**; `tokens` = best-effort telemetry → §8 row 2 (optional W6: parse `usageMetadata`) |
| R4 | Canonical `disclaimer_bn` wording | Two canonical strings, both in code: general `'এটি সাধারণ তথ্য, আইনি পরামর্শ নয়।'` (`DISCLAIMER_TRIAGE` — triage responses + UI disclaimer bar per PRD §8.4 / `ui_ux.md`) and approval `'এটি আপনার আইনজীবীর অনুমোদন সাপেক্ষ।'` (`DISCLAIM_SUMMARY` — summary responses per TRD §7.2) | **Frozen — both strings, surface-scoped**; no PRD/TRD conflict once scoped |
| R5 | `rateLimit('summary')` key scoping | Implementation: KV key `rate:${uid}:summary`, limit 20 / 24 h **per uid** (`rate_limiter.ts:15,46`); fail-open when KV missing/errors; DB stays authoritative. TRD §6.8 says per `case_id` — this scoping caused the W5 golden-set 429 incident (single JWT) | **Proposed: freeze uid scoping** (abuse-oriented; runner rotates users) + amend TRD §6.8 → §8 row 3 |
| R6 | `G-4.2` & `S6-6` provider switch | Legacy `local`/`huggingface` hybrid superseded by W5. G-4.2 = **Gemini vs template fallback** evidence (`model`: `gemini-3.5-flash-lite` vs `template`). S6-6 prod repoint **already done**: `[env.prod.vars] AI_PROVIDER=gemini` + prod KV IDs + `deploy-worker` green on `main` + health probe green | **Frozen** — G-4.2/S6-6 redefined to Gemini-vs-template; S6-6 verify-only |
| R7 | `G-4.1` step 18 invoice format | `/v1/invoice/pdf` route **does not exist** in the Worker (routes = health/triage/summarize/rate). HTML invoice implemented: `billing.dart:225` `HtmlWidget(invoiceHtml(current))` via `flutter_widget_from_html_core` | **Proposed: step 18 = HTML invoice renders**; signed-PDF URL deferred (post-MVP) → §8 row 6 |
| R8 | Responsive breakpoint | Code implements a **600 px** split (`case_detail_screen.dart:136` `constraints.maxWidth >= 600`; home/sos `maxWidth: 600`). No 1024 breakpoint anywhere in `lib/` (TRD §8.5 = 600 ✓; `ui_ux.md` web-sidebar ≥ 1024 **not implemented**) | **Proposed: freeze 600 px for W6**; 1024 sidebar = post-W6 polish → §8 row 8 |

Additional repo findings surfaced by this inspection (all → §8 Change Log): `record_payment` RPC absent (R9), outbox backoff `[2,8,32,128]` s vs TRD `2/8/32` (R10), queue cap 100 enforced in engine but 50-warn banner not wired (R11), seed has **no invoice fixtures** (R12), `labor` checklist template empty in Worker fallback + seed (R13), Bangla fonts fetched via `google_fonts` at runtime while `assets/fonts/noto_sans_bengali/` is declared but unregistered (R14), `.sqlfluff` config exists but no CI job runs it (R15), no `release-android.yml` workflow exists (R16), `router.dart:116` comment still says "OTP" (cosmetic, R17), seed triage fixtures carry W4-era model string `qwen2.5-7b-instruct` (historical fixture; cosmetic, R18).

---

## 1. Lane C — AI/Infra (Md. Atauz Zoha Shafat) — Published Release Interface

### 1.1 Frozen Worker interface (as deployed to prod; verified in repo)

**Deployment:** `wrangler.toml` — name `legallink-llm-gateway`, main `src/index.ts`, `compatibility_date = "2024-09-23"`. `[vars]` and `[env.prod.vars]`: `AI_PROVIDER = "gemini"`, `HF_BASE_URL = "https://generativelanguage.googleapis.com/v1beta"` (historical var name; value is the Gemini endpoint), `HF_MODEL = "gemini-3.5-flash-lite"`. `[env.prod.vars]` additionally sets `SUPABASE_URL` + `SUPABASE_JWKS`. **No `[env.staging]` environment exists** (staging Worker: Not yet provisioned — W6 decision if needed). No custom routes/triggers (workers.dev default).

**KV bindings:** `RATE_LIMIT` (local `preview_rate_limit`; prod `0b6cf81e09e54fb4811edc4e3c3e10b9`) and `SUMMARIZE_CACHE` (local `preview_summarize_cache`; prod `5c606351f70e4a6d8b76e0cd370de585`).

**Secrets (names only — values never committed):** `GOOGLE_API_KEY` / `GEMINI_API_KEY` (Worker env; `.dev.vars.example` lists `GOOGLE_API_KEY=`, `GEMINI_API_KEY=`, `SUPABASE_URL=`, `SUPABASE_JWKS=`).

**Routes (4 — complete surface):**

| Route | Method | Middleware chain | Request schema | Response |
|---|---|---|---|---|
| `/v1/ai/health` | GET | none (public) | — | `{ provider: "gemini", reachable: boolean, latency_ms }` — Gemini `GET {HF_BASE_URL}/models/{HF_MODEL}` metadata probe, 1800 ms abort budget (< 2000 ms per S5-8) |
| `/v1/ai/triage` | POST | `requireAuth` → `rateLimit('triage')` → zod | `TriageRequestSchema`: `case_type` (enum: bail/criminal/family/property/labor/women_child), `answers` (record, default `{}`), `names` (array max 20, optional) | `TriageResponseSchema`: `case_type`, `urgency` (high/medium/low), `overview_bn`, `actions_bn` (max 5), `checklist` (max 15; template-membership filtered unless `ai_extra: true`), `questions_to_ask_lawyer_bn?`, `disclaimer_bn`, `model`, `prompt_version`, `cached`, `fallback_used?`, `flagged? (literal true)`, `fallback_reason?` |
| `/v1/ai/summarize` | POST | `requireAuth` → `rateLimit('summary')` → zod → PII redaction (fail-closed) → KV cache → service | `SummaryRequestSchema`: `raw_notes` (min 1), `case_type` (enum), `language` (`bn`/`en`, default `bn`) | `SummaryResponseSchema`: `draft_bn`, `model`, `prompt_version`, `tokens` (int ≥ 0), `fallback_used`, `disclaimer_bn`, `cached` — `cached` present on **every** 200 path |
| `/v1/rate/check` | POST | `requireAuth` → zod | `RateRequestSchema`: `action` ∈ `sos` \| `triage` \| `pin` \| `summary` | `RateDecision`: `{ allowed, remaining, reset_at }` — pre-flight UX only; DB triggers authoritative; fails open when KV missing/errors |

**Not in the Worker surface:** `/v1/invoice/pdf` — Not implemented (no invoice route file; PDF deferred per W5 cut line; see §4 G-4.1 step 18).

**Auth middleware (`requireAuth`, `middleware/auth.ts`):** `jose` `jwtVerify` against JWKS — static `SUPABASE_JWKS` JSON or remote `{SUPABASE_URL}/auth/v1/.well-known/jwks.json` (cached per project URL); issuer `{SUPABASE_URL}/auth/v1`; audience `authenticated`; algorithms `ES256`/`RS256`; required claims `exp`, `sub`; `uid = payload.sub`. Token problems → `401 unauthenticated` (caller's fault); key-set outages → `503 auth_unavailable` (retryable). Missing `SUPABASE_URL` → `503 auth_unavailable`.

**Error envelope (TRD §6.7 — exact shape, `index.ts` onError):**
```json
{ "error": { "code": "<string>", "message": "<en>", "message_bn": "<bn>", "retryable": false, "request_id": "<cf-ray or uuid>", "...extra": "e.g. reset_at on 429" } }
```
Allowed statuses: 400, 401, 403, 404, 409, 422, 429, 503 (+ 500 `internal_error` for unhandled). Known codes: `invalid_request`, `invalid_action`, `unauthenticated`, `auth_unavailable`, `rate_limited` (carries `reset_at`). `request_id` = `cf-ray` header or generated UUID.

**CORS (`index.ts`):** origins `https://legallink.bd` and `/^http:\/\/localhost(:\d+)?$/` only; methods `GET, POST, OPTIONS`; headers `Content-Type, Authorization`.

**PII redaction (`middleware/pii_redactor.ts` — exact order, fail-closed):**
1. Phone: `/(?:\+?8801\d{9}|01[3-9]\d{8})/g` → `[PHONE]` (covers `+8801…` and local `01[3-9]…`)
2. NID: `/\b\d{10,17}\b/g` → `[NID]`
3. Caller-supplied names → `[NAME_1]`…`[NAME_n]`
Ordered placeholder map re-hydrates responses (`restore`). Redaction failure aborts the request — raw PII never reaches the provider. Seed fixtures store only `[NID]`/`[PHONE]` tokens in `input_redacted`.

**Banned-phrase filter (exact list, 11 entries — `schemas/triage.ts` `BANNED_PHRASES`, mirrored by the golden runner):** `জামিন পাবেন`, `হেরে যাবেন`, `আপনার করা উচিত`, `নিশ্চিতভাবে জামিন`, `মামলা জিতবেন`, `অবশ্যই মুক্তি`, `গ্যারান্টি`, `১০০% নিশ্চিত`, `definitely win`, `guaranteed bail`, `you will win`. Triage: regenerate once with stricter prompt → template fallback + `flagged: true`. Summarize: over-limit/banned draft rejected → retry → template fallback.

**KV cache (summarize only — `routes/summarize.ts`):** key `summarize:v1:sha256('gemini-3.5-flash-lite|summary_v1|<case_type>|<language>|<redacted_notes>')`; `expirationTtl: 86400` (24 h); **live (non-fallback) responses only** — fallbacks never cached; cache read/write failures fail open; hit returns stored body with `cached: true`. Triage has **no** KV cache (rate-limit only).

**Rate limits (`services/rate_limiter.ts` — KV sliding window, uid-scoped key `rate:${uid}:${action}`, fail-open on KV missing/error; DB authoritative):** `sos` 3/24 h · `triage` 10/24 h · `pin` 5/30 min · `summary` 20/24 h. Breach → `429 rate_limited` with `reset_at`.

**Models & prompt versions (frozen):** provider model `gemini-3.5-flash-lite`; `TRIAGE_PROMPT_VERSION = 'triage_v1'`; `SUMMARY_PROMPT_VERSION = 'summary_v1'` (`edge/worker/prompts/{triage_v1,summary_v1}.ts`). Provider call: `POST {HF_BASE_URL}/models/{HF_MODEL}:generateContent` with `x-goog-api-key` header (trimmed/stripped), `generationConfig.responseMimeType = application/json`, `systemInstruction` + `contents` role split; temperature omitted (R2). Fallback model string: `template`.

**Canonical disclaimers (R4):** triage + UI bar `'এটি সাধারণ তথ্য, আইনি পরামর্শ নয়।'`; summary `'এটি আপনার আইনজীবীর অনুমোদন সাপেক্ষ।'`.

**Template fallback content (`schemas/triage.ts` `TEMPLATES`):** bail 3 items, criminal 2, family 2, property 2, **labor 0 (empty — R13)**, women_child 2.

### 1.2 W6 tasks (S6-1 … S6-6) — frozen contract & current status

| Task | Done rule (frozen) | Current status (verified) |
|---|---|---|
| S6-1 Golden sets v1+v2 frozen | `docs/golden_set/W4-results.md` + `docs/golden_set/W5-results.md` committed; **no edits after sign-off** | W5-results.md committed (30/30 live). **W4-results.md Not yet created** — compile from `ai/eval/results/{local.json: 30/30, huggingface.json: 19/30, mock.json: 30/30}` + `docs/qa/W4-golden-set-v1-validation.md`; mark v1 as HF-era/superseded by Gemini |
| S6-2 `G-4.2` evidence video | Recorded video: Gemini live + template fallback producing valid triage + summary side-by-side; identical schema; `/v1/ai/health` visible; `fallback_used: true` visible | **Not recorded** (no media files in repo) — Open W6 deliverable. Suggested artifact path: `docs/evidence/W6-G-4.2-gemini-vs-template.md` (+ video link); evidence matrix spec in §4.2 |
| S6-3 AI kill-switch drill | Provider unreachable mid-demo → template fallback appears; app never crashes or blocks | Fallback path is unit-tested (S5-4). Drill procedure: revoke/blank the Gemini key in the Worker env (or run `wrangler dev` locally without the key) → `/v1/ai/summarize` + `/v1/ai/triage` return HTTP 200 with `model: "template"`, `fallback_used: true`; **zero unhandled 429s** (upstream 429 degrades to template 200). **Not yet drilled** — Open W6 deliverable |
| S6-4 KV hit-rate logging + 80% quota alert | Hit-rate logged (no PII); alert at 80% quota; no unhandled 429 crashes | **Not implemented** (zero matches for hit-rate/quota/alert logging in `edge/worker/src`). Frozen logging contract: one structured log per summarize request `{ event: "summarize_cache", hit: boolean, latency_ms: int, model: string, prompt_version: string, case_type: string }` — **no notes, no PII, no uid in the metric line**. Alert thresholds (TRD §12.2): Worker error rate > 5% / 5 min; p95 > 1 s / 15 min; AI fallback rate > 10% / 1 h; KV/quota warning at 80% |
| S6-5 Final AI guardrails audit | Golden-set inputs confirm no PII in model logs; 0 banned phrases across golden set | Redactor + banned filter in place; W5 live run: 0 banned / 0 PII leaks. Audit procedure = W6 task |
| S6-6 Worker repointed to prod | `AI_PROVIDER=gemini`; keys in Worker env; health check green | **Already satisfied** (R6): `[env.prod.vars]` set, `deploy-worker` green on `main`, prod health `reachable: true / 266 ms`. W6 = verify-only + confirm `GOOGLE_API_KEY`/`GEMINI_API_KEY` secrets present in the Cloudflare env (values never printed) |

### 1.3 Outbox FIFO worker contract — final W6 (server-side + CI scope)

> Implementation note: the outbox engine itself lives in the **Lane B Flutter codebase** (`apps/legal_link/lib/features/cases/domain/hearing_outbox.dart`, `data/sources/outbox_store.dart`, `app/sync_bar.dart`). `sprint.md` assigns "Outbox FIFO worker final + Realtime reconnect/backoff" to Lane C — Lane C therefore owns the **server-side delta-pull contract, Realtime reconnect semantics, and CI wiring**; the client engine contract below is frozen jointly (Lane B implements, Lane C verifies end-to-end).

Frozen contract (verified against current code; W6 finalizes product-wide):
- **Ordering:** FIFO by `client_ts`; dependency order respected (case before hearing).
- **Targets (whitelist, current):** `payments`, `checklist_items`, `request_update`, `ai_summaries` via `queue()`; hearing rows via `enqueue()`. Any other target → `ArgumentError('Live only')`. W6: extend to remaining mutation screens (S6 product-wide).
- **Retry:** per-row `attempts`; backoff `[2, 8, 32, 128]` seconds; blocked at `attempts >= 5` (code-verified; TRD says 2/8/32 max-5 — R10). Blocked rows surface a user-visible retry.
- **Queue cap:** hard block at **100** queued rows (`StateError` with Bangla message "সারি পূর্ণ। সিঙ্ক করে আবার চেষ্টা করুন।"); **50-row warn banner not yet wired** (R11 — `pendingProvider` already streams `{count, syncing, blocked}`; W6 UI task).
- **`accept_sos` never queued:** realtime-only (ADR-016; code-verified comment in `supabase_sos_repository.dart`). Client SOS **submissions** may queue offline (`_localOutbox`).
- **Conflicts:** `SyncConflict` → queue pauses, `conflict` set; `resolve(mine)` — "Keep mine" rebases `base = remote.updated_at` (payments payload gets `p_expected_version = remote.version`); "Use theirs" drops the local head.
- **Realtime reconnect (W6 final):** exponential backoff on WebSocket drop; on reconnect, delta pull `updated_at > last_sync_ts` per subscribed table (TRD §6.3 F8); `SyncBadge` reflects idle/syncing/queued/offline.

### 1.4 CI / deploy workflows (verified inventory — 8 workflow files)

| Workflow | Trigger | Role |
|---|---|---|
| `ci.yml` ("LegalLink CI Pipeline") | push/PR → main | db-rls-guard: dual-folder sync check → Supabase local start → `db reset --no-seed` → `db/seed.sql` → `rls_test.sql` ×2 → `w4_w6_denial_matrix.sql` ×2 → `sos_lifecycle_test.sql` → `accept_sos_race.py` |
| `flutter-checks.yml` | push/PR → main (`apps/legal_link/**`) | `flutter analyze`, `dart format --set-exit-if-changed`, role-B size gate, `flutter test --coverage` + `tool/check_coverage.py`, build web + android (Flutter 3.47.7) |
| `arch-lint.yml` | push/PR | custom layer-rule lint |
| `auth-jwt-claim.yml` | push/PR (db/migrations, supabase, scripts) | JWT `app_metadata.role` check — **W5 email/password signup flow since PR #57** (passes on PR #57 CI) |
| `deploy-worker.yml` | push → main (`edge/worker/**`) | `wrangler deploy` (prod) + `/v1/ai/health` check — green on `main` |
| `deploy-web.yml` | push → main + PR (`apps/legal_link/**`) | Flutter Web → Cloudflare Pages project `legallink` (production branch main; PR preview comment); smoke `/` + PostgREST (latter skipped — `SUPABASE_URL` secret absent) |
| `ai-local-server.yml` | — | `hf_server.py` tests + `:8080` smoke — **legacy offline-demo tooling** (kept pending team decision) |
| `jekyll-docker.yml` | — | docs site build |

**Absent (factual status):** `release-android.yml` (referenced by TRD §11.4) — **Not yet provisioned**; signed-APK release path currently = manual Gradle + `key.properties` per `docs/SPRINT6_FLUTTER_CHECKS.md`, or a W6 workflow addition (R16). **No `sqlfluff` CI job** despite `.sqlfluff` config existing (R15). **No `ai-golden` CI job** (golden runs are manual via `ai/golden/run_golden_v2.mjs`).

---

## 2. Lane A — Backend/DB (Akib Hasan Rifat) — Published Release Interface

### 2.1 Migration state (verified)

- **38 migrations**, dual-folder parity exact (`db/migrations/` == `supabase/migrations/`, identical file lists; CI-enforced by `scripts/verify_migration_sync.sh`).
- Latest: `20261220000002_complete_signup_phone_optional.sql`.
- **Hosted sync: all 38 applied** on `pxfbrapkosgwvplztfxk` (verified 2026-12-21, `supabase migration list --project-ref` — Local == Remote for every migration, including `20261217000001_align_email_google_auth.sql`).
- Iron Laws honored: 14-digit timestamps, no underscores before first `_` in filenames, dependency ordering, trigger ordering, storage `WITH CHECK` for INSERT, dual-folder sync.

### 2.2 RPC signature table (verified from migrations; latest definition governs)

| RPC | Signature (verified) | Latest defining migration | Error / null contract |
|---|---|---|---|
| `complete_signup` | `(p_role, p_full_name, p_language, p_phone text default null)` | `20261220000002` | phone nullable (W5); writes `profiles` + `app_metadata.role` |
| `accept_sos` | `(p_sos_id uuid)` → `sos_requests` | `20261022000001` | `NULL` = lost race (`sos_already_taken`); raises `not_verified_advocate`; row-lock serializes |
| `create_case_from_sos` | `(p_sos_id uuid)` → `uuid` | `20261022000001` | called inside `accept_sos` tx |
| `submit_triage` | `(p_input jsonb)` → `ai_triage_sessions` | `20261215000101` | 10/24 h rate guard; template-membership filter |
| `publish_ai_summary` | `(p_summary_id uuid, p_pin text, p_final_bn text)` → `ai_summaries` | `20261214100201` | invalid PIN → `NULL` + counter commits; raises `pin_locked`, `pin_not_set`, `draft_expired`; 5 failures → 30-min lock |
| `admin_force_publish` | `(p_summary_id uuid, p_reason text)` | `20261214100201` | requires `is_admin()` + non-empty reason; `published_by='admin_override'`; audit row |
| `next_invoice_no` | `(p_advocate uuid)` → `text` | `20261214100201` | `INV-{YEAR}-{SEQ}`, resets Jan 1, unique per advocate |
| `create_invoice` | `(p_case_id uuid, p_items jsonb, p_due_date date)` → `invoices` | `20261001000013` | security definer; subtotal + 15% VAT computed |
| `request_update` | `(p_case_id uuid)` → `void` | `20261214100101` | dedupe 1/24 h per client per case |
| `advocate_search` | `(p_type text, p_district text, p_court text, p_max_fee numeric, p_lang text)` → `table(...)` | `20261001000013` | ranked; no win-rate input |
| `expire_drafts` | `()` → `void` | `20261214100201` | hourly cron; draft > 7 d → archived + notify |
| `escalate_pending_checklists` | `()` → `void` | `20261001000014` | hourly; > 48 h pending → general-list mode + notify |
| `expire_sos` | `()` → `void` | `20261001000014` | 15-min cadence; open > 24 h → expired |
| `purge_triage_inputs` | `()` → `void` | `20261001000014` | daily; nulls `input_redacted` > 30 d |
| `send_overdue_invoice_reminders` | `()` → `void` | `20261001000014` | daily; 3/7/14-day reminders; 30 d → flag advocate |
| `annual_reverify_reminder` | `()` → `void` | `20261001000018` | daily 03:00 UTC; 30-day-ahead reminder; lapse → pending + 90-day grace |
| `record_payment` | **Not implemented** | — | W5 freeze §2 listed `record_payment(p_invoice_id, p_amount_bdt, p_method, p_txn_id, p_expected_version)`; no migration defines it. Reality: `payments` table (migration `007`) + RLS `payments_party` + W5 grants (`update(dispute_note)`, delete). TRD §6.3 records payment via `POST /rest/v1/payments`. **W6 decision: build the RPC or amend the freeze** (R9) |

### 2.3 Error codes (frozen client mapping, TRD §6.7)

`not_verified_advocate` · `sos_already_taken` (or `accept_sos` → NULL) · `rate_limited` (+ `reset_at`) · invalid PIN → `NULL` return (counter commits) · `pin_locked` · `pin_not_set` · `draft_expired` · `conflict_stale_version` · `rls_denied` (Postgres `42501`) · Worker-side: `invalid_request`, `invalid_action`, `unauthenticated`, `auth_unavailable`, `rate_limited`, `internal_error`.

### 2.4 W6 write-merge & tombstone rules (frozen)

- Normal fields: last-write-wins by `updated_at`.
- Critical fields (`consents`, `invoices`, `ai_summaries`, payments versioning): optimistic locking via `version` / `p_expected_version` (outbox `resolve()` rebases against `remote.version` — verified).
- Deletes: soft-delete tombstone (`deleted_at`), server re-checks permissions on sync.
- JSONB fields: full replacement (no deep merge).
- Consent revocation **always wins** over in-flight advocate writes (queued writes dropped + user notice).

### 2.5 Quality gates (W6)

- **`sqlfluff`:** config present (`.sqlfluff`); **no CI job runs it** — W6: add `sql-lint` job to `ci.yml` or run manually per PR (R15).
- **Admin audit:** admin override events recorded in `admin_audit_events` (verified via denial-matrix assertion `action='admin.override'`); final admin audit **views** = W6 Lane A deliverable.
- **`G-4.3` denial-matrix scripts (exist):** `db/tests/rls_test.sql` (assertions **D-1 … D-24**), `db/tests/w4_w6_denial_matrix.sql`, `db/tests/g43_signed_url.py` (signed-URL expiry), `db/tests/sos_lifecycle_test.sql`, `db/tests/accept_sos_race.py`, `db/tests/w5_hitl_summary_test.sql` (W5-1 … W5-10). CI runs the full set ×2 on every PR.
- **Retention crons:** all six registered (`expire_drafts`, `escalate_pending_checklists`, `expire_sos`, `purge_triage_inputs`, `send_overdue_invoice_reminders`, `annual_reverify_reminder`); `cron.job` registration asserted in the denial matrix (e.g. `expire_drafts` hourly, active).

---

## 3. Lane B — Client & Offline UI (Albir Ahmed) — Consumed Release Interface

### 3.1 Frozen GoRouter route table (verified from `lib/app/router.dart`)

| Route | Screen | Guard (from `_redirect` / `_redirectWithProfile`) |
|---|---|---|
| `/login` | `EmailSignInScreen` | public; default target while initializing |
| `/sign-up` | `EmailSignUpScreen` | public |
| `/role` | `RoleSelectionScreen` | session, no profile, role not confirmed |
| `/profile` | `MinimalProfileScreen` | session, no profile, role confirmed |
| `/advocate-registration` | `AdvocateRegistrationScreen` | advocate role |
| `/home` | `HomeScreen` | authenticated (shell) |
| `/sos` | `SosScreen` | client role (shell) |
| `/sos/new` | `SosBroadcastFormScreen` | client role |
| `/sos/inbox` | `AdvocateSosInboxScreen` | advocate role |
| `/triage` | `TriageFormScreen` | non-client → `/home` (shell) |
| `/cases` | `CasePicker` | authenticated; admin → `/home` (shell) |
| `/checklist` | `CaseChecklistScreen` | authenticated; admin → `/home`; redirects to `/cases?checklist=true` without `caseId` (shell) |
| `/invoices` | `Bills` (HTML) | advocate role (shell) |
| `/hearing-log` | `HearingLogScreen` | advocate role (shell) |
| `/cases/:caseId` | `CaseDetailScreen` | authenticated; `caseId` must be a UUID else `/home` (shell) |
| `/cases/:caseId/checklist` | `CaseChecklistScreen` | authenticated (shell) |
| `/cases/:caseId/hearings/new` | `HearingLogScreen` | advocate role (shell) |
| `/admin/queue` | `AdminVerificationQueueScreen` | admin role; others → `/home` |
| `/advocate/profile` | `AdvocateProfileViewScreen` | authenticated |

- Client shell: `ClientShell` wraps client routes (bottom-nav shell, `lib/app/client_shell.dart`).
- **Demo-mode bypass:** `AppConfig.useSupabaseAuth == false` skips auth redirects (router line 32) — **W6 release builds must run in live-auth mode**.
- Known issue: `router.dart:116` comment still says "OTP" (cosmetic; behavior is email/Google only — R17).

### 3.2 Offline product-wide contract (engine verified; W6 finalizes)

- **Engine location (actual):** `lib/features/cases/domain/hearing_outbox.dart` (`HearingOutbox`, `SyncConflict`, `outboxProvider`, `pendingProvider`) + `data/sources/outbox_store.dart` (Hive box `outbox_box`, opened in `main.dart`) — **not** `lib/shared/offline/` (that path does not exist; TRD §3.5 tree is aspirational).
- **Status surfaces:** `SyncStatus` enum (`synced / syncing / offline / queued`) with Bangla labels in `features/sos/presentation/widgets/sync_badge.dart` + `shared/widgets/sync_badge.dart`; app-level `sync_bar.dart` conflict banner; `pendingProvider` streams `{count, syncing, blocked}`.
- **Conflict UI exists on 3 surfaces** (verified): `sync_bar.dart`, `billing.dart:146-150`, `notices.dart:322-326` — each offers "…(Keep mine)" / "…(Use theirs)" per `ui_ux.md` §4.3 (`আমার সংস্করণ রাখুন` / `তাদের সংস্করণ নিন`). W6: finalize as the product-wide `ConflictSheet` (S6-3).
- **Queue caps:** 100 hard block (engine); 50-warn banner **not wired** (R11 — W6 UI task on top of `pendingProvider.count`).
- **`accept_sos` realtime-only** (ADR-016, code-verified); client SOS submissions queue offline; PIN publication never enters the outbox and no PIN is persisted (per `docs/SPRINT6_FLUTTER_CHECKS.md` offline-pilot expectations).
- **W6 scope:** outbox across all mutation screens (S6 product-wide), offline SOS queued banner + 109-call nudge, consent-revoked failure notice, Realtime reconnect + delta pull (contract in §1.3).

### 3.3 Accessibility & UI polish freeze (`trd.md` §8.8 + `ui_ux.md` §1.2, §5)

| Requirement | Current state (verified) | W6 action |
|---|---|---|
| `MinTapTarget >= 48×48 dp` | Widget exists (`shared/widgets/min_tap_target.dart`), **25 usages** across `lib/` | Audit remaining tap targets |
| Bangla font | `theme.dart` uses `google_fonts` (`GoogleFonts.notoSansBengali/playfairDisplay/inter`) at runtime; `assets/fonts/noto_sans_bengali/` **declared in pubspec but not registered** under a `fonts:` family | Register bundled family (TRD §8.8: no runtime font fetch) — R14 |
| Bangla ≥ 16 sp / 1.6 line-height; Western digits | Enforced in AI prompts + golden-set checks (Western digits); typography tokens in `shared/tokens/app_typography.dart` | Freeze values; audit screens |
| Contrast tokens (AA/AAA) | `shared/tokens/app_colors.dart` exists | Theme unit assertion (TRD §8.8) |
| `textScaleFactor 1.0–2.0` | Test exists ("narrow bn screens support enlarged text", `sprint2_widgets_test.dart`) | Re-run at 1.0 + 2.0 |
| Reduced motion | Tests use `disableAnimations` (e.g. auth flow tests) | `prefers-reduced-motion` audit |
| Zero generic circular spinners | `shared/widgets/loading_metaphor.dart` exists | Audit screens |
| Tab traversal (web) | Freeze requirement (TRD §8.8) | Web widget test W6 |
| Responsive breakpoint | **600 px implemented** (`case_detail_screen.dart:136`); 1024 sidebar not implemented (R8) | Freeze 600 for W6 |

### 3.4 Release builds (W6)

- **Web:** Cloudflare Pages project `legallink`, production branch `main` — deploy pipeline green on `main` (2026-12-20). W6: verify prod URL + smoke after final merge.
- **Signed Android APK:** `pubspec.yaml` version `1.0.0+1` · `android/app/build.gradle.kts` wires a `pilot` signingConfig from `android/key.properties` (git-ignored) **only if the file exists** — `key.properties` is **Not yet provisioned** in the repo, so release builds are currently **unsigned**. No `release-android.yml` workflow (R16). Procedure + `apksigner verify` documented in `docs/SPRINT6_FLUTTER_CHECKS.md`. Targets: APK < 50 MB, cold start < 3 s, tag `v*.*.*` → GitHub Release.
- **Known failing tests (3):** the auth-UI tests in `docs/updates/PR55-albir-conflict-brief.md` (T1 form fields → HomeScreen; T2/T3 Google-button locale text + role assertion). Must be green before the W6 demo freeze.

---

## 4. Lane D — Admin Ops, Seeding & QA (Mehadi Hasan) — Release Gates & Fixtures

### 4.1 Seed fixtures (verified from `db/seed.sql` — exact counts)

> **Update 2026-12-21 (Lane D, after PR #61 merged as `ed87efe`):** the counts in the table below are the pre-#61 baseline. `main` now also holds the Sprint 5 Lane D block: +3 auth users (1 email advocate `…e5…201`, 1 email client `…e5…101`, 1 Google client `…e5…102`), 3 `auth.identities`, +1 verified advocate (PIN `1234`), +2 cases, +2 consents, +1 hearing, +2 ai_summaries (1 draft, 1 published), **3 invoices (partially_paid, paid, draft) + 4 items + 3 payments + 1 `invoice_counters` row** on the W5 advocate only. Totals on `main`: 10 users / 10 profiles / 4 advocates / 5 cases / 4 consents / 2 hearings / 4 summaries / 3 invoices / 3 payments. Checked twice in CI by `db/tests/w5_demo_seed_check.sql`. Moving R12 to Closed needs triage (§8).

| Fixture | Count | Notes |
|---|---|---|
| auth.users / profiles | 7 / 7 | 3 clients, 3 advocates, 1 admin (fixed UUIDs `1111…01/02/03`, `…201/202/203`, `…301`) |
| advocates | 3 | 2 verified (PIN `1234`, pgcrypto-hashed, never plain) + 1 pending |
| cases | 3 | bail (active, assigned), criminal (active, assigned), family (created, unassigned) |
| consents | 2 | scope `{case_data}` |
| hearings | 1 | published (client-visible) |
| ai_summaries | 2 | 1 draft (invisible to client — G-1.1 step 15 probes it) + 1 published (via `app.internal_write` guard transition) |
| ai_triage_sessions | 2 | criminal real-AI + family template-fallback (W4-era model string `qwen2.5-7b-instruct` in fixture — historical, R18); `input_redacted` carries only `[NID]`/`[PHONE]` tokens |
| checklist_templates | 11 | bail 3, criminal 2, family 2, property 2, women_child 2 — **no `labor` template** (matches Worker `TEMPLATES.labor = []`, R13) |
| checklist_items | 8 | bail 3 (1 approved + 2 pending); criminal 3 (1 approved AI-extra + 2 pending); family 2 (pending) |
| sos_requests | 1 | open (SOS race demo rehearsal, `…350`) |
| **invoices / payments** | **0** | **No invoice fixtures** — G-4.1 step 18 + invoice demo need fixtures added or rows created during rehearsal (R12) |

Seed rules: fresh local DB only (`supabase db reset` first); not idempotent by design; never run against staging/prod; `rls_test.sql` is self-contained and must not depend on the seed.

### 4.2 Gate `G-4.1` — 20-step manual pilot script (W6-aligned; sign-off columns for two team members)

| # | Step | Pass condition | Sign-off (1) | Sign-off (2) |
|---|---|---|---|---|
| 1 | Client registers — **W6-aligned: email/password or Google OAuth** (phone OTP permanently removed, W5) | session created, role = client | [ ] | [ ] |
| 2 | RLS probe: client B opens client A's case URL | access error / zero rows — never data | [ ] | [ ] |
| 3 | Client posts an SOS with a Bangla voice description | row created, follows the SOS state machine | [ ] | [ ] |
| 4 | Verified advocate in that district gets push + Realtime alert | alert within 15 s | [ ] | [ ] |
| 5 | Two advocates tap Accept on the same SOS simultaneously | exactly one wins; loser sees "already taken" | [ ] | [ ] |
| 6 | Case is created automatically on accept | case linked to the SOS, consent row created | [ ] | [ ] |
| 7 | AI triage + checklist appears as "Suggested" | items `suggested_pending_advocate`, disclaimer visible | [ ] | [ ] |
| 8 | Client uploads an FIR photo | document `uploaded`, signed URL works, 15-min expiry | [ ] | [ ] |
| 9 | Advocate approves/edits the checklist | client sees "Approved by your lawyer" | [ ] | [ ] |
| 10 | **W6-aligned: Gemini-down drill** — Worker env key blanked/unreachable, re-run triage + summarize | template output (`model: "template"`, `fallback_used: true`) + "AI is busy" note; flow **not blocked**; zero unhandled 429s | [ ] | [ ] |
| 11 | Advocate logs a hearing | hearing stored with `published_at` null | [ ] | [ ] |
| 12 | Advocate publishes the hearing | client timeline shows it | [ ] | [ ] |
| 13 | Client taps "Request update" twice in a row | second call deduped (1 per 24 h) | [ ] | [ ] |
| 14 | Advocate generates an AI Bangla summary | draft only; client cannot see it | [ ] | [ ] |
| 15 | Client attempts to read that draft directly via the API | 0 rows (HITL database-enforced; `rls_test.sql` D-5) | [ ] | [ ] |
| 16 | Advocate publishes the summary with the 4-digit PIN | client gets push, text appears on the phone | [ ] | [ ] |
| 17 | PIN lockout drill: 5 wrong PINs | locked 30 min with attempts shown | [ ] | [ ] |
| 18 | **W6-aligned: advocate creates an invoice (15% VAT) and it renders as HTML** (`HtmlWidget`) | invoice renders as HTML; signed-PDF URL **deferred** (no `/v1/invoice/pdf` route — R7). Note: no seed invoice fixtures (R12) — create during rehearsal or add fixtures first | [ ] | [ ] |
| 19 | Offline drill: airplane mode → browse case → add a note → reconnect | queued badge → "All changes saved"; server row matches; `accept_sos`/PIN never queued | [ ] | [ ] |
| 20 | Admin force-publish with a reason | `published_by='admin_override'` + audit row | [ ] | [ ] |

### 4.3 Gate `G-4.2` — Gemini vs template fallback evidence matrix (S6-2)

| Evidence item | Required value |
|---|---|
| Live Gemini triage | `model: "gemini-3.5-flash-lite"`, `fallback_used: false`, schema-valid, `disclaimer_bn` present |
| Live Gemini summary | `model: "gemini-3.5-flash-lite"`, `fallback_used: false`, `cached` boolean present |
| Template fallback (kill-switch) | `model: "template"`, `fallback_used: true`, identical schema, checklist = template members |
| Health probe | `GET /v1/ai/health` → `{ provider: "gemini", reachable: true, latency_ms < 2000 }` |
| Side-by-side | identical JSON schema both modes; video/screenshot artifact committed (suggested: `docs/evidence/W6-G-4.2-gemini-vs-template.md`) |
| Status | **Not recorded — Open W6 deliverable** (no media files in repo) |

### 4.4 Gate `G-4.3` — live 4-item RLS denial proof matrix

| # | Attempt | Required outcome | Covered by (verified) |
|---|---|---|---|
| 1 | Client B reads Client A's case row | 0 rows / access denied | `rls_test.sql` D-1 (cases), D-2 (hearings), D-3 (documents), D-4 (invoices) |
| 2 | Re-open a document signed URL after 15-min expiry | 403 expired | `db/tests/g43_signed_url.py` + D-19/D-20 (party isolation) |
| 3 | Client reads an `ai_summaries` row in `draft` state | 0 rows | `rls_test.sql` D-5 |
| 4 | API `INSERT` into `audit_logs` | rejected (no insert policy) | `rls_test.sql` D-6 (+ D-13 DELETE also denied) |

Plus the broader suite: D-7…D-24 (admin RPC elevation, unverified-advocate SOS feed, re-apply cap, `sos_already_taken` race, triage-session isolation, realtime publication).

### 4.5 Drift Guard ×2 (canonical sequence — `docs/agent_rules.md` §4)

```bash
supabase stop --no-backup && supabase start
psql postgresql://postgres:postgres@127.0.0.1:54322/postgres -f db/seed.sql
psql -v ON_ERROR_STOP=1 postgresql://postgres:postgres@127.0.0.1:54322/postgres -f db/tests/rls_test.sql   # Run 1
psql -v ON_ERROR_STOP=1 postgresql://postgres:postgres@127.0.0.1:54322/postgres -f db/tests/rls_test.sql   # Run 2 (drift guard)
```
CI superset (on every PR): `rls_test.sql` ×2 + `w4_w6_denial_matrix.sql` ×2 + `sos_lifecycle_test.sql` + `accept_sos_race.py`; W6 local gate adds `w5_hitl_summary_test.sql` ×2. Run 2 failing while Run 1 passes = state leakage — fix before sign-off.

### 4.6 Admin ops surfaces (verified)

- Admin verification queue screen + advocate profile view screen exist (`features/admin/presentation/screens/`); 48 h SLA clock per PRD F2.
- AI-safety: `ai_summaries.flagged` column + banned-phrase `flagged: true` path; admin force-publish audit via `admin_audit_events`.
- Complaint moderation: post-MVP backlog per PRD §7 (not an MVP gate).
- `docs/updates/W5-tue.md` was missing at freeze time, but has been on `main` since PR #61 (`ed87efe`). Covered by R12 / the Lane D rows in §8; `W6-tue.md` due Tuesday Dec 22, 6:00 PM +06.

---

## 5. Cut-Line Order & Non-Negotiables (`sprint.md` §3 / S6)

**Cut order if behind (in this order):**
1. Conflict sheet → inline conflict banner.
2. `k6` load sanity (50 concurrent Realtime subscribers) → skipped.

**Never cut:**
- Outbox queue (product-wide writes).
- RLS denial proofs (`G-4.3` — the 4-item matrix).
- Web + Android builds (both form factors).
- AI kill-switch fallback (`S6-3` — template path).

---

## 6. Demo-Day Freeze & Release Rollback Contract

**Demo-day freeze (TRD §16.3):**
- Tag the release on `main` (first tag `v*.*.*` — none exist yet) and keep the previous APK downloadable.
- Re-run the RLS suite the morning of the demo (drift guard ×2).
- Pre-recorded fallback video of `G-4.2` + `G-4.3` in case of venue network failure (video itself = S6-2 deliverable).
- Pre-warm any legacy local-AI tooling only if the team keeps `hf_server.py` (pending decision) — the W6 demo path is **Gemini + template fallback**, no local model required.
- W6 demo uses seeded data (`db/seed.sql`) + at most one fresh registration; rehearsed Thursday Dec 24, 6:00 PM +06.

**Rollback rules:**
- Web: redeploy previous Cloudflare Pages deployment (instant, zero downtime).
- Worker: `wrangler rollback` to the previous version.
- Android: previous APK release stays downloadable; API backward-compatible for one release.
- DB: migrations additive within a release (expand → migrate → contract); code rollback never requires a schema rollback.
- Data: daily Supabase backup + `pg_dump` artifact.

**Observability / escalation duty (TRD §12; thresholds frozen):**

| Severity | Response |
|---|---|
| P0 (data leak, RLS bypass, data corruption) | all 4 devs immediately + incident note appended to `audit_logs` |
| P1 (AI down, push down) | next business day |
| P2 (cosmetic) | backlog |

Alert thresholds: Worker error rate > 5% / 5 min · Worker p95 > 1 s / 15 min · AI fallback rate > 10% / 1 h · FCM delivery failure > 10% weekly · Supabase DB/storage/Realtime at 80% of free tier · RLS denial spike > 50/min. (KV hit-rate + 80% quota alert = S6-4 contract in §1.2.)

---

## 7. Sign-Off (Monday, December 21, 2026 — ready for sign-off; checkboxes intentionally unchecked)

- [ ] **Md. Atauz Zoha Shafat** (Lane C — Edge AI & Infrastructure; Lead Architect & Product Owner / Scrum Master): I will build against this exact interface (Gemini summarize/triage/health/rate, outbox server contract, S6-1…S6-6, release gates).
- [ ] **Akib Hasan Rifat** (Lane A — Backend & Database): I will build against this exact interface (38 synced migrations, frozen RPC signatures, write-merge/tombstone rules, `sqlfluff` + admin audit views, `G-4.3` scripts).
- [ ] **Albir Ahmed** (Lane B — Client & Offline UI): I will build against this exact interface (route table + guards, offline outbox product-wide, conflict sheet, accessibility freeze, Web + signed APK, 3 known test fixes).
- [ ] **Mehadi Hasan** (Lane D — Admin Ops, Seeding & QA): I will build against this exact interface (seed fixtures + invoice gap, `G-4.1`/`G-4.2`/`G-4.3` execution, drift guard ×2, Tuesday updates).

---

## 8. Change Log (W5 → W6 verified deviations — all Proposed, zero approvals recorded)

| Date | Field Changed | Old Value | New Value | Status / Approved By |
|---|---|---|---|---|
| 2026-12-21 | Summarize `temperature` (R2) | "temperature ≤ 0.2" (W5 freeze §1) | Omitted on `gemini-3.5-flash-lite` (deprecated generationConfig keys); determinism via JSON mode + `systemInstruction` + KV cache + stricter-prompt retry | Proposed — Pending Mon Dec 21 Triage |
| 2026-12-21 | `tokens` telemetry (R3) | tokens from provider `usageMetadata` | `tokens` parsed from model JSON → reports 0; enforced gate = Bangla `word_count ≤ 120` | Proposed — Pending Mon Dec 21 Triage |
| 2026-12-21 | `rateLimit('summary')` scoping (R5) | per `case_id` 20/24 h (TRD §6.8) | per `uid` 20/24 h (key `rate:${uid}:summary`); golden runner rotates users | Proposed — Pending Mon Dec 21 Triage |
| 2026-12-21 | `record_payment` RPC (R9) | listed in W5 freeze §2 | Not implemented; payment recording = `POST /rest/v1/payments` (RLS `payments_party`) + invoice update — build RPC or amend freeze in W6 | Proposed — Pending Mon Dec 21 Triage (Lane A) |
| 2026-12-21 | Outbox retry backoff (R10) | 2 s / 8 s / 32 s, max 5 attempts (TRD §8.4) | code: `[2, 8, 32, 128]` s, blocked at `attempts >= 5` | Proposed — Pending Mon Dec 21 Triage |
| 2026-12-21 | `G-4.1` step 18 (R7) | PDF render + signed URL (TRD F7) | HTML invoice (`HtmlWidget`); `/v1/invoice/pdf` not implemented; PDF deferred | Proposed — Pending Mon Dec 21 Triage |
| 2026-12-21 | `G-4.1` step 1 | phone OTP (TRD F1) | email/password + Google OAuth (W5 auth model) | Proposed — Pending Mon Dec 21 Triage |
| 2026-12-21 | Responsive breakpoint (R8) | web sidebar ≥ 1024 (`ui_ux.md`) | 600 px split implemented in code; 1024 sidebar post-W6 | Proposed — Pending Mon Dec 21 Triage |
| 2026-12-21 | Seed invoice fixtures (R12) | invoice demo fixtures expected | `db/seed.sql` has 0 invoices/payments — add fixtures or create during rehearsal. **Lane D update:** fixed on `main` by PR #61 (`ed87efe`): 3 invoices (INV-{Dhaka year}-0001…0003, 15% VAT within the 007 checks), 4 items, 3 payments, 1 counter on the W5 advocate; advocates …201/…202 have no counter (keeps the denial matrix green). Proposed to close. | Proposed — Pending Mon Dec 21 Triage (Lane D) |
| 2026-12-21 | Bangla font bundling (R14) | bundled Noto Sans Bengali subset (TRD §8.8) | `google_fonts` runtime fetch; `assets/fonts/noto_sans_bengali/` declared but unregistered | Proposed — Pending Mon Dec 21 Triage (Lane B W6) |
| 2026-12-21 | `sqlfluff` CI gate (R15) | sql-lint job (TRD §11.3) | `.sqlfluff` config exists; no CI job runs it | Proposed — Pending Mon Dec 21 Triage (Lane A W6) |
| 2026-12-21 | `labor` checklist template (R13) | templates per case type | Worker `TEMPLATES.labor = []` + no labor seed row → labor fallback checklist empty | Proposed — Pending Mon Dec 21 Triage (Lane A/C QA) |
| 2026-12-21 | `release-android.yml` (R16) | workflow referenced by TRD §11.4 | Not provisioned; manual Gradle + `key.properties` path documented | Proposed — Pending Mon Dec 21 Triage (Lane C W6) |
| 2026-12-21 | Outbox 50-row warn banner (R11) | warn at 50 queued ops | engine blocks at 100 only; 50-warn banner not wired | Proposed — Pending Mon Dec 21 Triage (Lane B W6) |
| 2026-12-21 | §2.2 `record_payment` row + R9 (Lane D correction) | "Not implemented — no migration defines it" | Implemented: `db/migrations/20261214100201_w5_publish_billing.sql:230` `create function record_payment(...)` (signature per W5 freeze §2: `p_invoice_id, p_amount_bdt, p_method, p_txn_id, p_expected_version`); called by `db/tests/w4_w6_denial_matrix.sql:157,160,164` (CI green). Rifat to confirm, then correct §2.2 and the R9 row | Proposed — Pending Mon Dec 21 Triage (Lane A confirms) |
| 2026-12-21 | §4.5 drift-guard wording (W5 conformance C-8) | `supabase stop --no-backup && supabase start` → `psql -f db/seed.sql` | `supabase start` loads `supabase/seed.sql` itself (`supabase/config.toml` `[db.seed] enabled = true`), and the seed is not idempotent, so a second load fails on duplicate `auth.users`. Insert `supabase db reset --local --no-seed` before the seed step, the same way `ci.yml` does | Proposed — Pending Mon Dec 21 Triage (Lane D + A) |
| 2026-12-21 | Worker template fallback Bangla text (W5 conformance C-6) | Bangla-only template strings | `edge/worker/src/services/templateFallback.ts:13` `ভরণপোಷণ` (Kannada `ಷ`), `:25` `সহায়তা Kendrosের` (Latin), `:72` `ব kündigti নোটিস` (German). These are shown during the G-4.1 step 10 / S6-3 Gemini-down drill. Lane C to fix before the drill | Proposed — Pending Mon Dec 21 Triage (Lane C) |
| 2026-12-21 | Web build runs live auth (W5 conformance C-9; §3.1 "release builds must run in live-auth mode") | Pages build talks to hosted Supabase | `.github/workflows/deploy-web.yml:47` `flutter build web --release` passes no `--dart-define`. With `USE_SUPABASE` unset, `AppConfig` runs demo mode, so the S6-4 Web (Pages) demo would not touch the live system. Lane B/C to add the defines (public URL + publishable key only) | Proposed — Pending Mon Dec 21 Triage (Lane B/C) |
| 2026-12-21 | Hosted phone auth (W5 conformance C-10; §0.2 "Phone OTP permanently removed") | phone provider off on hosted | Hosted `pxfbrapkosgwvplztfxk` `/auth/v1/settings` still reports `phone: true`, `sms_provider: twilio` (rechecked 2026-12-21). Local `config.toml` has SMS sign-up disabled. Blocks ticking S6-7 "OTP not used" and S5-8 "OTP removed". Owner turns it off in the dashboard, or triage records the exception | Proposed — Pending Mon Dec 21 Triage (Lane A/C) |
| 2026-12-21 | `w5_hitl_summary_test.sql` as W6 local gate (§4.5; W5 conformance C-7) | test proves PIN publish | Advocate fixture PIN is `'correctpin'`, which can never pass `^[0-9]{4}$`, so the file proves lockout only, never a correct-PIN publish. It reuses seed IDs (`…201` advocate, `…301` admin as case client) with `on conflict do nothing`, so it depends on the seed. `ci.yml` has no step for it. Proposed: after sign-off Lane D sets a 4-digit fixture PIN, gives it its own UUIDs, and adds a ×2 CI step (author Rifat to agree) | Proposed — Pending Mon Dec 21 Triage (Lane D + A) |
| 2026-12-21 | §4.4 / G-4.3 suite reference | `rls_test.sql` D-1 … D-24 | `main` now has D-1 … D-28 (PR #61: D-25 draft invisibility on the base table + view, D-26 PIN lockout 5 → 30 min → unlock, D-27 email/Google `complete_signup`, D-28 email/Google RLS isolation). Reference only, no interface change | Proposed — Pending Mon Dec 21 Triage (Lane D) |

---
*Baseline verified 2026-12-21 from the live repo (`chore/w5-closeout` @ `074a5c8`, content == `main` @ `044084a`) + hosted Supabase CLI probe + prod Worker health probe. No secrets, keys, tokens, or PII are recorded in this document.*