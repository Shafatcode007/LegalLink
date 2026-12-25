-- ---------------------------------------------------------------------
-- db/tests/case_advocate_change_export_test.sql
-- Fee-gated Remove / Change Lawyer + Case export suite.
-- Covers migration 20261226000003_case_advocate_change_and_export.sql:
--   case_fee_status_summary buckets, get_case_advocate_fee_status,
--   remove_case_advocate (row-lock gate, history, request cleanup,
--   state downgrade), case_advocate_history RLS (incl. post-removal
--   advocate leg), case_export_logs RLS, get_case_export_bundle
--   whitelist, record_case_export, EXECUTE grants, and the zero-row
--   legal_sections invariant.
--
-- Run against a FRESH local database (drift-guard: safe to run x2 —
-- everything lives in one transaction that rolls back):
--   supabase db reset
--   psql -v ON_ERROR_STOP=1 "$LOCAL_DB_URL" -f db/tests/case_advocate_change_export_test.sql
--
-- Self-contained: fixtures use a private a7e9… UUID space and never
-- depend on db/seed.sql.
--
-- Actor map:
--   CLIENT_A a7e9…0a1 — case owner (all success paths)
--   CLIENT_B a7e9…0a2 — unrelated client (denial paths)
--   ADV1     a7e9…0b1 — assigned advocate (fee fixtures + post-removal leg)
--   ADV2     a7e9…0b2 — second advocate (no-invoice removal fixture)
--   ADMIN    a7e9…0d1 — admin fee-status read
-- Case map:
--   e1 PAID    (1 paid + 1 void invoice)      e2 UNPAID  (1 sent invoice)
--   e3 NOINV   (0 invoices)                   e4 NOADV   (no advocate)
--   e5 REMOVED (paid, hearings, docs, requests)  e6 REMOVED2 (0 invoices)
-- ---------------------------------------------------------------------
begin;
reset role;

-- =====================================================================
-- FIXTURES (private UUID space; on conflict guards re-runs)
-- =====================================================================
insert into auth.users (id, aud, role, email, encrypted_password, phone) values
  ('a7e90000-0000-0000-0000-0000000000a1', 'authenticated', 'authenticated', 'cac-client-a@test.local', 'x', '+8801799901101'),
  ('a7e90000-0000-0000-0000-0000000000a2', 'authenticated', 'authenticated', 'cac-client-b@test.local', 'x', '+8801799901102'),
  ('a7e90000-0000-0000-0000-0000000000d1', 'authenticated', 'authenticated', 'cac-admin@test.local', 'x', '+8801799901301'),
  ('a7e90000-0000-0000-0000-0000000000b1', 'authenticated', 'authenticated', 'cac-adv1@test.local', 'x', '+8801799901201'),
  ('a7e90000-0000-0000-0000-0000000000b2', 'authenticated', 'authenticated', 'cac-adv2@test.local', 'x', '+8801799901202')
on conflict (id) do nothing;

insert into profiles (id, role, full_name, phone, language) values
  ('a7e90000-0000-0000-0000-0000000000a1', 'client',   'CAC Client A', '+8801799901101', 'bn'),
  ('a7e90000-0000-0000-0000-0000000000a2', 'client',   'CAC Client B', '+8801799901102', 'bn'),
  ('a7e90000-0000-0000-0000-0000000000d1', 'admin',    'CAC Admin',    '+8801799901301', 'bn'),
  ('a7e90000-0000-0000-0000-0000000000b1', 'advocate', 'CAC Adv One',  '+8801799901201', 'bn'),
  ('a7e90000-0000-0000-0000-0000000000b2', 'advocate', 'CAC Adv Two',  '+8801799901202', 'bn')
on conflict (id) do nothing;

insert into advocates (profile_id, bar_council_no, years_practice, specializations,
                       courts, districts, languages, fee_min_bdt, fee_max_bdt, verification) values
  ('a7e90000-0000-0000-0000-0000000000b1', 'CAC-20001', 10, '{bail,criminal}',
   '{Dhaka CMM Court 1}', '{Dhaka}', '{bn}', 5000, 15000, 'verified'),
  ('a7e90000-0000-0000-0000-0000000000b2', 'CAC-20002', 6, '{family}',
   '{Dhaka Family Court}', '{Dhaka}', '{bn}', 3000, 9000, 'verified')
on conflict (profile_id) do nothing;

