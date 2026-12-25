-- db/migrations/20261226000001_legal_statutes_catalog.sql
-- Metadata-only Bangladesh legal acts catalog for /cases/lookup (PR #83).
-- ADDITIVE ONLY — no existing table, policy, view or function changes.
-- PR #82's RPCs (lookup_case_by_number, create_client_case_from_record)
-- and every earlier RPC keep their exact signatures (no PGRST203
-- ambiguity possible: get_statutes_for_case_type is a unique name).
--
--   1. public.legal_acts — curated metadata catalog keyed by the numeric
--      bdlaws print id. NO statutory body text lives here (licensing
--      guard: the source dataset ships no open-license file, only embedded
--      Ministry of Law copyright notices — see PR #83 discussion). Only
--      titles, years, languages, source URLs, attribution, review flags
--      and amendment notes are stored.
--   2. public.case_type_statutes — relevance mapping of acts onto the six
--      PR #82 case_type values ('bail','criminal','family','property',
--      'labor','women_child').
--   3. public.legal_sections + public.case_legal_sections — schema-only
--      future hooks for grounded citations (PR #84). ZERO rows seeded by
--      this migration or the seed files; db/tests/legal_statutes_test.sql
--      asserts the empty-table invariant.
--   4. RLS mirrors 20261225000004_public_case_lookup.sql exactly: SELECT
--      for authenticated only, anon locked out, all write verbs revoked
--      from public/anon/authenticated. case_legal_sections reads flow
--      through the existing has_case_access() party predicate.
--   5. get_statutes_for_case_type(p_case_type, p_limit) — one JSON array
--      of whitelisted fields ordered relevance_rank asc, year desc.
--      Repo-style guard: a missing session raises 'session_required'
--      (never a fake empty list); an unknown/null case type returns '[]'.
--      Implemented in plpgsql (not pure SQL) precisely because the repo
--      precedent needs RAISE for the session guard.

-- =====================================================================
-- 1. legal_acts — metadata catalog (print-id primary key)
-- =====================================================================
create table if not exists public.legal_acts (
  id int primary key,
  title text not null check (char_length(btrim(title)) between 2 and 200),
  title_bn text check (title_bn is null or char_length(btrim(title_bn)) <= 200),
  year int not null check (year between 1790 and 2100),
  language text not null check (language in ('en', 'bn', 'mixed')),
  is_active boolean not null default true,
  needs_2026_review boolean not null default false,
  amendment_note_en text check (amendment_note_en is null
                                or char_length(amendment_note_en) <= 300),
  amendment_note_bn text check (amendment_note_bn is null
                                or char_length(amendment_note_bn) <= 300),
  source_url text not null
    check (source_url ~ '^https://bdlaws\.minlaw\.gov\.bd/act-print-[0-9]+\.html$'),
  source_attribution text not null
    default 'bdlaws.minlaw.gov.bd (metadata index)',
  fetched_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- Repo trigger convention (w4_w6_denial_matrix.sql asserts stamp_update on
-- every table carrying updated_at).
drop trigger if exists stamp_update on public.legal_acts;
create trigger stamp_update before update on public.legal_acts
  for each row execute function public.set_updated_at();

alter table public.legal_acts enable row level security;

drop policy if exists legal_acts_select_authenticated on public.legal_acts;
create policy legal_acts_select_authenticated
  on public.legal_acts for select
  using (auth.uid() is not null);

revoke insert, update, delete, truncate
  on table public.legal_acts
  from public, anon, authenticated;
revoke select
  on table public.legal_acts
  from anon;

-- =====================================================================
-- 2. case_type_statutes — act <-> case_type relevance mapping
-- =====================================================================
create table if not exists public.case_type_statutes (
  case_type text not null
    check (case_type in ('bail', 'criminal', 'family', 'property',
                         'labor', 'women_child')),
  act_id int not null
    references public.legal_acts (id) on delete cascade,
  relevance_rank smallint not null default 1
    check (relevance_rank >= 1),
  note_en text check (note_en is null or char_length(note_en) <= 300),
  note_bn text check (note_bn is null or char_length(note_bn) <= 300),
  primary key (case_type, act_id)
);

create index if not exists case_type_statutes_act_idx
  on public.case_type_statutes (act_id);

alter table public.case_type_statutes enable row level security;

drop policy if exists case_type_statutes_select_authenticated
  on public.case_type_statutes;
create policy case_type_statutes_select_authenticated
  on public.case_type_statutes for select
  using (auth.uid() is not null);

revoke insert, update, delete, truncate
  on table public.case_type_statutes
  from public, anon, authenticated;
revoke select
  on table public.case_type_statutes
  from anon;

-- =====================================================================
-- 3a. legal_sections — SCHEMA ONLY (zero rows; licensing guard).
--     FTS hook for PR #84 grounded citations. If the STORED generated
--     column is rejected by the target PG build for immutability reasons,
--     the fallback (trigger-maintained plain tsvector column) is applied
--     in a follow-up additive migration — never by editing this file.
-- =====================================================================
create table if not exists public.legal_sections (
  id bigint generated always as identity primary key,
  act_id int not null
    references public.legal_acts (id) on delete cascade,
  section_no text,
  heading text,
  body text not null,
  fts tsvector generated always as
    (to_tsvector('simple', coalesce(heading, '') || ' ' || body)) stored
);

create index if not exists legal_sections_fts_idx
  on public.legal_sections using gin (fts);
create index if not exists legal_sections_act_idx
  on public.legal_sections (act_id);

alter table public.legal_sections enable row level security;

drop policy if exists legal_sections_select_authenticated
  on public.legal_sections;
create policy legal_sections_select_authenticated
  on public.legal_sections for select
  using (auth.uid() is not null);

revoke insert, update, delete, truncate
  on table public.legal_sections
  from public, anon, authenticated;
revoke select
  on table public.legal_sections
  from anon;

-- =====================================================================
-- 3b. case_legal_sections — SCHEMA ONLY (zero rows). Reads gated by the
--     existing cases party helper; write RPC deferred to PR #84.
-- =====================================================================
create table if not exists public.case_legal_sections (
  case_id uuid not null
    references public.cases (id) on delete cascade,
  section_id bigint not null
    references public.legal_sections (id) on delete cascade,
  added_by_source text not null default 'user'
    check (added_by_source in ('user', 'ai_triage', 'cause_list')),
  primary key (case_id, section_id)
);

create index if not exists case_legal_sections_section_idx
  on public.case_legal_sections (section_id);

alter table public.case_legal_sections enable row level security;

drop policy if exists case_legal_sections_party_read
  on public.case_legal_sections;
create policy case_legal_sections_party_read
  on public.case_legal_sections for select
  using (public.has_case_access(case_id));

revoke insert, update, delete, truncate
  on table public.case_legal_sections
  from public, anon, authenticated;
revoke select
  on table public.case_legal_sections
  from anon;

-- =====================================================================
-- 4. get_statutes_for_case_type — whitelisted, ranked, clamped lookup.
-- =====================================================================
create or replace function public.get_statutes_for_case_type(
  p_case_type text,
  p_limit int default 6
)
returns jsonb
language plpgsql stable security definer
set search_path = public, extensions as $$
declare
  v_type text := nullif(btrim(coalesce(p_case_type, '')), '');
  v_limit int := least(greatest(coalesce(p_limit, 6), 1), 15);
begin
  -- Repo style (20261225000004 precedent): a missing session is an error,
  -- never a silent empty list that could be mistaken for "no statutes".
  if auth.uid() is null then
    raise exception 'session_required';
  end if;

  -- Unknown or null case types degrade to an empty array (the caller UI
  -- simply hides the section); valid types always answer from the catalog.
  if v_type is null
     or v_type not in ('bail', 'criminal', 'family', 'property',
                       'labor', 'women_child') then
    return '[]'::jsonb;
  end if;

  return coalesce(
    (select jsonb_agg(row_json order by relevance_rank asc, year desc)
       from (
         select jsonb_build_object(
                  'act_id', s.act_id,
                  'title', a.title,
                  'year', a.year,
                  'language', a.language,
                  'needs_2026_review', a.needs_2026_review,
                  'amendment_note_en', a.amendment_note_en,
                  'amendment_note_bn', a.amendment_note_bn,
                  'note_en', s.note_en,
                  'note_bn', s.note_bn,
                  'source_url', a.source_url,
                  'source_attribution', a.source_attribution
                ) as row_json,
                s.relevance_rank, a.year
           from public.case_type_statutes s
           join public.legal_acts a on a.id = s.act_id
          where s.case_type = v_type
            and a.is_active
          order by s.relevance_rank asc, a.year desc
          limit v_limit
       ) ranked),
    '[]'::jsonb
  );
end $$;

-- =====================================================================
-- 5. Grants — Supabase's ddl_command_end event trigger auto-grants
--     execute to anon/authenticated/service_role on every new function
--     (precedent: 20261225000002 §11, 20261225000004 §6), so revoke those
--     explicitly and grant authenticated only.
-- =====================================================================
revoke execute on function public.get_statutes_for_case_type(text, int)
  from public, anon, service_role;
grant execute on function public.get_statutes_for_case_type(text, int)
  to authenticated;