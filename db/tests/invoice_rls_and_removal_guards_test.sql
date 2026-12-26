-- ---------------------------------------------------------------------
-- db/tests/invoice_rls_and_removal_guards_test.sql
-- Covers migration 20261226000004_invoice_rls_and_removal_guards.sql:
--   * historical invoice SELECT after advocate removal (owner + issuing
--     advocate keep read; newly assigned Advocate B / unrelated / anon
--     blocked) + child billing tables (invoice_items, payments)
--   * write lockout for the removed advocate + client (INSERT/UPDATE/DELETE)
--   * case isolation preserved (has_case_access false, cases unreadable,
--     get_case_export_bundle 42501)
--   * draft invoices non-blocking (removal succeeds, draft row survives)
--   * issued-unpaid (sent/partially_paid/overdue) blocking
--   * void non-blocking
--   * closed/archived terminal guards (case_not_open)
--   * grants + legal_sections zero-row licensing invariants
--
-- Run against a FRESH local database (drift-guard: safe x2 — one
-- transaction that rolls back):
--   supabase db reset
--   psql -v ON_ERROR_STOP=1 "$LOCAL_DB_URL" -f db/tests/invoice_rls_and_removal_guards_test.sql
--
-- Self-contained private UUID space e9c0…; never depends on db/seed.sql.
--
-- Actor map:
--   CLIENT_A e9c0…a1 — case owner
--   CLIENT_C e9c0…a2 — unrelated client (denial)
--   ADV_A    e9c0…b1 — the removed / issuing advocate
--   ADV_B    e9c0…b2 — the newly assigned advocate (isolation)
-- Case map:
--   e1 HIST (paid invoice + items + payment)   e2 DRAFT-only
--   e3 SENT   e4 PARTIALLY_PAID   e5 OVERDUE   e6 VOID-only
--   e7 CLOSED   e8 ARCHIVED
-- ---------------------------------------------------------------------
begin;
reset role;

-- =====================================================================
-- FIXTURES
-- =====================================================================
insert into auth.users (id, aud, role, email, encrypted_password, phone) values
  ('e9c00000-0000-0000-0000-0000000000a1', 'authenticated', 'authenticated', 'irg-client-a@test.local', 'x', '+8801799902101'),
  ('e9c00000-0000-0000-0000-0000000000a2', 'authenticated', 'authenticated', 'irg-client-c@test.local', 'x', '+8801799902102'),
  ('e9c00000-0000-0000-0000-0000000000b1', 'authenticated', 'authenticated', 'irg-adv-a@test.local', 'x', '+8801799902201'),
  ('e9c00000-0000-0000-0000-0000000000b2', 'authenticated', 'authenticated', 'irg-adv-b@test.local', 'x', '+8801799902202')
on conflict (id) do nothing;

insert into profiles (id, role, full_name, phone, language) values
  ('e9c00000-0000-0000-0000-0000000000a1', 'client',   'IRG Client A', '+8801799902101', 'bn'),
  ('e9c00000-0000-0000-0000-0000000000a2', 'client',   'IRG Client C', '+8801799902102', 'bn'),
  ('e9c00000-0000-0000-0000-0000000000b1', 'advocate', 'IRG Adv A',    '+8801799902201', 'bn'),
  ('e9c00000-0000-0000-0000-0000000000b2', 'advocate', 'IRG Adv B',    '+8801799902202', 'bn')
on conflict (id) do nothing;

