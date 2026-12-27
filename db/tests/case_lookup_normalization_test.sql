-- db/tests/case_lookup_normalization_test.sql
-- Covers 20261226000013 and seeds/public_case_records_demo_seed.sql.
-- Needs db/seed.sql loaded. Everything rolls back; safe to run twice:
--   psql -v ON_ERROR_STOP=1 "$PG_URL" -f db/tests/case_lookup_normalization_test.sql
begin;
reset role;

-- CN-01: the demo seed heals a partial table, re-runs cleanly, and touches
-- nothing but its own six rows.
create temp table cn_before on commit drop as
  select (select count(*) from auth.users) as users,
         (select count(*) from public.advocates) as advocates,
         (select count(*) from public.cases) as cases,
         (select count(*) from public.payments) as payments;
delete from public.public_case_records
 where id in ('e7000000-0000-0000-0000-000000000102',
              'e7000000-0000-0000-0000-000000000105');
\ir ../seeds/public_case_records_demo_seed.sql
\ir ../seeds/public_case_records_demo_seed.sql
do $$
begin
  if (select count(*) from public.public_case_records) <> 6
     or (select count(*) from public.public_case_records
          where is_demo_seed
            and id between 'e7000000-0000-0000-0000-000000000101'
                       and 'e7000000-0000-0000-0000-000000000106') <> 6 then
    raise exception 'CN-01 FAILED: expected exactly the 6 demo rows';
  end if;
  if not exists (
    select 1 from cn_before
     where users = (select count(*) from auth.users)
       and advocates = (select count(*) from public.advocates)
       and cases = (select count(*) from public.cases)
       and payments = (select count(*) from public.payments)) then
    raise exception 'CN-01 FAILED: seed touched another table';
  end if;
end $$;

-- CN-02: canonical_case_number.
do $$
declare r record; v text;
begin
  for r in select * from (values
    ('সিআর-৪৫৫/২০২৬', 'CR-455/2026'), ('সিআর ৪৫৫/২০২৬', 'CR-455/2026'),
    ('সিআর৪৫৫/২০২৬', 'CR-455/2026'),  ('সি.আর. ৪৫৫/২০২৬', 'CR-455/2026'),
    ('সি আর ৪৫৫ / ২০২৬', 'CR-455/2026'),
    ('CR-455/2026', 'CR-455/2026'),   ('cr 455/2026', 'CR-455/2026'),
    ('CR455/2026', 'CR-455/2026'),    ('C.R. 455/2026', 'CR-455/2026'),
    ('CR-455 / 2026', 'CR-455/2026'), ('CR–455/2026', 'CR-455/2026'),
    ('CR—455/2026', 'CR-455/2026'),   ('CR−455/2026', 'CR-455/2026'),
    (U&'CR\00A0455/2026', 'CR-455/2026'),
    (U&'\200BCR-455/2026', 'CR-455/2026'),
    ('জিআর-১২/২০২৬', 'GR-12/2026'),   ('G.R. 12/2026', 'GR-12/2026'),
    ('বিবি-২২০১/২০২৬', 'BB-2201/2026'), ('B.B. 2201/2026', 'BB-2201/2026'),
    ('এফসি-৭৭/২০২৫', 'FC-77/2025'),   ('টিএস-৮৮/২০২৫', 'TS-88/2025'),
    ('এলসি-১২/২০২৬', 'LC-12/2026'),   ('ডব্লিউসি-৯/২০২৬', 'WC-9/2026'),
    ('নারী-৫/২০২৬', 'NARI-5/2026'),   ('নারী ও শিশু ৫/২০২৬', 'NARI-5/2026'),
    ('NARI5/2026', 'NARI-5/2026'),    ('CR-007/2026', 'CR-007/2026'),
    -- Never guesses a prefix, never rewrites an unknown one.
    ('৪৫৫/২০২৬', '455/2026'),         ('ZZ 9/2026', 'ZZ 9/2026'),
    ('CRX-9/2026', 'CRX-9/2026'),     ('   ', ''), (null, null)
  ) as t(input, want) loop
    v := public.canonical_case_number(r.input);
    if v is distinct from r.want then
      raise exception 'CN-02 FAILED [%]: got %, want %', r.input, v, r.want;
    end if;
    if public.canonical_case_number(v) is distinct from v then
      raise exception 'CN-02 FAILED [%]: not idempotent', r.input;
    end if;
  end loop;
end $$;

