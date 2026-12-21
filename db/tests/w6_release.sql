-- Run against the disposable seeded database.
begin;
set local plpgsql.check_asserts = on;
do $$
declare
  job record;
begin
  for job in select * from (values
    ('expire_sos','*/15 * * * *'),
    ('expire_drafts','0 * * * *'),
    ('escalate_pending_checklists','30 * * * *'),
    ('purge_triage_inputs','0 2 * * *'),
    ('send_overdue_invoice_reminders','0 1 * * *'),
    ('annual_reverify_reminder','0 3 * * *')
  ) as j(name, timing) loop
    assert (select count(*) from cron.job where jobname=job.name and active
      and schedule=job.timing and database=current_database()
      and rtrim(command,';')=format('select public.%I()', job.name))=1, job.name;
  end loop;
end $$;

do $$
declare
  uid uuid := '11111111-1111-1111-1111-111111111101';
  expired uuid := gen_random_uuid();
  fresh uuid := gen_random_uuid();
  draft uuid := gen_random_uuid();
begin
  insert into ai_triage_sessions(id,user_id,input_hash,input_redacted,output_json,created_at)
  values (expired,uid,'old','old','{}',now()-interval '31 days'),
         (fresh,uid,'fresh','fresh','{}',now()-interval '30 days');
  perform purge_triage_inputs();
  perform purge_triage_inputs();
  assert exists(select 1 from ai_triage_sessions where id=expired and input_redacted is null);
  assert exists(select 1 from ai_triage_sessions where id=fresh and input_redacted='fresh');

  insert into ai_summaries(id,case_id,raw_input,draft_bn)
  values(draft,'33333333-3333-3333-3333-333333333301','','test');
  begin
    update ai_summaries set version=version where id=draft;
    assert false, 'explicit stale version accepted';
  exception when raise_exception then assert sqlerrm='conflict_stale_version';
  end;
  set constraints all immediate;
  set constraints all deferred;
end $$;

set local role authenticated;
do $$
declare
  cid uuid := '33333333-3333-3333-3333-333333333301';
  lawyer uuid := '11111111-1111-1111-1111-111111111201';
  owner_id uuid := '11111111-1111-1111-1111-111111111101';
begin
  perform set_config('request.jwt.claims',json_build_object('sub',lawyer,'role','authenticated')::text,true);
  perform sync_case_details(cid,now()+interval '1 second','{"parties":{"a":1,"b":2}}');
  assert (sync_case_details(cid,now()+interval '2 seconds','{"parties":{"a":3}}')).parties='{"a":3}'::jsonb;
  set constraints all immediate;
  perform set_config('request.jwt.claims',json_build_object('sub',owner_id,'role','authenticated')::text,true);
  begin
    update consents set revoked_at=now() where case_id=cid and advocate_id=lawyer;
    assert false, 'stale revocation accepted';
  exception when raise_exception then assert sqlerrm='conflict_stale_version';
  end;
  update consents set revoked_at=now(), version=version+1
    where case_id=cid and advocate_id=lawyer and revoked_at is null;
  assert found;
  perform set_config('request.jwt.claims',json_build_object('sub',lawyer,'role','authenticated')::text,true);
  begin
    perform sync_case_details(cid,now()+interval '3 seconds','{"court":"denied"}');
    assert false, 'replay accepted after revocation';
  exception when insufficient_privilege then assert sqlerrm='consent_revoked';
  end;
  assert (select court from cases where id=cid) is distinct from 'denied';
end $$;
rollback;
