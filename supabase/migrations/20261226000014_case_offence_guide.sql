-- db/migrations/20261226000014_case_offence_guide.sql
-- Offence descriptions and punishments for /cases/lookup (additive).
--   1. offence_guide: plain-language summaries in English and Bangla. No
--      statutory text, so legal_sections stays empty (licensing guard).
--   2. cases.offence_id: the law section recorded for a case, if known.
--   3. get_offence_guide: the case's own section, plus common offences for a
--      case type. A case number alone never says which law applies.
--   4. set_case_offence: the client or the assigned advocate records it.
-- Rows come from seeds/offence_guide_seed.sql.

-- =====================================================================
-- 1. offence_guide
-- =====================================================================
create table if not exists public.offence_guide (
  id text primary key check (id ~ '^[0-9]+-[0-9A-Za-z-]+$'),
  case_type text not null
    check (case_type in ('bail', 'criminal', 'family', 'property',
                         'labor', 'women_child')),
  title_en text not null,
  title_bn text not null,
  description_en text not null,
  description_bn text not null,
  punishment_en text not null,
  punishment_bn text not null,
  law_title text not null,
  section text not null,
  source_url text not null
    check (source_url ~ '^https://bdlaws\.minlaw\.gov\.bd/act-print-[0-9]+\.html$'),
  source_as_of date not null,
  sort_order int not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

drop trigger if exists stamp_update on public.offence_guide;
create trigger stamp_update before update on public.offence_guide
  for each row execute function public.set_updated_at();

alter table public.offence_guide enable row level security;

drop policy if exists offence_guide_select_authenticated
  on public.offence_guide;
create policy offence_guide_select_authenticated
  on public.offence_guide for select
  using (auth.uid() is not null);

revoke insert, update, delete, truncate
  on table public.offence_guide
  from public, anon, authenticated;
revoke select on table public.offence_guide from anon;

-- =====================================================================
-- 2. The section recorded for a case
-- =====================================================================
alter table public.cases
  add column if not exists offence_id text
  references public.offence_guide (id) on delete set null;

-- =====================================================================
-- 3. get_offence_guide -> {"known": offence|null, "possible": [offence]}
--    No case type means every offence (used by the picker). A case the
--    caller cannot access yields known = null, exactly like no section.
-- =====================================================================
create or replace function public.get_offence_guide(
  p_case_type text default null,
  p_case_id uuid default null
)
returns jsonb
language plpgsql stable security definer
set search_path = public, extensions as $$
begin
  if auth.uid() is null then
    raise exception 'session_required';
  end if;
  return jsonb_build_object(
    'known', (
      select to_jsonb(o) - array['sort_order', 'created_at', 'updated_at']
        from public.cases c
        join public.offence_guide o on o.id = c.offence_id
       where c.id = p_case_id
         and public.has_case_access(c.id)
    ),
    'possible', coalesce((
      select jsonb_agg(
               to_jsonb(o) - array['sort_order', 'created_at', 'updated_at']
               order by o.sort_order)
        from public.offence_guide o
       where p_case_type is null or o.case_type = p_case_type
    ), '[]'::jsonb)
  );
end $$;

-- =====================================================================
-- 4. set_case_offence: null clears the section.
-- =====================================================================
create or replace function public.set_case_offence(
  p_case_id uuid,
  p_offence_id text
)
returns void
language plpgsql volatile security definer
set search_path = public, extensions as $$
declare
  v_uid uuid := auth.uid();
  v_state public.case_state;
begin
  if v_uid is null then
    raise exception 'session_required';
  end if;
  select c.state into v_state
    from public.cases c
   where c.id = p_case_id
     and (c.client_id = v_uid or c.advocate_id = v_uid)
   for update;
  if not found then
    raise exception 'case_not_found';
  end if;
  if v_state in ('closed', 'archived') then
    raise exception 'case_closed';
  end if;
  if p_offence_id is not null and not exists (
    select 1 from public.offence_guide where id = p_offence_id
  ) then
    raise exception 'offence_not_found';
  end if;
  update public.cases set offence_id = p_offence_id where id = p_case_id;
end $$;

-- =====================================================================
-- 5. Grants (Supabase auto-grants execute on new functions; undo that).
-- =====================================================================
revoke execute on function public.get_offence_guide(text, uuid)
  from public, anon, service_role;
grant execute on function public.get_offence_guide(text, uuid)
  to authenticated;
revoke execute on function public.set_case_offence(uuid, text)
  from public, anon, service_role;
grant execute on function public.set_case_offence(uuid, text)
  to authenticated;
