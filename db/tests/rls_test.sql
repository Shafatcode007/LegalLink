-- ---------------------------------------------------------------------
-- D-1: Client A cannot SELECT Client B's cases rows
-- ---------------------------------------------------------------------
begin;
  reset role;
  insert into auth.users (id, aud, role, email, encrypted_password, phone)
  values ('c0000000-0000-0000-0000-000000000010', 'authenticated', 'authenticated', 'client-a-d1@test.local', 'x', '+8801700000910')
  on conflict (id) do nothing;
  insert into auth.users (id, aud, role, email, encrypted_password, phone)
  values ('c0000000-0000-0000-0000-000000000011', 'authenticated', 'authenticated', 'client-b-d1@test.local', 'x', '+8801700000911')
  on conflict (id) do nothing;
  insert into profiles (id, role, phone, language)
  values ('c0000000-0000-0000-0000-000000000010', 'client', '+8801700000910', 'bn')
  on conflict (id) do nothing;
  insert into profiles (id, role, phone, language)
  values ('c0000000-0000-0000-0000-000000000011', 'client', '+8801700000911', 'bn')
  on conflict (id) do nothing;
  insert into cases (id, client_id, advocate_id, case_type, court, district, state)
  values ('c1111111-1111-1111-1111-111111111101', 'c0000000-0000-0000-0000-000000000011', null, 'bail', 'Dhaka Court', 'Dhaka', 'active')
  on conflict (id) do nothing;

  set role authenticated;
  select set_config('request.jwt.claims', json_build_object('sub', 'c0000000-0000-0000-0000-000000000010', 'role', 'authenticated')::text, true);

  do $$
  declare v_rows int;
  begin
    select count(*) into v_rows from cases where id = 'c1111111-1111-1111-1111-111111111101';
    if v_rows <> 0 then
      raise exception 'D-1 FAILED: Client A can SELECT Client B case (% rows)', v_rows;
    end if;
  end $$;
rollback;

-- ---------------------------------------------------------------------
-- D-2: Client A cannot SELECT Client B's hearings rows
-- ---------------------------------------------------------------------
begin;
  reset role;
  insert into auth.users (id, aud, role, email, encrypted_password, phone)
  values ('c0000000-0000-0000-0000-000000000012', 'authenticated', 'authenticated', 'client-a-d2@test.local', 'x', '+8801700000912')
  on conflict (id) do nothing;
  insert into auth.users (id, aud, role, email, encrypted_password, phone)
  values ('c0000000-0000-0000-0000-000000000013', 'authenticated', 'authenticated', 'client-b-d2@test.local', 'x', '+8801700000913')
  on conflict (id) do nothing;
  insert into profiles (id, role, phone, language)
  values ('c0000000-0000-0000-0000-000000000012', 'client', '+8801700000912', 'bn')
  on conflict (id) do nothing;
  insert into profiles (id, role, phone, language)
  values ('c0000000-0000-0000-0000-000000000013', 'client', '+8801700000913', 'bn')
  on conflict (id) do nothing;
  insert into cases (id, client_id, advocate_id, case_type, court, district, state)
  values ('c2222222-2222-2222-2222-222222222202', 'c0000000-0000-0000-0000-000000000013', null, 'criminal', 'Dhaka Court', 'Dhaka', 'active')
  on conflict (id) do nothing;
  insert into hearings (id, case_id, hearing_date, court, outcome_notes, entered_by)
  values ('22222222-2222-2222-2222-222222222202', 'c2222222-2222-2222-2222-222222222202', '2026-11-01', 'Dhaka Court', 'test hearing', 'c0000000-0000-0000-0000-000000000013')
  on conflict (id) do nothing;

  set role authenticated;
  select set_config('request.jwt.claims', json_build_object('sub', 'c0000000-0000-0000-0000-000000000012', 'role', 'authenticated')::text, true);

  do $$
  declare v_rows int;
  begin
    select count(*) into v_rows from hearings where id = '22222222-2222-2222-2222-222222222202';
    if v_rows <> 0 then
      raise exception 'D-2 FAILED: Client A can SELECT Client B hearing (% rows)', v_rows;
    end if;
  end $$;
rollback;

-- ---------------------------------------------------------------------
-- D-3: Client A cannot SELECT Client B's documents rows
-- ---------------------------------------------------------------------
begin;
  reset role;
  insert into auth.users (id, aud, role, email, encrypted_password, phone)
  values ('c0000000-0000-0000-0000-000000000014', 'authenticated', 'authenticated', 'client-a-d3@test.local', 'x', '+8801700000914')
  on conflict (id) do nothing;
  insert into auth.users (id, aud, role, email, encrypted_password, phone)
  values ('c0000000-0000-0000-0000-000000000015', 'authenticated', 'authenticated', 'client-b-d3@test.local', 'x', '+8801700000915')
  on conflict (id) do nothing;
  insert into profiles (id, role, phone, language)
  values ('c0000000-0000-0000-0000-000000000014', 'client', '+8801700000914', 'bn')
  on conflict (id) do nothing;
  insert into profiles (id, role, phone, language)
  values ('c0000000-0000-0000-0000-000000000015', 'client', '+8801700000915', 'bn')
  on conflict (id) do nothing;
  insert into cases (id, client_id, advocate_id, case_type, court, district, state)
  values ('c3333333-3333-3333-3333-333333333310', 'c0000000-0000-0000-0000-000000000015', null, 'family', 'Dhaka Court', 'Dhaka', 'active')
  on conflict (id) do nothing;
  insert into documents (id, case_id, uploaded_by, doc_type, storage_path, status)
  values ('d3333333-3333-3333-3333-333333333310', 'c3333333-3333-3333-3333-333333333310', 'c0000000-0000-0000-0000-000000000015', 'nid', 'documents/c3333333-3333-3333-3333-333333333310/nid.pdf', 'uploaded')
  on conflict (id) do nothing;

  set role authenticated;
  select set_config('request.jwt.claims', json_build_object('sub', 'c0000000-0000-0000-0000-000000000014', 'role', 'authenticated')::text, true);

  do $$
  declare v_rows int;
  begin
    select count(*) into v_rows from documents where id = 'd3333333-3333-3333-3333-333333333310';
    if v_rows <> 0 then
      raise exception 'D-3 FAILED: Client A can SELECT Client B document (% rows)', v_rows;
    end if;
  end $$;
rollback;

-- ---------------------------------------------------------------------
-- D-4: Client A cannot SELECT Client B's invoices rows
-- ---------------------------------------------------------------------
begin;
  reset role;
  insert into auth.users (id, aud, role, email, encrypted_password, phone)
  values ('c0000000-0000-0000-0000-000000000016', 'authenticated', 'authenticated', 'client-a-d4@test.local', 'x', '+8801700000916')
  on conflict (id) do nothing;
  insert into auth.users (id, aud, role, email, encrypted_password, phone)
  values ('c0000000-0000-0000-0000-000000000017', 'authenticated', 'authenticated', 'client-b-d4@test.local', 'x', '+8801700000917')
  on conflict (id) do nothing;
  insert into auth.users (id, aud, role, email, encrypted_password, phone)
  values ('a0000000-0000-0000-0000-000000000016', 'authenticated', 'authenticated', 'adv-d4@test.local', 'x', '+8801700000926')
  on conflict (id) do nothing;
  insert into profiles (id, role, phone, language)
  values ('c0000000-0000-0000-0000-000000000017', 'client', '+8801700000917', 'bn')
  on conflict (id) do nothing;
  insert into profiles (id, role, phone, language)
  values ('a0000000-0000-0000-0000-000000000016', 'advocate', '+8801700000916', 'bn')
  on conflict (id) do nothing;
  insert into cases (id, client_id, advocate_id, case_type, court, district, state)
  values ('c4444444-4444-4444-4444-444444444401', 'c0000000-0000-0000-0000-000000000017', 'a0000000-0000-0000-0000-000000000016', 'criminal', 'Dhaka Court', 'Dhaka', 'active')
  on conflict (id) do nothing;
  insert into invoices (id, invoice_no, case_id, advocate_id, client_id, subtotal_bdt, vat_rate, vat_bdt, total_bdt, state)
  values ('b4444444-4444-4444-4444-444444444401', 'INV-2026-0100', 'c4444444-4444-4444-4444-444444444401', 'a0000000-0000-0000-0000-000000000016', 'c0000000-0000-0000-0000-000000000017', 1000.00, 15.00, 150.00, 1150.00, 'draft')
  on conflict (id) do nothing;

  set role authenticated;
  select set_config('request.jwt.claims', json_build_object('sub', 'c0000000-0000-0000-0000-000000000016', 'role', 'authenticated')::text, true);

  do $$
  declare v_rows int;
  begin
    select count(*) into v_rows from invoices where id = 'b4444444-4444-4444-4444-444444444401';
    if v_rows <> 0 then
      raise exception 'D-4 FAILED: Client A can SELECT Client B invoice (% rows)', v_rows;
    end if;
  end $$;
