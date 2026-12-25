# W3 contract: `POST /v1/ai/triage` (frozen at the Sprint 3 Monday freeze)

**Owner:** Lane C (Mehedi). **Consumers:** Lane B (`triageResultFromJson`, `apps/legal_link/lib/features/triage/data/triage_result_mapper.dart`), Lane A (W4 `submit_triage` wiring).
**Baseline:** TRD §6.4, §6.7, §6.8, §7.2 and `docs/api_contracts.md` §4.1–4.3. Fields beyond those are marked **additive**.
**Provider in W3:** `AI_PROVIDER=mock`, a deterministic stand-in for the model. W4 swaps in Hugging Face with the same schema. The examples below are checked against the code by `edge/worker/test/triage_contract.test.ts` and `apps/legal_link/test/triage_test.dart`, so this file cannot drift from what the Worker returns.

## Pipeline (TRD §6.4)

`requireAuth` (Supabase JWT via JWKS) → rate limit `triage` (10 per 24 h per user, fails open when KV is unavailable) → Zod body validation → PII redaction of every string in `answers` plus `names` → provider (30 s timeout) → output guards → response.

The rate limit runs **before** body validation, as frozen. A malformed request therefore still uses up one of the 10 daily calls (open question 2).

## Request

| Field | Type | Required | vs TRD §6.4 |
|---|---|---|---|
| `case_type` | `bail \| criminal \| family \| property \| labor \| women_child` | required | as TRD |
| `answers` | JSON object (any nesting) | optional, default `{}` | as TRD |
| `names` | `string[]`, max 20 entries, each 1–100 chars | optional | **additive**: names redacted before the model call; never forwarded |

```json
{
  "case_type": "bail",
  "answers": { "arrested": true, "story": "ভাই রহিম গ্রেপ্তার, ফোন 01712345678" },
  "names": ["রহিম"]
}
```

Only redacted text reaches a provider. Phones become `[PHONE]`, NIDs become `[NID]`, and each name becomes `[NAME_n]`. Placeholders in the output text fields (`overview_bn`, `actions_bn`, `reason_bn`, `questions_to_ask_lawyer_bn`) are restored before the response is sent.

## Response (200)

| Field | Type | Required | vs TRD §6.4 |
|---|---|---|---|
| `case_type` | as request | required | as TRD |
| `urgency` | `high \| medium \| low` | required | as TRD |
| `overview_bn` | non-empty string | required | as TRD |
| `actions_bn` | string[], max 5 | required | as TRD |
| `checklist` | item[], max 15 (see below) | required | as TRD |
| `questions_to_ask_lawyer_bn` | string[] | required | **additive** to §6.4 (present in the §7.2 schema) |
| `disclaimer_bn` | non-empty string (injected if the model omits it) | required | as TRD |
| `model` | `"mock"` (mock provider), `"template"` (fallback), the HF/local model id from W4 | required | as TRD |
| `prompt_version` | `"triage_v1"` | required | as TRD |
| `cached` | boolean, always `false` in W3 (KV cache is W4) | required | as TRD |
| `fallback_used` | boolean, `true` whenever the template answered | required | **additive** |
| `flagged` | `true`, only present when a banned phrase forced the fallback | optional | **additive** |

Checklist item: `{ template_id: uuid | null, item_name_bn: string, importance: "high"|"medium"|"low", reason_bn: string, ai_extra?: boolean }`.

**Guards (TRD §7.2, §7.5)**

- Items failing the item schema are dropped, including items with an invalid importance.
- Items not in the template set for the request's `case_type` are dropped unless marked `ai_extra: true`.
- A banned phrase (`জামিন পাবেন`, `হেরে যাবেন`, `আপনার করা উচিত`) is regenerated once. A second hit returns the template with `fallback_used: true, flagged: true`.
- Any provider error, timeout, non-JSON output or schema failure returns the template with `fallback_used: true`. The route never returns 5xx because of the AI.

### Example: mock provider (`model: "mock"`)

<!-- fixture: triage_mock_bail.json -->
```json
{
  "case_type": "bail",
  "urgency": "high",
  "overview_bn": "আপনার পরিস্থিতির জন্য প্রয়োজনীয় কাগজপত্রের প্রস্তাবিত তালিকা নিচে দেওয়া হলো।",
  "actions_bn": [
    "তালিকার কাগজপত্র সংগ্রহ করুন।",
    "একজন যাচাইকৃত আইনজীবীর সাথে যোগাযোগ করুন।"
  ],
  "checklist": [
    {
      "template_id": null,
      "item_name_bn": "এফআইআর কপি",
      "importance": "high",
      "reason_bn": "মামলার মূল দলিল"
    },
    {
      "template_id": null,
      "item_name_bn": "গ্রেপ্তার মেমো",
      "importance": "high",
      "reason_bn": "গ্রেপ্তারের আইনি প্রমাণ"
    },
    {
      "template_id": null,
      "item_name_bn": "গ্রেপ্তার ব্যক্তির এনআইডি",
      "importance": "medium",
      "reason_bn": "পরিচয় যাচাই"
    }
  ],
  "questions_to_ask_lawyer_bn": [
    "পরবর্তী শুনানির তারিখ কবে?"
  ],
  "disclaimer_bn": "এটি সাধারণ তথ্য, আইনি পরামর্শ নয়।",
  "model": "mock",
  "prompt_version": "triage_v1",
  "cached": false,
  "fallback_used": false,
  "citations": []
}
```

