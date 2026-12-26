begin;

do $$
begin
    assert has_table_privilege('supabase_auth_admin', 'public.login_email_jobs', 'INSERT'),
        'Auth must be able to enqueue a session';
    assert not has_table_privilege('supabase_auth_admin', 'public.login_email_jobs', 'UPDATE'),
        'Auth should only enqueue sessions';
end;
$$;

insert into auth.sessions (id, user_id, created_at, updated_at) values
    ('b1000000-0000-0000-0000-000000000010',
    '11111111-1111-1111-1111-111111111101', now(), now());

update auth.sessions set refreshed_at = now()
where id = 'b1000000-0000-0000-0000-000000000010';

set local role service_role;
do $$
begin
    assert (select count(*) from public.login_email_jobs
        where session_id = 'b1000000-0000-0000-0000-000000000010') = 1,
        'initial session should queue one email; refresh should queue none';
    assert exists (select 1 from public.claim_login_email_jobs()
        where session_id = 'b1000000-0000-0000-0000-000000000010' and attempts = 1),
        'service role should obtain the job';
    assert not exists (select 1 from public.claim_login_email_jobs()
        where session_id = 'b1000000-0000-0000-0000-000000000010'),
        'leased job cannot be claimed a second time';
end;
$$;

set local role authenticated;
do $$
begin
    begin
        perform * from public.login_email_jobs;
        raise exception 'authenticated users should not read the outbox';
    exception when insufficient_privilege then null;
    end;
    begin
        perform * from public.claim_login_email_jobs();
        raise exception 'authenticated users should not claim email jobs';
    exception when insufficient_privilege then null;
    end;
end;
$$;

rollback;