insert into cases (id, client_id, advocate_id, case_number, case_type, court, district, state) values
  ('e9c00000-0000-0000-0000-0000000000e1', 'e9c00000-0000-0000-0000-0000000000a1', 'e9c00000-0000-0000-0000-0000000000b1', 'IRG-1/2026', 'bail',     'Dhaka CMM Court 1', 'Dhaka', 'active'),
  ('e9c00000-0000-0000-0000-0000000000e2', 'e9c00000-0000-0000-0000-0000000000a1', 'e9c00000-0000-0000-0000-0000000000b1', 'IRG-2/2026', 'criminal', 'Dhaka CMM Court 2', 'Dhaka', 'active'),
  ('e9c00000-0000-0000-0000-0000000000e3', 'e9c00000-0000-0000-0000-0000000000a1', 'e9c00000-0000-0000-0000-0000000000b1', 'IRG-3/2026', 'family',   'Dhaka Family Court', 'Dhaka', 'active'),
  ('e9c00000-0000-0000-0000-0000000000e4', 'e9c00000-0000-0000-0000-0000000000a1', 'e9c00000-0000-0000-0000-0000000000b1', 'IRG-4/2026', 'property', 'Dhaka District Court', 'Dhaka', 'active'),
  ('e9c00000-0000-0000-0000-0000000000e5', 'e9c00000-0000-0000-0000-0000000000a1', 'e9c00000-0000-0000-0000-0000000000b1', 'IRG-5/2026', 'labor',    'Dhaka Labour Court', 'Dhaka', 'active'),
  ('e9c00000-0000-0000-0000-0000000000e6', 'e9c00000-0000-0000-0000-0000000000a1', 'e9c00000-0000-0000-0000-0000000000b1', 'IRG-6/2026', 'bail',     'Dhaka CMM Court 1', 'Dhaka', 'active'),
  ('e9c00000-0000-0000-0000-0000000000e7', 'e9c00000-0000-0000-0000-0000000000a1', 'e9c00000-0000-0000-0000-0000000000b1', 'IRG-7/2026', 'criminal', 'Dhaka CMM Court 2', 'Dhaka', 'closed'),
  ('e9c00000-0000-0000-0000-0000000000e8', 'e9c00000-0000-0000-0000-0000000000a1', 'e9c00000-0000-0000-0000-0000000000b1', 'IRG-8/2026', 'family',   'Dhaka Family Court', 'Dhaka', 'archived')
on conflict (id) do nothing;

-- Invoices (CHECK: vat = round(subtotal*vat_rate/100,2); total = subtotal+vat)
insert into invoices (id, invoice_no, case_id, advocate_id, client_id, subtotal_bdt, vat_rate, vat_bdt, total_bdt, paid_bdt, state) values
  ('e9c00000-0000-0000-0000-00000000c101', 'IRG-INV-0001', 'e9c00000-0000-0000-0000-0000000000e1', 'e9c00000-0000-0000-0000-0000000000b1', 'e9c00000-0000-0000-0000-0000000000a1', 1000, 15.00, 150, 1150, 1150, 'paid'),
  ('e9c00000-0000-0000-0000-00000000c201', 'IRG-INV-0002', 'e9c00000-0000-0000-0000-0000000000e2', 'e9c00000-0000-0000-0000-0000000000b1', 'e9c00000-0000-0000-0000-0000000000a1', 500,  15.00, 75,  575,  0,    'draft'),
  ('e9c00000-0000-0000-0000-00000000c301', 'IRG-INV-0003', 'e9c00000-0000-0000-0000-0000000000e3', 'e9c00000-0000-0000-0000-0000000000b1', 'e9c00000-0000-0000-0000-0000000000a1', 1000, 15.00, 150, 1150, 0,    'sent'),
  ('e9c00000-0000-0000-0000-00000000c401', 'IRG-INV-0004', 'e9c00000-0000-0000-0000-0000000000e4', 'e9c00000-0000-0000-0000-0000000000b1', 'e9c00000-0000-0000-0000-0000000000a1', 1000, 15.00, 150, 1150, 500,  'partially_paid'),
  ('e9c00000-0000-0000-0000-00000000c501', 'IRG-INV-0005', 'e9c00000-0000-0000-0000-0000000000e5', 'e9c00000-0000-0000-0000-0000000000b1', 'e9c00000-0000-0000-0000-0000000000a1', 1000, 15.00, 150, 1150, 0,    'overdue'),
  ('e9c00000-0000-0000-0000-00000000c601', 'IRG-INV-0006', 'e9c00000-0000-0000-0000-0000000000e6', 'e9c00000-0000-0000-0000-0000000000b1', 'e9c00000-0000-0000-0000-0000000000a1', 1000, 15.00, 150, 1150, 1150, 'void'),
  ('e9c00000-0000-0000-0000-00000000c701', 'IRG-INV-0007', 'e9c00000-0000-0000-0000-0000000000e7', 'e9c00000-0000-0000-0000-0000000000b1', 'e9c00000-0000-0000-0000-0000000000a1', 1000, 15.00, 150, 1150, 1150, 'paid'),
  ('e9c00000-0000-0000-0000-00000000c801', 'IRG-INV-0008', 'e9c00000-0000-0000-0000-0000000000e8', 'e9c00000-0000-0000-0000-0000000000b1', 'e9c00000-0000-0000-0000-0000000000a1', 1000, 15.00, 150, 1150, 1150, 'paid')
