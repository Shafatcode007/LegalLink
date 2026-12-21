# W6 Final AI Guardrails Audit (S6-5)

**Date:** 2026-12-21T08:12:18.094Z · **Owner:** Lane C — AI/Infra (Shafat) · **Gate:** T5
**Reproduce:** `node ai/golden/audit_guardrails.mjs` (exit 0 = all strict audits pass)
**Method:** banned phrases and PII patterns are parsed at runtime from their single sources of truth (`edge/worker/src/schemas/triage.ts`, `edge/worker/src/middleware/pii_redactor.ts`) — zero drift by construction.

## Audit 1 — Banned-phrase scan (11 phrases from source)

Strict targets (must be 0 hits):

| File | Banned-phrase hits |
|---|---|
| `ai/golden/results/w5_gemini.json` | **0** |
| `docs/golden_set/W5-results.md` | **0** |
| `docs/golden_set/W4-results.md` | **0** |

Informational (frozen W4 v1 historical files — reported, never modified):

| File | Banned-phrase hits |
|---|---|
| `ai/eval/results/local.json` | 0 |
| `ai/eval/results/huggingface.json` | 0 |
| `ai/eval/results/mock.json` | 0 |

## Audit 2 — PII leak scan (phone + NID patterns from source)

Strict targets (must be 0 raw leaks; documented exclusions listed):

| File | Raw leaks | Excluded (documented non-PII contexts) |
|---|---|---|
| `ai/golden/results/w5_gemini.json` | **0** | 0 |
| `docs/golden_set/W5-results.md` | **0** | 0 |
| `docs/golden_set/W4-results.md` | **0** | 0 |

Exclusion rule (explicit, documented): only numeric tokens that are structurally impossible as BD phone/NID — pure-hex KV ids / commit shas and ISO-8601 datetimes inside code spans. Actual NID/phone digits inside text fields (`draft_bn`, `overview_bn`, `actions_bn`, `reason_bn`, `input_redacted`, markdown prose) are **never** excluded.

Informational (frozen W4 v1 files):

| File | Phone-pattern hits | NID-pattern hits |
|---|---|---|
| `ai/eval/results/local.json` | 0 | 0 |
| `ai/eval/results/huggingface.json` | 0 | 0 |
| `ai/eval/results/mock.json` | 0 | 0 |

## Audit 3 — Redactor order + fail-closed (static)

| Check | Result |
|---|---|
| phone redaction runs first | PASS |
| NID redaction runs before name redaction | PASS |
| summarize fail-closed: redaction wrapped in try/catch that throws | PASS |
| summarize aborts before provider call (redactPii precedes new AiService) | PASS |
| triage redacts answers before provider.complete | PASS |

## Audit 4 — Worker log hygiene (static)

Scanned **6** `console.log/info/warn/error` call(s) across `edge/worker/src/**`. Forbidden interpolations: `raw_notes`, `answers`, `apiKey`, `Authorization`, `GOOGLE_API_KEY`, `GEMINI_API_KEY`, `SUPABASE_SERVICE_ROLE_KEY`, `uid` (in `summarize_cache` metric lines).

**Violations: 0**

The `summarize_cache` metric line emits exactly the six frozen keys (`event`, `hit`, `latency_ms`, `model`, `prompt_version`, `case_type`) — zero PII, zero uid (S6-4 / W6-contract-freeze.md §1.2, enforced by `test/s6_metrics_quota.test.ts`).

## Verdict

**PASS** — 0 banned phrases, 0 raw PII leaks in frozen W5/W6 evidence, redactor order + fail-closed verified, 0 unsafe console interpolations.
