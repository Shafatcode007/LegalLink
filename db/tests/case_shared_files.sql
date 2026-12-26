begin;

insert into public.cases (id, client_id, advocate_id, case_type, state)
values ('92929292-0000-0000-0000-000000000001',
        '11111111-1111-1111-1111-111111111101',
        '11111111-1111-1111-1111-111111111201', 'bail', 'active');

set local role authenticated;

do $$
declare
    client constant uuid := '11111111-1111-1111-1111-111111111101';
    advocate constant uuid := '11111111-1111-1111-1111-111111111201';
    stranger constant uuid := '11111111-1111-1111-1111-111111111202';
    admin constant uuid := '11111111-1111-1111-1111-111111111301';
    folder constant text := '92929292-0000-0000-0000-000000000001/' || client || '/' || advocate || '/';
    actor uuid;
begin
    foreach actor in array array[client, advocate] loop
        perform set_config('request.jwt.claims', json_build_object('sub', actor)::text, true);
        insert into storage.objects (bucket_id, name)
        values ('case-shared-files', folder || 'general.' || actor || '.probe.ZmlsZS5wZGY');
    end loop;

    foreach actor in array array[client, advocate] loop
        perform set_config('request.jwt.claims', json_build_object('sub', actor)::text, true);
        assert (select count(*) from storage.objects
                where bucket_id = 'case-shared-files' and name like folder || '%') = 2;
    end loop;

    foreach actor in array array[stranger, admin] loop
        perform set_config('request.jwt.claims', json_build_object('sub', actor)::text, true);
        assert not exists (select 1 from storage.objects where bucket_id = 'case-shared-files');
        begin
            insert into storage.objects (bucket_id, name)
            values ('case-shared-files', folder || 'general.' || actor || '.denied.ZmlsZS5wZGY');
            raise exception 'expected_upload_denial';
        exception when insufficient_privilege then null;
        end;
    end loop;

    perform set_config('request.jwt.claims', json_build_object('sub', client)::text, true);
    begin
        insert into storage.objects (bucket_id, name)
        values ('case-shared-files', folder || 'general.' || advocate || '.forged.ZmlsZS5wZGY');
        raise exception 'expected_sender_spoof_denial';
    exception when insufficient_privilege then null;
    end;
end;
$$;

reset role;
update public.cases set state = 'closed' where id = '92929292-0000-0000-0000-000000000001';
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"11111111-1111-1111-1111-111111111101"}', true);
do $$
begin
    assert (select count(*) from storage.objects where bucket_id = 'case-shared-files') = 2;
    begin
        insert into storage.objects (bucket_id, name)
        values ('case-shared-files',
            '92929292-0000-0000-0000-000000000001/11111111-1111-1111-1111-111111111101/11111111-1111-1111-1111-111111111201/general.' || auth.uid() || '.closed.ZmlsZS5wZGY');
        raise exception 'expected_closed_case_upload_denial';
    exception when insufficient_privilege then null;
    end;
end;
$$;

reset role;
update public.cases set advocate_id = '11111111-1111-1111-1111-111111111202', state = 'active'
where id = '92929292-0000-0000-0000-000000000001';
set local role authenticated;
do $$
declare
    actor uuid;
begin
    foreach actor in array array[
        '11111111-1111-1111-1111-111111111101'::uuid,
        '11111111-1111-1111-1111-111111111201'::uuid,
        '11111111-1111-1111-1111-111111111202'::uuid
    ] loop
        perform set_config('request.jwt.claims', json_build_object('sub', actor)::text, true);
        assert not exists (select 1 from storage.objects where bucket_id = 'case-shared-files');
    end loop;
end;
$$;

set local role anon;
do $$ begin
    assert not exists (select 1 from storage.objects where bucket_id = 'case-shared-files');
end $$;

rollback;
