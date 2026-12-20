# LegalLink — Implementation Plan: Sprints 4–6 (W4, W5, W6)

**Goal:** Complete the remaining 3 sprints — real AI integration, HITL PIN publish, offline product-wide, and release with all gates green.

**Role Split (Final 3 Sprints):**
- **Shafat — AI/ML Lead** (all AI features, model training, golden sets, Worker AI routes)
- **Member 2 — Backend/DB Lead** (migrations, RPCs, RLS, cron, storage, audit)
- **Member 3 — Frontend/UI Lead** (Flutter Web + Android, Riverpod, GoRouter, Hive, outbox)
- **Member 4 — QA/Ops Lead** (RLS test suite, golden-set validation, seed fixtures, demo rehearsal, Tuesday updates)

**Smoke Test Files:** `docs/tasks/SHAFAT_smoke_tests.md`, `MEMBER2_smoke_tests.md`, `MEMBER3_smoke_tests.md`, `MEMBER4_smoke_tests.md`

---

## Phase 0 — Before W4 Starts (Setup)

Complete these before Sprint 4 Monday:

1. **Create folders:** `docs/tasks/`, `ai/eval/`, `docs/golden_set/`
2. **Monday contract freeze:** All 4 members sign off on RPC names, JSON schemas, and realtime event names before any code is written.
3. **Set up Kaggle:** Enable internet in Kaggle notebook settings, select `T4 x2` GPU.
4. **Prepare golden set inputs:** Write 30 Bangla legal situations (5 per case type: bail, criminal, family, property, labor, women_child) in `docs/golden_set/W3-skeleton.md`.
5. **Verify RLS suite is green** on `main` before starting W4.

---

## Sprint 4 — W4: Real AI + Timeline + Offline Read Spike

**Goal:** Swap the hardcoded checklist stub for real AI. Gate `G-1.2`: 30/30 schema-valid on both providers, 0 banned phrases.

### Shafat — AI/ML Lead
1. Create the real `/v1/ai/triage` route in the Cloudflare Worker.
2. Add `AI_PROVIDER` environment variable to switch between `huggingface` (cloud Qwen 2.5-7B) and `local` (Qwen 2.5-3B).
3. Build PII redaction: replace NID and Bangladesh phone numbers with `[NID]` / `[PHONE]` before sending to the model.
4. Add KV cache using `sha256` of the input with 24-hour TTL.
5. Add JSON schema validation so every AI response matches `TriageResponseSchema`.
6. Build template fallback: if AI is down or returns invalid JSON, return a rule-based template checklist.
7. Train Qwen 2.5-3B with QLoRA (4-bit) on Kaggle using 2× T4 GPUs. Save the adapter.
8. Write `ai/eval/golden_run.py` to test the 30 golden inputs on both providers.
9. Add banned-phrase blocker (`জামিন পাবেন`, `হেরে যাবেন`, `আপনার করা উচিত`) and disclaimer injection.
10. Add `/v1/ai/health` endpoint.
11. Run golden set: must be 30/30 valid on **both** providers.

**S4 Done:** `ai/eval/golden_run.py` reports 30/30 schema-valid on `local` AND `huggingface`; 0 banned phrases across all 60 responses; `/v1/ai/health` returns reachable within 2s.

### Member 2 — Backend/DB Lead
1. Create `ai_triage_sessions` table migration (in both `db/migrations/` and `supabase/migrations/`).
2. Create `submit_triage` RPC with 10 requests per 24-hour rate limit.
3. Create hearing and amendment RPCs; `request_update` limited to 1 per 24 hours.
4. Protect case overview with `has_case_access()` so only case parties can read.
5. Add audit rows every time triage runs.
6. Add SQL filter so AI cannot invent checklist items not in the admin template list.
7. Enable RLS on every new table immediately after creation.
8. Keep `db/` and `supabase/` migration folders identical (SHA256 parity).

**S4 Done:** New tables have RLS enabled immediately after `CREATE TABLE`; `db/tests/rls_test.sql` passes ×2 (no drift); dual-folder SHA256 parity confirmed.

### Member 3 — Frontend/UI Lead
1. Build case detail + timeline screens for mobile and web.
2. Build hearing-log form with Bangla voice-to-text dictation.
3. Build client read-only view (shows only published hearings) with empty/loading states.
4. Make all tappable buttons at least 48×48 dp and support Bangla text scaling up to 2.0×.
5. Build offline spike: case detail reads from Hive cache when airplane mode is on.
6. Replace the hardcoded triage stub with a call to the real `/v1/ai/triage` endpoint.
7. Build checklist UI states: `suggested_pending_advocate` → `approved` by lawyer.
8. Add GoRouter routes: `/triage`, `/checklist`, `/cases/:caseId/checklist`.

