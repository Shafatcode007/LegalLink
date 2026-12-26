-- db/migrations/20261226000004_invoice_rls_and_removal_guards.sql
-- Follow-up to PR #90 (20261226000003). ADDITIVE ONLY — no existing
-- migration file is edited. Three changes, all in this one migration:
--
--   CHANGE 1 — split the W5 restrictive `current_invoice_party` policy
--     (20261214100201:282) so historical invoices stay SELECT-readable
--     after `cases.advocate_id -> NULL`, while writes stay locked.
--   CHANGE 2 — `case_fee_status_summary` no longer lets unsent `draft`
--     invoices block removal (only issued `sent`/`partially_paid`/
--     `overdue` block); adds an additive `draft_invoice_count`.
--   CHANGE 3 — `remove_case_advocate` / `get_case_advocate_fee_status`
--     guard `closed` / `archived` cases (`case_not_open`).
--
-- Phase 0 audit facts this migration is written against:
--   * invoices SELECT policies: invoices_party (PERMISSIVE, row-level
--     advocate/client/admin) + current_invoice_party (RESTRICTIVE, TO
--     authenticated, requires the CURRENT case party match). The
--     restrictive match `c.advocate_id = invoices.advocate_id` is what
--     hides every invoice once the case advocate is NULLed.
--   * invoices writes: authenticated holds SELECT-only table grants plus
--     COLUMN grants on (state, due_date, pdf_url); the permissive
--     invoices_advocate_write (advocate_id = auth.uid()) is the only write
--     gate. A removed advocate still matches it on their OWN historical
--     rows (invoices.advocate_id is immutable), so a restrictive write
--     policy is required to lock them out.
--   * Child billing tables (invoice_items, payments): their restrictive
--     policies (current_item_party / current_payment_party) only require
--     the PARENT invoice to exist, and their permissive policies key off
--     the invoice row's OWN historical advocate_id/client_id. So the case
--     owner and the issuing advocate already retain SELECT after removal,
--     and a newly assigned Advocate B is already blocked. Direct child
--     writes are already privilege-locked (authenticated has SELECT-only
--     table grants; payments INSERT revoked in 20261225000001; all child
--     writes flow through security-definer RPCs). => NO child-table change
--     is required; asserted in the test suite instead.
--   * No invoice SELECT policy filters on `draft`, so clients already see
--     unsent drafts; the new SELECT policy preserves that (never widens).

-- =====================================================================
-- CHANGE 1 — split current_invoice_party: historical SELECT, locked writes
-- =====================================================================

-- Drop the single restrictive SELECT policy that hid historical invoices.
drop policy if exists current_invoice_party on public.invoices;

-- SELECT (RESTRICTIVE, TO authenticated — same mode/scope/alias as the
-- original): case OWNER (survives advocate_id -> NULL or reassignment) OR
-- the ISSUING advocate (invoices.advocate_id, their own historical rows
-- only). A newly assigned Advocate B (cases.advocate_id = B,
-- invoices.advocate_id = A) matches NEITHER leg and stays isolated from
-- A's history. No `draft` filter => client draft visibility is unchanged
-- (the existing policy never excluded drafts for clients).
--
-- DECISION — is_admin() OMITTED (security-first, user-confirmed): the task
-- spec listed `public.is_admin()` as a SELECT leg, but that reverts W5's
-- deliberate control (20261214100201: "Limit the broad legacy admin read
-- policy to the current case parties") AND breaks the existing security
-- denial-matrix w4_w6_denial_matrix.sql:254-256 (admin DENIED
-- invoice/items/payments reads — the child-table restrictive policies
-- cascade off parent-invoice visibility). Omitting is_admin(): admin stays
-- restricted exactly as before, EVERY security test passes unchanged, and
-- Change 1's purpose (historical owner+issuer reads, write lockout, B
-- isolation) is fully met — is_admin() is required by none of the task's
-- tests. Re-adding it is a one-line change IF admin billing read access is
-- ever wanted (it would then require updating those 3 assertions).
create policy current_invoice_party_select
  on public.invoices as restrictive for select
  to authenticated using (
    exists (
        select 1 from public.cases as c
        where
            c.id = invoices.case_id
            and c.client_id = auth.uid()
    )
    or invoices.advocate_id = auth.uid()
  );

-- Writes: the EXACT original strict predicate (current case party match),
-- now also gating INSERT/UPDATE/DELETE. A removed advocate (cases.advocate_id
-- -> NULL) fails `c.advocate_id = invoices.advocate_id`, so they can no
-- longer create/edit/mark-paid/void invoices once unassigned. The permissive
-- invoices_advocate_write gate is untouched, so clients still cannot write
-- invoices directly (they are never invoices.advocate_id).
create policy current_invoice_party_write_insert
  on public.invoices as restrictive for insert
  to authenticated with check (
    exists (
        select 1 from cases as c
        where
            c.id = invoices.case_id
            and c.client_id = invoices.client_id
            and c.advocate_id = invoices.advocate_id
            and auth.uid() in (c.client_id, c.advocate_id)
    )
  );

