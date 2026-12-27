-- ---------------------------------------------------------------------
-- db/tests/advocate_dashboard_accept_test.sql
-- An accepted case reaches the accepting advocate's dashboard, and only
-- theirs. pg_temp.dashboard() mirrors the PostgREST query sent by
-- SupabaseAdvocateWork.cases() and runs under the caller's RLS.
--
-- Self-contained and safe to run x2: private ad5b… UUID space, one
-- transaction, rolled back. Never depends on db/seed.sql.
--   psql -v ON_ERROR_STOP=1 "$LOCAL_DB_URL" -f db/tests/advocate_dashboard_accept_test.sql
-- ---------------------------------------------------------------------
begin;
reset role;

insert into auth.users (id, aud, role, email, encrypted_password, phone) values
  ('ad5b0000-0000-0000-0000-0000000000c1', 'authenticated', 'authenticated', 'ada-client@test.local', 'x', '+8801799800101'),
  ('ad5b0000-0000-0000-0000-0000000000a1', 'authenticated', 'authenticated', 'ada-adv-a@test.local', 'x', '+8801799800201'),
  ('ad5b0000-0000-0000-0000-0000000000b1', 'authenticated', 'authenticated', 'ada-adv-b@test.local', 'x', '+8801799800202');
insert into profiles (id, role, full_name, phone, language) values
  ('ad5b0000-0000-0000-0000-0000000000c1', 'client',   'ADA Client C',   '+8801799800101', 'bn'),
  ('ad5b0000-0000-0000-0000-0000000000a1', 'advocate', 'ADA Advocate A', '+8801799800201', 'bn'),
  ('ad5b0000-0000-0000-0000-0000000000b1', 'advocate', 'ADA Advocate B', '+8801799800202', 'bn');
insert into advocates (profile_id, bar_council_no, verification, districts, specializations) values
  ('ad5b0000-0000-0000-0000-0000000000a1', 'ADA-10001', 'verified', '{Dhaka}', '{family}'),
  ('ad5b0000-0000-0000-0000-0000000000b1', 'ADA-10002', 'verified', '{Dhaka}', '{family}');
insert into sos_requests (id, client_id, thana, district, contact_phone) values
  ('ad5b0000-0000-0000-0000-0000000000f1', 'ad5b0000-0000-0000-0000-0000000000c1',
   'Dhanmondi', 'Dhaka', '+8801799800101');

create function pg_temp.act_as(p_uid text) returns void language sql as $$
  select set_config('request.jwt.claims',
    json_build_object('sub', p_uid, 'role', 'authenticated')::text, true);
$$;

create function pg_temp.dashboard()
returns table (id uuid, case_number text, court text, state case_state,
               next_hearing_date date, reviews bigint, outstanding bigint)
language sql security invoker as $$
  select c.id, c.case_number, c.court, c.state, h.next_hearing_date,
         (select count(*) from public.checklist_items i
           where i.case_id = c.id
             and i.status in ('suggested_pending_advocate', 'needs_review', 'uploaded')),
         (select count(*) from public.invoices v
           where v.case_id = c.id
             and v.state in ('sent', 'partially_paid', 'overdue'))
    from public.cases c
    left join lateral (
      select x.next_hearing_date from public.hearings x
       where x.case_id = c.id and not x.is_amended
       order by x.hearing_date desc, x.created_at desc limit 1
    ) h on true
   where c.advocate_id = auth.uid()
   order by c.updated_at desc, c.id desc
   limit 100;
$$;

set local role authenticated;

-- ADA-01: brand-new advocates see nothing (no default case).
do $$
begin
  perform pg_temp.act_as('ad5b0000-0000-0000-0000-0000000000a1');
  if (select count(*) from pg_temp.dashboard()) <> 0 then
    raise exception 'ADA-01 FAILED: new advocate A already has a case';
  end if;
  perform pg_temp.act_as('ad5b0000-0000-0000-0000-0000000000b1');
  if (select count(*) from pg_temp.dashboard()) <> 0 then
    raise exception 'ADA-01 FAILED: new advocate B already has a case';
  end if;
