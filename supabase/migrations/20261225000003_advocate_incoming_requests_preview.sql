-- db/migrations/20261225000003_advocate_incoming_requests_preview.sql
-- Advocate-side Incoming Case Requests preview RPC (follow-up to PR #79's
-- 20261225000002_client_advocate_requests.sql). ADDITIVE ONLY.
--
-- Why this exists (Phase 0 RLS probe, local Supabase, 2026-12-25):
--   As the requested advocate JWT on a PENDING request:
--     advocate_requests row visible ......... yes (advocate_id = auth.uid())
--     joined `cases` row visible ............ NO  (cases_read needs
--                                                 advocate_id = auth.uid(),
--                                                 NULL until acceptance)
--     joined `profiles` client name ......... NO  (profiles_select_self)
--   A plain PostgREST embed therefore returns null case metadata and a null
--   client display name while status = 'pending'. This single security-
--   definer RPC exposes ONLY the safe preview projection the advocate inbox
--   needs — never phone, email, NID, fcm_token, documents, hearings,
--   summaries or invoices.
--
-- Privacy rule: once a request is CANCELLED because another advocate won
-- the case ('case_assigned_to_another_advocate'), case_number and
-- case_description are redacted so the losing advocate stops seeing the
-- unassigned case's details. Everything else stays readable.

create or replace function list_advocate_incoming_requests(
  p_status text default null,
  p_limit int default 50
)
returns table (
  id uuid,
  case_id uuid,
  client_id uuid,
  advocate_id uuid,
  case_number text,
  case_type text,
  district text,
  court text,
  case_description text,
  client_name text,
  message text,
  status advocate_request_state,
  rejection_reason text,
  created_at timestamptz,
  responded_at timestamptz,
  updated_at timestamptz
)
language plpgsql stable security definer
set search_path = public, extensions as $$
declare
  v_uid uuid := auth.uid();
  v_status advocate_request_state;
  v_limit int := greatest(1, least(coalesce(p_limit, 50), 100));
begin
  if v_uid is null then
    raise exception 'rls_denied';
  end if;
  if p_status is not null then
    if p_status not in ('pending', 'accepted', 'rejected', 'cancelled',
                        'expired') then
      raise exception 'invalid_filter';
    end if;
    v_status := p_status::advocate_request_state;
  end if;

  return query
    select
      r.id,
      r.case_id,
      r.client_id,
      r.advocate_id,
      case
        when r.status = 'cancelled'
             and r.rejection_reason = 'case_assigned_to_another_advocate'
        then null
        else c.case_number
      end,
      c.case_type,
      c.district,
      c.court,
      case
        when r.status = 'cancelled'
             and r.rejection_reason = 'case_assigned_to_another_advocate'
        then null
        else c.parties->>'description'
      end,
      p.full_name,
      r.message,
      r.status,
      r.rejection_reason,
      r.created_at,
      r.responded_at,
      r.updated_at
    from advocate_requests r
    join cases c on c.id = r.case_id
    join profiles p on p.id = r.client_id
   where r.advocate_id = v_uid
     and (v_status is null or r.status = v_status)
   order by r.created_at desc
   limit v_limit;
end $$;

-- Supabase's ddl_command_end trigger auto-grants execute to
-- anon/authenticated/service_role on every new function (precedent:
-- 20261022000001_accept_sos_rpc.sql), so revoke those explicitly and
-- grant authenticated only.
revoke execute on function list_advocate_incoming_requests(text, int)
  from public, anon, service_role;
grant execute on function list_advocate_incoming_requests(text, int)
  to authenticated;