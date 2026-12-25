-- db/migrations/20261225000002_client_advocate_requests.sql
-- Client-side direct advocate request workflow (PRD F2 + F3 companion flow,
-- TRD §5.7 RPC pattern). ADDITIVE ONLY — no existing table, policy, view or
-- function semantics change except the cases_client_write hardening below.
--
--   1. advocate_request_state enum + public.advocate_requests table
--      (SELECT-only RLS; every mutation goes through security-definer RPCs).
--   2. advocate_search_v2 — richer verified-advocate directory search.
--      The legacy advocate_search(text,text,text,numeric,text) is untouched
--      so no PostgREST overload ambiguity (PGRST203) can arise.
--   3. create_client_case / request_advocate / request_advocate_with_new_case
--      / cancel_advocate_request — client-side writes.
--   4. accept_advocate_request / reject_advocate_request — backend contract
--      for the follow-up Advocate Dashboard pass (SQL-tested here).
--   5. cases_client_write hardened so a client can never forge
--      advocate_id / sos_id / state on a direct INSERT (create_case_from_sos
--      is security definer, so SOS-born cases are unaffected).
--
-- Fee-filter semantics (advocate_search_v2): an advocate whose fee bound is
-- NULL passes that bound's filter (unknown fees are shown, never hidden);
-- only populated bounds are compared. Documented + asserted in
-- db/tests/client_advocate_request_test.sql.
--
-- Concurrency note (accept_advocate_request): request-row lock first, then
-- case-row lock (harness order). Two advocates concurrently accepting two
-- different pending requests on one case can deadlock; Postgres detects and
-- aborts one transaction, whose client then sees request_not_pending or
-- case_already_assigned on retry. Sequential behaviour is fully deterministic.

-- =====================================================================
-- 1. Enum + table
-- =====================================================================
do $$ begin
  create type public.advocate_request_state
    as enum ('pending', 'accepted', 'rejected', 'cancelled', 'expired');
exception
  when duplicate_object then null;
end $$;