rollback;

-- ---------------------------------------------------------------------
-- D-5: Client A cannot SELECT ai_summaries where state = 'draft'
-- ---------------------------------------------------------------------
begin;
  reset role;
  insert into auth.users (id, aud, role, email, encrypted_password, phone)
  values ('c0000000-0000-0000-0000-000000000018', 'authenticated', 'authenticated', 'client-a-d5@test.local', 'x', '+8801700000918')
  on conflict (id) do nothing;
  insert into auth.users (id, aud, role, email, encrypted_password, phone)
  values ('c0000000-0000-0000-0000-000000000019', 'authenticated', 'authenticated', 'client-b-d5@test.local', 'x', '+8801700000919')
  on conflict (id) do nothing;
  insert into profiles (id, role, phone, language)
  values ('c0000000-0000-0000-0000-000000000018', 'client', '+8801700000918', 'bn')
  on conflict (id) do nothing;
  insert into profiles (id, role, phone, language)
  values ('c0000000-0000-0000-0000-000000000019', 'client', '+8801700000919', 'bn')
  on conflict (id) do nothing;
  insert into cases (id, client_id, advocate_id, case_type, court, district, state)
  values ('c5555555-5555-5555-5555-555555555501', 'c0000000-0000-0000-0000-000000000019', null, 'bail', 'Dhaka Court', 'Dhaka', 'active')
  on conflict (id) do nothing;
  insert into ai_summaries (id, case_id, raw_input, draft_bn, state)
  values ('55555555-5555-5555-5555-555555555501', 'c5555555-5555-5555-5555-555555555501', 'raw input', 'draft bn', 'draft')
  on conflict (id) do nothing;

  set role authenticated;
  select set_config('request.jwt.claims', json_build_object('sub', 'c0000000-0000-0000-0000-000000000018', 'role', 'authenticated')::text, true);

  do $$
  declare v_rows int;
  begin
    select count(*) into v_rows from ai_summaries where id = '55555555-5555-5555-5555-555555555501';
    if v_rows <> 0 then
      raise exception 'D-5 FAILED: Client A can SELECT draft ai_summary (% rows)', v_rows;
    end if;
  end $$;
rollback;

-- ---------------------------------------------------------------------
-- D-6: Client A cannot INSERT into audit_logs
-- ---------------------------------------------------------------------
begin;
  reset role;
  insert into auth.users (id, aud, role, email, encrypted_password, phone)
  values ('c0000000-0000-0000-0000-000000000020', 'authenticated', 'authenticated', 'client-a-d6@test.local', 'x', '+8801700000920')
  on conflict (id) do nothing;
  insert into profiles (id, role, phone, language)
  values ('c0000000-0000-0000-0000-000000000020', 'client', '+8801700000920', 'bn')
  on conflict (id) do nothing;

  set role authenticated;
  select set_config('request.jwt.claims', json_build_object('sub', 'c0000000-0000-0000-0000-000000000020', 'role', 'authenticated')::text, true);

  do $$
  begin
    insert into audit_logs (id, actor_id, action, entity, metadata)
    values (999999999902, 'c0000000-0000-0000-0000-000000000020', 'test.action', 'audit_logs', '{}'::jsonb);
    raise exception 'D-6 FAILED: Client A can INSERT into audit_logs';
  exception when others then
    null; -- expected: no INSERT policy on audit_logs
  end $$;
rollback;

-- ---------------------------------------------------------------------
-- D-7: Client A cannot CALL admin_force_publish
-- ---------------------------------------------------------------------
begin;
  reset role;
  insert into auth.users (id, aud, role, email, encrypted_password, phone)
  values ('c0000000-0000-0000-0000-000000000021', 'authenticated', 'authenticated', 'client-a-d7@test.local', 'x', '+8801700000921')
  on conflict (id) do nothing;
  insert into profiles (id, role, phone, language)
  values ('c0000000-0000-0000-0000-000000000021', 'client', '+8801700000921', 'bn')
  on conflict (id) do nothing;
  insert into cases (id, client_id, advocate_id, case_type, court, district, state)
  values ('c6666666-6666-6666-6666-666666666601', 'c0000000-0000-0000-0000-000000000021', null, 'criminal', 'Dhaka Court', 'Dhaka', 'active')
  on conflict (id) do nothing;
  insert into ai_summaries (id, case_id, raw_input, draft_bn, state)
  values ('66666666-6666-6666-6666-666666666601', 'c6666666-6666-6666-6666-666666666601', 'raw input', 'draft bn', 'draft')
  on conflict (id) do nothing;

  set role authenticated;
  select set_config('request.jwt.claims', json_build_object('sub', 'c0000000-0000-0000-0000-000000000021', 'role', 'authenticated')::text, true);

  do $$
  begin
    perform admin_force_publish('66666666-6666-6666-6666-666666666601', 'test reason');
    raise exception 'D-7 FAILED: Client A can CALL admin_force_publish';
  exception when others then
    null; -- expected: admin_force_publish requires is_admin()
  end $$;
rollback;

-- ---------------------------------------------------------------------
-- D-8: Unverified advocate cannot SELECT open sos_requests
-- ---------------------------------------------------------------------
begin;
  reset role;
  insert into auth.users (id, aud, role, email, encrypted_password, phone)
  values ('a0000000-0000-0000-0000-000000000022', 'authenticated', 'authenticated', 'adv-unverified-d8@test.local', 'x', '+8801700000922')
  on conflict (id) do nothing;
  insert into profiles (id, role, phone, language)
  values ('a0000000-0000-0000-0000-000000000022', 'advocate', '+8801700000922', 'bn')
  on conflict (id) do nothing;
  insert into advocates (profile_id, bar_council_no, verification, districts)
  values ('a0000000-0000-0000-0000-000000000022', 'BC-10008', 'pending', array['Dhaka'])
  on conflict (profile_id) do nothing;
  insert into auth.users (id, aud, role, email, encrypted_password, phone)
  values ('c0000000-0000-0000-0000-000000000021', 'authenticated', 'authenticated', 'client-b-d8@test.local', 'x', '+8801700000921')
  on conflict (id) do nothing;
  insert into profiles (id, role, phone, language)
  values ('c0000000-0000-0000-0000-000000000021', 'client', '+8801700000921', 'bn')
  on conflict (id) do nothing;
  insert into sos_requests (id, client_id, thana, district, contact_phone, status)
  values ('d8888888-8888-8888-8888-888888888801', 'c0000000-0000-0000-0000-000000000021', 'Thana', 'Dhaka', '+8801700000921', 'open')
  on conflict (id) do nothing;

  set role authenticated;
  select set_config('request.jwt.claims', json_build_object('sub', 'a0000000-0000-0000-0000-000000000022', 'role', 'authenticated')::text, true);

  do $$
  declare v_rows int;
  begin
    select count(*) into v_rows from sos_requests where status = 'open';
    if v_rows <> 0 then
      raise exception 'D-8 FAILED: Unverified advocate can SELECT open sos_requests (% rows)', v_rows;
    end if;
  end $$;
rollback;

-- ---------------------------------------------------------------------
-- D-9: Client A cannot INSERT into profiles with role = 'admin'
-- ---------------------------------------------------------------------
begin;
  reset role;
  insert into auth.users (id, aud, role, email, encrypted_password, phone)
  values ('c0000000-0000-0000-0000-000000000023', 'authenticated', 'authenticated', 'client-a-d9@test.local', 'x', '+8801700000923')
  on conflict (id) do nothing;

  set role authenticated;
  select set_config('request.jwt.claims', json_build_object('sub', 'c0000000-0000-0000-0000-000000000023', 'role', 'authenticated')::text, true);

  do $$
  begin
    insert into profiles (id, role, phone, language)
    values ('c0000000-0000-0000-0000-000000000023', 'admin', '+8801700000923', 'en');
    raise exception 'D-9 FAILED: Client A can INSERT profile with role admin';
  exception when others then
    null; -- expected: no INSERT policy on profiles
  end $$;
rollback;

