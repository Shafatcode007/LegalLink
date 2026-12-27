-- ---------------------------------------------------------------------
-- db/tests/advocate_verification_gate_test.sql
-- Only an admin can verify an advocate, and only a verified advocate can
-- be found by clients or take cases (migration 20261226000007).
--
-- U = unverified, R = rejected, V = verified, X = verified with every
-- application attempt used, C = client, A = admin.
-- Self-contained and safe to run x2: private a7e0… UUID space, one
-- transaction, rolled back. Never depends on db/seed.sql.
--   psql -v ON_ERROR_STOP=1 "$LOCAL_DB_URL" -f db/tests/advocate_verification_gate_test.sql
-- ---------------------------------------------------------------------
begin;
reset role;

create function pg_temp.id(p text) returns uuid language sql immutable as $$
  select ('a7e00000-0000-0000-0000-0000000000' || p)::uuid;
$$;
create function pg_temp.act_as(p text) returns void language sql as $$
  select set_config('request.jwt.claims',
    json_build_object('sub', pg_temp.id(p), 'role', 'authenticated')::text, true);
$$;
-- Runs p_sql as the caller; fails unless it raises the expected error.
create function pg_temp.denied(p_name text, p_sql text, p_expect text)
returns void language plpgsql as $$
declare v_state text; v_msg text;
begin
  begin
    execute p_sql;
  exception when others then
    get stacked diagnostics v_state = returned_sqlstate, v_msg = message_text;
    if v_state = p_expect or v_msg like '%' || p_expect || '%' then return; end if;
    raise exception '% FAILED: expected %, got % %', p_name, p_expect, v_state, v_msg;
  end;
  raise exception '% FAILED: statement succeeded', p_name;
end $$;
create function pg_temp.ok(p_name text, p_ok boolean) returns void
language plpgsql as $$
begin
  if p_ok is not true then raise exception '% FAILED', p_name; end if;
end $$;

insert into auth.users (id, aud, role, email, encrypted_password, phone)
select pg_temp.id(k), 'authenticated', 'authenticated', 'avg-' || k || '@test.local', 'x', '+88017998003' || k
  from unnest(array['10','21','22','23','24','90']) k;
insert into profiles (id, role, full_name, phone, language) values
  (pg_temp.id('10'), 'client',   'AVG Client C', '+8801799800310', 'bn'),
  (pg_temp.id('21'), 'advocate', 'AVG Adv U',    '+8801799800321', 'bn'),
  (pg_temp.id('22'), 'advocate', 'AVG Adv R',    '+8801799800322', 'bn'),
  (pg_temp.id('23'), 'advocate', 'AVG Adv V',    '+8801799800323', 'bn'),
  (pg_temp.id('24'), 'advocate', 'AVG Adv X',    '+8801799800324', 'bn'),
  (pg_temp.id('90'), 'admin',    'AVG Admin A',  '+8801799800390', 'bn');
insert into advocates (profile_id, bar_council_no, districts, specializations) values
  (pg_temp.id('21'), 'AVG-21', '{Dhaka}', '{bail}');
insert into advocates (profile_id, bar_council_no, districts, specializations, verification, attempts) values
  (pg_temp.id('22'), 'AVG-22', '{Dhaka}', '{bail}', 'rejected', 1),
  (pg_temp.id('23'), 'AVG-23', '{Dhaka}', '{bail}', 'verified', 0),
  (pg_temp.id('24'), 'AVG-24', '{Dhaka}', '{bail}', 'verified', 3);
insert into sos_requests (id, client_id, thana, district, contact_phone) values
  (pg_temp.id('f1'), pg_temp.id('10'), 'Dhanmondi', 'Dhaka', '+8801799800310'),
  (pg_temp.id('f2'), pg_temp.id('10'), 'Dhanmondi', 'Dhaka', '+8801799800310');

set local role authenticated;

-- AVG-01: new applications are pending; an advocate cannot verify themselves.
select pg_temp.act_as('21');
select pg_temp.ok('AVG-01 default pending',
  (select verification = 'pending' from advocates where profile_id = auth.uid()));
