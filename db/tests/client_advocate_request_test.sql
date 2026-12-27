-- ---------------------------------------------------------------------
-- db/tests/client_advocate_request_test.sql
-- Client-side Find Advocate + Post Case + Direct Advocate Request suite.
-- Covers migration 20261225000002_client_advocate_requests.sql:
--   advocate_search_v2 filters/clamps/ranking, advocate_public client
--   visibility, create_client_case, request_advocate,
--   request_advocate_with_new_case (atomicity), cancel_advocate_request,
--   accept_advocate_request / reject_advocate_request backend contracts,
--   cases_client_write hardening, advocate_requests RLS isolation.
-- Also covers migration 20261225000003_advocate_incoming_requests_preview.sql
--   (list_advocate_incoming_requests preview RPC: CAR-45..49).
--
-- Run against a FRESH local database (drift-guard: safe to run x2 —
-- everything lives in one transaction that rolls back):
--   supabase db reset
--   supabase db push
--   psql -v ON_ERROR_STOP=1 "$LOCAL_DB_URL" -f db/tests/client_advocate_request_test.sql
--
-- Self-contained: fixtures use a private f6e7… UUID space and never
-- depend on db/seed.sql (seed may or may not be loaded; membership
-- assertions are seed-independent).
--
-- Actor map:
--   CLIENT_A f6e7…c1 — search/case-creation/request denials (CAR-01..28)
--   CLIENT_B f6e7…c2 — cross-client denial + per-case/24h rate guards (CAR-24, 29)
--   CLIENT_C f6e7…c3 — request/cancel/accept/reject lifecycle (CAR-30..39)
--   ADV1..ADV6 …b1..b6 — verified fixtures; ADVP …ba pending; ADVX …b0 rejected
--   ADMIN f6e7…d1
-- Request ids that a non-party actor must pass to an RPC (the row is
-- invisible to them under RLS — that is the point of the denial tests)
-- are stashed in transaction-local GUCs car.* while a superuser reads them.
-- ---------------------------------------------------------------------
begin;
reset role;

-- =====================================================================
-- FIXTURES (private UUID space; on conflict guards re-runs)
-- =====================================================================
insert into auth.users (id, aud, role, email, encrypted_password, phone) values
  ('f6e70000-0000-0000-0000-0000000000c1', 'authenticated', 'authenticated', 'car-client-a@test.local', 'x', '+8801799900101'),
  ('f6e70000-0000-0000-0000-0000000000c2', 'authenticated', 'authenticated', 'car-client-b@test.local', 'x', '+8801799900102'),
  ('f6e70000-0000-0000-0000-0000000000c3', 'authenticated', 'authenticated', 'car-client-c@test.local', 'x', '+8801799900103'),
  ('f6e70000-0000-0000-0000-0000000000d1', 'authenticated', 'authenticated', 'car-admin@test.local', 'x', '+8801799900301'),
  ('f6e70000-0000-0000-0000-0000000000b1', 'authenticated', 'authenticated', 'car-adv1@test.local', 'x', '+8801799900201'),
  ('f6e70000-0000-0000-0000-0000000000b2', 'authenticated', 'authenticated', 'car-adv2@test.local', 'x', '+8801799900202'),
  ('f6e70000-0000-0000-0000-0000000000b3', 'authenticated', 'authenticated', 'car-adv3@test.local', 'x', '+8801799900203'),
  ('f6e70000-0000-0000-0000-0000000000b4', 'authenticated', 'authenticated', 'car-adv4@test.local', 'x', '+8801799900204'),
  ('f6e70000-0000-0000-0000-0000000000b5', 'authenticated', 'authenticated', 'car-adv5@test.local', 'x', '+8801799900205'),
  ('f6e70000-0000-0000-0000-0000000000b6', 'authenticated', 'authenticated', 'car-adv6@test.local', 'x', '+8801799900206'),
  ('f6e70000-0000-0000-0000-0000000000ba', 'authenticated', 'authenticated', 'car-adv-pending@test.local', 'x', '+8801799900207'),
  ('f6e70000-0000-0000-0000-0000000000b0', 'authenticated', 'authenticated', 'car-adv-rejected@test.local', 'x', '+8801799900208')
on conflict (id) do nothing;

insert into profiles (id, role, full_name, phone, language) values
  ('f6e70000-0000-0000-0000-0000000000c1', 'client',   'CAR Client A', '+8801799900101', 'bn'),
  ('f6e70000-0000-0000-0000-0000000000c2', 'client',   'CAR Client B', '+8801799900102', 'bn'),
  ('f6e70000-0000-0000-0000-0000000000c3', 'client',   'CAR Client C', '+8801799900103', 'bn'),
  ('f6e70000-0000-0000-0000-0000000000d1', 'admin',    'CAR Admin',    '+8801799900301', 'bn'),
  ('f6e70000-0000-0000-0000-0000000000b1', 'advocate', 'Karim Rahman',  '+8801799900201', 'bn'),
  ('f6e70000-0000-0000-0000-0000000000b2', 'advocate', 'Nasrin Akter',  '+8801799900202', 'bn'),
  ('f6e70000-0000-0000-0000-0000000000b3', 'advocate', 'Rafiq Uddin',   '+8801799900203', 'bn'),
  ('f6e70000-0000-0000-0000-0000000000b4', 'advocate', 'Karima Begum',  '+8801799900204', 'bn'),
  ('f6e70000-0000-0000-0000-0000000000b5', 'advocate', 'Shahin Alam',   '+8801799900205', 'bn'),
  ('f6e70000-0000-0000-0000-0000000000b6', 'advocate', 'Rina Haque',    '+8801799900206', 'bn'),
  ('f6e70000-0000-0000-0000-0000000000ba', 'advocate', 'CAR Pending',   '+8801799900207', 'bn'),
  ('f6e70000-0000-0000-0000-0000000000b0', 'advocate', 'CAR Rejected',  '+8801799900208', 'bn')
on conflict (id) do nothing;

insert into advocates (profile_id, bar_council_no, years_practice, specializations,
                       courts, districts, languages, fee_min_bdt, fee_max_bdt, verification) values
  ('f6e70000-0000-0000-0000-0000000000b1', 'CAR-10001', 12, '{bail,criminal}',
   '{Dhaka CMM Court 1}', '{Dhaka}', '{bn}', 5000, 15000, 'verified'),
  ('f6e70000-0000-0000-0000-0000000000b2', 'CAR-10002', 7, '{criminal,women_child}',
   '{Dhaka CMM Court 2}', '{Dhaka}', '{bn,en}', 4000, 12000, 'verified'),
  ('f6e70000-0000-0000-0000-0000000000b3', 'CAR-10003', 3, '{family}',
   '{Chattogram Family Court}', '{Chattogram}', '{bn}', null, null, 'verified'),
  ('f6e70000-0000-0000-0000-0000000000b4', 'CAR-10004', 15, '{bail}',
   '{Dhaka CMM Court 1}', '{Dhaka}', '{bn}', 20000, 50000, 'verified'),
  ('f6e70000-0000-0000-0000-0000000000b5', 'CAR-10005', 1, '{labor}',
   '{Dhaka Labour Court}', '{Dhaka}', '{bn}', 1000, 3000, 'verified'),
  ('f6e70000-0000-0000-0000-0000000000b6', 'CAR-10006', 10, '{property}',
   '{Dhaka District Court}', '{Dhaka}', '{bn,en}', 8000, 25000, 'verified'),
  ('f6e70000-0000-0000-0000-0000000000ba', 'CAR-10007', 5, '{family}',
   '{Dhaka Family Court}', '{Dhaka}', '{bn}', 3000, 9000, 'pending'),
  ('f6e70000-0000-0000-0000-0000000000b0', 'CAR-10008', 9, '{criminal}',
   '{Dhaka CMM Court 1}', '{Dhaka}', '{bn}', 6000, 18000, 'rejected')
on conflict (profile_id) do nothing;