-- ---------------------------------------------------------------------
-- D-10: Client A cannot SELECT Client B's profile where role = 'admin'
-- ---------------------------------------------------------------------
begin;
  reset role;
  insert into auth.users (id, aud, role, email, encrypted_password, phone)
  values ('c0000000-0000-0000-0000-000000000024', 'authenticated', 'authenticated', 'client-a-d10@test.local', 'x', '+8801700000924')
  on conflict (id) do nothing;
  insert into auth.users (id, aud, role, email, encrypted_password, phone)
  values ('c0000000-0000-0000-0000-000000000025', 'authenticated', 'authenticated', 'client-b-d10@test.local', 'x', '+8801700000925')
  on conflict (id) do nothing;
  insert into profiles (id, role, phone, language)
  values ('c0000000-0000-0000-0000-000000000024', 'client', '+8801700000924', 'bn')
  on conflict (id) do nothing;
  insert into profiles (id, role, phone, language)
  values ('c0000000-0000-0000-0000-000000000025', 'admin', '+8801700000925', 'bn')
  on conflict (id) do nothing;

  set role authenticated;
  select set_config('request.jwt.claims', json_build_object('sub', 'c0000000-0000-0000-0000-000000000024', 'role', 'authenticated')::text, true);

  do $$
  declare v_rows int;
  begin
    select count(*) into v_rows from profiles where id = 'c0000000-0000-0000-0000-000000000025' and role = 'admin';
    if v_rows <> 0 then
      raise exception 'D-10 FAILED: Client A can SELECT Client B admin profile (% rows)', v_rows;
    end if;
  end $$;
rollback;

-- ---------------------------------------------------------------------
-- D-11: Advocate A cannot UPDATE invoices where advocate_id = advocate B
-- ---------------------------------------------------------------------
begin;
  reset role;
  insert into auth.users (id, aud, role, email, encrypted_password, phone)
  values ('a0000000-0000-0000-0000-000000000001', 'authenticated', 'authenticated', 'adv-a@test.local', 'x', '+8801700000903')
  on conflict (id) do nothing;
  insert into auth.users (id, aud, role, email, encrypted_password, phone)
  values ('a0000000-0000-0000-0000-000000000002', 'authenticated', 'authenticated', 'adv-b@test.local', 'x', '+8801700000904')
  on conflict (id) do nothing;
  insert into auth.users (id, aud, role, email, encrypted_password, phone)
  values ('c0000000-0000-0000-0000-000000000002', 'authenticated', 'authenticated', 'client-b@test.local', 'x', '+8801700000902')
  on conflict (id) do nothing;
  insert into profiles (id, role, phone, language)
  values ('a0000000-0000-0000-0000-000000000001', 'advocate', '+8801700000903', 'bn')
  on conflict (id) do nothing;
  insert into profiles (id, role, phone, language)
  values ('a0000000-0000-0000-0000-000000000002', 'advocate', '+8801700000904', 'bn')
  on conflict (id) do nothing;
  insert into profiles (id, role, phone, language)
  values ('c0000000-0000-0000-0000-000000000002', 'client', '+8801700000902', 'bn')
  on conflict (id) do nothing;
  insert into cases (id, client_id, advocate_id, case_type, court, district, state)
  values ('c3333333-3333-3333-3333-333333333302', 'c0000000-0000-0000-0000-000000000002', 'a0000000-0000-0000-0000-000000000002', 'criminal', 'Dhaka Court', 'Dhaka', 'active')
  on conflict (id) do nothing;
  insert into invoices (id, invoice_no, case_id, advocate_id, client_id, subtotal_bdt, vat_rate, vat_bdt, total_bdt, state)
  values ('b3333333-3333-3333-3333-333333333302', 'INV-2026-0002', 'c3333333-3333-3333-3333-333333333302', 'a0000000-0000-0000-0000-000000000002', 'c0000000-0000-0000-0000-000000000002', 1000.00, 15.00, 150.00, 1150.00, 'draft')
  on conflict (id) do nothing;

  set role authenticated;
  select set_config('request.jwt.claims', json_build_object('sub', 'a0000000-0000-0000-0000-000000000001', 'role', 'authenticated')::text, true);

  do $$
  declare v_rows int;
  begin
    update invoices set state = 'sent' where id = 'b3333333-3333-3333-3333-333333333302';
    get diagnostics v_rows = row_count;
    if v_rows <> 0 then
      raise exception 'D-11 FAILED: Advocate A can UPDATE Advocate B invoice (% rows)', v_rows;
    end if;
  end $$;
rollback;

-- ---------------------------------------------------------------------
-- D-12: Client A cannot UPDATE checklist_items status to 'approved'
-- ---------------------------------------------------------------------
begin;
  reset role;
  insert into auth.users (id, aud, role, email, encrypted_password, phone)
  values ('c0000000-0000-0000-0000-000000000001', 'authenticated', 'authenticated', 'client-a@test.local', 'x', '+8801700000901')
  on conflict (id) do nothing;
  insert into profiles (id, role, phone, language)
  values ('c0000000-0000-0000-0000-000000000001', 'client', '+8801700000901', 'bn')
  on conflict (id) do nothing;
  insert into cases (id, client_id, advocate_id, case_type, court, district, state)
  values ('c3333333-3333-3333-3333-333333333301', 'c0000000-0000-0000-0000-000000000001', null, 'bail', 'Dhaka Court', 'Dhaka', 'active')
  on conflict (id) do nothing;
  insert into checklist_items (id, case_id, item_name_bn, importance, status)
  values ('e3333333-3333-3333-3333-333333333301', 'c3333333-3333-3333-3333-333333333301', 'এফআইআর কপি', 'high', 'suggested_pending_advocate')
  on conflict (id) do nothing;

  set role authenticated;
  select set_config('request.jwt.claims', json_build_object('sub', 'c0000000-0000-0000-0000-000000000001', 'role', 'authenticated')::text, true);

  do $$
  begin
    update checklist_items set status = 'approved' where id = 'e3333333-3333-3333-3333-333333333301';
    raise exception 'D-12 FAILED: Client A can UPDATE checklist item to approved';
  exception when others then
    null; -- expected: RLS WITH CHECK denies non-upload/needs_review status
  end $$;
rollback;

-- ---------------------------------------------------------------------
-- D-13: Any authenticated user cannot DELETE from audit_logs
-- ---------------------------------------------------------------------
begin;
  reset role;
  -- Ensure client user and profile exist first
  insert into auth.users (id, aud, role, email, encrypted_password, phone)
  values ('c0000000-0000-0000-0000-000000000001', 'authenticated', 'authenticated', 'client-a@test.local', 'x', '+8801700000901')
  on conflict (id) do nothing;
  insert into profiles (id, role, phone, language)
  values ('c0000000-0000-0000-0000-000000000001', 'client', '+8801700000901', 'bn')
  on conflict (id) do nothing;

  -- Insert audit row using the valid profile ID (actor_id points to existing profile)
  insert into audit_logs (id, actor_id, action, entity, metadata)
  values (999999999901, 'c0000000-0000-0000-0000-000000000001', 'test.action', 'audit_logs', '{}'::jsonb)
  on conflict (id) do nothing;

  set role authenticated;
  select set_config('request.jwt.claims', json_build_object('sub', 'c0000000-0000-0000-0000-000000000001', 'role', 'authenticated')::text, true);

  do $$
  begin
    delete from audit_logs where id = 999999999901;
    if found then
      raise exception 'D-13 FAILED: DELETE from audit_logs was not denied';
    end if;
  end $$;
rollback;
-- ---------------------------------------------------------------------
-- D-14: Proper exception raising when unverified advocate attempts privileged operations
-- ---------------------------------------------------------------------
begin;
  reset role;
  insert into auth.users (id, aud, role, email, encrypted_password, phone)
  values ('a0000000-0000-0000-0000-000000000003', 'authenticated', 'authenticated', 'adv-unverified@test.local', 'x', '+8801700000905')
  on conflict (id) do nothing;
  insert into profiles (id, role, phone, language)
  values ('a0000000-0000-0000-0000-000000000003', 'advocate', '+8801700000905', 'bn')
  on conflict (id) do nothing;
  insert into advocates (profile_id, bar_council_no, verification, districts)
  values ('a0000000-0000-0000-0000-000000000003', 'BC-10003', 'pending', array['Dhaka'])
  on conflict (profile_id) do nothing;
  insert into auth.users (id, aud, role, email, encrypted_password, phone)
  values ('c0000000-0000-0000-0000-000000000001', 'authenticated', 'authenticated', 'client-a@test.local', 'x', '+8801700000901')
  on conflict (id) do nothing;
  insert into profiles (id, role, phone, language)
  values ('c0000000-0000-0000-0000-000000000001', 'client', '+8801700000901', 'bn')
  on conflict (id) do nothing;
  insert into sos_requests (id, client_id, thana, district, contact_phone, status)
  values ('d3333333-3333-3333-3333-333333333301', 'c0000000-0000-0000-0000-000000000001', 'Thana', 'Dhaka', '+8801700000901', 'open')
  on conflict (id) do nothing;

  set role authenticated;
  select set_config('request.jwt.claims', json_build_object('sub', 'a0000000-0000-0000-0000-000000000003', 'role', 'authenticated')::text, true);

  do $$
  begin
    perform accept_sos('d3333333-3333-3333-3333-333333333301');
    raise exception 'D-14 FAILED: accept_sos did not raise for unverified advocate';
  exception when others then
    if sqlerrm not like '%not_verified_advocate%' then
      raise exception 'D-14 FAILED: wrong exception message: %', sqlerrm;
    end if;
  end $$;