insert into cases (id, client_id, advocate_id, case_number, case_type,
                   court, district, parties, state) values
  ('a7e90000-0000-0000-0000-0000000000e1', 'a7e90000-0000-0000-0000-0000000000a1',
   'a7e90000-0000-0000-0000-0000000000b1', 'CAC-1/2026', 'bail',
   'Dhaka CMM Court 1', 'Dhaka',
   '{"description": "জামিন আবেদনবিষয়ক মামলা"}'::jsonb, 'active'),
  ('a7e90000-0000-0000-0000-0000000000e2', 'a7e90000-0000-0000-0000-0000000000a1',
   'a7e90000-0000-0000-0000-0000000000b1', 'CAC-2/2026', 'criminal',
   'Dhaka CMM Court 2', 'Dhaka', '{}'::jsonb, 'active'),
  ('a7e90000-0000-0000-0000-0000000000e3', 'a7e90000-0000-0000-0000-0000000000a1',
   'a7e90000-0000-0000-0000-0000000000b1', 'CAC-3/2026', 'family',
   'Dhaka Family Court', 'Dhaka', '{}'::jsonb, 'active'),
  ('a7e90000-0000-0000-0000-0000000000e4', 'a7e90000-0000-0000-0000-0000000000a1',
   null, 'CAC-4/2026', 'property', 'Dhaka District Court', 'Dhaka',
   '{}'::jsonb, 'created'),
  ('a7e90000-0000-0000-0000-0000000000e5', 'a7e90000-0000-0000-0000-0000000000a1',
   'a7e90000-0000-0000-0000-0000000000b1', 'CAC-5/2026', 'bail',
   'Dhaka CMM Court 1', 'Dhaka',
   '{"description": "হ্যান্ডওভার পরীক্ষার মামলা"}'::jsonb, 'active'),
  ('a7e90000-0000-0000-0000-0000000000e6', 'a7e90000-0000-0000-0000-0000000000a1',
   'a7e90000-0000-0000-0000-0000000000b2', 'CAC-6/2026', 'labor',
   'Dhaka Labour Court', 'Dhaka', '{}'::jsonb, 'active')
on conflict (id) do nothing;

-- Invoices: CHECK constraints tie vat/total to subtotal (15% VAT).
insert into invoices (id, invoice_no, case_id, advocate_id, client_id,
                      subtotal_bdt, vat_rate, vat_bdt, total_bdt, paid_bdt, state) values
  ('a7e90000-0000-0000-0000-00000000c101', 'CAC-INV-0001',
   'a7e90000-0000-0000-0000-0000000000e1', 'a7e90000-0000-0000-0000-0000000000b1',
   'a7e90000-0000-0000-0000-0000000000a1', 1000, 15.00, 150, 1150, 1150, 'paid'),
  ('a7e90000-0000-0000-0000-00000000c102', 'CAC-INV-0002',
   'a7e90000-0000-0000-0000-0000000000e1', 'a7e90000-0000-0000-0000-0000000000b1',
   'a7e90000-0000-0000-0000-0000000000a1', 1000, 15.00, 150, 1150, 1150, 'void'),
  ('a7e90000-0000-0000-0000-00000000c201', 'CAC-INV-0003',
   'a7e90000-0000-0000-0000-0000000000e2', 'a7e90000-0000-0000-0000-0000000000b1',
   'a7e90000-0000-0000-0000-0000000000a1', 1000, 15.00, 150, 1150, 0, 'sent'),
  ('a7e90000-0000-0000-0000-00000000c501', 'CAC-INV-0004',
   'a7e90000-0000-0000-0000-0000000000e5', 'a7e90000-0000-0000-0000-0000000000b1',
   'a7e90000-0000-0000-0000-0000000000a1', 2000, 15.00, 300, 2300, 2300, 'paid')
on conflict (id) do nothing;

insert into hearings (id, case_id, hearing_date, court, outcome_notes,
                      entered_by, published_at) values
  ('a7e90000-0000-0000-0000-000000000f01', 'a7e90000-0000-0000-0000-0000000000e5',
   '2026-12-01', 'Dhaka CMM Court 1', 'প্রথম শুনানি সম্পন্ন।',
   'a7e90000-0000-0000-0000-0000000000b1', '2026-12-01T10:00:00Z'),
  ('a7e90000-0000-0000-0000-000000000f02', 'a7e90000-0000-0000-0000-0000000000e5',
   '2026-12-10', 'Dhaka CMM Court 1', 'DRAFT-SECRET-NOTE-E5',
   'a7e90000-0000-0000-0000-0000000000b1', null),
  ('a7e90000-0000-0000-0000-000000000f03', 'a7e90000-0000-0000-0000-0000000000e1',
   '2026-12-02', 'Dhaka CMM Court 1', 'প্রকাশিত শুনানি।',
   'a7e90000-0000-0000-0000-0000000000b1', '2026-12-02T10:00:00Z'),
  ('a7e90000-0000-0000-0000-000000000f04', 'a7e90000-0000-0000-0000-0000000000e1',
   '2026-12-11', 'Dhaka CMM Court 1', 'DRAFT-SECRET-NOTE',
   'a7e90000-0000-0000-0000-0000000000b1', null)
on conflict (id) do nothing;

