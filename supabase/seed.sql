-- db/seed.sql
-- LegalLink test/demo seed. Run against a FRESH local database only:
--   supabase db reset
--   psql -v ON_ERROR_STOP=1 "$LOCAL_DB_URL" -f db/seed.sql
-- Not idempotent by design. Never run against staging or prod.
-- Sources: TRD §5.9 (seed strategy), TRD §13 (test data), TRD §16.2 (G-1.1 run).
--
-- ISOLATION RULES (Round 4):
--   * db/tests/rls_test.sql is self-contained and must NOT depend on this file.
--   * CI (.github/workflows/rls.yml) never loads this file — seed drift must
--     not be able to mask or fabricate an RLS regression.
--
-- GUC RATIONALE (corrected vs Round-4 draft): app.internal_write is REQUIRED
-- for the draft->published UPDATE below — 017's ai_summaries_publish_guard
-- rejects any transition to 'published' without it. It is NOT required for
-- the advocates INSERTs: advocates_pin_guard's INSERT branch only rejects
-- NONZERO pin_fail_count / pin_locked_until, and these rows use column
-- defaults (pin_hash on insert is legitimate — it is the advocate's own
-- initial PIN, settable via set_publish_pin as well). `set local` dies with
-- this transaction; no session-level leak.
--
-- pgcrypto: search_path includes `extensions` (hosted Supabase installs
-- crypt/gen_salt there; legacy installs keep them in public — both resolve).
-- Same caveat as migration 018: errors only on bare Postgres without it.

begin;

set local search_path = public, extensions;
set local app.internal_write = '1';

-- =====================================================================
-- FIXTURE SHAPE WATCH (Rounds 3-4): auth.users columns vary across
-- Supabase versions. If a version rejects this insert, EDIT THIS BLOCK
-- ONLY; every downstream row references these uuids and nothing else
-- touches auth.users.
-- =====================================================================
insert into auth.users (id, aud, role, phone, raw_app_meta_data, raw_user_meta_data)
values
  ('11111111-1111-1111-1111-111111111101', 'authenticated', 'authenticated',
   '+8801700000001', '{"provider":"phone","providers":["phone"],"role":"client"}', '{}'),
  ('11111111-1111-1111-1111-111111111102', 'authenticated', 'authenticated',
   '+8801700000002', '{"provider":"phone","providers":["phone"],"role":"client"}', '{}'),
  ('11111111-1111-1111-1111-111111111103', 'authenticated', 'authenticated',
   '+8801700000003', '{"provider":"phone","providers":["phone"],"role":"client"}', '{}'),
  ('11111111-1111-1111-1111-111111111201', 'authenticated', 'authenticated',
   '+8801700000201', '{"provider":"phone","providers":["phone"],"role":"advocate"}', '{}'),
  ('11111111-1111-1111-1111-111111111202', 'authenticated', 'authenticated',
   '+8801700000202', '{"provider":"phone","providers":["phone"],"role":"advocate"}', '{}'),
  ('11111111-1111-1111-1111-111111111203', 'authenticated', 'authenticated',
   '+8801700000203', '{"provider":"phone","providers":["phone"],"role":"advocate"}', '{}'),
  ('11111111-1111-1111-1111-111111111204', 'authenticated', 'authenticated',
   '+8801700000204', '{"provider":"phone","providers":["phone"],"role":"advocate"}', '{}'),
  ('11111111-1111-1111-1111-111111111301', 'authenticated', 'authenticated',
   '+8801700000301', '{"provider":"phone","providers":["phone"],"role":"admin"}', '{}');

insert into profiles (id, role, full_name, phone, language)
values
  ('11111111-1111-1111-1111-111111111101', 'client',   'ক্লায়েন্ট ক',   '+8801700000001', 'bn'),
  ('11111111-1111-1111-1111-111111111102', 'client',   'ক্লায়েন্ট খ',   '+8801700000002', 'bn'),
  ('11111111-1111-1111-1111-111111111103', 'client',   'ক্লায়েন্ট গ',   '+8801700000003', 'bn'),
  ('11111111-1111-1111-1111-111111111201', 'advocate', 'এডভোকেট রহমান', '+8801700000201', 'bn'),
  ('11111111-1111-1111-1111-111111111202', 'advocate', 'এডভোকেট করিম',  '+8801700000202', 'bn'),
  ('11111111-1111-1111-1111-111111111203', 'advocate', 'এডভোকেট অপেক্ষমাণ', '+8801700000203', 'bn'),
  ('11111111-1111-1111-1111-111111111204', 'advocate', 'এডভোকেট ফারজানা', '+8801700000204', 'bn'),
  ('11111111-1111-1111-1111-111111111301', 'admin',    'প্ল্যাটফর্ম অ্যাডমিন', '+8801700000301', 'bn');

