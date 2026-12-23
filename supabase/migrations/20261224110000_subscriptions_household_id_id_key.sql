-- The target of the composite foreign key from expenses: a payment and its bill share a household.
create unique index concurrently if not exists subscriptions_household_id_id_key
    on public.subscriptions (household_id, id);
