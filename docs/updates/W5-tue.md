# LegalLink — W5 Tuesday Faculty Sync Update

**Date:** Sprint 5 (W5 of 6 — HITL Publish + Billing (HTML) + Offline Write Spike). Prepared 2026-12-21 from `main` @ `aedc9d9`
**Presenter:** Mehadi (Lane D — QA/Ops)
**Format:** 5-min presentation + 10-min Q&A
**Facts only:** taken from merged PRs, open PRs and the repo. Anything the repo cannot show says "status not confirmed".

---

## 1. Shipped (merged to `main` since the W4 update, 2026-12-16)

| PR | Lane | Author | What landed |
|---|---|---|---|
| #47 | D | Mehadi | W4 RLS assertions D-21..D-24, W4 seed fixtures, W4 QA reports |
| #48 | B | Albir | Sprint 5 notice publishing (PIN pad), billing screens, offline hearings |
| #52 | C | Shafat | Email/password + Google login, Gemini AI worker, realtime; `complete_signup` phone optional |
| #53 | B | Albir | Phone OTP replaced by email/password + Google auth in the app |
| #55 | C | Shafat | Auth aligned to Email + Google (`profiles.phone` nullable), Gemini `/v1/ai/summarize`, golden set v2 inputs |
| #57 | C | Shafat | W5 closeout: recorded live golden run 30/30, JWT check on W5 auth, QLoRA cleanup |
| #59 | B | Albir | Profile email prefill and Google sign-in widget test fixes |
| #49, #51, #54, #60 | B | Albir | Sprint 6 offline work: case data cache, conflict review, Android pilot signing, Bangla fonts, a11y polish |

The W5 publish/billing backend (`publish_ai_summary`, `admin_force_publish`, `next_invoice_no`, `record_payment`, `expire_drafts`) has been on `main` since #43 (Rifat, W4).

**Open:** #56 (Rifat), "Fix W5 Google onboarding, contact display and advocate PIN handling". It has merge conflicts and replaces `complete_signup` with a 3-argument version.
**Open (Lane D):** `role-d/w5-qa-ops`, PR to `main` pending (§2).

The W5 contract freeze is signed by all 4 lanes, but its `Date:` line still reads `[fill in date]`.

---

## 2. Status against S5 tasks (`docs/sprint.md` §S5)

No lane has ticked an S5 box yet in `docs/team/*_tasks.md` or `docs/tasks/*smoke_tests.md`.

| Lane | S5 deliverable | Status |
|---|---|---|
| **A — Backend/DB** | `expire_drafts` cron, notification dedupe, invoice RPCs + party-only RLS | On `main` (#43). The denial matrix asserts them ×2 in CI |
| A | Google onboarding / PIN handling fixes | PR #56 open with conflicts |
| A | Phone OTP removed | Done in local config. **Not on the hosted project**: phone sign-in is still enabled there (C-10) |
| **B — Client/UI** | PIN pad + lockout UI, client published view, HTML invoice + record payment, hearing-log outbox + `SyncBadge` | Merged (#48, #53, #59). Device runs: status not confirmed — ask Albir |
| **C — AI/Infra** | `/v1/ai/summarize` (JSON mode, temp ≤ 0.2, ≤ 120 words, PII redaction, KV cache) | Merged (#52, #55) with deviations C-1..C-6 (§3) |
| C | Golden set v2 on Gemini | Recorded 30/30 (#57), but 25 of 30 responses were cache hits and no response bodies were stored |
| C | Outbox FIFO worker prototype | Status not confirmed — ask Shafat |
| **D — QA/Ops** | S5-1 draft-invisibility RLS (D-25, D-28) | Written on `role-d/w5-qa-ops`; first run in CI on the PR |
| D | S5-2 PIN-lockout RLS (D-26) | Written; first run in CI on the PR |
| D | S5-3 seed fixtures (email advocate PIN 1234, email + Google clients, draft/published summaries, 3 HTML invoices) + `w5_demo_seed_check.sql` ×2 in CI | Written; first run in CI on the PR. `supabase/seed.sql` now mirrors `db/seed.sql` |
| D | S5-4 golden set v2 independent validation | **Blocked**: validator location to be agreed, and the live run needs agreement on prod test accounts |
| D | S5-5 demo rehearsal | Script ready: `docs/qa/W5-demo-rehearsal.md`. Rehearsal Thursday 6pm |
| D | S5-6 TODO/FIXME sweep | Clean (0 hits) |
| D | S5-8 email + Google sign-in | Database checks D-27/D-28 written; manual Web/Android steps in `docs/qa/W5-auth-signin-checks.md` |

---

## 3. Blocked / at risk

1. **The exit gate is not yet green.** "Draft-invisibility + PIN-lockout tests green" depends on the Lane D PR's CI run. The QA machine has no Docker/WSL, so the drift guard has not run locally (`docs/qa/W5-drift-guard.md`).
2. **The golden set v2 evidence is weak.** 25 of 30 recorded responses came from cache, and the stored results can't be re-checked for `disclaimer_bn`.
3. **The deployed web app is in demo mode** (C-9). `deploy-web.yml` builds without `USE_SUPABASE`, so the Pages site never talks to Supabase.
4. **10 contract items** for Monday triage are in `docs/qa/W5-contract-conformance.md`. Most urgent:
   - C-6: corrupted Bangla in the template fallback, which users see exactly when the AI is down.
   - C-10: phone OTP is still enabled on the hosted project.

---

## 4. Friday demo preview

Advocate notes → Gemini draft (direct API proof that the client sees nothing) → PIN `1234` sign → client card → wrong PIN 5× → 30-minute lockout countdown → HTML invoice + payment → airplane mode: edit a hearing note on the phone → reconnect → the edit lands server-side.
**Data:** fresh reset + `db/seed.sql`, Sprint 5 block (`advocate.w5@legallink.test`, `client.w5@legallink.test`, the Google client, `INV-{YEAR}-0001..0003`).
**Rehearsal:** Thursday 6pm on Web (< 600 px and ≥ 600 px) and Android, following `docs/qa/W5-demo-rehearsal.md`.

---

## 5. Feedback integration

No new faculty feedback recorded in the repo since W4. Cut line if behind (sprint plan): reduce the invoice to a single total line, and queue offline edits without the conflict sheet (W6). Never cut sync or a form factor.
