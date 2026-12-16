-- Run as the deployment DB owner after migrations. Named jobs upsert.
select cron.schedule(
    'expire_drafts', '0 * * * *', 'select public.expire_drafts()'
);