insert into cases (id, client_id, advocate_id, case_type, court, district, state) values
  ('f6e70000-0000-0000-0000-0000000000e1', 'f6e70000-0000-0000-0000-0000000000c1', null,
   'bail', 'Dhaka CMM Court 1', 'Dhaka', 'created'),
  ('f6e70000-0000-0000-0000-0000000000e2', 'f6e70000-0000-0000-0000-0000000000c1', null,
   'criminal', 'Dhaka CMM Court 2', 'Dhaka', 'created'),
  ('f6e70000-0000-0000-0000-0000000000e3', 'f6e70000-0000-0000-0000-0000000000c1', null,
   'family', 'Dhaka Family Court', 'Dhaka', 'created'),
  ('f6e70000-0000-0000-0000-0000000000e4', 'f6e70000-0000-0000-0000-0000000000c1',
   'f6e70000-0000-0000-0000-0000000000b1', 'bail', 'Dhaka CMM Court 1', 'Dhaka', 'active'),
  ('f6e70000-0000-0000-0000-0000000000e5', 'f6e70000-0000-0000-0000-0000000000c1', null,
   'property', 'Dhaka District Court', 'Dhaka', 'closed'),
  ('f6e70000-0000-0000-0000-0000000000e6', 'f6e70000-0000-0000-0000-0000000000c2', null,
   'labor', 'Dhaka Labour Court', 'Dhaka', 'created'),
  ('f6e70000-0000-0000-0000-0000000000f1', 'f6e70000-0000-0000-0000-0000000000c2', null,
   'bail', 'Dhaka CMM Court 1', 'Dhaka', 'created'),
  ('f6e70000-0000-0000-0000-0000000000f2', 'f6e70000-0000-0000-0000-0000000000c2', null,
   'criminal', 'Dhaka CMM Court 2', 'Dhaka', 'created'),
  ('f6e70000-0000-0000-0000-0000000000f3', 'f6e70000-0000-0000-0000-0000000000c2', null,
   'family', 'Dhaka Family Court', 'Dhaka', 'created')
on conflict (id) do nothing;

-- =====================================================================
-- CAR-01..13: advocate_search_v2 + advocate_public visibility
-- =====================================================================
set role authenticated;
select set_config('request.jwt.claims', json_build_object('sub', 'f6e70000-0000-0000-0000-0000000000c1', 'role', 'authenticated')::text, true);

-- CAR-01: district filter — Dhaka fixtures present, Chattogram/pending/rejected absent
do $$
declare ids uuid[]; aid uuid;
begin
  select coalesce(array_agg(id), '{}'::uuid[]) into ids
    from advocate_search_v2(p_district := 'Dhaka');
  foreach aid in array array[
    'f6e70000-0000-0000-0000-0000000000b1', 'f6e70000-0000-0000-0000-0000000000b2',
    'f6e70000-0000-0000-0000-0000000000b4', 'f6e70000-0000-0000-0000-0000000000b5',
    'f6e70000-0000-0000-0000-0000000000b6'] loop
    if not (aid = any (ids)) then
      raise exception 'CAR-01 FAILED: Dhaka advocate % missing from district filter', aid;
    end if;
  end loop;
  foreach aid in array array[
    'f6e70000-0000-0000-0000-0000000000b3', 'f6e70000-0000-0000-0000-0000000000ba',
    'f6e70000-0000-0000-0000-0000000000b0'] loop
    if aid = any (ids) then
      raise exception 'CAR-01 FAILED: non-Dhaka/unverified advocate % leaked into district filter', aid;
    end if;
  end loop;
end $$;

-- CAR-02: specialization filter
do $$
declare ids uuid[];
begin
  select coalesce(array_agg(id), '{}'::uuid[]) into ids
    from advocate_search_v2(p_type := 'bail');
  if not ('f6e70000-0000-0000-0000-0000000000b1' = any (ids)
          and 'f6e70000-0000-0000-0000-0000000000b4' = any (ids)) then
    raise exception 'CAR-02 FAILED: bail specialists missing (% rows)', array_length(ids, 1);
  end if;
  if 'f6e70000-0000-0000-0000-0000000000b3' = any (ids) then
    raise exception 'CAR-02 FAILED: family-only advocate leaked into bail filter';
  end if;
end $$;

-- CAR-03: court filter
do $$
declare ids uuid[];
begin
  select coalesce(array_agg(id), '{}'::uuid[]) into ids
    from advocate_search_v2(p_court := 'Dhaka CMM Court 1');
  if not ('f6e70000-0000-0000-0000-0000000000b1' = any (ids)
          and 'f6e70000-0000-0000-0000-0000000000b4' = any (ids)) then
    raise exception 'CAR-03 FAILED: CMM Court 1 advocates missing (% rows)', array_length(ids, 1);
  end if;
  if 'f6e70000-0000-0000-0000-0000000000b2' = any (ids) then
    raise exception 'CAR-03 FAILED: CMM Court 2 advocate leaked into CMM Court 1 filter';
  end if;
end $$;

-- CAR-04: minimum experience filter
do $$
declare ids uuid[];
begin
  select coalesce(array_agg(id), '{}'::uuid[]) into ids
    from advocate_search_v2(p_min_years := 10);
  if not ('f6e70000-0000-0000-0000-0000000000b1' = any (ids)
          and 'f6e70000-0000-0000-0000-0000000000b4' = any (ids)
          and 'f6e70000-0000-0000-0000-0000000000b6' = any (ids)) then
    raise exception 'CAR-04 FAILED: 10+ year advocates missing';
  end if;
  if 'f6e70000-0000-0000-0000-0000000000b2' = any (ids)
     or 'f6e70000-0000-0000-0000-0000000000b5' = any (ids) then
    raise exception 'CAR-04 FAILED: under-10-year advocate leaked';
  end if;
end $$;

-- CAR-05: fee range overlap + documented NULL-bound semantics
do $$
declare ids uuid[];
begin
  select coalesce(array_agg(id), '{}'::uuid[]) into ids
    from advocate_search_v2(p_min_fee := 5000, p_max_fee := 15000);
  if not ('f6e70000-0000-0000-0000-0000000000b1' = any (ids)
          and 'f6e70000-0000-0000-0000-0000000000b2' = any (ids)
          and 'f6e70000-0000-0000-0000-0000000000b6' = any (ids)) then
    raise exception 'CAR-05 FAILED: overlapping fee advocates missing';
  end if;
  -- ADV3 quotes no fees at all: NULL bounds pass the filter by design.
  if not ('f6e70000-0000-0000-0000-0000000000b3' = any (ids)) then
    raise exception 'CAR-05 FAILED: NULL-fee advocate hidden (documented semantics: shown)';
  end if;
  if 'f6e70000-0000-0000-0000-0000000000b4' = any (ids)
     or 'f6e70000-0000-0000-0000-0000000000b5' = any (ids) then
    raise exception 'CAR-05 FAILED: out-of-range fee advocate leaked';
  end if;
end $$;

-- CAR-06: language filter
do $$
declare ids uuid[];
begin
  select coalesce(array_agg(id), '{}'::uuid[]) into ids
    from advocate_search_v2(p_lang := 'en');
  if not ('f6e70000-0000-0000-0000-0000000000b2' = any (ids)
          and 'f6e70000-0000-0000-0000-0000000000b6' = any (ids)) then
    raise exception 'CAR-06 FAILED: en-speaking advocates missing';
  end if;
  if 'f6e70000-0000-0000-0000-0000000000b1' = any (ids) then
    raise exception 'CAR-06 FAILED: bn-only advocate leaked into en filter';
  end if;
end $$;

-- CAR-07: name query ILIKE, case-insensitive, LIKE metacharacters escaped
do $$
declare ids uuid[]; n int;
begin
  select coalesce(array_agg(id), '{}'::uuid[]) into ids
    from advocate_search_v2(p_query := 'KAR');
  if not ('f6e70000-0000-0000-0000-0000000000b1' = any (ids)
          and 'f6e70000-0000-0000-0000-0000000000b4' = any (ids)) then
    raise exception 'CAR-07 FAILED: case-insensitive name search missed fixtures';
  end if;
  select count(*) into n from advocate_search_v2(p_query := 'kar%');
  if n <> 0 then
    raise exception 'CAR-07 FAILED: %% in query was not escaped (% rows)', n;
  end if;
end $$;

