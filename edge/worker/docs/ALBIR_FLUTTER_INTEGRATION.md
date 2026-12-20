# LegalLink AI Gateway — Flutter Integration Guide

**Target:** Albir Ahmed (Flutter frontend integration)
**Worker:** `https://legallink-llm-gateway-prod.atauz-shafat.workers.dev`
**Supabase Project:** `pxfbrapkosgwvplztfxk` (`https://pxfbrapkosgwvplztfxk.supabase.co`)

---

## 1. Endpoints

| Endpoint | Method | Auth | Purpose |
|----------|--------|------|---------|
| `GET /v1/ai/health` | GET | None | Health check |
| `POST /v1/ai/triage` | POST | Supabase JWT (Bearer) | AI legal triage |

**Note:** The root `/` returns 404. Use the specific paths above.

---

## 2. Authentication Flow

1. User signs up/signs in via Supabase Auth (email + password).
2. Capture the `access_token` (JWT) from the auth response.
3. Send it in the `Authorization: Bearer <token>` header to `/v1/ai/triage`.

### Flutter Example

```dart
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';

class TriageService {
  static const String workerUrl =
      'https://legallink-llm-gateway-prod.atauz-shafat.workers.dev';

  Future<Map<String, dynamic>> triage({
    required String caseType,
    required Map<String, dynamic> answers,
  }) async {
    final supabase = Supabase.instance.client;
    final session = supabase.auth.currentSession;

    if (session == null) {
      throw Exception('User not authenticated');
    }

    final response = await http.post(
      Uri.parse('$workerUrl/v1/ai/triage'),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer ${session.accessToken}',
      },
      body: jsonEncode({
        'case_type': caseType,
        'answers': answers,
      }),
    );

    if (response.statusCode == 401) {
      throw Exception('Authentication required');
    }
    if (response.statusCode != 200) {
      throw Exception('Triage failed: ${response.statusCode}');
    }

    return jsonDecode(response.body) as Map<String, dynamic>;
  }
}
```

### Usage

```dart
final result = await TriageService().triage(
  caseType: 'bail',
  answers: {
    'story': 'আমার বাড়িওয়ালা কোনো নোটিশ ছাড়াই আমাকে বাসা থেকে বের করে দিতে চাচ্ছে',
  },
);

print(result['overview_bn']);     // AI-generated Bangla advice
print(result['actions_bn']);      // List of recommended actions
print(result['checklist']);       // Checklist items
print(result['fallback_used']);   // true if template fallback was used
print(result['model']);           // 'gemini-3.5-flash-lite' or 'template'
```

---

## 3. Response Schema

All successful responses (`200 OK`) match this structure:

| Field | Type | Description |
|-------|------|-------------|
| `case_type` | string | One of: bail, criminal, family, property, labor, women_child |
| `urgency` | string | `high` \| `medium` \| `low` |
| `overview_bn` | string | AI-generated Bangla overview |
| `actions_bn` | string[] | Max 5 items |
| `checklist` | object[] | Max 15 items (template-filtered) |
| `questions_to_ask_lawyer_bn` | string[] | Questions for the lawyer |
| `disclaimer_bn` | string | Legal disclaimer in Bangla |
| `model` | string | `gemini-3.5-flash-lite` or `template` |
| `prompt_version` | string | `triage_v1` |
| `cached` | boolean | Always `false` in current version |
| `fallback_used` | boolean | `true` if AI failed and template answered |
| `fallback_reason` | string | Optional: reason for fallback |
| `flagged` | boolean | Only present when banned phrase forced fallback |

### Checklist Item

| Field | Type | Description |
|-------|------|-------------|
| `template_id` | string \| null | UUID or null |
| `item_name_bn` | string | Bangla document name |
| `importance` | string | `high` \| `medium` \| `low` |
| `reason_bn` | string | Reason in Bangla |
| `ai_extra` | boolean \| null | Optional extra item flag |

---

## 4. Error Responses

| Status | Code | Meaning |
|--------|------|---------|
| `401` | `unauthenticated` | Missing or invalid JWT |
| `400` | `invalid_request` | Malformed body |
| `429` | `rate_limited` | Rate limit exceeded |
| `500` | `internal_error` | Unexpected error |

Error envelope:
```json
{
  "error": {
    "code": "...",
    "message": "...",
    "message_bn": "...",
    "retryable": true/false,
    "request_id": "..."
  }
}
```

---

## 5. Rate Limits

- **Triage:** 10 requests per 24 hours per user
- **Rate limit headers:** Check `error.reset_at` for retry timing
- Rate limit fails open when KV is unavailable

---

## 6. Testing Checklist

Before marking Flutter integration complete:

- [ ] `GET /v1/ai/health` returns HTTP 200 with `hasApiKey: true`
- [ ] `POST /v1/ai/triage` without JWT returns HTTP 401
- [ ] `POST /v1/ai/triage` with valid JWT returns HTTP 200
- [ ] Response has `fallback_used: false` (live AI) or `true` (template)
- [ ] Bangla text renders correctly in Flutter UI
- [ ] Checklist items match approved templates
- [ ] Rate limiting works (429 after 10 requests)
- [ ] PII (phones, NIDs) never sent to AI provider (handled by Worker)

---

## 7. Environment Variables (Flutter)

```dart
// .env or build config
const String supabaseUrl = 'https://pxfbrapkosgwvplztfxk.supabase.co';
const String supabaseAnonKey = 'sb_publishable_5lxPh8zNP_2GoqdzddaeIg_1ecpXW_p';
const String workerUrl = 'https://legallink-llm-gateway-prod.atauz-shafat.workers.dev';
```

---

## 8. Flutter Run Command

```powershell
cd "D:\LegalLink\apps\legal_link"
flutter run --dart-define=USE_SUPABASE_AUTH=true \
  --dart-define=SUPABASE_URL=https://pxfbrapkosgwvplztfxk.supabase.co \
  --dart-define=SUPABASE_ANON_KEY=sb_publishable_5lxPh8zNP_2GoqdzddaeIg_1ecpXW_p \
  --dart-define=WORKER_BASE_URL=https://legallink-llm-gateway-prod.atauz-shafat.workers.dev
```

---

## 9. Notes

- Phone OTP via SMS is **not available** on Supabase free tier (Twilio required). Use email + password auth for now.
- The Worker handles PII redaction automatically — phones/NIDs in `answers` are redacted before reaching the AI model.
- Banned phrases (জামিন পাবেন, হেরে যাবেন, আপনার করা উচিত) trigger automatic regeneration once, then template fallback.
- Rate limit: 10 triage requests per 24 hours per user.

---

## 10. Contact

- **Worker owner:** Shafat (Lane C — AI/infra)
- **PR:** https://github.com/Shafatcode007/LegalLink/pull/46
- **Worker repo:** `edge/worker/` in `D:\LegalLink`
