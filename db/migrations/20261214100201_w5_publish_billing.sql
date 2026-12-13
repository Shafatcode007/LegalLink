-- A profile edit must never grant the caller admin override rights.
revoke update on profiles from authenticated;
grant update (
    full_name, language, avatar_url, fcm_token, fcm_updated_at
) on profiles to authenticated;

create or replace function publish_ai_summary(
    p_summary_id uuid,
    p_pin text,
    p_final_bn text
) returns ai_summaries
language plpgsql security definer
set search_path = public, extensions as $$
declare
  v_summary ai_summaries;
  v_advocate advocates;
  v_pin_valid boolean;
  failures integer;
begin
  perform set_config('app.internal_write', '1', true);

  select * into v_summary from ai_summaries where id = p_summary_id for update;
  if not found then
    raise exception 'summary_not_found';
  end if;
  if v_summary.state <> 'draft' then
    raise exception 'not_draft';
  end if;
  if least(v_summary.expires_at, v_summary.created_at + interval '7 days') <= now() then
    raise exception 'draft_expired';
  end if;
  if p_final_bn is null or btrim(p_final_bn) = '' then
    raise exception 'final_required';
  end if;

  -- F-4: Verify the authenticated user is the advocate for this case
  if not exists (
    select 1 from cases c
    where c.id = v_summary.case_id
      and c.advocate_id = auth.uid()
  ) then
    raise exception 'not_case_advocate';
  end if;

  select * into v_advocate from advocates where profile_id = auth.uid() for update;
  if not found then
    raise exception 'not_case_advocate';
  end if;
  if v_advocate.pin_hash is null then
    raise exception 'pin_not_set';
  end if;
  if v_advocate.pin_locked_until is not null
     and v_advocate.pin_locked_until > now() then
    raise exception 'pin_locked';
  end if;

  v_pin_valid := (p_pin ~ '^[0-9]{4}$' and crypt(p_pin, v_advocate.pin_hash) = v_advocate.pin_hash);
  if v_pin_valid is not true then
    -- The advocate lock serializes attempts. Audit IDs order attempts even
    -- when multiple calls share the same transaction timestamp.
    insert into audit_logs(actor_id,actor_role,action,entity,entity_id)
      values(auth.uid(),'advocate','summary.pin_failed','ai_summaries',p_summary_id);
    select count(*) into failures from audit_logs
      where actor_id = auth.uid() and action = 'summary.pin_failed'
        and created_at > now() - interval '30 minutes'
        and id > coalesce((select max(id) from audit_logs
          where actor_id = auth.uid() and action = 'summary.publish'),0);
    update advocates set pin_fail_count = failures,
        pin_locked_until = case when failures >= 5 then now() + interval '30 minutes' end
      where profile_id = auth.uid();
    perform set_config('app.internal_write','0',true);
    return null;
  end if;

  update advocates
     set pin_fail_count = 0,
         pin_locked_until = null
   where profile_id = auth.uid();

  update ai_summaries
     set state = 'published',
         final_bn = coalesce(p_final_bn, draft_bn),
         approved_by = auth.uid(),
         published_by = 'advocate',
         updated_at = now()
   where id = p_summary_id
   returning * into v_summary;

  insert into audit_logs (actor_id, actor_role, action, entity, entity_id, metadata)
  values (auth.uid(), 'advocate', 'summary.publish', 'ai_summaries', p_summary_id, '{}'::jsonb);

  insert into notifications (user_id, kind, title_bn, body_bn, payload, dedupe_key, channel)
  select c.client_id, 'summary.published',
         'নতুন আইনি বিজ্ঞপ্তি প্রকাশিত হয়েছে',
         'আপনার আইনজীবী আপনার মামলার শুনানির একটি সহজ বাংলা সারাংশ প্রকাশ করেছেন।',
         jsonb_build_object('case_id', v_summary.case_id, 'summary_id', p_summary_id),
         'summary:' || p_summary_id, 'push'
    from cases c
   where c.id = v_summary.case_id
   on conflict (dedupe_key) do nothing;

  perform set_config('app.internal_write','0',true);
  return v_summary;
