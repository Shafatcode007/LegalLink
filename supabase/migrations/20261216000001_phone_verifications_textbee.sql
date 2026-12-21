-- db/migrations/20261216000001_phone_verifications_textbee.sql
-- Option 3: Custom phone OTP via TextBee, bypassing Supabase SMS (free tier
-- does not support custom SMS providers).
--
-- Stores hashed OTPs per phone number with expiry and attempt tracking.
-- profiles.phone_verified is set to true once a valid OTP is verified.

begin;

-- Add phone_verified flag to profiles (default false).
alter table profiles
add column if not exists phone_verified boolean not null default false;

-- One row per phone number; otp_hash is bcrypt of the 6-digit OTP.
create table if not exists phone_verifications (
    id uuid primary key default gen_random_uuid(),
    phone text not null,
    otp_hash text not null,
    expires_at timestamptz not null,
    verified boolean not null default false,
    attempts int not null default 0,
    created_at timestamptz not null default now(),
    unique (phone)
);

-- RLS: only the phone owner (matched by auth.uid via profiles) or service
-- role can read/write verification rows.
alter table phone_verifications enable row level security;

create policy phone_verifications_select_own
on phone_verifications for select
to authenticated
using (
    phone in (
        select p.phone from profiles as p
        where p.id = auth.uid()
    )
);

create policy phone_verifications_insert_own
on phone_verifications for insert
to authenticated
with check (
    phone in (
        select p.phone from profiles as p
        where p.id = auth.uid()
    )
);

create policy phone_verifications_update_own
on phone_verifications for update
to authenticated
using (
    phone in (
        select p.phone from profiles as p
        where p.id = auth.uid()
    )
);

commit;