**S4 Done:** Case page loads on Web (`< 600px` and `>= 600px`) and Android; triage Q&A form calls real API (not hardcoded stub); checklist state changes from "Suggested" to "Approved by your lawyer"; no `TODO`/`FIXME` in demo path.

### Member 4 — QA/Ops Lead
1. Add RLS test assertions for `ai_triage_sessions` in `db/tests/rls_test.sql`.
2. Run drift guard: reset DB, load seed, run `rls_test.sql` twice; both must pass.
3. Update `db/seed.sql` with Sprint 4 fixtures (triage sessions, checklist stubs).
4. Independently validate golden set v1 using `ai/eval/golden_run.py`.
5. Rehearse the Friday demo on Web + Android by Thursday 6pm.
6. Sweep demo path for any `TODO`/`FIXME` — must be clean.
7. Publish `docs/updates/W4-tue.md` by Tuesday 6pm covering all 4 lanes.
8. Facilitate Monday contract freeze before any code is written.

**S4 Done:** All S4 checkboxes in all four smoke test files are ticked; `G-1.2` golden set green.

---

## Sprint 5 — W5: HITL Publish + Billing (HTML) + Offline Write Spike

**Goal:** AI draft → advocate PIN publish → client sees it. HTML invoice. Offline write on hearing-log screen.

### Shafat — AI/ML Lead
1. Build `/v1/ai/summarize` Worker route: JSON mode, temperature ≤ 0.2, max 120 words, PII redaction, KV cache.
2. Connect AI summary draft to PIN-gated publish flow.
3. Build golden set v2 for summary (30 summary-focused inputs).
4. Add AI-down fallback for summarize: template summary returned when provider fails.
5. Add PII redaction for summary input (redact NID/phone before LLM).
6. Add KV cache for summarize responses.
7. Run golden set v2 validation.

**S5 Done:** `POST /v1/ai/summarize` returns valid JSON shape; `tokens_used` ≤ 120; PII redacted before provider call; fallback works when provider is down.

### Member 2 — Backend/DB Lead
1. Create `expire_drafts` cron: drafts older than 7 days become `archived`.
2. Create invoice RPC wiring: `next_invoice_no` (`INV-{YEAR}-{SEQ}` per advocate) and record payment.
3. Add party-only RLS on `invoices`, `invoice_items`, `payments`.
4. Add server-side `updated_at` merge rules.
5. Add notification dedupe so the same notification is not sent twice.
6. Create `publish_ai_summary` RPC: verify 4-digit PIN with pgcrypto, lock after 5 failed attempts in 30 minutes.
7. Create `admin_force_publish` RPC: admin only, requires non-empty reason, writes audit row.

**S5 Done:** Draft older than 7 days archives after cron runs; invoice numbering unique per advocate; client cannot read another client's invoice; PIN lockout after 5 failures.

### Member 3 — Frontend/UI Lead
1. Build "Legal Notice" card + editor + PIN pad for advocates.
2. Build lockout UI: after 5 wrong PINs, show 30-minute countdown.
3. Build client published view: client can only read `published` summaries, never drafts.
4. Build invoice list/detail + record-payment screen using HTML invoice view (no PDF).
5. Build offline write: hearing-log form queues to Hive outbox + `SyncBadge`.
6. Build outbox FIFO worker (max 100 items; SOS accept is never queued).
7. Start conflict sheet UI: "Keep mine" / "Use theirs" buttons.

**S5 Done:** Advocate enters correct 4-digit PIN → summary publishes; client receives push notification; after 5 wrong PINs lockout screen shows countdown; airplane mode edit queues to outbox and syncs on reconnect.

### Member 4 — QA/Ops Lead
1. Add RLS draft-invisibility test: client must see 0 draft summaries.
2. Add RLS PIN-lockout test: lock after 5 failures.
3. Update `db/seed.sql` with Sprint 5 fixtures (draft/published summaries, invoices).
4. Independently validate golden set v2.
5. Rehearse Friday demo on Web + Android by Thursday 6pm.
6. Sweep demo path for `TODO`/`FIXME` — must be clean.
7. Publish `docs/updates/W5-tue.md` by Tuesday 6pm.

**S5 Done:** All S5 checkboxes in all four smoke test files are ticked; draft-invisibility + PIN-lockout tests green; HTML invoice renders.

---

## Sprint 6 — W6: Offline Product-Wide + Release + All Gates

**Goal:** Full offline, conflict sheet, all gates green, signed APK.

### Shafat — AI/ML Lead
1. Freeze golden sets v1 and v2; commit results to `docs/golden_set/`.
2. Record `G-4.2` evidence video: local and Hugging Face providers side-by-side.
3. Test AI kill-switch: stop provider mid-demo, confirm template fallback appears and app does not crash.
4. Set up KV cache hit-rate logging and alert at 80% quota.
5. Final audit: confirm no PII in model logs and 0 banned phrases across golden set.

