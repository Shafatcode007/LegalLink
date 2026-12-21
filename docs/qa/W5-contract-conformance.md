# W5 Contract Conformance — items for Monday triage

**Contract:** `docs/updates/W5-contract-freeze.md` (signed by all 4 lanes)
**Checked against:** `main` @ `aedc9d9` (PR #60), on 2026-12-21. The hosted project was checked through its public `/auth/v1/settings` endpoint.
**Rule:** Lane D records these items and does not fix them. Each one goes to Monday triage (max 2 in / 1 out). An approved change goes into §6 of the freeze.

| # | Lane | Where | Contract says | Code does | Impact |
|---|---|---|---|---|---|
| C-1 | C (Shafat) | `edge/worker/src/services/providers/http.ts:42-44` | JSON mode, **temperature ≤ 0.2** | `generationConfig` sets only `responseMimeType`. No temperature is sent, so Gemini uses its default. | Less stable summaries; golden-set results may not reproduce |
| C-2 | C | `edge/worker/src/services/ai_service.ts:66,136` | Response field `tokens` | Hard-coded `0` on fallback. Otherwise read from the model's own JSON (`parsed.tokens`), not from Gemini usage metadata. All 30 recorded golden results have `tokens: 0`. | Token cost cannot be measured |
| C-3 | C | `edge/worker/src/routes/summarize.ts:59,82` | Response has exactly `{ draft_bn, model, prompt_version, tokens, fallback_used, disclaimer_bn }` | Adds a 7th key, `cached`. Lane C's runner treats it as required (`ai/golden/run_golden_v2.mjs:36`). | Clients built strictly to the contract see an unknown field |
| C-4 | C | `edge/worker/src/routes/summarize.ts:41-43` | Cache key `sha256(model + prompt_version + redacted input)` | The key hashes the literal strings `gemini-3.5-flash-lite\|summary_v1` (not the model or prompt version actually used) plus `case_type` and `language` | A model or prompt change keeps serving old cached text for 24 h |
| C-5 | C | `edge/worker/src/middleware/pii_redactor.ts:6` | Phone `/\+?8801\d{9}/` → `[PHONE]` | `/(?:\+?8801\d{9}\|01[3-9]\d{8})/` also redacts local `01…` numbers | Safer, but differs from the frozen regex. Needs approval or a log entry |
| C-6 | C | `edge/worker/src/services/templateFallback.ts:13,25,72` | Template fallback in Bangla | Three corrupted strings: `ভরণপোಷণ` (Kannada `ಷ`), `সহায়তা Kendrosের` (Latin), `ব kündigti নোটিস` (German) | The fallback shows broken text exactly when the AI is down |
| C-7 | A (Rifat) | `db/tests/w5_hitl_summary_test.sql:30`, `.github/workflows/ci.yml` | 4-digit PIN | The test's "correct" PIN is `'correctpin'`. It can never pass `publish_ai_summary`'s `^[0-9]{4}$` check. The file also has no CI step. | The file gives no evidence. Lane D's D-26 covers lockout in CI instead |
| C-8 | D (Mehadi) + A | Freeze §4 drift guard, `supabase/config.toml:67-72` | `supabase stop --no-backup && supabase start` → `db/seed.sql` → `rls_test.sql` ×2 | `supabase start` already loads `supabase/seed.sql` (`[db.seed] enabled = true`). Loading `db/seed.sql` on top fails on duplicate `auth.users` rows, because the seed is not idempotent. CI runs `supabase db reset --local --no-seed` first. | The frozen wording fails when followed literally. Proposed wording: add `supabase db reset --local --no-seed` before the seed |
| C-9 | C / Infra | `.github/workflows/deploy-web.yml:47` | Web demo runs against hosted Supabase | `flutter build web --release` passes no `--dart-define`. Without `USE_SUPABASE=true` the app runs in **demo mode** and never reaches Supabase (`apps/legal_link/lib/app/config.dart`). | The deployed web app is not the live system |
| C-10 | A (Rifat) | Hosted project `pxfbrapkosgwvplztfxk` auth settings | "Phone OTP removed" | Hosted settings still report `phone: true` with `sms_provider: twilio` (checked 2026-12-21). Local `supabase/config.toml` has SMS sign-up disabled. | Phone OTP still works on prod |

## Observations (not contract deviations)

- **Golden set v2 spread.** `ai/golden/golden_set_v2.json` has 30 entries, but per case type: bail 5, criminal 5, family 5, property 5, **labor 4**, **women_child 6**. The W5 contract only requires "30 summary-focused Bangla inputs", so this is not a deviation. Golden set v1 used 5 per type.
- **Recorded "live 30/30" run.** In `ai/golden/results/w5_gemini.json` (PR #57), **25 of 30 responses were cache hits** (`cached: true`). The file also stores no response bodies, so `disclaimer_bn` and the schema cannot be re-checked from it. See `docs/qa/W5-golden-set-v2-validation.md`.
- **PR #56 (Rifat, open, has conflicts).** It replaces the 4-argument `complete_signup` with a 3-argument one and moves PIN checks into `verify_advocate_pin`. Lane D's D-26 and D-27 assert contract behaviour that holds under both the current `main` and #56.
- **Draft invoices.** Clients can read their own `draft` invoices (`invoices_party`). The contract does not say whether they should. Worth a product decision.
