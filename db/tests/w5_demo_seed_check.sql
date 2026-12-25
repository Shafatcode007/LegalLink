-- db/tests/w5_demo_seed_check.sql
-- W5 (S5-3): the db/seed.sql Sprint 5 fixtures exist, are consistent, and
-- drive the W5 demo path: draft invisible -> PIN 1234 publish -> client
-- sees it; HTML invoices with items and payments.
-- Requires db/seed.sql. Read-only: everything runs inside begin ... rollback,
-- so it passes twice in a row. Run with psql -v ON_ERROR_STOP=1.
begin;
set local search_path = public, extensions;

do $$
declare
  adv uuid := 'e5000000-0000-0000-0000-000000000201';
  email_client uuid := 'e5000000-0000-0000-0000-000000000101';
  google_client uuid := 'e5000000-0000-0000-0000-000000000102';
  y integer := extract(year from now() at time zone 'Asia/Dhaka')::integer;
  v_rows int;
begin
  select count(*) into v_rows from checklist_templates
   where case_type = 'labor' and active;
  if v_rows < 2 then
    raise exception 'W5-SEED FAILED: expected at least 2 active labor templates, got %', v_rows;
  end if;

  -- Users: two email sign-ins and one Google sign-in, confirmed, with identities.
  select count(*) into v_rows from auth.users u
    join auth.identities i on i.user_id = u.id
   where u.email_confirmed_at is not null
     and ((u.id = adv and i.provider = 'email' and u.raw_app_meta_data ->> 'role' = 'advocate')
       or (u.id = email_client and i.provider = 'email' and u.raw_app_meta_data ->> 'role' = 'client')
       or (u.id = google_client and i.provider = 'google' and u.raw_app_meta_data ->> 'provider' = 'google'
           and u.raw_app_meta_data ->> 'role' = 'client'));
  if v_rows <> 3 then
    raise exception 'W5-SEED FAILED: expected 2 email + 1 Google confirmed users with identities, got %', v_rows;
  end if;
  select count(*) into v_rows from auth.users
   where id in (adv, email_client)
     and encrypted_password = crypt('LegalLink-W5-demo', encrypted_password);
  if v_rows <> 2 then
    raise exception 'W5-SEED FAILED: email users do not accept the demo password (% of 2)', v_rows;
  end if;
  select count(*) into v_rows from profiles
   where (id = adv and role = 'advocate') or (id in (email_client, google_client) and role = 'client');
  if v_rows <> 3 then
    raise exception 'W5-SEED FAILED: W5 profiles missing or wrong role (% of 3)', v_rows;
  end if;

  -- Advocate: verified, PIN 1234, not locked.
  select count(*) into v_rows from advocates
   where profile_id = adv and verification = 'verified' and pin_fail_count = 0
     and pin_locked_until is null and crypt('1234', pin_hash) = pin_hash;
  if v_rows <> 1 then
    raise exception 'W5-SEED FAILED: W5 advocate is not verified with PIN 1234 and clear counters';
  end if;

  -- Summaries: one live draft and one published.
  select count(*) into v_rows from ai_summaries
   where id = 'e5444444-4444-4444-4444-444444444401' and state = 'draft'
     and least(expires_at, created_at + interval '7 days') > now();
  if v_rows <> 1 then
    raise exception 'W5-SEED FAILED: demo draft summary missing, published or expired';
  end if;
  select count(*) into v_rows from ai_summaries
   where id = 'e5444444-4444-4444-4444-444444444402' and state = 'published'
     and final_bn is not null and published_by = 'advocate' and approved_by = adv;
  if v_rows <> 1 then
    raise exception 'W5-SEED FAILED: published summary missing';
  end if;

  -- Invoices: numbering, states, totals, items and payments agree.
  select count(*) into v_rows from invoices i
   where i.advocate_id = adv
     and i.invoice_no ~ ('^INV-' || y || '-000[1-3]$')
     and i.subtotal_bdt = (select sum(amount_bdt) from invoice_items where invoice_id = i.id)
     and i.paid_bdt = coalesce((select sum(amount_bdt) from payments where invoice_id = i.id), 0)
     and ((i.state = 'partially_paid' and i.paid_bdt > 0 and i.paid_bdt < i.total_bdt)
       or (i.state = 'paid' and i.paid_bdt = i.total_bdt)
       or (i.state = 'draft' and i.paid_bdt = 0));
  if v_rows <> 3 then
    raise exception 'W5-SEED FAILED: expected 3 consistent W5 invoices (partially_paid, paid, draft), got %', v_rows;
  end if;
  select count(distinct state) into v_rows from invoices where advocate_id = adv;
  if v_rows <> 3 then
    raise exception 'W5-SEED FAILED: W5 invoices should cover 3 states, got %', v_rows;
  end if;
  select count(*) into v_rows from invoice_counters
   where advocate_id = adv and invoice_year = y and last_no = 3;
  if v_rows <> 1 then
    raise exception 'W5-SEED FAILED: W5 invoice counter should be at 3 for %', y;
  end if;

  -- Denial-matrix precondition: phone advocates start the year at -0001.
  select count(*) into v_rows from invoice_counters
   where advocate_id in ('11111111-1111-1111-1111-111111111201', '11111111-1111-1111-1111-111111111202')
     and invoice_year = y;
  if v_rows <> 0 then
    raise exception 'W5-SEED FAILED: advocates ...201/...202 must have no % invoice counter', y;
  end if;