end;
$$;

create or replace function admin_force_publish(
    p_summary_id uuid,
    p_reason text
) returns ai_summaries
language plpgsql security definer
set search_path = public, extensions as $$
declare
  v_summary ai_summaries;
begin
  perform set_config('app.internal_write', '1', true);

  if not (select is_admin()) then
    raise exception 'not_admin';
  end if;
  if p_reason is null or btrim(p_reason) = '' then
    raise exception 'reason_required';
  end if;

  select * into v_summary from ai_summaries where id = p_summary_id for update;
  if not found then
    raise exception 'summary_not_found';
  end if;
  if v_summary.state <> 'draft' then
    raise exception 'not_draft';
  end if;

  update ai_summaries
     set state = 'published',
         final_bn = coalesce(draft_bn, ''),
         approved_by = auth.uid(),
         published_by = 'admin_override',
         override_reason = p_reason,
         updated_at = now()
   where id = p_summary_id
   returning * into v_summary;

  insert into audit_logs(actor_id, actor_role, action, entity, entity_id, metadata)
  values (auth.uid(), 'admin', 'admin.override',
          'ai_summaries', p_summary_id,
          jsonb_build_object('reason', p_reason));

  insert into notifications (user_id, kind, title_bn, body_bn, payload, dedupe_key, channel)
  select c.client_id, 'summary.published',
         'আইনি বিজ্ঞপ্তি প্রশাসন দ্বারা প্রকাশিত',
         'আপনার মামলার এআই সারাংশ প্রশাসন দ্বারা প্রকাশিত হয়েছে।',
         jsonb_build_object('case_id', v_summary.case_id, 'summary_id', p_summary_id, 'reason', p_reason),
         'summary:' || p_summary_id, 'push'
    from cases c
   where c.id = v_summary.case_id
   on conflict (dedupe_key) do nothing;

  perform set_config('app.internal_write','0',true);
  return v_summary;
end;
$$;

create or replace function expire_drafts() returns void
language sql security definer set search_path = public, extensions as $$
  with expired as (
    update ai_summaries set state = 'archived', archived_at = now()
    where state = 'draft' and least(expires_at, created_at + interval '7 days') <= now()
    returning id, case_id
  )
  insert into notifications(user_id,kind,title_bn,body_bn,dedupe_key)
  select c.advocate_id,'summary.draft_expired','সারাংশ প্রকাশের সময় শেষ',
    'একটি খসড়া সারাংশের মেয়াদ শেষ হয়েছে। নতুন সারাংশ তৈরি করুন।','draft_expired:' || e.id
  from expired e join cases c on c.id = e.case_id where c.advocate_id is not null
  on conflict (dedupe_key) do nothing;
$$;
revoke execute on function expire_drafts() from public, anon, authenticated;
revoke execute on function publish_ai_summary(uuid, text, text),
admin_force_publish(uuid, text) from public,
anon;
grant execute on function publish_ai_summary(uuid, text, text),
admin_force_publish(uuid, text) to authenticated;

-- Initialize per-advocate counters from existing Dhaka calendar years.
create table invoice_counters (
    advocate_id uuid references profiles (id),
    invoice_year integer,
    last_no bigint not null,
    primary key (advocate_id, invoice_year)
);
alter table invoice_counters enable row level security;
revoke all on invoice_counters from public, anon, authenticated;
alter table invoices add constraint invoices_per_advocate unique (
    advocate_id, invoice_no
);
alter table invoices drop constraint invoices_invoice_no_key;
insert into invoice_counters (advocate_id, invoice_year, last_no)
select
    advocate_id,
    substring(invoice_no, 5, 4)::integer as invoice_year,
    max(substring(invoice_no, 10)::bigint) as last_no
from invoices
where invoice_no ~ '^INV-[0-9]{4}-[0-9]+$'
group by 1, 2;

