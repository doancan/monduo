create index concurrently if not exists expenses_subscription_id_idx
    on public.expenses (household_id, subscription_id)
    where subscription_id is not null;
