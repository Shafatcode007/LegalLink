# W6 Gate G-4.3: Live RLS Denial Proof (S6-3)

**Source:** [`docs/updates/W6-contract-freeze.md`](../updates/W6-contract-freeze.md) §4.4. This gate is never cut (§5).
**Owner:** Mehadi (Lane D), with a witness.
**Status:** automated backing tests are green in CI on `main` (see §1). The **live demonstration has not been run yet**. It needs freeze §7 signed, two client accounts, and a person running it. No agent can tick the live columns.

## 1. Automated backing tests (run first)

| # | Attempt (as client B) | Required outcome | Backing test | CI on `main` |
|---|---|---|---|---|
| 1 | Read client A's case row | 0 rows / access denied | `rls_test.sql` D-1 (cases), D-2 (hearings), D-3 (documents), D-4 (invoices), plus D-28 (email/Google clients) | Green ×2 on `aedc9d9` ([run](https://github.com/Shafatcode007/LegalLink/actions/runs/50738037687/job/156566626366)); `ed87efe` is pending |
| 2 | Reopen a document signed URL after 15 min | 403 expired | `db/tests/g43_signed_url.py` (needs `G43_SIGNED_URL`; checks 200 before expiry and 403 after, never prints the token), plus D-19/D-20 party isolation | D-19/D-20 green in CI. `g43_signed_url.py` **is not in CI** and must be run by hand |
| 3 | Read a `draft` `ai_summaries` row | 0 rows | `rls_test.sql` D-5, plus D-25 (base table and `client_ai_summaries` view) | Green ×2 |
| 4 | API `INSERT` into `audit_logs` | rejected | `rls_test.sql` D-6, plus D-13 (DELETE denied) | Green ×2 |

Broader suite: D-7…D-24 cover admin RPC elevation, the unverified-advocate SOS feed, the re-apply cap, the `sos_already_taken` race, triage-session isolation and the realtime publication. D-25…D-28 cover W5 HITL and auth. All are in `rls_test.sql` and run twice by CI.

## 2. Live run (as client B)

Use the PostgREST API with client B's own session JWT and the public publishable key. Never use the service-role key. Redact the JWT and the signed-URL token in every screenshot and in this file.

| # | Live command or action | Expected | Observed | Pass | Evidence |
|---|---|---|---|---|---|
| 1 | `GET /rest/v1/cases?id=eq.<client A case id>` as B | `[]` (HTTP 200, 0 rows) | | [ ] | |
| 2 | Open a signed document URL right away, then again after 15 min (`python3 db/tests/g43_signed_url.py`) | 200, then 403 | | [ ] | |
| 3 | `GET /rest/v1/ai_summaries?state=eq.draft` and `GET /rest/v1/client_ai_summaries` as B | `[]` from the base table; no draft in the view | | [ ] | |
| 4 | `POST /rest/v1/audit_logs` as B | 401/403 with Postgres `42501` | | [ ] | |

Recording: `docs/evidence/G-4.3/` (screen recording link plus trimmed request/response text). The pre-recorded fallback video of G-4.2 and G-4.3 is part of the demo-day freeze (`W6-release-gate.md` §4).

## 3. Open before the live run

- [ ] Freeze §7 signed.
- [ ] Choose the target DB: hosted needs two real client accounts and a case owned by A. Local uses seed clients `…e5…101` / `…e5…102` and seed cases.
- [ ] A document exists on client A's case, for the signed URL.
- [ ] A witness is booked.

## Sign-off

| Role | Name | Date | Signature |
|---|---|---|---|
| Runner | Mehadi Hasan | | |
| Witness | | | |