create or replace function next_invoice_no(p_advocate uuid) returns text
language plpgsql security definer set search_path = public, extensions as $$
declare
  y integer := extract(year from now() at time zone 'Asia/Dhaka');
  seq text;
begin
  if auth.uid() is distinct from p_advocate or not exists (
    select 1 from advocates where profile_id = p_advocate
  ) then raise exception 'not_case_advocate'; end if;
  insert into invoice_counters values(p_advocate,y,1)
    on conflict (advocate_id,invoice_year) do update set last_no = invoice_counters.last_no + 1
    returning last_no::text into seq;
  return 'INV-' || y || '-' || lpad(seq,greatest(4,length(seq)),'0');
end $$;

-- Retain the existing case-checked create_invoice RPC and limit direct edits.
revoke insert,
delete,
update on invoices,
invoice_items,
payments from authenticated,
anon;
grant update (due_date, pdf_url) on invoices to authenticated;
grant update (dispute_note) on payments to authenticated;

create function record_payment(
    p_invoice_id uuid, p_amount_bdt numeric,
    p_method payment_method, p_txn_id text default null,
    p_expected_version integer default null
)
returns payments language plpgsql security definer set search_path = public,
extensions as $$
declare
  inv invoices;
  receipt payments;
begin
  select i.* into inv from invoices i join cases c on i.case_id = c.id
    where i.id = p_invoice_id and i.advocate_id = auth.uid()
      and c.advocate_id = auth.uid() and i.client_id = c.client_id for update of i;
  if not found then raise exception 'not_case_advocate'; end if;
  if p_expected_version is not null and inv.version <> p_expected_version then
    raise exception 'sync_conflict';
  end if;
  if inv.state in ('paid','void') or p_amount_bdt is null or p_amount_bdt <= 0
     or round(p_amount_bdt,2) <> p_amount_bdt or inv.paid_bdt + p_amount_bdt > inv.total_bdt
  then raise exception 'invalid_payment'; end if;
  insert into payments(invoice_id,amount_bdt,method,txn_id,recorded_by,verified)
    values(inv.id,p_amount_bdt,p_method,p_txn_id,auth.uid(),true) returning * into receipt;
  update invoices set paid_bdt = paid_bdt + p_amount_bdt, version = version + 1,
    state = case when paid_bdt + p_amount_bdt = total_bdt then 'paid'::invoice_state
      else 'partially_paid'::invoice_state end where id = inv.id;
  insert into audit_logs(actor_id,actor_role,action,entity,entity_id)
    values(auth.uid(),'advocate','payment.record','payments',receipt.id);
  return receipt;
end $$;
revoke execute on function next_invoice_no(uuid),
record_payment(uuid, numeric, payment_method, text, integer)
from public, anon;
grant execute on function next_invoice_no(uuid),
record_payment(uuid, numeric, payment_method, text, integer)
to authenticated;


grant update (state) on invoices to authenticated;
create function guard_invoice_state() returns trigger
language plpgsql set search_path = public, extensions as $$
begin
  if current_user = 'authenticated' and not (old.state = 'draft' and new.state = 'sent') then
    raise exception 'invalid_invoice_transition';
  end if;
  return new;
end $$;
create trigger invoice_state_transition before update of state on invoices
for each row execute function guard_invoice_state();


-- Limit the broad legacy admin read policy to the current case parties.
create policy current_invoice_party on invoices as restrictive for select
to authenticated using (
    exists (
        select 1 from cases as c
        where
            c.id = invoices.case_id
            and c.client_id = invoices.client_id
            and c.advocate_id = invoices.advocate_id
            and auth.uid() in (c.client_id, c.advocate_id)
    )
);
create policy current_item_party on invoice_items as restrictive for select
to authenticated using (
    exists (
        select 1 from invoices as i
        where i.id = invoice_items.invoice_id
    )
);
create policy current_payment_party on payments as restrictive for select
to authenticated using (
    exists (
        select 1 from invoices as i
        where i.id = payments.invoice_id
    )
);
