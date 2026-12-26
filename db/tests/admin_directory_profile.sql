begin;

-- Seed accounts are phone-only. Exercise email and both phone sources.
update auth.users
set email = 'contact-review@example.test'
where id = '11111111-1111-1111-1111-111111111201';
update public.profiles
set phone = ' '
where id = '11111111-1111-1111-1111-111111111201';

update auth.users
set email = 'client-directory@example.test'
where id = '11111111-1111-1111-1111-111111111101';

set local role authenticated;
select set_config('request.jwt.claims',
    '{"sub":"11111111-1111-1111-1111-111111111301","role":"authenticated"}', true);

do $$
begin
    assert (select phone from public.admin_directory_profile(
        '11111111-1111-1111-1111-111111111201')) = '+8801700000201';
    assert (select email from public.admin_directory_profile(
        '11111111-1111-1111-1111-111111111201')) = 'contact-review@example.test';
    assert (select phone from public.admin_directory_profile(
        '11111111-1111-1111-1111-111111111202')) = '+8801700000202';
    assert (select phone from public.admin_directory_profile(
        '11111111-1111-1111-1111-111111111101')) = '+8801700000001';
    assert (select email from public.admin_directory_profile(
        '11111111-1111-1111-1111-111111111101')) = 'client-directory@example.test';
    assert exists (select 1 from public.admin_directory_profile(
        '11111111-1111-1111-1111-111111111101') where language in ('bn', 'en') and created_at is not null);
    assert not exists (select 1 from public.admin_directory_profile(
        '11111111-1111-1111-1111-111111111301'));
    assert not exists (select 1 from public.admin_directory_profile(
        '11111111-1111-1111-1111-111111111999'));
end;
$$;

do $$
declare
    caller uuid;
begin
    foreach caller in array array[
        '11111111-1111-1111-1111-111111111101'::uuid,
        '11111111-1111-1111-1111-111111111201'::uuid
    ] loop
        perform set_config('request.jwt.claims',
            json_build_object('sub', caller, 'role', 'authenticated')::text, true);
        begin
            perform public.admin_directory_profile('11111111-1111-1111-1111-111111111201');
            raise exception 'expected_admin_only_denial';
        exception when insufficient_privilege then null;
        end;
    end loop;
end;
$$;

set local role anon;
do $$
begin
    assert not has_function_privilege('public.admin_directory_profile(uuid)', 'EXECUTE');
end;
$$;

rollback;