**S6 Done:** `docs/golden_set/W4-results.md` and `W5-results.md` committed; `G-4.2` evidence video recorded; kill-switch drill passes.

### Member 2 — Backend/DB Lead
1. Finalize write-merge rules with `updated_at` tombstones.
2. Run `sqlfluff` on all SQL; 0 errors.
3. Build RLS denial matrix script (`G-4.3`) to automatically test all denial scenarios.
4. Finalize admin audit views.
5. Confirm migration parity between `db/` and `supabase/`.

**S6 Done:** `sqlfluff` clean; RLS denial matrix script passes; admin audit views accessible only to admin; migration folders identical.

### Member 3 — Frontend/UI Lead
1. Make all core screens work offline from Hive cache.
2. Add outbox and `SyncBadge` to every mutation screen.
3. Finalize conflict sheet (keep mine / use theirs).
4. Final responsive polish and text scaling audit up to 2.0×.
5. Build and sign the Android APK; verify it installs on a test device.

**S6 Done:** All core screens work offline; `SyncBadge` shows pending count; conflict sheet resolves all scenarios; signed APK installs on test device.

### Member 4 — QA/Ops Lead
1. Run RLS suite on `main` twice; both passes, no drift.
2. Execute the 20-step pilot script (`G-4.1`) and get two team members to sign off.
3. Capture live RLS denial proof (`G-4.3`): show client A cannot read client B's data, drafts are invisible, audit log cannot be written via API.
4. Rehearse full W6 demo on Web + Android by Thursday 6pm.
5. Prepare final seed data for the production pilot.
6. Sign off the release gate checklist.

**S6 Done:** All S6 checkboxes in all four smoke test files are ticked; `G-4.1` 20-step signed off; `G-4.3` RLS denial proof captured; RLS + golden set green on `main`.

---

## Shafat’s AI Training Track (Across W4–W6)

| Sprint | Milestone | Tool | Output |
|--------|-----------|------|--------|
| W4 | Qwen 2.5-3B QLoRA fine-tune on Kaggle (2× T4 free tier) | Kaggle + `peft` + `bitsandbytes` | `models/qwen2.5-3b-bangla-legal/` adapter |
| W4 | Golden-set v1 evaluation (base vs fine-tuned) | `ai/eval/golden_run.py` | 30/30 schema-valid, 0 banned phrases |
| W5 | Golden-set v2 (summary focus) | `ai/eval/` | Summary schema valid |
| W6 | Final golden set committed + `G-4.2` evidence video | — | Frozen for release |

---

## Dataset — What We Use and Where From

| Purpose | Dataset / Source | Format | How We Use It |
|---------|------------------|--------|---------------|
| **RAG knowledge base (P1 chatbot, optional)** | `sakhadib/Bangladesh-Legal-Acts-Dataset` on Hugging Face | Legal acts text (Bangla) | Chunk → embed with `bge-m3` → store in `pgvector` for RAG answers with source citations |
| **AI fine-tuning (Qwen 2.5-3B)** | Custom-built JSONL (created from golden set + synthetic Bangla legal Q&A) | JSONL: `{system, user, assistant}` | Train QLoRA adapter on Kaggle T4; assistant output is strict JSON: `case_type`, `urgency`, `overview_bn`, `actions_bn[]`, `checklist[]`, `disclaimer_bn` |
| **Golden set validation (G-1.2)** | 30 fixed Bangla inputs from `docs/golden_set/W3-skeleton.md` | 5 inputs per case type (bail, criminal, family, property, labor, women_child) | Run on both `local` and `huggingface` providers; assert 30/30 schema-valid, 0 banned phrases |

**Dataset creation note:** You do not download a ready-made triage dataset. You build the fine-tuning JSONL yourself using the 30 golden set inputs plus additional Bangla legal Q&A pairs you write (case situation → expected JSON checklist output). Keep it small and high quality; 30–100 examples is enough for a 3B model QLoRA on a legal niche.

---

## How to Mark Done

Every task has a checkbox in the smoke test files under `docs/tasks/`. A task is **done** only when:

1. The code is merged to `main`.
2. The smoke test condition in the table is verified true.
3. Member 4 (QA/Ops Lead) ticks the box after independent verification.

---

## Release Gate (End of W6)

| # | Item | Done Rule |
|---|------|-----------|
| R-1 | All sprint smoke test files complete | All four files (`SHAFAT`, `MEMBER2`, `MEMBER3`, `MEMBER4`) fully checked |
| R-2 | CI green on `main` | `ci.yml` passes (analyze + test + RLS + build) |
| R-3 | PR merged to `main` | All sprint branches merged; no open blocking PRs |
| R-4 | Friday demo presented | Web + Android demo delivered to faculty; feedback collected |

When R-1 through R-4 are complete, Sprints 4–6 are finished and the project is ready for the pilot.
