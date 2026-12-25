-- ---------------------------------------------------------------------
-- db/tests/case_lookup_test.sql
-- Case Number Lookup (/cases/lookup) suite. Covers migration
-- 20261225000004_public_case_lookup.sql:
--   normalize_case_number rules (Bangla digits, whitespace, separators,
--   casing, NULL, SQL-injection inertness), lookup_case_by_number tiers
--   1-3 (own case / public snapshot / not_found + suggestion hints),
--   the anti-enumeration invariant, BVA on input length, optional
--   district/court filters, the 10-record cap,
--   create_client_case_from_record atomic linking, and RLS/grants
--   (anon locked out; authenticated read-only on public_case_records).
--
-- Run against a FRESH local database WITH db/seed.sql loaded (drift-guard:
-- safe to run x2 — everything lives in one transaction that rolls back):
--   supabase db reset
--   psql -v ON_ERROR_STOP=1 "$LOCAL_DB_URL" -f db/seed.sql
--   psql -v ON_ERROR_STOP=1 "$LOCAL_DB_URL" -f db/tests/case_lookup_test.sql
--
-- Actor map:
--   CLIENT_A c7a…a1 — owns cases GR-124/2026 + CR-৭৮৯/২০২৬ (Bangla-digit
--                     fixture); Tier 1 + link-RPC actor (CK-07..13, 19-23)
--   CLIENT_B c7a…a2 — cross-client denial probe (CK-14, 15)
-- Record ids a non-superuser must pass to the link RPC are stashed in
-- transaction-local GUCs clr.* while a superuser reads them (same pattern
-- as client_advocate_request_test.sql).
-- ---------------------------------------------------------------------
begin;
reset role;

-- =====================================================================
-- FIXTURES (private UUID space; on conflict guards re-runs)
-- =====================================================================
insert into auth.users (id, aud, role, email, encrypted_password, phone) values
  ('c7a00000-0000-0000-0000-0000000000a1', 'authenticated', 'authenticated', 'ck-client-a@test.local', 'x', '+8801799900401'),
  ('c7a00000-0000-0000-0000-0000000000a2', 'authenticated', 'authenticated', 'ck-client-b@test.local', 'x', '+8801799900402')
on conflict (id) do nothing;

insert into profiles (id, role, full_name, phone, language) values
  ('c7a00000-0000-0000-0000-0000000000a1', 'client', 'CK Client A', '+8801799900401', 'bn'),
  ('c7a00000-0000-0000-0000-0000000000a2', 'client', 'CK Client B', '+8801799900402', 'bn')
on conflict (id) do nothing;

insert into cases (id, client_id, advocate_id, case_type, case_number, court, district, state) values
  ('c7e00000-0000-0000-0000-00000000e101', 'c7a00000-0000-0000-0000-0000000000a1', null,
   'bail', 'GR-124/2026', 'Dhaka CMM Court 1', 'Dhaka', 'created'),
  ('c7e00000-0000-0000-0000-00000000e102', 'c7a00000-0000-0000-0000-0000000000a1', null,
   'criminal', 'CR-৭৮৯/২০২৬', 'Dhaka CMM Court 2', 'Dhaka', 'created'),
  ('c7e00000-0000-0000-0000-00000000e103', 'c7a00000-0000-0000-0000-0000000000a2', null,
   'family', 'FC-99/2025', 'Chattogram Family Court', 'Chattogram', 'created')
on conflict (id) do nothing;

-- Stash seeded demo record ids for the link-RPC tests while superuser.
select set_config('clr.rec.bail',
  (select id::text from public.public_case_records
    where case_number = 'BB-2201/2026' and is_demo_seed), true);

