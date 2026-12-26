create function public.admin_advocate_contact(p_advocate_id uuid)
returns table (phone text, email text)
language plpgsql
stable
security definer
set search_path = public, extensions
as $$
begin
    if auth.uid() is null or not public.is_admin() then
        raise exception 'admin_required' using errcode = '42501';
    end if;

    return query
    select coalesce(nullif(btrim(p.phone), ''), nullif(btrim(u.phone), '')),
           nullif(btrim(u.email), '')
    from public.advocates as a
    join public.profiles as p on p.id = a.profile_id and p.role = 'advocate'
    join auth.users as u on u.id = p.id
    where a.profile_id = p_advocate_id;
end;
$$;

revoke all on function public.admin_advocate_contact(uuid)
    from public, anon, authenticated;
grant execute on function public.admin_advocate_contact(uuid) to authenticated;
