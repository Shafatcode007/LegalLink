# W6 Tuesday Update — Draft

> **Draft for Tue Dec 22 faculty sync — pending faculty Q&A. No feedback recorded yet.**
> Format per `docs/sprint.md` §6 (5-min presentation + 10-min Q&A). Lane status below is verified from the repo as of 2026-12-21 (`origin/main` @ `5016110`). Freeze status: `docs/updates/W6-contract-freeze.md` §7 is **not yet signed** by any lane, and its §8 rows are all Proposed, pending Monday triage.

## 1. Shipped (since last Friday)

- **Lane B:** PR #59 (email prefill + Google sign-in widget-test fixes) and PR #60 (product-wide offline conflict sheet, bundled Bangla fonts, a11y polish, 109 offline nudge) merged to `main` — the 3 previously failing auth-UI tests are fixed on `main`.
- **Lane C (W6 AI release lane, merged as PR #62 `5016110`):** golden sets v1+v2 frozen with a machine-verified SHA-256 manifest (`verify_freeze_manifest.mjs` 7/7); live kill-switch drill (Gemini down → template on every route, zero unhandled 429); KV cache hit-rate logging + deduplicated 80% quota alerts (`summarize_cache` metric line: zero PII/uid); final guardrails audit (0 banned phrases, 0 PII leaks, log hygiene clean); Worker prod alignment verified (health live at 98 ms); triage parse-failure hardening (one stricter-prompt retry, TRD §7.5). Worker suite: **109/109 tests green** (as reported in PR #62).
- **Lane D:** PR #61 (`ed87efe`) merged: RLS assertions D-25…D-28 (draft invisibility on the base table and view, PIN lockout 5 → 30 min → unlock, email/Google `complete_signup`, email/Google isolation); W5 seed fixtures (email + Google demo users, draft/published summaries, **3 HTML invoices, 4 items, 3 payments**); `db/tests/w5_demo_seed_check.sql` ×2 added to CI; W5 QA reports and `W5-tue.md`. CI drift guard green on the PR head (RLS ×2, denial matrix ×2, seed check ×2, SOS lifecycle, accept race).
- **Lane A:** no W6 merge yet. PR #56 (`codex/w5-google-login`) is still open.

## 2. In Progress (Tue–Thu) — three parallel lanes

- **Lane A (backend):** `sqlfluff` CI job decision (freeze R15), admin audit views, `record_payment` RPC-or-amend decision (R9).
- **Lane B (frontend):** remaining W6 polish per freeze §3.3 (50-row warn banner R11 if still open), signed-APK path (no `release-android.yml` — R16), demo rehearsal build.
- **Lane C (AI/infra):** merge W6 PR → CI deploys Worker → post-merge `G-4.2` Gemini-vs-template re-verification on prod; first release tag `v*.*.*` decision.

- **Lane D (QA/Ops):** W6 freeze committed for sign-off, with Lane D's proposed §8 corrections. Triage agenda T-1…T-10 in `docs/qa/W6-triage-agenda.md`. G-4.1 live-run sheet, G-4.3 denial-proof sheet, W6 drift guard, demo rehearsal and release-gate checklists prepared (branch `role-d/w6-qa-ops`). No W6 Lane D code until §7 is signed.

## 3. Blocked

- **Staging Worker:** not provisioned (no `[env.staging]`; provisioning steps documented in `docs/evidence/W6-S6-6-worker-env.md`). Prod unaffected.
- **`G-4.2` video:** evidence pack (MD/HTML/PNG) captured; screen recording needs a human recorder (1-command ffmpeg instructions in the evidence doc).
- **`SUPABASE_URL` GitHub Actions secret:** still unset → `deploy-web.yml` PostgREST smoke skipped.
- **Freeze sign-off:** §7 is unchecked for all 4 lanes. #59, #60 and #62 merged before sign-off.
- **Hosted phone auth still on:** `/auth/v1/settings` reports `phone: true` (Twilio). S6-7 "OTP not used" cannot be ticked until it is turned off (triage T-6).
- **Pages build in demo mode:** `deploy-web.yml` passes no `--dart-define`, so the deployed web app does not talk to hosted Supabase (T-5).
- **Template fallback text:** 3 corrupted Bangla strings in `templateFallback.ts:13,25,72` appear during the Gemini-down drill (T-4).
- **G-4.2 artifact:** `docs/evidence/W6-G-4.2-gemini-vs-template.md` is cited by #62 but is not on `main` (T-10).
- **Manual gates:** G-4.1 (20 steps, two signers), the G-4.3 live proof, and the Thursday 24 Dec rehearsal have not been run.

## 4. Friday Demo Preview

Full PRD §16 sequence on Web (Pages) + Android: SOS → accept → case → AI checklist → hearing → AI summary → PIN publish → client sees it → invoice (HTML) → airplane-mode edit → reconnect → conflict sheet → RLS denial proof → rate-limit + PIN-lockout proof → Gemini-vs-template fallback switch.

## 5. Feedback Integration

_Pending — to be filled after the Tue faculty Q&A (no feedback fabricated)._