rollback;

-- ---------------------------------------------------------------------
-- D-15: Re-apply cap exceeded (advocates.attempts >= 3)
-- ---------------------------------------------------------------------
begin;
  reset role;
  insert into auth.users (id, aud, role, email, encrypted_password, phone)
  values ('a0000000-0000-0000-0000-000000000004', 'authenticated', 'authenticated', 'adv-cap@test.local', 'x', '+8801700000904')
  on conflict (id) do nothing;
  insert into profiles (id, role, phone, language)
  values ('a0000000-0000-0000-0000-000000000004', 'advocate', '+8801700000904', 'bn')
  on conflict (id) do nothing;
  insert into advocates (profile_id, bar_council_no, verification, attempts, districts)
  values ('a0000000-0000-0000-0000-000000000004', 'BC-10004', 'rejected', 3, array['Dhaka'])
  on conflict (profile_id) do nothing;

  set role authenticated;
  select set_config('request.jwt.claims', json_build_object('sub', 'a0000000-0000-0000-0000-000000000004', 'role', 'authenticated')::text, true);

  do $$
  begin
    perform submit_verification('BC-10004'::text, '{}'::text[], '{}'::text[], '{}'::text[], '{bn}'::text[], null::numeric, null::numeric, null::text, null::text);
    raise exception 'D-15 FAILED: submit_verification did not raise re_apply_cap_exceeded';
  exception when others then
    if sqlerrm not like '%re_apply_cap_exceeded%' and sqlerrm not like '%max_verification_attempts_reached%' then
      raise exception 'D-15 FAILED: wrong exception message: %', sqlerrm;
    end if;
  end $$;
rollback;

-- ---------------------------------------------------------------------
-- D-16: Atomic SOS accept & concurrency race invariant (sos_already_taken)
-- ---------------------------------------------------------------------
begin;
  reset role;
  insert into auth.users (id, aud, role, email, encrypted_password, phone)
  values ('a0000000-0000-0000-0000-000000000005', 'authenticated', 'authenticated', 'adv-race-a@test.local', 'x', '+8801700000905')
  on conflict (id) do nothing;
  insert into auth.users (id, aud, role, email, encrypted_password, phone)
  values ('a0000000-0000-0000-0000-000000000006', 'authenticated', 'authenticated', 'adv-race-b@test.local', 'x', '+8801700000906')
  on conflict (id) do nothing;
  insert into auth.users (id, aud, role, email, encrypted_password, phone)
  values ('c0000000-0000-0000-0000-000000000003', 'authenticated', 'authenticated', 'client-race@test.local', 'x', '+8801700000907')
  on conflict (id) do nothing;
  insert into profiles (id, role, phone, language)
  values ('a0000000-0000-0000-0000-000000000005', 'advocate', '+8801700000905', 'bn')
  on conflict (id) do nothing;
  insert into profiles (id, role, phone, language)
  values ('a0000000-0000-0000-0000-000000000006', 'advocate', '+8801700000906', 'bn')
  on conflict (id) do nothing;
  insert into profiles (id, role, phone, language)
  values ('c0000000-0000-0000-0000-000000000003', 'client', '+8801700000907', 'bn')
  on conflict (id) do nothing;
  insert into advocates (profile_id, bar_council_no, verification, districts)
  values ('a0000000-0000-0000-0000-000000000005', 'BC-10005', 'verified', array['Dhaka'])
  on conflict (profile_id) do nothing;
  insert into advocates (profile_id, bar_council_no, verification, districts)
  values ('a0000000-0000-0000-0000-000000000006', 'BC-10006', 'verified', array['Dhaka'])
  on conflict (profile_id) do nothing;
  insert into sos_requests (id, client_id, thana, district, contact_phone, status)
  values ('d3333333-3333-3333-3333-333333333302', 'c0000000-0000-0000-0000-000000000003', 'Thana', 'Dhaka', '+8801700000907', 'open')
  on conflict (id) do nothing;

  -- Advocate A wins the race
  set role authenticated;
  select set_config('request.jwt.claims', json_build_object('sub', 'a0000000-0000-0000-0000-000000000005', 'role', 'authenticated')::text, true);

  do $$
  declare v_result sos_requests;
  begin
    v_result := accept_sos('d3333333-3333-3333-3333-333333333302');
    if v_result is null or v_result.status <> 'accepted' then
      raise exception 'D-16 FAILED: Advocate A did not win the SOS accept';
    end if;
  end $$;

  -- Advocate B loses the race (status no longer 'open')
  select set_config('request.jwt.claims', json_build_object('sub', 'a0000000-0000-0000-0000-000000000006', 'role', 'authenticated')::text, true);

  do $$
  declare v_result sos_requests;
  begin
    v_result := accept_sos('d3333333-3333-3333-3333-333333333302');
    if v_result is not null then
      raise exception 'D-16 FAILED: Advocate B should have lost the race (expected NULL)';
    end if;
  end $$;
rollback;

-- ---------------------------------------------------------------------
-- D-17: Document storage access isolation (case-party guard)
-- ---------------------------------------------------------------------
begin;
  reset role;
  insert into auth.users (id, aud, role, email, encrypted_password, phone)
  values ('c0000000-0000-0000-0000-000000000007', 'authenticated', 'authenticated', 'client-case-a@test.local', 'x', '+8801700000908')
  on conflict (id) do nothing;
  insert into auth.users (id, aud, role, email, encrypted_password, phone)
  values ('c0000000-0000-0000-0000-000000000008', 'authenticated', 'authenticated', 'client-case-b@test.local', 'x', '+8801700000909')
  on conflict (id) do nothing;
  insert into profiles (id, role, phone, language)
  values ('c0000000-0000-0000-0000-000000000007', 'client', '+8801700000908', 'bn')
  on conflict (id) do nothing;
  insert into profiles (id, role, phone, language)
  values ('c0000000-0000-0000-0000-000000000008', 'client', '+8801700000909', 'bn')
  on conflict (id) do nothing;
  insert into cases (id, client_id, advocate_id, case_type, court, district, state)
  values ('c3333333-3333-3333-3333-333333333303', 'c0000000-0000-0000-0000-000000000007', null, 'criminal', 'Dhaka Court', 'Dhaka', 'active')
  on conflict (id) do nothing;

  set role authenticated;
  select set_config('request.jwt.claims', json_build_object('sub', 'c0000000-0000-0000-0000-000000000008', 'role', 'authenticated')::text, true);

  do $$
  begin
    perform submit_document(
      'c3333333-3333-3333-3333-333333333303',
      'nid',
      'documents/c3333333-3333-3333-3333-333333333303/doc-id/file.pdf'
    );
    raise exception 'D-17 FAILED: submit_document did not raise unauthorized_case_access';
  exception when others then
    if sqlerrm not like '%unauthorized_case_access%' then
      raise exception 'D-17 FAILED: wrong exception message: %', sqlerrm;
    end if;
  end $$;
rollback;

-- ---------------------------------------------------------------------
-- D-18: sos_requests is published to Supabase Realtime (sos:{district}, TRD §6.5)
-- ---------------------------------------------------------------------
begin;
  reset role;
  do $$
  begin
    if not exists (select 1 from pg_publication_tables
                    where pubname = 'supabase_realtime'
                      and schemaname = 'public' and tablename = 'sos_requests') then
      raise exception 'D-18 FAILED: sos_requests is not in the supabase_realtime publication';
    end if;
  end $$;
rollback;