### Example: template fallback (`model: "template"`)

<!-- fixture: triage_fallback_bail.json -->
```json
{
  "case_type": "bail",
  "urgency": "high",
  "overview_bn": "আপনার মামলার জন্য প্রাথমিক তথ্য ও প্রয়োজনীয় কাগজপত্রের তালিকা নিচে দেওয়া হলো।",
  "actions_bn": [
    "সংশ্লিষ্ট কাগজপত্র সংগ্রহ করুন।",
    "স্থানীয় আইনজীবীর সাথে যোগাযোগ করুন।"
  ],
  "checklist": [
    {
      "template_id": null,
      "item_name_bn": "এফআইআর কপি",
      "importance": "high",
      "reason_bn": "মামলার মূল দলিল"
    },
    {
      "template_id": null,
      "item_name_bn": "গ্রেপ্তার মেমো",
      "importance": "high",
      "reason_bn": "গ্রেপ্তারের আইনি প্রমাণ"
    },
    {
      "template_id": null,
      "item_name_bn": "গ্রেপ্তার ব্যক্তির এনআইডি",
      "importance": "medium",
      "reason_bn": "পরিচয় যাচাই"
    }
  ],
  "questions_to_ask_lawyer_bn": [
    "পরবর্তী শুনানির তারিখ কী?"
  ],
  "disclaimer_bn": "এটি সাধারণ তথ্য, আইনি পরামর্শ নয়।",
  "model": "template",
  "prompt_version": "triage_v1",
  "cached": false,
  "fallback_used": true,
  "citations": []
}
```

## Errors (TRD §6.7 envelope)

```json
{ "error": { "code": "rate_limited", "message": "Too many requests", "message_bn": "অনেক বেশি অনুরোধ। কিছুক্ষণ পরে আবার চেষ্টা করুন।", "retryable": true, "request_id": "8f2c…", "reset_at": "2026-12-07T09:15:00.000Z" } }
```

| HTTP | `code` | `retryable` | When |
|---|---|---|---|
| 400 | `invalid_request` | false | Malformed JSON, unknown `case_type`, non-object `answers`, invalid `names`. `message_bn`: `অনুরোধটি সঠিক নয়।` |
| 401 | `unauthenticated` | false | Missing, expired or invalid Supabase JWT |
| 429 | `rate_limited` | true | 11th triage call in a sliding 24 h window. **`error.reset_at`** (ISO-8601 UTC) is additive and sits inside `error` |
| 503 | `auth_unavailable` | true | Supabase key set unreachable or not configured |

## Template set per case type (mirrors `checklist_templates` in `db/seed.sql`)

| case_type | item_name_bn (importance, reason_bn) |
|---|---|
| bail | এফআইআর কপি (high, মামলার মূল দলিল) · গ্রেপ্তার মেমো (high, গ্রেপ্তারের আইনি প্রমাণ) · গ্রেপ্তার ব্যক্তির এনআইডি (medium, পরিচয় যাচাই) |
| criminal | এফআইআর কপি (high, অভিযোগের ভিত্তি) · সাক্ষীর তালিকা (medium, সাক্ষ্য প্রস্তুতি) |
| family | বিবাহের কাবিননামা (high, মামলার ভিত্তি দলিল) · ভরণপোষণের হিসাব (medium, দাবির পরিমাণ নির্ধারণ) |
| property | দলিল/খতিয়ান (high, মালিকানার প্রমাণ) · মৌজা ম্যাপ (medium, সীমানা নির্ধারণ) |
| women_child | মেডিকেল রিপোর্ট (high, প্রমাণ সংরক্ষণ) · নিরাপত্তা আবেদন খসড়া (high, জরুরি সুরক্ষা) |
| labor | *(no seeded rows; checklist is empty; open question 1)* |

`edge/worker/test/triage.test.ts` parses `db/seed.sql` and fails if the Worker templates differ from it.

## Realtime (unchanged)

C1 did not change any Realtime contract. The topic is still `sos:{district}`, with INSERT + UPDATE on `public.sos_requests` filtered by `district=eq.{district}` (TRD §6.5, push&commit_rules §1.3).

## Open questions for the contract freeze

1. **`labor` templates.** `labor` is a valid `case_type` but has no `checklist_templates` rows in `db/seed.sql`, so its checklist is always empty. Should Lane A/D seed `labor` rows (for example an employment contract, pay slips, a termination letter), or should `labor` be removed from `CASE_TYPES`?
2. **Rate limit before validation.** A malformed body consumes one of the 10 daily triage calls. Keep this order, or validate first?
3. **`error.reset_at` placement.** It is inside the `error` object. Lane B: confirm the client reads `error.reset_at`.
4. **The `names` field.** It is additive and optional. Lane B: should the triage form send the arrested person's name here?
5. **Banned phrase twice** returns the template with both `fallback_used: true` and `flagged: true`. Confirm both flags are wanted.
