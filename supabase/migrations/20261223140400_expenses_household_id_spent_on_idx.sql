create index concurrently if not exists expenses_household_id_spent_on_idx
    on public.expenses (household_id, spent_on);
