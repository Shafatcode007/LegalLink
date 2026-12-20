# LegalLink — Golden Set v1 Inputs (W3 Contract)

**Owner:** Lane C — AI/Infra (Shafat)  
**Sprint:** W4 (Phase 0 preparatory deliverable)  
**Status:** Final — 30 inputs, 5 per case type across `bail`, `criminal`, `family`, `property`, `labor`, `women_child`  
**Gate:** S4-7 — `ai/eval/golden_run.py --provider mock` must report 30/30 schema-valid, 0 banned phrases

---

## Purpose

Golden set v1 is the fixed 30-input validation suite for the W4 triage endpoint (`POST /v1/ai/triage`). Each entry is a realistic Bangla legal triage situation drawn from Bangladesh legal context (Thana, FIR, NID, phone numbers, court names). At least 3 inputs contain PII edge cases (NID / phone) to verify redaction.

---

## Frozen Schema

Every golden-set record has this shape:

```json
{
  "id": 1,
  "case_type": "bail",
  "situation_bn": "নShown realistic Bangla situation text...",
  "expected_urgency": "high"
}
```

| Field | Type | Constraint |
|-------|------|------------|
| `id` | integer | 1–30, unique |
| `case_type` | enum | `bail` \| `criminal` \| `family` \| `property` \| `labor` \| `women_child` |
| `situation_bn` | string | Natural Bangla input; ≥3 entries include NID or phone for redaction testing |
| `expected_urgency` | enum | `high` \| `medium` \| `low` |

---

## Entries (1–30)

### Bail (5)

1. **id:** 1, **case_type:** bail, **expected_urgency:** high  
   **situation_bn:** "মোস্তফা কামাল গতকাল রাতে মোহাম্মপুর থানা থেকে গ্রেপ্তার হন। তার পরিবার জামিনের জন্য চেষ্টা করছে। তার এনআইডি 1975421083 এবং ফোন নম্বর +8801712345678। আইনজীবীর সাথে কথা বলার প্রয়োজন।"

2. **id:** 2, **case_type:** bail, **expected_urgency:** medium  
   **situation_bn:** "জামিন শুনানির তারিখ ঠিক আছে, জামিনদার প্রস্তুত। মামলাটি ঢাকা মেট্রোপলিটন ম্যাজিস্ট্রেট আদালতে রয়েছে। এফআইআর কপি সংগ্রহ করা বাকি।"

3. **id:** 3, **case_type:** bail, **expected_urgency:** high  
   **situation_bn:** "অগ্রিম জামিনের আবেদন করতে চাই, এফআইআর এখনও দায়ের হয়নি। গ্রেফতারির আশংকা আছে। বরিশাল জেলা।"

4. **id:** 4, **case_type:** bail, **expected_urgency:** high  
   **situation_bn:** "জামিন প্রত্যাখ্যান হয়েছে, উচ্চ আদালতে আবেদন করতে হবে। হাইকোর্টে আবেদনের জন্য কাগজপত্র প্রয়োজন। এনআইডি নম্বর 1234567890123।"

5. **id:** 5, **case_type:** bail, **expected_urgency:** low  
   **situation_bn:** "জামিন মঞ্জুর হয়েছে, শর্তপূরণ বাকি। কী কী দলিল জমা দিতে হবে জানতে চাই।"

### Criminal (5)

6. **id:** 6, **case_type:** criminal, **expected_urgency:** high  
   **situation_bn:** "চুরির অভিযোগে এফআইআর দায়ের, চার্জশিট প্রস্তুতি চলছে। সাক্ষীর তালিকা তৈরি করতে হবে। চট্টগ্রাম মেট্রোপলিটন আদালত।"

7. **id:** 7, **case_type:** criminal, **expected_urgency:** medium  
   **situation_bn:** "আক্রমণ মামলা, সাক্ষী বয়ান রেকর্ড করতে হবে। মোকাবেলার পরিবার চাঁদপুর জেলা থেকে এসেছে।"

8. **id:** 8, **case_type:** criminal, **expected_urgency:** high  
   **situation_bn:** "ক্রিমিনাল মামলার জামিন, গ্রেপ্তার মেমো লাগবে। ফোন নম্বর +8801812345678।"

9. **id:** 9, **case_type:** criminal, **expected_urgency:** medium  
   **situation_bn:** "চার্জশিট দাখিল হয়েছে, ট্রায়ালের তারিখ। সাক্ষীর তালিকা এবং আদালতের আদেশ প্রস্তুত।"

10. **id:** 10, **case_type:** criminal, **expected_urgency:** low  
    **situation_bn:** "বেকসরি কারাদণ্ডের আপিল, রায়ের কপি লাগবে। পরিবারের অবস্থান বুঝতে চাই।"

### Family (5)

11. **id:** 11, **case_type:** family, **expected_urgency:** high  
    **situation_bn:** "বিবাহ সনদ প্রয়োজন, মোহরার ঝগড়া। ফ্যামিলি কোর্ট, ঢাকা।"

12. **id:** 12, **case_type:** family, **expected_urgency:** medium  
    **situation_bn:** "ভরণপোষণ নিরূপণ, পরিমাণের বিবাদ। খুলনা জেলা।"

