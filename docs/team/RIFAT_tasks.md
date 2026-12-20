# LegalLink — Rifat (Backend/DB Lead, Member 2) Tasks
**Sprints:** W5 + W6  
**Role:** Backend & Database Lead (migrations, RPCs, RLS, cron, storage, audit, auth enablement)  
**Status:** Draft — tick each box when the smoke test passes on `main`.  
**Plan change (W4→W5):** Auth is email/password + Continue with Google (OTP removed). Supabase email provider + Google OAuth enabled; role via `complete_signup`.

---

## Sprint 5 — W5: HITL Publish + Billing (HTML) + Offline Write Spike

| # | Task | Done Rule | Status |
|---|------|-----------|--------|
| S5-1 | `expire_drafts` cron (drafts > 7 days → archived) | Draft older than 7 days set to `archived` after cron runs; advocate notified | [ ] |
| S5-2 | Invoice RPC wiring: `next_invoice_no`, record payment | `next_invoice_no` returns `INV-{YEAR}-{SEQ}` unique per advocate; sequence resets every 1 January | [ ] |
| S5-3 | Party-only RLS on `invoices`, `invoice_items`, `payments` | Client A cannot read Client B's invoice; advocate cannot write invoice for another advocate's case | [ ] |
| S5-4 | Server-side `updated_at` merge rules | Trigger sets `updated_at = now()` on every update for all mutable tables | [ ] |
| S5-5 | Notification dedupe | Duplicate notification with same `dedupe_key` not inserted twice | [ ] |
| S5-6 | `publish_ai_summary` RPC (pgcrypto PIN verify, lockout after 5) | Correct PIN publishes draft; 5 wrong PINs lock account 30 minutes; invalid PIN returns NULL (counter commits) | [ ] |
| S5-7 | `admin_force_publish` RPC | Requires `is_admin()` AND non-empty reason; sets `published_by='admin_override'`; writes audit row | [ ] |
| S5-8 | **Auth: enable Supabase email provider + Google OAuth** | Users sign up/in with email/password and "Continue with Google"; phone OTP removed; role claim via `complete_signup` | [ ] |
| S5-9 | Tie PIN onboarding to new auth flow | 4-digit PIN set during onboarding; stored as `pin_hash` (pgcrypto `crypt`); changeable in profile | [ ] |

**S5 Done Gate:** Draft older than 7 days archives; invoice numbering unique per advocate; client cannot read another client's invoice; PIN lockout after 5 failures; email + Google sign-in works.

---

## Sprint 6 — W6: Offline Product-Wide + Release + All Gates

| # | Task | Done Rule | Status |
|---|------|-----------|--------|
| S6-1 | Write-merge rules final (`updated_at` tombstones) | Last-write-wins by `updated_at` for normal fields; soft-delete tombstone applied on sync | [ ] |
| S6-2 | `sqlfluff` clean on all SQL | `sqlfluff lint` passes with 0 errors on all migration files | [ ] |
| S6-3 | RLS denial matrix script (`G-4.3`) | Automated script asserts all denial scenarios (client A can't read client B, admin-only blocked, etc.) | [ ] |
| S6-4 | Admin audit views final | Admin can query `audit_logs`; non-admin gets 0 rows / access denied | [ ] |
| S6-5 | Migration parity final (`db/` ↔ `supabase/`) | All migrations present in both folders with identical content (SHA256 parity) | [ ] |
| S6-6 | **Auth RLS check for email/Google users** | `profiles` RLS unaffected by sign-in method; role claim intact; Google/email users subject to same policies | [ ] |

**S6 Done Gate:** `sqlfluff` clean; RLS denial matrix script passes; admin audit views admin-only; migration folders identical.

---

## Commit Message Convention (Rifat)
`feat(db): <description>` / `fix(db): <description>` / `chore(db): <description>`  
Example: `feat(db): publish_ai_summary RPC with pgcrypto PIN verify and lockout`
