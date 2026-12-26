create table public.case_messages (
    id bigint generated always as identity primary key,
    case_id uuid not null references public.cases (id),
    client_id uuid not null references public.profiles (id),
    advocate_id uuid not null references public.profiles (id),
    sender_id uuid not null references public.profiles (id),
    request_id uuid not null,
    body text not null check (char_length(body) between 1 and 2000 and body ~ '[^[:space:]]'),
    created_at timestamptz not null default now(),
    check (client_id <> advocate_id and sender_id in (client_id, advocate_id)),
    unique (case_id, sender_id, request_id)
);
alter table public.case_messages enable row level security;

create index case_messages_thread_idx
    on public.case_messages (case_id, client_id, advocate_id, id desc);

revoke all on public.case_messages from public, anon, authenticated;
grant select on public.case_messages to authenticated;
grant insert (case_id, client_id, advocate_id, sender_id, request_id, body)
    on public.case_messages to authenticated;

create policy case_messages_participants_read on public.case_messages
for select to authenticated using (
    (select auth.uid()) in (client_id, advocate_id)
    and exists (
        select 1 from public.cases as c
        where c.id = case_messages.case_id
          and c.client_id = case_messages.client_id
          and c.advocate_id = case_messages.advocate_id
    )
);

create policy case_messages_participants_send on public.case_messages
for insert to authenticated with check (
    sender_id = (select auth.uid())
    and (select auth.uid()) in (client_id, advocate_id)
    and exists (
        select 1 from public.cases as c
        where c.id = case_messages.case_id
          and c.client_id = case_messages.client_id
          and c.advocate_id = case_messages.advocate_id
          and c.state in ('created', 'active')
    )
);

-- A PostgREST computed field for the advocate dashboard. Re-read the
-- case by id so a fabricated composite argument can't grant access.
create function public.assigned_client_name(public.cases)
returns text
language sql stable security definer
set search_path = public, extensions
as $$
    select p.full_name
    from public.cases as c
    join public.profiles as p on p.id = c.client_id
    where c.id = ($1).id and c.advocate_id = (select auth.uid());
$$;

revoke execute on function public.assigned_client_name(public.cases)
    from public, anon, authenticated;
grant execute on function public.assigned_client_name(public.cases)
    to authenticated;