insert into documents (id, case_id, uploaded_by, doc_type, storage_path,
                       mime_type, size_bytes, status) values
  ('a7e90000-0000-0000-0000-000000000d01', 'a7e90000-0000-0000-0000-0000000000e5',
   'a7e90000-0000-0000-0000-0000000000b1', 'fir',
   'a7e90000-0000-0000-0000-0000000000e5/fir.pdf', 'application/pdf', 204800,
   'uploaded'),
  ('a7e90000-0000-0000-0000-000000000d02', 'a7e90000-0000-0000-0000-0000000000e5',
   'a7e90000-0000-0000-0000-0000000000b1', 'other',
   'a7e90000-0000-0000-0000-0000000000e5/old.pdf', 'application/pdf', 1024,
   'uploaded'),
  ('a7e90000-0000-0000-0000-000000000d03', 'a7e90000-0000-0000-0000-0000000000e1',
   'a7e90000-0000-0000-0000-0000000000b1', 'fir',
   'a7e90000-0000-0000-0000-0000000000e1/fir.pdf', 'application/pdf', 102400,
   'uploaded'),
  ('a7e90000-0000-0000-0000-000000000d04', 'a7e90000-0000-0000-0000-0000000000e1',
   'a7e90000-0000-0000-0000-0000000000b1', 'other',
   'a7e90000-0000-0000-0000-0000000000e1/old.pdf', 'application/pdf', 512,
   'uploaded')
on conflict (id) do nothing;

update documents set deleted_at = '2026-12-20T10:00:00Z'
 where id in ('a7e90000-0000-0000-0000-000000000d02',
              'a7e90000-0000-0000-0000-000000000d04')
   and deleted_at is null;

insert into advocate_requests (id, case_id, client_id, advocate_id, message, status) values
  ('a7e90000-0000-0000-0000-000000000fa1', 'a7e90000-0000-0000-0000-0000000000e5',
   'a7e90000-0000-0000-0000-0000000000a1', 'a7e90000-0000-0000-0000-0000000000b1',
   'অনুরোধ বার্তা', 'pending'),
  ('a7e90000-0000-0000-0000-000000000fa2', 'a7e90000-0000-0000-0000-0000000000e5',
   'a7e90000-0000-0000-0000-0000000000a1', 'a7e90000-0000-0000-0000-0000000000b1',
   null, 'accepted')
on conflict (id) do nothing;

update advocate_requests
   set responded_at = '2026-11-30T10:00:00Z'
 where id = 'a7e90000-0000-0000-0000-000000000fa2' and responded_at is null;

-- =====================================================================
-- CAC-01..06: get_case_advocate_fee_status buckets + access control
-- =====================================================================
set role authenticated;
select set_config('request.jwt.claims', json_build_object('sub', 'a7e90000-0000-0000-0000-0000000000a1', 'role', 'authenticated')::text, true);

-- CAC-01: unpaid invoice -> unpaid_fees / can_remove=false / blocking reason
do $$
declare j jsonb;
begin
  j := public.get_case_advocate_fee_status('a7e90000-0000-0000-0000-0000000000e2');
  if j->>'fee_status' <> 'unpaid_fees'
     or (j->>'can_remove')::boolean <> false
     or j->>'blocking_reason' <> 'unpaid_advocate_fees'
     or (j->>'unpaid_invoice_count')::int <> 1
     or (j->>'paid_invoice_count')::int <> 0 then
    raise exception 'CAC-01 FAILED: %', j;
  end if;
end $$;

-- CAC-02: all paid (void invoice ignored) -> all_paid / can_remove=true
do $$
declare j jsonb;
begin
  j := public.get_case_advocate_fee_status('a7e90000-0000-0000-0000-0000000000e1');
  if j->>'fee_status' <> 'all_paid'
     or (j->>'can_remove')::boolean <> true
     or j->>'blocking_reason' is not null
     or (j->>'paid_invoice_count')::int <> 1
     or (j->>'unpaid_invoice_count')::int <> 0
     or (j->>'paid_total')::numeric <> 1150 then
    raise exception 'CAC-02 FAILED: %', j;
  end if;
end $$;

-- CAC-03: zero invoices -> no_invoices_issued / can_remove=true
do $$
declare j jsonb;
begin
  j := public.get_case_advocate_fee_status('a7e90000-0000-0000-0000-0000000000e3');
  if j->>'fee_status' <> 'no_invoices_issued'
     or (j->>'can_remove')::boolean <> true
     or (j->>'paid_invoice_count')::int <> 0
     or (j->>'unpaid_invoice_count')::int <> 0 then
    raise exception 'CAC-03 FAILED: %', j;
  end if;
end $$;

-- CAC-04: no advocate -> no_advocate / can_remove=false / blocking no_advocate
do $$
declare j jsonb;
begin
  j := public.get_case_advocate_fee_status('a7e90000-0000-0000-0000-0000000000e4');
  if j->>'fee_status' <> 'no_advocate'
     or (j->>'can_remove')::boolean <> false
     or j->>'blocking_reason' <> 'no_advocate'
     or (j->>'has_advocate')::boolean <> false then
    raise exception 'CAC-04 FAILED: %', j;
  end if;
end $$;