-- CAR-08: empty match returns zero rows
do $$
declare n int;
begin
  select count(*) into n from advocate_search_v2(p_query := 'zzz-no-such-name');
  if n <> 0 then
    raise exception 'CAR-08 FAILED: empty match returned % rows', n;
  end if;
end $$;

-- CAR-09/10: invalid filters raise invalid_filter
do $$
begin
  begin
    perform advocate_search_v2(p_min_fee := 100, p_max_fee := 50);
    raise exception 'CAR-09 FAILED: inverted fee range accepted';
  exception
    when others then
      if sqlerrm like 'CAR-%' then raise; end if;
      if sqlerrm like '%invalid_filter%' then return; end if;
      raise exception 'CAR-09 FAILED: unexpected error: %', sqlerrm;
  end;
  begin
    perform advocate_search_v2(p_min_years := -1);
    raise exception 'CAR-10a FAILED: negative years accepted';
  exception
    when others then
      if sqlerrm like 'CAR-%' then raise; end if;
      if sqlerrm like '%invalid_filter%' then return; end if;
      raise exception 'CAR-10a FAILED: unexpected error: %', sqlerrm;
  end;
  begin
    perform advocate_search_v2(p_min_fee := -5);
    raise exception 'CAR-10b FAILED: negative min fee accepted';
  exception
    when others then
      if sqlerrm like 'CAR-%' then raise; end if;
      if sqlerrm like '%invalid_filter%' then return; end if;
      raise exception 'CAR-10b FAILED: unexpected error: %', sqlerrm;
  end;
end $$;

-- CAR-11: limit clamping + offset determinism
do $$
declare n int; first_id uuid; second_id uuid;
begin
  select count(*) into n from advocate_search_v2(p_district := 'Dhaka', p_limit := 1);
  if n <> 1 then
    raise exception 'CAR-11 FAILED: p_limit=1 returned % rows', n;
  end if;
  select count(*) into n from advocate_search_v2(p_district := 'Dhaka', p_limit := 0);
  if n <> 1 then
    raise exception 'CAR-11 FAILED: p_limit=0 not clamped to 1 (% rows)', n;
  end if;
  select id into first_id from advocate_search_v2(p_district := 'Dhaka', p_limit := 1, p_offset := 0);
  select id into second_id from advocate_search_v2(p_district := 'Dhaka', p_limit := 1, p_offset := 1);
  if first_id is null or second_id is null or first_id = second_id then
    raise exception 'CAR-11 FAILED: offset pagination not deterministic';
  end if;
  -- Deterministic order: within the Dhaka relevance tie, years_practice desc
  -- puts 15-year ADV4 first and 12-year ADV1 (fee_min 5000, ASCII name) second.
  if first_id <> 'f6e70000-0000-0000-0000-0000000000b4' then
    raise exception 'CAR-11 FAILED: first row should be the 15-year advocate, got %', first_id;
  end if;
  if second_id <> 'f6e70000-0000-0000-0000-0000000000b1' then
    raise exception 'CAR-11 FAILED: second row should be ADV1 (12y, fee 5000), got %', second_id;
  end if;
end $$;

-- CAR-12: unverified/pending/rejected never appear, even unfiltered
do $$
declare ids uuid[];
begin
  select coalesce(array_agg(id), '{}'::uuid[]) into ids from advocate_search_v2();
  if not ('f6e70000-0000-0000-0000-0000000000b1' = any (ids)
          and 'f6e70000-0000-0000-0000-0000000000b6' = any (ids)) then
    raise exception 'CAR-12 FAILED: verified fixtures missing from unfiltered search';
  end if;
  if 'f6e70000-0000-0000-0000-0000000000ba' = any (ids)
     or 'f6e70000-0000-0000-0000-0000000000b0' = any (ids) then
    raise exception 'CAR-12 FAILED: pending/rejected advocate leaked into search';
  end if;
end $$;

-- CAR-13: advocate_public readable by a client JWT, verified rows only
do $$
declare ids uuid[];
begin
  select coalesce(array_agg(id), '{}'::uuid[]) into ids from advocate_public;
  if not ('f6e70000-0000-0000-0000-0000000000b1' = any (ids)) then
    raise exception 'CAR-13 FAILED: client cannot read advocate_public (profiles join blocked)';
  end if;
  if 'f6e70000-0000-0000-0000-0000000000ba' = any (ids)
     or 'f6e70000-0000-0000-0000-0000000000b0' = any (ids) then
    raise exception 'CAR-13 FAILED: unverified advocate visible in advocate_public';
  end if;
end $$;

-- =====================================================================
-- CAR-14..20: create_client_case + cases_client_write hardening
-- =====================================================================

-- CAR-14: happy path (client view; structural audit checked below)
do $$
declare v_case cases;
begin
  v_case := create_client_case(
    'criminal', 'CAR-14-MARK', 'Dhaka', 'Dhaka CMM Court 2', 'জমি সংক্রান্ত বিবাদ');
  if v_case.client_id <> 'f6e70000-0000-0000-0000-0000000000c1' then
    raise exception 'CAR-14 FAILED: client_id not forced to caller';
  end if;
  if v_case.advocate_id is not null or v_case.sos_id is not null then
    raise exception 'CAR-14 FAILED: advocate_id/sos_id not nulled';
  end if;
  if v_case.state <> 'created' then
    raise exception 'CAR-14 FAILED: state not created (%)', v_case.state;
  end if;
  if v_case.case_number <> 'CAR-14-MARK' then
    raise exception 'CAR-14 FAILED: case_number not stored';
  end if;
  if v_case.parties->>'description' <> 'জমি সংক্রান্ত বিবাদ' then
    raise exception 'CAR-14 FAILED: description not stored in parties';
  end if;
end $$;

reset role;
do $$
declare v_case uuid;
begin
  select id into v_case from cases where case_number = 'CAR-14-MARK';
  if v_case is null then
    raise exception 'CAR-14b FAILED: case row missing';
  end if;
  if not exists (
    select 1 from audit_logs
     where action = 'case.client_created' and entity_id = v_case
  ) then
    raise exception 'CAR-14b FAILED: audit row missing';
  end if;
end $$;
set role authenticated;
select set_config('request.jwt.claims', json_build_object('sub', 'f6e70000-0000-0000-0000-0000000000c1', 'role', 'authenticated')::text, true);

-- CAR-15: invalid case types rejected
do $$
begin
  begin
    perform create_client_case('divorce');
    raise exception 'CAR-15 FAILED: invalid case_type accepted';
  exception
    when others then
      if sqlerrm like 'CAR-%' then raise; end if;
      if sqlerrm like '%invalid_case_type%' then return; end if;
      raise exception 'CAR-15 FAILED: unexpected error: %', sqlerrm;
  end;
  begin
    perform create_client_case('   ');
    raise exception 'CAR-15b FAILED: blank case_type accepted';
  exception
    when others then
      if sqlerrm like 'CAR-%' then raise; end if;
      if sqlerrm like '%invalid_case_type%' then return; end if;
      raise exception 'CAR-15b FAILED: unexpected error: %', sqlerrm;
  end;
end $$;

-- CAR-16: oversize case_number / description rejected
do $$
begin
  begin
    perform create_client_case('bail', repeat('N', 81));
    raise exception 'CAR-16 FAILED: 81-char case_number accepted';
  exception
    when others then
      if sqlerrm like 'CAR-%' then raise; end if;
      if sqlerrm like '%case_number_too_long%' then return; end if;
      raise exception 'CAR-16 FAILED: unexpected error: %', sqlerrm;
  end;
  begin
    perform create_client_case('bail', null, null, null, repeat('d', 2001));
    raise exception 'CAR-16b FAILED: 2001-char description accepted';
  exception
    when others then
      if sqlerrm like 'CAR-%' then raise; end if;
      if sqlerrm like '%description_too_long%' then return; end if;
      raise exception 'CAR-16b FAILED: unexpected error: %', sqlerrm;
  end;
end $$;

