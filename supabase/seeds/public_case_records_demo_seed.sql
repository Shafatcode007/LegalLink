-- db/seeds/public_case_records_demo_seed.sql
-- Standalone Case Number Lookup demo seed (mirrored byte-identically in
-- supabase/seeds/). Safe to paste into the hosted SQL Editor for pilot/demo
-- lookup testing; db/seed.sql is NOT (it creates fake users and cases).
--   * ONLY the 6 synthetic public_case_records rows from db/seed.sql, all
--     is_demo_seed = true: no users, advocates, cases or payments.
--   * Idempotent: re-runs and partially seeded tables both end at 6 rows.
--   * Requires migration 20261225000004_public_case_lookup.sql.
--   * Remove these rows once real court cause-list data is imported.

insert into public.public_case_records (id, case_number, case_number_norm,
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
