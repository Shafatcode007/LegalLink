create function public.admin_archive_case(p_case_id uuid)
returns void
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
    v_state public.case_state;
begin
    if auth.uid() is null or not public.is_admin() then
        raise exception 'admin_required' using errcode = '42501';
    end if;

    select state into strict v_state
      from public.cases where id = p_case_id for update;
    if v_state = 'archived' then
        return;
    end if;

    update public.cases
       set state = 'archived', closed_at = coalesce(closed_at, now()), updated_at = now()
     where id = p_case_id;

    update public.advocate_requests
       set status = 'cancelled', responded_at = now()
     where case_id = p_case_id and status = 'pending';

    insert into public.audit_logs (actor_id, actor_role, action, entity, entity_id, metadata)
    values (auth.uid(), 'admin', 'admin.case_archive', 'cases', p_case_id,
            jsonb_build_object('previous_state', v_state));
end;
$$;

revoke all on function public.admin_archive_case(uuid) from public, anon, authenticated;
grant execute on function public.admin_archive_case(uuid) to authenticated;

create table public.admin_account_deactivations (
    profile_id uuid primary key references public.profiles(id),
    actor_id uuid not null references public.profiles(id),
    started_at timestamptz not null default now(),
    completed_at timestamptz
);

alter table public.admin_account_deactivations enable row level security;
revoke all on table public.admin_account_deactivations from public, anon, authenticated;
grant select on table public.admin_account_deactivations to authenticated;
create policy admin_read_deactivations on public.admin_account_deactivations
for select to authenticated using (public.is_admin());

-- The server reserves an operation before contacting Auth. A pending operation
-- can be retried if Auth or the follow-up database call is temporarily unavailable.
create function public.admin_deactivate_account_step(
    p_actor_id uuid, p_profile_id uuid, p_complete boolean
)
returns boolean
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
    v_role public.user_role;
begin
    if not exists (select 1 from public.profiles where id = p_actor_id and role = 'admin') then
        raise exception 'admin_required' using errcode = '42501';
    end if;

    select role into strict v_role from public.profiles where id = p_profile_id for update;
    if v_role not in ('client', 'advocate') then
        raise exception 'invalid_account_role' using errcode = '42501';
    end if;

    if not p_complete then
        insert into public.admin_account_deactivations(profile_id, actor_id)
        values (p_profile_id, p_actor_id) on conflict (profile_id) do nothing;
        return exists (select 1 from public.admin_account_deactivations
                       where profile_id = p_profile_id and completed_at is not null);
    end if;

    update public.admin_account_deactivations set completed_at = now()
    where profile_id = p_profile_id and completed_at is null;
    if found then
        update public.advocate_requests
           set status = 'cancelled', responded_at = now()
         where status = 'pending' and (
             client_id = p_profile_id or advocate_id = p_profile_id
         );
        insert into public.audit_logs (actor_id, actor_role, action, entity, entity_id, metadata)
        values (p_actor_id, 'admin', 'admin.account_deactivate', 'profiles', p_profile_id,
                jsonb_build_object('role', v_role));
    end if;
    return exists (select 1 from public.admin_account_deactivations
                   where profile_id = p_profile_id and completed_at is not null);
end;
$$;

revoke all on function public.admin_deactivate_account_step(uuid, uuid, boolean)
from public, anon, authenticated;
grant execute on function public.admin_deactivate_account_step(uuid, uuid, boolean)
to service_role;

-- A reserved account cannot become an administrator while Auth processes the ban.
create function public.prevent_deactivated_admin_promotion()
returns trigger
language plpgsql
security definer
set search_path = public, extensions
as $$
begin
    if new.role = 'admin' and old.role <> 'admin' and exists (
        select 1 from public.admin_account_deactivations where profile_id = old.id
    ) then
        raise exception 'account_deactivation_exists' using errcode = '42501';
    end if;
    return new;
end;
$$;

revoke all on function public.prevent_deactivated_admin_promotion()
from public, anon, authenticated;

create trigger profiles_prevent_deactivated_admin_promotion
before update of role on public.profiles
for each row execute function public.prevent_deactivated_admin_promotion();

-- Keep reserved and deactivated advocates out of new engagements.
create or replace view public.advocate_public as
select
    p.id,
    p.full_name,
    p.avatar_url,
    a.specializations,
    a.courts,
    a.districts,
    a.languages,
    a.years_practice,
    a.fee_min_bdt,
    a.fee_max_bdt,
    a.verification
from profiles as p inner join advocates as a on p.id = a.profile_id
where a.verification = 'verified'
       and not exists (
           select 1 from public.admin_account_deactivations as d
           where d.profile_id = a.profile_id
       );

