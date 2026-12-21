# W5 Drift Guard — RLS suite ×2 plus W5 checks

**Date:** 2026-12-21
**Branch / base:** `role-d/w5-qa-ops`, based on `main` @ `aedc9d9`
**Status:** **NOT RUN locally.** The QA machine is native Windows with no Docker, WSL, `psql` or Supabase CLI, so nothing in this file has run against any database yet. CI (`db-rls-guard` in `.github/workflows/ci.yml`) runs the same sequence on the PR, and that run is the first evidence. Fill in the table below from the CI log or a WSL2 run.

## What this branch adds to the suite

| File | New | Runs in CI |
|---|---|---|
| `db/tests/rls_test.sql` | D-25 draft invisibility, D-26 PIN lockout, D-27 email/Google `complete_signup`, D-28 email/Google RLS isolation | ×2 (existing steps) |
| `db/tests/w5_demo_seed_check.sql` | W5 seed fixtures present and consistent; demo path `draft → PIN 1234 → client sees` | ×2 (new step "W5 demo seed check (x2)") |

`rls_test.sql` stays self-contained: every block runs inside `begin; … rollback;` with its own fixed UUIDs, and none reads `db/seed.sql` rows.

## Run this in WSL2 (native Supabase CLI)

`supabase start` auto-loads `supabase/seed.sql`, which now mirrors `db/seed.sql`, and the seed is not idempotent. So reset without the auto-seed first, the same way CI does (see conformance item C-8):

```bash
supabase stop --no-backup && supabase start
supabase db reset --local --no-seed
export PG=postgresql://postgres:postgres@127.0.0.1:54322/postgres
psql -v ON_ERROR_STOP=1 "$PG" -f db/seed.sql
psql -v ON_ERROR_STOP=1 "$PG" -f db/tests/rls_test.sql            # pass 1
psql -v ON_ERROR_STOP=1 "$PG" -f db/tests/rls_test.sql            # pass 2
psql -v ON_ERROR_STOP=1 "$PG" -f db/tests/w4_w6_denial_matrix.sql
psql -v ON_ERROR_STOP=1 "$PG" -f db/tests/w5_demo_seed_check.sql  # pass 1
psql -v ON_ERROR_STOP=1 "$PG" -f db/tests/w5_demo_seed_check.sql  # pass 2
psql -v ON_ERROR_STOP=1 "$PG" -f db/tests/sos_lifecycle_test.sql
```

Expected last lines: `*** ALL HITL RLS TESTS PASSED ***` on both RLS passes, the notice `W4-W6 SQL denial matrix and positive controls passed`, and `*** W5 DEMO SEED CHECK PASSED ***` on both seed-check passes.

If an assertion fails, fix the test or the fixture. Never fix a migration. A failure caused by a migration goes to `docs/qa/W5-contract-conformance.md` as a Lane A item, with the output.

## Results

| Step | Result | Output (trimmed) | Source (CI run URL or WSL2) |
|---|---|---|---|
| Seed | pending | | |
| RLS pass 1 | pending | | |
| RLS pass 2 | pending | | |
| Denial matrix | pending | | |
| W5 seed check pass 1 | pending | | |
| W5 seed check pass 2 | pending | | |
| SOS lifecycle | pending | | |