end $$;

set local role authenticated;
do $$
declare
  adv uuid := 'e5000000-0000-0000-0000-000000000201';
  email_client uuid := 'e5000000-0000-0000-0000-000000000101';
  google_client uuid := 'e5000000-0000-0000-0000-000000000102';
  draft uuid := 'e5444444-4444-4444-4444-444444444401';
  y integer := extract(year from now() at time zone 'Asia/Dhaka')::integer;
  v_row ai_summaries;
  v_rows int;
begin
  -- Email client: sees the published summaries of its case only (none yet).
  perform set_config('request.jwt.claims', json_build_object('sub', email_client, 'role', 'authenticated')::text, true);
  select count(*) into v_rows from client_ai_summaries where id = draft;
  if v_rows <> 0 then
    raise exception 'W5-SEED FAILED: email client can see the draft before publish';
  end if;
  select count(*) into v_rows from invoices where client_id <> email_client;
  if v_rows <> 0 then
    raise exception 'W5-SEED FAILED: email client can see % invoices of other clients', v_rows;
  end if;
  select count(*) into v_rows from invoices
   where id = 'e5666666-6666-6666-6666-666666666601' and state = 'partially_paid';
  if v_rows <> 1 then
    raise exception 'W5-SEED FAILED: email client cannot see its partially paid invoice';
  end if;

  -- Google client: its published summary and its paid invoice, nothing else.
  perform set_config('request.jwt.claims', json_build_object('sub', google_client, 'role', 'authenticated')::text, true);
  select count(*) into v_rows from client_ai_summaries;
  if v_rows <> 1 then
    raise exception 'W5-SEED FAILED: Google client should see 1 published summary, got %', v_rows;
  end if;
  select count(*) into v_rows from invoices where state = 'paid';
  if v_rows <> 1 or (select count(*) from invoices) <> 1 then
    raise exception 'W5-SEED FAILED: Google client should see only its paid invoice';
  end if;
  select count(*) into v_rows from payments;
  if v_rows <> 2 then
    raise exception 'W5-SEED FAILED: Google client should see the 2 payments on its invoice, got %', v_rows;
  end if;

  -- Advocate: PIN 1234 publishes the draft; next invoice number is -0004.
  perform set_config('request.jwt.claims', json_build_object('sub', adv, 'role', 'authenticated')::text, true);
  select * into v_row from publish_ai_summary(draft, '1234', 'চূড়ান্ত সারাংশ: দলিল জমা হয়েছে, পরবর্তী শুনানি ২১ দিন পর।');
  if v_row.state is distinct from 'published' then
    raise exception 'W5-SEED FAILED: PIN 1234 did not publish the demo draft';
  end if;
  if next_invoice_no(adv) <> 'INV-' || y || '-0004' then
    raise exception 'W5-SEED FAILED: next invoice number should be INV-%-0004', y;
  end if;

  -- Email client now sees the published text.
  perform set_config('request.jwt.claims', json_build_object('sub', email_client, 'role', 'authenticated')::text, true);
  select count(*) into v_rows from client_ai_summaries where id = draft and final_bn like 'চূড়ান্ত সারাংশ%';
  if v_rows <> 1 then
    raise exception 'W5-SEED FAILED: email client cannot see the summary after PIN publish';
  end if;
end $$;
rollback;

select '*** W5 DEMO SEED CHECK PASSED ***' as result;