create table if not exists public.advocate_requests (
  id uuid primary key default gen_random_uuid(),
  case_id uuid not null references public.cases (id) on delete restrict,
  client_id uuid not null references public.profiles (id) on delete restrict,
  advocate_id uuid not null references public.profiles (id) on delete restrict,
  message text check (message is null or char_length(message) <= 1000),
  status public.advocate_request_state not null default 'pending',
  rejection_reason text
    check (rejection_reason is null or char_length(rejection_reason) <= 500),
  responded_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- One pending request per (case, advocate) pair; history may accumulate.
create unique index if not exists advocate_requests_pending_uniq
  on public.advocate_requests (case_id, advocate_id)
  where status = 'pending';

create index if not exists advocate_requests_client_idx
  on public.advocate_requests (client_id, status, created_at desc);
create index if not exists advocate_requests_advocate_idx
  on public.advocate_requests (advocate_id, status, created_at desc);
create index if not exists advocate_requests_case_idx
  on public.advocate_requests (case_id, created_at desc);

-- Repo trigger convention (20261214100301_w6_offline_audit.sql): every table
-- with updated_at carries a stamp_update trigger; w4_w6_denial_matrix.sql
-- asserts this for all such tables.
drop trigger if exists stamp_update on public.advocate_requests;
create trigger stamp_update before update on public.advocate_requests
  for each row execute function public.set_updated_at();

-- =====================================================================
-- 2. RLS — SELECT only; all writes via security-definer RPCs below.
-- =====================================================================
alter table public.advocate_requests enable row level security;

drop policy if exists advocate_requests_party_read
  on public.advocate_requests;
create policy advocate_requests_party_read
  on public.advocate_requests for select
  using (
    client_id = auth.uid()
    or advocate_id = auth.uid()
    or is_admin()
  );

-- Supabase default privileges would otherwise let anon/authenticated write;
-- same precedent as 20261225000001_payments_rpc_only.sql.
revoke insert, update, delete, truncate
  on table public.advocate_requests
  from public, anon, authenticated;

-- Realtime: guarded so re-application is a no-op (drift-guard safe).
do $$
begin
  if not exists (
    select 1 from pg_publication_tables
     where pubname = 'supabase_realtime'
       and tablename = 'advocate_requests'
  ) then
    alter publication supabase_realtime add table public.advocate_requests;
  end if;
end $$;

-- =====================================================================
-- 3. Harden cases_client_write (client may only create open, unassigned
--    cases; advocate_id / sos_id / state stay server-controlled).
-- =====================================================================
drop policy if exists cases_client_write on cases;
create policy cases_client_write on cases for insert
  with check (
    client_id = auth.uid()
    and advocate_id is null
    and sos_id is null
    and state = 'created'
  );

-- =====================================================================
-- 4. advocate_search_v2 — verified advocates only, index-friendly filters,
--    deterministic relevance ranking. NO win-rate input exists (ADR-014).
-- =====================================================================
create or replace function advocate_search_v2(
  p_type text default null,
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

-- =====================================================================
-- 5. create_client_case — client posts a case (optional case number).
-- =====================================================================
create or replace function create_client_case(
  p_case_type text,
  p_case_number text default null,
  p_district text default null,
  p_court text default null,
  p_description text default null
)
returns public.cases
language plpgsql security definer
set search_path = public, extensions as $$
declare
  v_case public.cases;
  v_type text := btrim(coalesce(p_case_type, ''));
  v_number text := nullif(btrim(coalesce(p_case_number, '')), '');
  v_district text := nullif(btrim(coalesce(p_district, '')), '');
  v_court text := nullif(btrim(coalesce(p_court, '')), '');
  v_description text := nullif(btrim(coalesce(p_description, '')), '');
begin
  if auth.uid() is null then
    raise exception 'rls_denied';
  end if;
  if v_type not in ('bail', 'criminal', 'family', 'property', 'labor',
                    'women_child') then
    raise exception 'invalid_case_type';
  end if;
  if v_number is not null and char_length(v_number) > 80 then
    raise exception 'case_number_too_long';
  end if;
  if v_description is not null and char_length(v_description) > 2000 then
    raise exception 'description_too_long';
  end if;

  insert into cases
    (client_id, case_number, case_type, district, court, parties, state)
  values
    (auth.uid(), v_number, v_type, v_district, v_court,
     case when v_description is null then '{}'::jsonb
          else jsonb_build_object('description', v_description) end,
     'created')
  returning * into v_case;

  insert into audit_logs (actor_id, actor_role, action, entity, entity_id)
  values (auth.uid(), 'client', 'case.client_created', 'cases', v_case.id);

  return v_case;
end $$;

-- =====================================================================
-- 6. request_advocate — client requests a verified advocate for one of
--    their own unassigned open cases.
-- =====================================================================
create or replace function request_advocate(
  p_case_id uuid,
  p_advocate_id uuid,
  p_message text default null
)
returns public.advocate_requests
language plpgsql security definer
set search_path = public, extensions as $$
declare
  v_case public.cases;
  v_request public.advocate_requests;
  v_message text := nullif(btrim(coalesce(p_message, '')), '');
  v_pending_case int;
  v_recent_client int;
begin
  if auth.uid() is null then
    raise exception 'rls_denied';
  end if;
  if p_advocate_id = auth.uid() then
    raise exception 'rls_denied';
  end if;
  if v_message is not null and char_length(v_message) > 1000 then
    raise exception 'message_too_long';
  end if;

  select * into v_case
    from cases where id = p_case_id for update;
  if not found or v_case.client_id <> auth.uid() then
    raise exception 'case_not_found';
  end if;
  if v_case.advocate_id is not null then
    raise exception 'case_already_assigned';
  end if;
  if v_case.state not in ('created', 'active') then
    raise exception 'case_not_open';
  end if;

  if not exists (
    select 1 from advocates a
     where a.profile_id = p_advocate_id
       and a.verification = 'verified'
  ) then
    raise exception 'not_verified_advocate';
  end if;

  if exists (
    select 1 from advocate_requests r
     where r.case_id = p_case_id
       and r.advocate_id = p_advocate_id
       and r.status = 'pending'
  ) then
    raise exception 'request_already_pending';
  end if;

  select count(*) into v_pending_case
    from advocate_requests
   where case_id = p_case_id and status = 'pending';
  if v_pending_case >= 5 then
    raise exception 'rate_limited';
  end if;

  select count(*) into v_recent_client
    from advocate_requests
   where client_id = auth.uid()
     and created_at > now() - interval '24 hours';
  if v_recent_client >= 10 then
    raise exception 'rate_limited';
  end if;

  insert into advocate_requests
    (case_id, client_id, advocate_id, message, status)
  values
    (p_case_id, auth.uid(), p_advocate_id, v_message, 'pending')
  returning * into v_request;

  insert into audit_logs
    (actor_id, actor_role, action, entity, entity_id, metadata)
  values
    (auth.uid(), 'client', 'advocate_request.created', 'advocate_requests',
     v_request.id,
     jsonb_build_object('case_id', p_case_id,
                        'advocate_id', p_advocate_id));

  insert into notifications
    (user_id, kind, title_bn, body_bn, payload, dedupe_key)
  values
    (p_advocate_id, 'advocate_request.created',
     'নতুন আইনজীবী অনুরোধ এসেছে',
     'একজন ক্লায়েন্ট আপনার কাছে আইনজীবী অনুরোধ পাঠিয়েছেন।',
     jsonb_build_object('request_id', v_request.id, 'case_id', p_case_id),
     'adv_req:' || v_request.id::text || ':created')
  on conflict (dedupe_key) do nothing;

  return v_request;
end $$;

-- =====================================================================
-- 7. request_advocate_with_new_case — atomic case + request. Verified-
--    advocate check runs first so a bad advocate never orphans a case.
-- =====================================================================
create or replace function request_advocate_with_new_case(
  p_advocate_id uuid,
  p_case_type text,
  p_case_number text default null,
  p_district text default null,
  p_court text default null,
  p_description text default null,
  p_message text default null
)
returns public.advocate_requests
language plpgsql security definer
set search_path = public, extensions as $$
declare
  v_case public.cases;
begin
  if not exists (
    select 1 from advocates a
     where a.profile_id = p_advocate_id
       and a.verification = 'verified'
  ) then
    raise exception 'not_verified_advocate';
  end if;

  v_case := create_client_case(
    p_case_type, p_case_number, p_district, p_court, p_description
  );
  return request_advocate(v_case.id, p_advocate_id, p_message);
end $$;

-- =====================================================================
-- 8. cancel_advocate_request — client cancels their own pending request.
-- =====================================================================
create or replace function cancel_advocate_request(p_request_id uuid)
returns public.advocate_requests
language plpgsql security definer
set search_path = public, extensions as $$
declare
  v_request public.advocate_requests;
begin
  if auth.uid() is null then
    raise exception 'rls_denied';
  end if;

  select * into v_request
    from advocate_requests where id = p_request_id for update;
  if not found then
    raise exception 'request_not_found';
  end if;
  if v_request.client_id <> auth.uid() then
    raise exception 'rls_denied';
  end if;
  if v_request.status <> 'pending' then
    raise exception 'request_not_pending';
  end if;

  update advocate_requests
     set status = 'cancelled', responded_at = now()
   where id = p_request_id
   returning * into v_request;

  insert into audit_logs
    (actor_id, actor_role, action, entity, entity_id)
  values
    (auth.uid(), 'client', 'advocate_request.cancelled',
     'advocate_requests', p_request_id);

  return v_request;
end $$;

-- =====================================================================
-- 9. accept_advocate_request — backend contract for the future Advocate
--    Dashboard pass. Assigns the case, opens consent, closes competing
--    pending requests, audits, notifies both parties.
-- =====================================================================
create or replace function accept_advocate_request(p_request_id uuid)
returns public.advocate_requests
language plpgsql security definer
set search_path = public, extensions as $$
declare
  v_request public.advocate_requests;
  v_case public.cases;
begin
  if auth.uid() is null then
    raise exception 'rls_denied';
  end if;
  if not is_verified_advocate() then
    raise exception 'not_verified_advocate';
  end if;

  select * into v_request
    from advocate_requests where id = p_request_id for update;
  if not found then
    raise exception 'request_not_found';
  end if;
  if v_request.advocate_id <> auth.uid() then
    raise exception 'rls_denied';
  end if;
  if v_request.status <> 'pending' then
    raise exception 'request_not_pending';
  end if;

  select * into v_case
    from cases where id = v_request.case_id for update;
  if not found then
    raise exception 'case_not_found';
  end if;
  if v_case.advocate_id is not null then
    raise exception 'case_already_assigned';
  end if;

  update cases
     set advocate_id = auth.uid(),
         state = case when state = 'created'
                      then 'active'::public.case_state else state end
   where id = v_case.id;

  if not exists (
    select 1 from consents
     where case_id = v_case.id
       and advocate_id = auth.uid()
       and revoked_at is null
  ) then
    insert into consents (case_id, client_id, advocate_id, scope)
    values (v_case.id, v_case.client_id, auth.uid(), '{case_data}');
  end if;

  update advocate_requests
     set status = 'accepted', responded_at = now()
   where id = p_request_id
   returning * into v_request;

  -- Competing pending requests on this case close cleanly; their advocates
  -- are notified. Single set-based statement (see deadlock note in header).
  with closed as (
    update advocate_requests
       set status = 'cancelled',
           rejection_reason = 'case_assigned_to_another_advocate',
           responded_at = now()
     where case_id = v_case.id
       and status = 'pending'
       and id <> p_request_id
     returning id, advocate_id
  )
  insert into notifications
    (user_id, kind, title_bn, body_bn, payload, dedupe_key)
  select
    closed.advocate_id, 'advocate_request.cancelled',
    'আইনজীবী অনুরোধ বাতিল হয়েছে',
    'এই মামলার জন্য অন্য একজন আইনজীবী অনুরোধটি গ্রহণ করেছেন।',
    jsonb_build_object('request_id', closed.id, 'case_id', v_case.id),
    'adv_req:' || closed.id::text || ':auto_cancelled'
    from closed
  on conflict (dedupe_key) do nothing;

  insert into audit_logs
    (actor_id, actor_role, action, entity, entity_id, metadata)
  values
    (auth.uid(), 'advocate', 'advocate_request.accepted',
     'advocate_requests', p_request_id,
     jsonb_build_object('case_id', v_case.id));

  insert into notifications
    (user_id, kind, title_bn, body_bn, payload, dedupe_key)
  values
    (v_case.client_id, 'advocate_request.accepted',
     'আপনার আইনজীবী অনুরোধ গৃহীত হয়েছে',
     'আপনার মামলার আইনজীবী অনুরোধটি গৃহীত হয়েছে।',
     jsonb_build_object('request_id', p_request_id, 'case_id', v_case.id),
     'adv_req:' || p_request_id::text || ':accepted')
  on conflict (dedupe_key) do nothing;

  return v_request;
end $$;

-- =====================================================================
-- 10. reject_advocate_request — advocate declines; the case stays
--     unassigned so the client can request another advocate.
-- =====================================================================
create or replace function reject_advocate_request(
  p_request_id uuid,
  p_reason text default null
)
returns public.advocate_requests
language plpgsql security definer
set search_path = public, extensions as $$
declare
  v_request public.advocate_requests;
  v_reason text := nullif(btrim(coalesce(p_reason, '')), '');
begin
  if auth.uid() is null then
    raise exception 'rls_denied';
  end if;
  if not is_verified_advocate() then
    raise exception 'not_verified_advocate';
  end if;
  if v_reason is not null and char_length(v_reason) > 500 then
    raise exception 'reason_too_long';
  end if;

  select * into v_request
    from advocate_requests where id = p_request_id for update;
  if not found then
    raise exception 'request_not_found';
  end if;
  if v_request.advocate_id <> auth.uid() then
    raise exception 'rls_denied';
  end if;
  if v_request.status <> 'pending' then
    raise exception 'request_not_pending';
  end if;

  update advocate_requests
     set status = 'rejected',
         rejection_reason = v_reason,
         responded_at = now()
   where id = p_request_id
   returning * into v_request;

  insert into audit_logs
    (actor_id, actor_role, action, entity, entity_id)
  values
    (auth.uid(), 'advocate', 'advocate_request.rejected',
     'advocate_requests', p_request_id);

  insert into notifications
    (user_id, kind, title_bn, body_bn, payload, dedupe_key)
  values
    (v_request.client_id, 'advocate_request.rejected',
     'আইনজীবী অনুরোধে সাড়া পাওয়া যায়নি',
     'এই আইনজীবী আপনার অনুরোধটি গ্রহণ করতে পারেননি। আপনি অন্য আইনজীবীকে অনুরোধ করতে পারেন।',
     jsonb_build_object('request_id', p_request_id,
                        'case_id', v_request.case_id),
     'adv_req:' || p_request_id::text || ':rejected')
  on conflict (dedupe_key) do nothing;

  return v_request;
end $$;

-- =====================================================================
-- 11. Grants — client-facing RPCs only. Supabase's ddl_command_end event
--     trigger auto-grants execute to anon/authenticated/service_role on
--     every new function (precedent: 20261022000001_accept_sos_rpc.sql),
--     so revoke those explicitly and grant authenticated only.
-- =====================================================================
revoke execute on function advocate_search_v2(
  text, text, text, numeric, numeric, int, text, text, int, int
) from public, anon, service_role;
grant execute on function advocate_search_v2(
  text, text, text, numeric, numeric, int, text, text, int, int
) to authenticated;

revoke execute on function create_client_case(text, text, text, text, text)
  from public, anon, service_role;
grant execute on function create_client_case(text, text, text, text, text)
  to authenticated;

revoke execute on function request_advocate(uuid, uuid, text)
  from public, anon, service_role;
grant execute on function request_advocate(uuid, uuid, text)
  to authenticated;

revoke execute on function request_advocate_with_new_case(
  uuid, text, text, text, text, text, text
) from public, anon, service_role;
grant execute on function request_advocate_with_new_case(
  uuid, text, text, text, text, text, text
) to authenticated;

revoke execute on function cancel_advocate_request(uuid)
  from public, anon, service_role;
grant execute on function cancel_advocate_request(uuid)
  to authenticated;

revoke execute on function accept_advocate_request(uuid)
  from public, anon, service_role;
grant execute on function accept_advocate_request(uuid)
  to authenticated;

revoke execute on function reject_advocate_request(uuid, text)
  from public, anon, service_role;
grant execute on function reject_advocate_request(uuid, text)
  to authenticated;