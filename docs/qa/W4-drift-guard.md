# W4 Drift Guard — RLS suite ×2 (S4-2)

**Date:** 2026-12-16
**Branch / base:** `role-d/w4-qa-ops`, based on `main` @ `27ba453`
**Status:** NOT RUN. Pass 1 and pass 2 are both pending.

## Why it was not run

The session machine is native Windows with no Docker, no WSL, no `psql` and no Supabase CLI. Nothing ran against any database, local or remote. The CI workflow (`.github/workflows/ci.yml`) runs the same suite on every PR to `main`: seed, `rls_test.sql` ×2, then `w4_w6_denial_matrix.sql` ×2. Opening the PR for this branch will therefore produce the first live evidence.

## Run this in WSL2 (frozen sequence)

```bash
supabase stop --no-backup && supabase start
psql -v ON_ERROR_STOP=1 "postgresql://postgres:postgres@127.0.0.1:54322/postgres" -f db/seed.sql
psql -v ON_ERROR_STOP=1 "postgresql://postgres:postgres@127.0.0.1:54322/postgres" -f db/tests/rls_test.sql   # pass 1
psql -v ON_ERROR_STOP=1 "postgresql://postgres:postgres@127.0.0.1:54322/postgres" -f db/tests/rls_test.sql   # pass 2
# recommended: the new seed rows share cases with Rifat's matrix
psql -v ON_ERROR_STOP=1 "postgresql://postgres:postgres@127.0.0.1:54322/postgres" -f db/tests/w4_w6_denial_matrix.sql
```

Both passes must end with `*** ALL HITL RLS TESTS PASSED ***`. Paste the trimmed output below.

| Pass | Result | Output (trimmed) |
|---|---|---|
| 1 | ☐ pending | |
| 2 | ☐ pending | |
| denial matrix | ☐ pending | |

## What was checked without a database

- **New fixture ids don't collide.** D-21..D-24 use the `d21…`–`d24…` uuid prefixes and phones `+8801700000981`–`988`. The seed uses `77777777-…` and `88888888-…`. None of these appear anywhere else under `db/` or in `supabase/seed.sql`.
- **No state leaks between passes.** Each new block runs in its own `begin … rollback`, like D-1..D-20, so pass 2 starts from the same state as pass 1.
- **D-23 accepts only the expected error.** Its handlers catch `insufficient_privilege` only, so a `D-23 FAILED` raise propagates. Insert, update and delete on `ai_triage_sessions` are revoked from `authenticated` in `20261214100101_w4_triage_timeline.sql:3-8`.
- **The seed doesn't break the denial matrix.**
  - Case `…301` deliberately gets no triage row. The matrix expects `submit_triage` on it to create a fresh session, not replay one.
  - Client A (`…101`) has no seeded triage rows, so its 10-per-24h quota assertions are unaffected.
  - The seeded rows are dated `now() - 2 days`, outside every rate-limit window.
- **No trigger affects the new rows.** No trigger fires on insert into `ai_triage_sessions` or `checklist_items`; `checklist_client_update_guard` is update-only.

**Caveat:** the W4 seed block is idempotent (fixed uuids, `on conflict do nothing`), but `db/seed.sql` as a whole still isn't. The Sprint 1 inserts into `auth.users` have no conflict clause, so run the seed only on a fresh reset, as the file header says.
