create function public.admin_directory_profile(p_profile_id uuid)
returns table (phone text, email text, language text, created_at timestamptz)
language plpgsql stable security definer
set search_path = public, extensions
as $$
begin
    if auth.uid() is null or not public.is_admin() then
        raise exception 'admin_required' using errcode = '42501';
    end if;

    return query
    select coalesce(nullif(btrim(p.phone), ''), nullif(btrim(u.phone), '')),
           nullif(btrim(u.email), ''), p.language, p.created_at
    from public.profiles as p
    join auth.users as u on u.id = p.id
    where p.id = p_profile_id and p.role in ('client', 'advocate');
end;
$$;

revoke all on function public.admin_directory_profile(uuid) from public, anon, authenticated;
grant execute on function public.admin_directory_profile(uuid) to authenticated;