on conflict (id) do nothing;

-- Child billing rows on the HIST invoice (inserted as superuser: child
-- writes are RPC/privilege-locked for authenticated).
insert into invoice_items (id, invoice_id, description, amount_bdt) values
  ('e9c00000-0000-0000-0000-00000000e101', 'e9c00000-0000-0000-0000-00000000c101', 'শুনানি ফি', 1000)
on conflict (id) do nothing;

insert into payments (id, invoice_id, amount_bdt, method, recorded_by, verified) values
  ('e9c00000-0000-0000-0000-00000000e201', 'e9c00000-0000-0000-0000-00000000c101', 1150, 'cash', 'e9c00000-0000-0000-0000-0000000000b1', true)
on conflict (id) do nothing;

-- =====================================================================
-- SECTION 1 — remove ADV_A from HIST (e1), then assign ADV_B (e1)
-- =====================================================================
set role authenticated;
select set_config('request.jwt.claims', json_build_object('sub', 'e9c00000-0000-0000-0000-0000000000a1', 'role', 'authenticated')::text, true);

-- IRG-01: removal succeeds (paid invoice => all_paid, nothing blocking).
do $$
declare j jsonb;
begin
  j := public.remove_case_advocate('e9c00000-0000-0000-0000-0000000000e1');
  if j->>'fee_status' <> 'all_paid'
     or j->>'new_state' <> 'created'
     or j->>'previous_advocate_id' <> 'e9c00000-0000-0000-0000-0000000000b1' then
    raise exception 'IRG-01 FAILED: %', j;
  end if;
end $$;

-- Assign the NEW advocate B to the same case (superuser) — the isolation
-- scenario: cases.advocate_id = B while invoices.advocate_id stays A.
reset role;
update cases
   set advocate_id = 'e9c00000-0000-0000-0000-0000000000b2'
 where id = 'e9c00000-0000-0000-0000-0000000000e1';

-- =====================================================================
-- SECTION 2 — historical invoice SELECT after removal
-- =====================================================================
-- IRG-02: case OWNER (CLIENT_A) can still read the historical invoice.
set role authenticated;
select set_config('request.jwt.claims', json_build_object('sub', 'e9c00000-0000-0000-0000-0000000000a1', 'role', 'authenticated')::text, true);
do $$
declare n int;
begin
  select count(*) into n from invoices
   where id = 'e9c00000-0000-0000-0000-00000000c101';
  if n <> 1 then
    raise exception 'IRG-02 FAILED: owner lost historical invoice read (% rows)', n;
  end if;
end $$;

