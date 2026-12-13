create or replace function public.enforce_sos_rate_limit()
returns trigger
language plpgsql security definer
set search_path = public, extensions as $$
declare
  v_reset_at timestamptz;
  v_cutoff timestamptz;
begin
  -- The INSERT policy rejects foreign client IDs. Avoid exposing their quota
  -- through a BEFORE trigger, which runs before the policy's WITH CHECK.
  if current_setting('role') in ('anon', 'authenticated')
     and auth.uid() is distinct from new.client_id and not is_admin() then
    return new;
  end if;

  -- Serialize the quota check across concurrent inserts by the same client.
  perform pg_advisory_xact_lock(hashtextextended('sos-rate:' || new.client_id, 0));
  v_cutoff := clock_timestamp() - interval '24 hours';

  -- An API caller cannot backdate its own request to evade the rolling limit.
  if current_setting('role') = 'authenticated' and auth.uid() = new.client_id then
    new.created_at := v_cutoff + interval '24 hours';
  end if;

  -- Retry when fewer than three rows remain in the rolling window, even if
  -- legacy data already contains more than three recent requests.
  select created_at + interval '24 hours' into v_reset_at
    from sos_requests
   where client_id = new.client_id
     and created_at > v_cutoff
   order by created_at desc
   offset 2 limit 1;

  if found then
    raise sqlstate 'PGRST' using
      message = jsonb_build_object(
        'code', 'rate_limited',
        'message', 'sos_rate_limit_exceeded: maximum 3 SOS requests allowed per 24 hours',
        'details', jsonb_build_object(
          'reset_at', to_char(v_reset_at at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.US"Z"')
        )::text
      )::text,
      detail = '{"status":429,"headers":{}}';
  end if;

  return new;
end $$;

revoke execute on function public.enforce_sos_rate_limit() from public,
anon,
authenticated,
service_role;

create or replace function public.expire_sos()
returns void
language plpgsql security definer
set search_path = public, extensions as $$
begin
  -- Notify only for rows this run actually transitions.
  with expired as (
    update sos_requests
       set status = 'expired'
     where status = 'open' and expires_at <= now()
    returning id, client_id
  )
  insert into notifications(user_id, kind, title_bn, body_bn, dedupe_key)
  select client_id, 'sos.expired', 'SOS-এর সময় শেষ',
         '২৪ ঘণ্টায় কোনো উকিল গ্রহণ করেননি; সম্পাদনা করে আবার পাঠান বা উকিল খুঁজুন।',
         'sos_expired:' || id
    from expired
  on conflict (dedupe_key) do nothing;
end $$;

revoke execute on function public.expire_sos() from public,
anon,
authenticated,
service_role;

select cron.schedule(
    'expire_sos', '*/15 * * * *', 'select public.expire_sos();'
);
