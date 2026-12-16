# W4 Contract Conflicts — for Monday triage

**Source of truth:** `docs/updates/W4-contract-freeze.md`
**Checked against:** `main` @ `27ba453` (2026-12-16)
**Compiled by:** Lane D (QA/Ops)
**Rule:** nothing here was fixed in code or in the contract. Each item goes to Monday triage (max 2 in / 1 out).

## Conflicts

| # | Where (file:line) | Contract says | Code says | Owner |
|---|---|---|---|---|
| C-1 | `docs/updates/W4-contract-freeze.md:3` | Sign-off record has a date | `**Date:** [fill in date]` (all 4 boxes ticked) | D (facilitator) |
| C-2 | `edge/worker/src/middleware/pii_redactor.ts:7` | NID `/\b\d{10,17}\b/` → `[NID]` | `/\b(?:\d{10}\|\d{13}\|\d{17})\b/`: 11, 12 and 14–16-digit numbers are **not** redacted before the model call | C |
| C-3 | `edge/worker/src/middleware/pii_redactor.ts:6` | Phone `/\+?8801\d{9}/` → `[PHONE]` | `/(?:\+?8801\|01)[3-9]\d{8}\b/`: also redacts local `01…` numbers (good) but skips `+88010…`/`+88012…` (third digit 0–2) | C |
| C-4 | `edge/worker/src/schemas/triage.ts:84-97` | Response `{ case_type, urgency, overview_bn, actions_bn[], checklist[], disclaimer_bn, model, prompt_version, cached }` | Adds `questions_to_ask_lawyer_bn` (required), `fallback_used` (required) and `flagged` (optional). `fallback_used` is in the contract's fallback row; `questions_to_ask_lawyer_bn` and `flagged` are not | C |
| C-5 | `edge/worker/src/schemas/triage.ts:76-80` | Request `{ case_type, answers }` | Accepts an extra optional `names: string[]` | C |
| C-6 | `edge/worker/src/` (whole tree) | Error codes `rate_limited`, `provider_unavailable`, `schema_invalid` | `provider_unavailable` is never emitted; `schema_invalid` is internal only (`triage_output.ts:13`, swallowed into fallback). The client sees `invalid_request` (`routes/triage.ts:18`, `index.ts:56`), `auth_unavailable` (`middleware/auth.ts:25`) and `internal_error`, none of which are frozen | C |
| C-7 | `edge/worker/src/index.ts:38-44` vs `apps/legal_link/lib/features/triage/data/worker_ai_service.dart:49` | `rate_limited` → UI shows `reset_at` | Worker returns `{"error":{"code":"rate_limited",…,"reset_at":…}}`; Flutter reads top-level `body['reset_at']`, so it is always `null` and the user never sees the reset time | B (consumer) / C (shape) |
| C-8 | `edge/worker/src/env.ts:3` | `AI_PROVIDER` = `huggingface` or `local` | Type also allows `mock`, documented as the default when unset. `wrangler.toml` sets `local`/`huggingface` explicitly | C |
| C-9 | Contract §3 "Request Sent" vs `apps/legal_link/lib/app/di.dart:285-288`, `triage_notifier.dart:125-137` | `{ case_type, answers }` to `/rest/v1/rpc/submit_triage` | PostgREST needs it wrapped as `{"p_input":{…}}`, and Flutter also sends `case_id`, `model`, `prompt_version`, `fallback_used`, `output`. Documented in `docs/updates/rifat-w4-w6-backend.md` but not in the frozen text | A / B (contract text) |

## Checked and matching

| Item | Evidence |
|---|---|
| Route `POST /v1/ai/triage` | `edge/worker/src/routes/triage.ts:13` |
| Rate limit 10 / 24 h | Worker `services/rate_limiter.ts:13`; DB `submit_triage` (`20261215000101_backend_integration.sql:55-59`) |
| PII redaction in DB | `submit_triage` uses `\+?8801[0-9]{9}` → `[PHONE]` and `\m[0-9]{10,17}\M` → `[NID]` (matches contract) |
| Fallback `fallback_used: true` | `submit_triage` with no `output`; Worker `ai_service.ts:56,126,138` |
| Table / RPCs | `ai_triage_sessions`, `submit_triage(p_input jsonb) returns ai_triage_sessions`, `request_update(p_case_id uuid)` 1 per 24 h, `has_case_access(p_case_id uuid)` all present |
| GoRouter paths | `/triage`, `/checklist`, `/cases/:caseId/checklist` in `apps/legal_link/lib/app/router.dart:98,156,172` |
| Error mapping `not_verified_advocate`, `NULL` → "Already taken" | `apps/legal_link/lib/app/di.dart:290,297` |
| `case_type` set | Worker `CASE_TYPES` and `submit_triage` both accept exactly the six frozen values |

## Non-contract findings (raise at triage, not conflicts)

- **N-1 (C):** Corrupted Bangla in the template fallback the demo shows when AI is killed. `edge/worker/src/services/templateFallback.ts:13` has a Kannada letter (`ভরণপোಷণ`); `:72` has German text (`'ব kündigti নোটিস কবে পেয়েছেন?'`).
- **N-2 (A/B/C):** "Client phone timeline updates live" has no backing on `main`. `hearings` is not in the `supabase_realtime` publication (only `sos_requests`, migration `20261025000001`), and the Flutter cases feature has no `postgres_changes` subscription. The S4 plan lists "case Realtime delta channel" under Lane C.
- **N-3 (A/C):** `labor` has no checklist templates (`db/seed.sql` and Worker `TEMPLATES.labor = []`), so a labor triage returns an empty checklist. The 5 golden-set labor inputs will only validate if an empty `checklist[]` is acceptable.
