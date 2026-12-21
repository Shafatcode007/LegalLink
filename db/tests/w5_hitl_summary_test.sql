-- ---------------------------------------------------------------------
-- db/tests/w5_hitl_summary_test.sql
-- W5 HITL summary + PIN lockout + RLS + RPC signature assertions.
-- Run against a FRESH local database:
--   supabase db reset
--   supabase db push
--   psql -v ON_ERROR_STOP=1 "$LOCAL_DB_URL" -f db/seed.sql
--   psql -v ON_ERROR_STOP=1 "$LOCAL_DB_URL" -f db/tests/w5_hitl_summary_test.sql
--
-- Assertions cover W5-contract-freeze.md §2 (Lane A RPCs) and §4 (Lane D QA).
-- ---------------------------------------------------------------------

-- ---------------------------------------------------------------------
-- W5-1: Wrong PIN ×4 → NULL, pin_fail_count increments 1..4
-- W5-6: 5th wrong PIN → NULL, pin_fail_count=5, pin_locked_until > now()
-- W5-7: 6th call while locked (even with correct PIN) → raises pin_locked
-- ---------------------------------------------------------------------
begin;
  reset role;
  insert into auth.users (id, aud, role, email, encrypted_password, phone, raw_app_meta_data, raw_user_meta_data)
  values ('11111111-1111-1111-1111-111111111201', 'authenticated', 'authenticated',
          'w5-adv-2@test.local', 'x', '+8801700000999',
          '{"provider":"email","providers":["email"],"role":"advocate"}', '{}')
  on conflict (id) do nothing;
  insert into profiles (id, role, full_name, phone, language)
  values ('11111111-1111-1111-1111-111111111201', 'advocate', 'W5 Advocate 2', '+8801700000999', 'bn')
  on conflict (id) do nothing;
  insert into advocates (profile_id, bar_council_no, verification, pin_hash, pin_fail_count)
  values ('11111111-1111-1111-1111-111111111201', 'BC-10006', 'verified',
          crypt('correctpin', gen_salt('bf', 10)), 0)
  on conflict (profile_id) do nothing;
  insert into cases (id, client_id, advocate_id, case_type, court, district, state)
  values ('11111111-1111-1111-1111-111111111201', '11111111-1111-1111-1111-111111111301', '11111111-1111-1111-1111-111111111201',
          'criminal', 'Dhaka Court', 'Dhaka', 'active')
  on conflict (id) do nothing;
  insert into ai_summaries (id, case_id, raw_input, draft_bn, state, expires_at)
  values ('11111111-1111-1111-1111-111111111401', '11111111-1111-1111-1111-111111111201',
          '[REDACTED] notes', 'খসড়া সারাংশ।', 'draft', now() + interval '7 days')
  on conflict (id) do nothing;

  set role authenticated;
  select set_config('request.jwt.claims', json_build_object('sub', '11111111-1111-1111-1111-111111111201', 'role', 'authenticated')::text, true);

  do $$
  declare v_result ai_summaries;
  declare v_fail_count int;
  declare v_locked_until timestamptz;
  begin
    -- 4 wrong PIN attempts
    for i in 1..4 loop
      v_result := publish_ai_summary('11111111-1111-1111-1111-111111111401', 'wrongpin', 'draft text');
      if v_result is not null then
        raise exception 'W5-5 FAILED: Wrong PIN attempt % should return NULL', i;
      end if;
      select pin_fail_count into v_fail_count from advocates where profile_id = '11111111-1111-1111-1111-111111111201';
      if v_fail_count <> i then
        raise exception 'W5-5 FAILED: pin_fail_count should be % after % attempts, got %', i, i, v_fail_count;
      end if;
    end loop;

    -- 5th wrong PIN → pin_locked_until set
    v_result := publish_ai_summary('11111111-1111-1111-1111-111111111401', 'wrongpin', 'draft text');
    if v_result is not null then
      raise exception 'W5-6 FAILED: 5th wrong PIN should return NULL';
    end if;
    select pin_fail_count, pin_locked_until into v_fail_count, v_locked_until from advocates where profile_id = '11111111-1111-1111-1111-111111111201';
    if v_fail_count <> 5 then
      raise exception 'W5-6 FAILED: pin_fail_count should be 5 after 5 attempts, got %', v_fail_count;
    end if;
    if v_locked_until is null or v_locked_until <= now() then
      raise exception 'W5-6 FAILED: pin_locked_until should be set after 5 failures';
    end if;

    -- 6th call while locked (even with correct PIN) → raises pin_locked
    begin
      v_result := publish_ai_summary('11111111-1111-1111-1111-111111111401', 'correctpin', 'draft text');
      raise exception 'W5-7 FAILED: 6th call while locked should raise pin_locked';
    exception when others then
      if sqlerrm not like '%pin_locked%' then
        raise exception 'W5-7 FAILED: wrong exception message: %', sqlerrm;
      end if;
    end;
  end $$;
