-- db/tests/case_offence_guide_test.sql
-- Covers 20261226000014 and seeds/offence_guide_seed.sql. Everything rolls
-- back; safe to run twice:
--   psql -v ON_ERROR_STOP=1 "$PG_URL" -f db/tests/case_offence_guide_test.sql
begin;
reset role;
\ir ../seeds/offence_guide_seed.sql
\ir ../seeds/offence_guide_seed.sql

-- OG-01: complete guide, every case type covered, no statutory text stored.
do $$
begin
  if (select count(*) from public.offence_guide) <> 46
     or (select count(distinct case_type) from public.offence_guide) <> 6 then
    raise exception 'OG-01 FAILED: guide incomplete';
  end if;
  if exists (select 1 from public.offence_guide
              where '' in (btrim(title_en), btrim(title_bn),
                           btrim(description_en), btrim(description_bn),
                           btrim(punishment_en), btrim(punishment_bn))) then
    raise exception 'OG-01 FAILED: blank text';
  end if;
  if exists (select 1 from public.legal_sections)
     or exists (select 1 from public.case_legal_sections) then
    raise exception 'OG-01 FAILED: legal section tables must stay empty';
  end if;
end $$;

insert into auth.users (id, aud, role, email, encrypted_password, phone) values
  ('c7c00000-0000-0000-0000-0000000000a1', 'authenticated', 'authenticated',
   'og-client-a@test.local', 'x', '+8801799900421'),
  ('c7c00000-0000-0000-0000-0000000000a2', 'authenticated', 'authenticated',
   'og-client-b@test.local', 'x', '+8801799900422');
insert into public.profiles (id, role, full_name, phone, language) values
  ('c7c00000-0000-0000-0000-0000000000a1', 'client', 'OG A', '+8801799900421', 'bn'),
  ('c7c00000-0000-0000-0000-0000000000a2', 'client', 'OG B', '+8801799900422', 'bn')
on conflict (id) do nothing;
insert into public.cases (id, client_id, advocate_id, case_type, case_number, district, state)
select 'c7ec0000-0000-0000-0000-000000000001',
       'c7c00000-0000-0000-0000-0000000000a1', a.profile_id,
       'criminal', 'CR-31/2026', 'Dhaka', 'active'
  from public.advocates a order by a.profile_id limit 1;
insert into public.cases (id, client_id, case_type, case_number, district, state) values
  ('c7ec0000-0000-0000-0000-000000000002', 'c7c00000-0000-0000-0000-0000000000a1',
   'criminal', 'CR-32/2026', 'Dhaka', 'closed');
select set_config('og.advocate', advocate_id::text, true) is not null
  from public.cases where id = 'c7ec0000-0000-0000-0000-000000000001';

create function pg_temp.act_as(p_uid text) returns void language sql as $$
  select set_config('request.jwt.claims',
    json_build_object('sub', p_uid, 'role', 'authenticated')::text, true);
$$;
create function pg_temp.fails(p_sql text, p_code text) returns void
language plpgsql as $$
begin
  execute p_sql;
  raise exception 'accepted';
exception when others then
  if sqlerrm not like '%' || p_code || '%' then
    raise exception 'FAILED [%]: wanted %, got %', p_sql, p_code, sqlerrm;
  end if;
end $$;
grant execute on function pg_temp.act_as(text), pg_temp.fails(text, text)
  to authenticated;

-- OG-02: the client sees common offences, then records the section.
select pg_temp.act_as('c7c00000-0000-0000-0000-0000000000a1');
set local role authenticated;
do $$
declare v jsonb;
begin
  v := public.get_offence_guide('criminal', 'c7ec0000-0000-0000-0000-000000000001');
  if v -> 'known' <> 'null'::jsonb
     or jsonb_array_length(v -> 'possible') <> 17
     or v #>> '{possible,0,id}' <> '11-302' then
    raise exception 'OG-02 FAILED: %', v;
  end if;
  perform public.set_case_offence('c7ec0000-0000-0000-0000-000000000001', '11-379');
  v := public.get_offence_guide('criminal', 'c7ec0000-0000-0000-0000-000000000001');
  if v #>> '{known,section}' <> '379' or v -> 'known' ? 'created_at' then
    raise exception 'OG-02 FAILED (known): %', v;
  end if;
  if jsonb_array_length(public.get_offence_guide() -> 'possible') <> 46
     or public.get_offence_guide('nonsense') -> 'possible' <> '[]'::jsonb then
    raise exception 'OG-02 FAILED: type filter';
  end if;
end $$;

-- OG-03: rejected writes.
select pg_temp.fails($q$select public.set_case_offence('c7ec0000-0000-0000-0000-000000000001', '99-1')$q$, 'offence_not_found');
select pg_temp.fails($q$select public.set_case_offence('c7ec0000-0000-0000-0000-000000000002', '11-379')$q$, 'case_closed');
select pg_temp.fails($q$update public.offence_guide set title_en = 'x'$q$, 'permission denied');

-- OG-04: another client can neither read nor change the section, and gets
-- the same answer for a real case as for one that does not exist.
select pg_temp.act_as('c7c00000-0000-0000-0000-0000000000a2');
do $$
begin
  if public.get_offence_guide('criminal', 'c7ec0000-0000-0000-0000-000000000001')
     <> public.get_offence_guide('criminal', gen_random_uuid()) then
    raise exception 'OG-04 FAILED: section leaked';
  end if;
end $$;
select pg_temp.fails($q$select public.set_case_offence('c7ec0000-0000-0000-0000-000000000001', null)$q$, 'case_not_found');

-- OG-05: the assigned advocate can change and clear it.
select pg_temp.act_as(current_setting('og.advocate'));
do $$
declare c_case constant uuid := 'c7ec0000-0000-0000-0000-000000000001';
begin
  perform public.set_case_offence(c_case, '11-420');
  if public.get_offence_guide(null, c_case) #>> '{known,id}' <> '11-420' then
    raise exception 'OG-05 FAILED: advocate change';
  end if;
  perform public.set_case_offence(c_case, null);
  if public.get_offence_guide(null, c_case) -> 'known' <> 'null'::jsonb then
    raise exception 'OG-05 FAILED: clear';
  end if;
end $$;

-- OG-06: no session, no access.
reset role;
select set_config('request.jwt.claims', '', true);
set local role authenticated;
select pg_temp.fails('select public.get_offence_guide()', 'session_required');
reset role;
do $$
begin
  if has_function_privilege('anon', 'public.get_offence_guide(text, uuid)', 'execute')
     or has_function_privilege('anon', 'public.set_case_offence(uuid, text)', 'execute')
     or has_table_privilege('anon', 'public.offence_guide', 'select') then
    raise exception 'OG-06 FAILED: anon access';
  end if;
end $$;

rollback;
