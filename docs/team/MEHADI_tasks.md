# LegalLink — Mehadi (QA/Ops Lead, Member 4) Tasks
**Sprints:** W5 + W6  
**Role:** QA, Seeding & Admin Ops Lead (RLS test suite, golden-set validation, seed fixtures, demo rehearsal, Tuesday updates)  
**Status:** Draft — tick each box when the smoke test passes on `main`.  
**Plan change (W4→W5):** Golden-set validation runs on **Gemini** (Google AI Studio), not Hugging Face. Auth tests cover email/password + Google sign-in, not OTP.

---

## Sprint 5 — W5: HITL Publish + Billing (HTML) + Offline Write Spike

| # | Task | Done Rule | Status |
|---|------|-----------|--------|
| S5-1 | RLS test: draft-invisibility assertion | Client attempting to read `state='draft'` summary gets 0 rows | [ ] |
| S5-2 | RLS test: PIN-lockout assertion | 5 wrong PIN attempts lock account; 6th attempt rejected until lockout expires | [ ] |
| S5-3 | Seed fixtures update for Sprint 5 state | `db/seed.sql` includes draft/published summary fixtures and invoice fixtures for W5 demo | [ ] |
| S5-4 | Golden-set v2 independent validation on **Gemini** | 30 summary inputs validated on Gemini; schema-valid output; `disclaimer_bn` present on all | [ ] |
| S5-5 | Demo rehearsal Thursday 6pm both form factors | Full W5 demo (draft → PIN → client sees; offline edit syncs on reconnect) rehearsed on Web + Android | [ ] |
| S5-6 | Sweep demo path for `TODO`/`FIXME` | `grep` finds no `TODO`/`FIXME`/`HACK` in demo path | [ ] |
| S5-7 | Tuesday update `docs/updates/W5-tue.md` | Published by Tuesday 6pm; covers all 4 lanes | [ ] |
| S5-8 | **Test email/password + Google sign-in flows** | Both sign-in paths create profile + role claim; OTP removed; verified on Web + Android | [ ] |

**S5 Done Gate:** Draft-invisibility + PIN-lockout tests green; email + Google sign-in verified; HTML invoice renders.

---

## Sprint 6 — W6: Offline Product-Wide + Release + All Gates

| # | Task | Done Rule | Status |
|---|------|-----------|--------|
| S6-1 | RLS suite green on `main` (Pass 1 & 2) | `db/tests/rls_test.sql` passes both runs on `main` branch; no drift | [ ] |
| S6-2 | **G-4.1** 20-step pilot script execution + sign-off | All 20 steps pass; signed off by two team members; evidence captured | [ ] |
| S6-3 | **G-4.3** RLS denial proof captured live | All denial scenarios demonstrated live (client A can't read client B, draft invisible, audit_logs not writable, etc.) | [ ] |
| S6-4 | Demo rehearsal Thursday 6pm both form factors | Full W6 demo (offline product-wide + conflict sheet + all gates) rehearsed on Web + Android | [ ] |
| S6-5 | Final seed data for production pilot | `db/seed.sql` contains complete pilot dataset; runs cleanly on fresh DB | [ ] |
| S6-6 | Release gate checklist sign-off | All sprint exit gates met; PR ready to merge to `main` | [ ] |
| S6-7 | **Pilot includes email + Google sign-in test** | Both auth paths verified in pilot; OTP not used | [ ] |

**S6 Done Gate:** All S6 checkboxes checked; `G-4.1` + `G-4.2` + `G-4.3` evidence captured; RLS + golden set green on `main`.

---

## Release Gate (End of W6)

| # | Item | Done Rule | Status |
|---|------|-----------|--------|
| R-1 | All sprint smoke test files complete | All four files (`SHAFAT`, `RIFAT`, `ALBIR`, `MEHADI`) fully checked | [ ] |
| R-2 | CI green on `main` | `ci.yml` passes (analyze + test + RLS + build) | [ ] |
| R-3 | PR merged to `main` | W6 branch merged; no open blocking PRs | [ ] |
| R-4 | Friday demo presented | Web + Android demo delivered to faculty; feedback collected | [ ] |

**Overall Done:** All sprint sections complete and release gate signed off.

---

## Commit Message Convention (Mehadi)
`test(qa): <description>` / `chore(qa): <description>` / `docs(qa): <description>`  
Example: `test(qa): RLS PIN-lockout assertion for publish_ai_summary`
