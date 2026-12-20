-- Sprint 4 (W4): broadcast hearings changes for the case:{id} channel
-- (TRD §6.5, docs/push&commit_rules.md §1.3).
--
-- Supabase Realtime only streams tables in the supabase_realtime
-- publication. postgres_changes then applies each subscriber's RLS, so
-- case parties receive only hearings they are allowed to read:
-- published hearings for clients, all hearings for the assigned advocate.
--
-- No table, column or policy changes.

alter publication supabase_realtime add table hearings;
