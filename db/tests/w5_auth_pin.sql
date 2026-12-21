-- Run against a local migrated database. No external providers are contacted.
begin;
set local plpgsql.check_asserts = on;
insert into auth.users (id, email, aud, role, raw_app_meta_data)
values
    ('55555555-0000-4000-8000-000000000001', 'w5@example.test', 'authenticated', 'authenticated', '{"provider":"email"}'),
    ('55555555-0000-4000-8000-000000000002', 'google@example.test', 'authenticated', 'authenticated', '{"provider":"google"}');

set local role authenticated;
do $$
declare
  client_id uuid := '55555555-0000-4000-8000-000000000001';
  lawyer_id uuid := '55555555-0000-4000-8000-000000000002';
  result profiles;
begin
  assert to_regprocedure('public.complete_signup(user_role,text,text,text)') is null;
  perform set_config('request.jwt.claims',json_build_object('sub',client_id,'role','authenticated')::text,true);
  begin
    perform complete_signup('admin','Blocked');
    assert false;
  exception when raise_exception then assert sqlerrm like 'forbidden_role_assignment%';
  end;
  result := complete_signup('client','Email');
  assert result.phone is null and result.role='client';
  result := complete_signup('advocate','Email');
  assert result.role='client';

  perform set_config('request.jwt.claims',json_build_object('sub',lawyer_id,'role','authenticated')::text,true);
  result := complete_signup('advocate','Google');
  assert result.phone is null and result.role='advocate';
  assert not exists(select 1 from profiles where id=client_id);
  assert exists(select 1 from profiles where id=lawyer_id and role='advocate');
  perform set_config('request.jwt.claims',json_build_object('sub',client_id,'role','authenticated')::text,true);
  assert exists(select 1 from profiles where id=client_id and role='client');
  assert not exists(select 1 from profiles where id=lawyer_id);
  perform set_config('request.jwt.claims',json_build_object('sub',lawyer_id,'role','authenticated')::text,true);
  begin
    perform submit_verification(lawyer_id,'W5-TEST');
    assert false;
  exception when raise_exception then assert sqlerrm='pin_must_be_4_digits';
  end;
  perform submit_verification(lawyer_id,'W5-TEST',p_pin=>'0123');
  assert change_advocate_pin('0123','6789') is true;
  for i in 1..5 loop
    assert change_advocate_pin('0123','9999') is null;
  end loop;
  assert exists(select 1 from advocates where profile_id=lawyer_id
    and pin_fail_count=5 and pin_locked_until=now()+interval '30 minutes');
  begin
    perform change_advocate_pin('6789','1234');
    assert false;
  exception when raise_exception then assert sqlerrm='pin_locked';
  end;
end $$;
reset role;
do $$
begin
  assert (select raw_app_meta_data @> '{"provider":"google","role":"advocate"}' from auth.users
    where id='55555555-0000-4000-8000-000000000002');
  assert (select raw_app_meta_data @> '{"provider":"email","role":"client"}' from auth.users
    where id='55555555-0000-4000-8000-000000000001');
end $$;
rollback;
