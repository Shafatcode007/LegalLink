# W5 Golden Set v2 — Independent Validation (S5-4)

**Date:** 2026-12-21
**Contract:** freeze §1 response `{ draft_bn, model, prompt_version, tokens, fallback_used, disclaimer_bn }`, provider `gemini`. Freeze §4: 30 summary-focused Bangla inputs, schema-valid, `disclaimer_bn` present.
**Status:** **BLOCKED.** No independent validation has run yet. Two blockers are listed below.

## What exists on `main`

| Item | State |
|---|---|
| Inputs `ai/golden/golden_set_v2.json` | 30 entries. Per case type: bail 5, criminal 5, family 5, property 5, labor 4, women_child 6 |
| Lane C runner `ai/golden/run_golden_v2.mjs` | Present (Shafat). Lane D does not modify it |
| Lane C results `ai/golden/results/w5_gemini.json` (PR #57) | Summary says 30/30 pass on `gemini-3.5-flash-lite` / `summary_v1`, 0 fallbacks |

## Why the recorded run is not independent evidence

1. **It is mostly cache.** 25 of 30 entries have `cached: true`. Only 5 responses came from a fresh Gemini call. A cached response was generated once, at some earlier point, so it says nothing about current model behaviour.
2. **It stores no response bodies.** Each entry keeps `status`, `word_count`, `tokens`, `model`, `prompt_version`, `fallback_used`, `cached` and counts, but not `draft_bn` or `disclaimer_bn`. Nobody can re-check the schema, `disclaimer_bn` or banned phrases from this file.
3. **It checks a 7-key schema.** The runner requires `cached` (`run_golden_v2.mjs:36`), but the contract has 6 keys. See C-3.
4. `tokens` is 0 on all 30 entries (C-2).

## Blockers

| # | Blocker | Needs |
|---|---|---|
| B-1 | The validator's planned path, `ai/eval/validate_golden_v2.mjs`, is in a folder this agent is not allowed to write to (`ai/eval/**` is protected as Lane C's) | Mehadi to choose: allow that path, or use a Lane D path such as `ai/qa/validate_golden_v2.mjs` |
| B-2 | A fresh live run needs prod accounts. Without `TEST_EMAIL`/`TEST_PASSWORD`, the runner signs up one new prod account per entry (30 accounts) | Agreement with Shafat on one test account, or on 30 sign-ups |

## Plan once unblocked

```bash
node ai/golden/run_golden_v2.mjs --mode=live
cp ai/golden/results/w5_gemini.json ai/golden/results/w5_gemini_lane_d.json
git checkout ai/golden/results/w5_gemini.json
node <validator path> ai/golden/results/w5_gemini_lane_d.json
```

The independent validator must check every response for:
- exactly the 6 contract keys, with `cached` reported separately as C-3
- `draft_bn` non-empty and ≤ ~120 words
- `disclaimer_bn` non-empty
- `model` a Gemini model, and `fallback_used` false
- 0 banned phrases (`জামিন পাবেন`, `হেরে যাবেন`, `আপনার করা উচিত`)
- no raw NID or phone from the input

For that, the run must save the response bodies. If the runner doesn't, the validator has to call the Worker itself. **A pass counts only with 0 cache hits.** Cache entries live 24 h, so run the validation more than 24 h after the last run, or with inputs the cache hasn't seen.

## Results

| Provider | Valid / 30 | Cache hits | `disclaimer_bn` present | Banned-phrase hits | Failures (input id) |
|---|---|---|---|---|---|
| gemini | pending | | | | |