-- PIN 1234 for the three verified advocates; hashed, never plain (TRD §9.3).
-- Column check vs §2.2: profile_id, bar_council_no, years_practice,
-- specializations/courts/districts/languages (text[]), fee bounds + table
-- check (max >= min), verification enum, pin_hash — all present.
insert into advocates (
  profile_id, bar_council_no, years_practice, specializations, courts, districts,
  languages, fee_min_bdt, fee_max_bdt, verification, verified_at, reverify_due_at, pin_hash
)
values
  ('11111111-1111-1111-1111-111111111201', 'BC-10001', 12,
   '{bail,criminal}', '{Dhaka CMM Court 1}', '{Dhaka}', '{bn}', 5000, 15000,
   'verified', now(), now() + interval '1 year', crypt('1234', gen_salt('bf', 10))),
  ('11111111-1111-1111-1111-111111111202', 'BC-10002', 7,
   '{criminal,women_child}', '{Dhaka CMM Court 2}', '{Dhaka}', '{bn}', 4000, 12000,
   'verified', now(), now() + interval '1 year', crypt('1234', gen_salt('bf', 10))),
  ('11111111-1111-1111-1111-111111111203', 'BC-10003', 3,
   '{family}', '{Chattogram Family Court}', '{Chattogram}', '{bn}', null, null,
   'pending', null, null, null),
  -- The only verified family advocate: family cases need a match (#105).
  ('11111111-1111-1111-1111-111111111204', 'BC-10020', 6,
   '{family}', '{Dhaka Family Court}', '{Dhaka}', '{bn}', 3000, 9000,
   'verified', now(), now() + interval '1 year', crypt('1234', gen_salt('bf', 10)));

-- cases: case_type is free text (§2.4), state defaults but is set explicitly;
-- parties/transfer_log jsonb have defaults; case_number nullable.
insert into cases (id, client_id, advocate_id, case_type, court, district, state)
values
  ('33333333-3333-3333-3333-333333333301',
   '11111111-1111-1111-1111-111111111101', '11111111-1111-1111-1111-111111111201',
   'bail', 'Dhaka CMM Court 1', 'Dhaka', 'active'),
  ('33333333-3333-3333-3333-333333333302',
   '11111111-1111-1111-1111-111111111102', '11111111-1111-1111-1111-111111111202',
   'criminal', 'Dhaka CMM Court 2', 'Dhaka', 'active'),
  ('33333333-3333-3333-3333-333333333303',
   '11111111-1111-1111-1111-111111111103', null,
   'family', 'Chattogram Family Court', 'Chattogram', 'created');

-- consents.scope is text[] with default '{case_data}' (§2.5) — value matches.
insert into consents (case_id, client_id, advocate_id, scope)
values
  ('33333333-3333-3333-3333-333333333301',
   '11111111-1111-1111-1111-111111111101', '11111111-1111-1111-1111-111111111201', '{case_data}'),
  ('33333333-3333-3333-3333-333333333302',
   '11111111-1111-1111-1111-111111111102', '11111111-1111-1111-1111-111111111202', '{case_data}');

insert into hearings (case_id, hearing_date, court, outcome_notes, next_hearing_date,
                      entered_by, published_at)
values
  ('33333333-3333-3333-3333-333333333301', current_date - 7, 'Dhaka CMM Court 1',
   'জামিন আবেদন দাখিল; বিপক্ষ সময় চেয়েছে।', current_date + 14,
   '11111111-1111-1111-1111-111111111201', now());

-- Draft stays invisible to the client (G-1.1 step 15 probes this row).
insert into ai_summaries (id, case_id, raw_input, draft_bn, state)
values
  ('44444444-4444-4444-4444-444444444401',
   '33333333-3333-3333-3333-333333333301',
   '[REDACTED] notes', 'খসড়া: শুনানি অনুষ্ঠিত, পরবর্তী তারিখ নির্ধারিত।', 'draft');

-- Published row: insert as draft, then transition through the 017 update guard
-- with the GUC set (this UPDATE is what app.internal_write exists for in this
-- file). Positive exercise of the guard; NOT a substitute for the suite's
-- negative assertions.
insert into ai_summaries (id, case_id, raw_input, draft_bn, final_bn, state)
values
  ('44444444-4444-4444-4444-444444444402',
   '33333333-3333-3333-3333-333333333301',
   '[REDACTED] notes', 'খসড়া সারাংশ।',
   '১২ তারিখের শুনানিতে জামিনের আবেদন দাখিল হয়েছে; পরবর্তী শুনানি ১৪ দিন পর।', 'draft');

update ai_summaries
   set state = 'published',
       approved_by = '11111111-1111-1111-1111-111111111201',
       published_by = 'advocate'
 where id = '44444444-4444-4444-4444-444444444402';

-- checklist_templates: verified against TRD DDL — importance check
-- ('high','medium','low'), sort_order/active/created_at defaulted, id defaulted.
insert into checklist_templates (case_type, item_name_bn, item_name_en, importance, purpose_bn, sort_order)
values
  ('bail',   'এফআইআর কপি',                 'FIR copy',                 'high',   'মামলার মূল দলিল', 1),
  ('bail',   'গ্রেপ্তার মেমো',               'Arrest memo',              'high',   'গ্রেপ্তারের আইনি প্রমাণ', 2),
  ('bail',   'গ্রেপ্তার ব্যক্তির এনআইডি',    'Arrested person NID',      'medium', 'পরিচয় যাচাই', 3),
  ('criminal','এফআইআর কপি',                'FIR copy',                 'high',   'অভিযোগের ভিত্তি', 1),
  ('criminal','সাক্ষীর তালিকা',             'Witness list',             'medium', 'সাক্ষ্য প্রস্তুতি', 2),
  ('family',  'বিবাহের কাবিননামা',           'Marriage certificate',     'high',   'মামলার ভিত্তি দলিল', 1),
  ('family',  'ভরণপোষণের হিসাব',           'Maintenance calculation',  'medium', 'দাবির পরিমাণ নির্ধারণ', 2),
  ('property','দলিল/খতিয়ান',               'Deed / khatiyan',          'high',   'মালিকানার প্রমাণ', 1),
  ('property','মৌজা ম্যাপ',                 'Mouza map',                'medium', 'সীমানা নির্ধারণ', 2),
  ('women_child','মেডিকেল রিপোর্ট',          'Medical report',           'high',   'প্রমাণ সংরক্ষণ', 1),
  ('women_child','নিরাপত্তা আবেদন খসড়া',     'Protection application draft','high','জরুরি সুরক্ষা', 2),
  ('labor',   'নিয়োগপত্র / চাকরির প্রমাণপত্র',  'Appointment letter / employment proof', 'high',   'চাকরির সম্পর্কের প্রমাণ', 1),
  ('labor',   'বকেয়া বেতন ও নোটিশের কাগজ/পে-স্লিপ', 'Unpaid wages notice / pay slips', 'high',   'অর্থদাবির পরিমাণ নির্ধারণ', 2),
  ('labor',   'এনআইডি বা কর্মস্থলের আইডি কার্ড কপি', 'NID or workplace ID copy',        'medium', 'পরিচয় যাচাই', 3);

-- Per-case instances for the bail case: first item approved, rest pending.
insert into checklist_items (case_id, template_id, item_name_bn, importance, status, approved_by, approved_at)
select '33333333-3333-3333-3333-333333333301', t.id, t.item_name_bn, t.importance,
       (case when t.sort_order = 1 then 'approved' else 'suggested_pending_advocate' end)::checklist_state,
       (case when t.sort_order = 1 then '11111111-1111-1111-1111-111111111201' else null end)::uuid,
       case when t.sort_order = 1 then now() else null end
   from checklist_templates t
  where t.case_type = 'bail';

-- Sprint 3: open SOS request for the race demo (client = ক্লায়েন্ট ক).
-- Rehearses G-4.1 steps 3-5: client posts SOS → two verified advocates race
-- accept → one wins → case born with type 'bail' + suggested checklist.
insert into sos_requests (id, client_id, thana, district, contact_phone, status, urgency)
values (
  'd3333333-3333-3333-3333-333333333350',
  '11111111-1111-1111-1111-111111111101',
  'রাজস্থান থানা', 'Dhaka', '+8801700000001', 'open', 'high'
)
on conflict (id) do nothing;

-- Sprint 3: checklist stub instances for the criminal case (all suggested,
-- awaiting advocate approval) — shows 'suggested_pending_advocate' state
-- across a second case type for the W3 stub demo.
insert into checklist_items (case_id, template_id, item_name_bn, importance, status)
select '33333333-3333-3333-3333-333333333302', t.id, t.item_name_bn, t.importance,
       'suggested_pending_advocate'::checklist_state
  from checklist_templates t
 where t.case_type = 'criminal' and t.active;

-- =====================================================================
-- Sprint 4 (W4): triage session + checklist fixtures for the W4 demo
-- (contract: docs/updates/W4-contract-freeze.md §4). Idempotent: fixed
-- uuids + on conflict do nothing (bare target also respects the
-- triage_case_unique index on ai_triage_sessions(case_id)).
--
-- Case ...301 deliberately gets NO triage row: db/tests/w4_w6_denial_matrix.sql
-- calls submit_triage on that case as ক্লায়েন্ট ক and expects a fresh
-- session; a seeded row would make the RPC replay it instead. Rows are
-- dated 2 days back so they sit outside every 24h rate-limit window.
-- input_redacted carries only the frozen [NID]/[PHONE] tokens, never raw PII.
-- =====================================================================

-- Real-AI triage for the criminal case (ক্লায়েন্ট খ / এডভোকেট করিম).
insert into ai_triage_sessions (id, user_id, case_id, input_hash, input_redacted,
                                output_json, model, prompt_version, tokens_used,
                                fallback_used, created_at)
values (
  '77777777-7777-7777-7777-777777777402',
  '11111111-1111-1111-1111-111111111102',
  '33333333-3333-3333-3333-333333333302',
  encode(digest('w4-seed:triage:33333333-3333-3333-3333-333333333302', 'sha256'), 'hex'),
  '{"arrest_status": "yes", "thana_or_court": "Dhaka CMM Court 2", "accused_nid": "[NID]", "situation_bn": "ভাইকে গতকাল থানায় নিয়ে গেছে। যোগাযোগ: [PHONE]"}',
  jsonb_build_object(
    'case_type', 'criminal',
    'urgency', 'high',
    'overview_bn', 'আপনার মামলাটি ক্রিমিনাল সংক্রান্ত। এফআইআর ও গ্রেপ্তারের কাগজ দেখে আইনজীবী পরবর্তী পদক্ষেপ ঠিক করবেন।',
    'actions_bn', jsonb_build_array('এফআইআর কপি সংগ্রহ করুন।', 'সাক্ষীদের নাম ও ঠিকানা লিখে রাখুন।', 'আইনজীবীর সাথে পরামর্শ করুন।'),
    'checklist', jsonb_build_array(
      jsonb_build_object('template_id', null, 'item_name_bn', 'এফআইআর কপি', 'importance', 'high', 'reason_bn', 'অভিযোগের ভিত্তি'),
      jsonb_build_object('template_id', null, 'item_name_bn', 'সাক্ষীর তালিকা', 'importance', 'medium', 'reason_bn', 'সাক্ষ্য প্রস্তুতি'),
      jsonb_build_object('template_id', null, 'item_name_bn', 'জব্দ তালিকার কপি', 'importance', 'medium', 'reason_bn', 'আলামত যাচাই', 'ai_extra', true)),
    'disclaimer_bn', 'এটি সাধারণ তথ্য, আইনি পরামর্শ নয়।',
    'model', 'qwen2.5-7b-instruct',
    'prompt_version', 'triage_v1',
    'cached', false,
    'fallback_used', false),
  'qwen2.5-7b-instruct', 'triage_v1', 812, false, now() - interval '2 days'
)
on conflict do nothing;

-- Template-fallback triage for the unassigned family case (ক্লায়েন্ট গ).
insert into ai_triage_sessions (id, user_id, case_id, input_hash, input_redacted,
                                output_json, model, prompt_version, tokens_used,
                                fallback_used, created_at)
values (
  '77777777-7777-7777-7777-777777777403',
  '11111111-1111-1111-1111-111111111103',
  '33333333-3333-3333-3333-333333333303',
  encode(digest('w4-seed:triage:33333333-3333-3333-3333-333333333303', 'sha256'), 'hex'),
  '{"thana_or_court": "Chattogram Family Court", "situation_bn": "স্বামী ভরণপোষণ দিচ্ছেন না। আমার এনআইডি [NID], ফোন [PHONE]"}',
  jsonb_build_object(
    'case_type', 'family',
    'urgency', 'medium',
    'overview_bn', 'আপনার মামলাটি পারিবারিক সংক্রান্ত। বিবাহনামা, তালাক নোটিস বা ভরণপোষণ সম্পর্কিত দলিল প্রয়োজন হতে পারে। আইনজীবীর পরামর্শ নিন।',
    'actions_bn', jsonb_build_array('বিবাহনামা সংগ্রহ করুন।', 'আদালতের নোটিস সংরক্ষণ করুন।', 'পারিবারিক আইনজীবীর সাথে কথা বলুন।'),
    'checklist', jsonb_build_array(
      jsonb_build_object('template_id', null, 'item_name_bn', 'বিবাহের কাবিননামা', 'importance', 'high', 'reason_bn', 'মামলার ভিত্তি দলিল'),
      jsonb_build_object('template_id', null, 'item_name_bn', 'ভরণপোষণের হিসাব', 'importance', 'medium', 'reason_bn', 'দাবির পরিমাণ নির্ধারণ')),
    'disclaimer_bn', 'এটি সাধারণ তথ্য, আইনি পরামর্শ নয়।',
    'model', 'template',
    'prompt_version', 'triage_v1',
    'cached', false,
    'fallback_used', true),
  'template', 'triage_v1', 0, true, now() - interval '2 days'
)
on conflict do nothing;

-- Criminal case: the AI-extra item, already approved by the case advocate,
-- next to the two Sprint 3 pending items ("Suggested -> Approved by your
-- lawyer" demo step).
insert into checklist_items (id, case_id, template_id, item_name_bn, importance,
                             status, ai_reason_bn, approved_by, approved_at)
values (
  '88888888-8888-8888-8888-888888888402',
  '33333333-3333-3333-3333-333333333302', null, 'জব্দ তালিকার কপি', 'medium',
  'approved', 'আলামত যাচাই',
  '11111111-1111-1111-1111-111111111202', now() - interval '1 day'
)
on conflict (id) do nothing;

-- Family case: the instances submit_triage creates after a fallback run,
-- pending until an advocate is assigned.
insert into checklist_items (id, case_id, template_id, item_name_bn, importance,
                             status, ai_reason_bn)
select v.id, '33333333-3333-3333-3333-333333333303', t.id, t.item_name_bn,
       t.importance, 'suggested_pending_advocate'::checklist_state, t.purpose_bn
  from (values ('88888888-8888-8888-8888-888888888431'::uuid, 1),
               ('88888888-8888-8888-8888-888888888432'::uuid, 2)) as v (id, sort_order)
  join checklist_templates t
    on t.case_type = 'family' and t.active and t.sort_order = v.sort_order
on conflict (id) do nothing;

-- =====================================================================
-- Sprint 5 (W5): email + Google users, HITL summaries and HTML invoices
-- for the W5 demo (contract: docs/updates/W5-contract-freeze.md §4).
-- Checked by db/tests/w5_demo_seed_check.sql.
--
-- These users are shaped like GoTrue sign-ups (instance_id, confirmed
-- email, '' token columns, auth.identities row), so the two email users
-- can sign in on a local stack with the local-only demo password
-- `LegalLink-W5-demo`. The Google client needs real Google OAuth to sign
-- in; its row shows what a completed Google sign-up leaves behind.
-- Profiles carry phone = '' exactly as complete_signup writes it for
-- email/Google users.
--
-- Invoices belong to the W5 advocate only. Advocates ...201 and ...202
-- must keep NO current-year invoice_counters row: the denial matrix
-- expects their first invoice of the year to be -0001.
-- =====================================================================
insert into auth.users (instance_id, id, aud, role, email, encrypted_password,
                        email_confirmed_at, raw_app_meta_data, raw_user_meta_data,
                        created_at, updated_at, confirmation_token, recovery_token,
                        email_change_token_new, email_change)
values
  ('00000000-0000-0000-0000-000000000000', 'e5000000-0000-0000-0000-000000000201',
   'authenticated', 'authenticated', 'advocate.w5@legallink.test',
   crypt('LegalLink-W5-demo', gen_salt('bf', 10)), now(),
   '{"provider":"email","providers":["email"],"role":"advocate"}', '{}', now(), now(), '', '', '', ''),
  ('00000000-0000-0000-0000-000000000000', 'e5000000-0000-0000-0000-000000000101',
   'authenticated', 'authenticated', 'client.w5@legallink.test',
   crypt('LegalLink-W5-demo', gen_salt('bf', 10)), now(),
   '{"provider":"email","providers":["email"],"role":"client"}', '{}', now(), now(), '', '', '', ''),
  ('00000000-0000-0000-0000-000000000000', 'e5000000-0000-0000-0000-000000000102',
   'authenticated', 'authenticated', 'google.client.w5@legallink.test', '', now(),
   '{"provider":"google","providers":["google"],"role":"client"}',
   '{"full_name":"গুগল ক্লায়েন্ট","iss":"https://accounts.google.com","email_verified":true}',
   now(), now(), '', '', '', '')
on conflict (id) do nothing;

insert into auth.identities (id, user_id, provider_id, provider, identity_data,
                             last_sign_in_at, created_at, updated_at)
values
  ('e50000aa-0000-0000-0000-000000000201', 'e5000000-0000-0000-0000-000000000201',
   'e5000000-0000-0000-0000-000000000201', 'email',
   '{"sub":"e5000000-0000-0000-0000-000000000201","email":"advocate.w5@legallink.test","email_verified":true}',
   now(), now(), now()),
  ('e50000aa-0000-0000-0000-000000000101', 'e5000000-0000-0000-0000-000000000101',
   'e5000000-0000-0000-0000-000000000101', 'email',
   '{"sub":"e5000000-0000-0000-0000-000000000101","email":"client.w5@legallink.test","email_verified":true}',
   now(), now(), now()),
  ('e50000aa-0000-0000-0000-000000000102', 'e5000000-0000-0000-0000-000000000102',
   '110000000000000000005', 'google',
   '{"sub":"110000000000000000005","email":"google.client.w5@legallink.test","email_verified":true,"iss":"https://accounts.google.com"}',
   now(), now(), now())
on conflict do nothing;

insert into profiles (id, role, full_name, phone, language)
values
  ('e5000000-0000-0000-0000-000000000201', 'advocate', 'এডভোকেট নাসরিন', '', 'bn'),
  ('e5000000-0000-0000-0000-000000000101', 'client',   'ইমেইল ক্লায়েন্ট', '', 'bn'),
  ('e5000000-0000-0000-0000-000000000102', 'client',   'গুগল ক্লায়েন্ট',  '', 'bn')
on conflict (id) do nothing;

insert into advocates (
  profile_id, bar_council_no, years_practice, specializations, courts, districts,
  languages, fee_min_bdt, fee_max_bdt, verification, verified_at, reverify_due_at, pin_hash
)
values
  ('e5000000-0000-0000-0000-000000000201', 'BC-10005', 9,
   '{property,labor}', '{Dhaka Civil Court,Dhaka Labour Court}', '{Dhaka}', '{bn}', 3000, 10000,
   'verified', now(), now() + interval '1 year', crypt('1234', gen_salt('bf', 10)))
on conflict (profile_id) do nothing;

insert into cases (id, client_id, advocate_id, case_type, court, district, state)
values
  ('e5111111-1111-1111-1111-111111111101',
   'e5000000-0000-0000-0000-000000000101', 'e5000000-0000-0000-0000-000000000201',
   'property', 'Dhaka Civil Court', 'Dhaka', 'active'),
  ('e5111111-1111-1111-1111-111111111102',
   'e5000000-0000-0000-0000-000000000102', 'e5000000-0000-0000-0000-000000000201',
   'labor', 'Dhaka Labour Court', 'Dhaka', 'active')
on conflict (id) do nothing;

insert into consents (case_id, client_id, advocate_id, scope)
values
  ('e5111111-1111-1111-1111-111111111101',
   'e5000000-0000-0000-0000-000000000101', 'e5000000-0000-0000-0000-000000000201', '{case_data}'),
  ('e5111111-1111-1111-1111-111111111102',
   'e5000000-0000-0000-0000-000000000102', 'e5000000-0000-0000-0000-000000000201', '{case_data}');

-- Hearing the W5 offline hearing-log edit starts from.
insert into hearings (id, case_id, hearing_date, court, outcome_notes, next_hearing_date,
                      entered_by, published_at)
values
  ('e5222222-2222-2222-2222-222222222201', 'e5111111-1111-1111-1111-111111111101',
   current_date - 3, 'Dhaka Civil Court',
   'দলিলের সত্যায়িত কপি জমা দেওয়া হয়েছে; বিপক্ষ আপত্তি দাখিল করবে।', current_date + 21,
   'e5000000-0000-0000-0000-000000000201', now() - interval '3 days')
on conflict (id) do nothing;

-- Draft for the "draft -> PIN 1234 -> client sees" demo step (invisible to
-- the email client until published), and an already-published summary on
-- the Google client's case.
insert into ai_summaries (id, case_id, hearing_id, raw_input, draft_bn, state, model, prompt_version)
values
  ('e5444444-4444-4444-4444-444444444401', 'e5111111-1111-1111-1111-111111111101',
   'e5222222-2222-2222-2222-222222222201',
   'দলিল জমা, বিপক্ষ আপত্তি দেবে, পরবর্তী শুনানি ২১ দিন পর। যোগাযোগ [PHONE]',
   'আপনার জমির মামলায় দলিলের সত্যায়িত কপি আদালতে জমা হয়েছে। বিপক্ষ আপত্তি দাখিল করবে। পরবর্তী শুনানি ২১ দিন পর।',
   'draft', 'gemini-3.5-flash-lite', 'summary_v1'),
  ('e5444444-4444-4444-4444-444444444402', 'e5111111-1111-1111-1111-111111111102', null,
   'শ্রম আদালতে আবেদন দাখিল, মালিকপক্ষকে নোটিস। এনআইডি [NID]',
   'আপনার বকেয়া মজুরির আবেদন শ্রম আদালতে দাখিল হয়েছে। মালিকপক্ষকে নোটিস পাঠানো হয়েছে।',
   'draft', 'gemini-3.5-flash-lite', 'summary_v1')
on conflict (id) do nothing;

update ai_summaries
   set state = 'published',
       final_bn = 'আপনার বকেয়া মজুরির আবেদন শ্রম আদালতে দাখিল হয়েছে। মালিকপক্ষকে নোটিস পাঠানো হয়েছে; তাদের জবাবের পর শুনানির তারিখ ঠিক হবে।',
       approved_by = 'e5000000-0000-0000-0000-000000000201',
       published_by = 'advocate'
 where id = 'e5444444-4444-4444-4444-444444444402';

-- HTML invoices INV-{YEAR}-0001..0003 (Dhaka calendar year, as next_invoice_no
-- computes it): partially paid, paid, draft. VAT/total follow the 007
-- check constraints; paid_bdt equals the payments below.
insert into invoices (id, invoice_no, case_id, advocate_id, client_id,
                      subtotal_bdt, vat_rate, vat_bdt, total_bdt, paid_bdt, state, due_date)
select v.id,
       'INV-' || extract(year from now() at time zone 'Asia/Dhaka')::integer || '-' || v.seq,
       v.case_id, 'e5000000-0000-0000-0000-000000000201', v.client_id,
       v.subtotal, 15.00, round(v.subtotal * 15.00 / 100, 2),
       round(v.subtotal + round(v.subtotal * 15.00 / 100, 2), 2),
       v.paid, v.state::invoice_state, current_date + v.due_in
  from (values
    ('e5666666-6666-6666-6666-666666666601'::uuid, '0001', 'e5111111-1111-1111-1111-111111111101'::uuid,
     'e5000000-0000-0000-0000-000000000101'::uuid, 10000.00, 5000.00, 'partially_paid', 14),
    ('e5666666-6666-6666-6666-666666666602'::uuid, '0002', 'e5111111-1111-1111-1111-111111111102'::uuid,
     'e5000000-0000-0000-0000-000000000102'::uuid, 3000.00, 3450.00, 'paid', 7),
    ('e5666666-6666-6666-6666-666666666603'::uuid, '0003', 'e5111111-1111-1111-1111-111111111101'::uuid,
     'e5000000-0000-0000-0000-000000000101'::uuid, 2000.00, 0.00, 'draft', 30)
  ) as v (id, seq, case_id, client_id, subtotal, paid, state, due_in)
on conflict (id) do nothing;

insert into invoice_items (id, invoice_id, description, amount_bdt)
values
  ('e5677777-7777-7777-7777-777777777601', 'e5666666-6666-6666-6666-666666666601', 'আইনি পরামর্শ ফি', 6000.00),
  ('e5677777-7777-7777-7777-777777777602', 'e5666666-6666-6666-6666-666666666601', 'শুনানিতে উপস্থিতি ফি', 4000.00),
  ('e5677777-7777-7777-7777-777777777603', 'e5666666-6666-6666-6666-666666666602', 'শ্রম আদালতে আবেদন দাখিল', 3000.00),
  ('e5677777-7777-7777-7777-777777777604', 'e5666666-6666-6666-6666-666666666603', 'দলিল যাচাই ফি', 2000.00)
on conflict (id) do nothing;

insert into payments (id, invoice_id, amount_bdt, method, txn_id, recorded_by, verified)
values
  ('e5688888-8888-8888-8888-888888888601', 'e5666666-6666-6666-6666-666666666601',
   5000.00, 'bkash', 'BKW5DEMO0001', 'e5000000-0000-0000-0000-000000000201', true),
  ('e5688888-8888-8888-8888-888888888602', 'e5666666-6666-6666-6666-666666666602',
   2000.00, 'nagad', 'NGW5DEMO0002', 'e5000000-0000-0000-0000-000000000201', true),
  ('e5688888-8888-8888-8888-888888888603', 'e5666666-6666-6666-6666-666666666602',
   1450.00, 'cash', null, 'e5000000-0000-0000-0000-000000000201', true)
on conflict (id) do nothing;

-- The counter matches the three numbers above, so the next invoice is -0004.
insert into invoice_counters (advocate_id, invoice_year, last_no)
values ('e5000000-0000-0000-0000-000000000201',
        extract(year from now() at time zone 'Asia/Dhaka')::integer, 3)
on conflict (advocate_id, invoice_year) do nothing;

-- Case Number Lookup demo snapshots (migration 20261225000004): six
-- synthetic public cause-list rows, one per case type. ZERO real PII —
-- is_demo_seed = true makes the client label every row "ডেমো নমুনা তথ্য".
-- There is no live Bangladesh court API for the MVP (PRD §18 / TRD §20).
insert into public_case_records (id, case_number, case_number_norm,
                                 case_type, court, district, filing_year,
                                 status_label_bn, status_label_en,
                                 last_hearing_date, next_hearing_date,
                                 source_name, is_demo_seed)
values
  ('e7000000-0000-0000-0000-000000000101', 'BB-2201/2026', 'BB-2201/2026',
   'bail', 'Dhaka CMM Court 1', 'Dhaka', 2026,
   'শুনানি চলছে', 'Hearing ongoing',
   date '2026-01-12', date '2026-02-02',
   'Demo Public Cause-List Snapshot', true),
  ('e7000000-0000-0000-0000-000000000102', 'CR-455/2026', 'CR-455/2026',
   'criminal', 'Dhaka CMM Court 2', 'Dhaka', 2026,
   'জামিন শুনানির অপেক্ষায়', 'Awaiting bail hearing',
   date '2026-01-05', date '2026-01-26',
   'Demo Public Cause-List Snapshot', true),
  ('e7000000-0000-0000-0000-000000000103', 'FC-77/2025', 'FC-77/2025',
   'family', 'Chattogram Family Court', 'Chattogram', 2025,
   'মধ্যস্থতার ধাপে', 'Mediation stage',
   date '2025-11-20', date '2026-01-15',
   'Demo Public Cause-List Snapshot', true),
  ('e7000000-0000-0000-0000-000000000104', 'TS-88/2025', 'TS-88/2025',
   'property', 'Dhaka District Court', 'Dhaka', 2025,
   'দলিল যাচাই চলছে', 'Document verification ongoing',
   date '2025-12-01', null,
   'Demo Public Cause-List Snapshot', true),
  ('e7000000-0000-0000-0000-000000000105', 'LC-12/2026', 'LC-12/2026',
   'labor', 'Dhaka Labour Court', 'Dhaka', 2026,
   'মজুরি নোটিসের উত্তর প্রত্যাশিত', 'Reply to wage notice expected',
   date '2026-01-08', date '2026-01-29',
   'Demo Public Cause-List Snapshot', true),
  ('e7000000-0000-0000-0000-000000000106', 'NARI-5/2026', 'NARI-5/2026',
   'women_child', 'Dhaka CMM Court 2', 'Dhaka', 2026,
   'অভিযোগ অনুসন্ধানাধীন', 'Complaint under inquiry',
   date '2026-01-10', date '2026-02-05',
   'Demo Public Cause-List Snapshot', true)
on conflict (id) do nothing;
-- >>> GENERATED BLOCK: legal_acts_seed v1 START (scripts/seed_legal_acts.py — regenerate, never hand-edit) <<<
-- Legal acts catalog (metadata only — licensing guard: zero body text).
-- Acts: 36 | case_type mappings: 44
insert into public.legal_acts
  (id, title, title_bn, year, language, is_active, needs_2026_review,
   amendment_note_en, amendment_note_bn, source_url, fetched_at)
values
  (11, 'The Penal Code, 1860', NULL, 1860, 'en', true, false, NULL, NULL, 'https://bdlaws.minlaw.gov.bd/act-print-11.html', '2025-07-19T00:00:00+00'),
  (12, 'The Police Act, 1861', NULL, 1861, 'en', true, false, NULL, NULL, 'https://bdlaws.minlaw.gov.bd/act-print-12.html', '2025-07-19T00:00:00+00'),
  (20, 'The Divorce Act, 1869', NULL, 1869, 'en', true, false, NULL, NULL, 'https://bdlaws.minlaw.gov.bd/act-print-20.html', '2025-07-19T00:00:00+00'),
  (24, 'The Evidence Act, 1872', NULL, 1872, 'en', true, false, NULL, NULL, 'https://bdlaws.minlaw.gov.bd/act-print-24.html', '2025-07-19T00:00:00+00'),
  (25, 'The Special Marriage Act, 1872', NULL, 1872, 'en', true, false, NULL, NULL, 'https://bdlaws.minlaw.gov.bd/act-print-25.html', '2025-07-19T00:00:00+00'),
  (26, 'The Contract Act, 1872', NULL, 1872, 'en', true, false, NULL, NULL, 'https://bdlaws.minlaw.gov.bd/act-print-26.html', '2025-07-19T00:00:00+00'),
  (30, 'The Married Women''s Property Act, 1874', NULL, 1874, 'en', true, false, NULL, NULL, 'https://bdlaws.minlaw.gov.bd/act-print-30.html', '2025-07-19T00:00:00+00'),
  (36, 'The Specific Relief Act, 1877', NULL, 1877, 'en', true, false, NULL, NULL, 'https://bdlaws.minlaw.gov.bd/act-print-36.html', '2025-07-19T00:00:00+00'),
  (46, 'The Negotiable Instruments Act, 1881', NULL, 1881, 'en', true, false, NULL, NULL, 'https://bdlaws.minlaw.gov.bd/act-print-46.html', '2025-07-19T00:00:00+00'),
  (48, 'The Transfer of Property Act, 1882', NULL, 1882, 'en', true, false, NULL, NULL, 'https://bdlaws.minlaw.gov.bd/act-print-48.html', '2025-07-19T00:00:00+00'),
  (64, 'The Guardians and Wards Act, 1890', NULL, 1890, 'en', true, false, NULL, NULL, 'https://bdlaws.minlaw.gov.bd/act-print-64.html', '2025-07-19T00:00:00+00'),
  (75, 'The Code of Criminal Procedure, 1898', NULL, 1898, 'en', true, true, 'Amended by the Code of Criminal Procedure (Amendment) Ordinance, 2025 (act id 1549); verify the consolidated text.', 'কোড অব ক্রিমিন্যাল প্রসিডিওর (অ্যামেন্ডমেন্ট) অধ্যাদেশ, ২০২৫ (act id 1549) দ্বারা সংশোধিত; সমন্বিত পাঠ যাচাই করুন।', 'https://bdlaws.minlaw.gov.bd/act-print-75.html', '2025-07-19T00:00:00+00'),
  (86, 'The Code of Civil Procedure, 1908', NULL, 1908, 'en', true, true, 'Amended by the Code of Civil Procedure (Amendment) Ordinance, 2025 (act id 1531); verify the consolidated text.', 'কোড অব সিল প্রসিডিওর (অ্যামেন্ডমেন্ট) অধ্যাদেশ, ২০২৫ (act id 1531) দ্বারা সংশোধিত; সমন্বিত পাठ যাচাই করুন।', 'https://bdlaws.minlaw.gov.bd/act-print-86.html', '2025-07-19T00:00:00+00'),
  (88, 'The Limitation Act, 1908', NULL, 1908, 'en', true, false, NULL, NULL, 'https://bdlaws.minlaw.gov.bd/act-print-88.html', '2025-07-19T00:00:00+00'),
  (90, 'The Registration Act, 1908', NULL, 1908, 'en', true, false, NULL, NULL, 'https://bdlaws.minlaw.gov.bd/act-print-90.html', '2025-07-19T00:00:00+00'),
  (138, 'The Succession Act, 1925', NULL, 1925, 'en', true, false, NULL, NULL, 'https://bdlaws.minlaw.gov.bd/act-print-138.html', '2025-07-19T00:00:00+00'),
  (150, 'The Sale of Goods Act, 1930', NULL, 1930, 'en', true, false, NULL, NULL, 'https://bdlaws.minlaw.gov.bd/act-print-150.html', '2025-07-19T00:00:00+00'),
  (241, 'The State Acquisition and Tenancy Act, 1950', NULL, 1950, 'en', true, false, NULL, NULL, 'https://bdlaws.minlaw.gov.bd/act-print-241.html', '2025-07-19T00:00:00+00'),
  (302, 'The Probation of Offenders Ordinance, 1960', NULL, 1960, 'en', true, true, 'Ordinance-era instrument — confirm its continued force in 2026.', 'অধ্যাদেশ-যুগের আইন — ২০২৬ সনে বলবৎতা যাচাই করুন।', 'https://bdlaws.minlaw.gov.bd/act-print-302.html', '2025-07-19T00:00:00+00'),
  (305, 'The Muslim Family Laws Ordinance, 1961', NULL, 1961, 'en', true, false, NULL, NULL, 'https://bdlaws.minlaw.gov.bd/act-print-305.html', '2025-07-19T00:00:00+00'),
  (834, 'আইনগত সহায়তা প্রদান আইন, ২০০০', 'Legal Aid Act, 2000', 2000, 'bn', true, true, 'Amended by the Legal Aid (Amendment) Ordinance, 2025 (act id 1548). Unmapped in case_type_statutes until a general legal-aid UI section exists.', 'আইনগত সহায়তা প্রদান (সংশোধন) অধ্যাদেশ, ২০২৫ (act id 1548) দ্বারা সংশোধিত। সাধারণ আইনি-সহায়তা সুবিধা চালু হওয়া পর্যন্ত কেস-টাইপ মানচিত্রে অন্তর্ভুক্ত নয়।', 'https://bdlaws.minlaw.gov.bd/act-print-834.html', '2025-07-19T00:00:00+00'),
  (835, 'নারী ও শিশু নির্যাতন দমন আইন, ২০০০', NULL, 2000, 'bn', true, true, 'Amended in 2020 (act id 1351) and by the 2025 amending ordinance (act id 1524); use the latest consolidated text.', '২০২০ সনে (act id 1351) ও ২০২৫ সনের অধ্যাদেশে (act id 1524) সংশোধিত; সর্বশেষ সমন্বিত পাठ ব্যবহার করুন।', 'https://bdlaws.minlaw.gov.bd/act-print-835.html', '2025-07-19T00:00:00+00'),
  (914, 'দুর্নীতি দমন কমিশন আইন, ২০০৪', 'Anti-Corruption Commission Act, 2004', 2004, 'bn', true, false, NULL, NULL, 'https://bdlaws.minlaw.gov.bd/act-print-914.html', '2025-07-19T00:00:00+00'),
  (950, 'তথ্য ও যোগাযোগ প্রযুক্তি আইন, ২০০৬', 'Information and Communication Technology Act, 2006', 2006, 'bn', true, true, 'Check supersession of its penal sections by later cyber legislation (including ordinance 1538).', 'পরবর্তী সাইবার আইন (অধ্যাদেশ ১৫৩৮সহ) দ্বারা দণ্ড-সংক্রান্ত ধারার প্রাধান্য যাচাই করুন।', 'https://bdlaws.minlaw.gov.bd/act-print-950.html', '2025-07-19T00:00:00+00'),
  (952, 'বাংলাদেশ শ্রম আইন, ২০০৬', 'Bangladesh Labour Act, 2006', 2006, 'bn', true, false, 'Consolidating statute: subsumes earlier factory, trade-union and payment-of-wages enactments.', 'সমন্বিত আইন: পূর্বের কারখানা, ট্রেড ইউনিয়ন ও মজুরি-সংক্রান্ত আইনসমূহ এর মধ্যে অন্তর্ভুক্ত।', 'https://bdlaws.minlaw.gov.bd/act-print-952.html', '2025-07-19T00:00:00+00'),
  (1063, 'পারিবারিক সহিংসতা (প্রতিরোধ ও সুরক্ষা) আইন, ২০১০', 'Domestic Violence (Prevention and Protection) Act, 2010', 2010, 'bn', true, false, NULL, NULL, 'https://bdlaws.minlaw.gov.bd/act-print-1063.html', '2025-07-19T00:00:00+00'),
  (1105, 'হিন্দু বিবাহ নিবন্ধন আইন, ২০১২', 'Hindu Marriage Registration Act, 2012', 2012, 'bn', true, false, NULL, NULL, 'https://bdlaws.minlaw.gov.bd/act-print-1105.html', '2025-07-19T00:00:00+00'),
  (1119, 'শিশু আইন, ২০১৩', 'Children Act, 2013', 2013, 'bn', true, false, NULL, NULL, 'https://bdlaws.minlaw.gov.bd/act-print-1119.html', '2025-07-19T00:00:00+00'),
  (1207, 'বাল্যবিবাহ নিরোধ আইন, ২০১৭', 'Child Marriage Restraint Act, 2017', 2017, 'bn', true, false, 'Supersedes the repealed Child Marriage Restraint Act, 1929 (act id 149).', 'বাতিলকৃত বাল্যবিবাহ নিরোধ আইন, ১৯২৯ (act id 149) কে প্রতিস্থাপনকারী আইন।', 'https://bdlaws.minlaw.gov.bd/act-print-1207.html', '2025-07-19T00:00:00+00'),
  (1220, 'স্থাবর সম্পত্তি অধিগ্রহণ ও হুকুমদখল আইন, ২০১৭', NULL, 2017, 'bn', true, false, NULL, NULL, 'https://bdlaws.minlaw.gov.bd/act-print-1220.html', '2025-07-19T00:00:00+00'),
  (1276, 'মাদকদ্রব্য নিয়ন্ত্রণ আইন, ২০১৮', 'Narcotics Control Act, 2018', 2018, 'bn', true, false, 'Amended by the Narcotics Control (Amendment) Act, 2020 (act id 1355); prefer the consolidated text.', 'মাদকদ্রব্য নিয়ন্ত্রণ (সংশোধন) আইন, ২০২০ (act id 1355) দ্বারা সংশোধিত; সমন্বিত পাঠ অনুসরণ করুন।', 'https://bdlaws.minlaw.gov.bd/act-print-1276.html', '2025-07-19T00:00:00+00'),
  (1285, 'বাংলাদেশ ইপিজেড শ্রম আইন, ২০১৯', 'Bangladesh Export Processing Zone Labour Act, 2019', 2019, 'bn', true, false, NULL, NULL, 'https://bdlaws.minlaw.gov.bd/act-print-1285.html', '2025-07-19T00:00:00+00'),
  (1444, 'পারিবারিক আদালত আইন, ২০২৩', 'Family Courts Act, 2023', 2023, 'bn', true, true, 'Recent 2023 enactment reorganising family courts — verify 2026 status.', '২০২৩ সনে পারিবারিক আদালত পুনর্গঠনকারী আইন — ২০২৬ অবস্থা যাচাই করুন।', 'https://bdlaws.minlaw.gov.bd/act-print-1444.html', '2025-07-19T00:00:00+00'),
  (1454, 'ভূমি অপরাধ প্রতিরোধ ও প্রতিকার আইন, ২০২৩', NULL, 2023, 'bn', true, true, 'Recent 2023 enactment — verify 2026 amendments and commencement status.', '২০২৩ সনের নতুন আইন — ২০২৬ সংশোধন ও প্রবর্তন-অবস্থা যাচাই করুন।', 'https://bdlaws.minlaw.gov.bd/act-print-1454.html', '2025-07-19T00:00:00+00'),
  (1455, 'ভূমি সংস্কার আইন, ২০২৩', NULL, 2023, 'bn', true, true, 'Recent 2023 enactment — verify 2026 amendments and commencement status.', '২০২৩ সনের নতুন আইন — ২০২৬ সংশোধন ও প্রবর্তন-অবস্থা যাচাই করুন।', 'https://bdlaws.minlaw.gov.bd/act-print-1455.html', '2025-07-19T00:00:00+00'),
  (1538, 'সাইবার সুরক্ষা অধ্যাদেশ, ২০২৫', 'Cyber Security Ordinance, 2025', 2025, 'bn', true, true, 'Post-fetch ordinance replacing the repealed Cyber Security Act, 2023 (act id 1457); verify current status before citing.', 'বাতিলকৃত সাইবার সুরক্ষা আইন, ২০২৩ (act id 1457)-এর পরিবর্তে জারীকৃত অধ্যাদেশ; উদ্ধৃতির আগে বর্তমান অবস্থা যাচাই করুন।', 'https://bdlaws.minlaw.gov.bd/act-print-1538.html', '2025-07-19T00:00:00+00')
on conflict (id) do nothing;

insert into public.case_type_statutes
  (case_type, act_id, relevance_rank, note_en, note_bn)
values
  ('bail', 11, 2, 'Determines which offences are bailable and their punishment bands.', 'কোন অপরাধ জামিনযোগ্য ও তার শাস্তির পরিধি নির্ধারণ করে।'),
  ('criminal', 11, 1, 'Defines the substantive criminal offences and penalties.', 'মূল ফৌজদারি অপরাধ ও দণ্ড সম্পর্কিত আইন।'),
  ('criminal', 12, 7, 'Police organisation, powers and duties during investigation.', 'তদন্তকালে পুলিশের গঠন, ক্ষমতা ও কর্তব্য।'),
  ('family', 20, 4, 'Court divorce and matrimonial relief for Christian marriages.', 'খ্রিস্টান বিবাহের আদালতীয় বিচ্ছেদ ও পারিবারিক প্রতিকার।'),
  ('criminal', 24, 3, 'Rules of admissibility, burden and standard of proof.', 'সাক্ষ্যগ্রহণ, প্রমাণের বোঝা ও মানদণ্ডের নিয়ম।'),
  ('family', 25, 5, 'Special-form and inter-religion marriage registration and validity.', 'বিশেষ বিবাহ ও আন্তঃধর্মী বিবাহ নিবন্ধন ও বৈধতা।'),
  ('property', 26, 10, 'Formation and enforcement of contracts; breach remedies.', 'চুক্তি গঠন, পালন ও ভঙ্গের প্রতিকার।'),
  ('property', 30, 13, 'Spousal ownership relevant to matrimonial-property disputes.', 'বৈবাহিক সম্পত্তি-বিরোধে স্বামী-স্ত্রীর মালিকানা-সংক্রান্ত দিক।'),
  ('women_child', 30, 5, 'Married women''s separate property and earnings rights.', 'বিবাহিত নারীর স্বতন্ত্র সম্পত্তি ও আয়ের অধিকার।'),
  ('property', 36, 3, 'Specific performance of contracts, injunctions, recovering possession.', 'চুক্তি বিশেষভাবে পালন, নিষেধাজ্ঞা ও দখল-পুনরুদ্ধার।'),
  ('criminal', 46, 4, 'Cheque-dishonour complaints (section 138) run on criminal dockets.', 'চেক অনাদায়ের অভিযোগ (ধারা ১৩৮) ফৌজদারি বিচারের আওতাভুক্ত।'),
  ('property', 46, 12, 'Cheques, hundi and negotiable documents in commercial recovery matters.', 'বাণিজ্যিক ও আদায়-সংক্রান্ত চেক, হুণ্ডি ও নেগোশিয়েবল দস্তাবেজ।'),
  ('property', 48, 2, 'Transfers of property: sale, mortgage, lease and gift.', 'সম্পত্তি হস্তান্তর: বিক্রয়, বন্ধক, লিজ ও দান।'),
  ('family', 64, 3, 'Guardianship of the person and property of minors.', 'নাবালকের ব্যক্তি ও সম্পত্তির অভিভাবকত্ব।'),
  ('bail', 75, 1, 'Governs bail applications, bonds and remand procedure.', 'জামিন আবেদন, জামিননামা ও রিমান্ড প্রক্রিয়া পরিচালনা করে।'),
  ('criminal', 75, 2, 'Procedure for arrest, investigation, trial, bail and appeal.', 'গ্রেপ্তার, তদন্ত, বিচার, জামিন ও আপিলের প্রক্রিয়া।'),
  ('property', 86, 1, 'Civil suit procedure — filing, evidence, execution (Title Suits / T.S.).', 'দেওয়ানী মোকদ্দমার প্রক্রিয়া — দাখিল, সাক্ষ্য ও ডিক্রি কার্যকরীকরণ (টাইটেল স্যুট / T.S.)।'),
  ('property', 88, 5, 'Limitation periods for suits, appeals and applications.', 'মোকদ্দমা, আপিল ও আবেদনের নির্দিষ্ট সময়সীমা।'),
  ('property', 90, 4, 'Registration of documents affecting immovable property.', 'স্থাবর সম্পত্তি-সংশ্লিষ্ট দস্তাবেজ নিবন্ধন।'),
  ('family', 138, 7, 'General succession, probate and letters of administration (not Hindu-specific).', 'সাধারণ উত্তরাধিকার, প্রোবেট ও প্রশাসনিক সনদ (লেটার্স অব অ্যাডমিনিস্ট্রেশন) — কেবল হিন্দু-সংশ্লিষ্ট নয়।'),
  ('property', 150, 11, 'Sale and hire-purchase of goods; seller and buyer rights.', 'পণ্যের বিক্রয় ও হায়ার-পারচেজ; ক্রেতা-বিক্রেতার অধিকার।'),
  ('property', 241, 6, 'State acquisition of estates, tenancy rights and land records.', 'রায়তের ভূমি, খতিয়ান ও জমি-রেকর্ড সংক্রান্ত মূল ভূমি-আইন।'),
  ('bail', 302, 3, 'Relevant to bail and release decisions for eligible offenders.', 'যোগ্য অপরাধীদের জামিন ও মুক্তির সিদ্ধান্তে প্রাসঙ্গিক।'),
  ('criminal', 302, 12, 'Probation and reform options for first-time offenders.', 'প্রথমবার অপরাধকারীদের বরিষণ ও পুনর্বাসনের সুযোগ।'),
  ('family', 305, 2, 'Muslim marriage, divorce (talaq), dower and family matters.', 'মুসলিম বিবাহ, তালাক, দেনমোহর ও পারিবারিক বিষয়।'),
  ('criminal', 835, 10, 'Tribunal procedure for women and child offence cases.', 'নারী ও শিশু সংক্রান্ত অপরাধ মামলার ট্রাইব্যুনাল প্রক্রিয়া।'),
  ('women_child', 835, 1, 'Core tribunal law for offences against women and children.', 'নারী ও শিশুদের প্রতি অপরাধে ট্রাইব্যুনাল-সংশ্লিষ্ট মূল আইন।'),
  ('criminal', 914, 6, 'Corruption investigation, prosecution and ACC powers.', 'দুর্নীতি অনুসন্ধান, তদন্ত ও কমিশনের ক্ষমতা।'),
  ('criminal', 950, 9, 'Computer and digital offences, e-government and telecom regulation.', 'কম্পিউটার ও ডিজিটাল অপরাধ, ই-গভর্নমেন্ট ও টেলিকম নিয়ন্ত্রণ।'),
  ('labor', 952, 1, 'Wages, working hours, service conditions and industrial relations.', 'মজুরি, কর্মঘণ্টা, সেবার শর্তাবলি ও শিল্প-সম্পর্ক।'),
  ('family', 1063, 8, 'Civil protections within family and matrimonial disputes.', 'পারিবারিক ও বৈবাহিক বিরোধে দেওয়ানী সুরক্ষা।'),
  ('women_child', 1063, 2, 'Protection orders, service providers and relief for survivors.', 'সুরক্ষা আদেশ, সেবা-প্রদানকারী প্রতিষ্ঠান ও ভুক্তভোগীদের ত্রাণ।'),
  ('family', 1105, 6, 'Registration of Hindu marriages and marriage officers.', 'হিন্দু বিবাহ নিবন্ধন ও বিবাহ-কর্মকর্তা।'),
  ('family', 1119, 9, 'Child-related proceedings touching family and guardianship matters.', 'পারিবারিক ও অভিভাবকত্ব-সংক্রান্ত শিশু-মামলার ধারা।'),
  ('women_child', 1119, 3, 'Juvenile justice: children in contact with law, care and protection.', 'শিশু আদালত, শিশু-ন্যায়বিচার ও সুরক্ষা ব্যবস্থা।'),
  ('women_child', 1207, 4, 'Prohibition and punishment of child marriage.', 'শিশু বিবাহ নিষেধ ও দণ্ডবিধান।'),
  ('property', 1220, 9, 'Acquisition and requisition of immovable property with compensation.', 'জনস্বার্থে স্থাবর সম্পত্তি অধিগ্রহণ, হুকুমদখল ও ক্ষতিপূরণ।'),
  ('criminal', 1276, 5, 'Narcotics offences, seizure and special-court procedure.', 'মাদকজনিত অপরাধ, জব্দ ও বিশেষ আদালতের প্রক্রিয়া।'),
  ('labor', 1285, 2, 'Labour conditions specific to export processing zones.', 'রপ্তানি প্রক্রিয়াকরণ এলাকার শ্রমিকদের জন্য বিশেষ শ্রম-আইন।'),
  ('family', 1444, 1, 'Establishes family courts and their jurisdiction over personal-law matters.', 'ব্যক্তি-সংক্রান্ত বিষয়ে পারিবারিক আদালত গঠন ও এখতিয়ার নির্ধারণ করে।'),
  ('criminal', 1454, 11, 'Land-crime prosecutions alongside possession remedies.', 'ভূমি-অপরাধ অভিযোগ ও দখল-প্রতিকার উভয় দিক।'),
  ('property', 1454, 8, 'Prevention and remedy of land crimes such as encroachment.', 'জবরদখল ও ভূমি-অপরাধ প্রতিরোধ ও প্রতিকার।'),
  ('property', 1455, 7, 'Modernises land reforms and land administration.', 'ভূমি সংস্কার ও ভূমি প্রশাসনের আধুনিকীকরণ।'),
  ('criminal', 1538, 8, 'Cyber offences, digital-security duties and enforcement.', 'সাইবার অপরাধ, ডিজিটাল নিরাপত্তা-বাধ্যবাধকতা ও প্রয়োগ।')
on conflict (case_type, act_id) do nothing;
-- >>> GENERATED BLOCK: legal_acts_seed v1 END <<<

commit;

-- Seed complete. Expected: 11 auth users (8 phone + W5: 2 email, 1 Google)
-- with 3 auth identities (W5), 11 profiles, 5 advocates (4 verified with
-- PIN 1234, 1 pending), 5 cases, 4 consents, 2 hearings,
-- 4 ai_summaries (2 drafts invisible to clients, 2 published),
-- 2 ai_triage_sessions (W4: criminal real-AI, family template fallback),
-- 11 checklist templates, 8 checklist items (3 bail: 1 approved + 2 pending;
-- 3 criminal: 1 approved AI-extra + 2 pending; 2 family: both pending),
-- 1 open sos_requests row (SOS race demo rehearsal),
-- W5 billing: 3 invoices (partially_paid, paid, draft), 4 invoice items,
-- 3 payments, 1 invoice counter (W5 advocate, current year, last_no 3).
-- Case lookup demo: 6 public_case_records snapshots (one per case type,
-- all is_demo_seed = true, zero PII).
-- PR #83 catalog: legal_acts metadata rows + case_type_statutes mappings
-- (generated block between >>> GENERATED BLOCK markers; metadata-only,
-- zero statutory body text — see scripts/curated_acts_allowlist.json).
