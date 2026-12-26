-- db/migrations/20261226000007_enforce_advocate_verification_gate.sql
-- Closes the confirmed gaps in the admin-only advocate verification gate.
-- Function signatures, return types and error names are unchanged.

-- 1. Self-verification lockout. advocates_self_rw plus the table-level UPDATE
--    grant let an advocate PATCH their own verification state. Runs as the
--    caller, so current_user is the API role for direct writes and the owner
--    inside the SECURITY DEFINER RPCs (submit_verification, admin_decide).
create or replace function public.advocates_verification_guard()
returns trigger
language plpgsql
set search_path = public, extensions
as $$
begin
  if current_user not in ('authenticated', 'anon') or public.is_admin() then
    return new;
  end if;

  if (new.verification, new.verified_at, new.reverify_due_at,
      new.rejection_reason, new.attempts)
     is distinct from
     (old.verification, old.verified_at, old.reverify_due_at,
      old.rejection_reason, old.attempts) then
    raise exception 'verification_guard: only an admin can change verification'
      using errcode = '42501';
  end if;

  -- The reviewed credentials cannot be swapped under a verified badge;
  -- submit_verification changes them and returns the advocate to pending.
  if old.verification = 'verified'
     and (new.bar_council_no, new.nid_number, new.sanad_url, new.nid_url)
         is distinct from
         (old.bar_council_no, old.nid_number, old.sanad_url, old.nid_url) then
    raise exception 'verification_guard: resubmit to change verified credentials'
      using errcode = '42501';
  end if;
  return new;
end $$;
revoke all on function public.advocates_verification_guard() from public, anon, authenticated;

create trigger advocates_verification_guard
  before update on public.advocates
  for each row execute function public.advocates_verification_guard();

-- 2. The directory is for signed-in users; advocate_search_v2 already
--    excludes anon.
revoke all on public.advocate_public from anon;
revoke execute on function public.advocate_search(text, text, text, numeric, text)
  from public, anon;

-- 3. Pending requests are hidden from an advocate who is not verified.
--    Answered requests, and the client's own view, are unchanged.
alter policy advocate_requests_party_read on public.advocate_requests
  using (
    client_id = auth.uid()
    or (advocate_id = auth.uid()
        and (status <> 'pending' or public.is_verified_advocate()))
    or public.is_admin()
  );

CREATE OR REPLACE FUNCTION public.list_advocate_incoming_requests(p_status text DEFAULT NULL::text, p_limit integer DEFAULT 50)
 RETURNS TABLE(id uuid, case_id uuid, client_id uuid, advocate_id uuid, case_number text, case_type text, district text, court text, case_description text, client_name text, message text, status advocate_request_state, rejection_reason text, created_at timestamp with time zone, responded_at timestamp with time zone, updated_at timestamp with time zone)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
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
     and (r.status <> 'pending' or is_verified_advocate())
     and (v_status is null or r.status = v_status)
   order by r.created_at desc
   limit v_limit;
end $function$;

-- 4. Both accept paths lock the caller's verification for the transaction.
CREATE OR REPLACE FUNCTION public.accept_advocate_request(p_request_id uuid)
 RETURNS advocate_requests
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  v_request public.advocate_requests;
  v_case public.cases;
