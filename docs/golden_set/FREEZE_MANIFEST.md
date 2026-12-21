# LegalLink — Golden Set Freeze Manifest (S6-1)

**Date:** 2026-12-21 · **Owner:** Lane C — AI/Infra (Shafat)
**Scope:** Golden Set v1 (W4, HF-era) + Golden Set v2 (W5, Gemini) evidence frozen for Sprint 6 sign-off.

**Freeze rule:** no edits to any file below after Monday sign-off without a Monday-triage Change Log entry in `docs/updates/W6-contract-freeze.md` §8. Integrity is machine-checked:

```sh
node ai/golden/verify_freeze_manifest.mjs   # exit 0 = every file exists and matches byte-for-byte
```

## Frozen Files (SHA-256 · bytes)

| File | SHA-256 | Bytes | Role |
|---|---|---|---|
| `docs/golden_set/W4-results.md` | `ff6e8856d4ab64c6bd0f79e7d8a5b1c47e660bea9c52f6630cb5483c3b6b856b` | 5189 | W4 v1 compiled report (HF-era baseline, superseded) |
| `docs/golden_set/W5-results.md` | `e0bff17df536fffb5f93df5cd0563e628f2936c135a178b8e5be5c29d399a5af` | 3576 | W5 v2 live Gemini 30/30 report (frozen since PR #57) |
| `ai/golden/golden_set_v2.json` | `8983bc9b0803a4ac8e3055f0cc635e3dd1607e44e58663bbafc505824237930b` | 72308 | v2 inputs (30 Bangla summarize entries) |
| `ai/golden/results/w5_gemini.json` | `f1a2b9423946bc33a9fe139e782ca52bcae14857051579feed426519477f53c7` | 10742 | v2 live Gemini results (frozen since PR #57) |
| `ai/eval/results/local.json` | `03ca351e021f179bea374cd1ca71ee4bc49674b617148e28f01be3ea70018ed2` | 47021 | v1 raw results — local (Qwen 2.5-3B) |
| `ai/eval/results/huggingface.json` | `6076943e00a7030040301fd726655271ff6c0eaaf3108edf20a758810613d64d` | 62601 | v1 raw results — HF Serverless |
| `ai/eval/results/mock.json` | `03dfd3f624a2602a2a317150515eaff64f62e02ab24c3d1da10a62f7bc96ea98` | 38340 | v1 raw results — mock template |

Hashes computed 2026-12-21 via Node `crypto.createHash('sha256')` from the working tree at branch `feat/w6-shafat-ai-release` (base `origin/main` @ `aedc9d9`). The W5 files were **not modified** when compiling W4-results.md — pre/post checksums are identical (verified by the manifest check above).

## Verification

`ai/golden/verify_freeze_manifest.mjs` embeds this exact table, recomputes each SHA-256 and byte size, and exits `0` only when every file exists and matches. Any mismatch (drift, edit, corruption) exits `1` with the offending file named.