# LegalLink — W3 Tuesday Faculty Sync Update

**Date:** Tuesday, Sprint 3 (W3 of 6 — SOS Race + AI Checklist Stub)  
**Presenter:** Md. Atauz Zoha Shafat (Lane D — Admin Ops, Seeding & QA)  
**Format:** 5-min presentation + 10-min Q&A  
**Deliverable:** `docs/updates/W3-tue.md` (this file), posted by Tuesday 6pm

---

## 1. Shipped (since last Friday — W2 baseline)

- W2 contract freeze honored: `accept_sos` RPC (row-locked, returns `NULL` on race loss), `submit_document` RPC, private `documents`/`sanad` storage buckets with `WITH CHECK` insert policies.
- `db/tests/rls_test.sql` green at Phase 2 gate (18-migration chain + seed).
- Admin verify/approve/reject flow for advocate profiles landed; re-apply cap (3) enforced.

---

## 2. In Progress (Tue–Thu) — three parallel lanes

| Lane | One-line status |
|---|---|
| **A — Backend/DB** | Concurrent-accept test script passing locally; `expire_sos` cron wired; SOS rate limit + `sos_already_taken` invariant holding. |
| **B — Client/UI** | Checklist UI states `suggested_pending_advocate → approved` built; "Suggested" vs "Approved by your lawyer" distinction + disclaimer banner; triage Q&A form (Bangla) wired to hardcoded template stub. |
| **C — AI/Infra** | `POST /v1/ai/triage` scaffold: route + Zod schema + fallback plumbing (provider mocked); realtime channel `sos:{district}` stable (exactly one per district); `/v1/ai/health` badge. |

---

## 3. Blocked

None. Monday contract freeze signed off by all 4 lanes; no interface mismatches reported at the Wednesday integrate checkpoint (to be confirmed).

---

## 4. Friday Demo Preview

**Race demo (Web + Android):** Two advocates race Accept on one open SOS → exactly one wins → case created (`case_type = 'bail'`) on both screens → open case → AI checklist appears (hardcoded/template stub) with `suggested_pending_advocate → approved` states and disclaimer banner.  
**Data:** seeded (`db/seed.sql`) + one fresh registration max.  
**Rehearsal:** Thursday 6pm on both form factors; no `TODO`/`FIXME` in the demo path (swept `lib/`, `edge/worker/src/`, `test/` — clean).

---

## 5. Feedback Integration

No faculty feedback pending from W2. W3 scope anchored per `docs/sprint.md` §4 S3; cut line if behind = drop stub polish, keep template fallback path. Change budget (max 2 in / 1 out) respected at Monday freeze.

---

## 6. Lane D (Admin Ops / QA / Governance) — this week's deliverables

| # | Task | Deliverable | Status |
|---|---|---|---|
| D1 | Contract freeze facilitation | `docs/updates/W3-contract-freeze.md` — signed off by all 4 lanes | ✅ Done |
| D2 | RLS test suite maintenance | `db/tests/rls_test.sql` reviewed: 20 assertions (D-1..D-20), each in its own `begin…rollback` block, idempotent for 2× drift-guard run | ✅ Reviewed (live run pending WSL2) |
| D3 | Golden set prep | `docs/golden_set/W3-skeleton.md` — 30-input structure (5 per case type) for W4 gate G-1.2 | ✅ Done |
| D4 | Seed fixtures update | `db/seed.sql` — added open `sos_requests` row + criminal-case checklist stub instances | ✅ Done |
| D5 | Demo rehearsal prep | TODO/FIXME sweep of demo path clean | ✅ Done |
| D6 | Tuesday update | This file | ✅ Publishing |

**Note for Lane D live verification:** `db/tests/rls_test.sql` cannot be executed on this machine (no Postgres/Supabase binary on PATH). Run the drift-guard sequence in WSL2 with the native binary before Friday:

```bash
supabase stop --no-backup && supabase start
psql postgresql://postgres:postgres@127.0.0.1:54322/postgres -f db/seed.sql
psql -v ON_ERROR_STOP=1 postgresql://postgres:postgres@127.0.0.1:54322/postgres -f db/tests/rls_test.sql   # run 1
psql -v ON_ERROR_STOP=1 postgresql://postgres:postgres@127.0.0.1:54322/postgres -f db/tests/rls_test.sql   # run 2 (drift guard)
```

**Observation (no action required):** Sprint task summary cites "15 assertions"; the actual suite contains 20 (D-1..D-20). All are retained — none removed — to preserve coverage.