-- CN-03: districts. All 64 Bangla names resolve to distinct English names.
do $$
declare
  r record; v text;
  v_bn text[] := string_to_array(
    'বাগেরহাট বান্দরবান বরগুনা বরিশাল ভোলা বগুড়া ব্রাহ্মণবাড়িয়া চাঁদপুর ' ||
    'চাঁপাইনবাবগঞ্জ চট্টগ্রাম চুয়াডাঙ্গা কক্সবাজার কুমিল্লা ঢাকা দিনাজপুর ফরিদপুর ' ||
    'ফেনী গাইবান্ধা গাজীপুর গোপালগঞ্জ হবিগঞ্জ জামালপুর যশোর ঝালকাঠি ' ||
    'ঝিনাইদহ জয়পুরহাট খাগড়াছড়ি খুলনা কিশোরগঞ্জ কুড়িগ্রাম কুষ্টিয়া লক্ষ্মীপুর ' ||
    'লালমনিরহাট মাদারীপুর মাগুরা মানিকগঞ্জ মেহেরপুর মৌলভীবাজার মুন্সিগঞ্জ ময়মনসিংহ ' ||
    'নওগাঁ নড়াইল নারায়ণগঞ্জ নরসিংদী নাটোর নেত্রকোনা নীলফামারী নোয়াখালী ' ||
    'পাবনা পঞ্চগড় পটুয়াখালী পিরোজপুর রাজবাড়ী রাজশাহী রাঙ্গামাটি রংপুর ' ||
    'সাতক্ষীরা শরীয়তপুর শেরপুর সিরাজগঞ্জ সুনামগঞ্জ সিলেট টাঙ্গাইল ঠাকুরগাঁও', ' ');
begin
  if (select count(distinct public.normalize_bd_district(n))
        from unnest(v_bn) n
       where public.normalize_bd_district(n) ~ '^[A-Za-z'' ]+$') <> 64 then
    raise exception 'CN-03 FAILED: unmapped or colliding district';
  end if;
  for r in select * from (values
    (' ঢাকা ', 'Dhaka'), ('dhaka', 'Dhaka'), ('Chittagong', 'Chattogram'),
    ('চট্টগ্রাম', 'Chattogram'), ('Comilla', 'Cumilla'),
    ('cox''s  bazar', 'Cox''s Bazar'),
    -- Precomposed and decomposed YYA.
    (U&'\09AE\09DF\09AE\09A8\09B8\09BF\0982\09B9', 'Mymensingh'),
    (U&'\09AE\09AF\09BC\09AE\09A8\09B8\09BF\0982\09B9', 'Mymensingh'),
    ('Atlantis', 'Atlantis'), ('  ', null), (null, null)
  ) as t(input, want) loop
    v := public.normalize_bd_district(r.input);
    if v is distinct from r.want then
      raise exception 'CN-03 FAILED [%]: got %, want %', r.input, v, r.want;
    end if;
  end loop;
end $$;

-- Fixtures: client A owns two "-321/2026" cases, one "-654/2026" case and one
-- number stored in Bangla; client B privately owns "SC-999/2026".
insert into auth.users (id, aud, role, email, encrypted_password, phone) values
  ('c7b00000-0000-0000-0000-0000000000a1', 'authenticated', 'authenticated',
   'cn-client-a@test.local', 'x', '+8801799900411'),
  ('c7b00000-0000-0000-0000-0000000000a2', 'authenticated', 'authenticated',
   'cn-client-b@test.local', 'x', '+8801799900412');
insert into public.profiles (id, role, full_name, phone, language) values
  ('c7b00000-0000-0000-0000-0000000000a1', 'client', 'CN A', '+8801799900411', 'bn'),
  ('c7b00000-0000-0000-0000-0000000000a2', 'client', 'CN B', '+8801799900412', 'bn')
on conflict (id) do nothing;
insert into public.cases (id, client_id, case_type, case_number, court, district, state) values
  ('c7eb0000-0000-0000-0000-000000000001', 'c7b00000-0000-0000-0000-0000000000a1',
   'criminal', 'GR-321/2026', 'Court 1', 'Dhaka', 'created'),
  ('c7eb0000-0000-0000-0000-000000000002', 'c7b00000-0000-0000-0000-0000000000a1',
   'property', 'TS-321/2026', 'Court 1', 'Sylhet', 'created'),
  ('c7eb0000-0000-0000-0000-000000000003', 'c7b00000-0000-0000-0000-0000000000a1',
   'criminal', 'GR 654/2026', 'Court 1', 'চট্টগ্রাম', 'created'),
  ('c7eb0000-0000-0000-0000-000000000004', 'c7b00000-0000-0000-0000-0000000000a1',
   'criminal', 'জিআর ৭৭৭/২০২৬', 'Court 1', 'Dhaka', 'created'),
  ('c7eb0000-0000-0000-0000-000000000009', 'c7b00000-0000-0000-0000-0000000000a2',
   'criminal', 'SC-999/2026', 'Court 1', 'Dhaka', 'created');

select set_config('request.jwt.claims',
  json_build_object('sub', 'c7b00000-0000-0000-0000-0000000000a1',
                    'role', 'authenticated')::text, true);
set local role authenticated;

