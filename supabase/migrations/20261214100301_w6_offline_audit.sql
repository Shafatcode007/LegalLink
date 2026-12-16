-- Server receipt time wins. Offline writers cannot forge a future updated_at.
do $$
declare
  t text;
begin
  foreach t in array array['profiles','advocates','sos_requests','cases','consents',
    'hearings','ai_summaries','invoices','invoice_items','payments','checklist_templates',
    'checklist_items','documents','notifications','invoice_counters','ai_triage_sessions']
  loop
    execute format('alter table public.%I add column if not exists updated_at timestamptz not null default now()',t);
    execute format('create trigger stamp_update before update on public.%I for each row execute function public.set_updated_at()',t);
  end loop;
end $$;

-- Only ordinary fields can be replayed. A stale edit returns the current row
-- so the caller can refresh. JSON objects replace the entire previous value.
create function sync_case_details(
    p_case_id uuid, p_changed_at timestamptz, p_fields jsonb
)
returns cases language plpgsql security invoker set search_path = public,
extensions as $$
declare
  c cases;
begin
  if p_changed_at is null or jsonb_typeof(p_fields) is distinct from 'object'
    or p_fields - array['court','district','case_number','parties'] <> '{}'::jsonb
  then raise exception 'invalid_sync_payload'; end if;
  select * into c from cases where id = p_case_id and advocate_id = auth.uid() for update;
  if not found then raise exception 'not_case_advocate'; end if;
  if p_changed_at <= c.updated_at then return c; end if;
  update cases set court = case when p_fields ? 'court' then p_fields->>'court' else court end,
    district = case when p_fields ? 'district' then p_fields->>'district' else district end,
    case_number = case when p_fields ? 'case_number' then p_fields->>'case_number' else case_number end,
    parties = coalesce(p_fields->'parties',parties)
    where id = c.id returning * into c;
  return c;
end $$;

-- A deletion is conditional on the exact last-seen server version. The existing
-- documents policy hides tombstones, so expose only IDs and times to parties.
revoke delete on documents from authenticated, anon;
create function sync_document_delete(
    p_document_id uuid, p_expected_updated_at timestamptz
)
returns timestamptz language plpgsql security definer set search_path = public,
extensions as $$
declare
  d documents;
begin
  select * into d from documents where id = p_document_id and uploaded_by = auth.uid()
    and has_case_access(case_id) for update;
  if not found then raise exception 'document_access_denied'; end if;
  if d.deleted_at is not null then return d.deleted_at; end if;
  if d.updated_at is distinct from p_expected_updated_at or d.status <> 'uploaded'
    then raise exception 'sync_conflict'; end if;
  update documents set deleted_at = now() where id = d.id;
  return now();
end $$;

create function document_tombstones(p_case_id uuid, p_since timestamptz)
returns table (document_id uuid, deleted_at timestamptz)
language sql stable security definer set search_path = public, extensions as $$
  select d.id,d.deleted_at from documents d where d.case_id = p_case_id
    and has_case_access(p_case_id) and d.deleted_at >= p_since;
$$;
revoke execute on function sync_case_details(uuid, timestamptz, jsonb),
sync_document_delete(uuid, timestamptz),
document_tombstones(uuid, timestamptz) from public,
anon;
grant execute on function sync_case_details(uuid, timestamptz, jsonb),
sync_document_delete(uuid, timestamptz),
document_tombstones(uuid, timestamptz) to authenticated;

create view admin_audit_events with (security_invoker = true) as
select
    id,
    actor_id,
    actor_role,
    action,
    entity,
    entity_id,
    metadata,
    created_at
from audit_logs
where is_admin();
revoke all on admin_audit_events from public, anon;
grant select on admin_audit_events to authenticated;


-- Replay a draft edit as a successor. Retrying the same predecessor cannot
-- overwrite the latest hearing or silently change published history.
create function sync_hearing_draft(
    p_hearing_id uuid, p_changed_at timestamptz, p_hearing_date date,
    p_court text,
    p_notes text,
    p_next_date date,
    p_publish boolean default false
)
returns hearings language plpgsql security definer
set search_path = public, extensions as $$
declare
  h hearings;
begin
  select x.* into h from hearings x join cases c on x.case_id = c.id
    where x.id = p_hearing_id and c.advocate_id = auth.uid() for update of x;
  if not found then raise exception 'not_case_advocate'; end if;
  if h.published_at is not null or p_changed_at is null or exists (
    select 1 from hearings where supersedes_id = h.id
  ) then raise exception 'sync_conflict'; end if;
  if p_changed_at <= h.updated_at then return h; end if;
  insert into hearings(case_id,hearing_date,court,outcome_notes,next_hearing_date,
                       entered_by,supersedes_id,version,published_at)
  values(h.case_id,p_hearing_date,p_court,p_notes,p_next_date,auth.uid(),h.id,
         h.version+1,case when p_publish then now() end) returning * into h;
  return h;
end $$;
revoke execute on function sync_hearing_draft(
    uuid, timestamptz, date, text, text, date, boolean
) from public, anon;
grant execute on function sync_hearing_draft(
    uuid, timestamptz, date, text, text, date, boolean
) to authenticated;
