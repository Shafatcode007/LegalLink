-- Match the initial hearing INSERT in the merged Flutter repository.
-- Amendments, version numbers and ownership changes remain RPC-only.
grant insert (
    case_id, hearing_date, court, outcome_notes,
    next_hearing_date, entered_by, published_at
) on hearings to authenticated;

create policy hearing_initial_author on hearings as restrictive
for insert to authenticated
with check (
    entered_by = auth.uid()
    and exists (
        select 1 from cases as c
        where c.id = hearings.case_id and c.advocate_id = auth.uid()
    )
);

-- Use the same named pg_cron job as the manual deployment script.
select cron.schedule(
    'expire_drafts', '0 * * * *', 'select public.expire_drafts()'
);

create or replace function submit_triage(p_input jsonb)
returns ai_triage_sessions
language plpgsql security definer set search_path = public, extensions as $$
declare
  u uuid := auth.uid();
  cid uuid := nullif(p_input->>'case_id','')::uuid;
  kind text := p_input->>'case_type';
  result ai_triage_sessions;
  answer jsonb := coalesce(p_input->'output','{}');
  reset_at timestamptz;
  n int;
begin
  if u is null or kind is null or kind not in
     ('criminal','bail','family','property','labor','women_child')
     or jsonb_typeof(p_input->'answers') is distinct from 'object'
     or jsonb_typeof(answer) <> 'object' then
    raise exception 'schema_invalid';
  end if;
  perform pg_advisory_xact_lock(hashtextextended(u::text, 4));
  if cid is not null then
    perform 1 from cases where id = cid and case_type = kind
      and has_case_access(cid) and u in (client_id, advocate_id) for update;
    if not found then raise exception 'not_case_party'; end if;
    select * into result from ai_triage_sessions where case_id = cid;
    if found then
      if result.user_id <> u then raise exception 'case_already_triaged'; end if;
      insert into audit_logs(actor_id,actor_role,action,entity,entity_id,metadata)
        select u,role,'triage.run','ai_triage_sessions',result.id,'{"replay":true}'::jsonb
        from profiles where id = u;
      return result;
    end if;
  end if;
  select count(*), min(created_at) + interval '24 hours' into n, reset_at
    from ai_triage_sessions where user_id = u and created_at > now() - interval '24 hours';
  if n >= 10 then
    raise exception 'rate_limited' using detail = jsonb_build_object('reset_at',reset_at)::text;
  end if;

  -- The frozen request contains only case_type and answers. Without a
  -- worker result, return the active template list and mark the fallback.
  if not (p_input ? 'output') then
    select jsonb_build_object('fallback_used',true,'checklist',
      coalesce(jsonb_agg(jsonb_build_object(
        'template_id',t.id,'item_name_bn',t.item_name_bn,
        'importance',t.importance,'reason_bn',t.purpose_bn
      ) order by t.sort_order,t.id),'[]'::jsonb))
    into answer from checklist_templates t where t.active and t.case_type = kind;
  elsif answer ? 'checklist' and jsonb_typeof(answer->'checklist') <> 'array' then
    raise exception 'schema_invalid';
  end if;

  -- The worker can return null template IDs. Match names exactly, including
  -- when an ID is supplied, so an invented name cannot borrow a valid ID.
  answer := answer || jsonb_build_object('case_type', kind, 'checklist', (
    select coalesce(jsonb_agg(item order by pos), '[]')
    from jsonb_array_elements(answer->'checklist') with ordinality as a(item,pos)
    where item->'ai_extra' = 'true'::jsonb or exists (
      select 1 from checklist_templates t where t.active and t.case_type = kind
      and t.item_name_bn = item->>'item_name_bn'
      and (item->>'template_id' is null or item->>'template_id' = t.id::text)
    )
  ));
  insert into ai_triage_sessions(user_id,case_id,input_hash,input_redacted,output_json,
                                 model,prompt_version,tokens_used,fallback_used)
  values (u,cid,encode(digest((p_input - 'output')::text,'sha256'),'hex'),
    regexp_replace(regexp_replace((p_input->'answers')::text,'\+?8801[0-9]{9}','[PHONE]','g'),
                   '\m[0-9]{10,17}\M','[NID]','g'), answer,
    coalesce(p_input->>'model',answer->>'model'),
    coalesce(p_input->>'prompt_version',answer->>'prompt_version'),
    coalesce((p_input->>'tokens_used')::int,(answer->>'tokens_used')::int,0),
    not (p_input ? 'output') or coalesce((p_input->>'fallback_used')::boolean,
        (answer->>'fallback_used')::boolean,false))
  returning * into result;
  if cid is not null then
    insert into checklist_items(case_id,template_id,item_name_bn,importance,ai_reason_bn)
    select cid,t.id,t.item_name_bn,t.importance,t.purpose_bn from checklist_templates t
    where t.active and t.case_type = kind and not exists (
      select 1 from checklist_items i where i.case_id = cid and i.template_id = t.id);
  end if;
  insert into audit_logs(actor_id,actor_role,action,entity,entity_id)
    select u,role,'triage.run','ai_triage_sessions',result.id from profiles where id = u;
  return result;
end $$;

revoke execute on function submit_triage(jsonb) from public, anon;
grant execute on function submit_triage(jsonb) to authenticated;