-- =====================================================================
-- CK-01..06: normalize_case_number (pure rules, superuser context)
-- =====================================================================
do $$
declare v text;
begin
  -- CK-01: NULL / empty / whitespace-only.
  if public.normalize_case_number(null) is not null then
    raise exception 'CK-01 FAILED: null input must yield null';
  end if;
  if coalesce(public.normalize_case_number(''), '<null>') <> '' then
    raise exception 'CK-01 FAILED: empty input must yield empty string';
  end if;
  if coalesce(public.normalize_case_number('   '), '<null>') <> '' then
    raise exception 'CK-01 FAILED: whitespace-only input must yield empty string';
  end if;

  -- CK-02: Bangla digit translation.
  v := public.normalize_case_number('১২৩');
  if v <> '123' then
    raise exception 'CK-02 FAILED: got %', v;
  end if;

  -- CK-03: documented worked example — trim, collapse, strip around /,
  --        Bangla digits, uppercase. Spaces between letters and digits
  --        survive as ONE space unless adjacent to - or /.
  v := public.normalize_case_number('  gr  ১২৪ / ২০২৬ ');
  if v <> 'GR 124/2026' then
    raise exception 'CK-03 FAILED: got %', v;
  end if;

  -- CK-04: separators around - and / are glued; casing normalized.
  if public.normalize_case_number('gr - 124 / 2026') <> 'GR-124/2026' then
    raise exception 'CK-04 FAILED: got %',
      public.normalize_case_number('gr - 124 / 2026');
  end if;
  if public.normalize_case_number('Gr/2026') <> 'GR/2026' then
    raise exception 'CK-04 FAILED: got %', public.normalize_case_number('Gr/2026');
  end if;

  -- CK-05: idempotent (norm ∘ norm = norm).
  v := public.normalize_case_number(public.normalize_case_number('  cr ৭ / ২০২৬ '));
  if v <> 'CR 7/2026' then
    raise exception 'CK-05 FAILED: got %', v;
  end if;

  -- CK-06: injection text stays inert data (parameterized callers never
  --        interpolate; the normalizer merely uppercases what it is given).
  v := public.normalize_case_number(''' OR 1=1 --');
  if v <> ''' OR 1=1--' then
    raise exception 'CK-06 FAILED: got %', v;
  end if;
end $$;

-- =====================================================================
-- CK-16, CK-17: seeded demo snapshots exist, complete, zero-PII shape
-- =====================================================================
do $$
declare
  v_count int;
  v_types text[];
  v_bad_source int;
begin
  select count(*) into v_count
    from public.public_case_records
   where is_demo_seed
     and source_name = 'Demo Public Cause-List Snapshot';
  if v_count <> 6 then
    raise exception 'CK-17 FAILED: expected 6 demo snapshots, got %', v_count;
  end if;

  select array_agg(distinct case_type order by case_type) into v_types
    from public.public_case_records
   where is_demo_seed;
  if v_types <> array['bail','criminal','family','labor','property','women_child'] then
    raise exception 'CK-17 FAILED: case types %', v_types;
  end if;

  select count(*) into v_bad_source
    from public.public_case_records
   where is_demo_seed and source_name <> 'Demo Public Cause-List Snapshot';
  if v_bad_source <> 0 then
    raise exception 'CK-17 FAILED: % demo rows carry a foreign source_name',
      v_bad_source;
  end if;

  -- case_number_norm must equal the normalization of case_number for every
  -- seeded row (seed stores literals; the RPC matches on norm equality).
  if exists (
    select 1 from public.public_case_records r
     where r.is_demo_seed
       and r.case_number_norm <> public.normalize_case_number(r.case_number)
  ) then
    raise exception 'CK-17 FAILED: seeded case_number_norm mismatch';
  end if;
end $$;

-- Cap-fixture: 11 rows sharing one norm (proves the RPC's limit 10).
-- Marked is_demo_seed = false + distinct source so CK-16/17 stay untouched.
insert into public.public_case_records (id, case_number, case_number_norm,
                                        case_type, court, district,
                                        status_label_bn, status_label_en,
                                        source_name, is_demo_seed)
select ('c7f00000-0000-0000-0000-00000000' || lpad(g::text, 4, '0'))::uuid,
       'CAP-1/2026', 'CAP-1/2026', 'criminal', 'Dhaka CMM Court 1', 'Dhaka',
       'সিনথেটিক', 'Synthetic', 'CK-CAP-FIXTURE', false
  from generate_series(1, 11) g
on conflict (id) do nothing;

-- =====================================================================
-- CLIENT_A context (Tier 1, BVA, filters, suggestions, link RPC)
-- =====================================================================
set role authenticated;
select set_config('request.jwt.claims',
  json_build_object('sub', 'c7a00000-0000-0000-0000-0000000000a1',
                   'role', 'authenticated')::text, true);

-- CK-07: BVA low — '', ' ', single char rejected with invalid_case_number.
do $$
declare v_ok boolean := false; v_input text; v_msg text;
begin
  foreach v_input in array array['', ' ', 'a'] loop
    v_ok := false;
    begin
      perform public.lookup_case_by_number(v_input);
    exception when others then
      v_msg := sqlerrm;
      if v_msg like '%invalid_case_number%' then
        v_ok := true;
      else
        raise exception 'CK-07 FAILED for [%]: %', v_input, v_msg;
      end if;
    end;
    if not v_ok then
      raise exception 'CK-07 FAILED: [%] was accepted', v_input;
    end if;
  end loop;
end $$;

-- CK-08/09: BVA high — 2 chars valid; 80 valid; 81 rejected.
do $$
declare v_ms text; v_ok boolean := false; v_msg text;
begin
  select (public.lookup_case_by_number('AB')) ->> 'match_source' into v_ms;
  if v_ms <> 'not_found' then
    raise exception 'CK-08 FAILED: 2-char input gave %', v_ms;
  end if;

  select (public.lookup_case_by_number('A' || repeat('B', 79))) ->> 'match_source'
    into v_ms;
  if v_ms <> 'not_found' then
    raise exception 'CK-09 FAILED: 80-char input gave %', v_ms;
  end if;

  begin
    perform public.lookup_case_by_number(repeat('C', 81));
  exception when others then
    v_msg := sqlerrm;
    if v_msg like '%invalid_case_number%' then
      v_ok := true;
    else
      raise exception 'CK-09 FAILED: 81-char gave %', v_msg;
    end if;
  end;
  if not v_ok then
    raise exception 'CK-09 FAILED: 81-char input was accepted';
  end if;
end $$;

-- CK-10: Tier 1 — own case found by exact + normalized input.
do $$
declare v jsonb;
begin
  v := public.lookup_case_by_number('GR-124/2026');
  if v ->> 'match_source' <> 'own_case'
     or v ->> 'own_case_id' <> 'c7e00000-0000-0000-0000-00000000e101'
     or v ->> 'normalized_case_number' <> 'GR-124/2026'
     or v ->> 'own_case_state' <> 'created' then
    raise exception 'CK-10 FAILED: %', v;
  end if;
  -- Whitespace/lowercase/casing variants resolve to the same own case.
  -- NOTE: per the documented rule a plain space between letters and digits
  -- survives ('gr 124/2026' -> 'GR 124/2026'); only trim, collapse, casing
  -- and separator gluing are normalized here.
  v := public.lookup_case_by_number(' gr-124/2026 ');
  if v ->> 'match_source' <> 'own_case' then
    raise exception 'CK-10 FAILED (variant): %', v;
  end if;
  v := public.lookup_case_by_number('Gr - 124 / 2026');
  if v ->> 'match_source' <> 'own_case' then
    raise exception 'CK-10 FAILED (separator variant): %', v;
  end if;
end $$;

-- CK-11: Bangla-digit fixtures — stored Bangla number found via Western
--        input AND via the stored Bangla form itself.
do $$
declare v jsonb;
begin
  v := public.lookup_case_by_number('cr-789/2026');
  if v ->> 'match_source' <> 'own_case'
     or v ->> 'own_case_id' <> 'c7e00000-0000-0000-0000-00000000e102' then
    raise exception 'CK-11 FAILED: %', v;
  end if;
  v := public.lookup_case_by_number('CR-৭৮৯/২০২৬');
  if v ->> 'match_source' <> 'own_case' then
    raise exception 'CK-11 FAILED (bangla input): %', v;
  end if;
end $$;

-- CK-12/13: optional district/court filters narrow correctly and are
--           case-insensitive; a wrong filter must NOT fake a match.
do $$
declare v jsonb;
begin
  v := public.lookup_case_by_number('GR-124/2026', p_district := 'Dhaka');
  if v ->> 'match_source' <> 'own_case' then
    raise exception 'CK-12 FAILED: %', v;
  end if;
  v := public.lookup_case_by_number('GR-124/2026', p_district := 'dhaka');
  if v ->> 'match_source' <> 'own_case' then
    raise exception 'CK-12 FAILED (case-insensitive): %', v;
  end if;
  v := public.lookup_case_by_number('GR-124/2026', p_district := 'Chattogram');
  if v ->> 'match_source' <> 'not_found' then
    raise exception 'CK-12 FAILED (wrong district): %', v;
  end if;
  v := public.lookup_case_by_number('GR-124/2026', p_court := 'dhaka cmm court 1');
  if v ->> 'match_source' <> 'own_case' then
    raise exception 'CK-13 FAILED: %', v;
  end if;
  v := public.lookup_case_by_number('GR-124/2026', p_court := 'Wrong Court');
  if v ->> 'match_source' <> 'not_found' then
    raise exception 'CK-13 FAILED (wrong court): %', v;
  end if;
end $$;

-- CK-16: tier-2 payload is an explicit non-PII whitelist — all six seeded
--        snapshots resolve as public_record with is_demo_seed = true and
--        no forbidden keys on any returned record.
do $$
declare
  inp text; v jsonb; rec jsonb;
begin
  foreach inp in array array[
    'BB-2201/2026', 'CR-455/2026', 'FC-77/2025',
    'TS-88/2025', 'LC-12/2026', 'NARI-5/2026'] loop
    v := public.lookup_case_by_number(inp);
    if v ->> 'match_source' <> 'public_record' then
      raise exception 'CK-16 FAILED for %: %', inp, v;
    end if;
    if jsonb_array_length(v -> 'public_records') < 1 then
      raise exception 'CK-16 FAILED: % returned no records', inp;
    end if;
    for rec in select jsonb_array_elements(v -> 'public_records') loop
      if (rec ->> 'is_demo_seed')::boolean is not true then
        raise exception 'CK-16 FAILED: % record not flagged demo', inp;
      end if;
      if rec ?| array['client_id', 'phone', 'nid', 'lawyer_notes',
                      'description', 'notes'] then
        raise exception 'CK-16 FAILED: PII key leaked for %', inp;
      end if;
      if not (rec ?& array['id', 'case_number', 'case_type', 'court',
                           'district', 'status_label_bn', 'status_label_en',
                           'source_name', 'synced_at']) then
        raise exception 'CK-16 FAILED: required keys missing for %', inp;
      end if;
    end loop;
  end loop;
end $$;

-- CK-19: public-snapshot result set is capped at 10 records.
do $$
declare v jsonb;
begin
  v := public.lookup_case_by_number('CAP-1/2026');
  if v ->> 'match_source' <> 'public_record' then
    raise exception 'CK-19 FAILED: %', v;
  end if;
  if jsonb_array_length(v -> 'public_records') <> 10 then
    raise exception 'CK-19 FAILED: got % records',
      jsonb_array_length(v -> 'public_records');
  end if;
end $$;

-- CK-20: tier-3 suggestion heuristics (documented prefixes only).
do $$
declare
  inp text; want text; v text;
begin
  foreach inp in array array[
    'ZZ-9/2026', 'GR-1/2026', 'CR-2/2026', 'FC-3/2026',
    'TS-4/2026', 'LC-5/2026', 'NARI-6/2026', 'WC-7/2026'] loop
    want := case inp
      when 'ZZ-9/2026' then null
      when 'GR-1/2026' then 'criminal'
      when 'CR-2/2026' then 'criminal'
      when 'FC-3/2026' then 'family'
      when 'TS-4/2026' then 'property'
      when 'LC-5/2026' then 'labor'
      when 'NARI-6/2026' then 'women_child'
      when 'WC-7/2026' then 'women_child'
    end;
    v := (public.lookup_case_by_number(inp)) ->> 'suggested_case_type';
    if v is distinct from want then
      raise exception 'CK-20 FAILED for %: got %, want %', inp, v, want;
    end if;
  end loop;
end $$;

-- CK-21: create_client_case_from_record links a new own case atomically.
do $$
declare
  v_rec uuid := current_setting('clr.rec.bail')::uuid;
  v_before int; v_after int; v jsonb;
begin
  select count(*) into v_before from cases where client_id = auth.uid();
  v := to_jsonb(public.create_client_case_from_record(v_rec));
  select count(*) into v_after from cases where client_id = auth.uid();
  if v_after <> v_before + 1 then
    raise exception 'CK-21 FAILED: case count % -> %', v_before, v_after;
  end if;
  if not exists (
    select 1 from cases
     where client_id = auth.uid()
       and public_record_id = v_rec
       and case_number = 'BB-2201/2026'
       and case_type = 'bail'
       and advocate_id is null
       and state = 'created'
  ) then
    raise exception 'CK-21 FAILED: linked case missing/wrong (% )', v;
  end if;
end $$;

-- CK-22: unknown public_record_id rejected cleanly.
do $$
declare v_ok boolean := false; v_msg text;
begin
  begin
    perform public.create_client_case_from_record(
      '00000000-0000-0000-0000-000000000000');
  exception when others then
    if sqlerrm like '%public_record_not_found%' then
      v_ok := true;
    else
      raise exception 'CK-22 FAILED: %', sqlerrm;
    end if;
  end;
  if not v_ok then
    raise exception 'CK-22 FAILED: unknown record id was accepted';
  end if;
end $$;

-- CK-23: missing/expired session surfaces as session_required (never as
--        not_found and never as an empty success).
do $$
declare v_ok boolean := false; v_msg text;
begin
  perform set_config('request.jwt.claims', '{}'::text, true);
  begin
    perform public.lookup_case_by_number('GR-124/2026');
  exception when others then
    if sqlerrm like '%session_required%' then v_ok := true;
    else raise exception 'CK-23 FAILED (lookup): %', sqlerrm; end if;
  end;
  if not v_ok then
    raise exception 'CK-23 FAILED: anonymous lookup succeeded';
  end if;
  v_ok := false;
  begin
    perform public.create_client_case_from_record(
      current_setting('clr.rec.bail')::uuid);
  exception when others then
    if sqlerrm like '%session_required%' then v_ok := true;
    else raise exception 'CK-23 FAILED (link): %', sqlerrm; end if;
  end;
  if not v_ok then
    raise exception 'CK-23 FAILED: anonymous link succeeded';
  end if;
  -- Restore CLIENT_A for the remaining grants tests.
  perform set_config('request.jwt.claims',
    json_build_object('sub', 'c7a00000-0000-0000-0000-0000000000a1',
                     'role', 'authenticated')::text, true);
end $$;

-- CK-26: authenticated SELECT on public_case_records is allowed (RLS
--        policy: any signed-in user may read the public snapshot).
do $$
declare v_rows int;
begin
  select count(*) into v_rows from public.public_case_records;
  if v_rows < 6 then
    raise exception 'CK-26 FAILED: authenticated sees only % rows', v_rows;
  end if;
end $$;

-- CK-25: authenticated may never INSERT/UPDATE/DELETE/TRUNCATE
--        public_case_records (all revoked).

do $$
declare v_ok boolean := false;
begin
  begin
    insert into public.public_case_records
      (case_number, case_number_norm, case_type, court, district,
       status_label_bn, status_label_en, source_name)
    values ('X-1/2026', 'X-1/2026', 'criminal', 'Dhaka', 'Dhaka',
            'x', 'x', 'CK-FORBIDDEN');
  exception when insufficient_privilege then
    v_ok := true;
  end;
  if not v_ok then raise exception 'CK-25 FAILED: INSERT accepted'; end if;
  v_ok := false;

  begin
    update public.public_case_records set district = 'Hacked';
  exception when insufficient_privilege then
    v_ok := true;
  end;
  if not v_ok then raise exception 'CK-25 FAILED: UPDATE accepted'; end if;
  v_ok := false;

  begin
    delete from public.public_case_records;
  exception when insufficient_privilege then
    v_ok := true;
  end;
  if not v_ok then raise exception 'CK-25 FAILED: DELETE accepted'; end if;
  v_ok := false;

  begin
    truncate public.public_case_records;
  exception when insufficient_privilege then
    v_ok := true;
  end;
  if not v_ok then
    raise exception 'CK-25 FAILED: TRUNCATE accepted';
  end if;
end $$;

-- =====================================================================
-- CLIENT_B context: anti-enumeration invariant
-- =====================================================================
select set_config('request.jwt.claims',
  json_build_object('sub', 'c7a00000-0000-0000-0000-0000000000a2',
                   'role', 'authenticated')::text, true);

-- CK-14: B probing A's private case number gets the identical not_found
--        payload a nonexistent number would produce.
do $$
declare v jsonb;
begin
  v := public.lookup_case_by_number('GR-124/2026');
  if v ->> 'match_source' <> 'not_found'
     or v -> 'own_case_id' <> 'null'::jsonb
     or jsonb_array_length(v -> 'public_records') <> 0 then
    raise exception 'CK-14 FAILED: %', v;
  end if;
end $$;

-- CK-15: symmetric direction — A cannot see B's private number either.
select set_config('request.jwt.claims',
  json_build_object('sub', 'c7a00000-0000-0000-0000-0000000000a1',
                   'role', 'authenticated')::text, true);
do $$
declare v jsonb;
begin
  v := public.lookup_case_by_number('FC-99/2025');
  if v ->> 'match_source' <> 'not_found' then
    raise exception 'CK-15 FAILED: %', v;
  end if;
end $$;

-- =====================================================================
-- CK-24: anon is fully locked out (no SELECT, no EXECUTE).
-- =====================================================================
select set_config('request.jwt.claims', '{}'::text, true);
set role anon;

do $$
declare v_ok boolean := false;
begin
  begin
    perform count(*) from public.public_case_records;
  exception when insufficient_privilege then
    v_ok := true;
  end;
  if not v_ok then
    raise exception 'CK-24 FAILED: anon can SELECT public_case_records';
  end if;
end $$;

do $$
declare v_ok boolean := false;
begin
  begin
    perform public.lookup_case_by_number('GR-124/2026');
  exception when insufficient_privilege then
    v_ok := true;
  end;
  if not v_ok then
    raise exception 'CK-24 FAILED: anon can EXECUTE lookup_case_by_number';
  end if;
  v_ok := false;
  begin
    perform public.create_client_case_from_record(
      'c7f00000-0000-0000-0000-000000000101');
  exception when insufficient_privilege then
    v_ok := true;
  end;
  if not v_ok then
    raise exception 'CK-24 FAILED: anon can EXECUTE create_client_case_from_record';
  end if;
end $$;

reset role;
rollback;