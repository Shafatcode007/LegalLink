# LegalLink — Shafat (AI/ML Lead) Tasks
**Sprints:** W5 + W6  
**Role:** AI/ML Lead (all AI features, Google AI Studio integration, golden sets, Worker AI routes)  
**Status:** Draft — tick each box when the smoke test passes on `main`.  
**Plan change (W4→W5):** Google AI Studio (Gemini) replaces Hugging Face fine-tune/QLoRA. `AI_PROVIDER` → `gemini`. No phone OTP; auth is email/password + Continue with Google.

---

## Sprint 5 — W5: HITL Publish + Billing (HTML) + Offline Write Spike

| # | Task | Done Rule | Status |
|---|------|-----------|--------|
| S5-1 | `/v1/ai/summarize` via **Google AI Studio**: JSON mode, temp ≤ 0.2, ≤120 words, PII redaction, KV cache | `POST /v1/ai/summarize` returns `{ draft_bn, model, prompt_version, tokens, fallback_used, disclaimer_bn }`; `tokens_used ≤ 120`; NID/phone redacted before provider call | [ ] |
| S5-2 | PIN-gated publish flow integration with Gemini draft | Advocate creates draft via AI; enters correct 4-digit PIN → `state='published'`; client can read it (RLS-enforced) | [ ] |
| S5-3 | Golden set v2 (summary focus) on **Gemini** | 30 summary inputs validated on Gemini; schema-valid output on each; `disclaimer_bn` present on all | [ ] |
| S5-4 | AI-down fallback for summarize (Gemini) | Provider unreachable → template summary returned; `fallback_used: true`; client flow continues unblocked | [ ] |
| S5-5 | PII redaction for summary input (Gemini) | Raw hearing notes with NID/phone redacted before LLM; only redacted text stored in `input_redacted` | [ ] |
| S5-6 | KV cache for summarize responses | Same input returns `cached: true` summary; different input generates fresh response; TTL 24h | [ ] |
| S5-7 | Remove Hugging Face / QLoRA references from worker + docs | No `huggingface`/`local` provider or `hf_server.py` fine-tune tasks remain; `AI_PROVIDER=gemini` only (+ template fallback) | [ ] |
| S5-8 | `/v1/ai/health` reports Gemini | `GET /v1/ai/health` returns `{ provider: "gemini", reachable: true, latency_ms }` within 2s | [ ] |

**S5 Done Gate:** Hybrid switch identical schema on Gemini; draft-invisibility + PIN-lockout tests green; HTML invoice renders (lane B).

---

## Sprint 6 — W6: Offline Product-Wide + Release + All Gates

| # | Task | Done Rule | Status |
|---|------|-----------|--------|
| S6-1 | Golden sets v1+v2 frozen and committed | `docs/golden_set/W4-results.md` and `W5-results.md` committed; no further edits after sign-off | [x] |
| S6-2 | `G-4.2` evidence video — Gemini vs template fallback | Recorded video shows Gemini and template producing valid triage + summary side-by-side | [ ] — video pending human capture (1-command instructions in `docs/evidence/W6-G-4.2-gemini-vs-template.md`); automated pack (MD/HTML/PNG) committed |
| S6-3 | AI kill-switch drill (Gemini down) | Stopping provider mid-demo → template fallback appears; app does not crash or block | [x] |
| S6-4 | KV cache hit-rate logging + alert at 80% quota | Hit-rate logged; alert triggers at 80% quota; no unhandled 429 crashes | [x] |
| S6-5 | Final AI guardrails review (PII + banned phrases on Gemini) | Audit of golden-set inputs confirms no PII in model logs; 0 banned phrases across golden set | [x] |
| S6-6 | Worker repointed to Google AI Studio in prod/staging | `AI_PROVIDER=gemini`; `GOOGLE_API_KEY`/`GEMINI_API_KEY` in Worker env; health check green | [x] — prod verified; staging NOT provisioned (see `docs/evidence/W6-S6-6-worker-env.md` addendum for deploy-blocker remediation) |

**S6 Done Gate:** All S6 checkboxes checked; `G-4.2` evidence captured; RLS + golden set green on `main`.

---

## Commit Message Convention (Shafat)
`feat(ai): <description>` / `fix(ai): <description>` / `chore(ai): <description>`  
Example: `feat(ai): Gemini summarize route with PII redaction and KV cache`
