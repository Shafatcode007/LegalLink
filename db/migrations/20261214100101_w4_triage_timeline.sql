-- Extend 010/013 in place. Only the RPC can consume quota or attach a case.
grant execute on function is_admin(), has_case_access(uuid) to authenticated;
revoke insert,
update,
delete on ai_triage_sessions,
notifications,
hearings from anon,
authenticated;
grant update (read_at) on notifications to authenticated;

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
      return result;
    end if;
  end if;
  select count(*), min(created_at) + interval '24 hours' into n, reset_at
    from ai_triage_sessions where user_id = u and created_at > now() - interval '24 hours';
  if n >= 10 then
    raise exception 'rate_limited' using detail = jsonb_build_object('reset_at',reset_at)::text;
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
    answer->>'model',answer->>'prompt_version',coalesce((answer->>'tokens_used')::int,0),
    coalesce((answer->>'fallback_used')::boolean,false))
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

create or replace function request_update(p_case_id uuid) returns void
language plpgsql security definer set search_path = public, extensions as $$
declare
  adv uuid;
begin
  select advocate_id into adv from cases where id = p_case_id and client_id = auth.uid() for update;
  if not found then raise exception 'not_case_client'; end if;
  if adv is null then raise exception 'case_unassigned'; end if;
  if exists (select 1 from notifications where kind = 'case.update_requested'
     and payload->>'case_id' = p_case_id::text and created_at > now() - interval '24 hours')
  then raise exception 'update_request_duplicate'; end if;
  insert into notifications(user_id,kind,title_bn,body_bn,payload,dedupe_key)
  values (adv,'case.update_requested','ক্লায়েন্ট আপডেট চেয়েছেন',
    'আপনার একটি মামলায় ক্লায়েন্ট সর্বশেষ অবস্থা জানতে চেয়েছেন।',
    jsonb_build_object('case_id',p_case_id),'case.update_requested:' || p_case_id || ':' || extract(epoch from now()));
end $$;

create function case_overview(p_case_id uuid) returns setof cases
language sql stable security invoker set search_path = public, extensions as $$
  select * from cases where id = p_case_id and has_case_access(p_case_id)
    and auth.uid() in (client_id,advocate_id);
$$;

create function create_hearing(
    p_case_id uuid, p_hearing_date date, p_court text,
    p_outcome_notes text,
    p_next_hearing_date date default null,
    p_publish boolean default false
)
returns hearings language plpgsql security definer set search_path = public,
extensions as $$
declare
  h hearings;
begin
  perform 1 from cases where id = p_case_id and advocate_id = auth.uid() for share;
  if not found then raise exception 'not_case_advocate'; end if;
  insert into hearings(case_id,hearing_date,court,outcome_notes,next_hearing_date,entered_by,published_at)
  values(p_case_id,p_hearing_date,p_court,p_outcome_notes,p_next_hearing_date,auth.uid(),
         case when p_publish then now() end) returning * into h;
  return h;
end $$;

create function amend_hearing(
    p_hearing_id uuid, p_hearing_date date, p_court text,
    p_outcome_notes text, p_next_hearing_date date default null
)
returns hearings language plpgsql security definer set search_path = public,
extensions as $$
declare
  h hearings;
begin
  select x.* into h from hearings x join cases c on c.id = x.case_id
    where x.id = p_hearing_id and c.advocate_id = auth.uid() for update of x;
  if not found then raise exception 'not_case_advocate'; end if;
  insert into hearings(case_id,hearing_date,court,outcome_notes,next_hearing_date,
                       entered_by,supersedes_id,version,published_at)
  values(h.case_id,p_hearing_date,p_court,p_outcome_notes,p_next_hearing_date,
         auth.uid(),h.id,h.version+1,case when h.published_at is not null then now() end)
  returning * into h;
  return h;
end $$;

revoke execute on function case_overview(uuid),
create_hearing(uuid, date, text, text, date, boolean),
amend_hearing(uuid, date, text, text, date),
submit_triage(jsonb),
request_update(uuid) from public,
anon;
grant execute on function case_overview(uuid),
create_hearing(uuid, date, text, text, date, boolean),
amend_hearing(uuid, date, text, text, date),
submit_triage(jsonb),
request_update(uuid) to authenticated;
