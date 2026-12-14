# W4–W6 database handoff

These changes extend the existing migrations 005, 007, 010, 013 and 018.
Apply migrations from one folder only. The other folder is a SHA-256 mirror.
Migration 20261215000101 schedules the hourly draft expiry job using
pg_cron. The owner can re-register it with `scripts/w5_schedule_expiry.sql`.

## Flutter RPC examples

[Download the JSON examples](w4-w6-rpc-examples.json) for 14 RPCs. Each
`rpc` entry contains the POST body for `/rest/v1/rpc/<name>`, the SQL result
encoded as JSON and the expected application errors. The examples use
independent rolled-back transactions with synthetic fixtures. IDs and
timestamps vary. The sample PIN belongs only to the local seed.
`request_update` returns void, shown as null. Handle an empty HTTP body.
For set-returning calls, no visible rows means an empty array.

The `columns` map uses PostgreSQL type names. A trailing `?` means nullable.
Map UUIDs and dates to strings, timestamptz to ISO-8601 UTC, bool to boolean,
int4 and int8 to integers, numeric to decimal and jsonb to JSON.
The `enums` map lists database values. For a PostgreSQL exception, read
`message` for the application error and `code` for SQLSTATE. A duplicate
amendment can return SQLSTATE 23505. Never expose invoice counters in the UI.
The expiry job runs only as the database owner.

## W4 integration

The PostgREST request to `/rest/v1/rpc/submit_triage` wraps the frozen
payload in the named PostgreSQL parameter.

```json
{"p_input":{"case_type":"bail","answers":{}}}
```

Live Flutter calls the Worker and then saves the result with this RPC.
The database quota applies at save time. The RPC does not invoke the Worker.
When output is omitted it returns active templates with `fallback_used=true`.
For Flutter payloads, top-level model, prompt_version, tokens_used and
fallback_used take precedence over nested telemetry.
If a Worker result is available, the existing optional `p_input.output`
field accepts that object. Only active matching templates become case
checklist rows. Explicit AI extras remain suggestions in the response.
Treat client-supplied output as untrusted. Do not send raw identity data.
A case-linked retry returns the original session for the same user and
records a `triage.run` event with `metadata.replay=true`. Count distinct
session IDs when measuring usage.
On `rate_limited` parse the exception detail JSON for `reset_at`.

Use `case_overview`, `create_hearing` and `amend_hearing` for the timeline.
Use the newest successor to display a correction. Earlier rows stay intact.
The assigned advocate sets `p_publish` when ready. Flutter can also insert the initial hearing directly as
the assigned advocate. It must use its own user ID for `entered_by`.
Amendments and version changes require the RPCs. `request_update` uses a rolling 24-hour window.

## W5 and W6 integration

- `create_invoice` allocates a number by advocate and Dhaka calendar year.
  Calling `next_invoice_no` independently consumes a number. Use invoice IDs
  for lookups. Invoice numbers can repeat across advocates.
- `record_payment` accepts invoice ID, amount in BDT, method, optional transaction
  ID and optional expected invoice version. Supply the version on outbox replay.
  Handle `sync_conflict` by refreshing the invoice before asking for confirmation.
- A failed `publish_ai_summary` returns null. Commit that call to preserve the
  failure count. Five failures in 30 minutes lock publishing for 30 minutes.
  Admin overrides require a reason. `admin_audit_events` follows audit log RLS.
- `sync_case_details` accepts court, district, case_number and parties.
  Compare the returned row with local edits. A stale timestamp returns the
  current row. `sync_hearing_draft` appends a version and rejects changed
  predecessors. Published hearings require amendment.
- `sync_document_delete` requires the uploader and the original server
  `updated_at`. Pull `document_tombstones` with an inclusive timestamp and
  deduplicate by ID. Protected documents return `sync_conflict`.

## Local verification

On a fresh isolated Supabase instance with migrations applied, run the
following against its local database. The seed is single-use.

```bash
set -e
psql "$LOCAL_DB_URL" -v ON_ERROR_STOP=1 -f db/seed.sql
for run in 1 2; do
  psql "$LOCAL_DB_URL" -v ON_ERROR_STOP=1 -f db/tests/rls_test.sql
  psql "$LOCAL_DB_URL" -v ON_ERROR_STOP=1 -f db/tests/w4_w6_denial_matrix.sql
done
psql "$LOCAL_DB_URL" -v ON_ERROR_STOP=1 -f db/tests/sos_lifecycle_test.sql
sqlfluff lint db/migrations supabase/migrations
```

For the HTTP part of G-4.3, set `G43_SIGNED_URL` privately to a fresh
15-minute signed test document URL and run `python db/tests/g43_signed_url.py`.
The probe expects 200 before expiry and 403 afterwards.

## Backend smoke test coverage

The CI database job runs `db/tests/w4_w6_denial_matrix.sql` twice after
seeding. Each pass rolls back its fixtures.

| Task IDs | Automated checks |
| --- | --- |
| S4-1, S4-7, S4-8, S6-5 | Migration sync script, RLS flags and cross-user denials |
| S4-2, S4-5, S4-6 | Quota, replay audit, template filtering, Flutter metadata |
| S4-3, S4-4 | Direct hearing insert, author check, amendment history, case visibility, duplicate requests |
| S5-1, S5-5 | Hourly cron registration, archival and one notification across two sweeps |
| S5-2, S5-3 | Per-year and per-advocate invoice counters, payments and access rules |
| S5-4, S6-1 | Server timestamps, stale changes, hearing versions, document tombstones |
| S5-6, S5-7 | PIN success and lockout, admin reason and override audit |
| S6-2 | SQLFluff command above |
| S6-3, S6-4 | SQL denial matrix and admin view. The HTTP probe runs separately. |

## Integration retest on 15 December 2026

With migration 20261215000101 installed on a fresh local database, both
SQL suites passed twice without running the manual scheduler script.
The SOS regression, SQLFluff and the sync validator passed. All 33 pairs
matched by SHA-256. The Flutter payload checks used the column and argument
names from main at 3396d67. The live application still needs a demo run.

## Local results on 14 December 2026

Both SQL suites passed twice after a clean Supabase rebuild. The SOS
regression passed. SQLFluff 4.6.0 passed on both migration folders and
all 32 migration pairs matched by SHA-256. Twelve concurrent submissions
gave ten successes and two rate limits. Four concurrent update requests
gave one success and three duplicate errors.

G-4.3 remains open. Local Supabase Storage returned HTTP 200 initially
and HTTP 400 after the full 900-second lifetime. A short probe also returned
400 with InvalidJWT on expiry. Access was denied. The documented HTTP 403
requires coordination with Storage and QA. The SQL checks are local evidence
only. Main-branch verification and team sign-off are pending.
