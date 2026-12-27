begin;

insert into public.cases (id, client_id, advocate_id, case_type, state)
values ('e9111111-1111-1111-1111-111111111001',
        '11111111-1111-1111-1111-111111111101',
        '11111111-1111-1111-1111-111111111201', 'family', 'active');

insert into public.advocate_requests (case_id, client_id, advocate_id)
values ('e9111111-1111-1111-1111-111111111001',
        '11111111-1111-1111-1111-111111111101', '11111111-1111-1111-1111-111111111201');

set local role authenticated;
select set_config('request.jwt.claims',
    '{"sub":"11111111-1111-1111-1111-111111111101","role":"authenticated"}', true);
do $$
begin
    begin
        perform public.admin_archive_case('e9111111-1111-1111-1111-111111111001');
        raise exception 'expected archive denial';
    exception when insufficient_privilege then null;
    end;
    assert not has_function_privilege('public.admin_deactivate_account_step(uuid,uuid,boolean)', 'EXECUTE');
    assert not has_function_privilege('anon', 'public.admin_archive_case(uuid)', 'EXECUTE');
end;
$$;

select set_config('request.jwt.claims',
    '{"sub":"11111111-1111-1111-1111-111111111301","role":"authenticated"}', true);
select public.admin_archive_case('e9111111-1111-1111-1111-111111111001');
select public.admin_archive_case('e9111111-1111-1111-1111-111111111001');
do $$
begin
    assert (select state = 'archived' and closed_at is not null
                  and client_id = '11111111-1111-1111-1111-111111111101'
                  and advocate_id = '11111111-1111-1111-1111-111111111201'
             from public.cases where id = 'e9111111-1111-1111-1111-111111111001');
    begin
        update public.cases set state = 'active'
        where id = 'e9111111-1111-1111-1111-111111111001';
        raise exception 'expected archived case to stay closed';
    exception when insufficient_privilege then null;
    end;
    assert (select status = 'cancelled' and responded_at is not null
             from public.advocate_requests
             where case_id = 'e9111111-1111-1111-1111-111111111001');
    assert (select count(*) from public.audit_logs where action = 'admin.case_archive'
            and entity_id = 'e9111111-1111-1111-1111-111111111001') = 1;
end;
$$;

set local role service_role;
do $$
declare
    v_admin uuid := '11111111-1111-1111-1111-111111111301';
    v_client uuid := '11111111-1111-1111-1111-111111111101';
    v_advocate uuid := '11111111-1111-1111-1111-111111111201';
begin
    begin
        perform public.admin_deactivate_account_step(v_client, v_advocate, false);
        raise exception 'expected actor denial';
    exception when insufficient_privilege then null;
    end;
    begin
        perform public.admin_deactivate_account_step(v_admin, v_admin, false);
        raise exception 'expected admin account protection';
    exception when insufficient_privilege then null;
    end;

    assert not public.admin_deactivate_account_step(v_admin, v_client, false);
    assert not public.admin_deactivate_account_step(v_admin, v_client, false);
    assert public.admin_deactivate_account_step(v_admin, v_client, true);
    assert public.admin_deactivate_account_step(v_admin, v_client, true);
    assert public.admin_deactivate_account_step(v_admin, v_client, false);
    assert not public.admin_deactivate_account_step(v_admin, v_advocate, false);
    assert public.admin_deactivate_account_step(v_admin, v_advocate, true);

    assert (select count(*) from public.audit_logs where action = 'admin.account_deactivate'
            and entity_id in (v_client, v_advocate)) = 2;
    assert (select count(*) from public.profiles where id in (v_client, v_advocate)) = 2;
    assert not exists (select 1 from public.advocate_public where id = v_advocate);
    begin
        insert into public.advocate_requests (case_id, client_id, advocate_id)
        values ('e9111111-1111-1111-1111-111111111001', v_client, v_advocate);
        raise exception 'expected inactive assignment denial';
    exception when insufficient_privilege then null;
    end;
end;
$$;
set local role authenticated;
do $$
begin
    assert not exists (select 1 from public.advocate_search_v2()
                       where id = '11111111-1111-1111-1111-111111111201');
end;
$$;
rollback;