select pg_temp.denied('AVG-01 ' || col,
  format('update advocates set %s where profile_id = auth.uid()', col), '42501')
  from unnest(array[
    $c$verification = 'verified'$c$, 'verified_at = now()',
    'reverify_due_at = now()', 'attempts = 5',
    $c$rejection_reason = 'x'$c$]) col;
select pg_temp.denied('AVG-01 insert', format(
  $q$insert into advocates (profile_id, bar_council_no, verification)
     values (%L, 'AVG-X', 'verified') on conflict (profile_id)
     do update set verification = 'verified'$q$, pg_temp.id('21')), '42501');
select pg_temp.denied('AVG-01 rpc', format(
  $q$select admin_decide(%L, 'verified')$q$, pg_temp.id('21')), '42501');
select complete_signup('advocate', 'AVG Adv U');
select submit_verification('AVG-21'::text, p_specializations => '{bail}');
select pg_temp.ok('AVG-01 still pending',
  (select verification = 'pending' from advocates where profile_id = auth.uid()));

-- AVG-02: practice details stay editable; the reviewed credentials of a
-- verified advocate do not, except by resubmitting (back to pending).
update advocates set years_practice = 7, availability = '{"sos": true}'
 where profile_id = auth.uid();
select pg_temp.ok('AVG-02 practice edit',
  (select years_practice = 7 from advocates where profile_id = auth.uid()));
select pg_temp.act_as('23');
select pg_temp.denied('AVG-02 credential swap',
  $q$update advocates set bar_council_no = 'FORGED' where profile_id = auth.uid()$q$, '42501');

-- AVG-03: a client can neither decide nor see unverified advocates.
select pg_temp.act_as('10');
select pg_temp.denied('AVG-03 client decides', format(
  $q$select admin_decide(%L, 'verified')$q$, pg_temp.id('21')), '42501');
select pg_temp.ok('AVG-03 search', (select array_agg(id order by id) from advocate_search_v2(p_query => 'AVG Adv'))
  = array[pg_temp.id('23'), pg_temp.id('24')]);
select pg_temp.ok('AVG-03 matched specialists',
  (select array_agg(id order by id) from advocate_search_v2(p_type => 'bail', p_district => 'Dhaka', p_query => 'AVG Adv', p_limit => 3))
  = array[pg_temp.id('23'), pg_temp.id('24')]);
select pg_temp.ok('AVG-03 profile view',
  (select array_agg(id order by id) from advocate_public where full_name like 'AVG Adv%')
  = array[pg_temp.id('23'), pg_temp.id('24')]);
select pg_temp.ok('AVG-03 base table', not exists (select 1 from advocates));

-- AVG-04: signed-out callers get nothing.
reset role;
set local role anon;
select pg_temp.denied('AVG-04 view', 'select 1 from advocate_public', '42501');
select pg_temp.denied('AVG-04 v1',
  'select advocate_search(null, null, null, null, null)', '42501');
select pg_temp.denied('AVG-04 v2', 'select advocate_search_v2()', '42501');
reset role;
set local role authenticated;

-- AVG-05: advocates read their own row only; admin reads the whole queue.
select pg_temp.act_as('21');
select pg_temp.ok('AVG-05 own row',
  (select array_agg(profile_id) = array[pg_temp.id('21')] from advocates));
select pg_temp.act_as('90');
select pg_temp.ok('AVG-05 admin queue',
  (select count(*) = 4 from advocates where bar_council_no like 'AVG-%'));

-- AVG-06: requests reach verified advocates only.
select pg_temp.act_as('10');
select pg_temp.denied('AVG-06 ' || k, format(
  $q$select request_advocate_with_new_case(%L, 'bail')$q$, pg_temp.id(k)), 'not_verified_advocate')
  from unnest(array['21', '22']) k;
select set_config('avg.req1', (request_advocate_with_new_case(
  pg_temp.id('23'), 'bail', 'AVG-CASE-1', p_description => 'secret')).id::text, true);
select set_config('avg.req2', (request_advocate_with_new_case(
  pg_temp.id('23'), 'bail', 'AVG-CASE-2', p_description => 'secret')).id::text, true);

