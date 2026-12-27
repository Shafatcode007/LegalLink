begin;

-- Both advocates must match the test case to exercise reassignment.
update public.advocates set specializations = array_append(specializations, 'bail')
where profile_id = '11111111-1111-1111-1111-111111111202';

insert into public.cases (id, case_number, client_id, advocate_id, case_type, state)
values (
    '91919191-0000-0000-0000-000000000001', 'TEST-97/2026',
    '11111111-1111-1111-1111-111111111101',
    '11111111-1111-1111-1111-111111111201', 'bail', 'active'
);

set local role authenticated;

do $$
declare
    client constant uuid := '11111111-1111-1111-1111-111111111101';
    stranger constant uuid := '11111111-1111-1111-1111-111111111102';
    original constant uuid := '11111111-1111-1111-1111-111111111201';
    replacement constant uuid := '11111111-1111-1111-1111-111111111202';
    admin constant uuid := '11111111-1111-1111-1111-111111111301';
    case_id_test constant uuid := '91919191-0000-0000-0000-000000000001';
    request_key constant uuid := '91919191-0000-0000-0000-000000000002';
    request_id_test uuid;
    forged public.cases;
    client_name text;
    caller uuid;
begin
    perform set_config('request.jwt.claims', json_build_object('sub', client)::text, true);
    select full_name into client_name from public.profiles where id = client;
    assert client_name is not null;

    insert into public.case_messages (case_id, client_id, advocate_id, sender_id, request_id, body)
    values (case_id_test, client, original, client, request_key, 'Question from client');
    insert into public.case_messages (case_id, client_id, advocate_id, sender_id, request_id, body)
    values (case_id_test, client, original, client, request_key, 'Question from client')
    on conflict (case_id, sender_id, request_id) do nothing;
    assert (select count(*) from public.case_messages where case_id = case_id_test) = 1;

    begin
        insert into public.case_messages (case_id, client_id, advocate_id, sender_id, request_id, body)
        values (case_id_test, client, original, client, gen_random_uuid(), E' \n\t');
        raise exception 'expected_blank_message_denial';
    exception when check_violation then null;
    end;
    begin
        insert into public.case_messages (case_id, client_id, advocate_id, sender_id, request_id, body)
        values (case_id_test, client, original, client, gen_random_uuid(), repeat(' ', 2000) || 'x');
        raise exception 'expected_message_size_denial';
    exception when check_violation then null;
    end;

    begin
        perform public.request_advocate(case_id_test, replacement);
        raise exception 'expected_single_advocate_guard';
    exception when raise_exception then
        assert sqlerrm = 'case_already_assigned';
    end;

    forged.id := case_id_test;
    forged.advocate_id := replacement;
    forged.client_id := stranger;
    perform set_config('request.jwt.claims', json_build_object('sub', replacement)::text, true);
    assert public.assigned_client_name(forged) is null;

    foreach caller in array array[stranger, replacement, admin] loop
        perform set_config('request.jwt.claims', json_build_object('sub', caller)::text, true);
        assert not exists (select 1 from public.case_messages where case_id = case_id_test);
        begin
            insert into public.case_messages (case_id, client_id, advocate_id, sender_id, request_id, body)
            values (case_id_test, client, original, caller, gen_random_uuid(), 'Unauthorized');
            raise exception 'expected_message_denial';
        exception when insufficient_privilege then null;
        end;
    end loop;

    perform set_config('request.jwt.claims', json_build_object('sub', original)::text, true);
    assert (select public.assigned_client_name(c) from public.cases as c where id = case_id_test) = client_name;
    assert (select body from public.case_messages where case_id = case_id_test) = 'Question from client';
    insert into public.case_messages (case_id, client_id, advocate_id, sender_id, request_id, body)
    values (case_id_test, client, original, original, gen_random_uuid(), 'Reply from advocate');
    begin
        insert into public.case_messages (case_id, client_id, advocate_id, sender_id, request_id, body)
        values (case_id_test, client, original, client, gen_random_uuid(), 'Spoofed sender');
        raise exception 'expected_sender_denial';
    exception when insufficient_privilege then null;
    end;

    perform set_config('request.jwt.claims', json_build_object('sub', client)::text, true);
    assert exists (select 1 from public.case_messages where case_id = case_id_test and body = 'Reply from advocate');
    perform public.remove_case_advocate(case_id_test, null, 'change_initiated');
    request_id_test := (public.request_advocate(case_id_test, replacement)).id;
    assert not exists (select 1 from public.case_messages where case_id = case_id_test);

    perform set_config('request.jwt.claims', json_build_object('sub', replacement)::text, true);
    perform public.accept_advocate_request(request_id_test);
    assert (select advocate_id from public.cases where id = case_id_test) = replacement;
    assert (select public.assigned_client_name(c) from public.cases as c where id = case_id_test) = client_name;
    assert not exists (select 1 from public.case_messages where case_id = case_id_test);
    insert into public.case_messages (case_id, client_id, advocate_id, sender_id, request_id, body)
    values (case_id_test, client, replacement, replacement, gen_random_uuid(), 'Replacement message');

    perform set_config('request.jwt.claims', json_build_object('sub', original)::text, true);
    assert public.assigned_client_name(forged) is null;
    assert not exists (select 1 from public.case_messages where case_id = case_id_test);
    begin
        insert into public.case_messages (case_id, client_id, advocate_id, sender_id, request_id, body)
        values (case_id_test, client, original, original, gen_random_uuid(), 'Stale assignment');
        raise exception 'expected_stale_assignment_denial';
    exception when insufficient_privilege then null;
    end;
end;
$$;

reset role;
update public.cases set state = 'closed'
where id = '91919191-0000-0000-0000-000000000001';

set local role authenticated;
select set_config('request.jwt.claims',
    '{"sub":"11111111-1111-1111-1111-111111111101"}', true);
do $$
begin
    assert (select body from public.case_messages
            where case_id = '91919191-0000-0000-0000-000000000001') = 'Replacement message';
    begin
        insert into public.case_messages (case_id, client_id, advocate_id, sender_id, request_id, body)
        values ('91919191-0000-0000-0000-000000000001', auth.uid(),
                '11111111-1111-1111-1111-111111111202', auth.uid(), gen_random_uuid(), 'Closed case');
        raise exception 'expected_closed_case_denial';
    exception when insufficient_privilege then null;
    end;
    assert not has_table_privilege('anon', 'public.case_messages', 'SELECT');
    assert not has_function_privilege('anon', 'public.assigned_client_name(public.cases)', 'EXECUTE');
    assert not has_table_privilege('authenticated', 'public.case_messages', 'UPDATE,DELETE');
end;
$$;

rollback;