-- IRG-03: the ISSUING advocate (ADV_A) can read their OWN historical invoice.
select set_config('request.jwt.claims', json_build_object('sub', 'e9c00000-0000-0000-0000-0000000000b1', 'role', 'authenticated')::text, true);
do $$
declare n int;
begin
  select count(*) into n from invoices
   where id = 'e9c00000-0000-0000-0000-00000000c101';
  if n <> 1 then
    raise exception 'IRG-03 FAILED: issuing advocate lost own invoice read (% rows)', n;
  end if;
end $$;

-- IRG-04: newly assigned Advocate B CANNOT read A's historical invoice.
select set_config('request.jwt.claims', json_build_object('sub', 'e9c00000-0000-0000-0000-0000000000b2', 'role', 'authenticated')::text, true);
do $$
declare n int;
begin
  select count(*) into n from invoices
   where id = 'e9c00000-0000-0000-0000-00000000c101';
  if n <> 0 then
    raise exception 'IRG-04 FAILED: Advocate B leaked into A historical invoice (% rows)', n;
  end if;
end $$;

-- IRG-05: unrelated client C and anon CANNOT read it.
select set_config('request.jwt.claims', json_build_object('sub', 'e9c00000-0000-0000-0000-0000000000a2', 'role', 'authenticated')::text, true);
do $$
declare n int;
begin
  select count(*) into n from invoices
   where id = 'e9c00000-0000-0000-0000-00000000c101';
  if n <> 0 then
    raise exception 'IRG-05 FAILED: unrelated client read the invoice (% rows)', n;
  end if;
end $$;
select set_config('request.jwt.claims', '{}'::text, true);
set role anon;
do $$
declare n int;
begin
  select count(*) into n from invoices
   where id = 'e9c00000-0000-0000-0000-00000000c101';
  if n <> 0 then
    raise exception 'IRG-05b FAILED: anon read the invoice (% rows)', n;
  end if;
end $$;
reset role;

-- =====================================================================
-- SECTION 3 — child billing tables (invoice_items, payments)
-- =====================================================================
-- IRG-06: owner + issuing advocate retain child SELECT; B blocked.
set role authenticated;
select set_config('request.jwt.claims', json_build_object('sub', 'e9c00000-0000-0000-0000-0000000000a1', 'role', 'authenticated')::text, true);
do $$
declare ni int; np int;
begin
  select count(*) into ni from invoice_items
   where invoice_id = 'e9c00000-0000-0000-0000-00000000c101';
  select count(*) into np from payments
   where invoice_id = 'e9c00000-0000-0000-0000-00000000c101';
  if ni <> 1 or np <> 1 then
    raise exception 'IRG-06 FAILED: owner lost child reads (items=%, payments=%)', ni, np;
  end if;
end $$;
select set_config('request.jwt.claims', json_build_object('sub', 'e9c00000-0000-0000-0000-0000000000b1', 'role', 'authenticated')::text, true);
do $$
declare ni int; np int;
begin
  select count(*) into ni from invoice_items
   where invoice_id = 'e9c00000-0000-0000-0000-00000000c101';
  select count(*) into np from payments
   where invoice_id = 'e9c00000-0000-0000-0000-00000000c101';
  if ni <> 1 or np <> 1 then
    raise exception 'IRG-06b FAILED: issuing advocate lost child reads (items=%, payments=%)', ni, np;
  end if;
end $$;
select set_config('request.jwt.claims', json_build_object('sub', 'e9c00000-0000-0000-0000-0000000000b2', 'role', 'authenticated')::text, true);
do $$
declare ni int; np int;
begin
  select count(*) into ni from invoice_items
   where invoice_id = 'e9c00000-0000-0000-0000-00000000c101';
  select count(*) into np from payments
   where invoice_id = 'e9c00000-0000-0000-0000-00000000c101';
  if ni <> 0 or np <> 0 then
    raise exception 'IRG-06c FAILED: Advocate B leaked child rows (items=%, payments=%)', ni, np;
  end if;
end $$;