create policy current_invoice_party_write_update
  on public.invoices as restrictive for update
  to authenticated
  using (
    exists (
        select 1 from cases as c
        where
            c.id = invoices.case_id
            and c.client_id = invoices.client_id
            and c.advocate_id = invoices.advocate_id
            and auth.uid() in (c.client_id, c.advocate_id)
    )
  )
  with check (
    exists (
        select 1 from cases as c
        where
            c.id = invoices.case_id
            and c.client_id = invoices.client_id
            and c.advocate_id = invoices.advocate_id
            and auth.uid() in (c.client_id, c.advocate_id)
    )
  );

create policy current_invoice_party_write_delete
  on public.invoices as restrictive for delete
  to authenticated using (
    exists (
        select 1 from cases as c
        where
            c.id = invoices.case_id
            and c.client_id = invoices.client_id
            and c.advocate_id = invoices.advocate_id
            and auth.uid() in (c.client_id, c.advocate_id)
    )
  );

-- Child billing tables (invoice_items, payments): intentionally UNCHANGED.
-- See header — they already preserve historical SELECT for the owner +
-- issuing advocate, block Advocate B, and lock direct writes at the grant
-- level. public.cases RLS and has_case_access(uuid) are also untouched: a
-- removed advocate still loses case access and get_case_export_bundle.

-- =====================================================================
-- CHANGE 2 — draft invoices no longer block removal (+ draft_invoice_count)
-- =====================================================================
-- Paid: state = 'paid'.
-- Blocking unpaid: state IN ('sent','partially_paid','overdue') — issued
--   invoices the client can actually see and pay.
-- Non-blocking: state IN ('void','draft') — an unsent draft must never
--   deadlock a client whose advocate went unresponsive before issuing.
-- draft_invoice_count is ADDITIVE: the PR #90 DTO maps named keys and
-- ignores unknown ones, and the PR #90 SQL suite asserts individual keys,
-- so the extra field is tolerated cleanly (choice: ADDED).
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
      'draft_invoice_count', 0,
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
            where state in ('sent', 'partially_paid', 'overdue')
          ) as unpaid_count,
          coalesce(
            sum(greatest(total_bdt - paid_bdt, 0)) filter (
              where state in ('sent', 'partially_paid', 'overdue')
            ), 0
          ) as unpaid_total,
          count(*) filter (where state = 'draft') as draft_count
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
        'draft_invoice_count', draft_count,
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

-- Re-assert the private helper stays revoked from every client role.
revoke all on function public.case_fee_status_summary(uuid, uuid)
  from public, anon, authenticated, service_role;

-- =====================================================================
-- CHANGE 3a — get_case_advocate_fee_status: terminal-case guard
-- =====================================================================
-- closed/archived cases => can_remove = false, blocking_reason =
-- 'case_not_open'. Every other PR #90 whitelist key is preserved; the
-- additive draft_invoice_count rides along.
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
  v_terminal boolean;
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

  -- Terminal cases are immutable: never offer removal/change on them.
  v_terminal := v_case.state in ('closed', 'archived');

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
      'draft_invoice_count', 0,
      'currency', 'BDT',
      'fee_status', 'no_advocate',
      'can_remove', false,
      'blocking_reason',
        case when v_terminal then 'case_not_open' else 'no_advocate' end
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
    'draft_invoice_count', (v_summary->>'draft_invoice_count')::int,
    'currency', 'BDT',
    'fee_status', v_fee_status,
    'can_remove',
      case
        when v_terminal then false
        else v_fee_status in ('all_paid', 'no_invoices_issued')
      end,
    'blocking_reason', case
      when v_terminal then 'case_not_open'
      when v_fee_status = 'unpaid_fees' then 'unpaid_advocate_fees'
      else null
    end
  );
end $$;

revoke execute on function public.get_case_advocate_fee_status(uuid)
  from public, anon, service_role;
grant execute on function public.get_case_advocate_fee_status(uuid)
  to authenticated;

-- =====================================================================
-- CHANGE 3b — remove_case_advocate: terminal-case guard
-- =====================================================================
-- Same PR #90 signature / SECURITY DEFINER / search_path / FOR UPDATE lock
-- / grants. The ONLY addition is the closed/archived guard right after the
-- ownership check: terminal cases are never stripped and never downgraded.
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
  -- Terminal cases are immutable: never strip advocate_id, never downgrade
  -- state. Removal/change applies only to open ('created'/'active') cases.
  if v_case.state in ('closed', 'archived') then
    raise exception 'case_not_open'
      using errcode = 'P0001',
            detail = format('state=%s', v_case.state);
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

  -- Unassigned-open invariant: 'created' (terminal states already raised
  -- above, so only 'created'/'active' reach here; both map to 'created').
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

revoke execute on function public.remove_case_advocate(uuid, text, text)
  from public, anon, service_role;
grant execute on function public.remove_case_advocate(uuid, text, text)
  to authenticated;