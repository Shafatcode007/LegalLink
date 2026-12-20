# LegalLink — Member 4 (QA/Ops Lead) Smoke Test List
**Sprints:** W4 + W5 + W6  
**Owner:** Member 4 — QA, Seeding & Admin Ops Lead (RLS test suite, golden-set validation, seed fixtures, demo rehearsal, Tuesday updates)  
**Status:** Draft — mark each checkbox when the smoke test passes on `main`.

---

## Sprint 4 — W4: Real AI + Timeline + Offline Read Spike

| # | Task | Smoke Test / Done Rule | Status |
|---|------|------------------------|--------|
| S4-1 | RLS test suite: add assertions for `ai_triage_sessions` | `db/tests/rls_test.sql` includes new assertions; non-party cannot read another user's triage session | [ ] |
| S4-2 | Run drift guard: `rls_test.sql` ×2, no drift | `supabase stop --no-backup && supabase start` → seed → run suite → run suite again; both passes, second run also green | [ ] |
| S4-3 | Seed fixtures update for Sprint 4 state | `db/seed.sql` includes triage session fixtures and checklist stub instances for W4 demo | [ ] |
| S4-4 | Independent golden-set v1 validation | Runs `ai/eval/golden_run.py` independently; confirms 30/30 schema-valid on both providers; 0 banned phrases | [ ] |
| S4-5 | Demo rehearsal Thursday 6pm on Web + Android | Full W4 demo (real AI checklist + hearing logged → phone timeline updates live) rehearsed on both form factors | [ ] |
| S4-6 | Sweep demo path for `TODO`/`FIXME` | `grep` of `lib/`, `edge/worker/src/`, `test/` finds no `TODO`/`FIXME`/`HACK` in demo path | [ ] |
| S4-7 | Tuesday update `docs/updates/W4-tue.md` | Published by Tuesday 6pm; covers all 4 lanes (backend, frontend, AI, QA) | [ ] |
| S4-8 | Contract freeze facilitation Monday | Signed-off contract freeze notes captured before any W4 code is written | [ ] |

**Sprint 4 Done Gate:** All S4 checkboxes checked; `G-1.2` golden set green; RLS suite green ×2.

---

## Sprint 5 — W5: HITL Publish + Billing (HTML) + Offline Write Spike

| # | Task | Smoke Test / Done Rule | Status |
|---|------|------------------------|--------|
| S5-1 | RLS test: draft-invisibility assertion | Client attempting to read `state='draft'` summary gets 0 rows | [ ] |
| S5-2 | RLS test: PIN-lockout assertion | 5 wrong PIN attempts lock account; 6th attempt rejected until lockout expires | [ ] |
| S5-3 | Seed fixtures update for Sprint 5 state | `db/seed.sql` includes draft/published summary fixtures and invoice fixtures for W5 demo | [ ] |
| S5-4 | Golden-set v2 independent validation | 30 summary inputs validated on both providers; schema-valid output; `disclaimer_bn` present on all | [ ] |
| S5-5 | Demo rehearsal Thursday 6pm both form factors | Full W5 demo (draft → PIN → client sees; offline edit syncs on reconnect) rehearsed on Web + Android | [ ] |
| S5-6 | Sweep demo path for `TODO`/`FIXME` | `grep` finds no `TODO`/`FIXME`/`HACK` in demo path | [ ] |
| S5-7 | Tuesday update `docs/updates/W5-tue.md` | Published by Tuesday 6pm; covers all 4 lanes | [ ] |

**Sprint 5 Done Gate:** All S5 checkboxes checked; draft-invisibility + PIN-lockout tests green.

---

## Sprint 6 — W6: Offline Product-Wide + Release + All Gates

| # | Task | Smoke Test / Done Rule | Status |
|---|------|------------------------|--------|
| S6-1 | RLS suite green on `main` (Pass 1 & 2) | `db/tests/rls_test.sql` passes both runs on `main` branch; no drift | [ ] |
| S6-2 | **G-4.1** 20-step pilot script execution + sign-off | All 20 steps pass; signed off by two team members; evidence captured | [ ] |
| S6-3 | **G-4.3** RLS denial proof captured live | All denial scenarios demonstrated live (client A can't read client B, draft invisible, audit_logs not writable, etc.) | [ ] |
| S6-4 | Demo rehearsal Thursday 6pm both form factors | Full W6 demo (offline product-wide + conflict sheet + all gates) rehearsed on Web + Android | [ ] |
| S6-5 | Final seed data for production pilot | `db/seed.sql` contains complete pilot dataset; runs cleanly on fresh DB | [ ] |
| S6-6 | Release gate checklist sign-off | All sprint exit gates met; PR ready to merge to `main` | [ ] |

**Sprint 6 Done Gate:** All S6 checkboxes checked; `G-4.1` + `G-4.2` + `G-4.3` evidence captured; RLS + golden set green on `main`.

---

## Release Gate (End of W6)

| # | Item | Done Rule | Status |
|---|------|-----------|--------|
| R-1 | All sprint smoke test files complete | All four files (`SHAFAT`, `MEMBER2`, `MEMBER3`, `MEMBER4`) fully checked | [ ] |
| R-2 | CI green on `main` | `ci.yml` passes (analyze + test + RLS + build) | [ ] |
| R-3 | PR merged to `main` | `feat/sprint3-lane-d-governance` equivalent for W6 merged; no open blocking PRs | [ ] |
| R-4 | Friday demo presented | Web + Android demo delivered to faculty; feedback collected | [ ] |

**Overall Done:** All 4 sprint sections complete and release gate signed off.
