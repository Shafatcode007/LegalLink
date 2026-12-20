# LegalLink — Member 2 (Backend/DB Lead) Smoke Test List
**Sprints:** W4 + W5 + W6  
**Owner:** Member 2 — Backend & Database Lead (migrations, RPCs, RLS, cron, storage, audit)  
**Status:** Draft — mark each checkbox when the smoke test passes on `main`.

---

## Sprint 4 — W4: Real AI + Timeline + Offline Read Spike

| # | Task | Smoke Test / Done Rule | Status |
|---|------|------------------------|--------|
| S4-1 | `ai_triage_sessions` table migration | Table exists in `supabase/migrations/` and `db/migrations/`; SHA256 parity confirmed; RLS enabled | [ ] |
| S4-2 | `submit_triage` RPC (10/24h rate limit) | Calling `submit_triage` 11 times in 24h returns rate-limit error on 11th; valid call inserts row into `ai_triage_sessions` | [ ] |
| S4-3 | Hearing/amendment RPCs + `request_update` dedupe (1/24h) | Second `request_update` for same case within 24h is rejected; hearing amendment creates new version, never updates published row | [ ] |
| S4-4 | Case overview behind `has_case_access()` | Non-party caller gets 0 rows / access denied; party caller reads own case | [ ] |
| S4-5 | Audit rows for AI triage sessions | Every `submit_triage` writes an `audit_logs` row with action `triage.run` | [ ] |
| S4-6 | Template-membership SQL filter (AI cannot invent checklist items) | Checklist item not in `checklist_templates` for that `case_type` (and without `ai_extra=true`) is dropped/rejected | [ ] |
| S4-7 | Dual-folder migration sync (`db/` ↔ `supabase/`) | Every migration file exists in both folders with identical SHA256 | [ ] |
| S4-8 | RLS policies on new tables | New tables have `ALTER TABLE ... ENABLE ROW LEVEL SECURITY` immediately after creation; policies use `USING`/`WITH CHECK` correctly | [ ] |

**Sprint 4 Done Gate:** All S4 checkboxes checked; `db/tests/rls_test.sql` passes ×2 (no drift).

---

## Sprint 5 — W5: HITL Publish + Billing (HTML) + Offline Write Spike

| # | Task | Smoke Test / Done Rule | Status |
|---|------|------------------------|--------|
| S5-1 | `expire_drafts` cron (drafts > 7 days → archived) | Draft older than 7 days is set to `archived` after cron runs; advocate notified | [ ] |
| S5-2 | Invoice RPC wiring: `next_invoice_no`, record payment | `next_invoice_no` returns `INV-{YEAR}-{SEQ}` unique per advocate; sequence resets every 1 January | [ ] |
| S5-3 | Party-only RLS on invoices/invoice_items/payments | Client A cannot read Client B's invoice; advocate cannot write invoice for another advocate's case | [ ] |
| S5-4 | `server-side updated_at` merge rules prep | Trigger sets `updated_at = now()` on every update for all mutable tables | [ ] |
| S5-5 | Notification dedupe | Duplicate notification with same `dedupe_key` is not inserted twice | [ ] |
| S5-6 | `publish_ai_summary` RPC (pgcrypto PIN verify, lockout after 5 attempts) | Correct PIN publishes draft; 5 wrong PINs lock account for 30 minutes; invalid PIN returns NULL (counter commits) | [ ] |
| S5-7 | `admin_force_publish` RPC | Requires `is_admin()` AND non-empty reason; sets `published_by='admin_override'`; writes audit row | [ ] |

**Sprint 5 Done Gate:** All S5 checkboxes checked; draft-invisibility + PIN-lockout tests green.

---

## Sprint 6 — W6: Offline Product-Wide + Release + All Gates

| # | Task | Smoke Test / Done Rule | Status |
|---|------|------------------------|--------|
| S6-1 | Write-merge rules final (`updated_at` tombstones) | Last-write-wins by `updated_at` for normal fields; soft-delete tombstone applied on sync | [ ] |
| S6-2 | `sqlfluff` clean on all SQL | `sqlfluff lint` passes with 0 errors on all migration files | [ ] |
| S6-3 | **RLS denial matrix script (`G-4.3`)** | Automated script asserts all denial scenarios (client can't read other client's data, admin-only actions blocked, etc.) | [ ] |
| S6-4 | Admin audit views final | Admin can query `audit_logs`; non-admin gets 0 rows / access denied | [ ] |
| S6-5 | Migration parity final (`db/` ↔ `supabase/`) | All migrations present in both folders with identical content | [ ] |

**Sprint 6 Done Gate:** All S6 checkboxes checked; `G-4.3` RLS denial proof captured; RLS + golden set green on `main`.

---

**Overall Done:** All 4 sprint sections complete and signed off by Member 4 (QA/Ops Lead).
