-- Bills that come once a year, e.g. insurance or vehicle tax. Null: every month, as before.
alter table public.subscriptions
    add column month smallint
        constraint subscriptions_month_range check (month between 1 and 12);
