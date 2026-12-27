begin;
insert into public.cases (id, client_id, case_type)
values ('e9311111-1111-1111-1111-111111111001',
        '11111111-1111-1111-1111-111111111101', 'bail');

set local role authenticated;
select set_config('request.jwt.claims',
    '{"sub":"11111111-1111-1111-1111-111111111101","role":"authenticated"}', true);
do $$
declare
    v_case constant uuid := 'e9311111-1111-1111-1111-111111111001';
    v_match constant uuid := '11111111-1111-1111-1111-111111111201';
    v_other constant uuid := '11111111-1111-1111-1111-111111111202';
begin
    assert exists (select 1 from public.advocate_search_v2(p_type => 'bail') where id = v_match);
    assert not exists (select 1 from public.advocate_search_v2(p_type => 'bail') where id = v_other);
    begin
        perform public.request_advocate(v_case, v_other);
        raise exception 'expected mismatched request denial';
    exception when raise_exception then
        if sqlerrm <> 'advocate_specialty_mismatch' then raise; end if;
    end;
    begin
        perform public.request_advocate_with_new_case(v_other, 'bail', 'TEST-SPECIALTY-MISMATCH');
        raise exception 'expected mismatched new-case request denial';
    exception when raise_exception then
        if sqlerrm <> 'advocate_specialty_mismatch' then raise; end if;
    end;
    assert not exists (select 1 from public.cases where case_number = 'TEST-SPECIALTY-MISMATCH');
    assert (public.request_advocate(v_case, v_match)).status = 'pending';
end;
$$;
reset role;
update public.advocates set specializations = array_remove(specializations, 'bail')
where profile_id = '11111111-1111-1111-1111-111111111201';
set local role authenticated;
select set_config('request.jwt.claims',
    '{"sub":"11111111-1111-1111-1111-111111111201","role":"authenticated"}', true);
do $$
declare
    v_case constant uuid := 'e9311111-1111-1111-1111-111111111001';
    v_request uuid;
begin
    select id into strict v_request from public.advocate_requests where case_id = v_case;
    begin
        perform public.accept_advocate_request(v_request);
        raise exception 'expected stale specialty denial';
    exception when raise_exception then
        if sqlerrm <> 'advocate_specialty_mismatch' then raise; end if;
    end;
    assert (select status from public.advocate_requests where id = v_request) = 'pending';
end;
$$;
rollback;
