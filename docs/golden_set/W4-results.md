# LegalLink — Golden Set v1 Results (W4)

**Owner:** Lane C — AI/Infra (Shafat)
**Sprint:** W4 (compiled W6 for S6-1 freeze)
**Status:** ⚠️ **HF-era historical baseline — SUPERSEDED by W5 Golden Set v2 on Gemini** (see `docs/golden_set/W5-results.md`). Frozen by S6-1; no edits after sign-off without a Monday-triage Change Log entry (`docs/golden_set/FREEZE_MANIFEST.md`).

---

## Purpose

Golden set v1 is the fixed 30-input Bangla validation suite for the W4 **triage** endpoint (`POST /v1/ai/triage`), run during the Hugging Face era across three providers: `local` (HF transformers server, Qwen 2.5-3B), `huggingface` (HF Serverless), and `mock` (deterministic template). Distribution: 5 inputs × 6 case types (`bail`, `criminal`, `family`, `property`, `labor`, `women_child`).

- Runner (historical): `ai/eval/golden_run.py`
- Raw results (frozen inputs for this report): `ai/eval/results/local.json`, `ai/eval/results/huggingface.json`, `ai/eval/results/mock.json`
- Lane D independent-validation plan: `docs/qa/W4-golden-set-v1-validation.md` (gate target G-1.2: 30/30 schema-valid per provider, 0 banned phrases, `disclaimer_bn` on all)

## Verified Results (recomputed from the raw JSON, W6)

| Metric | local | huggingface | mock |
|---|---|---|---|
| Inputs | 30 | 30 | 30 |
| Passed (runner `pass` flag) | **30** | **19** | **30** |
| Failed | 0 | 11 | 0 |
| Schema-valid frozen 9-key set | 30/30 | 19/30 | 30/30 |
| Missing frozen keys | 0 | 11 (no response object at all) | 0 |
| Banned-phrase hits (current 11-phrase list, all response text) | **0** | **0** | **0** |
| `disclaimer_bn` present & non-empty | 30/30 | 19/19 of responses returned | 30/30 |
| Raw PII (phone/NID regex) hits in responses | **0** | **0** | **0** |
| Invalid `urgency` values | 0 | 0 | 0 |
| `case_type` distribution | 5×6 types | 5×6 types | 5×6 types |

**Extra (non-frozen) keys observed** — the Worker also returns `questions_to_ask_lawyer_bn` (all providers) and `fallback_used` (mock only); this is conflict **C-4** in `docs/qa/W4-contract-conflicts.md`, recorded separately and not counted as schema failures (per the Lane D validation plan).

**Fallback counts:** the `fallback_used` field is **N/A (not recorded in v1 JSON)** for `local` and `huggingface`. For `mock`, the field is present on all 30 responses with `true` on **0** (the mock path is itself the deterministic template).

**Model / prompt-version strings recorded in the raw JSON:**

| Provider | `model` value(s) | `prompt_version` |
|---|---|---|
| local | `qwen2.5-3b` | `triage_v1` |
| huggingface | non-uniform historical labels: `legallink-bd-v1`, `gpt-4`, `gpt-4o`, `gemini-pro`, `legal-link-bd-v1` | `1.0`, `v1.0`, `1.0.0` |
| mock | `mock-template` | `triage_v1` |

The `huggingface` label spread is a historical artifact of the W4-era endpoint/runner and is **not** evidence of those models serving traffic; the run is superseded entirely by the W5 Gemini results.

## Failure Detail (huggingface, 11 entries)

All 11 failures carry `{ "pass": false, "error": "no_response" }` with **no response object** — the provider returned nothing for those entries (outage/timeout class failure, not schema drift):

- id 12 (`family`)
- ids 21–25 (`labor` — 4 of the 5 labor inputs)
- ids 26–30 (`women_child` — all 5)

The 19 passing `huggingface` entries are schema-valid with `disclaimer_bn` present; their `checklist[].template_id` values are string slugs (e.g. `nid_copy`, `vakalatnama`) and include items outside the current Worker template set — further confirmation this run predates the current template-membership filter and must not be compared against W6 contracts.

## Divergence Notes (historical, do not "fix")

1. **`labor` checklists non-empty in v1:** `local` and `mock` returned labor items (`চাকরির চুক্তিপত্র`, `বেতন স্লিপ`, `ছাড়পত্র`) for all 5 labor inputs, whereas the W4 validation doc expected empty `checklist[]` (finding N-3) and the current Worker ships `TEMPLATES.labor = []` (W6 freeze R13). Recorded as-is; the current contract governs.
2. **Gate target vs actual:** G-1.2 targeted 30/30 per provider; `huggingface` achieved 19/30 in this run. This is the documented reason the W5/W6 production path moved to Google AI Studio (Gemini) with deterministic template fallback, and why the current golden gate is the v2 summarize suite (`W5-results.md`, live Gemini 30/30).

## Supersession & Freeze

- **Superseded by:** Golden Set v2 (summarize) — live Gemini 30/30, 0 banned phrases, 0 PII leaks: `docs/golden_set/W5-results.md` + `ai/golden/results/w5_gemini.json`.
- **Freeze rule:** this file and the three `ai/eval/results/*.json` inputs are byte-frozen by `docs/golden_set/FREEZE_MANIFEST.md`; integrity is machine-checked by `node ai/golden/verify_freeze_manifest.mjs` (exit 0 = all hashes match).

## Artifacts

- Inputs: `ai/eval/results/local.json`, `ai/eval/results/huggingface.json`, `ai/eval/results/mock.json` (raw, unmodified)
- This report: `docs/golden_set/W4-results.md`
- Freeze manifest: `docs/golden_set/FREEZE_MANIFEST.md` · Verifier: `ai/golden/verify_freeze_manifest.mjs`