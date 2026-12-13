-- Local only. Requires db/seed.sql. Run with psql -v ON_ERROR_STOP=1.
begin;
select set_config('plpgsql.check_asserts', 'on', true);
insert into ai_summaries (id, case_id, raw_input, draft_bn, created_at)
values
    (
        '44444444-4444-4444-4444-444444444403',
        '33333333-3333-3333-3333-333333333301',
        '',
        'expired',
        now() - interval '8 days'
    );
select expire_drafts();
select expire_drafts();
do $$
begin
  assert exists(select 1 from ai_summaries where draft_bn='expired' and state='archived');
  assert (select count(*) from notifications where dedupe_key='draft_expired:44444444-4444-4444-4444-444444444403')=1;
end $$;

set local role authenticated;
do $$
declare
  client_a uuid := '11111111-1111-1111-1111-111111111101';
  client_b uuid := '11111111-1111-1111-1111-111111111102';
  advocate_a uuid := '11111111-1111-1111-1111-111111111201';
  advocate_b uuid := '11111111-1111-1111-1111-111111111202';
  admin_id uuid := '11111111-1111-1111-1111-111111111301';
  cid uuid := '33333333-3333-3333-3333-333333333301';
  draft uuid := '44444444-4444-4444-4444-444444444401';
  session_row ai_triage_sessions;
  h hearings;
  amendment hearings;
  inv invoices;
  d documents;
  summary ai_summaries;
  details text;
  items jsonb := '[{"description":"hearing","amount_bdt":100}]';