-- =====================================================================
-- SECTION 4 — write lockout after removal
-- =====================================================================
-- IRG-07: removed advocate ADV_A cannot UPDATE the historical invoice.
select set_config('request.jwt.claims', json_build_object('sub', 'e9c00000-0000-0000-0000-0000000000b1', 'role', 'authenticated')::text, true);
do $$
declare n int; v_state invoice_state;
begin
  update invoices set state = 'sent'
   where id = 'e9c00000-0000-0000-0000-00000000c101';
  get diagnostics n = row_count;
  if n <> 0 then
    raise exception 'IRG-07 FAILED: removed advocate updated invoice (% rows)', n;
  end if;
  select state into v_state from invoices
   where id = 'e9c00000-0000-0000-0000-00000000c101';
  if v_state <> 'paid' then
    raise exception 'IRG-07b FAILED: invoice state mutated to %', v_state;
  end if;
end $$;

-- IRG-08: removed advocate cannot INSERT a new invoice on the case.
do $$
declare n int;
begin
  begin
    insert into invoices (id, invoice_no, case_id, advocate_id, client_id,
                          subtotal_bdt, vat_rate, vat_bdt, total_bdt, paid_bdt, state)
    values ('e9c00000-0000-0000-0000-00000000c999', 'IRG-WRL-INS',
            'e9c00000-0000-0000-0000-0000000000e1', 'e9c00000-0000-0000-0000-0000000000b1',
            'e9c00000-0000-0000-0000-0000000000a1', 100, 15.00, 15, 115, 0, 'draft');
    exception when others then null;  -- expected: privilege/RLS denial
  end;
  select count(*) into n from invoices
   where invoice_no = 'IRG-WRL-INS';
  if n <> 0 then
    raise exception 'IRG-08 FAILED: removed advocate inserted an invoice';
  end if;
end $$;

-- IRG-09: removed advocate cannot DELETE the historical invoice.
do $$
declare n int;
begin
  begin
    delete from invoices
     where id = 'e9c00000-0000-0000-0000-00000000c101';
    exception when others then null;  -- expected: privilege/RLS denial
  end;
  select count(*) into n from invoices
   where id = 'e9c00000-0000-0000-0000-00000000c101';
  if n <> 1 then
    raise exception 'IRG-09 FAILED: historical invoice deleted (% rows remain)', n;
  end if;
end $$;

-- IRG-10: client OWNER cannot write invoices directly.
select set_config('request.jwt.claims', json_build_object('sub', 'e9c00000-0000-0000-0000-0000000000a1', 'role', 'authenticated')::text, true);
do $$
declare n int;
begin
  update invoices set state = 'sent'
   where id = 'e9c00000-0000-0000-0000-00000000c101';
  get diagnostics n = row_count;
  if n <> 0 then
    raise exception 'IRG-10 FAILED: client wrote an invoice (% rows)', n;
  end if;
end $$;

-- =====================================================================
-- SECTION 5 — case isolation preserved for the removed advocate
-- =====================================================================
-- IRG-11: ADV_A loses case access, cannot read the case, and gets 42501
-- on get_case_export_bundle.
select set_config('request.jwt.claims', json_build_object('sub', 'e9c00000-0000-0000-0000-0000000000b1', 'role', 'authenticated')::text, true);
do $$
declare n int;
begin
  if public.has_case_access('e9c00000-0000-0000-0000-0000000000e1') then
    raise exception 'IRG-11 FAILED: removed advocate still has case access';
  end if;
  select count(*) into n from cases
   where id = 'e9c00000-0000-0000-0000-0000000000e1';
  if n <> 0 then
    raise exception 'IRG-11b FAILED: removed advocate can read the case';
  end if;
  begin
    perform public.get_case_export_bundle('e9c00000-0000-0000-0000-0000000000e1');
    raise exception 'IRG-11c FAILED: removed advocate got the export bundle';
  exception
    when others then
      if sqlerrm like 'IRG-11c FAILED%' then raise; end if;
      if sqlerrm not like '%forbidden%' then
        raise exception 'IRG-11c FAILED: unexpected error: %', sqlerrm;
      end if;
  end;
