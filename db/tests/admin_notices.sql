begin;

set local role authenticated;

select set_config('request.jwt.claims',
    '{"sub":"11111111-1111-1111-1111-111111111301","role":"authenticated"}', true);

do $$
declare
    client_count integer := (select count(*) from public.profiles where role = 'client');
    advocate_count integer := (select count(*) from public.profiles where role = 'advocate');
begin
    assert client_count > 1 and advocate_count > 0;
    assert public.send_admin_notice('aaaaaaaa-0000-0000-0000-000000000001',
        'clients', null, 'Client update', 'Message for clients', client_count) = client_count;
    assert public.send_admin_notice('aaaaaaaa-0000-0000-0000-000000000001',
        'clients', null, 'Client update', 'Message for clients', client_count) = client_count;
    assert public.send_admin_notice('aaaaaaaa-0000-0000-0000-000000000002',
        'advocates', null, 'Advocate update', 'Message for advocates', advocate_count) = advocate_count;
    assert public.send_admin_notice('aaaaaaaa-0000-0000-0000-000000000003',
        'individual', '11111111-1111-1111-1111-111111111101', 'Private update', 'One recipient', 1) = 1;
    assert (select count(*) from public.admin_notice_recipients
        where notice_id = 'aaaaaaaa-0000-0000-0000-000000000001') = client_count;
    begin
        perform public.send_admin_notice('aaaaaaaa-0000-0000-0000-000000000004',
            'clients', null, 'Stale audience', 'Must roll back', client_count + 1);
        raise exception 'expected_audience_change';
    exception when raise_exception then
        assert sqlerrm = 'notice_audience_changed';
    end;
    assert not exists (select 1 from public.admin_notices
        where id = 'aaaaaaaa-0000-0000-0000-000000000004');
end;
$$;

select set_config('request.jwt.claims',
    '{"sub":"11111111-1111-1111-1111-111111111102","role":"authenticated"}', true);

do $$
begin
    assert (select array_agg(title order by title) from public.admin_notices
        where id::text like 'aaaaaaaa-0000-%') = array['Client update'];
    assert (select count(*) from public.admin_notice_recipients
        where notice_id::text like 'aaaaaaaa-0000-%') = 1;
    begin
        perform public.send_admin_notice('aaaaaaaa-0000-0000-0000-000000000005',
            'clients', null, 'Forged', 'Must be denied', 1);
        raise exception 'expected_denial';
    exception when insufficient_privilege then null;
    end;
    begin
        insert into public.admin_notice_recipients (notice_id,user_id)
        values ('aaaaaaaa-0000-0000-0000-000000000003', auth.uid());
        raise exception 'expected_denial';
    exception when insufficient_privilege then null;
    end;
end;
$$;

select set_config('request.jwt.claims',
    '{"sub":"11111111-1111-1111-1111-111111111101","role":"authenticated"}', true);
do $$
begin
    assert (select array_agg(title order by title) from public.admin_notices
        where id::text like 'aaaaaaaa-0000-%') = array['Client update', 'Private update'];
end;
$$;

select set_config('request.jwt.claims',
    '{"sub":"11111111-1111-1111-1111-111111111201","role":"authenticated"}', true);
do $$
begin
    assert (select array_agg(title order by title) from public.admin_notices
        where id::text like 'aaaaaaaa-0000-%') = array['Advocate update'];
end;
$$;

rollback;
