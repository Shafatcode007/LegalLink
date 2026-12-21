# W6 Release Gate: S6 Exit, G-4.2 Verdict, Demo-Day Freeze, R-1…R-4 (S6-6)

**Source:** [`docs/updates/W6-contract-freeze.md`](../updates/W6-contract-freeze.md) §4.3, §5, §6, and `docs/team/MEHADI_tasks.md` (Release Gate).
**Owner:** Mehadi (Lane D).
**Status:** open. Freeze §7 is not yet signed. Nothing below is ticked.

## 1. Lane D S6 boxes

| # | Task | Evidence doc | State |
|---|---|---|---|
| S6-1 | RLS suite green on `main` (Pass 1 and 2) | [`W6-drift-guard.md`](W6-drift-guard.md) | [ ] baseline green, but no W6 run on `main` yet |
| S6-2 | G-4.1 20-step pilot plus two signatures | [`W6-G41-pilot-script.md`](W6-G41-pilot-script.md), `docs/evidence/G-4.1/` | [ ] not run |
| S6-3 | G-4.3 live denial proof | [`W6-G43-rls-denial-proof.md`](W6-G43-rls-denial-proof.md), `docs/evidence/G-4.3/` | [ ] automated backing green; live not run |
| S6-4 | Rehearsal Thu 24 Dec, 6 PM +06, Web and Android | [`W6-demo-rehearsal.md`](W6-demo-rehearsal.md) | [ ] not run |
| S6-5 | Final pilot seed, including invoices and payments (closes R12) | `db/seed.sql`, `db/tests/w5_demo_seed_check.sql` | [ ] W5 billing fixtures are on `main`; the final W6 seed waits on triage (T-2) and sign-off |
| S6-6 | This release gate signed | this file | [ ] |
| S6-7 | Pilot step 1 with email and with Google; OTP not used | G-4.1 S6-7 table | [ ] blocked by hosted `phone: true` (T-6) |

## 2. G-4.2: Gemini vs template evidence (Lane C records; Lane D verifies)

Shafat records the S6-2 video. Lane D checks it against every row below. The legacy local/huggingface switch no longer applies (R6).

| Evidence item | Required value | Seen in the video | Verdict |
|---|---|---|---|
| Live Gemini triage | `model: "gemini-3.5-flash-lite"`, `fallback_used: false`, schema-valid, `disclaimer_bn` = `এটি সাধারণ তথ্য, আইনি পরামর্শ নয়।` | | [ ] |
| Live Gemini summary | `model: "gemini-3.5-flash-lite"`, `fallback_used: false`, `cached` boolean present, `disclaimer_bn` = `এটি আপনার আইনজীবীর অনুমোদন সাপেক্ষ।`, Bangla word count ≤ 120 | | [ ] |
| Template fallback (kill switch) | `model: "template"`, `fallback_used: true`, identical schema, checklist = template members, no corrupted strings (T-4) | | [ ] |
| Health probe | `GET /v1/ai/health` → `{ provider: "gemini", reachable: true, latency_ms < 2000 }` | | [ ] |
| Side-by-side artifact | committed at `docs/evidence/W6-G-4.2-gemini-vs-template.md` with a video link | | [ ] |
| Golden set green on `main` | `node ai/eval/validate_golden_v2.mjs` rerun on the committed golden results | | [ ] |

Notes, as of `main` @ `5016110`:
- `ai/eval/validate_golden_v2.mjs` **does not exist**. #62 added `ai/golden/verify_freeze_manifest.mjs` (golden v1 and v2 SHA-256 manifest) and `ai/golden/audit_guardrails.mjs`. Triage T-10 decides which counts as "golden set green on main". Lane D then reruns it and pastes the output here.
- The kill-switch row has supporting evidence in `docs/evidence/W6-S6-3-kill-switch-drill.md` (Lane C, local `wrangler dev` with blank keys, all assertions passed). The video still has to show it.
- `docs/evidence/W6-G-4.2-gemini-vs-template.md` is cited by #62 but **is not on `main`** yet.

## 3. Cut line (freeze §5)

Cut only in this order: (1) conflict sheet → inline conflict banner; (2) k6 load sanity → skipped. Never cut: the outbox queue, the G-4.3 denial proofs, the Web and Android builds, or the AI kill-switch fallback.

| Date | Item cut | Decided by | Freeze §8 row |
|---|---|---|---|
| | none yet | | |

## 4. Demo-day freeze and rollback (freeze §6)

- [ ] First release tag `v*.*.*` on `main` (no tags exist yet); previous APK still downloadable.
- [ ] RLS suite rerun the morning of the demo (drift guard ×2), output pasted into `W6-drift-guard.md`.
- [ ] Pre-recorded fallback video of G-4.2 and G-4.3 ready.
- [ ] Demo path is Gemini plus template fallback, with no local model. Pre-warm `hf_server.py` only if the team kept it.
- [ ] Demo data is `db/seed.sql` plus at most one fresh registration.
- [ ] Web build runs live auth (T-5). Otherwise Pages runs demo mode.
- [ ] Rollback rehearsed on paper: Pages → previous deployment; Worker → `wrangler rollback`; Android → previous APK; DB → additive migrations only, no schema rollback; data → daily backup plus `pg_dump`.
- [ ] Escalation duty understood: P0 (data leak, RLS bypass, corruption) → all 4 devs immediately plus an incident note in `audit_logs`; P1 (AI or push down) → next business day; P2 → backlog.

## 5. Release gate R-1…R-4

| # | Item | Done rule | Known state (2026-12-21) | Status |
|---|---|---|---|---|
| R-1 | All sprint smoke-test files complete | `SHAFAT`, `RIFAT`, `ALBIR` and `MEHADI` files fully checked, each box linked to evidence | No box is ticked in any of the four files. Freeze §0.3: `SHAFAT_tasks.md` was never ticked; chase it. | [ ] |
| R-2 | CI green on `main` | `ci.yml` plus Flutter checks (analyze, test, RLS, build) pass | `aedc9d9`: analyze, test, build (web), build (android) and RLS all green. Freeze §0.1's 3 failing auth-UI tests were on `chore/w5-closeout`; `main` `test` is green since #59/#60. Lane B to confirm (T-9). | [ ] |
| R-3 | PR merged to `main` | W6 branch merged; no open blocking PRs | Open: #56 (Rifat, `codex/w5-google-login`). Lane A to say whether it blocks. | [ ] |
| R-4 | Friday demo presented | Web and Android demo to faculty; feedback collected | Not yet | [ ] |

## Sign-off

| Role | Name | Date | Signature |
|---|---|---|---|
| Lane D (QA/Ops) | Mehadi Hasan | | |
| Product owner | Shafat | | |
