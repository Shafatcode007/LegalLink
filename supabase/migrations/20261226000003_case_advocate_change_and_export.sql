-- db/migrations/20261226000003_case_advocate_change_and_export.sql
-- Client-side Remove / Change Lawyer (fee-gated) + Case Details export
-- backend. ADDITIVE ONLY — no existing table, policy, view or function
-- changes; PR #82 RPC signatures (normalize_case_number,
-- lookup_case_by_number, create_client_case_from_record) stay untouched so
-- no PostgREST overload ambiguity (PGRST203) can arise.
--
--   1. public.case_advocate_history — immutable audit trail of advocate
--      removals / change initiations (fee-clearance snapshot at action
--      time). SELECT for the case party, the REMOVED advocate (engagement
--      history without current case access), or admin; every write verb
--      revoked (rows are only ever inserted by remove_case_advocate below).
--   2. public.case_export_logs — lightweight export audit trail. NO case
--      body / PII duplicated; only who exported what format + sections.
--   3. public.case_fee_status_summary(p_case_id, p_advocate_id) — PRIVATE
--      internal helper (execute revoked from public/anon/authenticated/
--      service_role; only the owning security-definer RPCs call it).
--      Single source of truth for the invoice fee buckets so the status
--      RPC and the removal gate can never drift:
--        paid   buckets: state = 'paid'
--        unpaid buckets: state in ('draft','sent','partially_paid','overdue')
--        ignored:        state = 'void'  (void invoices never gate)
--      paid_total   = sum(total_bdt) of paid invoices.
--      unpaid_total = sum(greatest(total_bdt - paid_bdt, 0)) of unpaid
--                     invoices (outstanding balance, incl. partials).
--   4. public.get_case_advocate_fee_status(p_case_id) — owner/admin-only
--      JSON whitelist: fee clearance + can_remove + blocking_reason.
--   5. public.remove_case_advocate(p_case_id, p_reason, p_intent) —
--      client-owner-only, row-locked (FOR UPDATE) fee re-check in the SAME
--      transaction, immutable history insert, cases.advocate_id -> NULL,
--      pending advocate_requests to the removed advocate -> 'cancelled'
--      (accepted/rejected/cancelled/expired rows are historical facts and
--      stay untouched), audit_logs entry. NEVER deletes cases/invoices/
--      payments/hearings/documents.
--   6. public.get_case_export_bundle(p_case_id) — explicit non-PII JSON
--      dossier source for the client's Download & Share feature. Metadata
--      only: no storage paths, no txn ids, no phone/email/NID, and NO
--      legal_sections body text (licensing guard — statutes come from the
--      PR #83 metadata-only catalog via get_statutes_for_case_type).
--   7. public.record_case_export(p_case_id, p_format, p_included_sections)
--      — best-effort export logging (returns the log uuid).
--
-- Phase 0 schema facts this migration is written against (audited):
--   cases.state is the case_state enum ('created','active','closed',
--   'archived'); the unassigned-open state is 'created' (cases_client_write
--   + request_advocate invariants). Removal downgrades 'active' -> 'created'
--   only; closed/archived rows keep their state.
--   cases.advocate_id FKs profiles(id) — history.previous_advocate_id uses
--   the same target.
--   advocate_requests.status is the advocate_request_state enum
--   ('pending','accepted','rejected','cancelled','expired').
--   No client-entered case field is unpersisted: create_client_case stores
--   case_number/case_type/district/court as columns and description inside
--   parties->>'description'; filing/next-hearing dates live on hearings.
--   Hence NO new columns on public.cases are required.

-- =====================================================================
-- 1. case_advocate_history — immutable audit trail
-- =====================================================================
create table if not exists public.case_advocate_history (
  id uuid primary key default gen_random_uuid(),
  case_id uuid not null references public.cases (id) on delete cascade,
  previous_advocate_id uuid not null references public.profiles (id),
  action text not null
    check (action in ('removed', 'change_initiated')),
  reason text
    check (reason is null or char_length(btrim(reason)) <= 500),
  fee_status text not null
    check (fee_status in ('all_paid', 'no_invoices_issued')),
  paid_invoice_count int not null default 0
    check (paid_invoice_count >= 0),
  paid_total numeric(12, 2) not null default 0
    check (paid_total >= 0),
  -- Invariant: a removal is only ever recorded when nothing is unpaid.
  unpaid_invoice_count int not null default 0
    check (unpaid_invoice_count = 0),
  currency text not null default 'BDT',
  acted_by uuid not null,
  created_at timestamptz not null default now()
);

create index if not exists case_advocate_history_case_idx
  on public.case_advocate_history (case_id, created_at desc);

alter table public.case_advocate_history enable row level security;

-- The removed advocate keeps engagement history (their own rows) WITHOUT
-- current case access: has_case_access() goes false once cases.advocate_id
-- is NULL, so previous_advocate_id = auth.uid() is the deliberate second
-- leg. Admin is already covered inside has_case_access(); listed
-- explicitly for readability.
drop policy if exists case_advocate_history_party_read
  on public.case_advocate_history;
create policy case_advocate_history_party_read
  on public.case_advocate_history for select
  using (
    public.has_case_access(case_id)
    or previous_advocate_id = auth.uid()
    or public.is_admin()
  );

-- Supabase default privileges would otherwise let anon/authenticated write;
-- same precedent as 20261225000002_client_advocate_requests.sql. Anon loses
-- even SELECT.
revoke insert, update, delete, truncate
  on table public.case_advocate_history
  from public, anon, authenticated;
revoke select
  on table public.case_advocate_history
  from anon;

-- =====================================================================
-- 2. case_export_logs — export audit trail (no case body / PII)
-- =====================================================================
create table if not exists public.case_export_logs (
  id uuid primary key default gen_random_uuid(),
  case_id uuid not null references public.cases (id) on delete cascade,
  exported_by uuid not null,
  export_format text not null
    check (export_format in ('html', 'txt', 'print_pdf')),
  included_sections text[] not null default '{}',
  created_at timestamptz not null default now()
);

create index if not exists case_export_logs_case_idx
  on public.case_export_logs (case_id, created_at desc);

alter table public.case_export_logs enable row level security;

drop policy if exists case_export_logs_party_read
  on public.case_export_logs;
create policy case_export_logs_party_read
  on public.case_export_logs for select
  using (public.has_case_access(case_id));

revoke insert, update, delete, truncate
  on table public.case_export_logs
  from public, anon, authenticated;
revoke select
  on table public.case_export_logs
  from anon;

-- =====================================================================
-- 3. case_fee_status_summary — PRIVATE fee-bucket helper (single source
--    of truth; execute revoked from every role except the owner, who is
--    the security-definer RPCs below).
-- =====================================================================
create or replace function public.case_fee_status_summary(
  p_case_id uuid,
  p_advocate_id uuid
)
returns jsonb
language sql stable security definer
set search_path = public, extensions as $$
  select case
    when p_advocate_id is null then jsonb_build_object(
      'has_advocate', false,
      'paid_invoice_count', 0,
      'paid_total', 0,
      'unpaid_invoice_count', 0,
      'unpaid_total', 0,
      'currency', 'BDT',
      'fee_status', 'no_advocate'
    )
    else (
      with buckets as (
        select
          count(*) filter (where state = 'paid') as paid_count,
          coalesce(
            sum(total_bdt) filter (where state = 'paid'), 0
          ) as paid_total,
          count(*) filter (
            where state in ('draft', 'sent', 'partially_paid', 'overdue')
          ) as unpaid_count,
          coalesce(
            sum(greatest(total_bdt - paid_bdt, 0)) filter (
              where state in ('draft', 'sent', 'partially_paid', 'overdue')
            ), 0
          ) as unpaid_total
        from public.invoices
        where case_id = p_case_id
          and advocate_id = p_advocate_id
      )
      select jsonb_build_object(
        'has_advocate', true,
        'paid_invoice_count', paid_count,
        'paid_total', paid_total,
        'unpaid_invoice_count', unpaid_count,
        'unpaid_total', unpaid_total,
        'currency', 'BDT',
        'fee_status', case
          when unpaid_count > 0 then 'unpaid_fees'
          when paid_count > 0 then 'all_paid'
          else 'no_invoices_issued'
        end
      )
      from buckets
    )
  end;
$$;

revoke execute on function public.case_fee_status_summary(uuid, uuid)
  from public, anon, authenticated, service_role;

-- =====================================================================
-- 4. get_case_advocate_fee_status — owner/admin-only fee clearance read.
-- =====================================================================
create or replace function public.get_case_advocate_fee_status(
  p_case_id uuid
)
returns jsonb
language plpgsql stable security definer
set search_path = public, extensions as $$
declare
  v_uid uuid := auth.uid();
  v_case public.cases;
  v_summary jsonb;
  v_fee_status text;
  v_advocate_name text;
begin
  if v_uid is null then
    raise exception 'session_required' using errcode = '42501';
  end if;

  select c.* into v_case
    from public.cases c
   where c.id = p_case_id;
  -- Anti-enumeration: a missing case and somebody else's case yield the
  -- identical denial (billing status must never leak to third parties).
  if not found or (v_case.client_id <> v_uid and not public.is_admin()) then
    raise exception 'forbidden' using errcode = '42501';
  end if;

  if v_case.advocate_id is null then
    return jsonb_build_object(
      'case_id', v_case.id,
      'has_advocate', false,
      'advocate_id', null,
      'advocate_display_name', null,
      'paid_invoice_count', 0,
      'paid_total', 0,
      'unpaid_invoice_count', 0,
      'unpaid_total', 0,
      'currency', 'BDT',
      'fee_status', 'no_advocate',
      'can_remove', false,
      'blocking_reason', 'no_advocate'
    );
  end if;

  v_summary := public.case_fee_status_summary(v_case.id, v_case.advocate_id);
  v_fee_status := v_summary->>'fee_status';

  select p.full_name into v_advocate_name
    from public.profiles p
   where p.id = v_case.advocate_id;

  return jsonb_build_object(
    'case_id', v_case.id,
    'has_advocate', true,
    'advocate_id', v_case.advocate_id,
    'advocate_display_name', v_advocate_name,
    'paid_invoice_count', (v_summary->>'paid_invoice_count')::int,
    'paid_total', v_summary->'paid_total',
    'unpaid_invoice_count', (v_summary->>'unpaid_invoice_count')::int,
    'unpaid_total', v_summary->'unpaid_total',
    'currency', 'BDT',
    'fee_status', v_fee_status,
    'can_remove', v_fee_status in ('all_paid', 'no_invoices_issued'),
    'blocking_reason', case
      when v_fee_status = 'unpaid_fees' then 'unpaid_advocate_fees'
      else null
    end
  );
end $$;

-- =====================================================================
-- 5. remove_case_advocate — fee-gated, row-locked removal / change.
-- =====================================================================
create or replace function public.remove_case_advocate(
  p_case_id uuid,
  p_reason text default null,
  p_intent text default 'removed'
)
returns jsonb
language plpgsql volatile security definer
set search_path = public, extensions as $$
declare
  v_uid uuid := auth.uid();
  v_case public.cases;
  v_summary jsonb;
  v_reason text := nullif(btrim(coalesce(p_reason, '')), '');
  v_prev_advocate uuid;
  v_paid_count int;
  v_paid_total numeric(12, 2);
  v_unpaid_count int;
  v_fee_status text;
  v_new_state public.case_state;
  v_removed_at timestamptz := now();
begin
  if v_uid is null then
    raise exception 'session_required' using errcode = '42501';
  end if;
  if p_intent not in ('removed', 'change_initiated') then
    raise exception 'invalid_intent' using errcode = '22023';
  end if;
  if v_reason is not null and char_length(v_reason) > 500 then
    raise exception 'reason_too_long' using errcode = '22023';
  end if;

  -- Row lock FIRST: the fee re-check below runs in the same transaction,
  -- so a concurrent payment/assignment cannot race the gate.
  select * into v_case
    from public.cases
   where id = p_case_id
     for update;
  if not found then
    raise exception 'case_not_found' using errcode = 'P0002';
  end if;
  -- Strictly the case owner (admin override deliberately NOT granted —
  -- removal is a client right).
  if v_case.client_id <> v_uid then
    raise exception 'forbidden' using errcode = '42501';
  end if;
  if v_case.advocate_id is null then
    raise exception 'no_advocate_assigned' using errcode = 'P0001';
  end if;

  v_summary := public.case_fee_status_summary(v_case.id, v_case.advocate_id);
  v_unpaid_count := (v_summary->>'unpaid_invoice_count')::int;
  if v_unpaid_count > 0 then
    raise exception 'unpaid_advocate_fees'
      using errcode = 'P0001',
            detail = format('unpaid_count=%s;unpaid_total=%s',
                            v_unpaid_count, v_summary->>'unpaid_total');
  end if;

  v_paid_count := (v_summary->>'paid_invoice_count')::int;
  v_paid_total := (v_summary->>'paid_total')::numeric(12, 2);
  v_fee_status := case
    when v_paid_count > 0 then 'all_paid'
    else 'no_invoices_issued'
  end;
  v_prev_advocate := v_case.advocate_id;

  insert into public.case_advocate_history
    (case_id, previous_advocate_id, action, reason, fee_status,
     paid_invoice_count, paid_total, unpaid_invoice_count, currency,
     acted_by)
  values
    (v_case.id, v_prev_advocate, p_intent, v_reason, v_fee_status,
     v_paid_count, v_paid_total, 0, 'BDT', v_uid);

  -- Pending requests to the removed advocate close cleanly. Accepted /
  -- rejected / cancelled / expired rows are historical facts and stay.
  update public.advocate_requests
     set status = 'cancelled',
         rejection_reason = 'advocate_removed_by_client',
         responded_at = v_removed_at
   where case_id = v_case.id
     and advocate_id = v_prev_advocate
     and status = 'pending';

  -- Unassigned-open invariant: 'created'. Closed/archived cases keep state.
  v_new_state := case
    when v_case.state in ('created', 'active')
      then 'created'::public.case_state
    else v_case.state
  end;

  update public.cases
     set advocate_id = null,
         state = v_new_state,
         updated_at = v_removed_at
   where id = v_case.id;

  insert into public.audit_logs
    (actor_id, actor_role, action, entity, entity_id, metadata)
  values
    (v_uid, 'client', 'case.advocate_removed', 'cases', v_case.id,
     jsonb_build_object(
       'intent', p_intent,
       'previous_advocate_id', v_prev_advocate,
       'fee_status', v_fee_status,
       'paid_invoice_count', v_paid_count,
       'paid_total', v_paid_total,
       'new_state', v_new_state
     ));

  return jsonb_build_object(
    'case_id', v_case.id,
    'previous_advocate_id', v_prev_advocate,
    'new_state', v_new_state,
    'fee_status', v_fee_status,
    'paid_invoice_count', v_paid_count,
    'paid_total', v_paid_total,
    'currency', 'BDT',
    'removed_at', v_removed_at
  );
end $$;

-- =====================================================================
-- 6. get_case_export_bundle — explicit non-PII dossier source.
--    Whitelist only: no storage_path, no txn_id, no phone/email/NID,
--    no legal_sections body text.
-- =====================================================================
create or replace function public.get_case_export_bundle(p_case_id uuid)
returns jsonb
language plpgsql stable security definer
set search_path = public, extensions as $$
declare
  v_uid uuid := auth.uid();
  v_case public.cases;
  v_advocate_name text;
  v_summary jsonb;
  v_history jsonb;
  v_hearings jsonb;
  v_documents jsonb;
begin
  if v_uid is null then
    raise exception 'session_required' using errcode = '42501';
  end if;
  if not public.has_case_access(p_case_id) then
    raise exception 'forbidden' using errcode = '42501';
  end if;

  select c.* into v_case
    from public.cases c
   where c.id = p_case_id;
  if not found then
    raise exception 'case_not_found' using errcode = 'P0002';
  end if;

  if v_case.advocate_id is not null then
    select p.full_name into v_advocate_name
      from public.profiles p
     where p.id = v_case.advocate_id;
  end if;

  select coalesce(jsonb_agg(row_json order by created_at desc), '[]'::jsonb)
    into v_history
    from (
      select jsonb_build_object(
               'created_at', h.created_at,
               'action', h.action,
               'fee_status', h.fee_status,
               'paid_invoice_count', h.paid_invoice_count,
               'paid_total', h.paid_total,
               'currency', h.currency
             ) as row_json,
             h.created_at
        from public.case_advocate_history h
       where h.case_id = p_case_id
    ) sub;

  -- Client-visible hearing chain only: published rows, current (non
  -- amended) versions — mirrors hearings_client_read RLS.
  select coalesce(jsonb_agg(row_json order by hearing_date asc), '[]'::jsonb)
    into v_hearings
    from (
      select jsonb_build_object(
               'hearing_date', h.hearing_date,
               'court', h.court,
               'outcome_notes', h.outcome_notes,
               'next_hearing_date', h.next_hearing_date
             ) as row_json,
             h.hearing_date
        from public.hearings h
       where h.case_id = p_case_id
         and h.published_at is not null
         and h.is_amended = false
    ) sub;

  -- Metadata only: never storage_path / local_ref (signed-URL material).
  select coalesce(jsonb_agg(row_json order by created_at asc), '[]'::jsonb)
    into v_documents
    from (
      select jsonb_build_object(
               'doc_type', d.doc_type,
               'mime_type', d.mime_type,
               'size_bytes', d.size_bytes,
               'status', d.status,
               'created_at', d.created_at
             ) as row_json,
             d.created_at
        from public.documents d
       where d.case_id = p_case_id
         and d.deleted_at is null
    ) sub;

  v_summary := public.case_fee_status_summary(v_case.id, v_case.advocate_id);

  return jsonb_build_object(
    'case', jsonb_build_object(
      'id', v_case.id,
      'case_number', v_case.case_number,
      'case_number_normalized',
        public.normalize_case_number(v_case.case_number),
      'case_type', v_case.case_type,
      'state', v_case.state,
      'district', v_case.district,
      'court', v_case.court,
      'description', v_case.parties->>'description',
      'created_at', v_case.created_at,
      'updated_at', v_case.updated_at,
      'public_record_id', v_case.public_record_id
    ),
    'advocate_status', jsonb_build_object(
      'current_advocate_name', v_advocate_name,
      'history', v_history
    ),
    'hearings', v_hearings,
    'documents', v_documents,
    'invoices_summary', jsonb_build_object(
      'paid_count', v_summary->'paid_invoice_count',
      'paid_total', v_summary->'paid_total',
      'unpaid_count', v_summary->'unpaid_invoice_count',
      'unpaid_total', v_summary->'unpaid_total',
      'currency', 'BDT',
      'fee_clearance_status', v_summary->>'fee_status'
    ),
    -- PR #83 metadata-only catalog; legal_sections body text is NEVER
    -- queried here (licensing guard, zero-row invariant preserved).
    'applicable_statutes',
      public.get_statutes_for_case_type(v_case.case_type, 6),
    'generated_at', now(),
    'app_attribution', 'LegalLink'
  );
end $$;

-- =====================================================================
-- 7. record_case_export — best-effort export logging.
-- =====================================================================
create or replace function public.record_case_export(
  p_case_id uuid,
  p_format text,
  p_included_sections text[] default '{}'
)
returns uuid
language plpgsql volatile security definer
set search_path = public, extensions as $$
declare
  v_uid uuid := auth.uid();
  v_format text := btrim(coalesce(p_format, ''));
  v_sections text[] := coalesce(p_included_sections, '{}'::text[]);
  v_log_id uuid;
begin
  if v_uid is null then
    raise exception 'session_required' using errcode = '42501';
  end if;
  if not public.has_case_access(p_case_id) then
    raise exception 'forbidden' using errcode = '42501';
  end if;
  if v_format not in ('html', 'txt', 'print_pdf') then
    raise exception 'invalid_format' using errcode = '22023';
  end if;
  if array_length(v_sections, 1) > 20 then
    raise exception 'invalid_sections' using errcode = '22023';
  end if;

  insert into public.case_export_logs
    (case_id, exported_by, export_format, included_sections)
  values
    (p_case_id, v_uid, v_format, v_sections)
  returning id into v_log_id;

  return v_log_id;
end $$;

-- =====================================================================
-- 8. Grants — Supabase's ddl_command_end event trigger auto-grants
--    execute to anon/authenticated/service_role on every new function
--    (precedent: 20261225000002 §11, 20261225000004 §6), so revoke those
--    explicitly and grant authenticated only.
-- =====================================================================
revoke execute on function public.get_case_advocate_fee_status(uuid)
  from public, anon, service_role;
grant execute on function public.get_case_advocate_fee_status(uuid)
  to authenticated;

revoke execute on function public.remove_case_advocate(uuid, text, text)
  from public, anon, service_role;
grant execute on function public.remove_case_advocate(uuid, text, text)
  to authenticated;

revoke execute on function public.get_case_export_bundle(uuid)
  from public, anon, service_role;
grant execute on function public.get_case_export_bundle(uuid)
  to authenticated;

revoke execute on function public.record_case_export(uuid, text, text[])
  from public, anon, service_role;
grant execute on function public.record_case_export(uuid, text, text[])
  to authenticated;