-- TextBee deployments have a second, defaulted signature. Retire it so
-- PostgREST resolves signup uniquely and only auth.users supplies a phone.
drop function if exists public.complete_signup(user_role, text, text, text);

alter table profiles alter column phone drop not null;

create or replace function complete_signup(
    p_role user_role,
    p_full_name text,
    p_language text default 'bn'
)
returns profiles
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

  select nullif(btrim(phone),'') into v_phone from auth.users
    where id = auth.uid() for update;
  if not found then raise exception 'unauthenticated'; end if;

  insert into profiles (id, role, full_name, phone, language)
  values (
    auth.uid(),
    v_assigned_role,
    nullif(btrim(coalesce(p_full_name, '')), ''),
    btrim(v_phone),
    p_language
  )
  on conflict (id) do update
    set full_name = excluded.full_name,
        language  = excluded.language,
        updated_at = now()
  returning * into v_profile;

  -- Sync the published role into auth.users so subsequent JWT refreshes carry
  -- the assigned claim (HITL / identity consistency).
  update auth.users
     set raw_app_meta_data = coalesce(raw_app_meta_data, '{}'::jsonb) || jsonb_build_object('role', v_profile.role)
   where id = auth.uid();

  return v_profile;
end $$;

revoke execute on function complete_signup(user_role, text, text) from public,
anon;
grant execute on function complete_signup(
    user_role, text, text
) to authenticated;

-- AFTER INSERT allows reapplications to retain their original PIN.
revoke insert on advocates from public, anon, authenticated;
create function require_onboarding_pin() returns trigger
language plpgsql set search_path = public as $$
begin
  if auth.uid() = new.profile_id and new.pin_hash is null then
    raise exception 'pin_must_be_4_digits';
  end if;
  return new;
end $$;
create trigger require_onboarding_pin after insert on advocates
for each row execute function require_onboarding_pin();

-- Both callers hold the advocate lock. Returning false lets failures commit.
create function verify_advocate_pin(a advocates, supplied text)
returns boolean language plpgsql set search_path = public, extensions as $$
declare
  failures integer;
begin
  if a.pin_locked_until > now() then raise exception 'pin_locked'; end if;
  if supplied ~ '^[0-9]{4}$' and crypt(supplied,a.pin_hash) = a.pin_hash then
    update advocates set pin_fail_count = 0, pin_locked_until = null
      where profile_id = a.profile_id;
    return true;
  end if;
  failures := case when a.pin_locked_until is not null then 1 else a.pin_fail_count + 1 end;
  update advocates set pin_fail_count = failures,
    pin_locked_until = case when failures >= 5 then now() + interval '30 minutes' end
    where profile_id = a.profile_id;
  return false;
end $$;
revoke execute on function verify_advocate_pin(advocates, text)
from public, anon, authenticated;

create function change_advocate_pin(p_current_pin text, p_new_pin text)
returns boolean language plpgsql security definer set search_path = public,
extensions as $$
declare
  a advocates;
begin
  select * into a from advocates where profile_id = auth.uid() for update;
  if not found then raise exception 'not_advocate'; end if;
  if p_new_pin is null or p_new_pin !~ '^[0-9]{4}$' then
    raise exception 'pin_must_be_4_digits';
  end if;
  perform set_config('app.internal_write','1',true);
  -- Allow initial setup for legacy advocates without a PIN.
  if a.pin_hash is not null and not verify_advocate_pin(a,p_current_pin) then
    perform set_config('app.internal_write','0',true);
    return null;
  end if;
  update advocates set pin_hash = crypt(p_new_pin,gen_salt('bf',10))
    where profile_id = a.profile_id;
  insert into audit_logs(actor_id,actor_role,action,entity,entity_id)
    values(a.profile_id,'advocate','advocate.pin_changed','advocates',a.profile_id);
  perform set_config('app.internal_write','0',true);
  return true;
end $$;
revoke execute on function change_advocate_pin(text, text) from public, anon;
grant execute on function change_advocate_pin(text, text) to authenticated;

create or replace function publish_ai_summary(
    p_summary_id uuid,
    p_pin text,
    p_final_bn text
) returns ai_summaries
language plpgsql security definer
set search_path = public, extensions as $$
declare
  v_summary ai_summaries;
  v_advocate advocates;
begin
  perform set_config('app.internal_write', '1', true);

  select * into v_summary from ai_summaries where id = p_summary_id for update;
  if not found then
    raise exception 'summary_not_found';
  end if;
  if v_summary.state <> 'draft' then
    raise exception 'not_draft';
  end if;
  if least(v_summary.expires_at, v_summary.created_at + interval '7 days') <= now() then
    raise exception 'draft_expired';
  end if;
  if p_final_bn is null or btrim(p_final_bn) = '' then
    raise exception 'final_required';
  end if;

  -- F-4: Verify the authenticated user is the advocate for this case
  if not exists (
    select 1 from cases c
    where c.id = v_summary.case_id
      and c.advocate_id = auth.uid()
  ) then
    raise exception 'not_case_advocate';
  end if;

  select * into v_advocate from advocates where profile_id = auth.uid() for update;
  if not found then
    raise exception 'not_case_advocate';
  end if;
  if v_advocate.pin_hash is null then
    raise exception 'pin_not_set';
  end if;
  if not verify_advocate_pin(v_advocate,p_pin) then
    insert into audit_logs(actor_id,actor_role,action,entity,entity_id)
      values(auth.uid(),'advocate','summary.pin_failed','ai_summaries',p_summary_id);
    perform set_config('app.internal_write','0',true);
    return null;
  end if;

  update ai_summaries
     set state = 'published',
         final_bn = coalesce(p_final_bn, draft_bn),
         approved_by = auth.uid(),
         published_by = 'advocate',
         updated_at = now()
   where id = p_summary_id
   returning * into v_summary;

  insert into audit_logs (actor_id, actor_role, action, entity, entity_id, metadata)
  values (auth.uid(), 'advocate', 'summary.publish', 'ai_summaries', p_summary_id, '{}'::jsonb);

  insert into notifications (user_id, kind, title_bn, body_bn, payload, dedupe_key, channel)
  select c.client_id, 'summary.published',
         'নতুন আইনি বিজ্ঞপ্তি প্রকাশিত হয়েছে',
         'আপনার আইনজীবী আপনার মামলার শুনানির একটি সহজ বাংলা সারাংশ প্রকাশ করেছেন।',
         jsonb_build_object('case_id', v_summary.case_id, 'summary_id', p_summary_id),
         'summary:' || p_summary_id, 'push'
    from cases c
   where c.id = v_summary.case_id
   on conflict (dedupe_key) do nothing;

  perform set_config('app.internal_write','0',true);
  return v_summary;
end;
$$;