-- CAC-05: non-owner denied identically for foreign AND missing cases
--         (anti-enumeration), errcode 42501.
select set_config('request.jwt.claims', json_build_object('sub', 'a7e90000-0000-0000-0000-0000000000a2', 'role', 'authenticated')::text, true);
do $$
begin
  begin
    perform public.get_case_advocate_fee_status('a7e90000-0000-0000-0000-0000000000e1');
    raise exception 'CAC-05 FAILED: foreign case accepted';
  exception
    when others then
      if sqlerrm like 'CAC-%' then raise; end if;
      if sqlerrm not like '%forbidden%' then
        raise exception 'CAC-05 FAILED: unexpected error: %', sqlerrm;
      end if;
  end;
  begin
    perform public.get_case_advocate_fee_status('a7e90000-0000-0000-0000-0000000000ff');
    raise exception 'CAC-05b FAILED: missing case accepted';
  exception
    when others then
      if sqlerrm like 'CAC-%' then raise; end if;
      if sqlerrm not like '%forbidden%' then
        raise exception 'CAC-05b FAILED: unexpected error: %', sqlerrm;
      end if;
  end;
end $$;

-- CAC-05c: assigned advocate (non-owner) also denied — billing status
-- never leaks to the advocate side through this RPC.
select set_config('request.jwt.claims', json_build_object('sub', 'a7e90000-0000-0000-0000-0000000000b1', 'role', 'authenticated')::text, true);
do $$
begin
  begin
    perform public.get_case_advocate_fee_status('a7e90000-0000-0000-0000-0000000000e1');
    raise exception 'CAC-05c FAILED: advocate accepted';
  exception
    when others then
      if sqlerrm like 'CAC-%' then raise; end if;
      if sqlerrm not like '%forbidden%' then
        raise exception 'CAC-05c FAILED: unexpected error: %', sqlerrm;
      end if;
  end;
end $$;

-- CAC-06: admin may read fee status.
reset role;
set role authenticated;
select set_config('request.jwt.claims', json_build_object('sub', 'a7e90000-0000-0000-0000-0000000000d1', 'role', 'authenticated')::text, true);
do $$
declare j jsonb;
begin
  j := public.get_case_advocate_fee_status('a7e90000-0000-0000-0000-0000000000e1');
  if j->>'fee_status' <> 'all_paid' then
    raise exception 'CAC-06 FAILED: admin read wrong: %', j;
  end if;
end $$;

-- =====================================================================
-- CAC-07..08: removal gate — unpaid block + no-advocate block
-- =====================================================================
set role authenticated;
select set_config('request.jwt.claims', json_build_object('sub', 'a7e90000-0000-0000-0000-0000000000a1', 'role', 'authenticated')::text, true);

-- CAC-07: unpaid invoice blocks removal; advocate_id stays untouched.
do $$
declare n int;
begin
  begin
    perform public.remove_case_advocate('a7e90000-0000-0000-0000-0000000000e2');
    raise exception 'CAC-07 FAILED: unpaid removal accepted';
  exception
    when others then
      if sqlerrm like 'CAC-%' then raise; end if;
      if sqlerrm not like '%unpaid_advocate_fees%' then
        raise exception 'CAC-07 FAILED: unexpected error: %', sqlerrm;
      end if;
  end;
  select count(*) into n from cases
   where id = 'a7e90000-0000-0000-0000-0000000000e2'
     and advocate_id = 'a7e90000-0000-0000-0000-0000000000b1';
  if n <> 1 then
    raise exception 'CAC-07b FAILED: advocate_id changed on blocked removal';
  end if;
  select count(*) into n from case_advocate_history
   where case_id = 'a7e90000-0000-0000-0000-0000000000e2';
  if n <> 0 then
    raise exception 'CAC-07c FAILED: history row written on blocked removal';
  end if;
end $$;

-- CAC-08: invalid intent + overlong reason rejected.
do $$
begin
  begin
    perform public.remove_case_advocate(
      'a7e90000-0000-0000-0000-0000000000e3', null, 'bogus');
    raise exception 'CAC-08 FAILED: invalid intent accepted';
  exception
    when others then
      if sqlerrm like 'CAC-%' then raise; end if;
      if sqlerrm not like '%invalid_intent%' then
        raise exception 'CAC-08 FAILED: unexpected error: %', sqlerrm;
      end if;
  end;
  begin
    perform public.remove_case_advocate(
      'a7e90000-0000-0000-0000-0000000000e3', repeat('x', 501));
    raise exception 'CAC-08b FAILED: overlong reason accepted';
  exception
    when others then
      if sqlerrm like 'CAC-%' then raise; end if;
      if sqlerrm not like '%reason_too_long%' then
        raise exception 'CAC-08b FAILED: unexpected error: %', sqlerrm;
      end if;
  end;
end $$;

-- =====================================================================
-- CAC-09..13: non-owner / wrong-role / anon removal denials
-- =====================================================================
-- CAC-09: unrelated client denied.
select set_config('request.jwt.claims', json_build_object('sub', 'a7e90000-0000-0000-0000-0000000000a2', 'role', 'authenticated')::text, true);
do $$
begin
  begin
    perform public.remove_case_advocate('a7e90000-0000-0000-0000-0000000000e5');
    raise exception 'CAC-09 FAILED: unrelated client accepted';
  exception
    when others then
      if sqlerrm like 'CAC-%' then raise; end if;
      if sqlerrm not like '%forbidden%' then
        raise exception 'CAC-09 FAILED: unexpected error: %', sqlerrm;
      end if;
  end;
end $$;