end $$;

-- =====================================================================
-- SECTION 6 — draft non-blocking (CASE_DRAFT e2)
-- =====================================================================
set role authenticated;
select set_config('request.jwt.claims', json_build_object('sub', 'e9c00000-0000-0000-0000-0000000000a1', 'role', 'authenticated')::text, true);
-- IRG-12: draft-only => can_remove=true, no_invoices_issued, draft counted.
do $$
declare j jsonb;
begin
  j := public.get_case_advocate_fee_status('e9c00000-0000-0000-0000-0000000000e2');
  if (j->>'can_remove')::boolean <> true
     or j->>'fee_status' <> 'no_invoices_issued'
     or (j->>'unpaid_invoice_count')::int <> 0
     or (j->>'draft_invoice_count')::int <> 1 then
    raise exception 'IRG-12 FAILED: %', j;
  end if;
end $$;
-- IRG-13: removal succeeds; the draft invoice survives untouched.
do $$
declare j jsonb; n int; v_state invoice_state;
begin
  j := public.remove_case_advocate('e9c00000-0000-0000-0000-0000000000e2');
  if j->>'fee_status' <> 'no_invoices_issued' then
    raise exception 'IRG-13 FAILED: %', j;
  end if;
  select count(*) into n from invoices
   where id = 'e9c00000-0000-0000-0000-00000000c201';
  if n <> 1 then
    raise exception 'IRG-13b FAILED: draft invoice deleted';
  end if;
  select state into v_state from invoices
   where id = 'e9c00000-0000-0000-0000-00000000c201';
  if v_state <> 'draft' then
    raise exception 'IRG-13c FAILED: draft invoice mutated to %', v_state;
  end if;
end $$;

-- =====================================================================
-- SECTION 7 — issued-unpaid blocking (sent / partially_paid / overdue)
-- =====================================================================
-- IRG-14: each issued-unpaid state blocks removal.
do $$
declare
  cid uuid; inv uuid; j jsonb; n int; adv uuid;
begin
  foreach cid in array array[
    'e9c00000-0000-0000-0000-0000000000e3',
    'e9c00000-0000-0000-0000-0000000000e4',
    'e9c00000-0000-0000-0000-0000000000e5'] loop
    j := public.get_case_advocate_fee_status(cid);
    if (j->>'can_remove')::boolean <> false
       or j->>'fee_status' <> 'unpaid_fees'
       or j->>'blocking_reason' <> 'unpaid_advocate_fees'
       or (j->>'unpaid_invoice_count')::int <> 1 then
      raise exception 'IRG-14 FAILED for case %: %', cid, j;
    end if;
    begin
      perform public.remove_case_advocate(cid);
      raise exception 'IRG-14b FAILED: removal accepted for %', cid;
    exception
      when others then
        if sqlerrm like 'IRG-14%' then raise; end if;
        if sqlerrm not like '%unpaid_advocate_fees%' then
          raise exception 'IRG-14b FAILED: unexpected error for %: %', cid, sqlerrm;
        end if;
    end;
    select advocate_id into adv from cases where id = cid;
    if adv is distinct from 'e9c00000-0000-0000-0000-0000000000b1' then
      raise exception 'IRG-14c FAILED: advocate_id changed on blocked removal (%)', cid;
    end if;
  end loop;
end $$;

-- =====================================================================
-- SECTION 8 — void non-blocking (CASE_VOID e6)
-- =====================================================================
-- IRG-15: void alone never blocks removal.
do $$
declare j jsonb;
begin
  j := public.get_case_advocate_fee_status('e9c00000-0000-0000-0000-0000000000e6');
  if (j->>'can_remove')::boolean <> true
     or (j->>'unpaid_invoice_count')::int <> 0 then
    raise exception 'IRG-15 FAILED: void blocked removal: %', j;
  end if;
