# W5 Demo-Path Sweep — TODO / FIXME / HACK (S5-6)

**Date:** 2026-12-21
**Commit:** `main` @ `aedc9d9` (the `role-d/w5-qa-ops` branch touches none of these folders)

```bash
grep -rnE "TODO|FIXME|HACK" apps/legal_link/lib edge/worker/src apps/legal_link/test edge/worker/test
```

**Result: 0 hits** (grep exit code 1, no matches). **PASS.**

Outside the demo path, `db/migrations/20261001000017_017_hitl_hardening.sql` still contains a `TODO` comment about the `summary.draft` rate limit. It belongs to Lane A and is not in the swept folders.