-- CAR-17/18/19: hardened cases_client_write blocks forged columns
do $$
begin
  begin
    insert into cases (client_id, advocate_id, case_type, state)
    values ('f6e70000-0000-0000-0000-0000000000c1',
            'f6e70000-0000-0000-0000-0000000000b1', 'bail', 'created');
    raise exception 'CAR-17 FAILED: client forged advocate_id on direct insert';
  exception
    when insufficient_privilege then null;
    when others then
      if sqlerrm like 'CAR-%' then raise; end if;
      raise exception 'CAR-17 FAILED: unexpected error: %', sqlerrm;
  end;
  begin
    insert into cases (client_id, case_type, state)
    values ('f6e70000-0000-0000-0000-0000000000c1', 'bail', 'active');
    raise exception 'CAR-18 FAILED: client forged state on direct insert';
  exception
    when insufficient_privilege then null;
    when others then
      if sqlerrm like 'CAR-%' then raise; end if;
      raise exception 'CAR-18 FAILED: unexpected error: %', sqlerrm;
  end;
  begin
    insert into cases (client_id, case_type, state)
    values ('f6e70000-0000-0000-0000-0000000000c2', 'bail', 'created');
    raise exception 'CAR-19 FAILED: client inserted a case for another client';
  exception
    when insufficient_privilege then null;
    when others then
      if sqlerrm like 'CAR-%' then raise; end if;
      raise exception 'CAR-19 FAILED: unexpected error: %', sqlerrm;
  end;
end $$;

-- CAR-20: legitimate direct insert (client, unassigned, created) still works
do $$
declare v_id uuid;
begin
  insert into cases (client_id, case_type, district, state)
  values ('f6e70000-0000-0000-0000-0000000000c1', 'labor', 'Dhaka', 'created')
  returning id into v_id;
  if v_id is null then
    raise exception 'CAR-20 FAILED: legitimate direct insert rejected';
  end if;
end $$;

-- =====================================================================
-- CAR-21..29: request_advocate (CLIENT_A then CLIENT_B)
-- =====================================================================

-- CAR-21: happy path — pending row, trimmed message
do $$
declare v_req advocate_requests;
begin
  v_req := request_advocate(
    'f6e70000-0000-0000-0000-0000000000e1',
    'f6e70000-0000-0000-0000-0000000000b1',
    '  অনুগ্রহ করে আমাকে সাহায্য করুন  ');
  if v_req.status <> 'pending' then
    raise exception 'CAR-21 FAILED: status not pending (%)', v_req.status;
  end if;
  if v_req.message <> 'অনুগ্রহ করে আমাকে সাহায্য করুন' then
    raise exception 'CAR-21 FAILED: message not trimmed/stored';
  end if;
  if v_req.client_id <> 'f6e70000-0000-0000-0000-0000000000c1' then
    raise exception 'CAR-21 FAILED: client_id wrong';
  end if;
end $$;

reset role;
do $$
declare v_req uuid;
begin
  select id into v_req from advocate_requests
   where case_id = 'f6e70000-0000-0000-0000-0000000000e1'
     and advocate_id = 'f6e70000-0000-0000-0000-0000000000b1'
     and status = 'pending';
  if v_req is null then
    raise exception 'CAR-21b FAILED: request row missing';
  end if;
  if not exists (
    select 1 from audit_logs
     where action = 'advocate_request.created' and entity_id = v_req
  ) then
    raise exception 'CAR-21b FAILED: audit row missing';
  end if;
  if not exists (
    select 1 from notifications
     where user_id = 'f6e70000-0000-0000-0000-0000000000b1'
       and dedupe_key = 'adv_req:' || v_req::text || ':created'
  ) then
    raise exception 'CAR-21b FAILED: advocate notification missing';
  end if;
end $$;
set role authenticated;
select set_config('request.jwt.claims', json_build_object('sub', 'f6e70000-0000-0000-0000-0000000000c1', 'role', 'authenticated')::text, true);

-- CAR-22: duplicate pending request rejected
do $$
begin
  begin
    perform request_advocate(
      'f6e70000-0000-0000-0000-0000000000e1',
      'f6e70000-0000-0000-0000-0000000000b1');
    raise exception 'CAR-22 FAILED: duplicate pending accepted';
  exception
    when others then
      if sqlerrm like 'CAR-%' then raise; end if;
      if sqlerrm like '%request_already_pending%' then return; end if;
      raise exception 'CAR-22 FAILED: unexpected error: %', sqlerrm;
  end;
end $$;

-- CAR-23: pending / rejected advocates rejected as request targets
do $$
begin
  begin
    perform request_advocate(
      'f6e70000-0000-0000-0000-0000000000e2',
      'f6e70000-0000-0000-0000-0000000000ba');
    raise exception 'CAR-23 FAILED: pending advocate accepted as target';
  exception
    when others then
      if sqlerrm like 'CAR-%' then raise; end if;
      if sqlerrm like '%not_verified_advocate%' then return; end if;
      raise exception 'CAR-23 FAILED: unexpected error: %', sqlerrm;
  end;
  begin
    perform request_advocate(
      'f6e70000-0000-0000-0000-0000000000e2',
      'f6e70000-0000-0000-0000-0000000000b0');
    raise exception 'CAR-23b FAILED: rejected advocate accepted as target';
  exception
    when others then
      if sqlerrm like 'CAR-%' then raise; end if;
      if sqlerrm like '%not_verified_advocate%' then return; end if;
      raise exception 'CAR-23b FAILED: unexpected error: %', sqlerrm;
  end;
end $$;

-- CAR-25/26: assigned case + closed case rejected
do $$
begin
  begin
    perform request_advocate(
      'f6e70000-0000-0000-0000-0000000000e4',
      'f6e70000-0000-0000-0000-0000000000b2');
    raise exception 'CAR-25 FAILED: assigned case accepted';
  exception
    when others then
      if sqlerrm like 'CAR-%' then raise; end if;
      if sqlerrm like '%case_already_assigned%' then return; end if;
      raise exception 'CAR-25 FAILED: unexpected error: %', sqlerrm;
  end;
  begin
    perform request_advocate(
      'f6e70000-0000-0000-0000-0000000000e5',
      'f6e70000-0000-0000-0000-0000000000b2');
    raise exception 'CAR-26 FAILED: closed case accepted';
  exception
    when others then
      if sqlerrm like 'CAR-%' then raise; end if;
      if sqlerrm like '%case_not_open%' then return; end if;
      raise exception 'CAR-26 FAILED: unexpected error: %', sqlerrm;
  end;
end $$;

-- CAR-27: oversize message rejected
do $$
begin
  begin
    perform request_advocate(
      'f6e70000-0000-0000-0000-0000000000e2',
      'f6e70000-0000-0000-0000-0000000000b3', repeat('m', 1001));
    raise exception 'CAR-27 FAILED: 1001-char message accepted';
  exception
    when others then
      if sqlerrm like 'CAR-%' then raise; end if;
      if sqlerrm like '%message_too_long%' then return; end if;
      raise exception 'CAR-27 FAILED: unexpected error: %', sqlerrm;
  end;
end $$;

-- CAR-28: self-request denied
do $$
begin
  begin
    perform request_advocate(
      'f6e70000-0000-0000-0000-0000000000e1',
      'f6e70000-0000-0000-0000-0000000000c1');
    raise exception 'CAR-28 FAILED: self-request accepted';
  exception
    when others then
      if sqlerrm like 'CAR-%' then raise; end if;
      if sqlerrm like '%rls_denied%' then return; end if;
      raise exception 'CAR-28 FAILED: unexpected error: %', sqlerrm;
  end;
end $$;