begin
  if auth.uid() is null then
    raise exception 'rls_denied';
  end if;
  if not is_verified_advocate() then
    raise exception 'not_verified_advocate';
  end if;
  -- Hold the row until commit so a concurrent admin revocation is ordered
  -- either before this accept (refused here) or after it.
  perform 1 from advocates
    where profile_id = auth.uid() and verification = 'verified'
    for share;
  if not found then
    raise exception 'not_verified_advocate';
  end if;

  select * into v_request
    from advocate_requests where id = p_request_id for update;
  if not found then
    raise exception 'request_not_found';
  end if;
  if v_request.advocate_id <> auth.uid() then
    raise exception 'rls_denied';
  end if;
  if v_request.status <> 'pending' then
    raise exception 'request_not_pending';
  end if;

  select * into v_case
    from cases where id = v_request.case_id for update;
  if not found then
    raise exception 'case_not_found';
  end if;
  if v_case.advocate_id is not null then
    raise exception 'case_already_assigned';
  end if;

  update cases
     set advocate_id = auth.uid(),
         state = case when state = 'created'
                      then 'active'::public.case_state else state end
   where id = v_case.id;

  if not exists (
    select 1 from consents
     where case_id = v_case.id
       and advocate_id = auth.uid()
       and revoked_at is null
  ) then
    insert into consents (case_id, client_id, advocate_id, scope)
    values (v_case.id, v_case.client_id, auth.uid(), '{case_data}');
  end if;

  update advocate_requests
     set status = 'accepted', responded_at = now()
   where id = p_request_id
   returning * into v_request;

  -- Competing pending requests on this case close cleanly; their advocates
  -- are notified. Single set-based statement (see deadlock note in header).
  with closed as (
    update advocate_requests
       set status = 'cancelled',
           rejection_reason = 'case_assigned_to_another_advocate',
           responded_at = now()
     where case_id = v_case.id
       and status = 'pending'
       and id <> p_request_id
     returning id, advocate_id
  )
  insert into notifications
    (user_id, kind, title_bn, body_bn, payload, dedupe_key)
  select
    closed.advocate_id, 'advocate_request.cancelled',
    'আইনজীবী অনুরোধ বাতিল হয়েছে',
    'এই মামলার জন্য অন্য একজন আইনজীবী অনুরোধটি গ্রহণ করেছেন।',
    jsonb_build_object('request_id', closed.id, 'case_id', v_case.id),
    'adv_req:' || closed.id::text || ':auto_cancelled'
    from closed
  on conflict (dedupe_key) do nothing;

  insert into audit_logs
    (actor_id, actor_role, action, entity, entity_id, metadata)
  values
    (auth.uid(), 'advocate', 'advocate_request.accepted',
     'advocate_requests', p_request_id,
     jsonb_build_object('case_id', v_case.id));

  insert into notifications
    (user_id, kind, title_bn, body_bn, payload, dedupe_key)
  values
    (v_case.client_id, 'advocate_request.accepted',
     'আপনার আইনজীবী অনুরোধ গৃহীত হয়েছে',
     'আপনার মামলার আইনজীবী অনুরোধটি গৃহীত হয়েছে।',
     jsonb_build_object('request_id', p_request_id, 'case_id', v_case.id),
     'adv_req:' || p_request_id::text || ':accepted')
  on conflict (dedupe_key) do nothing;

  return v_request;
end $function$;

CREATE OR REPLACE FUNCTION public.accept_sos(p_sos_id uuid)
 RETURNS sos_requests
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare v_row sos_requests;
begin
  if not is_verified_advocate() then
    raise exception 'not_verified_advocate';
  end if;
  -- Hold the row until commit so a concurrent admin revocation is ordered
  -- either before this accept (refused here) or after it.
  perform 1 from advocates
    where profile_id = auth.uid() and verification = 'verified'
    for share;
  if not found then
    raise exception 'not_verified_advocate';
  end if;

  -- Row lock: exactly one advocate can win (PRD F3 invariant)
  update sos_requests
     set status = 'accepted', advocate_id = auth.uid(), accepted_at = now()
   where id = p_sos_id and status = 'open'
  returning * into v_row;

  if v_row.id is null then
    return null;                      -- lost the race -> client shows "already taken"
  end if;

  insert into audit_logs(actor_id, actor_role, action, entity, entity_id)
  values (auth.uid(), 'advocate', 'sos.accept', 'sos_requests', p_sos_id);

  -- Case creation + checklist instantiation happen in create_case_from_sos()
  perform create_case_from_sos(p_sos_id);
  return v_row;
end $function$;

-- 5. admin_decide: check the caller first (42501), and let an admin revoke a
--    verified advocate who has already used every application attempt.
CREATE OR REPLACE FUNCTION public.admin_decide(p_advocate_id uuid, p_decision verification_state, p_rejection_reason text DEFAULT NULL::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not (select is_admin()) then
    raise exception 'forbidden: admin privileges required'
      using errcode = '42501';
  end if;

  -- Re-apply cap (Task S2-R4). Never blocks revoking a verified advocate.
  if exists (
    select 1 from advocates
    where profile_id = p_advocate_id
      and attempts >= 3
      and not (verification = 'verified' and p_decision <> 'verified')
  ) then
    raise exception 're_apply_cap_exceeded';
  end if;

  update advocates
     set verification = p_decision,
         rejection_reason = case when p_decision = 'rejected' then p_rejection_reason else null end,
         attempts = case when p_decision = 'rejected' then coalesce(attempts, 0) + 1 else attempts end,
         updated_at = now()
    where profile_id = p_advocate_id;

  if not found then
    raise exception 'advocate_not_found';
  end if;

  insert into audit_logs (actor_id, actor_role, action, entity, entity_id, metadata)
  values (
    auth.uid(),
    'admin',
    'advocate.decision',
    'advocates',
    p_advocate_id,
    jsonb_build_object(
      'decision', p_decision,
      'rejection_reason', p_rejection_reason
    )
  );
end $function$;
