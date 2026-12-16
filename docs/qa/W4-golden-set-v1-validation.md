# W4 Golden Set v1 — Independent Validation (S4-4)

**Date:** 2026-12-16
**Gate:** G-1.2: 30/30 schema-valid on each provider (60 responses), 0 banned phrases, `disclaimer_bn` on all
**Status:** BLOCKED (waiting on Lane C)

## Why

`ai/eval/golden_run.py` is not on `main` @ `27ba453` or on any remote branch. Checked with `git ls-tree -r origin/<branch>` across all `origin/*` refs. The only files under `ai/` are `ai/local_server/hf_server.py` and its test. Lane D must not write or modify this script.

## Results

| Provider | Schema-valid | Banned-phrase hits | Missing `disclaimer_bn` | Failures (input id) |
|---|---|---|---|---|
| `local` | — / 30 | — | — | — |
| `huggingface` | — / 30 | — | — | — |

## Independent checks to apply once the script lands

Check these on the raw responses; don't rely on the script's own summary.

1. Every response has exactly the frozen keys: `case_type, urgency, overview_bn, actions_bn, checklist, disclaimer_bn, model, prompt_version, cached`. The Worker also returns `questions_to_ask_lawyer_bn`, `fallback_used` and sometimes `flagged` (conflict C-4 in `W4-contract-conflicts.md`). Record those separately; don't count them as schema failures until triage rules on C-4.
2. No response contains `জামিন পাবেন`, `হেরে যাবেন` or `আপনার করা উচিত`, in any field.
3. `disclaimer_bn` is non-empty on all 60 responses.
4. `case_type` echoes the input. `urgency` is one of `high|medium|low`.
5. Distribution is 5 inputs × 6 case types. The 5 `labor` inputs will return an empty `checklist[]` (finding N-3).
6. Never print or commit `HF_API_KEY`, `GOOGLE_API_KEY` or `GEMINI_API_KEY`.
