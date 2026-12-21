# W5 Email/Password + Google Sign-in Checks (S5-8)

**Done rule (`docs/team/MEHADI_tasks.md`):** both sign-in paths create a profile and a role claim; OTP is removed; verified on Web and Android.
**Contract:** freeze §2 "email provider + Google OAuth enabled; phone OTP removed; role via `complete_signup`".

## Automated (database)

| Check | Where | What it proves | Status |
|---|---|---|---|
| D-27 | `db/tests/rls_test.sql` | An email user and a Google user (with an `auth.identities` Google row) each call `complete_signup`. Both get a profile with the requested role, no invented phone, and `auth.users.raw_app_meta_data.role` set with the provider (`email` / `google`) intact. `admin` is refused with `forbidden_role_assignment`. | Written; first run in CI on the PR |
| D-28 | `db/tests/rls_test.sql` | Email and Google clients each read only their own case and its published summary. Neither reads the other's case, `has_case_access` is false across them, and the `ai_summaries` base table returns 0 rows | Written; first run in CI on the PR |
| JWT claim | `scripts/verify_jwt_role_claim.sh` via `.github/workflows/auth-jwt-claim.yml` | Real GoTrue email sign-up → `complete_signup` → refresh → the JWT carries `app_metadata.role` | Lane C job; runs on PRs touching `supabase/**` (this branch changes `supabase/seed.sql`) |

## Manual (people; Web and Android)

Use a fresh local stack seeded with `db/seed.sql`. Do not create test accounts on the hosted project without agreeing it with the team first.

| # | Step | Expected result | Web | Android |
|---|---|---|---|---|
| 1 | Sign up with a new email and password, choose client | Profile completion, then Home as client | [ ] | [ ] |
| 2 | Sign out, sign in with the same email and password | Lands on Home without repeating onboarding | [ ] | [ ] |
| 3 | Sign in as `advocate.w5@legallink.test` / `LegalLink-W5-demo` | Home as advocate; the PIN pad is available on a draft | [ ] | [ ] |
| 4 | "Continue with Google" with a Google test account | Google consent, then profile completion, then Home with the chosen role | [ ] | [ ] |
| 5 | Look for any phone number / OTP entry on the sign-in and sign-up screens | None. Email/password and Google only | [ ] | [ ] |
| 6 | After steps 1 and 4, run `bash scripts/verify_jwt_role_claim.sh` against the local stack | Prints `JWT role claim OK: role=authenticated, app_metadata.role=advocate` | [ ] | — |

## Known gaps

- **C-10:** the hosted project still has phone sign-in enabled (Twilio), so step 5 can pass in the app while OTP still works against prod. Lane A to switch it off.
- Google OAuth on a local stack needs `SUPABASE_AUTH_EXTERNAL_GOOGLE_CLIENT_ID`/`_SECRET` (`supabase/config.toml` `[auth.external.google]`). Without them step 4 can only run against a stack where Google is configured.
- PR #56 (open) changes `complete_signup` to 3 arguments. D-27 calls the 3-argument form, so it holds before and after that merge.
