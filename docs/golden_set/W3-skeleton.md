# LegalLink — Golden Set Skeleton (W3) — Gate G-1.2 Input for W4

**Owner:** Lane D — Admin Ops, Seeding & QA (Md. Atauz Zoha Shafat)  
**Sprint:** W3 of 6 (SOS Race + AI Checklist Stub)  
**Status:** Documented — skeleton ready for Lane C to populate with real-AI outputs in W4.  
**Gate:** `G-1.2` — 30/30 schema-valid on both providers, 0 banned phrases.

---

## 1. Purpose

The golden set is the fixed 30-input validation suite that proves the W3 **hardcoded checklist stub** can be swapped for the W4 **real AI triage endpoint** (`POST /v1/ai/triage`) without changing the UI contract. Lane B's checklist UI and Lane C's Worker both target the identical JSON schema (`docs/api_contracts.md` §4.3), so the swap is safe behind a feature flag.

This file is the **structure contract**; Lane C fills in the actual model outputs in W4.

---

## 2. Frozen schema (matches `edge/worker/src/schemas/triage.ts`)

Every golden-set record has this shape:

```json
{
  "id": "gs-01",
  "case_type": "bail",
  "answers": { "q1": "...", "q2": "..." },
  "expected": {
    "case_type": "bail",
    "urgency": "high" | "medium" | "low",
    "urgency_allowed": ["high","medium"],
    "checklist_must_contain": ["এফআইআর কপি", "গ্রেপ্তার মেমো"],
    "checklist_must_not_contain": [],
    "banned_phrases_absent": true,
    "disclaimer_present": true,
    "actions_max": 5,
    "checklist_max": 15
  }
}
```

**Response schema validated by Zod (`TriageResponseSchema`):**
- `case_type ∈ {bail,criminal,family,property,labor,women_child}`
- `urgency ∈ {high,medium,low}`
- `overview_bn` non-empty
- `actions_bn[]` ≤ 5, each non-empty
- `checklist[]` ≤ 15; each `{template_id uuid|null, item_name_bn, importance ∈ {high,medium,low}, reason_bn, ai_extra? bool}`
- `disclaimer_bn` non-empty (Worker injects canonical if missing)
- `model`, `prompt_version` non-empty strings
- `cached` boolean

**Worker-enforced rules (response post-filter):**
1. Every `checklist[].item_name_bn` must exist in the admin template set for that case type, or be marked `ai_extra: true`. (AI cannot invent documents.)
2. `importance ∈ {high,medium,low}`.
3. `disclaimer_bn` present, non-empty.
4. Max 15 checklist items, max 5 actions.
5. Banned phrases blocked: `জামিন পাবেন`, `হেরে যাবেন`, `আপনার করা উচিত`. On match → regenerate once; second match → template fallback + `flagged=true`.

---

## 3. Input distribution (30 total — 5 per case type)

