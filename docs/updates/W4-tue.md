# LegalLink — W4 Tuesday Faculty Sync Update

**Date:** Sprint 4 (W4 of 6 — Real AI + Timeline + Offline Read Spike). Prepared 2026-12-16 from `main` @ `27ba453`
**Presenter:** Mehedi (Lane D — QA/Ops)
**Format:** 5-min presentation + 10-min Q&A
**Facts only:** taken from merged PRs and remote branches. Anything not provable from the repo says "status not confirmed".

---

## 1. Shipped (merged to `main` since Monday 2026-12-14)

| PR | Lane | Author | What landed |
|---|---|---|---|
| #41 | B | Albir | Case detail + hearing timeline (`hearing_timeline_tile.dart`), hearing-log screen, Hive case cache for the offline read spike (`hive_case_cache.dart`), `case_timeline_sprint4_test.dart` |
| #43 | A | Rifat | W4–W6 migrations: `submit_triage` with template-membership filter and 10/24 h quota, `request_update` dedupe, `create_hearing`/`amend_hearing`, `case_overview` behind `has_case_access`, audit rows; denial matrix `db/tests/w4_w6_denial_matrix.sql` wired into CI ×2 |
| #44 | C | Mehedi | One shared SOS realtime channel per district |
| #45 | C | Mehedi | Worker triage scaffold with mock provider and W3 contract tests |
| #46 | C | Shafat | W4 AI gateway worker recovery: `local` / `huggingface` providers behind `AI_PROVIDER`, PII redaction, KV rate limit, schema validation with template fallback |

The W4 contract freeze (`docs/updates/W4-contract-freeze.md`) is signed by all 4 lanes. Its date field is still blank (conflict C-1).

---

## 2. Status against S4 tasks (`docs/sprint.md` §S4)

| Lane | S4 deliverable | Status |
|---|---|---|
| **A — Backend/DB** | Hearing/amendment RPCs, `request_update` dedupe, case overview, audit rows, `submit_triage` + template filter | Merged in #43. Not run live by Lane D this week; CI runs the denial matrix ×2 |
| **B — Client/UI** | Case detail + timeline, hearing-log form, offline read spike | Merged in #41 |
| B | Accessibility baseline (48 dp, Bangla semantics) | Status not confirmed — ask Albir |
| **C — AI/Infra** | Real `/v1/ai/triage` (JWT → rate limit → PII redaction → provider → schema → fallback), `AI_PROVIDER` switch | Merged in #46. Live responses on both providers: status not confirmed — ask Shafat |
| C | Golden set v1 (30 inputs, local + HF) → G-1.2 evidence | **Not on `main`**: `ai/eval/golden_run.py` is on no branch. Ask Shafat |
| C | Case Realtime delta channel | Not on `main` (no `case:{id}` subscription; `hearings` not in the realtime publication) |
| **D — QA/Ops** | RLS assertions for `ai_triage_sessions` | D-21..D-24 written on `role-d/w4-qa-ops` (not yet run live) |
| D | W4 seed fixtures | Added to `db/seed.sql` on `role-d/w4-qa-ops` |
| D | Drift guard ×2 | Pending: no Docker/WSL on the QA machine; first evidence will come from CI on the PR |
| D | Golden-set independent validation | Blocked on Lane C script |
| D | TODO/FIXME sweep | Clean (0 hits) |
| D | Demo rehearsal script | `docs/qa/W4-demo-rehearsal.md` |

---

## 3. Blocked / at risk

1. **G-1.2 exit gate (Lane C):** no golden-set runner on any branch, so the gate cannot be evidenced yet.
2. **"Phone timeline updates live" (Friday demo step):** nothing on `main` delivers hearing changes in realtime (finding N-2). Without it the demo falls back to pull-to-refresh.
3. **Drift guard (Lane D):** not run live this week; needs WSL2 or the PR's CI run.
4. **9 contract conflicts** for Monday triage, in `docs/qa/W4-contract-conflicts.md`. Most urgent:
   - C-2: Worker NID regex misses 11, 12 and 14–16-digit numbers.
   - C-7: the `rate_limited` `reset_at` is never shown in the UI.

---

## 4. Friday demo preview

Bangla situation → real AI checklist (both providers + kill-AI fallback drill) → advocate approves → advocate logs hearing on web → client phone timeline (live update at risk, see §3) → airplane-mode read from the Hive cache.
**Data:** fresh reset + `db/seed.sql`, now with 2 triage sessions (one real-AI, one template fallback) and approved/pending checklist items.
**Rehearsal:** Thursday 6pm on Web (< 600 px and ≥ 600 px) and Android, following `docs/qa/W4-demo-rehearsal.md`.

---

## 5. Feedback integration

No new faculty feedback recorded in the repo since W3. Cut line if behind (sprint plan): drop the offline spike first. Never cut the fallback path or a form factor.
