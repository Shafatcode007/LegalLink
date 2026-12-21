# Week 6 · Lane A · Backend and database

Local candidate based on main at `309c26e`. No hosted deployment or sign-off.

## Section 8 entries for Lane D

Team confirmations received December 21, 2026. Mehadi owns the signed freeze. Copy these decisions into its change log at triage.

| Reference | Confirmed resolution |
| --- | --- |
| §2.1 | Main has 39 migrations through 20261220000003. Record the approved increase to 40 when 20261221000001 lands in both folders. |
| §2.2 | Retain complete_signup(p_role, p_full_name, p_language default 'bn'). No phone argument. The four-parameter signature is retired. |
| §2.2 R9 | Close R9. Retain record_payment(uuid, numeric, payment_method, text, integer) from 20261214100201, including p_expected_version. |
| §2.3 | Retain both conflict codes. Version guards use conflict_stale_version. Payment and offline replay RPCs use sync_conflict. |

Correction to the memo about overloads: migration 20261220000003 line 3 drops the four-argument signature. db/tests/w5_auth_pin.sql checks its absence on a clean replay. The hosted migration list alone cannot confirm actual function definitions.

## G-4.3 rehearsal

Use an authorized case party's session to sign a seeded, non-sensitive hosted document for 900 seconds. The dashboard's day-based custom link is unsuitable. A signed link grants access to its holder. Keep it out of chat, command history and the evidence pack. From the repository root on Windows, enter the fresh link privately at the prompt.

```powershell
python -c "import getpass, os, runpy; os.environ['G43_SIGNED_URL'] = getpass.getpass('Fresh hosted test URL (hidden): '); runpy.run_path('db/tests/g43_signed_url.py', run_name='__main__')"
```

Record only the test time, project, status codes and result. Require HTTP 200 before expiry and HTTP 403 at expiry plus two seconds. Escalate any other result at triage. The cause of the local result remains unverified. No change to the probe or acceptance criteria.

## Local verification

- S6-1. The sync tests cover stale edits, JSON replacement, tombstones, critical version changes and denied replay. Run `python db/tests/consent_race.py` with local PG_URL to overlap an edit and revocation. Both sessions roll back. This assumes the default READ COMMITTED isolation and one authenticated actor per request. Missing consent records retain the existing case policies. A later explicit grant permits access again.
- S6-2. Run `sqlfluff lint db/migrations supabase/migrations` with SQLFluff 4.6.1. Five historical files received formatting, explicit SQL aliases or comment wrapping only.
- S6-3. Run the §4.5 fresh local seed and drift guard. The SQL suite includes RLS, denial matrix, HITL, auth/PIN, demo seed, SOS lifecycle and w6_release. Run the concurrent SOS and consent tests separately. The signed URL probe requires local Storage and a newly signed private object with a 900-second lifetime.
- S6-4. The existing security-invoker admin_audit_events view is checked against a real override. Both client and advocate must see zero rows in the view and base audit log.
- S6-5. Run `bash scripts/verify_migration_sync.sh`. All 40 names and SHA-256 hashes matched locally.
- S6-6. Local auth fixtures exercise email and Google profile isolation and app metadata role claims. They do not perform a live OAuth exchange.

The retention test checks both sides of the 30-day boundary. The new migration allows the purge to clear input_redacted while retaining session metadata. Purged text cannot be restored by rolling back a migration. Review hosted schedules before applying the candidate to avoid duplicate notifications.

## Local gate result

The clean full Supabase restart, seed, double drift guard, SQLFluff and both concurrency tests passed. G-4.3 item 2 remains **blocked**. A disposable private PDF returned HTTP 200 before expiry and still returned 200 at exp + 2 seconds on the real 900-second test. A separate five-second diagnostic returned 200 before expiry and 400 at exp + 2 seconds. This does not establish the cause or the hosted behavior. Keep the 403 assertion unchanged. Verify the deployed Storage path with a private test fixture before sign-off. Do not use sensitive client documents.

## Hosted check on December 21

Dashboard history matched the 39 baseline version IDs through 20261220000003. This verifies IDs only. The W6 migration remains local. The documents bucket accepted a temporary test PDF and confirmed its deletion. The dashboard only offered days or longer for custom expiry. Flutter uses 15 minutes with the caller's Storage session.

### G-4.3 item 2 — December 21 hosted evidence (UTC)

**Blocked pending triage.** Hosted Storage denied the expired link with HTTP 400. Section 4.4 requires 403. The probe and acceptance criteria remain unchanged.

Each run used a temporary client, a synthetic case, and a dummy PDF in the private documents bucket. The client signed the URL for 900 seconds. Reads used the signed URL alone with Cache-Control set to no-cache.

| Run | Evidence |
| --- | --- |
| 1 | Stock probe started 11:45:15, returned 200 on the second read at 11:59:58 and exited 1. Elapsed time was only 883 seconds. |
| 2 | Token expiry 12:15:46. Stock probe exited 1 with 200. The immediate diagnostic read showed HTTP 200 at server time exp − 17 s. At exp + 43 s the server returned 400. |
| 3 | Token expiry 12:31:51. Independent diagnostic rechecked the clock at intervals up to five seconds. Server Date confirmed HTTP 200 at exp − 899 s, 400 at exp + 2 s and 400 at exp + 10 s. |

The stock probe's single long sleep ended early in this environment. These runs provide no evidence of successful access after the verified expiry time. Recheck the clock before interpreting the local 200 as well. Request triage for the 400 versus 403 discrepancy and for a timer correction before changing the gate. All three cleanup checks returned zero remaining fixture users, profiles, cases, document records and Storage objects.

The hosted migration ledger confirmed 39 versions through 20261220000003. Main advanced to 309c26e before the Week 6 changes were committed locally.
