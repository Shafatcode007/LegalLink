-- The frozen 30-day purge retains the session but clears the input.
alter table public.ai_triage_sessions alter column input_redacted drop not null;

-- Register the remaining schedules specified by migration 016 (UTC).
select cron.schedule(
    'escalate_pending_checklists', '30 * * * *',
    'select public.escalate_pending_checklists()'
);
select cron.schedule(
    'purge_triage_inputs', '0 2 * * *',
    'select public.purge_triage_inputs()'
);
select cron.schedule(
    'send_overdue_invoice_reminders', '0 1 * * *',
    'select public.send_overdue_invoice_reminders()'
);
select cron.schedule(
    'annual_reverify_reminder', '0 3 * * *',
    'select public.annual_reverify_reminder()'
);

-- Serialize revocation with the final consent check at transaction end.
-- Shared locks allow concurrent edits. A pending revocation wins immediately.
create function public.check_sync_consent()
returns trigger language plpgsql security invoker set search_path = '' as $$
declare
  actor uuid := auth.uid();
  target uuid;
  targets uuid[];
begin
  if tg_table_name = 'consents' then
    perform pg_advisory_xact_lock(hashtextextended(old.case_id::text || old.advocate_id::text, 0));
    return new;
  end if;
  if actor is null then return null; end if;
  if tg_table_name = 'cases' then
    targets := array[new.id];
  elsif tg_table_name in ('invoice_items', 'payments') then
    select array_agg(i.case_id) into targets from public.invoices i
      where i.id in (new.invoice_id, old.invoice_id);
  else
    targets := array[new.case_id, old.case_id];
  end if;
  for target in select distinct unnest(targets) loop
    if target is null then continue; end if;
    if not pg_try_advisory_xact_lock_shared(hashtextextended(target::text || actor::text, 0))
      or exists (
        select 1 from public.consents c
        where c.case_id = target and c.advocate_id = actor and c.revoked_at is not null
          and not exists (
            select 1 from public.consents g
            where g.case_id = target and g.advocate_id = actor
              and g.revoked_at is null and g.granted_at > c.revoked_at
          )
      ) then
      raise exception 'consent_revoked' using errcode = '42501';
    end if;
  end loop;
  return null;
end $$;

revoke execute on function public.check_sync_consent() from public,
anon, authenticated;

create trigger lock_revocation before update of revoked_at on public.consents
for each row when (old.revoked_at is null and new.revoked_at is not null)
execute function public.check_sync_consent();

do $$
declare
  t text;
begin
  foreach t in array array['cases','hearings','documents','checklist_items',
    'ai_summaries','invoices','invoice_items','payments','ai_triage_sessions']
  loop
    execute format('create constraint trigger check_sync_consent
      after insert or update on public.%I deferrable initially deferred
      for each row execute function public.check_sync_consent()', t);
  end loop;
end $$;

-- Advance the version for server transitions as well as conditional edits.
-- record_payment already supplies the next version.
create function public.advance_write_version()
returns trigger language plpgsql security invoker set search_path = '' as $$
begin
  if tg_nargs > 0 then
    if new.version is distinct from old.version + 1 then
      raise exception 'conflict_stale_version';
    end if;
    return new;
  end if;
  if new.version = old.version then
    new.version := old.version + 1;
  elsif new.version is distinct from old.version + 1 then
    raise exception 'conflict_stale_version';
  end if;
  return new;
end $$;

revoke execute on function public.advance_write_version() from public,
anon, authenticated;

-- Explicit versions must be checked before automatic advancement.
create trigger a_check_version before update of version on public.invoices
for each row execute function public.advance_write_version('explicit');

create trigger a_check_version before update of version on public.ai_summaries
for each row execute function public.advance_write_version('explicit');

create trigger advance_write_version before update on public.invoices
for each row execute function public.advance_write_version();

create trigger advance_write_version before update on public.ai_summaries
for each row execute function public.advance_write_version();
