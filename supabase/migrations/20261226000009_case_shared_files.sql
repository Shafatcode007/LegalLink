-- Shared files belong to the current client and advocate pairing.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
    'case-shared-files', 'case-shared-files', false, 10485760,
    array['application/pdf', 'image/png', 'image/jpeg', 'image/webp',
          'application/vnd.openxmlformats-officedocument.wordprocessingml.document']
);

create policy case_shared_files_read on storage.objects
for select to authenticated using (
    bucket_id = 'case-shared-files'
    and cardinality(storage.foldername(name)) = 3
    and exists (
        select 1 from public.cases as c
        where c.id::text = (storage.foldername(name))[1]
          and c.client_id::text = (storage.foldername(name))[2]
          and c.advocate_id::text = (storage.foldername(name))[3]
          and (select auth.uid()) in (c.client_id, c.advocate_id)
    )
);

create policy case_shared_files_send on storage.objects
for insert to authenticated with check (
    bucket_id = 'case-shared-files'
    and cardinality(storage.foldername(name)) = 3
    and split_part(storage.filename(name), '.', 2) = (select auth.uid())::text
    and exists (
        select 1 from public.cases as c
        where c.id::text = (storage.foldername(name))[1]
          and c.client_id::text = (storage.foldername(name))[2]
          and c.advocate_id::text = (storage.foldername(name))[3]
          and (select auth.uid()) in (c.client_id, c.advocate_id)
          and c.state in ('created', 'active')
    )
);