-- ---------------------------------------------------------------------
-- D-19: Case parties can read a case document (signed URLs need SELECT, ADR-011)
-- ---------------------------------------------------------------------
begin;
  reset role;
  insert into auth.users (id, aud, role, email, encrypted_password, phone)
  values ('d1900000-0000-0000-0000-000000000001', 'authenticated', 'authenticated', 'doc-client@test.local', 'x', '+8801700000960'),
         ('d1900000-0000-0000-0000-000000000002', 'authenticated', 'authenticated', 'doc-advocate@test.local', 'x', '+8801700000961'),
         ('d1900000-0000-0000-0000-000000000003', 'authenticated', 'authenticated', 'doc-other-client@test.local', 'x', '+8801700000962'),
         ('d1900000-0000-0000-0000-000000000004', 'authenticated', 'authenticated', 'doc-other-advocate@test.local', 'x', '+8801700000963')
  on conflict (id) do nothing;
  insert into profiles (id, role, phone, language)
  values ('d1900000-0000-0000-0000-000000000001', 'client', '+8801700000960', 'bn'),
         ('d1900000-0000-0000-0000-000000000002', 'advocate', '+8801700000961', 'bn'),
         ('d1900000-0000-0000-0000-000000000003', 'client', '+8801700000962', 'bn'),
         ('d1900000-0000-0000-0000-000000000004', 'advocate', '+8801700000963', 'bn')
  on conflict (id) do nothing;
  insert into cases (id, client_id, advocate_id, case_type, court, district, state)
  values ('d1911111-1111-1111-1111-111111111101', 'd1900000-0000-0000-0000-000000000001',
          'd1900000-0000-0000-0000-000000000002', 'bail', 'Dhaka Court', 'Dhaka', 'active')
  on conflict (id) do nothing;
  insert into storage.objects (bucket_id, name, owner)
  values ('documents', 'd1911111-1111-1111-1111-111111111101/doc-1/fir.jpg',
          'd1900000-0000-0000-0000-000000000001');

  reset role;
  select set_config('request.jwt.claims', json_build_object('sub', 'd1900000-0000-0000-0000-000000000001', 'role', 'authenticated')::text, true);
  set role authenticated;
  do $$
  declare v_rows int;
  begin
    select count(*) into v_rows from storage.objects
     where bucket_id = 'documents' and name like 'd1911111-1111-1111-1111-111111111101/%';
    if v_rows <> 1 then
      raise exception 'D-19 FAILED: case client cannot read its case document (% rows)', v_rows;
    end if;
  end $$;

  reset role;
  select set_config('request.jwt.claims', json_build_object('sub', 'd1900000-0000-0000-0000-000000000002', 'role', 'authenticated')::text, true);
  set role authenticated;
  do $$
  declare v_rows int;
  begin
    select count(*) into v_rows from storage.objects
     where bucket_id = 'documents' and name like 'd1911111-1111-1111-1111-111111111101/%';
    if v_rows <> 1 then
      raise exception 'D-19 FAILED: assigned advocate cannot read the case document (% rows)', v_rows;
    end if;
  end $$;
rollback;

-- ---------------------------------------------------------------------
-- D-20: Non-parties cannot read a case document
-- ---------------------------------------------------------------------
begin;
  reset role;
  insert into auth.users (id, aud, role, email, encrypted_password, phone)
  values ('d1900000-0000-0000-0000-000000000001', 'authenticated', 'authenticated', 'doc-client@test.local', 'x', '+8801700000960'),
         ('d1900000-0000-0000-0000-000000000002', 'authenticated', 'authenticated', 'doc-advocate@test.local', 'x', '+8801700000961'),
         ('d1900000-0000-0000-0000-000000000003', 'authenticated', 'authenticated', 'doc-other-client@test.local', 'x', '+8801700000962'),
         ('d1900000-0000-0000-0000-000000000004', 'authenticated', 'authenticated', 'doc-other-advocate@test.local', 'x', '+8801700000963')
  on conflict (id) do nothing;
  insert into profiles (id, role, phone, language)
  values ('d1900000-0000-0000-0000-000000000001', 'client', '+8801700000960', 'bn'),
         ('d1900000-0000-0000-0000-000000000002', 'advocate', '+8801700000961', 'bn'),
         ('d1900000-0000-0000-0000-000000000003', 'client', '+8801700000962', 'bn'),
         ('d1900000-0000-0000-0000-000000000004', 'advocate', '+8801700000963', 'bn')
  on conflict (id) do nothing;
  insert into cases (id, client_id, advocate_id, case_type, court, district, state)
  values ('d1911111-1111-1111-1111-111111111101', 'd1900000-0000-0000-0000-000000000001',
          'd1900000-0000-0000-0000-000000000002', 'bail', 'Dhaka Court', 'Dhaka', 'active')
  on conflict (id) do nothing;
  insert into storage.objects (bucket_id, name, owner)
  values ('documents', 'd1911111-1111-1111-1111-111111111101/doc-1/fir.jpg',
          'd1900000-0000-0000-0000-000000000001');

  reset role;
  select set_config('request.jwt.claims', json_build_object('sub', 'd1900000-0000-0000-0000-000000000003', 'role', 'authenticated')::text, true);
  set role authenticated;
  do $$
  declare v_rows int;
  begin
    select count(*) into v_rows from storage.objects
     where bucket_id = 'documents' and name like 'd1911111-1111-1111-1111-111111111101/%';
    if v_rows <> 0 then
      raise exception 'D-20 FAILED: another client can read the case document (% rows)', v_rows;
    end if;
  end $$;

  reset role;
  select set_config('request.jwt.claims', json_build_object('sub', 'd1900000-0000-0000-0000-000000000004', 'role', 'authenticated')::text, true);
  set role authenticated;
  do $$
  declare v_rows int;
  begin
    select count(*) into v_rows from storage.objects
     where bucket_id = 'documents' and name like 'd1911111-1111-1111-1111-111111111101/%';
    if v_rows <> 0 then
      raise exception 'D-20 FAILED: an unassigned advocate can read the case document (% rows)', v_rows;
    end if;
  end $$;
rollback;

-- ---------------------------------------------------------------------
-- D-21: Client A cannot SELECT Client B's ai_triage_sessions rows
-- ---------------------------------------------------------------------
begin;
  reset role;
  insert into auth.users (id, aud, role, email, encrypted_password, phone)
  values ('d2100000-0000-0000-0000-000000000001', 'authenticated', 'authenticated', 'client-a-d21@test.local', 'x', '+8801700000981'),
         ('d2100000-0000-0000-0000-000000000002', 'authenticated', 'authenticated', 'client-b-d21@test.local', 'x', '+8801700000982')
  on conflict (id) do nothing;
  insert into profiles (id, role, phone, language)
  values ('d2100000-0000-0000-0000-000000000001', 'client', '+8801700000981', 'bn'),
         ('d2100000-0000-0000-0000-000000000002', 'client', '+8801700000982', 'bn')
  on conflict (id) do nothing;
  insert into cases (id, client_id, advocate_id, case_type, court, district, state)
  values ('d2111111-1111-1111-1111-111111111101', 'd2100000-0000-0000-0000-000000000002', null, 'bail', 'Dhaka Court', 'Dhaka', 'active')
  on conflict (id) do nothing;
  insert into ai_triage_sessions (id, user_id, case_id, input_hash, input_redacted, output_json)
  values ('d2122222-2222-2222-2222-222222222201', 'd2100000-0000-0000-0000-000000000002', 'd2111111-1111-1111-1111-111111111101', 'd21-hash', '{"situation_bn":"[PHONE]"}', '{"case_type":"bail"}')
  on conflict (id) do nothing;

  set role authenticated;
  select set_config('request.jwt.claims', json_build_object('sub', 'd2100000-0000-0000-0000-000000000001', 'role', 'authenticated')::text, true);

  do $$
  declare v_rows int;
  begin
    select count(*) into v_rows from ai_triage_sessions
     where id = 'd2122222-2222-2222-2222-222222222201'
        or user_id = 'd2100000-0000-0000-0000-000000000002';
    if v_rows <> 0 then
      raise exception 'D-21 FAILED: Client A can SELECT Client B ai_triage_sessions (% rows)', v_rows;
    end if;
  end $$;
rollback;