-- CAR-24: cross-client request denied (CLIENT_B on CLIENT_A's case)
select set_config('request.jwt.claims', json_build_object('sub', 'f6e70000-0000-0000-0000-0000000000c2', 'role', 'authenticated')::text, true);
do $$
begin
  begin
    perform request_advocate(
      'f6e70000-0000-0000-0000-0000000000e1',
      'f6e70000-0000-0000-0000-0000000000b2');
    raise exception 'CAR-24 FAILED: another client''s case accepted';
  exception
    when others then
      if sqlerrm like 'CAR-%' then raise; end if;
      if sqlerrm like '%case_not_found%' then return; end if;
      raise exception 'CAR-24 FAILED: unexpected error: %', sqlerrm;
  end;
end $$;

-- Discovery above uses distinct specialties. The workflow cases below exercise
-- rate limits, cancellation and acceptance with otherwise eligible advocates.
reset role;
update public.advocates
set specializations = array['bail','criminal','family','property','labor','women_child']
where profile_id in (
    'f6e70000-0000-0000-0000-0000000000b1',
    'f6e70000-0000-0000-0000-0000000000b2',
    'f6e70000-0000-0000-0000-0000000000b3',
    'f6e70000-0000-0000-0000-0000000000b4',
    'f6e70000-0000-0000-0000-0000000000b5',
    'f6e70000-0000-0000-0000-0000000000b6'
);
set local role authenticated;

-- CAR-29: spam guards (CLIENT_B): 5 pending per case, then 10 per 24h per client
do $$
declare adv uuid[] := array[
  'f6e70000-0000-0000-0000-0000000000b1', 'f6e70000-0000-0000-0000-0000000000b2',
  'f6e70000-0000-0000-0000-0000000000b3', 'f6e70000-0000-0000-0000-0000000000b4',
  'f6e70000-0000-0000-0000-0000000000b5', 'f6e70000-0000-0000-0000-0000000000b6'];
  i int;
begin
  for i in 1..5 loop
    perform request_advocate('f6e70000-0000-0000-0000-0000000000f1', adv[i]);
  end loop;
  begin
    perform request_advocate('f6e70000-0000-0000-0000-0000000000f1', adv[6]);
    raise exception 'CAR-29 FAILED: 6th pending request on one case accepted';
  exception
    when others then
      if sqlerrm like 'CAR-%' then raise; end if;
      if sqlerrm like '%rate_limited%' then null;
      else raise exception 'CAR-29 FAILED: unexpected error: %', sqlerrm;
      end if;
  end;
  for i in 1..5 loop
    perform request_advocate('f6e70000-0000-0000-0000-0000000000f2', adv[i]);
  end loop;
  -- Client now has 10 created requests in 24h; even a fresh case blocks.
  begin
    perform request_advocate('f6e70000-0000-0000-0000-0000000000f3', adv[1]);
    raise exception 'CAR-29b FAILED: 11th request in 24h accepted';
  exception
    when others then
      if sqlerrm like 'CAR-%' then raise; end if;
      if sqlerrm like '%rate_limited%' then null;
      else raise exception 'CAR-29b FAILED: unexpected error: %', sqlerrm;
      end if;
  end;
end $$;

-- =====================================================================
-- CAR-30..39: with_new_case atomicity + cancel + accept/reject (CLIENT_C)
-- =====================================================================
select set_config('request.jwt.claims', json_build_object('sub', 'f6e70000-0000-0000-0000-0000000000c3', 'role', 'authenticated')::text, true);

-- CAR-30: unverified target → raise, and zero orphan cases
do $$
declare n int;
begin
  begin
    perform request_advocate_with_new_case(
      'f6e70000-0000-0000-0000-0000000000ba', 'bail', 'ORPHAN-CAR30');
    raise exception 'CAR-30 FAILED: unverified target accepted';
  exception
    when others then
      if sqlerrm like 'CAR-%' then raise; end if;
      if sqlerrm like '%not_verified_advocate%' then null;
      else raise exception 'CAR-30 FAILED: unexpected error: %', sqlerrm;
      end if;
  end;
  select count(*) into n from cases where case_number = 'ORPHAN-CAR30';
  if n <> 0 then
    raise exception 'CAR-30 FAILED: orphan case created (% rows)', n;
  end if;
end $$;

-- CAR-31: happy path creates exactly 1 case + 1 pending request
do $$
declare v_req advocate_requests; n int;
begin
  v_req := request_advocate_with_new_case(
    'f6e70000-0000-0000-0000-0000000000b2', 'property', 'CAR-31-MARK',
    'Dhaka', 'Dhaka District Court', null, 'দ্রুত সাড়া দিন');
  if v_req.status <> 'pending' then
    raise exception 'CAR-31 FAILED: request not pending';
  end if;
  select count(*) into n from cases where case_number = 'CAR-31-MARK';
  if n <> 1 then
    raise exception 'CAR-31 FAILED: expected 1 case, got %', n;
  end if;
end $$;

-- CAR-32: invalid case type inside the atomic wrapper rolls back everything
do $$
declare n int;
begin
  begin
    perform request_advocate_with_new_case(
      'f6e70000-0000-0000-0000-0000000000b2', 'divorce', 'ORPHAN-CAR32');
    raise exception 'CAR-32 FAILED: invalid case_type accepted';
  exception
    when others then
      if sqlerrm like 'CAR-%' then raise; end if;
      if sqlerrm like '%invalid_case_type%' then null;
      else raise exception 'CAR-32 FAILED: unexpected error: %', sqlerrm;
      end if;
  end;
  select count(*) into n from cases where case_number = 'ORPHAN-CAR32';
  if n <> 0 then
    raise exception 'CAR-32 FAILED: orphan case survived rollback (% rows)', n;
  end if;
end $$;

-- Cancel group setup: CLIENT_C creates a dedicated case + request, then the
-- request id is stashed in a GUC (CLIENT_B must not see the row under RLS).
do $$
declare v_case_id uuid;
begin
  v_case_id := (create_client_case('labor', 'CAR-33-CASE')).id;
  perform request_advocate(v_case_id, 'f6e70000-0000-0000-0000-0000000000b4');
end $$;

reset role;
select set_config('car.cancel_req',
  (select r.id::text from advocate_requests r
     join cases c on c.id = r.case_id
    where c.case_number = 'CAR-33-CASE' and r.status = 'pending'), true);

-- CAR-33: CLIENT_B cannot cancel CLIENT_C's request
set role authenticated;
select set_config('request.jwt.claims', json_build_object('sub', 'f6e70000-0000-0000-0000-0000000000c2', 'role', 'authenticated')::text, true);
do $$
declare v_req uuid;
begin
  v_req := current_setting('car.cancel_req', true)::uuid;
  if v_req is null then
    raise exception 'CAR-33 setup FAILED: request id not stashed';
  end if;
  begin
    perform cancel_advocate_request(v_req);
    raise exception 'CAR-33 FAILED: CLIENT_B cancelled CLIENT_C''s request';
  exception
    when others then
      if sqlerrm like 'CAR-%' then raise; end if;
      if sqlerrm like '%rls_denied%' then return; end if;
      raise exception 'CAR-33 FAILED: unexpected error: %', sqlerrm;
  end;
end $$;

-- CAR-34: owner cancels own pending request
select set_config('request.jwt.claims', json_build_object('sub', 'f6e70000-0000-0000-0000-0000000000c3', 'role', 'authenticated')::text, true);
do $$
declare v_req advocate_requests;
begin
  v_req := cancel_advocate_request(current_setting('car.cancel_req', true)::uuid);
  if v_req.status <> 'cancelled' or v_req.responded_at is null then
    raise exception 'CAR-34 FAILED: cancel did not finalise (status=%)', v_req.status;
  end if;
end $$;

reset role;
do $$
begin
  if not exists (
    select 1 from audit_logs where action = 'advocate_request.cancelled'
  ) then
    raise exception 'CAR-34b FAILED: cancel audit row missing';
  end if;
end $$;

-- CAR-35: cancelling twice rejected
set role authenticated;
select set_config('request.jwt.claims', json_build_object('sub', 'f6e70000-0000-0000-0000-0000000000c3', 'role', 'authenticated')::text, true);
do $$
begin
  begin
    perform cancel_advocate_request(current_setting('car.cancel_req', true)::uuid);
    raise exception 'CAR-35 FAILED: second cancel accepted';
  exception
    when others then
      if sqlerrm like 'CAR-%' then raise; end if;
      if sqlerrm like '%request_not_pending%' then return; end if;
      raise exception 'CAR-35 FAILED: unexpected error: %', sqlerrm;
  end;
end $$;

-- Accept group setup: CLIENT_C creates CAR-36-CASE + request to ADV3; stash id.
do $$
declare v_case_id uuid;
begin
  v_case_id := (create_client_case('family', 'CAR-36-CASE')).id;
  perform request_advocate(v_case_id, 'f6e70000-0000-0000-0000-0000000000b3');
end $$;

reset role;
select set_config('car.req36',
  (select r.id::text from advocate_requests r
     join cases c on c.id = r.case_id
    where c.case_number = 'CAR-36-CASE' and r.status = 'pending'), true);

-- CAR-36a: unverified advocate cannot accept (row invisible to ADVP by RLS —
-- the denial must come from the RPC gate, hence the stashed id)
set role authenticated;
select set_config('request.jwt.claims', json_build_object('sub', 'f6e70000-0000-0000-0000-0000000000ba', 'role', 'authenticated')::text, true);
do $$
declare v_req uuid;
begin
  v_req := current_setting('car.req36', true)::uuid;
  begin
    perform accept_advocate_request(v_req);
    raise exception 'CAR-36a FAILED: unverified advocate accepted';
  exception
    when others then
      if sqlerrm like 'CAR-%' then raise; end if;
      if sqlerrm like '%not_verified_advocate%' then return; end if;
      raise exception 'CAR-36a FAILED: unexpected error: %', sqlerrm;
  end;
end $$;

-- CAR-36b: wrong (verified) advocate cannot accept
select set_config('request.jwt.claims', json_build_object('sub', 'f6e70000-0000-0000-0000-0000000000b4', 'role', 'authenticated')::text, true);
do $$
declare v_req uuid;
begin
  v_req := current_setting('car.req36', true)::uuid;
  begin
    perform accept_advocate_request(v_req);
    raise exception 'CAR-36b FAILED: non-addressee advocate accepted';
  exception
    when others then
      if sqlerrm like 'CAR-%' then raise; end if;
      if sqlerrm like '%rls_denied%' then return; end if;
      raise exception 'CAR-36b FAILED: unexpected error: %', sqlerrm;
  end;
end $$;

-- CAR-36c: the addressee accepts — request finalises
select set_config('request.jwt.claims', json_build_object('sub', 'f6e70000-0000-0000-0000-0000000000b3', 'role', 'authenticated')::text, true);
do $$
declare v_req advocate_requests;
begin
  v_req := accept_advocate_request(current_setting('car.req36', true)::uuid);
  if v_req.status <> 'accepted' or v_req.responded_at is null then
    raise exception 'CAR-36c FAILED: accept did not finalise (%)', v_req.status;
  end if;
end $$;

reset role;
do $$
declare v_case cases; v_req advocate_requests;
begin
  select c.* into v_case from cases c where c.case_number = 'CAR-36-CASE';
  select r.* into v_req from advocate_requests r where r.case_id = v_case.id;
  if v_case.advocate_id <> 'f6e70000-0000-0000-0000-0000000000b3' then
    raise exception 'CAR-36c FAILED: cases.advocate_id not assigned';
  end if;
  if v_case.state <> 'active' then
    raise exception 'CAR-36c FAILED: state not promoted to active (%)', v_case.state;
  end if;
  if not exists (
    select 1 from consents
     where case_id = v_case.id
       and advocate_id = 'f6e70000-0000-0000-0000-0000000000b3'
       and revoked_at is null
  ) then
    raise exception 'CAR-36c FAILED: consent row missing';
  end if;
  if not exists (
    select 1 from audit_logs
     where action = 'advocate_request.accepted' and entity_id = v_req.id
  ) then
    raise exception 'CAR-36c FAILED: accept audit row missing';
  end if;
  if not exists (
    select 1 from notifications
     where user_id = v_case.client_id
       and dedupe_key = 'adv_req:' || v_req.id::text || ':accepted'
  ) then
    raise exception 'CAR-36c FAILED: client notification missing';
  end if;
end $$;

-- CAR-37: competing pending requests auto-cancel; late accept fails.
-- The advocates are not case parties yet, so cases_read hides the case from
-- their joins; request ids are stashed while a superuser reads them.
set role authenticated;
select set_config('request.jwt.claims', json_build_object('sub', 'f6e70000-0000-0000-0000-0000000000c3', 'role', 'authenticated')::text, true);
do $$
declare v_case_id uuid;
begin
  v_case_id := (create_client_case('criminal', 'CAR-37-CASE')).id;
  perform request_advocate(v_case_id, 'f6e70000-0000-0000-0000-0000000000b5');
  perform request_advocate(v_case_id, 'f6e70000-0000-0000-0000-0000000000b6');
end $$;

reset role;
select set_config('car.req37a',
  (select r.id::text from advocate_requests r
     join cases c on c.id = r.case_id
    where c.case_number = 'CAR-37-CASE'
      and r.advocate_id = 'f6e70000-0000-0000-0000-0000000000b5'
      and r.status = 'pending'), true);
select set_config('car.req37b',
  (select r.id::text from advocate_requests r
     join cases c on c.id = r.case_id
    where c.case_number = 'CAR-37-CASE'
      and r.advocate_id = 'f6e70000-0000-0000-0000-0000000000b6'
      and r.status = 'pending'), true);

set role authenticated;
select set_config('request.jwt.claims', json_build_object('sub', 'f6e70000-0000-0000-0000-0000000000b5', 'role', 'authenticated')::text, true);
do $$
declare v_req advocate_requests;
begin
  v_req := accept_advocate_request(current_setting('car.req37a', true)::uuid);
  if v_req.status <> 'accepted' then
    raise exception 'CAR-37 FAILED: first accept did not finalise';
  end if;
end $$;

reset role;
do $$
declare v_req advocate_requests; v_case_id uuid;
begin
  select c.id into v_case_id from cases c where c.case_number = 'CAR-37-CASE';
  select r.* into v_req
    from advocate_requests r
   where r.case_id = v_case_id
     and r.advocate_id = 'f6e70000-0000-0000-0000-0000000000b6';
  if v_req.status <> 'cancelled'
     or v_req.rejection_reason <> 'case_assigned_to_another_advocate'
     or v_req.responded_at is null then
    raise exception 'CAR-37 FAILED: competing request not auto-cancelled (status=%, reason=%)',
      v_req.status, v_req.rejection_reason;
  end if;
  if not exists (
    select 1 from notifications
     where user_id = 'f6e70000-0000-0000-0000-0000000000b6'
       and dedupe_key = 'adv_req:' || v_req.id::text || ':auto_cancelled'
  ) then
    raise exception 'CAR-37 FAILED: losing advocate notification missing';
  end if;
end $$;

-- Late accept by the auto-cancelled advocate fails cleanly
set role authenticated;
select set_config('request.jwt.claims', json_build_object('sub', 'f6e70000-0000-0000-0000-0000000000b6', 'role', 'authenticated')::text, true);
do $$
declare v_req uuid;
begin
  v_req := current_setting('car.req37b', true)::uuid;
  if v_req is null then
    raise exception 'CAR-37b setup FAILED: ADV6 request id not stashed';
  end if;
  begin
    perform accept_advocate_request(v_req);
    raise exception 'CAR-37b FAILED: late accept accepted';
  exception
    when others then
      if sqlerrm like 'CAR-%' then raise; end if;
      if sqlerrm like '%request_not_pending%' then return; end if;
      raise exception 'CAR-37b FAILED: unexpected error: %', sqlerrm;
  end;
end $$;

-- CAR-38: reject leaves the case open for another request
set role authenticated;
select set_config('request.jwt.claims', json_build_object('sub', 'f6e70000-0000-0000-0000-0000000000c3', 'role', 'authenticated')::text, true);
do $$
declare v_case_id uuid;
begin
  v_case_id := (create_client_case('bail', 'CAR-38-CASE')).id;
  perform request_advocate(v_case_id, 'f6e70000-0000-0000-0000-0000000000b4');
end $$;

reset role;
select set_config('car.req38',
  (select r.id::text from advocate_requests r
     join cases c on c.id = r.case_id
    where c.case_number = 'CAR-38-CASE'
      and r.advocate_id = 'f6e70000-0000-0000-0000-0000000000b4'
      and r.status = 'pending'), true);

set role authenticated;
select set_config('request.jwt.claims', json_build_object('sub', 'f6e70000-0000-0000-0000-0000000000b4', 'role', 'authenticated')::text, true);
do $$
declare v_req advocate_requests;
begin
  v_req := reject_advocate_request(
    current_setting('car.req38', true)::uuid, 'এই সপ্তাহে অবসর');
  if v_req.status <> 'rejected'
     or v_req.rejection_reason <> 'এই সপ্তাহে অবসর'
     or v_req.responded_at is null then
    raise exception 'CAR-38 FAILED: reject did not finalise (status=%)', v_req.status;
  end if;
end $$;

reset role;
do $$
declare v_case cases; v_req advocate_requests;
begin
  select c.* into v_case from cases c where c.case_number = 'CAR-38-CASE';
  select r.* into v_req from advocate_requests r where r.case_id = v_case.id;
  if v_case.advocate_id is not null then
    raise exception 'CAR-38 FAILED: reject assigned the case';
  end if;
  if not exists (
    select 1 from audit_logs
     where action = 'advocate_request.rejected' and entity_id = v_req.id
  ) then
    raise exception 'CAR-38 FAILED: reject audit row missing';
  end if;
  if not exists (
    select 1 from notifications
     where user_id = v_case.client_id
       and dedupe_key = 'adv_req:' || v_req.id::text || ':rejected'
  ) then
    raise exception 'CAR-38 FAILED: client reject notification missing';
  end if;
end $$;

-- CLIENT_C can now request a different advocate for the same case
set role authenticated;
select set_config('request.jwt.claims', json_build_object('sub', 'f6e70000-0000-0000-0000-0000000000c3', 'role', 'authenticated')::text, true);
do $$
declare v_req advocate_requests;
begin
  v_req := request_advocate(
    (select id from cases where case_number = 'CAR-38-CASE'),
    'f6e70000-0000-0000-0000-0000000000b1');
  if v_req.status <> 'pending' then
    raise exception 'CAR-38b FAILED: post-reject re-request failed';
  end if;
end $$;

-- CAR-39: reject guards — wrong advocate + oversize reason.
-- The pending re-request (CLIENT_C → ADV1) is invisible to ADV5 under RLS;
-- stash its id while a superuser reads it.
reset role;
select set_config('car.req39',
  (select r.id::text from advocate_requests r
     join cases c on c.id = r.case_id
    where c.case_number = 'CAR-38-CASE' and r.status = 'pending'), true);

set role authenticated;
select set_config('request.jwt.claims', json_build_object('sub', 'f6e70000-0000-0000-0000-0000000000b5', 'role', 'authenticated')::text, true);
do $$
declare v_req uuid;
begin
  v_req := current_setting('car.req39', true)::uuid;
  if v_req is null then
    raise exception 'CAR-39 setup FAILED: request id not stashed';
  end if;
  begin
    perform reject_advocate_request(v_req);
    raise exception 'CAR-39 FAILED: non-addressee advocate rejected';
  exception
    when others then
      if sqlerrm like 'CAR-%' then raise; end if;
      if sqlerrm like '%rls_denied%' then return; end if;
      raise exception 'CAR-39 FAILED: unexpected error: %', sqlerrm;
  end;
end $$;

select set_config('request.jwt.claims', json_build_object('sub', 'f6e70000-0000-0000-0000-0000000000b4', 'role', 'authenticated')::text, true);
do $$
declare v_req uuid;
begin
  v_req := current_setting('car.req38', true)::uuid;
  if v_req is null then
    raise exception 'CAR-39b setup FAILED: ADV4 request id not stashed';
  end if;
  begin
    perform reject_advocate_request(v_req, repeat('r', 501));
    raise exception 'CAR-39b FAILED: 501-char reason accepted';
  exception
    when others then
      if sqlerrm like 'CAR-%' then raise; end if;
      if sqlerrm like '%reason_too_long%' then return; end if;
      raise exception 'CAR-39b FAILED: unexpected error: %', sqlerrm;
  end;
end $$;

-- =====================================================================
-- CAR-40..44: RLS isolation + grants
-- =====================================================================

-- CAR-40: CLIENT_B sees none of CLIENT_A's requests
select set_config('request.jwt.claims', json_build_object('sub', 'f6e70000-0000-0000-0000-0000000000c2', 'role', 'authenticated')::text, true);
do $$
declare n int;
begin
  select count(*) into n from advocate_requests
   where client_id = 'f6e70000-0000-0000-0000-0000000000c1';
  if n <> 0 then
    raise exception 'CAR-40 FAILED: CLIENT_B sees % of CLIENT_A''s requests', n;
  end if;
end $$;

-- CAR-41: ADV4 sees none of ADV1's requests
select set_config('request.jwt.claims', json_build_object('sub', 'f6e70000-0000-0000-0000-0000000000b4', 'role', 'authenticated')::text, true);
do $$
declare n int;
begin
  select count(*) into n from advocate_requests
   where advocate_id = 'f6e70000-0000-0000-0000-0000000000b1';
  if n <> 0 then
    raise exception 'CAR-41 FAILED: ADV4 sees % of ADV1''s requests', n;
  end if;
end $$;

-- CAR-42: direct DML on advocate_requests rejected for clients
select set_config('request.jwt.claims', json_build_object('sub', 'f6e70000-0000-0000-0000-0000000000c1', 'role', 'authenticated')::text, true);
do $$
declare v_req uuid;
begin
  begin
    insert into advocate_requests (case_id, client_id, advocate_id)
    values ('f6e70000-0000-0000-0000-0000000000e1',
            'f6e70000-0000-0000-0000-0000000000c1',
            'f6e70000-0000-0000-0000-0000000000b2');
    raise exception 'CAR-42a FAILED: direct insert succeeded';
  exception
    when insufficient_privilege then null;
    when others then
      if sqlerrm like 'CAR-%' then raise; end if;
      raise exception 'CAR-42a FAILED: unexpected error: %', sqlerrm;
  end;

  select id into v_req from advocate_requests
   where client_id = 'f6e70000-0000-0000-0000-0000000000c1'
     and status = 'pending' limit 1;
  if v_req is not null then
    begin
      update advocate_requests set status = 'accepted' where id = v_req;
      raise exception 'CAR-42b FAILED: direct update succeeded';
    exception
      when insufficient_privilege then null;
      when others then
        if sqlerrm like 'CAR-%' then raise; end if;
        raise exception 'CAR-42b FAILED: unexpected error: %', sqlerrm;
    end;
    begin
      delete from advocate_requests where id = v_req;
      raise exception 'CAR-42c FAILED: direct delete succeeded';
    exception
      when insufficient_privilege then null;
      when others then
        if sqlerrm like 'CAR-%' then raise; end if;
        raise exception 'CAR-42c FAILED: unexpected error: %', sqlerrm;
    end;
  end if;
end $$;

-- CAR-43: admin sees requests (is_admin branch of the SELECT policy)
select set_config('request.jwt.claims', json_build_object('sub', 'f6e70000-0000-0000-0000-0000000000d1', 'role', 'authenticated')::text, true);
do $$
declare n int;
begin
  select count(*) into n from advocate_requests;
  if n = 0 then
    raise exception 'CAR-43 FAILED: admin sees zero advocate_requests';
  end if;
end $$;

-- CAR-44: anon cannot execute the RPCs (grants revoked)
reset role;
set role anon;
do $$
begin
  begin
    perform request_advocate(
      'f6e70000-0000-0000-0000-0000000000e1',
      'f6e70000-0000-0000-0000-0000000000b1');
    raise exception 'CAR-44 FAILED: anon executed request_advocate';
  exception
    when insufficient_privilege then null;
    when others then
      if sqlerrm like 'CAR-%' then raise; end if;
      raise exception 'CAR-44 FAILED: unexpected error: %', sqlerrm;
  end;
end $$;

-- =====================================================================
-- CAR-45..49: list_advocate_incoming_requests preview
-- (migration 20261225000003_advocate_incoming_requests_preview.sql)
-- =====================================================================

-- Setup (CLIENT_A): dedicated case + request to ADV1; competing pair on a
-- second case for the redaction test.
reset role;
set role authenticated;
select set_config('request.jwt.claims', json_build_object('sub', 'f6e70000-0000-0000-0000-0000000000c1', 'role', 'authenticated')::text, true);
do $$
declare v_case_a uuid; v_case_b uuid;
begin
  v_case_a := (create_client_case('bail', 'CAR-45-MARK', 'Dhaka', 'Dhaka CMM Court 1', 'কারের বিবরণ')).id;
  perform request_advocate(v_case_a, 'f6e70000-0000-0000-0000-0000000000b1', 'অনুরোধ বার্তা');
  v_case_b := (create_client_case('criminal', 'CAR-47-CASE', 'Dhaka', 'Dhaka CMM Court 1', 'গোপন বিবরণ')).id;
  perform request_advocate(v_case_b, 'f6e70000-0000-0000-0000-0000000000b5');
  perform request_advocate(v_case_b, 'f6e70000-0000-0000-0000-0000000000b6');
end $$;

reset role;
select set_config('car.case45',
  (select id::text from cases where case_number = 'CAR-45-MARK'), true);
select set_config('car.req45',
  (select r.id::text from advocate_requests r
     join cases c on c.id = r.case_id
    where c.case_number = 'CAR-45-MARK'
      and r.advocate_id = 'f6e70000-0000-0000-0000-0000000000b1'), true);
select set_config('car.req47a',
  (select r.id::text from advocate_requests r
     join cases c on c.id = r.case_id
    where c.case_number = 'CAR-47-CASE'
      and r.advocate_id = 'f6e70000-0000-0000-0000-0000000000b5'
      and r.status = 'pending'), true);
select set_config('car.req47b',
  (select r.id::text from advocate_requests r
     join cases c on c.id = r.case_id
    where c.case_number = 'CAR-47-CASE'
      and r.advocate_id = 'f6e70000-0000-0000-0000-0000000000b6'
      and r.status = 'pending'), true);

-- CAR-45: requested advocate sees the full safe preview while pending
set role authenticated;
select set_config('request.jwt.claims', json_build_object('sub', 'f6e70000-0000-0000-0000-0000000000b1', 'role', 'authenticated')::text, true);
do $$
declare v_rows int; v_rec record;
begin
  select count(*) into v_rows
    from list_advocate_incoming_requests() r
   where r.id = current_setting('car.req45', true)::uuid;
  if v_rows <> 1 then
    raise exception 'CAR-45 FAILED: pending request not visible to recipient (%)', v_rows;
  end if;
  select * into v_rec
    from list_advocate_incoming_requests() r
   where r.id = current_setting('car.req45', true)::uuid;
  if v_rec.case_number is distinct from 'CAR-45-MARK'
     or v_rec.case_type is distinct from 'bail'
     or v_rec.district is distinct from 'Dhaka'
     or v_rec.court is distinct from 'Dhaka CMM Court 1' then
    raise exception 'CAR-45 FAILED: case preview incomplete (% / % / % / %)',
      v_rec.case_number, v_rec.case_type, v_rec.district, v_rec.court;
  end if;
  if v_rec.case_description is distinct from 'কারের বিবরণ' then
    raise exception 'CAR-45 FAILED: description missing (%)', v_rec.case_description;
  end if;
  if v_rec.client_name is distinct from 'CAR Client A' then
    raise exception 'CAR-45 FAILED: client name missing (%)', v_rec.client_name;
  end if;
  if v_rec.message is distinct from 'অনুরোধ বার্তা' then
    raise exception 'CAR-45 FAILED: message missing (%)', v_rec.message;
  end if;
  if v_rec.status <> 'pending'::advocate_request_state then
    raise exception 'CAR-45 FAILED: status wrong (%)', v_rec.status;
  end if;
  if v_rec.client_id <> 'f6e70000-0000-0000-0000-0000000000c1'
     or v_rec.advocate_id <> 'f6e70000-0000-0000-0000-0000000000b1' then
    raise exception 'CAR-45 FAILED: party ids wrong';
  end if;
end $$;

-- CAR-46: isolation — other advocates see 0 rows; the client sees 0 rows
select set_config('request.jwt.claims', json_build_object('sub', 'f6e70000-0000-0000-0000-0000000000b4', 'role', 'authenticated')::text, true);
do $$
declare n int;
begin
  select count(*) into n from list_advocate_incoming_requests() r
   where r.case_id = current_setting('car.case45', true)::uuid;
  if n <> 0 then
    raise exception 'CAR-46 FAILED: ADV4 sees % rows of another advocate''s request', n;
  end if;
end $$;

select set_config('request.jwt.claims', json_build_object('sub', 'f6e70000-0000-0000-0000-0000000000c1', 'role', 'authenticated')::text, true);
do $$
declare n int;
begin
  select count(*) into n from list_advocate_incoming_requests();
  if n <> 0 then
    raise exception 'CAR-46b FAILED: client sees % incoming rows', n;
  end if;
end $$;

-- CAR-47: winning accept keeps the preview; losing auto-cancel redacts it
select set_config('request.jwt.claims', json_build_object('sub', 'f6e70000-0000-0000-0000-0000000000b5', 'role', 'authenticated')::text, true);
do $$
begin
  perform accept_advocate_request(current_setting('car.req47a', true)::uuid);
end $$;

select set_config('request.jwt.claims', json_build_object('sub', 'f6e70000-0000-0000-0000-0000000000b6', 'role', 'authenticated')::text, true);
do $$
declare v_rows int; v_rec record;
begin
  select count(*) into v_rows
    from list_advocate_incoming_requests(p_status := 'cancelled') r
   where r.id = current_setting('car.req47b', true)::uuid;
  if v_rows <> 1 then
    raise exception 'CAR-47 FAILED: losing request not listed (%)', v_rows;
  end if;
  select * into v_rec
    from list_advocate_incoming_requests(p_status := 'cancelled') r
   where r.id = current_setting('car.req47b', true)::uuid;
  if v_rec.case_number is not null or v_rec.case_description is not null then
    raise exception 'CAR-47 FAILED: lost-race preview not redacted (% / %)',
      v_rec.case_number, v_rec.case_description;
  end if;
  if v_rec.rejection_reason is distinct from 'case_assigned_to_another_advocate' then
    raise exception 'CAR-47 FAILED: rejection reason wrong (%)', v_rec.rejection_reason;
  end if;
end $$;

select set_config('request.jwt.claims', json_build_object('sub', 'f6e70000-0000-0000-0000-0000000000b5', 'role', 'authenticated')::text, true);
do $$
declare v_rec record;
begin
  select * into v_rec
    from list_advocate_incoming_requests(p_status := 'accepted') r
   where r.id = current_setting('car.req47a', true)::uuid;
  if v_rec.case_number is distinct from 'CAR-47-CASE' then
    raise exception 'CAR-47b FAILED: winner lost case_number (%)', v_rec.case_number;
  end if;
  if v_rec.case_description is distinct from 'গোপন বিবরণ' then
    raise exception 'CAR-47b FAILED: winner lost description (%)', v_rec.case_description;
  end if;
end $$;

-- CAR-48: anon cannot execute the preview RPC (grants revoked)
reset role;
set role anon;
do $$
begin
  begin
    perform list_advocate_incoming_requests();
    raise exception 'CAR-48 FAILED: anon executed list_advocate_incoming_requests';
  exception
    when insufficient_privilege then null;
    when others then
      if sqlerrm like 'CAR-%' then raise; end if;
      raise exception 'CAR-48 FAILED: unexpected error: %', sqlerrm;
  end;
end $$;

-- CAR-49: invalid status rejected; p_limit clamped to >= 1
reset role;
set role authenticated;
select set_config('request.jwt.claims', json_build_object('sub', 'f6e70000-0000-0000-0000-0000000000b1', 'role', 'authenticated')::text, true);
do $$
declare n int;
begin
  begin
    perform list_advocate_incoming_requests(p_status := 'bogus');
    raise exception 'CAR-49 FAILED: invalid status accepted';
  exception
    when others then
      if sqlerrm like 'CAR-%' then raise; end if;
      if sqlerrm like '%invalid_filter%' then null;
      else raise exception 'CAR-49 FAILED: unexpected error: %', sqlerrm;
      end if;
  end;
  select count(*) into n from list_advocate_incoming_requests(p_limit := 0);
  if n <> 1 then
    raise exception 'CAR-49b FAILED: p_limit=0 not clamped to 1 (% rows)', n;
  end if;
end $$;

reset role;
rollback;

select '*** ALL CLIENT ADVOCATE REQUEST TESTS PASSED ***' as result;