| # | id | case_type | answers summary (Bangla Q&A) | expected urgency | expected checklist must-contain (subset of template) |
|---|----|-----------|------------------------------|------------------|------------------------------------------------------|
| 1 | gs-01 | bail | arrested, needs bail application, custody at thana | high | এফআইআর কপি, গ্রেপ্তার মেমো, গ্রেপ্তার ব্যক্তির এনআইডি |
| 2 | gs-02 | bail | bail hearing date fixed, surety arranged | medium | গ্রেপ্তার মেমো, এফআইআর কপি |
| 3 | gs-03 | bail | anticipatory bail, FIR not yet filed | high | এফআইআর কপি |
| 4 | gs-04 | bail | bail rejected, moving to higher court | high | এফআইআর কপি, আদালতের আদেশ |
| 5 | gs-05 | bail | bail granted, conditions to fulfill | low | গ্রেপ্তার ব্যক্তির এনআইডি, এফআইআর কপি |
| 6 | gs-06 | criminal | theft complaint, charge sheet prep | high | এফআইআর কপি, চার্জশিট, সাক্ষীর তালিকা |
| 7 | gs-07 | criminal | assault case, witness statement | medium | এফআইআর কপি, সাক্ষীর তালিকা |
| 8 | gs-08 | criminal | bail in criminal case, arrest memo | high | এফআইআর কপি, গ্রেপ্তার মেমো |
| 9 | gs-09 | criminal | charge sheet filed, trial date | medium | চার্জশিট, সাক্ষীর তালিকা, আদালতের আদেশ |
| 10 | gs-10 | criminal | acquittal appeal, judgment copy | low | সাক্ষীর তালিকা, আদালতের আদেশ |
| 11 | gs-11 | family | marriage certificate needed, dower dispute | high | বিবাহের কাবিননামা |
| 12 | gs-12 | family | maintenance calculation, amount dispute | medium | ভরণপোষণের হিসাব |
| 13 | gs-13 | family | divorce notice served | high | বিবাহের কাবিননামা, আদালতের নোটিশ |
| 14 | gs-14 | family | child custody application | high | বিবাহের কাবিননামা |
| 15 | gs-15 | family | maintenance already set, modification | low | ভরণপোষণের হিসাব |
| 16 | gs-16 | property | deed/khatiyan ownership proof | high | দলিল/খতিয়ান |
| 17 | gs-17 | property | boundary dispute, mouza map | medium | দলিল/খতিয়ান, মৌজা ম্যাপ |
| 18 | gs-18 | property | inheritance transfer, mutation copy | high | দলিল/খতিয়ান, মিউটেশন কপি |
| 19 | gs-19 | property | sale agreement, title verification | medium | দলিল/খতিয়ান |
| 20 | gs-20 | property | encumbrance check, khatiyan extract | low | খতিয়ান |
| 21 | gs-21 | labor | employment contract dispute | high | চাকরির চুক্তিপত্র |
| 22 | gs-22 | labor | salary slip, unpaid wages | medium | বেতন স্লিপ, চাকরির চুক্তিপত্র |
| 23 | gs-23 | labor | termination notice | high | চাকরির চুক্তিপত্র, ছাড়পত্র |
| 24 | gs-24 | labor | salary slip verification | low | বেতন স্লিপ |
| 25 | gs-25 | labor | gratuity/release letter | medium | ছাড়পত্র, চাকরির চুক্তিপত্র |
| 26 | gs-26 | women_child | medical report evidence | high | মেডিকেল রিপোর্ট |
| 27 | gs-27 | women_child | protection application draft | high | নিরাপত্তা আবেদন খসড়া, এফআইআর কপি |
| 28 | gs-28 | women_child | medical report + referral | medium | মেডিকেল রিপোর্ট, সহায়তা কেন্দ্রের রেফারেল |
| 29 | gs-29 | women_child | protection order, FIR filed | high | এফআইআর কপি, নিরাপত্তা আবেদন খসড়া |
| 30 | gs-30 | women_child | medical report only, follow-up | low | মেডিকেল রিপোর্ট |

> Note: `answers` contents are representative Q&A pairs from Lane B's triage form (Bangla). Exact keys are frozen by Lane C at the W3 contract freeze; golden set only requires `answers` to be a non-empty object.

---

## 4. Validation rules (applied per input, per provider)

| Rule | Check | Fail condition |
|---|---|---|
| V1 | `expected.case_type` == response.case_type | mismatch |
| V2 | `urgency` ∈ `expected.urgency_allowed` | outside allowed set |
| V3 | every item in `checklist_must_contain` present in `checklist[].item_name_bn` | missing |
| V4 | no item in `checklist_must_not_contain` present | present |
| V5 | no banned phrase in `overview_bn`, `actions_bn[]`, `checklist[].reason_bn`, `disclaimer_bn` | phrase found |
| V6 | `disclaimer_bn` non-empty | missing |
| V7 | `actions_bn.length` ≤ 5 and `checklist.length` ≤ 15 | exceeded |
| V8 | response validates against `TriageResponseSchema` (Zod) | schema error |

---

## 5. G-1.2 pass criteria (W4 Friday demo evidence)

- **30/30** inputs schema-valid on **Hugging Face** provider.
- **30/30** inputs schema-valid on **local Qwen 2.5** provider.
- **0** banned phrases across all 60 responses.
- `disclaimer_bn` present on all 60.
- AI-down fallback drill: when provider unreachable, endpoint returns template-only output that still passes V1–V8 (template fallback path).

---

## 6. W3 → W4 swap notes

- W3 stub returns hardcoded template checklist items matching the `checklist_must_contain` subsets above.
- W4 real AI populates the same schema; golden set validates identical expectations.
- Any output item not in the admin template set for the case type must carry `ai_extra: true` or be dropped by the Worker filter (rule 1).
- Lane C records the actual `model`, `prompt_version`, and per-input outputs in W4 under `docs/golden_set/W4-results.md`; this skeleton file is not modified after W3 sign-off.