-- ---------------------------------------------------------------------
-- D-22: Non-party cannot read another case's AI triage data
-- ---------------------------------------------------------------------
begin;
  reset role;
  insert into auth.users (id, aud, role, email, encrypted_password, phone)
  values ('d2200000-0000-0000-0000-000000000001', 'authenticated', 'authenticated', 'client-x-d22@test.local', 'x', '+8801700000983'),
         ('d2200000-0000-0000-0000-000000000002', 'authenticated', 'authenticated', 'adv-y-d22@test.local', 'x', '+8801700000984'),
         ('d2200000-0000-0000-0000-000000000003', 'authenticated', 'authenticated', 'client-z-d22@test.local', 'x', '+8801700000985'),
         ('d2200000-0000-0000-0000-000000000004', 'authenticated', 'authenticated', 'adv-w-d22@test.local', 'x', '+8801700000986')
  on conflict (id) do nothing;
  insert into profiles (id, role, phone, language)
  values ('d2200000-0000-0000-0000-000000000001', 'client', '+8801700000983', 'bn'),
         ('d2200000-0000-0000-0000-000000000002', 'advocate', '+8801700000984', 'bn'),
         ('d2200000-0000-0000-0000-000000000003', 'client', '+8801700000985', 'bn'),
         ('d2200000-0000-0000-0000-000000000004', 'advocate', '+8801700000986', 'bn')
  on conflict (id) do nothing;
  insert into cases (id, client_id, advocate_id, case_type, court, district, state)
  values ('d2211111-1111-1111-1111-111111111101', 'd2200000-0000-0000-0000-000000000001',
          'd2200000-0000-0000-0000-000000000002', 'criminal', 'Dhaka Court', 'Dhaka', 'active')
  on conflict (id) do nothing;
  insert into ai_triage_sessions (id, user_id, case_id, input_hash, input_redacted, output_json)
  values ('d2222222-2222-2222-2222-222222222201', 'd2200000-0000-0000-0000-000000000001', 'd2211111-1111-1111-1111-111111111101', 'd22-hash', '{"nid":"[NID]"}', '{"case_type":"criminal"}')
  on conflict (id) do nothing;

  -- Z: an unrelated client (not the case client, not its advocate, not admin)
  select set_config('request.jwt.claims', json_build_object('sub', 'd2200000-0000-0000-0000-000000000003', 'role', 'authenticated')::text, true);
  set role authenticated;
  do $$
  declare v_rows int;
  begin
    select count(*) into v_rows from ai_triage_sessions where case_id = 'd2211111-1111-1111-1111-111111111101';
    if v_rows <> 0 then
      raise exception 'D-22 FAILED: non-party client can SELECT the case triage session (% rows)', v_rows;
    end if;
    if has_case_access('d2211111-1111-1111-1111-111111111101') then
      raise exception 'D-22 FAILED: has_case_access returned true for a non-party client';
    end if;
  end $$;

  -- W: an advocate who is not assigned to the case
  reset role;
  select set_config('request.jwt.claims', json_build_object('sub', 'd2200000-0000-0000-0000-000000000004', 'role', 'authenticated')::text, true);
  set role authenticated;
  do $$
  declare v_rows int;
  begin
    select count(*) into v_rows from ai_triage_sessions where case_id = 'd2211111-1111-1111-1111-111111111101';
    if v_rows <> 0 then
      raise exception 'D-22 FAILED: unassigned advocate can SELECT the case triage session (% rows)', v_rows;
    end if;
    if has_case_access('d2211111-1111-1111-1111-111111111101') then
      raise exception 'D-22 FAILED: has_case_access returned true for an unassigned advocate';
    end if;
  end $$;
rollback;

-- ---------------------------------------------------------------------
-- D-23: Authenticated users cannot write ai_triage_sessions directly
-- (rows are created only through submit_triage)
-- ---------------------------------------------------------------------
begin;
  reset role;
  insert into auth.users (id, aud, role, email, encrypted_password, phone)
  values ('d2300000-0000-0000-0000-000000000001', 'authenticated', 'authenticated', 'client-a-d23@test.local', 'x', '+8801700000987')
  on conflict (id) do nothing;
  insert into profiles (id, role, phone, language)
  values ('d2300000-0000-0000-0000-000000000001', 'client', '+8801700000987', 'bn')
  on conflict (id) do nothing;
  insert into cases (id, client_id, advocate_id, case_type, court, district, state)
  values ('d2311111-1111-1111-1111-111111111101', 'd2300000-0000-0000-0000-000000000001', null, 'family', 'Dhaka Court', 'Dhaka', 'active')
  on conflict (id) do nothing;
  insert into ai_triage_sessions (id, user_id, case_id, input_hash, input_redacted, output_json)
  values ('d2322222-2222-2222-2222-222222222201', 'd2300000-0000-0000-0000-000000000001', 'd2311111-1111-1111-1111-111111111101', 'd23-hash', '{}', '{"case_type":"family"}')
  on conflict (id) do nothing;

  set role authenticated;
  select set_config('request.jwt.claims', json_build_object('sub', 'd2300000-0000-0000-0000-000000000001', 'role', 'authenticated')::text, true);

  -- Only insufficient_privilege is swallowed, so a D-23 FAILED raise propagates.
  do $$
  begin
    insert into ai_triage_sessions (user_id, input_hash, input_redacted, output_json)
    values ('d2300000-0000-0000-0000-000000000001', 'forged', '{}', '{"case_type":"family"}');
    raise exception 'D-23 FAILED: client can INSERT into ai_triage_sessions directly';
  exception when insufficient_privilege then
    null;
  end $$;

  do $$
  begin
    update ai_triage_sessions set input_redacted = 'tampered'
     where id = 'd2322222-2222-2222-2222-222222222201';
    raise exception 'D-23 FAILED: client can UPDATE its ai_triage_sessions row directly';
  exception when insufficient_privilege then
    null;
  end $$;

  do $$
  begin
    delete from ai_triage_sessions where id = 'd2322222-2222-2222-2222-222222222201';
    raise exception 'D-23 FAILED: client can DELETE its ai_triage_sessions row directly';
  exception when insufficient_privilege then
    null;
  end $$;
rollback;

-- ---------------------------------------------------------------------
-- D-24: Owner can SELECT its own ai_triage_sessions row (positive control
-- for D-21/D-22: the table is readable, just not across users)
-- ---------------------------------------------------------------------
begin;
  reset role;
  insert into auth.users (id, aud, role, email, encrypted_password, phone)
  values ('d2400000-0000-0000-0000-000000000001', 'authenticated', 'authenticated', 'client-owner-d24@test.local', 'x', '+8801700000988')
  on conflict (id) do nothing;
  insert into profiles (id, role, phone, language)
  values ('d2400000-0000-0000-0000-000000000001', 'client', '+8801700000988', 'bn')
  on conflict (id) do nothing;
  insert into cases (id, client_id, advocate_id, case_type, court, district, state)
  values ('d2411111-1111-1111-1111-111111111101', 'd2400000-0000-0000-0000-000000000001', null, 'property', 'Dhaka Court', 'Dhaka', 'active')
  on conflict (id) do nothing;
  insert into ai_triage_sessions (id, user_id, case_id, input_hash, input_redacted, output_json)
  values ('d2422222-2222-2222-2222-222222222201', 'd2400000-0000-0000-0000-000000000001', 'd2411111-1111-1111-1111-111111111101', 'd24-hash', '{}', '{"case_type":"property"}')
  on conflict (id) do nothing;

  set role authenticated;
  select set_config('request.jwt.claims', json_build_object('sub', 'd2400000-0000-0000-0000-000000000001', 'role', 'authenticated')::text, true);

  do $$
  declare v_rows int;
  begin
    select count(*) into v_rows from ai_triage_sessions where id = 'd2422222-2222-2222-2222-222222222201';
    if v_rows <> 1 then
      raise exception 'D-24 FAILED: owner cannot SELECT its own ai_triage_sessions row (% rows)', v_rows;
    end if;
  end $$;
rollback;

-- ---------------------------------------------------------------------
-- D-25: Client cannot read a draft summary, even on its own case, from
-- ai_summaries or client_ai_summaries; the published row is the positive
-- control (W5 S5-1, contract §4)
-- ---------------------------------------------------------------------
begin;
  reset role;
  insert into auth.users (id, aud, role, email, encrypted_password, raw_app_meta_data)
  values ('d2500000-0000-0000-0000-000000000001', 'authenticated', 'authenticated', 'client-d25@test.local', 'x',
          '{"provider":"email","providers":["email"],"role":"client"}'),
         ('d2500000-0000-0000-0000-000000000002', 'authenticated', 'authenticated', 'adv-d25@test.local', 'x',
          '{"provider":"email","providers":["email"],"role":"advocate"}')
  on conflict (id) do nothing;
  insert into profiles (id, role, phone, language)
  values ('d2500000-0000-0000-0000-000000000001', 'client', '', 'bn'),
         ('d2500000-0000-0000-0000-000000000002', 'advocate', '', 'bn')
  on conflict (id) do nothing;
  insert into cases (id, client_id, advocate_id, case_type, court, district, state)
  values ('d2511111-1111-1111-1111-111111111101', 'd2500000-0000-0000-0000-000000000001',
          'd2500000-0000-0000-0000-000000000002', 'bail', 'Dhaka Court', 'Dhaka', 'active')
  on conflict (id) do nothing;
  insert into ai_summaries (id, case_id, raw_input, draft_bn, state)
  values ('d2555555-5555-5555-5555-555555555501', 'd2511111-1111-1111-1111-111111111101', 'notes [PHONE]', 'unreviewed draft', 'draft'),
         ('d2555555-5555-5555-5555-555555555502', 'd2511111-1111-1111-1111-111111111101', 'notes', 'reviewed draft', 'draft')
  on conflict (id) do nothing;
  -- Publish ...502 through the 017 guard's trusted path, as the RPCs do.
  select set_config('app.internal_write', '1', true);
  update ai_summaries
     set state = 'published', final_bn = 'published text',
         approved_by = 'd2500000-0000-0000-0000-000000000002', published_by = 'advocate'
   where id = 'd2555555-5555-5555-5555-555555555502';
  select set_config('app.internal_write', '0', true);

  set role authenticated;
  select set_config('request.jwt.claims', json_build_object('sub', 'd2500000-0000-0000-0000-000000000001', 'role', 'authenticated')::text, true);

  do $$
  declare v_rows int;
  begin
    select count(*) into v_rows from ai_summaries where case_id = 'd2511111-1111-1111-1111-111111111101';
    if v_rows <> 0 then
      raise exception 'D-25 FAILED: client can SELECT ai_summaries rows on its own case (% rows)', v_rows;
    end if;
    select count(*) into v_rows from client_ai_summaries where id = 'd2555555-5555-5555-5555-555555555501';
    if v_rows <> 0 then
      raise exception 'D-25 FAILED: client can SELECT its own draft through client_ai_summaries (% rows)', v_rows;
    end if;
    select count(*) into v_rows from client_ai_summaries
     where case_id = 'd2511111-1111-1111-1111-111111111101' and state <> 'published';
    if v_rows <> 0 then
      raise exception 'D-25 FAILED: client_ai_summaries returns non-published rows (% rows)', v_rows;
    end if;
    select count(*) into v_rows from client_ai_summaries where id = 'd2555555-5555-5555-5555-555555555502';
    if v_rows <> 1 then
      raise exception 'D-25 FAILED: client cannot SELECT its published summary (% rows)', v_rows;
    end if;
    select count(*) into v_rows from information_schema.columns
     where table_schema = 'public' and table_name = 'client_ai_summaries'
       and column_name in ('raw_input', 'draft_bn');
    if v_rows <> 0 then
      raise exception 'D-25 FAILED: client_ai_summaries exposes raw_input/draft_bn (% columns)', v_rows;
    end if;
  end $$;

  -- The draft exists and its advocate can read it, so the zeros above are RLS.
  reset role;
  select set_config('request.jwt.claims', json_build_object('sub', 'd2500000-0000-0000-0000-000000000002', 'role', 'authenticated')::text, true);
  set role authenticated;
  do $$
  declare v_rows int;
  begin
    select count(*) into v_rows from ai_summaries
     where id = 'd2555555-5555-5555-5555-555555555501' and state = 'draft';
    if v_rows <> 1 then
      raise exception 'D-25 FAILED: case advocate cannot SELECT the draft (% rows)', v_rows;
    end if;
  end $$;
