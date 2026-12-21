# W6 Drift Guard: RLS suite ×2 plus the W6 local gate (S6-1)

**Source:** freeze §4.5, `docs/agent_rules.md` §4.
**Status:** **S6-1 is open.** S6-1 counts only from a run on `main` after the W6 merges. The baseline below is the CI run on `main` before W6. No local run has happened, because the QA machine is native Windows with no Docker, WSL, `psql` or Supabase CLI.

## Sequence

The canonical sequence is freeze §4.5. Lane D's proposed wording adds `db reset --no-seed` (freeze §8, triage T-3):

```bash
supabase stop --no-backup && supabase start
supabase db reset --local --no-seed        # proposed: start auto-loads supabase/seed.sql; the seed is not idempotent
export PG=postgresql://postgres:postgres@127.0.0.1:54322/postgres
psql -v ON_ERROR_STOP=1 "$PG" -f db/seed.sql
psql -v ON_ERROR_STOP=1 "$PG" -f db/tests/rls_test.sql            # Run 1
psql -v ON_ERROR_STOP=1 "$PG" -f db/tests/rls_test.sql            # Run 2 (drift guard)
psql -v ON_ERROR_STOP=1 "$PG" -f db/tests/w5_hitl_summary_test.sql   # W6 local gate, run 1
psql -v ON_ERROR_STOP=1 "$PG" -f db/tests/w5_hitl_summary_test.sql   # W6 local gate, run 2
```

The CI superset runs on every PR: `rls_test.sql` ×2, `w4_w6_denial_matrix.sql` ×2, `w5_demo_seed_check.sql` ×2, `sos_lifecycle_test.sql`, `accept_sos_race.py`. `w5_hitl_summary_test.sql` is **not in CI** (triage T-7).

If Run 2 fails while Run 1 passes, there is state leakage. Fix it in the test or fixture, never in a migration. A migration defect goes to Lane A.

## Baseline (before W6, CI only)

| Commit on `main` | RLS ×2 | Denial matrix ×2 | W5 seed check ×2 | SOS lifecycle | accept_sos race | Source |
|---|---|---|---|---|---|---|
| `aedc9d9` (#60) | PASS | PASS | n/a (added by #61) | PASS | PASS | [CI job](https://github.com/Shafatcode007/LegalLink/actions/runs/50738037687/job/156566626366) |
| `ed87efe` (#61) | PASS | PASS | PASS | PASS | PASS | [CI job](https://github.com/Shafatcode007/LegalLink/actions/runs/50760154231/job/156637278633) |
| `5016110` (#62) | PASS | PASS | PASS | PASS | PASS | [CI job](https://github.com/Shafatcode007/LegalLink/actions/runs/50760223204/job/156637517763) |

PR #61 head `a5f75e5` (same SQL as `ed87efe`) passed every step: [`docs/qa/W5-drift-guard.md`](W5-drift-guard.md).

The `5016110` log also shows `verify_migration_sync.sh` PASS. #62 changed no SQL, so this is still the pre-W6 database baseline.

## W6 runs on `main` (fill in after each W6 merge from any lane)

| Date | `main` commit | Merged PR | RLS run 1 | RLS run 2 | `w5_hitl_summary_test` ×2 | CI link / local output |
|---|---|---|---|---|---|---|
| | | | | | | |

## RLS-touching W6 migrations: required `rls_test.sql` deltas

| Lane A deliverable (freeze) | Migration | `rls_test.sql` delta | Status |
|---|---|---|---|
| Tombstones / write-merge (§2.4) | | | not started |
| Admin audit views (§2.5) | | | not started |