-- CN-04: lookup results as client A.
do $$
declare r record; v jsonb; v_got text;
begin
  for r in select * from (values
    ('সিআর-৪৫৫/২০২৬', null, 'public_record', 'CR-455/2026'),
    ('CR 455/2026',    null, 'public_record', 'CR-455/2026'),
    ('CR455/2026',     null, 'public_record', 'CR-455/2026'),
    ('CR-455/2026',  'ঢাকা', 'public_record', 'CR-455/2026'),
    ('CR-455/2026', 'সিলেট', 'not_found',     'criminal'),
    ('বিবি-২২০১/২০২৬',  null, 'public_record', 'BB-2201/2026'),
    ('৪৫৫/২০২৬',       null, 'public_record', 'CR-455/2026'),
    ('৪৫৫/২০২৬',     'ঢাকা', 'public_record', 'CR-455/2026'),
    ('৪৫৫/২০২৬',    'সিলেট', 'not_found',     null),
    ('BB-9999/2026',   null, 'not_found',     'bail'),
    ('বিবি-৯৯৯৯/২০২৬',  null, 'not_found',     'bail'),
    -- Own cases, stored loosely or in Bangla.
    ('654/2026',       null, 'own_case', 'c7eb0000-0000-0000-0000-000000000003'),
    ('GR-654/2026', 'Chittagong', 'own_case', 'c7eb0000-0000-0000-0000-000000000003'),
    ('GR-777/2026',    null, 'own_case', 'c7eb0000-0000-0000-0000-000000000004'),
    -- Two own cases fit: ambiguous until the district settles it.
    ('321/2026',       null, 'not_found', null),
    ('321/2026',    'সিলেট', 'own_case', 'c7eb0000-0000-0000-0000-000000000002')
  ) as t(num, district, source, detail) loop
    v := public.lookup_case_by_number(r.num, r.district);
    v_got := case v ->> 'match_source'
      when 'own_case' then v ->> 'own_case_id'
      when 'public_record' then v #>> '{public_records,0,case_number}'
      else v ->> 'suggested_case_type' end;
    if v ->> 'match_source' <> r.source or v_got is distinct from r.detail then
      raise exception 'CN-04 FAILED [% / %]: %', r.num, r.district, v;
    end if;
  end loop;
end $$;

-- CN-05: another client's private number is indistinguishable from one that
-- does not exist, with or without its prefix.
do $$
begin
  if public.lookup_case_by_number('999/2026') - 'normalized_case_number'
       <> public.lookup_case_by_number('998/2026') - 'normalized_case_number'
     or public.lookup_case_by_number('SC 999/2026') - 'normalized_case_number'
       <> public.lookup_case_by_number('SC 998/2026') - 'normalized_case_number'
     or public.lookup_case_by_number('SC-999/2026') ->> 'match_source'
       <> 'not_found' then
    raise exception 'CN-05 FAILED: private case leaked';
  end if;
end $$;

-- CN-06: a second record with the same tail makes the bare number ambiguous.
reset role;
insert into public.public_case_records (case_number, case_number_norm, case_type,
  court, district, status_label_bn, status_label_en, source_name)
values ('TS-455/2026', 'TS-455/2026', 'property', 'Court 1', 'Dhaka',
        'সিনথেটিক', 'Synthetic', 'CN-FIXTURE');
set local role authenticated;
do $$
declare v jsonb := public.lookup_case_by_number('৪৫৫/২০২৬');
begin
  if v ->> 'match_source' <> 'not_found'
     or v ->> 'suggested_case_type' is not null then
    raise exception 'CN-06 FAILED: guessed %', v;
  end if;
end $$;

-- CN-07: grants, single signatures, and the no-RAG tables stay empty.
reset role;
do $$
declare v_role text; v_fn text;
begin
  foreach v_role in array array['anon', 'authenticated', 'service_role'] loop
    foreach v_fn in array array['public.canonical_case_number(text)',
                                'public.normalize_bd_district(text)'] loop
      if has_function_privilege(v_role, v_fn, 'execute') then
        raise exception 'CN-07 FAILED: % can execute %', v_role, v_fn;
      end if;
    end loop;
  end loop;
  if not has_function_privilege('authenticated',
       'public.lookup_case_by_number(text, text, text)', 'execute')
     or has_function_privilege('service_role',
       'public.lookup_case_by_number(text, text, text)', 'execute') then
    raise exception 'CN-07 FAILED: lookup grants changed';
  end if;
  if (select count(*) from pg_proc
       where pronamespace = 'public'::regnamespace
         and proname in ('normalize_case_number', 'lookup_case_by_number',
                         'create_client_case_from_record')) <> 3 then
    raise exception 'CN-07 FAILED: overload created';
  end if;
  if exists (select 1 from public.legal_sections)
     or exists (select 1 from public.case_legal_sections) then
    raise exception 'CN-07 FAILED: legal section tables must stay empty';
  end if;
end $$;
set local role anon;
do $$
begin
  perform public.lookup_case_by_number('CR-455/2026');
  raise exception 'CN-07 FAILED: anon was allowed';
exception when insufficient_privilege then null;
end $$;

rollback;
