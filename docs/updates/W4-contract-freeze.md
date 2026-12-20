# Sprint 4 (W4) — Monday Contract Freeze

**Date:** 2026-12-20  
**Facilitator:** Mehadi  
**Attendees:** Shafat, Rifat, Albir, Mehadi  
**Status:** Signed Off  
**Rule:** No interface change this sprint without Monday triage (max 2 in / 1 out). No code is written before this document is signed by all 4.

---

## 1. Lane C — AI/Infra (Shafat) — Published Interface

| Item | Value |
|------|-------|
| Route | `POST /v1/ai/triage` |
| Request Body | `{"p_input": { "case_type": "bail\|criminal\|family\|property\|labor\|women_child", "answers": {...} }}` |
| Response Body | `{ case_type, urgency, overview_bn, actions_bn[], checklist[], disclaimer_bn, model, prompt_version, cached }` |
| `AI_PROVIDER` | `gemini` (Google AI Studio) or `template` fallback |
| PII Redaction | NID `/\b\d{10,17}\b/` → `[NID]`; phone `/\+?8801\d{9}/` → `[PHONE]` |
| KV Cache TTL | 24 hours |
| Fallback | Template checklist with `fallback_used: true` |
| Error Codes | `rate_limited` (429, with `error.reset_at`), `invalid_request` (400), `auth_unavailable` (503), `internal_error` (500). Provider/schema failures fall back to template (`fallback_used: true`) rather than surfacing as client errors. |

---

## 2. Lane A — Backend/DB (Rifat) — Published Interface

| Item | Value |
|------|-------|
| Table | `ai_triage_sessions` |
| RPC | `submit_triage(p_input jsonb) returns ai_triage_sessions` |
| Rate Limit | 10 requests / 24 hours per user |
| Dedupe RPC | `request_update(p_case_id uuid)` — 1 per 24h |
| Case Access Guard | `has_case_access(p_case_id uuid)` |

---

## 3. Lane B — Frontend/UI (Albir) — Consumed Interface

| Item | Value |
|------|-------|
| GoRouter Paths | `/triage`, `/checklist`, `/cases/:caseId/checklist` |
| Request Sent | `{"p_input": { "case_type": "...", "answers": {...} }}` to `/rest/v1/rpc/submit_triage` (PostgREST RPC wrapper) |
| Error Mapping | `not_verified_advocate` → "Account not verified"; `rate_limited` → show `reset_at` from `error.reset_at`; `NULL` result → "Already taken" |

---

## 4. Lane D — QA/Ops (Mehadi) — Test Fixtures

| Item | Value |
|------|-------|
| RLS Assertions | Client A cannot read Client B's `ai_triage_sessions`; non-party cannot read another case's AI data |
| Seed Fixtures | Triage session rows + checklist stub instances for W4 demo |
| Golden Set v1 | 30 inputs (5 per case type: bail, criminal, family, property, labor, women_child) |
| Drift Guard | `supabase stop --no-backup && supabase start` → `psql -f db/seed.sql` → `psql -f db/tests/rls_test.sql` ×2 |

---

## 5. Sign-Off

- [x] Shafat: I will build against this exact interface  
- [x] Rifat: I will build against this exact interface  
- [x] Albir: I will build against this exact interface  
- [x] Mehadi: I will build against this exact interface  

---

## 6. Change Log (Mid-Week Changes Only With Monday Triage Approval)

| Date | Field Changed | Old Value | New Value | Approved By |
|------|---------------|-----------|-----------|-------------|
| | | | | |
| | | | | |
