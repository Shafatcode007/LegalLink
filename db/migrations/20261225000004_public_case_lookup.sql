-- db/migrations/20261225000004_public_case_lookup.sql
-- Case Number Lookup (/cases/lookup) backend — ADDITIVE ONLY. No existing
-- table, policy, view or function semantics change; PR #79 RPC signatures
-- (create_client_case, request_advocate, request_advocate_with_new_case,
-- advocate_search_v2) stay untouched so live builds keep working (no
-- PostgREST overload ambiguity / PGRST203 can arise).
--
--   1. public.normalize_case_number(text) — deterministic, immutable
--      normalizer shared by every lookup path:
--        * NULL input -> NULL;
--        * Bangla digits ০-৯ mapped to 0-9;
--        * trimmed, internal whitespace collapsed to single spaces;
--        * spaces immediately around '-' and '/' removed;
--        * ASCII upper().
--      Worked rule: '  gr  ১২৪ / ২০২৬ ' -> 'GR 124/2026'. A separator
--      between letters and digits survives as one space unless it touches
--      '-' or '/'; separators are never inserted where none existed.
--   2. public.public_case_records — a NON-PII, historical/public cause-list
--      snapshot. Zero client_id, phone, NID, lawyer notes or private
--      document links (enforced by column list + reviewed in
--      db/tests/case_lookup_test.sql). SELECT-only for authenticated;
--      all mutations revoked from public/anon/authenticated. There is NO
--      live Bangladesh court API for the MVP (PRD §18 / TRD §20): demo rows
--      are flagged is_demo_seed = true and must always be presented as such.
--   3. public.cases gains an OPTIONAL nullable public_record_id link (FK,
--      on delete set null). Existing rows are unaffected (nullable).
--   4. Two new security-definer RPCs (granted to authenticated only):
--        lookup_case_by_number — 3-tier privacy-safe lookup:
--          Tier 1 own case (never another user's row),
--          Tier 2 public snapshot records,
--          Tier 3 not_found with an editable prefix-based type hint.
--          Anti-enumeration invariant: looking up another user's private
--          case number yields the identical not_found payload.
--        create_client_case_from_record — atomic wrapper that calls the
--          UNCHANGED create_client_case and links public_record_id.
--
-- Seed: six synthetic demo snapshots (one per case type,
-- is_demo_seed = true, source_name 'Demo Public Cause-List Snapshot') are
-- appended to db/seed.sql / supabase/seed.sql. Zero real PII.

-- =====================================================================
-- 1. Normalization helper (pure text transform; security invoker).
-- =====================================================================
create or replace function public.normalize_case_number(p_input text)
returns text
language sql
immutable
set search_path = public, extensions as $$
  select case
    when p_input is null then null
    else upper(
      regexp_replace(
        regexp_replace(
          btrim(translate(p_input, '০১২৩৪৫৬৭৮৯', '0123456789')),
          '[[:space:]]+', ' ', 'g'
        ),
        '[[:space:]]*([-/])[[:space:]]*', '\1', 'g'
      )
    )
  end;
$$;

-- =====================================================================
-- 2. public_case_records — public/historical snapshot, no PII columns.
-- =====================================================================
create table if not exists public.public_case_records (
  id uuid primary key default gen_random_uuid(),
  case_number text not null
    check (char_length(trim(case_number)) between 2 and 80),
  case_number_norm text not null,
  case_type text not null
    check (case_type in ('bail', 'criminal', 'family', 'property',
                         'labor', 'women_child')),
  court text not null,
  district text not null,
  filing_year int
    check (filing_year is null or filing_year between 1971 and 2100),
  status_label_bn text not null,
  status_label_en text not null,
  last_hearing_date date,
  next_hearing_date date,
  source_name text not null,
  synced_at timestamptz not null default now(),
  is_demo_seed boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists public_case_records_lookup_idx
  on public.public_case_records (case_number_norm, district);

-- Repo trigger convention (w4_w6_denial_matrix.sql asserts stamp_update on
-- every table carrying updated_at).
drop trigger if exists stamp_update on public.public_case_records;
create trigger stamp_update before update on public.public_case_records
  for each row execute function public.set_updated_at();

alter table public.public_case_records enable row level security;

drop policy if exists public_case_records_select_authenticated
  on public.public_case_records;
create policy public_case_records_select_authenticated
  on public.public_case_records for select
  using (auth.uid() is not null);

-- Supabase default privileges would otherwise let anon/authenticated write;
-- same precedent as 20261225000002_client_advocate_requests.sql. Anon loses
-- even SELECT: the table is only meaningful inside authenticated sessions.
revoke insert, update, delete, truncate
  on table public.public_case_records
  from public, anon, authenticated;
revoke select
  on table public.public_case_records
  from anon;

-- =====================================================================
-- 3. Optional link column on cases (additive; nullable; FK set null).
-- =====================================================================
alter table public.cases
  add column if not exists public_record_id uuid
  references public.public_case_records (id) on delete set null;

-- =====================================================================
-- 4. lookup_case_by_number — 3-tier, privacy-safe, anti-enumeration.
-- =====================================================================
create or replace function public.lookup_case_by_number(
  p_case_number text,
  p_district text default null,
  p_court text default null
)
returns jsonb
language plpgsql stable security definer
set search_path = public, extensions as $$
declare
  v_uid uuid := auth.uid();
  v_raw text := btrim(coalesce(p_case_number, ''));
  v_norm text;
  v_district text := nullif(btrim(coalesce(p_district, '')), '');
  v_court text := nullif(btrim(coalesce(p_court, '')), '');
  v_own public.cases;
  v_records jsonb;
  v_suggestion text;
begin
  if v_uid is null then
    raise exception 'session_required';
  end if;
  if char_length(v_raw) < 2 or char_length(v_raw) > 80 then
    raise exception 'invalid_case_number';
  end if;
  v_norm := public.normalize_case_number(p_case_number);

  -- Tier 1: the CALLER'S OWN cases only — client_id is pinned to auth.uid(),
  -- so another user's private case_number can never surface here.
  select c.* into v_own
    from public.cases c
   where c.client_id = v_uid
     and public.normalize_case_number(c.case_number) = v_norm
     and (v_district is null
          or lower(btrim(c.district)) = lower(v_district))
     and (v_court is null
          or lower(btrim(c.court)) = lower(v_court))
   order by c.created_at desc
   limit 1;
  if found then
    return jsonb_build_object(
      'match_source', 'own_case',
      'normalized_case_number', v_norm,
      'own_case_id', v_own.id,
      'own_case_type', v_own.case_type,
      'own_case_district', v_own.district,
      'own_case_court', v_own.court,
      'own_case_state', v_own.state,
      'public_records', '[]'::jsonb,
      'suggested_case_type', null
    );
  end if;

  -- Tier 2: non-PII public snapshot rows (explicit column whitelist below;
  -- no client_id / phone / nid / notes keys can ever leak because they do
  -- not exist on this table).
  select coalesce(jsonb_agg(row_json order by synced_at desc),
                  '[]'::jsonb)
    into v_records
    from (
      select jsonb_build_object(
               'id', r.id,
               'case_number', r.case_number,
               'case_type', r.case_type,
               'court', r.court,
               'district', r.district,
               'filing_year', r.filing_year,
               'status_label_bn', r.status_label_bn,
               'status_label_en', r.status_label_en,
               'last_hearing_date', r.last_hearing_date,
               'next_hearing_date', r.next_hearing_date,
               'source_name', r.source_name,
               'synced_at', r.synced_at,
               'is_demo_seed', r.is_demo_seed
             ) as row_json,
             r.synced_at
        from public.public_case_records r
       where r.case_number_norm = v_norm
         and (v_district is null
              or lower(btrim(r.district)) = lower(v_district))
         and (v_court is null
              or lower(btrim(r.court)) = lower(v_court))
       order by r.synced_at desc
       limit 10
    ) sub;
  if jsonb_array_length(v_records) > 0 then
    return jsonb_build_object(
      'match_source', 'public_record',
      'normalized_case_number', v_norm,
      'own_case_id', null,
      'public_records', v_records,
      'suggested_case_type', null
    );
  end if;

  -- Tier 3: not found. The payload is IDENTICAL whether the number belongs
  -- to someone else's private case or never existed (anti-enumeration).
  -- suggested_case_type is a documented, editable prefix hint only:
  --   GR|CR -> criminal, FC -> family, TS -> property, LC -> labor,
  --   NARI|WC -> women_child, anything else -> null.
  v_suggestion := case
    when v_norm ~ '^(GR|CR)' then 'criminal'
    when v_norm ~ '^FC' then 'family'
    when v_norm ~ '^TS' then 'property'
    when v_norm ~ '^LC' then 'labor'
    when v_norm ~ '^(NARI|WC)' then 'women_child'
    else null
  end;
  return jsonb_build_object(
    'match_source', 'not_found',
    'normalized_case_number', v_norm,
    'own_case_id', null,
    'public_records', '[]'::jsonb,
    'suggested_case_type', v_suggestion
  );
end $$;

-- =====================================================================
-- 5. create_client_case_from_record — atomic "add snapshot to my cases".
--    Wraps (does NOT alter) the unchanged create_client_case RPC.
-- =====================================================================
create or replace function public.create_client_case_from_record(
  p_public_record_id uuid,
  p_description text default null
)
returns public.cases
language plpgsql volatile security definer
set search_path = public, extensions as $$
declare
  v_uid uuid := auth.uid();
  v_rec public.public_case_records;
  v_case public.cases;
begin
  if v_uid is null then
    raise exception 'session_required';
  end if;

  select * into v_rec
    from public.public_case_records
   where id = p_public_record_id;
  if not found then
    raise exception 'public_record_not_found';
  end if;

  v_case := public.create_client_case(
    v_rec.case_type, v_rec.case_number, v_rec.district, v_rec.court,
    p_description
  );

  update public.cases
     set public_record_id = v_rec.id
   where id = v_case.id
   returning * into v_case;

  return v_case;
end $$;

-- =====================================================================
-- 6. Grants — Supabase's ddl_command_end event trigger auto-grants
--     execute to anon/authenticated/service_role on every new function
--     (precedent: 20261022000001_accept_sos_rpc.sql, 20261225000002 §11),
--     so revoke those explicitly and grant authenticated only.
-- =====================================================================
revoke execute on function public.normalize_case_number(text)
  from public, anon, service_role;
grant execute on function public.normalize_case_number(text)
  to authenticated;

revoke execute on function public.lookup_case_by_number(text, text, text)
  from public, anon, service_role;
grant execute on function public.lookup_case_by_number(text, text, text)
  to authenticated;

revoke execute on function public.create_client_case_from_record(uuid, text)
  from public, anon, service_role;
grant execute on function public.create_client_case_from_record(uuid, text)
  to authenticated;