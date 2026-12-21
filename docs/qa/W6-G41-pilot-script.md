# W6 Gate G-4.1: 20-Step Manual Pilot (S6-2, S6-7)

**Source:** [`docs/updates/W6-contract-freeze.md`](../updates/W6-contract-freeze.md) §4.2. The Step and Pass condition columns below are copied unchanged. Lane D added the Web result, Android result and Evidence columns.
**Owner:** Mehadi (Lane D) plus a second team member to sign.
**Status:** **NOT RUN.** It is blocked until freeze §7 is signed. The live run is a manual job for two people on Web (Pages) and an Android APK. No agent can tick this table.
**Rule:** tick a box only for a step you watched pass. Put the evidence in `docs/evidence/G-4.1/` (`step-NN-web.png`, `step-NN-android.png`, or a short note), with no tokens, signed URLs or personal data in it.

## Pilot table

| # | Step | Pass condition | Web result | Android result | Evidence | Sign-off (1) | Sign-off (2) |
|---|---|---|---|---|---|---|---|
| 1 | Client registers — **W6-aligned: email/password or Google OAuth** (phone OTP permanently removed, W5) | session created, role = client | [ ] | [ ] | | [ ] | [ ] |
| 2 | RLS probe: client B opens client A's case URL | access error / zero rows — never data | [ ] | [ ] | | [ ] | [ ] |
| 3 | Client posts an SOS with a Bangla voice description | row created, follows the SOS state machine | [ ] | [ ] | | [ ] | [ ] |
| 4 | Verified advocate in that district gets push + Realtime alert | alert within 15 s | [ ] | [ ] | | [ ] | [ ] |
| 5 | Two advocates tap Accept on the same SOS simultaneously | exactly one wins; loser sees "already taken" | [ ] | [ ] | | [ ] | [ ] |
| 6 | Case is created automatically on accept | case linked to the SOS, consent row created | [ ] | [ ] | | [ ] | [ ] |
| 7 | AI triage + checklist appears as "Suggested" | items `suggested_pending_advocate`, disclaimer visible | [ ] | [ ] | | [ ] | [ ] |
| 8 | Client uploads an FIR photo | document `uploaded`, signed URL works, 15-min expiry | [ ] | [ ] | | [ ] | [ ] |
| 9 | Advocate approves/edits the checklist | client sees "Approved by your lawyer" | [ ] | [ ] | | [ ] | [ ] |
| 10 | **W6-aligned: Gemini-down drill** — Worker env key blanked/unreachable, re-run triage + summarize | template output (`model: "template"`, `fallback_used: true`) + "AI is busy" note; flow **not blocked**; zero unhandled 429s | [ ] | [ ] | | [ ] | [ ] |
| 11 | Advocate logs a hearing | hearing stored with `published_at` null | [ ] | [ ] | | [ ] | [ ] |
| 12 | Advocate publishes the hearing | client timeline shows it | [ ] | [ ] | | [ ] | [ ] |
| 13 | Client taps "Request update" twice in a row | second call deduped (1 per 24 h) | [ ] | [ ] | | [ ] | [ ] |
| 14 | Advocate generates an AI Bangla summary | draft only; client cannot see it | [ ] | [ ] | | [ ] | [ ] |
| 15 | Client attempts to read that draft directly via the API | 0 rows (HITL database-enforced; `rls_test.sql` D-5) | [ ] | [ ] | | [ ] | [ ] |
| 16 | Advocate publishes the summary with the 4-digit PIN | client gets push, text appears on the phone | [ ] | [ ] | | [ ] | [ ] |
| 17 | PIN lockout drill: 5 wrong PINs | locked 30 min with attempts shown | [ ] | [ ] | | [ ] | [ ] |
| 18 | **W6-aligned: advocate creates an invoice (15% VAT) and it renders as HTML** (`HtmlWidget`) | invoice renders as HTML; signed-PDF URL **deferred** (no `/v1/invoice/pdf` route — R7). Note: no seed invoice fixtures (R12) — create during rehearsal or add fixtures first | [ ] | [ ] | | [ ] | [ ] |
| 19 | Offline drill: airplane mode → browse case → add a note → reconnect | queued badge → "All changes saved"; server row matches; `accept_sos`/PIN never queued | [ ] | [ ] | | [ ] | [ ] |
| 20 | Admin force-publish with a reason | `published_by='admin_override'` + audit row | [ ] | [ ] | | [ ] | [ ] |

