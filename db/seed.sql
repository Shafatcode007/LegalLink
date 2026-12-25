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
  ('11111111-1111-1111-1111-111111111301', 'admin',    'প্ল্যাটফর্ম অ্যাডমিন', '+8801700000301', 'bn');

-- PIN 1234 for the two verified advocates; hashed, never plain (TRD §9.3).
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
   'pending', null, null, null);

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
commit;

-- Seed complete. Expected: 10 auth users (7 phone + W5: 2 email, 1 Google)
-- with 3 auth identities (W5), 10 profiles, 4 advocates (3 verified with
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