-- CAC-10: the assigned advocate (wrong role) denied.
select set_config('request.jwt.claims', json_build_object('sub', 'a7e90000-0000-0000-0000-0000000000b1', 'role', 'authenticated')::text, true);
do $$
begin
  begin
    perform public.remove_case_advocate('a7e90000-0000-0000-0000-0000000000e5');
    raise exception 'CAC-10 FAILED: advocate accepted';
  exception
    when others then
      if sqlerrm like 'CAC-%' then raise; end if;
      if sqlerrm not like '%forbidden%' then
        raise exception 'CAC-10 FAILED: unexpected error: %', sqlerrm;
      end if;
  end;
end $$;

-- CAC-11: anon denied (grant-level denial; 42501 either way).
select set_config('request.jwt.claims', '{}'::text, true);
set role anon;
do $$
begin
  begin
    perform public.remove_case_advocate('a7e90000-0000-0000-0000-0000000000e5');
    raise exception 'CAC-11 FAILED: anon accepted';
  exception
    when others then
      if sqlerrm like 'CAC-%' then raise; end if;
      if sqlerrm not like '%permission denied%'
         and sqlerrm not like '%session_required%' then
        raise exception 'CAC-11 FAILED: unexpected error: %', sqlerrm;
      end if;
  end;
end $$;
reset role;

-- =====================================================================
-- CAC-12: successful removal — all-paid case e5 (history, state,
-- request cleanup, invoices/hearings/case intact)
-- =====================================================================
set role authenticated;
select set_config('request.jwt.claims', json_build_object('sub', 'a7e90000-0000-0000-0000-0000000000a1', 'role', 'authenticated')::text, true);
do $$
declare
  j jsonb;
  n int;
  h record;
begin
  j := public.remove_case_advocate(
    'a7e90000-0000-0000-0000-0000000000e5',
    'নতুন আইনজীবী খুঁজছি', 'change_initiated');

  if j->>'previous_advocate_id' <> 'a7e90000-0000-0000-0000-0000000000b1'
     or j->>'fee_status' <> 'all_paid'
     or (j->>'paid_invoice_count')::int <> 1
     or (j->>'paid_total')::numeric <> 2300
     or j->>'new_state' <> 'created' then
    raise exception 'CAC-12 FAILED: bad result: %', j;
  end if;

  -- Case row: advocate cleared, state downgraded, row still alive.
  select count(*) into n from cases
   where id = 'a7e90000-0000-0000-0000-0000000000e5'
     and advocate_id is null and state = 'created';
  if n <> 1 then
    raise exception 'CAC-12b FAILED: case row not cleared correctly';
  end if;

  -- Immutable history row.
  select * into h from case_advocate_history
   where case_id = 'a7e90000-0000-0000-0000-0000000000e5';
  if h.action <> 'change_initiated'
     or h.fee_status <> 'all_paid'
     or h.paid_invoice_count <> 1
     or h.paid_total <> 2300
     or h.unpaid_invoice_count <> 0
     or h.acted_by <> 'a7e90000-0000-0000-0000-0000000000a1' then
    raise exception 'CAC-12c FAILED: bad history row: %', row(h.*);
  end if;

  -- Pending request to the removed advocate cancelled; accepted history kept.
  select count(*) into n from advocate_requests
   where id = 'a7e90000-0000-0000-0000-000000000fa1'
     and status = 'cancelled'
     and rejection_reason = 'advocate_removed_by_client';
  if n <> 1 then
    raise exception 'CAC-12d FAILED: pending request not cancelled';
  end if;
  select count(*) into n from advocate_requests
   where id = 'a7e90000-0000-0000-0000-000000000fa2' and status = 'accepted';
  if n <> 1 then
    raise exception 'CAC-12e FAILED: accepted history row rewritten';
  end if;

  -- (audit trail is admin-read-only under RLS; verified at superuser
  -- level in CAC-12i below.)
end $$;

-- CAC-12f/g/h/i: row survival + audit trail at superuser level
-- (RLS-independent).
reset role;
do $$
declare n int;
begin
  select count(*) into n from invoices
   where id = 'a7e90000-0000-0000-0000-00000000c501';
  if n <> 1 then
    raise exception 'CAC-12f FAILED: invoice row deleted';
  end if;
  select count(*) into n from hearings
   where case_id = 'a7e90000-0000-0000-0000-0000000000e5';
  if n <> 2 then
    raise exception 'CAC-12g FAILED: hearing rows deleted';
  end if;
  select count(*) into n from documents
   where case_id = 'a7e90000-0000-0000-0000-0000000000e5';
  if n <> 2 then
    raise exception 'CAC-12h FAILED: document rows deleted';
  end if;
  select count(*) into n from audit_logs
   where entity = 'cases'
     and entity_id = 'a7e90000-0000-0000-0000-0000000000e5'
     and action = 'case.advocate_removed';
  if n < 1 then
    raise exception 'CAC-12i FAILED: audit log missing';
  end if;
end $$;
set role authenticated;
select set_config('request.jwt.claims', json_build_object('sub', 'a7e90000-0000-0000-0000-0000000000a1', 'role', 'authenticated')::text, true);

