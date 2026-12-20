# PR #55 — Conflict-Resolution Briefing for Albir (Lane B / Frontend)

**PR:** #55 — `chore(ai): W5 align auth to Email + Google OAuth, Gemini summarize Worker, RLS drift guard`
**Branch:** `clean-feat/week4-worker-recovery` ← `origin/main` · **Status:** `MERGEABLE`, awaiting squash-merge
**Prepared for:** Call with Albir (Frontend/UI Lead) · **Date:** 2026-12-20
**Refs:** `docs/updates/W5-contract-freeze.md` (§3 Lane B) · `docs/team/ALBIR_tasks.md` (S5-8)

---

## 1. What happened

PR #55 merged `origin/main` (PR #52) into the W5 branch. **15 files conflicted.** All were
resolved in favor of the **W5 contract freeze**: Email/Password + Google OAuth only,
`complete_signup` with **nullable** `profiles.phone`, phone OTP / TextBee fully removed,
Worker Gemini-only.

The merge is committed and pushed. CI gates now green: **Drift Guard (RLS ×2)**, **analyze**,
**Worker typecheck + tests (68/68)**, layer rules, builds.

**Two things need Albir:**

1. **Confirm** the Lane B conflict-resolution decisions (§2).
2. **Fix the 3 failing auth-UI widget tests** that keep the `test` CI check red (§3).

> **Why these 3 tests surface now:** pre-merge, the branch had **compile errors** in the two
> test files (`String? phone` used with `phone.isNotEmpty`; `phone: phone` assigned to the
> non-nullable `AppUser.phone`). The tests could not run at all. The merge resolution plus
> null-safety fixes made them compile — exposing latent test bugs. The same bugs exist on
> `origin/main` (verified), so they were **not introduced by the merge**.

---

## 2. Decisions to confirm (Lane B conflict resolutions)

Every frontend file was resolved as **ours (W5)**; `main`'s versions still carried the removed
phone-OTP flows. Confirm or flag each:

| # | File | Decision | W5 basis |
|---|------|----------|----------|
| D1 | `lib/features/auth/domain/repositories/auth_repository.dart` | `completeSignup(...)` takes **nullable** `String? phone` | Freeze §2: `complete_signup` + nullable `profiles.phone`; main had `required String phone` |
| D2 | `lib/features/auth/data/supabase_auth_repository.dart` | Dropped `sendOtp`/`verifyOtp`/`toE164`; removed dead `_transport`/`_functionsBaseUrl` + `functionsBaseUrl` ctor param | Freeze: phone OTP / TextBee removed; Edge Functions gone |
| D3 | `lib/features/auth/presentation/providers/auth_controller.dart` | No `sendOtp`/`verifyOtp` controller methods; nullable phone threaded through `completeProfile` | Same |
| D4 | `lib/features/auth/data/mock_auth_repository.dart` | No `_pendingPhone`/OTP mocks; `phone ?? ''` when building `AppUser` | Same |
| D5 | `test/integration/local_supabase_test.dart` | `login()` signs in via email/password instead of `sendOtp`/`verifyOtp`; dropped `functionsBaseUrl` arg | Same |
| D6 | `supabase/config.toml` | `[auth.sms]` disabled; `[auth.external.google]` enabled via `env()`; no `[functions.*]` OTP entries | Freeze §2 |

Also removed: the 6 orphaned `supabase/functions/{send-otp,send-sms,verify-otp}` files the merge
re-added from `main` (nothing references them) — **backend lane to confirm** (not Albir).

---

## 3. Albir's task — the 3 failing tests (block the `test` CI check)

Current `flutter test` on the merged branch: **199 pass / 2 skip / 3 fail**. All three are
auth-UI widget tests. Symptom → root cause → decision needed → recommendation.

### T1 — `test/auth_flow_widget_test.dart:133` · "client completes full auth onboarding and logout flow"

