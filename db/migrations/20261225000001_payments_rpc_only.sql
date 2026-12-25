-- Only record_payment should create payments for API clients. Its definer
-- writes the receipt, invoice totals and audit entry in one transaction.
revoke insert on table public.payments from public, anon, authenticated;
