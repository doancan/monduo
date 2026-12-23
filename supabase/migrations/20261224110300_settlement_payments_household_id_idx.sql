create index concurrently if not exists settlement_payments_household_id_idx
    on public.settlement_payments (household_id, paid_on);
