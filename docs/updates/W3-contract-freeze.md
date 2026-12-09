# Sprint 3 (W3) — Monday Contract Freeze Notes

**Facilitator:** Md. Atauz Zoha Shafat (Lane D — Admin Ops, Seeding & QA)  
**Date:** Monday, Sprint 3 kickoff  
**Attendees:** Lane A (Backend/DB), Lane B (Client/UI), Lane C (AI/Infra), Lane D (Admin Ops/QA)  
**Status:** Signed off — all 4 lanes aligned before any code was written.

---

## Scope lock (Sprint 3 anchor — PRD §16, sprint.md §4 S3)

Friday demo: **Two advocates race Accept → one wins → case created → AI checklist appears (hardcoded template stub).** Both Web + Android must show this.

Cut line if behind: drop stub polish; keep template fallback path. AI never blocks core flow.

---

## 1. Lane A — Backend/DB contracts (published Monday)

| Interface | Signature | Return | Error codes | Source |
|---|---|---|---|---|
| `accept_sos` | `accept_sos(p_sos_id uuid)` | `sos_requests` | `not_verified_advocate`, `sos_not_found`, `sos_not_accepted`; returns `NULL` on race loss (`sos_already_taken`) | `db/migrations/20261022000001_accept_sos_rpc.sql` |
| `submit_triage` | `submit_triage(p_input jsonb)` | checklist session row | rate limit `rate_limited` (10/24h) | existing `012_rpc_core.sql` / `013_rpc_features.sql` |
| `submit_document` | `submit_document(p_case_id uuid, p_doc_type text, p_storage_path text)` | `uuid` | `unauthorized_case_access` | `db/migrations/20261020000001_rpc_sos_and_uploads.sql` |
| `expire_sos` | cron function (no public grant) | — | — | `db/migrations/20261014_014_cron_functions.sql` |

Security invariants (Lane D sign-off):
- `accept_sos` + `create_case_from_sos`: `SECURITY DEFINER`, `set search_path = public, extensions`, `revoke execute ... from public`; `create_case_from_sos` revoked from `authenticated, anon, service_role` (internal helper only).
- Row lock: `UPDATE ... WHERE status = 'open'` returns at most one row — exactly one winner.
- `sos_requests` published to `supabase_realtime` publication (channel `sos:{district}`, TRD §6.5).

## 2. Lane B — Client/UI contracts (consumes)

| Screen | Contract dependency | Stub behavior (W3) |
|---|---|---|
| SOS screen (giant button) | POST `/rest/v1/sos_requests`; realtime `sos:{district}` | Broadcast SOS; join district channel |
| Advocate inbox | GET `/rest/v1/sos_requests?status=eq.open&district=in.(...)` | Verified advocates in district only |
| Accept action | POST `/rest/v1/rpc/accept_sos` `{p_sos_id}` | `NULL` result → "already taken" toast |
| Case created | case appears on both screens | advocate_id + case_type `bail` |
| Checklist UI | GET `/rest/v1/checklist_items?case_id=eq.{id}&order=importance.desc` | States: `suggested_pending_advocate → approved`; "Suggested" vs "Approved by your lawyer"; disclaimer banner |
| Triage Q&A form (Bangla) | POST `/rest/v1/rpc/submit_triage` → **hardcoded template stub** | Returns template checklist items, no real AI |

No screen blocks on a live backend/AI response — all wired to mocks/stubs matching the contract until Wednesday swap.

## 3. Lane C — AI/Infra contracts (publishes)

| Interface | Route / Schema | Notes |
|---|---|---|
| `/v1/ai/triage` | `POST {case_type, answers?}` → `{case_type, urgency, overview_bn, actions_bn[], checklist[], questions_to_ask_lawyer_bn?, disclaimer_bn, model, prompt_version, cached}` | Scaffold: route + Zod schema + fallback plumbing; provider response mocked |
| Triage response schema | `schemas/triage.ts` (`TriageResponseSchema`) | Max 15 checklist items, max 5 actions; `importance ∈ {high,medium,low}`; `disclaimer_bn` mandatory; banned-phrase post-filter |
| Realtime | channel `sos:{district}` on `sos_requests` publication | Exactly one channel per district set (widget test) |
| Rate limit | `/v1/rate/check` `{action}` → `{allowed, remaining, reset_at}` | Shared limiter for pre-flight UX |

JSON schema frozen — W4 real-AI swap uses the identical schema (golden set validates the swap).

## 4. Lane D — Admin Ops / QA contracts (publishes)

| Artifact | Content | Status |
|---|---|---|
| `db/tests/rls_test.sql` | 20 assertions (D-1..D-20), each in its own `begin...rollback` block, idempotent via `on conflict do nothing` | Green baseline; no new table without RLS + assertion in same PR |
| Seed fixtures | `db/seed.sql` — 3 advocates (2 verified w/ PIN 1234, 1 pending), 3 cases, bail checklist items (1 approved, rest pending) | Sprint 3 state |
| Golden set skeleton | 30-input structure for W4 gate G-1.2 (see `docs/golden_set/W3-skeleton.md`) | Documented |

## 5. Realtime event names (frozen)

| Event | Channel | Payload |
|---|---|---|
| SOS broadcast | `realtime:public:sos_requests` / channel `sos:{district}` | new/updated `sos_requests` row |
| Case created | `realtime:public:cases` | new `cases` row (sos_id link) |
| Checklist update | `realtime:public:checklist_items` | per-case delta |

## 6. Sign-off

- Lane A (Backend/DB): ✅ RPC signatures accepted
- Lane B (Client/UI): ✅ Contracts mapped to screens
- Lane C (AI/Infra): ✅ Worker route + schema + events frozen
- Lane D (Admin Ops/QA): ✅ RLS + seed + golden-set skeleton agreed

No further interface changes this sprint without Monday triage (max 2 in / 1 out). Any mismatch caught at Wednesday integrate checkpoint, not Friday.
