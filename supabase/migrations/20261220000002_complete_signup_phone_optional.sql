-- db/migrations/20261220000002_complete_signup_phone_optional.sql
-- Make phone optional in complete_signup for email/password + Google sign-in.
-- Previously raised phone_not_found when auth account had no registered phone.
-- Now: stores empty string when no phone is available (email/Google users).

-- Drop the old 3-param overload so the 4-param version below is the only
-- complete_signup function (CI calls it with 3 args: role, full_name, language).
drop function if exists complete_signup(user_role, text, text);

create or replace function complete_signup(
    p_role user_role,
    p_full_name text,
    p_language text default 'bn',
    p_phone text default null
) returns profiles
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_profile profiles;
  v_assigned_role user_role;
  v_phone text;
begin
  if auth.uid() is null then
    raise exception 'unauthenticated';
  end if;

  -- Role gate: a client can never promote themselves to admin.
  if p_role = 'admin' then
    raise exception 'forbidden_role_assignment: admin cannot be self-assigned';
  end if;

  v_assigned_role := coalesce(p_role, 'client'::user_role);

  if p_language is null or p_language not in ('bn', 'en') then
    p_language := 'bn';
  end if;

  -- Phone: use provided phone (from verified flow), then auth.users.phone,
  -- then JWT claims. Store empty string when no phone exists (email/Google users).
  if p_phone is not null and btrim(p_phone) <> '' then
    v_phone := btrim(p_phone);
  else
    select u.phone into v_phone from auth.users u where u.id = auth.uid();
    if v_phone is null or btrim(v_phone) = '' then
      v_phone := coalesce(
        (auth.jwt() ->> 'phone'),
        (auth.jwt() -> 'user_metadata' ->> 'phone')
      );
    end if;
  end if;
  v_phone := coalesce(btrim(v_phone), '');

  insert into profiles (id, role, full_name, phone, language)
  values (
    auth.uid(),
    v_assigned_role,
    nullif(btrim(coalesce(p_full_name, '')), ''),
    v_phone,
    p_language
  )
  on conflict (id) do update
    set full_name = excluded.full_name,
        language  = excluded.language,
        phone     = excluded.phone,
        updated_at = now()
  returning * into v_profile;

  -- Sync the published role into auth.users so subsequent JWT refreshes carry
  -- the assigned claim (HITL / identity consistency).
  update auth.users
     set raw_app_meta_data = coalesce(raw_app_meta_data, '{}'::jsonb) || jsonb_build_object('role', v_assigned_role)
   where id = auth.uid();

  return v_profile;
end $$;

revoke execute on function complete_signup(user_role, text, text, text) from public;
grant execute on function complete_signup(
    user_role, text, text, text
) to authenticated;
