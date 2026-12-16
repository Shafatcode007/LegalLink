# W4 Demo-Path Sweep (S4-6)

**Date:** 2026-12-16 · **Base:** `main` @ `27ba453`

```bash
grep -rnE "TODO|FIXME|HACK" apps/legal_link/lib edge/worker/src apps/legal_link/test edge/worker/test
```

**Result: PASS, 0 hits.** grep exited 1 (no match), and all four directories exist.

## Extra demo-path finding (not a TODO; for the owner)

A scan for non-Bangla characters inside Bangla strings found two corrupted user-facing strings in the template fallback. That fallback is what the audience sees in the "kill AI" drill.

| File:line | Text | Owner |
|---|---|---|
| `edge/worker/src/services/templateFallback.ts:13` | `ভরণপোಷণ`: a Kannada `ಷ` instead of Bangla `ষ` | C |
| `edge/worker/src/services/templateFallback.ts:72` | `'ব kündigti নোটিস কবে পেয়েছেন?'`: German fragment in the labor question | C |

Not edited by Lane D.