end $$;

-- ADA-02..05: minimal case -> request -> accept -> dashboard -> removal.
do $$
declare
  v_request advocate_requests;
  v_case cases;
  v_row record;
  v_count int;
begin
  perform pg_temp.act_as('ad5b0000-0000-0000-0000-0000000000c1');
  v_request := request_advocate_with_new_case(
    'ad5b0000-0000-0000-0000-0000000000a1', 'family');

  perform pg_temp.act_as('ad5b0000-0000-0000-0000-0000000000a1');
  if (select count(*) from pg_temp.dashboard()) <> 0 then
    raise exception 'ADA-02 FAILED: pending request already on the dashboard';
  end if;

  perform accept_advocate_request(v_request.id);
  select * into v_case from cases where id = v_request.case_id;
  if v_case.advocate_id is distinct from 'ad5b0000-0000-0000-0000-0000000000a1'::uuid
     or v_case.state <> 'active' then
    raise exception 'ADA-03 FAILED: accept left advocate=% state=%',
      v_case.advocate_id, v_case.state;
  end if;

  select count(*) into v_count from pg_temp.dashboard();
  select * into v_row from pg_temp.dashboard();
  if v_count <> 1 or v_row.id <> v_request.case_id then
    raise exception 'ADA-03 FAILED: expected exactly the accepted case, got % row(s)', v_count;
  end if;
  if v_row.case_number is not null or v_row.court is not null
     or v_row.next_hearing_date is not null or v_row.outstanding <> 0 then
    raise exception 'ADA-03 FAILED: fixture is not a minimal case';
  end if;

  perform pg_temp.act_as('ad5b0000-0000-0000-0000-0000000000b1');
  if (select count(*) from pg_temp.dashboard()) <> 0 then
    raise exception 'ADA-04 FAILED: A''s case leaked to B';
  end if;

  perform pg_temp.act_as('ad5b0000-0000-0000-0000-0000000000c1');
  perform remove_case_advocate(v_request.case_id);
  perform pg_temp.act_as('ad5b0000-0000-0000-0000-0000000000a1');
  if (select count(*) from pg_temp.dashboard()) <> 0 then
    raise exception 'ADA-05 FAILED: removed case still on A''s dashboard';
  end if;
end $$;

-- ADA-06: accept_sos assignment appears for the winner only.
do $$
begin
  perform pg_temp.act_as('ad5b0000-0000-0000-0000-0000000000a1');
  if (accept_sos('ad5b0000-0000-0000-0000-0000000000f1')).id is null then
    raise exception 'ADA-06 FAILED: accept_sos returned NULL';
  end if;
  if (select count(*) from pg_temp.dashboard() d
        join cases c on c.id = d.id
       where c.sos_id = 'ad5b0000-0000-0000-0000-0000000000f1'
         and d.state = 'active') <> 1
     or (select count(*) from pg_temp.dashboard()) <> 1 then
    raise exception 'ADA-06 FAILED: SOS case missing from A''s dashboard';
  end if;
  perform pg_temp.act_as('ad5b0000-0000-0000-0000-0000000000b1');
  if (select count(*) from pg_temp.dashboard()) <> 0 then
    raise exception 'ADA-06 FAILED: SOS case leaked to B';
  end if;
end $$;

reset role;

-- ADA-07: the statute catalog stays metadata-only.
do $$
begin
  if (select count(*) from public.legal_sections) <> 0
     or (select count(*) from public.case_legal_sections) <> 0 then
    raise exception 'ADA-07 FAILED: legal section tables must stay empty';
  end if;
end $$;

rollback;
\echo 'advocate_dashboard_accept_test: ADA-01..07 passed'