-- CAC-13: successful removal — zero-invoice case e6 (no_invoices_issued).
do $$
declare j jsonb;
begin
  j := public.remove_case_advocate('a7e90000-0000-0000-0000-0000000000e6');
  if j->>'fee_status' <> 'no_invoices_issued'
     or (j->>'paid_invoice_count')::int <> 0
     or j->>'new_state' <> 'created' then
    raise exception 'CAC-13 FAILED: bad result: %', j;
  end if;
end $$;

-- CAC-14: double removal rejected (no_advocate_assigned).
do $$
begin
  begin
    perform public.remove_case_advocate('a7e90000-0000-0000-0000-0000000000e5');
    raise exception 'CAC-14 FAILED: double removal accepted';
  exception
    when others then
      if sqlerrm like 'CAC-%' then raise; end if;
      if sqlerrm not like '%no_advocate_assigned%' then
        raise exception 'CAC-14 FAILED: unexpected error: %', sqlerrm;
      end if;
  end;
end $$;

-- =====================================================================
-- CAC-15..18: post-removal RLS proof + history table access
-- =====================================================================
-- CAC-15: removed advocate loses case access; keeps history rows.
-- NOTE (shipped behaviour): direct invoice reads stay blocked for the
-- removed advocate — the pre-existing W5 restrictive policy
-- current_invoice_party scopes invoice SELECTs to CURRENT case parties
-- (c.advocate_id = invoices.advocate_id AND auth.uid() in current
-- parties). Invoice data for the case remains available server-side via
-- get_case_export_bundle (security definer), and row survival is proven
-- in CAC-12f/g/h. Relaxing current_invoice_party would alter an existing
-- security policy (agent_rules permission gate) — flagged for a
-- follow-up decision, NOT changed here.
select set_config('request.jwt.claims', json_build_object('sub', 'a7e90000-0000-0000-0000-0000000000b1', 'role', 'authenticated')::text, true);
do $$
declare n int;
begin
  if public.has_case_access('a7e90000-0000-0000-0000-0000000000e5') then
    raise exception 'CAC-15 FAILED: removed advocate still has case access';
  end if;
  select count(*) into n from cases
   where id = 'a7e90000-0000-0000-0000-0000000000e5';
  if n <> 0 then
    raise exception 'CAC-15b FAILED: removed advocate can read the case';
  end if;
  select count(*) into n from invoices
   where case_id = 'a7e90000-0000-0000-0000-0000000000e5';
  if n <> 0 then
    raise exception 'CAC-15c FAILED: removed advocate bypassed the W5 restrictive invoice policy';
  end if;
  select count(*) into n from case_advocate_history
   where case_id = 'a7e90000-0000-0000-0000-0000000000e5';
  if n <> 1 then
    raise exception 'CAC-15d FAILED: removed advocate lost history row';
  end if;
end $$;

-- CAC-16: unrelated client sees no history rows; owner still does.
select set_config('request.jwt.claims', json_build_object('sub', 'a7e90000-0000-0000-0000-0000000000a2', 'role', 'authenticated')::text, true);
do $$
declare n int;
begin
  select count(*) into n from case_advocate_history;
  if n <> 0 then
    raise exception 'CAC-16 FAILED: unrelated client read history (% rows)', n;
  end if;
end $$;
select set_config('request.jwt.claims', json_build_object('sub', 'a7e90000-0000-0000-0000-0000000000a1', 'role', 'authenticated')::text, true);
do $$
declare n int;
begin
  select count(*) into n from case_advocate_history
   where case_id = 'a7e90000-0000-0000-0000-0000000000e5';
  if n <> 1 then
    raise exception 'CAC-16b FAILED: owner cannot read history';
  end if;
end $$;

-- CAC-17: direct client writes on history / export logs rejected.
do $$
begin
  begin
    insert into case_advocate_history
      (case_id, previous_advocate_id, action, fee_status, acted_by)
    values
      ('a7e90000-0000-0000-0000-0000000000e5',
       'a7e90000-0000-0000-0000-0000000000b1', 'removed', 'all_paid',
       'a7e90000-0000-0000-0000-0000000000a1');
    raise exception 'CAC-17 FAILED: direct history insert accepted';
  exception
    when others then
      if sqlerrm like 'CAC-%' then raise; end if;
      if sqlerrm not like '%permission denied%' then
        raise exception 'CAC-17 FAILED: unexpected error: %', sqlerrm;
      end if;
  end;
  begin
    update case_advocate_history set reason = 'tampered' where case_id = 'a7e90000-0000-0000-0000-0000000000e5';
    raise exception 'CAC-17b FAILED: direct history update accepted';
  exception
    when others then
      if sqlerrm like 'CAC-%' then raise; end if;
      if sqlerrm not like '%permission denied%' then
        raise exception 'CAC-17b FAILED: unexpected error: %', sqlerrm;
      end if;
  end;
  begin
    delete from case_advocate_history;
    raise exception 'CAC-17c FAILED: direct history delete accepted';
  exception
    when others then
      if sqlerrm like 'CAC-%' then raise; end if;
      if sqlerrm not like '%permission denied%' then
        raise exception 'CAC-17c FAILED: unexpected error: %', sqlerrm;
      end if;
  end;
  begin
    insert into case_export_logs (case_id, exported_by, export_format)
    values ('a7e90000-0000-0000-0000-0000000000e5',
            'a7e90000-0000-0000-0000-0000000000a1', 'html');
    raise exception 'CAC-17d FAILED: direct export-log insert accepted';
  exception
    when others then
      if sqlerrm like 'CAC-%' then raise; end if;
      if sqlerrm not like '%permission denied%' then
        raise exception 'CAC-17d FAILED: unexpected error: %', sqlerrm;
      end if;
  end;
