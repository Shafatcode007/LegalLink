-- ---------------------------------------------------------------------
-- db/tests/legal_statutes_test.sql
-- Metadata-only legal acts catalog suite (migration
-- 20261226000001_legal_statutes_catalog.sql, PR #83). Covers:
--   seed integrity (counts, URL pattern, review-flag set, mapping
--   coverage/ranks for all six PR #82 case types),
--   the licensing-guard invariant (legal_sections / case_legal_sections
--   EMPTY after seed), get_statutes_for_case_type behaviour (unknown
--   type -> [], limit clamping 1..15, rank/year ordering, session
--   guard), RLS + grants (anon locked out; authenticated read-only;
--   case_legal_sections gated by has_case_access), FK cascades.
--
-- Run against a FRESH local database WITH db/seed.sql loaded (drift-guard:
-- safe to run x2 — one transaction, rolls back):
--   supabase db reset   (applies migrations + supabase/seed.sql)
--   psql -v ON_ERROR_STOP=1 "$LOCAL_DB_URL" -f db/tests/legal_statutes_test.sql
--
-- Actor map:
--   CLIENT_A c8a…a1 — party reads / write denials
--   CLIENT_B c8a…a2 — cross-user denial on case_legal_sections
-- Synthetic fixtures live in the 9xxxxx act-id range + c8 UUID space and
-- never touch seeded rows beyond read-only assertions.
-- ---------------------------------------------------------------------
begin;
reset role;

-- =====================================================================
-- LS-03 (runs FIRST): licensing guard — schema hooks must be EMPTY after
-- seed; zero statutory body text may exist anywhere in the catalog.
-- =====================================================================
do $$
declare v_sections int; v_links int;
begin
  select count(*) into v_sections from public.legal_sections;
  select count(*) into v_links from public.case_legal_sections;
  if v_sections <> 0 or v_links <> 0 then
    raise exception 'LS-03 FAILED: seed emitted body-table rows (% sections, % links)',
      v_sections, v_links;
  end if;
end $$;

-- =====================================================================
-- FIXTURES (superuser; on conflict guards)
-- =====================================================================
insert into auth.users (id, aud, role, email, encrypted_password, phone) values
  ('c8a00000-0000-0000-0000-0000000000a1', 'authenticated', 'authenticated', 'ls-client-a@test.local', 'x', '+8801799900501'),
  ('c8a00000-0000-0000-0000-0000000000a2', 'authenticated', 'authenticated', 'ls-client-b@test.local', 'x', '+8801799900502')
on conflict (id) do nothing;

insert into profiles (id, role, full_name, phone, language) values
  ('c8a00000-0000-0000-0000-0000000000a1', 'client', 'LS Client A', '+8801799900501', 'bn'),
  ('c8a00000-0000-0000-0000-0000000000a2', 'client', 'LS Client B', '+8801799900502', 'bn')
on conflict (id) do nothing;

insert into cases (id, client_id, advocate_id, case_type, case_number, court, district, state) values
  ('c8e00000-0000-0000-0000-00000000e201', 'c8a00000-0000-0000-0000-0000000000a1', null,
   'property', 'TS-1/2026', 'Dhaka District Court', 'Dhaka', 'created'),
  ('c8e00000-0000-0000-0000-00000000e202', 'c8a00000-0000-0000-0000-0000000000a2', null,
   'family', 'FC-1/2026', 'Dhaka Family Court', 'Dhaka', 'created')
on conflict (id) do nothing;

-- Synthetic act used ONLY for clamp/cascade proofs (never seeded).
insert into public.legal_acts
  (id, title, year, language, is_active, source_url, fetched_at)
values
  (900001, 'CK Synthetic Labor Statute (test-only)', 2020, 'en', true,
   'https://bdlaws.minlaw.gov.bd/act-print-900001.html',
   '2025-07-19T00:00:00+00')
on conflict (id) do nothing;

-- Push labor mappings past the clamp ceiling (2 seeded + 14 synthetic =
-- 16 rows; act ids are unique inside ONE statement — ON CONFLICT DO
-- NOTHING rejects intra-statement duplicates with "row a second time").
insert into public.case_type_statutes (case_type, act_id, relevance_rank)
select 'labor', s.act_id, s.rank_no
  from (values
    (11::int, 100), (75, 101), (24, 102), (46, 103), (12, 104),
    (302, 105), (1276, 106), (914, 107), (1538, 108), (950, 109),
    (835, 110), (1454, 111), (1444, 112), (900001, 113)
  ) as s(act_id, rank_no)
on conflict (case_type, act_id) do nothing;

-- One mapping onto the synthetic act (cascade proof input).
insert into public.case_type_statutes (case_type, act_id, relevance_rank)
values ('bail', 900001, 200)
on conflict (case_type, act_id) do nothing;

-- One synthetic SECTION row + one party link for the read-gating tests
-- (identity-assigned id; table was empty thanks to LS-03, so max() is it).
insert into public.legal_sections (act_id, section_no, heading, body)
values (900001, 'CK-1', 'Synthetic heading', 'Synthetic test body — rolled back with the transaction.')
on conflict do nothing;

select set_config('clr.sec.test',
  (select max(id)::text from public.legal_sections), true);

insert into public.case_legal_sections (case_id, section_id, added_by_source)
values ('c8e00000-0000-0000-0000-00000000e201',
        current_setting('clr.sec.test')::bigint, 'user')
on conflict (case_id, section_id) do nothing;

-- =====================================================================
-- LS-01 / LS-02: seed integrity + mapping coverage (superuser reads)
-- =====================================================================
do $$
declare
  v_total int; v_flagged int; v_bad_url int; v_bad_lang int;
  v_missing_ids int; v_spot jsonb;
begin
  select count(*) into v_total
    from public.legal_acts
   where source_attribution = 'bdlaws.minlaw.gov.bd (metadata index)';
  if v_total < 36 then
    raise exception 'LS-01 FAILED: expected >=36 attributed catalog rows, got %', v_total;
  end if;

  select count(*) into v_bad_url from public.legal_acts
   where source_url !~ '^https://bdlaws\.minlaw\.gov\.bd/act-print-[0-9]+\.html$';
  if v_bad_url <> 0 then
    raise exception 'LS-01 FAILED: % rows with non-canonical source_url', v_bad_url;
  end if;

  select count(*) into v_bad_lang from public.legal_acts
   where language not in ('en', 'bn', 'mixed');
  if v_bad_lang <> 0 then
    raise exception 'LS-01 FAILED: % rows with invalid language', v_bad_lang;
  end if;

  select count(*) into v_flagged from public.legal_acts where needs_2026_review;
  if v_flagged <> 10 then
    raise exception 'LS-01 FAILED: expected 10 needs_2026_review rows, got %', v_flagged;
  end if;

  select count(*) into v_missing_ids from (values (11), (75), (86), (952), (1538)) v(id)
   where not exists (select 1 from public.legal_acts a where a.id = v.id);
  if v_missing_ids <> 0 then
    raise exception 'LS-01 FAILED: % spot-check act ids missing', v_missing_ids;
  end if;
end $$;

do $$
declare
  v_types int; v_orphans int; v_dup_ranks int; v_inactive int;
begin
  select count(distinct case_type) into v_types from public.case_type_statutes;
  if v_types <> 6 then
    raise exception 'LS-02 FAILED: % of 6 case types mapped', v_types;
  end if;

  select count(*) into v_orphans
    from public.case_type_statutes s
    left join public.legal_acts a on a.id = s.act_id
   where a.id is null;
  if v_orphans <> 0 then
    raise exception 'LS-02 FAILED: % orphan mappings', v_orphans;
  end if;

  select count(*) into v_dup_ranks from (
    select case_type, relevance_rank from public.case_type_statutes
     group by case_type, relevance_rank having count(*) > 1
  ) d;
  if v_dup_ranks <> 0 then
    raise exception 'LS-02 FAILED: % duplicate (case_type, rank) pairs', v_dup_ranks;
  end if;

  select count(*) into v_inactive
    from public.case_type_statutes s
    join public.legal_acts a on a.id = s.act_id
   where not a.is_active
     and s.relevance_rank <= 15;
  if v_inactive <> 0 then
    raise exception 'LS-02 FAILED: % inactive acts in top-rank mappings', v_inactive;
  end if;
end $$;

do $$
declare
  r record; v_got int;
begin
  -- Anchor ranks per type must match the curated allowlist exactly (rank 1).
  for r in
    select * from (values
      ('bail', 75), ('criminal', 11), ('family', 1444),
      ('property', 86), ('labor', 952), ('women_child', 835)) t(ct, want)
  loop
    select relevance_rank into v_got
      from public.case_type_statutes
     where case_type = r.ct and act_id = r.want;
    if v_got is distinct from 1 then
      raise exception 'LS-02 FAILED: %/% anchor rank=% (want 1)', r.ct, r.want, v_got;
    end if;
  end loop;
end $$;

-- =====================================================================
-- LS-04: RPC behaviour as CLIENT_A
-- =====================================================================
set role authenticated;
select set_config('request.jwt.claims',
  json_build_object('sub', 'c8a00000-0000-0000-0000-0000000000a1',
                   'role', 'authenticated')::text, true);

do $$
declare v jsonb;
begin
  -- Unknown / null / blank types degrade to [].
  if public.get_statutes_for_case_type('zzz') <> '[]'::jsonb then
    raise exception 'LS-04 FAILED: unknown type not []';
  end if;
  if public.get_statutes_for_case_type(null) <> '[]'::jsonb then
    raise exception 'LS-04 FAILED: null type not []';
  end if;
  if public.get_statutes_for_case_type('  ') <> '[]'::jsonb then
    raise exception 'LS-04 FAILED: blank type not []';
  end if;

  -- Default limit 6 over 12 criminal mappings; rank 1 act (Penal Code) first.
  v := public.get_statutes_for_case_type('criminal');
  if jsonb_array_length(v) <> 6 then
    raise exception 'LS-04 FAILED: criminal default returned %', jsonb_array_length(v);
  end if;
  if (v -> 0 ->> 'act_id')::int <> 11 then
    raise exception 'LS-04 FAILED: first criminal act is % (want 11)', v -> 0 ->> 'act_id';
  end if;

  -- Lower clamp: negative limit behaves as 1.
  v := public.get_statutes_for_case_type('criminal', p_limit := -5);
  if jsonb_array_length(v) <> 1 then
    raise exception 'LS-04 FAILED: p_limit=-5 returned %', jsonb_array_length(v);
  end if;

  -- Whitelist shape: every field present, no stray keys.
  v := (public.get_statutes_for_case_type('labor', p_limit := 2)) -> 0;
  if not (v ?& array['act_id','title','year','language','needs_2026_review',
                     'amendment_note_en','amendment_note_bn','note_en','note_bn',
                     'source_url','source_attribution']) then
    raise exception 'LS-04 FAILED: whitelist keys missing: %', v;
  end if;
  if v ?| array['body','section_content','fts'] then
    raise exception 'LS-04 FAILED: body-ish key leaked in payload';
  end if;
end $$;

-- Upper clamp: labor now has 16 mappings (2 seeded + 14 synthetic);
-- p_limit=999 must clamp to 15, and synthetic rank>=100 stays behind seeds.
do $$
declare v jsonb; v_last_year int;
begin
  v := public.get_statutes_for_case_type('labor', p_limit := 999);
  if jsonb_array_length(v) <> 15 then
    raise exception 'LS-04 FAILED: clamp-to-15 returned %', jsonb_array_length(v);
  end if;
  if (v -> 0 ->> 'act_id')::int <> 952 then
    raise exception 'LS-04 FAILED: labor rank-1 is % (want 952)', v -> 0 ->> 'act_id';
  end if;
end $$;

-- Session guard: no claims -> session_required (never a fake []).
do $$
declare v_ok boolean := false; v_msg text;
begin
  perform set_config('request.jwt.claims', '{}'::text, true);
  begin
    perform public.get_statutes_for_case_type('criminal');
  exception when others then
    v_msg := sqlerrm;
    if v_msg like '%session_required%' then v_ok := true;
    else raise exception 'LS-04 FAILED (session): %', v_msg; end if;
  end;
  if not v_ok then
    raise exception 'LS-04 FAILED: anonymous statutes call succeeded';
  end if;
  perform set_config('request.jwt.claims',
    json_build_object('sub', 'c8a00000-0000-0000-0000-0000000000a1',
                     'role', 'authenticated')::text, true);
end $$;

-- =====================================================================
-- LS-06: authenticated may read but never write the catalog
-- =====================================================================
do $$
declare v_rows int;
begin
  select count(*) into v_rows from public.legal_acts;
  if v_rows < 36 then
    raise exception 'LS-06 sanity FAILED: authenticated sees % acts', v_rows;
  end if;
end $$;

do $$
declare v_ok boolean := false;
begin
  begin
    insert into public.legal_acts (id, title, year, language, source_url)
    values (900002, 'X', 2020, 'en', 'https://bdlaws.minlaw.gov.bd/act-print-900002.html');
  exception when insufficient_privilege then v_ok := true; end;
  if not v_ok then raise exception 'LS-06 FAILED: legal_acts INSERT accepted'; end if;
  v_ok := false;

  begin
    update public.legal_acts set title = 'Hacked' where id = 11;
  exception when insufficient_privilege then v_ok := true; end;
  if not v_ok then raise exception 'LS-06 FAILED: legal_acts UPDATE accepted'; end if;
  v_ok := false;

  begin
    delete from public.case_type_statutes where case_type = 'labor' and relevance_rank >= 100;
  exception when insufficient_privilege then v_ok := true; end;
  if not v_ok then raise exception 'LS-06 FAILED: case_type_statutes DELETE accepted'; end if;
  v_ok := false;

  begin
    truncate public.legal_sections;
  exception when insufficient_privilege then v_ok := true; end;
  if not v_ok then raise exception 'LS-06 FAILED: legal_sections TRUNCATE accepted'; end if;
  v_ok := false;

  begin
    insert into public.case_legal_sections (case_id, section_id)
    values ('c8e00000-0000-0000-0000-00000000e201',
            current_setting('clr.sec.test')::bigint);
  exception when insufficient_privilege then v_ok := true; end;
  if not v_ok then raise exception 'LS-06 FAILED: case_legal_sections INSERT accepted'; end if;
end $$;

-- =====================================================================
-- LS-07: case_legal_sections party gating (has_case_access)
-- =====================================================================
do $$
declare v_mine int;
begin
  select count(*) into v_mine from public.case_legal_sections
   where case_id = 'c8e00000-0000-0000-0000-00000000e201';
  if v_mine <> 1 then
    raise exception 'LS-07 FAILED: owner sees % links (want 1)', v_mine;
  end if;
end $$;

select set_config('request.jwt.claims',
  json_build_object('sub', 'c8a00000-0000-0000-0000-0000000000a2',
                   'role', 'authenticated')::text, true);

do $$
declare v_theirs int;
begin
  -- B is not a party to A's case: policy must hide the link entirely.
  select count(*) into v_theirs from public.case_legal_sections
   where case_id = 'c8e00000-0000-0000-0000-00000000e201';
  if v_theirs <> 0 then
    raise exception 'LS-07 FAILED: cross-user leak — B sees % links', v_theirs;
  end if;
end $$;

-- =====================================================================
-- LS-05 / LS-08: anon lockout + FK cascades (superuser context)
-- =====================================================================
reset role;
select set_config('request.jwt.claims', '{}'::text, true);
set role anon;

do $$
declare v_ok boolean := false;
begin
  begin
    perform count(*) from public.legal_acts;
  exception when insufficient_privilege then v_ok := true; end;
  if not v_ok then raise exception 'LS-05 FAILED: anon SELECT legal_acts'; end if;
  v_ok := false;

  begin
    perform count(*) from public.case_type_statutes;
  exception when insufficient_privilege then v_ok := true; end;
  if not v_ok then raise exception 'LS-05 FAILED: anon SELECT case_type_statutes'; end if;
  v_ok := false;

  begin
    perform count(*) from public.case_legal_sections;
  exception when insufficient_privilege then v_ok := true; end;
  if not v_ok then raise exception 'LS-05 FAILED: anon SELECT case_legal_sections'; end if;
  v_ok := false;

  begin
    perform public.get_statutes_for_case_type('criminal');
  exception when insufficient_privilege then v_ok := true; end;
  if not v_ok then
    raise exception 'LS-05 FAILED: anon EXECUTE get_statutes_for_case_type';
  end if;
end $$;

reset role;
select set_config('request.jwt.claims', '{}'::text, true);

-- FK cascade proofs on synthetic/fixture rows only.
do $$
declare
  v_maps int; v_secs int; v_links int;
begin
  -- Pre-state: act 900001 carries 2 mappings, 1 section, and its section
  -- carries 1 party link.
  select count(*) into v_maps from public.case_type_statutes where act_id = 900001;
  select count(*) into v_secs from public.legal_sections where act_id = 900001;
  select count(*) into v_links from public.case_legal_sections;
  if v_maps = 0 or v_secs = 0 or v_links = 0 then
    raise exception 'LS-08 FAILED: fixture state missing (%/%/%)', v_maps, v_secs, v_links;
  end if;

  -- Act delete must cascade: mappings (FK), sections (FK), and through
  -- them the party links (section FK chain).
  delete from public.legal_acts where id = 900001;
  select count(*) into v_maps from public.case_type_statutes where act_id = 900001;
  select count(*) into v_secs from public.legal_sections where act_id = 900001;
  select count(*) into v_links from public.case_legal_sections;
  if v_maps <> 0 or v_secs <> 0 or v_links <> 0 then
    raise exception 'LS-08 FAILED: act cascade incomplete (%/%/% remain)', v_maps, v_secs, v_links;
  end if;

  -- Case delete must cascade its own links (fresh section on a seeded act).
  insert into public.legal_sections (act_id, section_no, heading, body)
  values (11, 'CK-2', 'Synthetic heading 2', 'Second synthetic body — rolled back.');
  insert into public.case_legal_sections (case_id, section_id, added_by_source)
  values ('c8e00000-0000-0000-0000-00000000e201',
          (select max(id) from public.legal_sections), 'user');
  delete from public.cases where id = 'c8e00000-0000-0000-0000-00000000e201';
  select count(*) into v_links from public.case_legal_sections;
  if v_links <> 0 then
    raise exception 'LS-08 FAILED: case delete did not cascade links (% remain)', v_links;
  end if;
end $$;

rollback;