13. **id:** 13, **case_type:** family, **expected_urgency:** high  
    **situation_bn:** "তালাক নোটিস পেয়েছে। বিবাহনামা এবং আদালতের নোটিস উভয়ই প্রয়োজন।"

14. **id:** 14, **case_type:** family, **expected_urgency:** high  
    **situation_bn:** "সন্তানের কাস্টডি আবেদন। বিবাহনামা প্রয়োজন।"

15. **id:** 15, **case_type:** family, **expected_urgency:** low  
    **situation_bn:** "ভরণপোಷণ আগে নির্ধারিত, পরিবর্তনের আবেদন।"

### Property (5)

16. **id:** 16, **case_type:** property, **expected_urgency:** high  
    **situation_bn:** "দলিল/খতিয়ান মালিকানার প্রমাণ। জমি দখলের বিবাদ। সাতক্ষীরা জেলা।"

17. **id:** 17, **case_type:** property, **expected_urgency:** medium  
    **situation_bn:** "সীমানা বিতর্ক, মৌজা ম্যাপ। মালিকানা প্রমাণ করতে চাই।"

18. **id:** 18, **case_type:** property, **expected_urgency:** high  
   **situation_bn:** "অধিকার চুক্তি ও মিউটেশন কপি প্রয়োজন। জমির মালিকানা প্রমাণ করতে হবে।"

19. **id:** 19, **case_type:** property, **expected_urgency:** medium  
   **situation_bn:** "বিক্রয় চুক্তি ও শিরনাম যাচাই প্রয়োজন। জমির দলিল সুষ্ঠু হতে হবে।"

20. **id:** 20, **case_type:** property, **expected_urgency:** low  
   **situation_bn:** "খারিজ যাচাই ও খতียน নকল প্রয়োজন। জমির তথ্য নিশ্চিত করতে হবে।"

### Labor (5)

21. **id:** 21, **case_type:** labor, **expected_urgency:** high  
   **situation_bn:** "চাকরির চুক্তি ভঙ্গ। রাজশাহী অঞ্চলের কারখানায় চাকরি করতেন।"

22. **id:** 22, **case_type:** labor, **expected_urgency:** medium  
   **situation_bn:** "বেতন স্লিপ ও বকেয়া মজুরি আদায় করতে চাই। গার্মেন্টস কারখানায় কাজ করতেন।"

23. **id:** 23, **case_type:** labor, **expected_urgency:** high  
   **situation_bn:** "চাকরি বিলপ্তি নোটিস, ছাড়পত্র। এনআইডি 1718920347।"

24. **id:** 24, **case_type:** labor, **expected_urgency:** low  
   **situation_bn:** "বেতন স্লিপ যাচাই করতে চাই। মজুরির হিসাব প্রয়োজন।"

25. **id:** 25, **case_type:** labor, **expected_urgency:** medium  
   **situation_bn:** "বোনাস বিতার, মুনাফা ভাগ।"

### Women & Child (5)

26. **id:** 26, **case_type:** women_child, **expected_urgency:** high  
   **situation_bn:** "মেডিকেল রিপোর্ট প্রমাণ প্রয়োজন। সুরক্ষার রিপোর্ট সংগ্রহ করতে হবে।"

27. **id:** 27, **case_type:** women_child, **expected_urgency:** high  
   **situation_bn:** "সুরক্ষা আবেদন খসড়া, এফআইআর কপি। সহায়তা কেন্দ্রের রেফারেল।"

28. **id:** 28, **case_type:** women_child, **expected_urgency:** medium  
   **situation_bn:** "মেডিকেল রিপোর্ট ও রেফারেল প্রয়োজন। নিরাপত্তা কেন্দ্রে যোগাযোগ করতে হবে।"

29. **id:** 29, **case_type:** women_child, **expected_urgency:** high  
   **situation_bn:** "সুরক্ষাদেশ ও এফআইআর দায়ের প্রয়োজন। নারী ও শিশু সুরক্ষার জন্য আইনজীবীর পরামর্শ প্রয়োজন।"

30. **id:** 30, **case_type:** women_child, **expected_urgency:** low  
   **situation_bn:** "শুধু মেডিকেল রিপোর্ট প্রমাণ প্রয়োজন। ফলো-আপ করতে হবে।"

---

## Validation Rules (per input, per provider)

| Rule | Check | Fail condition |
|------|-------|----------------|
| V1 | response.case_type == input.case_type | mismatch |
| V2 | urgency ∈ {high, medium, low} | invalid value |
| V3 | No banned phrase in overview_bn, actions_bn[], checklist[].reason_bn, questions_to_ask_lawyer_bn | phrase found |
| V4 | disclaimer_bn non-empty | missing |
| V5 | actions_bn.length ≤ 5 and checklist.length ≤ 15 | exceeded |
| V6 | response validates against TriageResponseSchema (Zod) | schema error |
| V7 | PII redacted: no raw NID (10–17 digit) or BD phone (+8801\d{9}) in input_redacted for entries with PII | raw PII present |

## Pass Criteria

- **30/30** inputs schema-valid on **local** provider (mock)
- **30/30** inputs schema-valid on **huggingface** provider
- **0** banned phrases across all responses
- `disclaimer_bn` present on all responses
- AI-down fallback still passes V1–V8