begin
  perform set_config('request.jwt.claims',json_build_object('sub',client_a,'role','authenticated')::text,true);
  assert exists(select 1 from case_overview(cid));
  assert not exists(select 1 from client_ai_summaries where id=draft);
  session_row := submit_triage(jsonb_build_object('case_id',cid,'case_type','bail',
    'answers','{"phone":"+8801712345678"}'::jsonb,
    'output','{"checklist":[{"item_name_bn":"এফআইআর কপি"},{"item_name_bn":"invented"},{"item_name_bn":"extra","ai_extra":true}]}'::jsonb));
  assert session_row.input_redacted like '%[PHONE]%';
  assert jsonb_array_length(session_row.output_json->'checklist')=2;
  assert session_row.output_json->'checklist'->0->>'item_name_bn'='এফআইআর কপি';
  assert session_row.output_json->'checklist'->1->>'item_name_bn'='extra';
  assert (submit_triage(jsonb_build_object('case_id',cid,'case_type','bail',
    'answers','{}'::jsonb))).id=session_row.id;
  begin
    delete from ai_triage_sessions where id=session_row.id;
    assert false;
  exception when insufficient_privilege then null;
  end;
  for i in 2..10 loop
    perform submit_triage('{"case_type":"bail","answers":{}}');
  end loop;
  begin
    perform submit_triage('{"case_type":"bail","answers":{}}');
    assert false;
  exception when raise_exception then
    get stacked diagnostics details = pg_exception_detail;
    assert sqlerrm='rate_limited' and details::jsonb ? 'reset_at';
  end;
  perform request_update(cid);
  begin
    perform request_update(cid);
    assert false;
  exception when raise_exception then assert sqlerrm='update_request_duplicate';
  end;
  insert into documents(case_id,uploaded_by,doc_type) values(cid,client_a,'other') returning * into d;
  begin
    perform sync_document_delete(d.id,d.updated_at-interval '1 second');
    assert false;
  exception when raise_exception then assert sqlerrm='sync_conflict';
  end;
  perform sync_document_delete(d.id,d.updated_at);
  assert not exists(select 1 from documents where id=d.id);
  assert exists(select 1 from document_tombstones(cid,now()) where document_id=d.id);

  perform set_config('request.jwt.claims',json_build_object('sub',advocate_a,'role','authenticated')::text,true);
  assert exists(select 1 from notifications where kind='case.update_requested'
    and payload->>'case_id'=cid::text);
  h := create_hearing(cid,current_date,'Court','original',null,true);
  amendment := amend_hearing(h.id,current_date,'Court','new');
  assert amendment.version=2 and amendment.supersedes_id=h.id;
  assert exists(select 1 from hearings where id=h.id and version=1 and outcome_notes='original');
  assert (sync_case_details(cid,now()+interval '1 second','{"court":"new"}')).court='new';
  assert (sync_case_details(cid,now()-interval '1 hour','{"court":"stale"}')).court='new';
  h := create_hearing(cid,current_date,'Court','offline');
  amendment := sync_hearing_draft(h.id,now()+interval '1 second',current_date,'Court','edited',null,true);
  assert amendment.published_at is not null and amendment.version=2;
  begin
    perform sync_hearing_draft(h.id,now()+interval '2 seconds',current_date,'Court','retry',null);
    assert false;
  exception when raise_exception then assert sqlerrm='sync_conflict';
  end;
  inv := create_invoice(cid,items,current_date);
  assert inv.invoice_no ~ '^INV-[0-9]{4}-[0-9]+$';
  perform record_payment(inv.id,50,'cash');
  assert exists(select 1 from invoices where id=inv.id and state='partially_paid');
  begin
    perform record_payment(inv.id,65,'cash',null,inv.version);
    assert false;
  exception when raise_exception then assert sqlerrm='sync_conflict';
  end;
  perform record_payment(inv.id,65,'cash');
  assert exists(select 1 from invoices where id=inv.id and state='paid');
  insert into ai_summaries(case_id,raw_input,draft_bn) values(cid,'','publish') returning * into summary;
  assert (publish_ai_summary(summary.id,'1234','final')).state='published';
  assert publish_ai_summary(draft,null,'final') is null;
  for i in 2..5 loop
    assert publish_ai_summary(draft,'0000','final') is null;
  end loop;
  assert exists(select 1 from advocates where profile_id=advocate_a and pin_fail_count=5
    and pin_locked_until=now()+interval '30 minutes');
  begin
    perform publish_ai_summary(draft,'1234','final');
    assert false;
  exception when raise_exception then assert sqlerrm='pin_locked';
  end;

  perform set_config('request.jwt.claims',json_build_object('sub',client_a,'role','authenticated')::text,true);
  assert exists(select 1 from client_ai_summaries where id=summary.id and final_bn='final');
  assert exists(select 1 from notifications where dedupe_key='summary:' || summary.id);
  assert exists(select 1 from invoices where id=inv.id and paid_bdt=115);
  assert (select count(*) from payments where invoice_id=inv.id)=2;
  assert exists(select 1 from hearings where id=amendment.id);
  assert not exists(select 1 from hearings where id=h.id);
  begin
    update profiles set role='admin' where id=client_a;
    assert false;
  exception when insufficient_privilege then null;
  end;
  perform set_config('request.jwt.claims',json_build_object('sub',client_b,'role','authenticated')::text,true);
  assert not exists(select 1 from cases where id=cid);
  assert not exists(select 1 from case_overview(cid));
  assert not exists(select 1 from ai_summaries where id=draft);
  assert not exists(select 1 from ai_triage_sessions where id=session_row.id);
  assert not exists(select 1 from invoices where id=inv.id);
  assert not exists(select 1 from invoice_items where invoice_id=inv.id);
  assert not exists(select 1 from payments where invoice_id=inv.id);
  assert not exists(select 1 from document_tombstones(cid,now()));
  assert not exists(select 1 from admin_audit_events);
  assert not exists(select 1 from audit_logs);
  begin
    perform submit_triage(jsonb_build_object('case_id',cid,'case_type','bail','answers','{}'::jsonb));
    assert false;
  exception when raise_exception then assert sqlerrm='not_case_party';
  end;
  begin
    insert into audit_logs(action) values('forged');
    assert false;
  exception when insufficient_privilege then null;
  end;
  begin
    perform admin_force_publish(draft,'unauthorized');
    assert false;
  exception when raise_exception then assert sqlerrm='not_admin';
  end;
  perform set_config('request.jwt.claims',json_build_object('sub',advocate_b,'role','authenticated')::text,true);
  begin
    perform create_invoice(cid,items,current_date);
    assert false;
  exception when raise_exception then assert sqlerrm='not_case_advocate';
  end;
  assert next_invoice_no(advocate_b)=inv.invoice_no;

  perform set_config('request.jwt.claims',json_build_object('sub',admin_id,'role','authenticated')::text,true);
  begin
    perform admin_force_publish(draft,'  ');
    assert false;
  exception when raise_exception then assert sqlerrm='reason_required';
  end;
  assert not exists(select 1 from invoices where id=inv.id);
  assert not exists(select 1 from invoice_items where invoice_id=inv.id);
  assert not exists(select 1 from payments where invoice_id=inv.id);
  assert (admin_force_publish(draft,'reviewed')).published_by='admin_override';
  assert exists(select 1 from admin_audit_events where action='admin.override' and entity_id=draft);
  assert (select count(*) from admin_audit_events where action='triage.run' and actor_id=client_a)=10;
  raise notice 'W4-W6 SQL denial matrix and positive controls passed';
end $$;
rollback;
