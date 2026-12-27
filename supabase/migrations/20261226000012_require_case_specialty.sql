create or replace function public.require_available_advocate_request_accounts()
returns trigger
language plpgsql
security definer
set search_path = public, extensions
as $$
begin
    if new.status in ('pending', 'accepted') and exists (
        select 1 from public.admin_account_deactivations
        where profile_id in (new.client_id, new.advocate_id)
    ) then
        raise exception 'account_deactivation_exists' using errcode = '42501';
    end if;
    if new.status in ('pending', 'accepted') and not exists (
        select 1
        from public.cases as c
        join public.advocates as a on a.profile_id = new.advocate_id
        where c.id = new.case_id
          and c.case_type = any(a.specializations)
    ) then
        raise exception 'advocate_specialty_mismatch';
    end if;
    return new;
end;
$$;


revoke all on function public.require_available_advocate_request_accounts()
from public, anon, authenticated;
