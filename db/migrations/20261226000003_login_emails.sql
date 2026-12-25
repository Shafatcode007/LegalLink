-- New authenticated sessions are queued without waiting for an email provider.
create table public.login_email_jobs (
    session_id uuid primary key,
    user_id uuid not null,
    signed_in_at timestamptz not null default now(),
    available_at timestamptz not null default now(),
    attempts integer not null default 0,
    finished_at timestamptz,
    outcome text check (outcome in ('sent', 'skipped', 'failed'))
);
alter table public.login_email_jobs enable row level security;

create index login_email_jobs_ready_idx
    on public.login_email_jobs (available_at, signed_in_at) where finished_at is null;

revoke all on public.login_email_jobs from public, anon, authenticated, service_role;
grant insert on public.login_email_jobs to supabase_auth_admin;
grant select, update, delete on public.login_email_jobs to service_role;

create policy login_email_jobs_from_auth on public.login_email_jobs
for insert to supabase_auth_admin with check (true);

create function public.enqueue_login_email()
returns trigger
language plpgsql
security invoker
set search_path = public, extensions
as $$
begin
    insert into public.login_email_jobs (session_id, user_id, signed_in_at)
    values (new.id, new.user_id, coalesce(new.created_at, now()))
    on conflict do nothing;
    return new;
exception when others then
    -- A failure to enqueue an alert must not prevent an account from signing in.
    raise log 'Login email enqueue failed (SQLSTATE %)', sqlstate;
    return new;
end;
$$;

revoke execute on function public.enqueue_login_email() from public, anon, authenticated;
grant execute on function public.enqueue_login_email() to supabase_auth_admin;

create trigger enqueue_login_email_after_session
after insert on auth.sessions
for each row execute function public.enqueue_login_email();

create function public.claim_login_email_jobs()
returns setof public.login_email_jobs
language plpgsql
security invoker
set search_path = public, extensions
as $$
begin
    delete from public.login_email_jobs
    where signed_in_at < now() - interval '7 days';

    return query
    with ready as (
        select session_id
        from public.login_email_jobs
        where finished_at is null
          and available_at <= now()
          and signed_in_at > now() - interval '12 hours'
        order by available_at, signed_in_at
        limit 8
        for update skip locked
    )
    update public.login_email_jobs as job
       set available_at = now() + interval '5 minutes',
           attempts = job.attempts + 1
      from ready
     where job.session_id = ready.session_id
    returning job.*;
end;
$$;

revoke execute on function public.claim_login_email_jobs() from public, anon, authenticated;
grant execute on function public.claim_login_email_jobs() to service_role;