- **Symptom:** `HomeScreen` never appears after tapping *Save* on `MinimalProfileScreen`.
- **Root cause:** The screen renders **email + password fields with validators**
  (`lib/features/onboarding/presentation/screens/minimal_profile_screen.dart:82-84`, validators
  at `:171` / `:195`), but `_emailController`/`_passwordController` are **empty and never
  prefilled** (`:20-21`). The test enters only the name → `_formKey.validate()` fails at `:34`
  → `completeProfile` is never called.
- **Decision needed:**
  - **(a) test-side:** the test enters email + password before saving; **or**
  - **(b) screen-side:** prefill email from `AuthState` and relax the password requirement for
    an already-authenticated session.
- **Product question (b) raises:** a **Google** sign-in user has no password — today they cannot
  complete the profile on this screen. Which behavior is intended?
- **Recommendation:** **(b)** — prefill email from auth state; make password optional when the
  session already exists (OAuth path). Matches the W5 Google-OAuth flow.

### T2 — `test/auth_flow_widget_test.dart:216` · "client signs in via Continue with Google into onboarding"

- **Symptom:** `find.text('Continue with Google · গুগল দিয়ে প্রবেশ')` → "No element".
- **Root cause:** The button label is built from l10n:
  `'${l10n.signInWithGoogle} · ${l10n.signInWithGoogleBn}'`
  (`lib/features/auth/presentation/screens/email_sign_in_screen.dart:151`). `AinSohayApp` sets
  `locale: Locale(auth.language)` (`lib/app/app.dart:32`) and `AuthState.language` defaults to
  **`'bn'`** (`auth_controller.dart:12`) → the button renders *Bangla · Bangla*, while the test
  hardcodes the **English** prefix.
- **Decision needed:** make the assertion locale-independent:
  - **(a)** assert the Bangla label; **(b)** switch to `en` first (`setLanguage('en')` / pump an
    English locale); **(c)** build the expected string from `AppLocalizations` in the test.
- **Recommendation:** **(c)** or **(b)** — (a) breaks again whenever l10n changes.

### T3 — `test/features/triage/ai_gateway_integration_test.dart:423` · "EmailSignInScreen invokes Continue with Google"

- **Symptom:** same "No element" on the Google button — **plus a second latent bug:**
  `expect(repo.user?.role, UserRole.advocate)` at `:445`, but `_FakeEmailAuthRepo.signInWithGoogle`
  sets `role: UserRole.client`.
- **Note:** this exact mismatch **also exists on `origin/main`** (pre-existing, not merge-caused).
- **Decision needed:** which is correct — fake sets `advocate`, or expectation becomes `client`?
  (The test name only asserts Google sign-in is *invoked*; the role value looks like a
  copy-paste artifact.)
- **Recommendation:** expect `UserRole.client` to match the fake (or drop the role assertion),
  plus the T2 locale fix.

---

## 4. Acceptance criteria for this task

- [ ] D1–D6 confirmed on the call (or changed with rationale noted here).
- [ ] T1–T3 fixed: `flutter test` → **202 pass / 0 fail / 2 skip**
      (2 skips = live integration tests, need `RUN_LOCAL_INTEGRATION`).
- [ ] No regressions: `flutter analyze` clean · `dart format --set-exit-if-changed lib test` clean ·
      `dart run tool/check_role_b_rules.dart` clean.
- [ ] Commit convention per `docs/team/ALBIR_tasks.md`: `fix(ui): <description>`.
- [ ] Pushed to `clean-feat/week4-worker-recovery` → PR #55 `test` check green → squash-merge.

## 5. Not Albir's lane (for awareness)

- **`JWT carries app_metadata.role`** CI check — `scripts/verify_jwt_role_claim.sh` still signs up
  via phone **test OTP**, which W5 removed → check fails with HTTP 400. A W5-aligned
  email/password patch was prepared but **reverted as out-of-scope** (unverifiable locally);
  saved at `C:\Users\atauz\AppData\Local\Temp\opencode\jwt-w5-email-signup.patch` →
  **backend lane (Shafat/Rifat) to apply or reject.**
- **Orphaned OTP Edge Functions removal** (§2 note) — backend lane to confirm.
- Drift Guard / analyze / worker gates — already green on the branch.