-- AVG-07: SOS is invisible and unclaimable for unverified advocates.
select pg_temp.act_as(k), pg_temp.denied('AVG-07 accept ' || k,
  format('select accept_sos(%L)', pg_temp.id('f1')), 'not_verified_advocate')
  from unnest(array['21', '22']) k;
select pg_temp.act_as('21');
select pg_temp.ok('AVG-07 U feed', not exists (select 1 from sos_requests));
select pg_temp.act_as('23');
select pg_temp.ok('AVG-07 V feed',
  (select count(*) = 2 from sos_requests where client_id = pg_temp.id('10')));
select pg_temp.ok('AVG-07 V accepts',
  (accept_sos(pg_temp.id('f1'))).advocate_id = pg_temp.id('23'));
select pg_temp.ok('AVG-07 V accepts request',
  (accept_advocate_request(current_setting('avg.req1')::uuid)).status = 'accepted');

-- AVG-08: revocation stops new work at once, including a stale request.
select pg_temp.act_as('90');
select admin_decide(pg_temp.id('23'), 'rejected', 'expired licence');
select pg_temp.act_as('23');
select pg_temp.denied('AVG-08 stale accept', format(
  'select accept_advocate_request(%L)', current_setting('avg.req2')), 'not_verified_advocate');
select pg_temp.denied('AVG-08 sos', format('select accept_sos(%L)', pg_temp.id('f2')), 'not_verified_advocate');
select pg_temp.ok('AVG-08 pending hidden', not exists (
  select 1 from list_advocate_incoming_requests('pending')) and not exists (
  select 1 from advocate_requests where status = 'pending'));
select pg_temp.ok('AVG-08 open sos hidden',
  not exists (select 1 from sos_requests where status = 'open'));

-- AVG-09: work taken on before the revocation stays readable.
select pg_temp.ok('AVG-09 cases kept',
  (select count(*) = 2 from cases where advocate_id = auth.uid()));
select pg_temp.ok('AVG-09 accepted request kept', exists (
  select 1 from list_advocate_incoming_requests('accepted')
   where id = current_setting('avg.req1')::uuid));
select pg_temp.ok('AVG-09 reason visible',
  (select rejection_reason = 'expired licence' from advocates where profile_id = auth.uid()));
select pg_temp.act_as('10');
select pg_temp.ok('AVG-09 client view',
  (select count(*) = 1 from advocate_requests where status = 'pending')
  and not exists (select 1 from advocate_public where id = pg_temp.id('23')));

-- AVG-10: re-verification restores V, whose waiting request works again.
select pg_temp.act_as('90');
select admin_decide(pg_temp.id('23'), 'verified');
select admin_decide(pg_temp.id('21'), 'verified');
select pg_temp.act_as('10');
select pg_temp.ok('AVG-10 discoverable',
  (select count(*) = 2 from advocate_public where id in (pg_temp.id('21'), pg_temp.id('23'))));
select set_config('avg.req3', (request_advocate_with_new_case(pg_temp.id('21'), 'bail')).id::text, true);
select pg_temp.act_as('23');
select pg_temp.ok('AVG-10 V accepts',
  (accept_advocate_request(current_setting('avg.req2')::uuid)).status = 'accepted');
select pg_temp.act_as('21');
select pg_temp.ok('AVG-10 U accepts',
  (accept_advocate_request(current_setting('avg.req3')::uuid)).status = 'accepted');

-- AVG-11: used-up attempts never block a revocation, but still cap approval.
select pg_temp.act_as('90');
select admin_decide(pg_temp.id('24'), 'rejected', 'revoked');
select pg_temp.denied('AVG-11 cap', format(
  $q$select admin_decide(%L, 'verified')$q$, pg_temp.id('24')), 're_apply_cap_exceeded');

reset role;
-- AVG-12: decisions are audited and the statute catalog stays metadata-only.
select pg_temp.ok('AVG-12 audit', (select count(*) = 4 from audit_logs
  where action = 'advocate.decision' and actor_id = pg_temp.id('90')));
select pg_temp.ok('AVG-12 legal sections',
  not exists (select 1 from legal_sections) and not exists (select 1 from case_legal_sections));

rollback;
\echo 'advocate_verification_gate_test: AVG-01..12 passed'
