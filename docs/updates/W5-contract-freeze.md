# Sprint 5 (W5) — Monday Contract Freeze

**Date:** [fill in date]  
**Facilitator:** Mehadi  
**Attendees:** Shafat, Rifat, Albir, Mehadi  
**Status:** Draft — must be signed by all 4 before any W5 code is written  
**Rule:** No interface change this sprint without Monday triage (max 2 in / 1 out). No code is written before this document is signed by all 4.

---

## 1. Lane C — AI/Infra (Shafat) — Published Interface

| Item | Value |
|------|-------|
| Route | `POST /v1/ai/summarize` |
| Provider | `gemini` (Google AI Studio) — replaces `huggingface`/`local` |
| Request Body | `{ "raw_notes": "...", "case_type": "bail\|criminal\|family\|property\|labor\|women_child", "language": "bn" }` |
| Response Body | `{ draft_bn, model, prompt_version, tokens, fallback_used, disclaimer_bn }` |
| PII Redaction | NID `/\b\d{10,17}\b/` → `[NID]`; phone `/\+?8801\d{9}/` → `[PHONE]` |
| KV Cache TTL | 24 hours (keyed by `sha256(model + prompt_version + redacted input)`) |
| Fallback | Template summary with `fallback_used: true` |
| JSON mode / temp | `response_mime_type: application/json`, temperature ≤ 0.2, max ~120 words |
| Health | `GET /v1/ai/health` returns `{ provider: "gemini", reachable, latency_ms }` |

---

## 2. Lane A — Backend/DB (Rifat) — Published Interface

| Item | Value |
|------|-------|
| RPC | `publish_ai_summary(p_summary_id, p_pin, p_final_bn)` → `ai_summaries` |
| RPC | `admin_force_publish(p_summary_id, p_reason)` → `ai_summaries` |
| RPC | `next_invoice_no(p_advocate)` → `INV-{YEAR}-{SEQ}` |
| RPC | `record_payment(p_invoice_id, p_amount_bdt, p_method, p_txn_id, p_expected_version)` |
| Cron | `expire_drafts()` — drafts > 7 days → `archived` |
| PIN | 4-digit, pgcrypto `crypt()` hash; lock after 5 failures / 30 min; invalid PIN returns NULL (counter commits) |
| Auth | Supabase **email provider + Google OAuth** enabled; phone OTP removed; role via `complete_signup` |

---

## 3. Lane B — Frontend/UI (Albir) — Consumed Interface

| Item | Value |
|------|-------|
| Auth screens | Email/password sign-in + sign-up; "Continue with Google" button |
| PIN pad | 4-digit entry; lockout UI shows 30-min countdown after 5 failures |
| Client published view | Only `state='published'` summaries visible |
| Invoice | HTML list/detail + record-payment screen (no PDF) |
| Offline write | Hearing-log form → Hive outbox + `SyncBadge`; reconnect flush |
| Conflict sheet | "Keep mine" / "Use theirs" |
| GoRouter | `/triage`, `/checklist`, `/cases/:caseId/checklist`, `/invoices`, `/hearing-log` |

---

## 4. Lane D — QA/Ops (Mehadi) — Test Fixtures

| Item | Value |
|------|-------|
| RLS Assertions | Client cannot read `draft` summaries; 5 PIN failures → lock; email/Google users subject to same RLS |
| Seed Fixtures | Draft/published summaries, invoices, email + Google test users |
| Golden Set v2 | 30 summary-focused Bangla inputs on Gemini; schema-valid, `disclaimer_bn` present |
| Drift Guard | `supabase stop --no-backup && supabase start` → `db/seed.sql` → `rls_test.sql` ×2 |

---

## 5. Sign-Off

- [x] Shafat: I will build against this exact interface (Gemini summarize)  
- [x] Rifat: I will build against this exact interface (publish/payment/invoice RPCs + email+Google auth)  
- [x] Albir: I will build against this exact interface (PIN pad, HTML invoice, email+Google sign-in)  
- [x] Mehadi: I will build against this exact interface (RLS + golden-set v2 on Gemini)

---

## 6. Change Log (Mid-Week Changes Only With Monday Triage Approval)

| Date | Field Changed | Old Value | New Value | Approved By |
|------|---------------|-----------|-----------|-------------|
| 2026-12-20 | AI Provider (Lane C) | `huggingface` / `local` (HF Serverless + local Qwen 2.5) | `gemini` (Google AI Studio) only; QLoRA fine-tune scripts removed from `ai/train/` (`hf_server.py` + `ai-local-server` CI kept as legacy offline-demo tooling pending team decision) | Shafat (W5 plan change) |
| | | | | |
