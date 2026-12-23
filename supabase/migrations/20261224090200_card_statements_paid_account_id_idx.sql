create index concurrently if not exists card_statements_paid_account_id_idx
    on public.card_statements (household_id, paid_account_id)
    where paid_account_id is not null;
