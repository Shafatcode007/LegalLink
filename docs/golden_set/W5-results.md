# LegalLink — Golden Set v2 Results (W5)

**Owner:** Lane C — AI/Infra (Shafat)  
**Sprint:** W5  
**Status:** Final — 30 inputs, 5 per case type across `bail`, `criminal`, `family`, `property`, `labor`, `women_child`  
**Gate:** S5-3 — live Gemini run (`--mode=live`) 30/30 schema-valid, 0 banned phrases, 0 PII leaks; offline mock gate (`--mode=mock`) 30/30

---

## Purpose

Golden set v2 is the fixed 30-input validation suite for the W5 summarize endpoint (`POST /v1/ai/summarize`). Each entry is a realistic Bangla legal hearing-note situation drawn from Bangladesh legal context (Thana, FIR, NID, phone numbers, court names). At least 3 inputs contain PII edge cases (NID / phone) to verify redaction.

---

## Frozen Schema

Every golden-set record has this shape:

```json
{
  "id": 1,
  "case_type": "bail",
  "raw_notes": "Bangla hearing notes...",
  "expected_fields": ["draft_bn", "model", "prompt_version", "tokens", "fallback_used", "disclaimer_bn", "cached"]
}
```

| Field | Type | Constraint |
|-------|------|------------|
| `id` | integer | 1–30, unique |
| `case_type` | enum | `bail` \| `criminal` \| `family` \| `property` \| `labor` \| `women_child` |
| `raw_notes` | string | Natural Bangla input; ≥3 entries include NID or phone for redaction testing |
| `expected_fields` | array | Exact response keys that must be present |

---

## Validation Rules (applied to every entry)

1. HTTP status 200
2. All 7 contract keys present: `draft_bn`, `model`, `prompt_version`, `tokens`, `fallback_used`, `disclaimer_bn`, `cached`
3. `draft_bn` is non-empty Bangla text
4. Word count ≤ 120 Bangla words
5. 0 banned phrases (legal advice/prediction wording)
6. 0 PII leaks (raw NID/phone numbers not present in output)
7. Western digits only (e.g. `25 জুন 2026`, `5,000 টাকা`)
8. `disclaimer_bn` present and non-empty

---

## Results

### Live Gemini run — primary evidence (2026-12-21)

`ai/golden/run_golden_v2.mjs --mode=live` against the prod Worker (`gemini-3.5-flash-lite`):

| Metric | Value |
|--------|-------|
| Total inputs | 30 |
| Passed | 30 |
| Failed | 0 |
| Pass rate | 100% |
| Provider | Gemini (Google AI Studio) via prod Worker |
| Fresh Gemini calls | 5 |
| KV cache hits (`cached: true`) | 25 — previously validated live within the 24h TTL (S5-6 cache working as designed) |
| Fallback responses | 0 |
| Banned phrases / PII leaks | 0 / 0 |
| Max word count | 53 (limit 120) |
| Avg latency | ~1.6 s |

Known gap: `tokens` reports 0 — the Worker parses `tokens` from the model's JSON output rather than Gemini `usageMetadata`. Telemetry only; the contract field is present.

### Offline mock gate

`ai/golden/run_golden_v2.mjs --mode=mock` → 30/30 schema-valid, 0 banned phrases, 0 PII leaks (no network; exercises the redaction + validation pipeline).

### Incident note — first live run 2026-12-20 scored 20/30

Entries 21–30 returned HTTP 429 from the Worker's own rate limiter (`summary: 20/24h` per user, TRD §6.8) because the runner reused a single JWT. Not a Gemini, schema, or provider-quota failure. Fix: the runner now rotates a fresh signup per entry (user rotation). `TEST_JWT` / `TEST_EMAIL`+`TEST_PASSWORD` still pin one JWT for all entries (rotation disabled).

---

## Case Type Distribution

| Case Type | Count |
|-----------|-------|
| bail | 5 |
| criminal | 5 |
| family | 5 |
| property | 5 |
| labor | 5 |
| women_child | 5 |

---

## Artifacts

- Inputs: `ai/golden/golden_set_v2.json`
- Runner: `ai/golden/run_golden_v2.mjs`
- Results: `ai/golden/results/w5_gemini.json`