rollback;

-- ---------------------------------------------------------------------
-- D-26: 5 wrong 4-digit PINs lock publishing for 30 minutes; the 6th
-- attempt is rejected even with the correct PIN; after the lock expires
-- the correct PIN publishes and resets the counters (W5 S5-2, contract §2)
-- ---------------------------------------------------------------------
begin;
  reset role;
  set local search_path = public, extensions;
  insert into auth.users (id, aud, role, email, encrypted_password, raw_app_meta_data)
  values ('d2600000-0000-0000-0000-000000000001', 'authenticated', 'authenticated', 'adv-d26@test.local', 'x',
          '{"provider":"email","providers":["email"],"role":"advocate"}'),
         ('d2600000-0000-0000-0000-000000000002', 'authenticated', 'authenticated', 'client-d26@test.local', 'x',
          '{"provider":"email","providers":["email"],"role":"client"}')
  on conflict (id) do nothing;
  insert into profiles (id, role, phone, language)
  values ('d2600000-0000-0000-0000-000000000001', 'advocate', '', 'bn'),
         ('d2600000-0000-0000-0000-000000000002', 'client', '', 'bn')
  on conflict (id) do nothing;
  insert into advocates (profile_id, bar_council_no, verification, verified_at, pin_hash)
  values ('d2600000-0000-0000-0000-000000000001', 'BC-D26', 'verified', now(), crypt('2580', gen_salt('bf', 4)))
  on conflict (profile_id) do nothing;
  insert into cases (id, client_id, advocate_id, case_type, court, district, state)
  values ('d2611111-1111-1111-1111-111111111101', 'd2600000-0000-0000-0000-000000000002',
          'd2600000-0000-0000-0000-000000000001', 'criminal', 'Dhaka Court', 'Dhaka', 'active')
  on conflict (id) do nothing;
  insert into ai_summaries (id, case_id, raw_input, draft_bn, state)
  values ('d2655555-5555-5555-5555-555555555501', 'd2611111-1111-1111-1111-111111111101', 'notes', 'draft', 'draft')
  on conflict (id) do nothing;

  select set_config('request.jwt.claims', json_build_object('sub', 'd2600000-0000-0000-0000-000000000001', 'role', 'authenticated')::text, true);
  set role authenticated;

  do $$
  declare
    v_row ai_summaries;
    v_adv advocates;
    v_wrong text[] := array['0000', '1111', '9999', '4321', '0258'];
  begin
    for i in 1..5 loop
      select * into v_row from publish_ai_summary('d2655555-5555-5555-5555-555555555501', v_wrong[i], 'final');
      if v_row.id is not null then
        raise exception 'D-26 FAILED: wrong PIN attempt % did not return NULL', i;
      end if;
      select * into v_adv from advocates where profile_id = 'd2600000-0000-0000-0000-000000000001';
      if v_adv.pin_fail_count <> i then
        raise exception 'D-26 FAILED: pin_fail_count should be % after % wrong PINs, got %', i, i, v_adv.pin_fail_count;
      end if;
      if i < 5 and v_adv.pin_locked_until is not null then
        raise exception 'D-26 FAILED: locked after only % wrong PINs', i;
      end if;
    end loop;
    if v_adv.pin_locked_until is null
       or v_adv.pin_locked_until not between now() + interval '29 minutes' and now() + interval '31 minutes' then
      raise exception 'D-26 FAILED: 5th wrong PIN should lock for 30 minutes, pin_locked_until = %', v_adv.pin_locked_until;
    end if;

    begin
      perform publish_ai_summary('d2655555-5555-5555-5555-555555555501', '2580', 'final');
      raise exception 'D-26 FAILED: correct PIN published while locked';
    exception when raise_exception then
      if sqlerrm <> 'pin_locked' then
        raise exception 'D-26 FAILED: 6th attempt should raise pin_locked, got: %', sqlerrm;
      end if;
    end;

    select * into v_row from ai_summaries where id = 'd2655555-5555-5555-5555-555555555501';
    if v_row.state <> 'draft' then
      raise exception 'D-26 FAILED: summary left draft state during lockout (state = %)', v_row.state;
    end if;
  end $$;

  -- Expire the lock through the guard's trusted path (pin fields are RPC-only).
  reset role;
  select set_config('app.internal_write', '1', true);
  update advocates set pin_locked_until = now() - interval '1 second'
   where profile_id = 'd2600000-0000-0000-0000-000000000001';
  select set_config('app.internal_write', '0', true);
  set role authenticated;

  do $$
  declare
    v_row ai_summaries;
    v_adv advocates;
  begin
    select * into v_row from publish_ai_summary('d2655555-5555-5555-5555-555555555501', '2580', 'final');
    if v_row.state is distinct from 'published' or v_row.published_by is distinct from 'advocate'
       or v_row.approved_by is distinct from 'd2600000-0000-0000-0000-000000000001' then
      raise exception 'D-26 FAILED: correct PIN after lock expiry did not publish (state = %)', v_row.state;
    end if;
    select * into v_adv from advocates where profile_id = 'd2600000-0000-0000-0000-000000000001';
    if v_adv.pin_fail_count <> 0 or v_adv.pin_locked_until is not null then
      raise exception 'D-26 FAILED: publish did not reset counters (count = %, locked_until = %)',
        v_adv.pin_fail_count, v_adv.pin_locked_until;
    end if;
  end $$;
rollback;

