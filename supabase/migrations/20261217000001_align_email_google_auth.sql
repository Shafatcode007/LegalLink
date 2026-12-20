-- supabase/migrations/20261217000001_align_email_google_auth.sql
-- W5: align auth to Email/Password + Google OAuth (phone OTP removed).
--
-- Additive change only -- no prior migration is edited or dropped:
--   1) profiles.phone becomes nullable (was text not null) so email/Google
--      sign-ups without a phone can complete signup.
--
-- complete_signup phone-optionality is owned by the sibling migration
-- 20261220000002_complete_signup_phone_optional.sql (applied after this one).
-- phone_verifications table + profiles.phone_verified are left in place
-- (unused by the W5 flow) so nothing referencing them breaks and the RLS
-- drift guard stays green.

-- Make profiles.phone nullable (default null).
alter table profiles
  alter column phone drop not null;