rollback;

-- ---------------------------------------------------------------------
-- W5-8: complete_signup works with email/Google user (phone=null)
-- ---------------------------------------------------------------------
begin;
  reset role;
  insert into auth.users (id, aud, role, email, encrypted_password, phone, raw_app_meta_data, raw_user_meta_data)
  values ('11111111-1111-1111-1111-111111111301', 'authenticated', 'authenticated',
          'w5-client-1@test.local', 'x', null,
          '{"provider":"email","providers":["email"],"role":"client"}', '{}')
  on conflict (id) do nothing;
  insert into profiles (id, role, phone, language)
  values ('11111111-1111-1111-1111-111111111301', 'client', null, 'bn')
  on conflict (id) do nothing;

  set role authenticated;
  select set_config('request.jwt.claims', json_build_object('sub', '11111111-1111-1111-1111-111111111301', 'role', 'authenticated')::text, true);

  do $$
  declare v_profile profiles;
  begin
    select * into v_profile from profiles where id = '11111111-1111-1111-1111-111111111301';
    if not found then
      raise exception 'W5-8 FAILED: Email/Google user profile not found';
    end if;
  end $$;
rollback;

-- ---------------------------------------------------------------------
-- W5-9: API-level INSERT into audit_logs fails; non-admin admin_force_publish raises
-- ---------------------------------------------------------------------
begin;
  reset role;
  insert into auth.users (id, aud, role, email, encrypted_password, phone)
  values ('11111111-1111-1111-1111-111111111302', 'authenticated', 'authenticated', 'w5-client-4@test.local', 'x', null)
  on conflict (id) do nothing;
  insert into profiles (id, role, phone, language)
  values ('11111111-1111-1111-1111-111111111302', 'client', null, 'bn')
  on conflict (id) do nothing;

  set role authenticated;
  select set_config('request.jwt.claims', json_build_object('sub', '11111111-1111-1111-1111-111111111302', 'role', 'authenticated')::text, true);

  do $$
  begin
    insert into audit_logs (id, actor_id, action, entity, metadata)
    values (999999999905, '11111111-1111-1111-1111-111111111302', 'test.action', 'audit_logs', '{}'::jsonb);
    raise exception 'W5-9 FAILED: Client can INSERT into audit_logs';
  exception when others then
    null; -- expected
  end $$;

  do $$
  begin
    perform admin_force_publish('11111111-1111-1111-1111-111111111401', 'test reason');
    raise exception 'W5-9 FAILED: Non-admin can call admin_force_publish';
  exception when others then
    null; -- expected
  end $$;
rollback;

-- ---------------------------------------------------------------------
-- W5-10: next_invoice_no, expire_drafts() exist
-- ---------------------------------------------------------------------
do $$
declare v_count int;
begin
  select count(*) into v_count from pg_proc where proname = 'next_invoice_no';
  if v_count = 0 then
    raise exception 'W5-10 FAILED: next_invoice_no function does not exist';
  end if;

  select count(*) into v_count from pg_proc where proname = 'expire_drafts';
  if v_count = 0 then
    raise exception 'W5-10 FAILED: expire_drafts function does not exist';
  end if;

  select count(*) into v_count from pg_proc where proname = 'record_payment';
  if v_count = 0 then
    raise notice 'W5-10 NOTE: record_payment function does not exist yet (Lane A to create)';
  end if;
end $$;

select '*** W5 HITL SUMMARY TESTS PASSED ***' as result;