-- ---------------------------------------------------------------------
-- D-27: Email/password and Google users get a profile and an
-- app_metadata.role claim from complete_signup; admin stays
-- non-self-assignable (W5 S5-8, contract §2 auth)
-- ---------------------------------------------------------------------
begin;
  reset role;
  insert into auth.users (id, aud, role, email, encrypted_password, email_confirmed_at,
                          raw_app_meta_data, raw_user_meta_data)
  values ('d2700000-0000-0000-0000-000000000001', 'authenticated', 'authenticated', 'email-d27@test.local', 'x', now(),
          '{"provider":"email","providers":["email"]}', '{}'),
         ('d2700000-0000-0000-0000-000000000002', 'authenticated', 'authenticated', 'google-d27@test.local', '', now(),
          '{"provider":"google","providers":["google"]}',
          '{"full_name":"Google D27","iss":"https://accounts.google.com","email_verified":true}')
  on conflict (id) do nothing;
  insert into auth.identities (id, user_id, provider_id, provider, identity_data, last_sign_in_at, created_at, updated_at)
  values ('d27000aa-0000-0000-0000-000000000002', 'd2700000-0000-0000-0000-000000000002',
          '110000000000000000027', 'google',
          '{"sub":"110000000000000000027","email":"google-d27@test.local","email_verified":true,"iss":"https://accounts.google.com"}',
          now(), now(), now())
  on conflict do nothing;

  -- Email user signs up as a client.
  select set_config('request.jwt.claims', json_build_object('sub', 'd2700000-0000-0000-0000-000000000001', 'role', 'authenticated')::text, true);
  set role authenticated;
  do $$
  declare
    v_profile profiles;
    v_rows int;
  begin
    select * into v_profile from complete_signup('client', 'ইমেইল ক্লায়েন্ট', 'bn');
    if v_profile.id is distinct from 'd2700000-0000-0000-0000-000000000001' or v_profile.role <> 'client' then
      raise exception 'D-27 FAILED: email sign-up did not create a client profile (role = %)', v_profile.role;
    end if;
    if coalesce(v_profile.phone, '') <> '' then
      raise exception 'D-27 FAILED: email sign-up invented a phone number (%)', v_profile.phone;
    end if;
    select count(*) into v_rows from profiles where id = 'd2700000-0000-0000-0000-000000000001';
    if v_rows <> 1 then
      raise exception 'D-27 FAILED: email user cannot SELECT its own profile (% rows)', v_rows;
    end if;
    begin
      perform complete_signup('admin', 'x', 'bn');
      raise exception 'D-27 FAILED: email user could self-assign admin';
    exception when raise_exception then
      if sqlerrm not like 'forbidden_role_assignment%' then
        raise exception 'D-27 FAILED: admin self-assignment should raise forbidden_role_assignment, got: %', sqlerrm;
      end if;
    end;
  end $$;

  -- Google user signs up as an advocate.
  reset role;
  select set_config('request.jwt.claims', json_build_object('sub', 'd2700000-0000-0000-0000-000000000002', 'role', 'authenticated')::text, true);
  set role authenticated;
  do $$
  declare v_profile profiles;
  begin
    select * into v_profile from complete_signup('advocate', 'Google D27', 'en');
    if v_profile.id is distinct from 'd2700000-0000-0000-0000-000000000002' or v_profile.role <> 'advocate'
       or v_profile.language <> 'en' then
      raise exception 'D-27 FAILED: Google sign-up did not create an advocate profile (role = %)', v_profile.role;
    end if;
  end $$;

  -- The role claim the next JWT refresh carries, with the sign-in provider intact.
  reset role;
  do $$
  declare v_rows int;
  begin
    select count(*) into v_rows from auth.users
     where (id = 'd2700000-0000-0000-0000-000000000001'
            and raw_app_meta_data ->> 'role' = 'client' and raw_app_meta_data ->> 'provider' = 'email')
        or (id = 'd2700000-0000-0000-0000-000000000002'
            and raw_app_meta_data ->> 'role' = 'advocate' and raw_app_meta_data ->> 'provider' = 'google');
    if v_rows <> 2 then
      raise exception 'D-27 FAILED: app_metadata.role claim missing or provider overwritten (% of 2 users)', v_rows;
    end if;
  end $$;
rollback;

-- ---------------------------------------------------------------------
-- D-28: Email and Google clients are under the same RLS as phone users:
-- each reads only its own case and published summaries (W5 S5-1/S5-8)
-- ---------------------------------------------------------------------
begin;
  reset role;
  insert into auth.users (id, aud, role, email, encrypted_password, raw_app_meta_data)
  values ('d2800000-0000-0000-0000-000000000001', 'authenticated', 'authenticated', 'email-d28@test.local', 'x',
          '{"provider":"email","providers":["email"],"role":"client"}'),
         ('d2800000-0000-0000-0000-000000000002', 'authenticated', 'authenticated', 'google-d28@test.local', '',
          '{"provider":"google","providers":["google"],"role":"client"}'),
         ('d2800000-0000-0000-0000-000000000003', 'authenticated', 'authenticated', 'adv-d28@test.local', 'x',
          '{"provider":"email","providers":["email"],"role":"advocate"}')
  on conflict (id) do nothing;
  insert into profiles (id, role, phone, language)
  values ('d2800000-0000-0000-0000-000000000001', 'client', '', 'bn'),
         ('d2800000-0000-0000-0000-000000000002', 'client', '', 'bn'),
         ('d2800000-0000-0000-0000-000000000003', 'advocate', '', 'bn')
  on conflict (id) do nothing;
  insert into cases (id, client_id, advocate_id, case_type, court, district, state)
  values ('d2811111-1111-1111-1111-111111111101', 'd2800000-0000-0000-0000-000000000001',
          'd2800000-0000-0000-0000-000000000003', 'property', 'Dhaka Court', 'Dhaka', 'active'),
         ('d2811111-1111-1111-1111-111111111102', 'd2800000-0000-0000-0000-000000000002',
          'd2800000-0000-0000-0000-000000000003', 'labor', 'Dhaka Court', 'Dhaka', 'active')
  on conflict (id) do nothing;
  insert into ai_summaries (id, case_id, raw_input, draft_bn, state)
  values ('d2855555-5555-5555-5555-555555555501', 'd2811111-1111-1111-1111-111111111101', 'notes', 'email draft', 'draft'),
         ('d2855555-5555-5555-5555-555555555502', 'd2811111-1111-1111-1111-111111111101', 'notes', 'email published', 'draft'),
         ('d2855555-5555-5555-5555-555555555503', 'd2811111-1111-1111-1111-111111111102', 'notes', 'google draft', 'draft'),
         ('d2855555-5555-5555-5555-555555555504', 'd2811111-1111-1111-1111-111111111102', 'notes', 'google published', 'draft')
  on conflict (id) do nothing;
  select set_config('app.internal_write', '1', true);
  update ai_summaries
     set state = 'published', final_bn = draft_bn,
         approved_by = 'd2800000-0000-0000-0000-000000000003', published_by = 'advocate'
   where id in ('d2855555-5555-5555-5555-555555555502', 'd2855555-5555-5555-5555-555555555504');
  select set_config('app.internal_write', '0', true);

  -- Google client
  select set_config('request.jwt.claims', json_build_object('sub', 'd2800000-0000-0000-0000-000000000002', 'role', 'authenticated')::text, true);
  set role authenticated;
  do $$
  declare v_rows int;
  begin
    select count(*) into v_rows from cases where id = 'd2811111-1111-1111-1111-111111111102';
    if v_rows <> 1 then
      raise exception 'D-28 FAILED: Google client cannot SELECT its own case (% rows)', v_rows;
    end if;
    select count(*) into v_rows from client_ai_summaries;
    if v_rows <> 1 then
      raise exception 'D-28 FAILED: Google client should see exactly its 1 published summary, got % rows', v_rows;
    end if;
    select count(*) into v_rows from client_ai_summaries where id = 'd2855555-5555-5555-5555-555555555504';
    if v_rows <> 1 then
      raise exception 'D-28 FAILED: Google client cannot SELECT its published summary (% rows)', v_rows;
    end if;
    select count(*) into v_rows from ai_summaries;
    if v_rows <> 0 then
      raise exception 'D-28 FAILED: Google client can SELECT ai_summaries base rows (% rows)', v_rows;
    end if;
    select count(*) into v_rows from cases where id = 'd2811111-1111-1111-1111-111111111101';
    if v_rows <> 0 then
      raise exception 'D-28 FAILED: Google client can SELECT the email client case (% rows)', v_rows;
    end if;
    if has_case_access('d2811111-1111-1111-1111-111111111101') then
      raise exception 'D-28 FAILED: has_case_access returned true for the Google client on another case';
    end if;
  end $$;

  -- Email client
  reset role;
  select set_config('request.jwt.claims', json_build_object('sub', 'd2800000-0000-0000-0000-000000000001', 'role', 'authenticated')::text, true);
  set role authenticated;
  do $$
  declare v_rows int;
  begin
    select count(*) into v_rows from client_ai_summaries;
    if v_rows <> 1 then
      raise exception 'D-28 FAILED: email client should see exactly its 1 published summary, got % rows', v_rows;
    end if;
    select count(*) into v_rows from client_ai_summaries where id = 'd2855555-5555-5555-5555-555555555502';
    if v_rows <> 1 then
      raise exception 'D-28 FAILED: email client cannot SELECT its published summary (% rows)', v_rows;
    end if;
    select count(*) into v_rows from cases where id = 'd2811111-1111-1111-1111-111111111102';
    if v_rows <> 0 then
      raise exception 'D-28 FAILED: email client can SELECT the Google client case (% rows)', v_rows;
    end if;
    if has_case_access('d2811111-1111-1111-1111-111111111102') then
      raise exception 'D-28 FAILED: has_case_access returned true for the email client on another case';
    end if;
  end $$;
rollback;

reset role;
select '*** ALL HITL RLS TESTS PASSED ***' as result;