end $$;

-- =====================================================================
-- SECTION 9 — terminal case guards (closed e7 / archived e8)
-- =====================================================================
-- IRG-16: closed/archived => can_remove=false, blocking_reason=case_not_open,
-- removal raises case_not_open, state + advocate_id unchanged.
do $$
declare
  cid uuid; expected public.case_state; j jsonb; adv uuid; st public.case_state;
begin
  foreach cid in array array[
    'e9c00000-0000-0000-0000-0000000000e7',
    'e9c00000-0000-0000-0000-0000000000e8'] loop
    j := public.get_case_advocate_fee_status(cid);
    if (j->>'can_remove')::boolean <> false
       or j->>'blocking_reason' <> 'case_not_open' then
      raise exception 'IRG-16 FAILED for %: %', cid, j;
    end if;
    begin
      perform public.remove_case_advocate(cid);
      raise exception 'IRG-16b FAILED: removal accepted on terminal case %', cid;
    exception
      when others then
        if sqlerrm like 'IRG-16%' then raise; end if;
        if sqlerrm not like '%case_not_open%' then
          raise exception 'IRG-16b FAILED: unexpected error for %: %', cid, sqlerrm;
        end if;
    end;
    select state, advocate_id into st, adv from cases where id = cid;
    expected := case cid
      when 'e9c00000-0000-0000-0000-0000000000e7' then 'closed'::public.case_state
      else 'archived'::public.case_state end;
    if st <> expected
       or adv is distinct from 'e9c00000-0000-0000-0000-0000000000b1' then
      raise exception 'IRG-16c FAILED: terminal case % mutated (state=%, adv=%)', cid, st, adv;
    end if;
  end loop;
end $$;

-- =====================================================================
-- SECTION 10 — grants + licensing invariants
-- =====================================================================
reset role;
-- IRG-17: private helper revoked from every client role.
do $$
begin
  if has_function_privilege('authenticated', 'public.case_fee_status_summary(uuid, uuid)', 'EXECUTE')
     or has_function_privilege('anon', 'public.case_fee_status_summary(uuid, uuid)', 'EXECUTE')
     or has_function_privilege('public', 'public.case_fee_status_summary(uuid, uuid)', 'EXECUTE')
     or has_function_privilege('service_role', 'public.case_fee_status_summary(uuid, uuid)', 'EXECUTE') then
    raise exception 'IRG-17 FAILED: case_fee_status_summary executable by a client role';
  end if;
end $$;

-- IRG-18: RPC EXECUTE = authenticated only.
do $$
declare
  fns text[] = array[
    'public.get_case_advocate_fee_status(uuid)',
    'public.remove_case_advocate(uuid, text, text)'];
  f text;
begin
  foreach f in array fns loop
    if not has_function_privilege('authenticated', f, 'EXECUTE') then
      raise exception 'IRG-18 FAILED: authenticated lacks EXECUTE on %', f;
    end if;
    if has_function_privilege('anon', f, 'EXECUTE')
       or has_function_privilege('public', f, 'EXECUTE')
       or has_function_privilege('service_role', f, 'EXECUTE') then
      raise exception 'IRG-18b FAILED: % granted beyond authenticated', f;
    end if;
  end loop;
end $$;

-- IRG-19: RAG licensing guard — section tables stay at zero rows.
do $$
declare n bigint;
begin
  select count(*) into n from legal_sections;
  if n <> 0 then
    raise exception 'IRG-19 FAILED: legal_sections has % rows', n;
  end if;
  select count(*) into n from case_legal_sections;
  if n <> 0 then
    raise exception 'IRG-19b FAILED: case_legal_sections has % rows', n;
  end if;
end $$;

reset role;
rollback;

select '*** ALL INVOICE RLS + REMOVAL GUARD TESTS PASSED ***' as result;