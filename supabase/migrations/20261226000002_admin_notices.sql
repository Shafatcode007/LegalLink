create table public.admin_notices (
    id uuid primary key,
    author_id uuid not null references public.profiles (id),
    audience text not null check (audience in ('individual', 'clients', 'advocates')),
    title text not null check (char_length(btrim(title)) between 1 and 120),
    body text not null check (char_length(btrim(body)) between 1 and 2000),
    created_at timestamptz not null default now()
);
alter table public.admin_notices enable row level security;

create table public.admin_notice_recipients (
    notice_id uuid not null references public.admin_notices (id),
    user_id uuid not null references public.profiles (id),
    primary key (notice_id, user_id)
);
alter table public.admin_notice_recipients enable row level security;

create index admin_notice_recipients_user_idx
    on public.admin_notice_recipients (user_id, notice_id);
create index admin_notices_created_idx on public.admin_notices (created_at desc, id);

revoke all on public.admin_notices, public.admin_notice_recipients
    from public, anon, authenticated;
grant select, insert on public.admin_notices, public.admin_notice_recipients to authenticated;

create policy admin_notice_read on public.admin_notices for select to authenticated
using (public.is_admin() or exists (
    select 1 from public.admin_notice_recipients as r
    where r.notice_id = id and r.user_id = (select auth.uid())
));
create policy admin_notice_send on public.admin_notices for insert to authenticated
with check (public.is_admin() and author_id = (select auth.uid()));

create policy admin_notice_recipient_read on public.admin_notice_recipients for select to authenticated
using (user_id = (select auth.uid()) or public.is_admin());
create policy admin_notice_recipient_send on public.admin_notice_recipients for insert to authenticated
with check (public.is_admin());

create function public.send_admin_notice(
    p_request_id uuid,
    p_audience text,
    p_recipient uuid,
    p_title text,
    p_body text,
    p_expected_count integer
)
returns integer
language plpgsql
security invoker
set search_path = public, extensions
as $$
declare
    v_count integer;
    v_existing public.admin_notices;
begin
    if not public.is_admin() then
        raise exception 'admin_required' using errcode = '42501';
    end if;
    if p_audience is null or p_audience not in ('individual', 'clients', 'advocates')
       or (p_audience = 'individual') <> (p_recipient is not null)
       or p_expected_count is null or p_expected_count < 1 then
        raise exception 'invalid_audience';
    end if;

    insert into public.admin_notices (id, author_id, audience, title, body)
    values (p_request_id, auth.uid(), p_audience, btrim(p_title), btrim(p_body))
    on conflict (id) do nothing;
    if not found then
        select * into strict v_existing from public.admin_notices where id = p_request_id;
        if v_existing.author_id <> auth.uid() or v_existing.audience <> p_audience
           or v_existing.title is distinct from btrim(p_title)
           or v_existing.body is distinct from btrim(p_body)
           or (p_recipient is not null and not exists (
               select 1 from public.admin_notice_recipients
               where notice_id = p_request_id and user_id = p_recipient
           )) then
            raise exception 'notice_request_conflict';
        end if;
        return (select count(*) from public.admin_notice_recipients where notice_id = p_request_id);
    end if;

    insert into public.admin_notice_recipients (notice_id, user_id)
    select p_request_id, p.id from public.profiles as p
    where (p_audience = 'individual' and p.id = p_recipient and p.role in ('client', 'advocate'))
       or (p_audience = 'clients' and p.role = 'client')
       or (p_audience = 'advocates' and p.role = 'advocate');
    get diagnostics v_count = row_count;
    if v_count = 0 or v_count <> p_expected_count then
        raise exception 'notice_audience_changed';
    end if;
    return v_count;
end;
$$;

revoke execute on function public.send_admin_notice(uuid, text, uuid, text, text, integer)
from public, anon;
grant execute on function public.send_admin_notice(uuid, text, uuid, text, text, integer)
to authenticated;