create or replace function public.advocate_search(p_type text, p_district text, p_court text, p_max_fee numeric, p_lang text
) returns table (
    profile_id uuid,
    full_name text,
    specializations text[],
    courts text[],
    districts text[],
    languages text[],
    years_practice int,
    fee_min_bdt numeric,
    fee_max_bdt numeric
)
language sql stable security definer set search_path = public, extensions as $$
  select a.profile_id, p.full_name, a.specializations, a.courts, a.districts,
         a.languages, a.years_practice, a.fee_min_bdt, a.fee_max_bdt
    from advocates a join profiles p on p.id = a.profile_id
   where a.verification = 'verified'
       and not exists (
           select 1 from public.admin_account_deactivations as d
           where d.profile_id = a.profile_id
       )
     and (p_type     is null or p_type     = any (a.specializations))
     and (p_district is null or p_district = any (a.districts))
     and (p_court    is null or p_court    = any (a.courts))
     and (p_max_fee  is null or a.fee_min_bdt is null or a.fee_min_bdt <= p_max_fee)
     and (p_lang     is null or p_lang     = any (a.languages))
   order by a.years_practice desc nulls last, a.fee_min_bdt asc nulls last
   limit 20;
$$;

create or replace function public.advocate_search_v2(p_type text default null,
  p_district text default null,
  p_court text default null,
  p_min_fee numeric default null,
  p_max_fee numeric default null,
  p_min_years int default null,
  p_lang text default null,
  p_query text default null,
  p_limit int default 20,
  p_offset int default 0
)
returns table (
  id uuid,
  full_name text,
  avatar_url text,
  specializations text[],
  courts text[],
  districts text[],
  languages text[],
  years_practice int,
  fee_min_bdt numeric,
  fee_max_bdt numeric,
  verification verification_state
)
language plpgsql stable security definer
set search_path = public, extensions as $$
declare
  v_limit int := greatest(1, least(coalesce(p_limit, 20), 50));
  v_offset int := greatest(0, coalesce(p_offset, 0));
  v_query text := nullif(btrim(p_query), '');
  v_like text;
begin
  if p_min_fee is not null and p_min_fee < 0 then
    raise exception 'invalid_filter';
  end if;
  if p_max_fee is not null and p_max_fee < 0 then
    raise exception 'invalid_filter';
  end if;
  if p_min_years is not null and p_min_years < 0 then
    raise exception 'invalid_filter';
  end if;
  if p_min_fee is not null and p_max_fee is not null
     and p_max_fee < p_min_fee then
    raise exception 'invalid_filter';
  end if;

  if v_query is not null then
    -- Escape LIKE metacharacters so user text can never alter the pattern.
    v_like := '%' ||
      replace(replace(replace(v_query, '\', '\\'), '%', '\%'), '_', '\_')
      || '%';
  end if;

  return query
    select p.id, p.full_name, p.avatar_url,
           a.specializations, a.courts, a.districts, a.languages,
           a.years_practice, a.fee_min_bdt, a.fee_max_bdt, a.verification
      from advocates a
      join profiles p on p.id = a.profile_id
     where a.verification = 'verified'
       and not exists (
           select 1 from public.admin_account_deactivations as d
           where d.profile_id = a.profile_id
       )
       and (p_type     is null or p_type     = any (a.specializations))
       and (p_district is null or p_district = any (a.districts))
       and (p_court    is null or p_court    = any (a.courts))
       and (p_lang     is null or p_lang     = any (a.languages))
       and (p_min_years is null
            or coalesce(a.years_practice, 0) >= p_min_years)
       -- NULL fee bounds pass the filter (unknown fees are shown).
       and (p_min_fee is null or a.fee_max_bdt is null
            or a.fee_max_bdt >= p_min_fee)
       and (p_max_fee is null or a.fee_min_bdt is null
            or a.fee_min_bdt <= p_max_fee)
       and (v_query is null
            or p.full_name ilike v_like escape '\')
     order by
       (case when p_type is not null
              and p_type = any (a.specializations) then 1 else 0 end)
       + (case when p_district is not null
                and p_district = any (a.districts) then 1 else 0 end)
       + (case when p_court is not null
                and p_court = any (a.courts) then 1 else 0 end) desc,
       a.years_practice desc nulls last,
       a.fee_min_bdt asc nulls last,
       p.full_name asc
     limit v_limit offset v_offset;
end $$;

create function public.require_available_advocate_request_accounts()
returns trigger
language plpgsql
security definer
set search_path = public, extensions
as $$
begin
    if new.status in ('pending', 'accepted') and exists (
        select 1 from public.admin_account_deactivations
        where profile_id in (new.client_id, new.advocate_id)
    ) then
        raise exception 'account_deactivation_exists' using errcode = '42501';
    end if;
    return new;
end;
$$;

revoke all on function public.require_available_advocate_request_accounts()
from public, anon, authenticated;

create trigger advocate_requests_require_available_accounts
before insert or update of status on public.advocate_requests
for each row execute function public.require_available_advocate_request_accounts();

create function public.keep_archived_cases_closed()
returns trigger
language plpgsql
set search_path = public, extensions
as $$
begin
    if old.state = 'archived' and new.state <> 'archived' then
        raise exception 'case_is_archived' using errcode = '42501';
    end if;
    return new;
end;
$$;

create trigger cases_keep_archived_closed
before update of state on public.cases
for each row execute function public.keep_archived_cases_closed();