## S6-7: step 1 with both sign-in paths

Step 1 passes only when **both** paths work on **both** form factors. OTP must not appear anywhere, and nobody uses a phone number to sign in.

| Path | Web: session + role = client | Android: session + role = client | OTP screen never shown | Evidence |
|---|---|---|---|---|
| Email/password (fresh account; this is the demo's single fresh registration, freeze §6) | [ ] | [ ] | [ ] | |
| Google OAuth | [ ] | [ ] | [ ] | |

Blocker: hosted auth still reports `phone: true` (freeze §8, triage T-6). Even if both rows pass, "OTP not used" cannot be ticked until that is resolved or triage accepts it.

## Related

Lane C's [`W6-G-4.1-pilot-checklist.md`](W6-G-4.1-pilot-checklist.md) (PR #62) maps each step to its automated proof and verifies the outbox contract by reading the code. This file is the record of the live run. Two corrections to that checklist go to triage (T-9): the seed has had invoice fixtures since #61, and `w5_hitl_summary_test.sql` proves lockout but never a correct-PIN publish (T-7).

## Setup and fixtures

- **Database:** decide which one at triage. `db/seed.sql` runs only on a fresh local DB and is never run against staging or prod (freeze §4.1). A live pilot on hosted `pxfbrapkosgwvplztfxk` therefore has no seed accounts, and each role needs a real account. A pilot on local Supabase uses the seed accounts below, but Pages cannot reach a local database.
- **Seed accounts (local only):** email advocate `advocate.w5@legallink.test` (PIN `1234`), email client `client.w5@legallink.test`, Google-shaped client `google.client.w5@legallink.test`. Demo password: `LegalLink-W5-demo`, a local fixture only. The phone-era seed users `…01/02/03` (clients), `…201/202/203` (advocates) and `…301` (admin) have no password.
- **Step 18 invoice:** seed invoices `INV-{year}-0001` (partially_paid), `-0002` (paid) and `-0003` (draft) on the W5 advocate. The alternative is to create one during the rehearsal with `create_invoice`.
- **Step 10 drill:** Lane C blanks or blocks the Gemini key in a Worker env that is not prod, or runs `wrangler dev` with no key. Fix C-6 (corrupted template strings, triage T-4) first. Otherwise the drill shows broken Bangla.
- **Step 19:** only the outbox whitelist is queued (freeze §1.3). Check that `accept_sos` and PIN publish are refused while offline and never enter the queue.

## SQL pre-proof (planned; written only after §7 sign-off)

Before the live run, a rollback-only test, `db/tests/w6_g41_sql_proof.sql`, runs on the seeded local DB and proves the steps SQL can reach:

| Step | What the SQL proves | Existing coverage today |
|---|---|---|
| 2 | Client B gets 0 rows for client A's case | `rls_test.sql` D-1, D-28 |
| 5 | Two accepts on one SOS: one winner, the loser gets NULL | `rls_test.sql` D-16, `accept_sos_race.py` |
| 13 | A second `request_update` within 24 h is deduped | `w4_w6_denial_matrix.sql` |
| 15 | Client reads of a draft return 0 rows (base table and view) | `rls_test.sql` D-5, D-25 |
| 16 | Correct PIN publishes; the client then sees the text | `rls_test.sql` D-26, `w5_demo_seed_check.sql` |
| 17 | 5 wrong PINs: locked for 30 minutes, 6th attempt rejected | `rls_test.sql` D-26 |
| 18 | Invoice 15% VAT and totals pass the 007 checks; number is `INV-{Dhaka year}-{seq}` | `w5_demo_seed_check.sql` |
| 20 | `admin_force_publish` with a reason gives `published_by='admin_override'` plus an audit row | `w4_w6_denial_matrix.sql` |

The SQL proof backs the live run but does not replace it. The live columns above are ticked from the live run only.

## Sign-off

| Role | Name | Date | Signature |
|---|---|---|---|
| Runner (Lane D) | Mehadi Hasan | | |
| Second signer | | | |
