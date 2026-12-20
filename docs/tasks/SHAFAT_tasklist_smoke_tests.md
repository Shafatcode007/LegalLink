# LegalLink — Shafat (AI/ML Lead) Smoke Test List
**Sprints:** W4 + W5 + W6  
**Owner:** Shafat — AI/ML Lead (all AI features, model integration, golden sets, Worker AI routes)  
**Status:** Draft — mark each checkbox when the smoke test passes on `main`.  
**AI Provider:** Google AI Studio (Gemini) — replaces Hugging Face fine-tune / QLoRA.

---

## Sprint 4 — W4: Real AI + Timeline + Offline Read Spike

**Carried over from W4 plan changes:** Gemini replaces Hugging Face; phone OTP replaced by email/password + Google sign-in. Login feature not yet implemented — blocked until W5.

| # | Task | Smoke Test / Done Rule | Status |
|---|------|------------------------|--------|
| S4-1 | `/v1/ai/triage` via **Google AI Studio (Gemini)**: JWT → rate limit → PII redact → Gemini → schema validate → fallback | `POST /v1/ai/triage` returns 200 with valid JSON shape on `gemini` provider; PII (NID/phone) redacted before LLM; fallback returns template when provider is down | [ ] |
| S4-2 | `AI_PROVIDER` switch (`gemini` \| `template`) | `AI_PROVIDER=gemini` returns model `gemini-...`; `AI_PROVIDER=template` returns model `template`; switching env var requires no Flutter code change | [ ] |
| S4-3 | PII redaction pipeline (NID, phone, names before LLM) | Input containing `+8801XXXXXXXXX` or 10–17 digit NID is replaced with `[PHONE]` / `[NID]` before reaching Gemini; placeholders re-hydrated in response | [ ] |
| S4-4 | KV cache lookup (`sha256` input hash, 24h TTL) | Identical input returns `cached: true` on second call; different input returns `cached: false`; cache expires after TTL | [ ] |
| S4-5 | JSON schema validation of model output | Every response validates against `TriageResponseSchema`; invalid schema triggers fallback, not raw model output | [ ] |
| S4-6 | Template fallback (rule-based when Gemini times out/fails) | Killing the provider process returns rule-based template checklist with `fallback_used: true`; core flow never blocked | [ ] |
| S4-7 | Golden set v1 — 30 inputs on Gemini | `ai/eval/golden_run.py` reports 30/30 schema-valid on `gemini`; 0 banned phrases across all 30 responses | [ ] |
| S4-8 | `/v1/ai/summarize` scaffold via Gemini | `POST /v1/ai/summarize` returns valid JSON shape `{draft_bn, model, prompt_version, tokens, fallback_used}` | [ ] |
| S4-9 | Golden-set evaluation script (`ai/eval/`) | Script runs without API keys (mock provider) and produces pass/fail report; committed to `main` | [ ] |
| S4-10 | AI guardrails: banned phrases, disclaimer injection, max 15 items / 5 actions | Responses containing `জামিন পাবেন`, `হেরে যাবেন`, `আপনার করা উচিত` regenerated once then fallback; `disclaimer_bn` always non-empty; checklist ≤ 15 items, actions ≤ 5 | [ ] |
| S4-11 | `/v1/ai/health` endpoint | `GET /v1/ai/health` returns `{ provider: "gemini", reachable: true, latency_ms }` within 2s | [ ] |

**Sprint 4 Done Gate:** All S4 checkboxes checked; G-1.2 golden set green (30/30 on Gemini, 0 banned phrases).

---

## Sprint 5 — W5: HITL Publish + Billing (HTML) + Offline Write Spike

| # | Task | Smoke Test / Done Rule | Status |
|---|------|------------------------|--------|
| S5-1 | `/v1/ai/summarize` via **Google AI Studio**: JSON mode, temp ≤ 0.2, ≤120 words, PII redaction, KV cache | `POST /v1/ai/summarize` returns `{draft_bn, model, prompt_version, tokens, fallback_used}`; `tokens_used ≤ 120`; PII redacted before provider call | [ ] |
| S5-2 | PIN-gated publish flow integration with AI summary (Gemini draft) | Draft created by AI; advocate enters correct 4-digit PIN → status changes to `published`; client can read it | [ ] |
| S5-3 | Golden set v2 (summary focus) on Gemini | 30 summary inputs validated on Gemini; schema-valid output on each; `disclaimer_bn` present on all | [ ] |
| S5-4 | AI-down fallback for summarize | Provider unreachable → template summary returned; `fallback_used: true`; client flow continues | [ ] |
| S5-5 | PII redaction for summary input | Raw hearing notes with NID/phone are redacted before LLM; only redacted text stored in `input_redacted` | [ ] |
| S5-6 | KV cache for summarize responses | Same input returns cached summary; different input generates fresh response | [ ] |
| S5-7 | Drop Hugging Face / QLoRA references from worker + docs | No `huggingface`/`local` provider or `hf_server.py` fine-tune tasks remain in code or docs | [ ] |

**Sprint 5 Done Gate:** All S5 checkboxes checked; hybrid switch identical schema on Gemini; draft-invisibility + PIN-lockout tests green.

---

## Sprint 6 — W6: Offline Product-Wide + Release + All Gates

| # | Task | Smoke Test / Done Rule | Status |
|---|------|------------------------|--------|
| S6-1 | Golden sets v1 + v2 frozen | `docs/golden_set/W4-results.md` and `W5-results.md` committed; no further edits after sign-off | [ ] |
| S6-2 | `G-4.2` hybrid-AI evidence video (**Gemini vs template**) | Recorded video shows `gemini` and `template` providers producing valid triage + summary outputs side-by-side | [ ] |
| S6-3 | AI provider kill-switch testing (Gemini down fallback drill on all AI screens) | Stopping provider → template fallback appears; app does not crash or block | [ ] |
| S6-4 | AI cost/quota monitoring (KV caching, alerts at 80%) | KV hit-rate logged; alert triggers at 80% quota; no unhandled 429 crashes | [ ] |
| S6-5 | Final AI guardrails review (banned phrases, PII leakage audit on Gemini) | Audit of golden-set inputs confirms no PII in model logs; 0 banned phrases | [ ] |

**Sprint 6 Done Gate:** All S6 checkboxes checked; `G-4.2` evidence captured; RLS + golden set green on `main`.

---

**Overall Done:** All 4 sprint sections complete and signed off by Member 4 (QA/Ops Lead).