end $$;

-- CAC-18: client cannot clear advocate_id via direct UPDATE (RLS).
do $$
declare n int;
begin
  update cases set advocate_id = null
   where id = 'a7e90000-0000-0000-0000-0000000000e2';
  select count(*) into n from cases
   where id = 'a7e90000-0000-0000-0000-0000000000e2'
     and advocate_id = 'a7e90000-0000-0000-0000-0000000000b1';
  if n <> 1 then
    raise exception 'CAC-18 FAILED: client cleared advocate_id directly';
  end if;
end $$;

-- =====================================================================
-- CAC-19..23: get_case_export_bundle + record_case_export
-- =====================================================================
-- CAC-19: owner bundle whitelist on e1 (still assigned, all-paid; no
-- storage paths, no PII, no section text, hearing filtering: draft
-- excluded, published included, soft-deleted document excluded).
do $$
declare
  j jsonb;
  txt text;
  leak text;
begin
  j := public.get_case_export_bundle('a7e90000-0000-0000-0000-0000000000e1');
  txt := j::text;

  if j #>> '{case,id}' <> 'a7e90000-0000-0000-0000-0000000000e1'
     or j #>> '{case,case_number_normalized}' <> 'CAC-1/2026'
     or j #>> '{case,description}' <> 'জামিন আবেদনবিষয়ক মামলা' then
    raise exception 'CAC-19 FAILED: bad case block: %', j;
  end if;
  if jsonb_array_length(j->'hearings') <> 1 then
    raise exception 'CAC-19b FAILED: hearing filter wrong (% entries)',
      jsonb_array_length(j->'hearings');
  end if;
  if txt like '%DRAFT-SECRET-NOTE%' then
    raise exception 'CAC-19c FAILED: unpublished hearing leaked';
  end if;
  if jsonb_array_length(j->'documents') <> 1 then
    raise exception 'CAC-19d FAILED: document filter wrong (% entries)',
      jsonb_array_length(j->'documents');
  end if;
  foreach leak in array array['storage_path', 'local_ref', 'txn_id',
                              'fcm_token', 'person_nid', 'contact_phone'] loop
    if txt like '%' || leak || '%' then
      raise exception 'CAC-19e FAILED: forbidden key leaked: %', leak;
    end if;
  end loop;
  if j #>> '{invoices_summary,fee_clearance_status}' <> 'all_paid' then
    raise exception 'CAC-19f FAILED: bad invoices summary: %',
      j->'invoices_summary';
  end if;
  if jsonb_typeof(j->'applicable_statutes') <> 'array' then
    raise exception 'CAC-19g FAILED: statutes not an array';
  end if;
  if j->>'app_attribution' <> 'LegalLink' then
    raise exception 'CAC-19h FAILED: missing attribution';
  end if;
  if jsonb_array_length(j #> '{advocate_status,history}') <> 0 then
    raise exception 'CAC-19i FAILED: e1 has no removal history';
  end if;
  if j #>> '{advocate_status,current_advocate_name}' <> 'CAC Adv One' then
    raise exception 'CAC-19j FAILED: advocate name missing';
  end if;
end $$;

-- CAC-20: assigned advocate may export; unrelated client may not.
select set_config('request.jwt.claims', json_build_object('sub', 'a7e90000-0000-0000-0000-0000000000b1', 'role', 'authenticated')::text, true);
do $$
declare j jsonb;
begin
  j := public.get_case_export_bundle('a7e90000-0000-0000-0000-0000000000e1');
  if j #>> '{case,id}' <> 'a7e90000-0000-0000-0000-0000000000e1' then
    raise exception 'CAC-20 FAILED: party bundle wrong';
  end if;
end $$;
select set_config('request.jwt.claims', json_build_object('sub', 'a7e90000-0000-0000-0000-0000000000a2', 'role', 'authenticated')::text, true);
do $$
begin
  begin
    perform public.get_case_export_bundle('a7e90000-0000-0000-0000-0000000000e1');
    raise exception 'CAC-20b FAILED: unrelated client accepted';
  exception
    when others then
      if sqlerrm like 'CAC-%' then raise; end if;
      if sqlerrm not like '%forbidden%' then
        raise exception 'CAC-20b FAILED: unexpected error: %', sqlerrm;
      end if;
  end;
end $$;

-- CAC-21: record_case_export logs cleanly; export logs are party-only.
select set_config('request.jwt.claims', json_build_object('sub', 'a7e90000-0000-0000-0000-0000000000a1', 'role', 'authenticated')::text, true);
do $$
declare
  v_id uuid;
  n int;
begin
  v_id := public.record_case_export(
    'a7e90000-0000-0000-0000-0000000000e1', 'html',
    array['hearing_history', 'fee_clearance']);
  if v_id is null then
    raise exception 'CAC-21 FAILED: null log id';
  end if;
  select count(*) into n from case_export_logs where id = v_id;
  if n <> 1 then
    raise exception 'CAC-21b FAILED: log row missing';
  end if;
end $$;
select set_config('request.jwt.claims', json_build_object('sub', 'a7e90000-0000-0000-0000-0000000000a2', 'role', 'authenticated')::text, true);
do $$
declare n int;
begin
  select count(*) into n from case_export_logs;
  if n <> 0 then
    raise exception 'CAC-21c FAILED: unrelated client read export logs (% rows)', n;
  end if;
end $$;

-- CAC-22: invalid format + anon record rejected.
select set_config('request.jwt.claims', json_build_object('sub', 'a7e90000-0000-0000-0000-0000000000a1', 'role', 'authenticated')::text, true);
do $$
begin
  begin
    perform public.record_case_export(
      'a7e90000-0000-0000-0000-0000000000e1', 'pdf');
    raise exception 'CAC-22 FAILED: invalid format accepted';
  exception
    when others then
      if sqlerrm like 'CAC-%' then raise; end if;
      if sqlerrm not like '%invalid_format%' then
        raise exception 'CAC-22 FAILED: unexpected error: %', sqlerrm;
      end if;
  end;
end $$;
select set_config('request.jwt.claims', '{}'::text, true);
set role anon;
do $$
begin
  begin
    perform public.record_case_export(
      'a7e90000-0000-0000-0000-0000000000e1', 'html');
    raise exception 'CAC-22b FAILED: anon record accepted';
  exception
    when others then
      if sqlerrm like 'CAC-%' then raise; end if;
      if sqlerrm not like '%permission denied%'
         and sqlerrm not like '%session_required%' then
        raise exception 'CAC-22b FAILED: unexpected error: %', sqlerrm;
      end if;
  end;
  begin
    perform public.get_case_export_bundle('a7e90000-0000-0000-0000-0000000000e1');
    raise exception 'CAC-22c FAILED: anon bundle accepted';
  exception
    when others then
      if sqlerrm like 'CAC-%' then raise; end if;
      if sqlerrm not like '%permission denied%'
         and sqlerrm not like '%session_required%' then
        raise exception 'CAC-22c FAILED: unexpected error: %', sqlerrm;
      end if;
  end;
  begin
    perform public.get_case_advocate_fee_status('a7e90000-0000-0000-0000-0000000000e1');
    raise exception 'CAC-22d FAILED: anon fee status accepted';
  exception
    when others then
      if sqlerrm like 'CAC-%' then raise; end if;
      if sqlerrm not like '%permission denied%'
         and sqlerrm not like '%session_required%' then
        raise exception 'CAC-22d FAILED: unexpected error: %', sqlerrm;
      end if;
  end;
end $$;
reset role;

-- =====================================================================
-- CAC-23: EXECUTE grants — authenticated only.
-- =====================================================================
do $$
declare
  fns text[] = array[
    'public.get_case_advocate_fee_status(uuid)',
    'public.remove_case_advocate(uuid, text, text)',
    'public.get_case_export_bundle(uuid)',
    'public.record_case_export(uuid, text, text[])'
  ];
  f text;
begin
  foreach f in array fns loop
    if not has_function_privilege('authenticated', f, 'EXECUTE') then
      raise exception 'CAC-23 FAILED: authenticated lacks EXECUTE on %', f;
    end if;
    if has_function_privilege('anon', f, 'EXECUTE')
       or has_function_privilege('public', f, 'EXECUTE')
       or has_function_privilege('service_role', f, 'EXECUTE') then
      raise exception 'CAC-23b FAILED: % granted beyond authenticated', f;
    end if;
  end loop;
  -- Private helper: NOT executable by any client role.
  if has_function_privilege('authenticated',
      'public.case_fee_status_summary(uuid, uuid)', 'EXECUTE')
     or has_function_privilege('anon',
      'public.case_fee_status_summary(uuid, uuid)', 'EXECUTE')
     or has_function_privilege('public',
      'public.case_fee_status_summary(uuid, uuid)', 'EXECUTE') then
    raise exception 'CAC-23c FAILED: helper executable by client roles';
  end if;
end $$;

-- =====================================================================
-- CAC-24: RAG licensing guard — section tables stay at zero rows.
-- =====================================================================
do $$
declare n bigint;
begin
  select count(*) into n from legal_sections;
  if n <> 0 then
    raise exception 'CAC-24 FAILED: legal_sections has % rows', n;
  end if;
  select count(*) into n from case_legal_sections;
  if n <> 0 then
    raise exception 'CAC-24b FAILED: case_legal_sections has % rows', n;
  end if;
end $$;

reset role;
rollback;

select '*** ALL CASE ADVOCATE CHANGE + EXPORT TESTS PASSED ***' as result;