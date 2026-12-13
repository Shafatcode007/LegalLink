-- Run with psql -v ON_ERROR_STOP=1 on a migrated Supabase database.
begin;

insert into auth.users (id, aud, role, email, encrypted_password, phone)
values ('d3100000-0000-0000-0000-000000000001', 'authenticated', 'authenticated',
        'sos-lifecycle@test.local', 'x', '+8801700000970');
insert into profiles (id, role, phone, language)
values ('d3100000-0000-0000-0000-000000000001', 'client', '+8801700000970', 'bn');

insert into sos_requests (id, client_id, thana, district, contact_phone, created_at, expires_at)
select id, 'd3100000-0000-0000-0000-000000000001', 'Thana', 'Dhaka', '+8801700000970',
       now() - age, now() + remaining
from (values
  ('d3100000-0000-0000-0000-000000000011'::uuid, interval '25 hours', interval '-1 hour'),
  ('d3100000-0000-0000-0000-000000000012'::uuid, interval '23 hours', interval '1 hour'),
  ('d3100000-0000-0000-0000-000000000013'::uuid, interval '2 hours', interval '22 hours'),
  ('d3100000-0000-0000-0000-000000000014'::uuid, interval '1 hour', interval '23 hours')
) as fixtures(id, age, remaining);

do $$
begin
  if not exists (
    select 1 from cron.job
    where jobname = 'expire_sos' and active and schedule = '*/15 * * * *'
      and command = 'select public.expire_sos();'
  ) then
    raise exception 'Expected an active 15-minute expiry job';
  end if;
  perform public.expire_sos();
  perform public.expire_sos();
  if (select status from sos_requests where id = 'd3100000-0000-0000-0000-000000000011') <> 'expired'
     or (select count(*) from sos_requests
         where client_id = 'd3100000-0000-0000-0000-000000000001' and status = 'open') <> 3
     or (select count(*) from notifications
         where dedupe_key = 'sos_expired:d3100000-0000-0000-0000-000000000011') <> 1 then
    raise exception 'Expected only the past-TTL SOS to expire, with one notification';
  end if;
end $$;

set local role authenticated;
set local request.jwt.claims = '{"sub":"d3100000-0000-0000-0000-000000000001","role":"authenticated"}';
do $$
declare
  response jsonb;
  response_options text;
begin
  insert into sos_requests (client_id, thana, district, contact_phone)
  values (auth.uid(), 'Thana', 'Dhaka', '+8801700000970');
  raise exception 'Expected the fourth request in 24 hours to be rate limited';
exception when sqlstate 'PGRST' then
  get stacked diagnostics response = message_text, response_options = pg_exception_detail;
  if (response->>'code') is distinct from 'rate_limited'
     or (response_options::jsonb->>'status') is distinct from '429'
     or ((response->>'details')::jsonb->>'reset_at')::timestamptz
         is distinct from now() + interval '1 hour' then
    raise exception 'Unexpected rate limit response: %, %', response, response_options;
  end if;
end $$;

rollback;
select 'PASS: SOS rate limit reset time and expiration lifecycle' as result;
