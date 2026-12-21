# W5 Demo Rehearsal — Thursday 6pm (S5-5)

**Demo goal (`docs/sprint.md` §S5):** notes → AI draft (invisible to client, with direct API proof) → PIN sign → client card → wrong PIN 5× → lockout countdown → HTML invoice → airplane mode: edit a hearing note on the phone → reconnect → the edit lands server-side.
**Run by:** people, on three targets: Web < 600 px, Web ≥ 600 px and Android. Tick a box only after seeing the expected result yourself. A witness signs at the end.

## Setup (fresh local stack)

```bash
supabase stop --no-backup && supabase start
supabase db reset --local --no-seed
psql -v ON_ERROR_STOP=1 "postgresql://postgres:postgres@127.0.0.1:54322/postgres" -f db/seed.sql
psql -v ON_ERROR_STOP=1 "postgresql://postgres:postgres@127.0.0.1:54322/postgres" -f db/tests/w5_demo_seed_check.sql
```

Run the app with `USE_SUPABASE=true` plus the local `SUPABASE_URL`, `SUPABASE_ANON_KEY` and `WORKER_BASE_URL`. On the Android emulator the API host is `http://10.0.2.2:54321`.

| Fixture (`db/seed.sql`, Sprint 5 block) | Value |
|---|---|
| Advocate (email) | `advocate.w5@legallink.test` / `LegalLink-W5-demo`, PIN `1234` (এডভোকেট নাসরিন) |
| Client (email) | `client.w5@legallink.test` / `LegalLink-W5-demo` (ইমেইল ক্লায়েন্ট), case `e5111111-…-101` (property) |
| Client (Google) | `google.client.w5@legallink.test`, case `e5111111-…-102` (labor). Signing in needs real Google OAuth; locally, use the email client |
| Draft summary | `e5444444-…-401` on the email client's case |
| Published summary | `e5444444-…-402` on the Google client's case |
| Invoices | `INV-{YEAR}-0001` partially paid (৳11,500, ৳5,000 paid), `-0002` paid (৳3,450), `-0003` draft (৳2,300) |
| Hearing | `e5222222-…-201` on the email client's case (offline edit target) |

## Steps

| # | Step | Expected result | Web < 600 | Web ≥ 600 | Android |
|---|---|---|---|---|---|
| 1 | Advocate signs in with email and password | Lands on Home as advocate; no phone OTP screen anywhere | [ ] | [ ] | [ ] |
| 2 | Advocate opens case …-101, enters hearing notes, requests an AI draft | Bangla draft shown with `disclaimer_bn`; marked as a draft, not published | [ ] | [ ] | [ ] |
| 3 | **Direct API proof:** as the email client, `GET /rest/v1/client_ai_summaries?case_id=eq.e5111111-1111-1111-1111-111111111101` and `GET /rest/v1/ai_summaries?case_id=eq.…-101` | Both return `[]` (the draft is invisible) | [ ] | — | — |
| 4 | Advocate edits the draft and signs with PIN `1234` on the 4-digit PIN pad | Published; the PIN pad accepts exactly 4 digits | [ ] | [ ] | [ ] |
| 5 | Client signs in with email, opens case …-101 | The published summary card shows the final text | [ ] | [ ] | [ ] |
| 6 | Client opens `/invoices` | Sees `-0001` and `-0003` only; HTML detail renders (no PDF) | [ ] | [ ] | [ ] |
| 7 | Advocate opens `INV-{YEAR}-0001`, records a ৳1,000 bKash payment | Paid goes from ৳5,000 to ৳6,000; still partially paid | [ ] | [ ] | [ ] |
| 8 | Android in airplane mode: advocate edits hearing …-201 on `/hearing-log` | Edit queued; `SyncBadge` shows pending | — | — | [ ] |
| 9 | Turn airplane mode off | Outbox flushes; `SyncBadge` clears; the edit is visible on Web | — | — | [ ] |
| 10 | Conflict: edit the same hearing offline on Android and online on Web, then reconnect | Conflict sheet shows "Keep mine" / "Use theirs"; the chosen version wins | [ ] | [ ] | [ ] |

## Lockout drill (separate fresh reset)

Run the setup again first. The drill locks the advocate for 30 minutes.

| # | Step | Expected result | Web | Android |
|---|---|---|---|---|
| L1 | Advocate enters a wrong PIN 5 times on one draft | Each attempt rejected; the 5th starts a 30-minute countdown | [ ] | [ ] |
| L2 | Enter the correct PIN `1234` during the countdown | Still rejected (`pin_locked`); the draft stays a draft | [ ] | [ ] |

The same behaviour is asserted in SQL by `db/tests/rls_test.sql` D-26.

## Sign-off

| Rehearsed by | Witness | Date | Result |
|---|---|---|---|
| | | | |
