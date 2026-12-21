# W6 Monday Freeze: Sign-off Tracker and Triage Agenda

**Date:** Monday 2026-12-21
**Facilitator:** Mehadi Hasan (Lane D)
**Governing document:** [`docs/updates/W6-contract-freeze.md`](../updates/W6-contract-freeze.md)
**Repo state checked:** `main` @ `5016110` (PR #62 merged). The freeze baseline was `044084a`; PRs #59, #60, #61 and #62 merged after it.

**Rule:** no W6 code from any lane until all four boxes in freeze §7 are ticked. Before sign-off, Lane D only reads, runs the existing suites, and prepares docs and checklists.

## 1. §7 sign-off tracker

| Lane | Member | Walked through §0–§6 | §7 ticked | Notes |
|---|---|---|---|---|
| C — AI/Infra | Shafat | [ ] | [ ] | #62 (W6 AI release lane) was merged before sign-off. Triage should note it. |
| A — Backend/DB | Rifat | [ ] | [ ] | |
| B — Client/Offline UI | Albir | [ ] | [ ] | #59 and #60 (W6 UI work) were merged before sign-off. Triage should note it. |
| D — QA/Ops | Mehadi | [ ] | [ ] | |

## 2. Items for triage (bring the evidence; triage decides)

Each item has a row in freeze §8 with status "Proposed — Pending Mon Dec 21 Triage". Only the meeting can move a row to Approved and fill in the names.

| # | Item | Evidence on `main` @ `ed87efe` | Ask |
|---|---|---|---|
| T-1 | **R9 `record_payment`.** The freeze says "Not implemented". | `db/migrations/20261214100201_w5_publish_billing.sql:230` defines `record_payment(p_invoice_id uuid, p_amount_bdt numeric, p_method payment_method, p_txn_id text default null, p_expected_version integer default null) returns payments`. `db/tests/w4_w6_denial_matrix.sql:157,160,164` calls it, and that test is green in CI. | Rifat confirms. Correct the §2.2 row and the R9 row. |
| T-2 | **R12 invoice fixtures and the W5 Tuesday update.** The freeze says 0 invoices and `W5-tue.md` missing. | PR #61 merged: 3 invoices (partially_paid, paid, draft), 4 items, 3 payments and 1 counter on the W5 advocate. `db/tests/w5_demo_seed_check.sql` ×2 is in CI. `docs/updates/W5-tue.md` is present. §4.1 and §4.6 are already annotated. | Close R12. |
| T-3 | **§4.5 drift-guard wording (C-8).** | `supabase start` auto-loads `supabase/seed.sql`, and the seed is not idempotent. CI runs `supabase db reset --local --no-seed` before the seed. | Approve the wording change. |
| T-4 | **C-6: corrupted Bangla in the template fallback.** It shows during the Gemini-down drill (G-4.1 step 10, S6-3). | `edge/worker/src/services/templateFallback.ts:13` (Kannada `ಷ`), `:25` (`Kendros`), `:72` (`kündigti`) | Lane C fixes this before the drill. |
| T-5 | **C-9: Pages build runs in demo mode.** | `.github/workflows/deploy-web.yml:47` passes no `--dart-define`. Freeze §3.1 requires live-auth release builds. | Lane B/C fix this before the S6-4 Web rehearsal. |
| T-6 | **C-10: hosted phone auth is still on.** | `/auth/v1/settings` on `pxfbrapkosgwvplztfxk` returns `phone: true`, `sms_provider: twilio` (checked 2026-12-21). This contradicts §0.2. | The owner turns it off in the dashboard. Until then S6-7 "OTP not used" cannot be ticked. |
| T-7 | **C-7: `w5_hitl_summary_test.sql` as a W6 gate.** | The fixture PIN `'correctpin'` fails `^[0-9]{4}$`. The file reuses seed IDs `…201` and `…301`. It has no CI step. | Lane D fixes it after sign-off and adds it ×2 to CI. Rifat, as author, agrees. |
| T-8 | **§4.4 suite reference.** | `rls_test.sql` now runs D-1…D-28. | Reference update only. |
| T-9 | **Baseline drift after the freeze.** | #60 registered the bundled `NotoSansBengali` font family (`apps/legal_link/pubspec.yaml:79`), which may close R14. It also added `shared/widgets/conflict_sheet.dart`. Flutter `test` was green on `aedc9d9`, so the 3 failing auth-UI tests in §0.1 look fixed on `main`. #62 added the S6-3 kill-switch drill evidence (`docs/evidence/W6-S6-3-kill-switch-drill.md`, local `wrangler dev`), S6-4 metrics and quota alerts, the golden freeze manifest, and its own `docs/qa/W6-G-4.1-pilot-checklist.md` and draft `docs/updates/W6-tue.md`. That checklist still says the seed has 0 invoices (stale since #61), and it credits steps 14/17 to `w5_hitl_summary_test.sql` (see T-7). | Lanes B and C confirm. Update R14, §0.1, §1.2 S6-3/S6-4 and §0.4 at triage. Agree one G-4.1 record: Lane D's `W6-G41-pilot-script.md` for the live run, linking Lane C's checklist for the automated proofs. |
| T-10 | **Golden evidence path (G-4.2, "golden set green on main").** | `ai/eval/validate_golden_v2.mjs` does not exist on `main`. #62 added `ai/golden/verify_freeze_manifest.mjs` (SHA-256 manifest `docs/golden_set/FREEZE_MANIFEST.md`) and `ai/golden/audit_guardrails.mjs`. `docs/evidence/W6-G-4.2-gemini-vs-template.md` is cited by #62's checklist but **is not on `main`**. | Agree which command counts as the "golden set green" evidence, either the #62 manifest and audit scripts or a new validator, and who commits the G-4.2 artifact. |

### Earlier Lane D conformance items (W5 C-1…C-10) already covered by the freeze

| W5 item | Covered by |
|---|---|
| C-1 temperature | R2 / §8 row 1 |
| C-2 `tokens` = 0 | R3 / §8 row 2 |
| C-3 extra `cached` key | R1 (frozen) |
| C-4 cache key built from literal strings | §1.1 freezes the literal key. The risk remains: a model or prompt change still serves cache for 24 h. Noted only. |
| C-5 broader phone regex | §1.1 freezes the broader regex |
| C-6, C-7, C-8, C-9, C-10 | T-4, T-7, T-3, T-5, T-6 above |

## 3. Budget

The change budget is max 2 in / 1 out per week (`docs/sprint.md` §1.3). T-1, T-2, T-8 and T-9 are corrections of fact, not scope changes. T-3 and T-7 are Lane D test and doc work. T-4, T-5 and T-6 are fixes in the owning lanes. Triage decides which of these count against the budget.

## 4. Outcome (filled in at the meeting)

| # | Decision | Approved by | Freeze §8 updated |
|---|---|---|---|
| T-1 | | | [ ] |
| T-2 | | | [ ] |
| T-3 | | | [ ] |
| T-4 | | | [ ] |
| T-5 | | | [ ] |
| T-6 | | | [ ] |
| T-7 | | | [ ] |
| T-8 | | | [ ] |
| T-9 | | | [ ] |
| T-10 | | | [ ] |
