create index concurrently if not exists expenses_account_id_idx
    on public.expenses (household_id, account_id)
    where account_id is not null;
