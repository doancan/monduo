-- Accounts, transfers between them, and where a payment came from (ADR-0013).
-- The balance is computed and never stored: what was entered on opened_on, and every movement
-- recorded for that day or later. Two members adding something at once both count.

create table public.accounts (
    id uuid primary key,
    household_id uuid not null references public.households (id) on delete cascade,
    name text not null
        constraint accounts_name_length check (
            name = btrim(name) and char_length(name) between 1 and 40
        ),
    kind text not null
        constraint accounts_kind_allowed check (kind in ('bank', 'cash', 'savings')),
    -- The balance before the movements of opened_on. Overdrawn accounts are below zero.
    opening_kurus bigint not null,
    opened_on date not null,
    visibility text not null default 'household'
        constraint accounts_visibility_allowed check (visibility in ('household', 'personal')),
    owner_id uuid default auth.uid(),
    created_at timestamptz not null default now(),
    unique (household_id, id),
    foreign key (household_id, owner_id)
        references public.household_members (household_id, user_id) on delete set null (owner_id)
);

-- A missing side means that account was deleted: the other one keeps its balance.
create table public.account_transfers (
    id uuid primary key,
    household_id uuid not null references public.households (id) on delete cascade,
    from_account_id uuid,
    to_account_id uuid,
    amount_kurus bigint not null
        constraint account_transfers_amount_positive check (amount_kurus > 0),
    moved_on date not null,
    created_at timestamptz not null default now(),
    constraint account_transfers_two_accounts check (from_account_id <> to_account_id),
    foreign key (household_id, from_account_id)
        references public.accounts (household_id, id) on delete set null (from_account_id),
    foreign key (household_id, to_account_id)
        references public.accounts (household_id, id) on delete set null (to_account_id)
);

create index account_transfers_from_idx on public.account_transfers (household_id, from_account_id);
create index account_transfers_to_idx on public.account_transfers (household_id, to_account_id);

-- Null means the payment did not come out of an account: by card, or not said.
alter table public.expenses
    add column account_id uuid,
    add foreign key (household_id, account_id)
        references public.accounts (household_id, id) on delete set null (account_id);
alter table public.card_statements
    add column paid_account_id uuid,
    add foreign key (household_id, paid_account_id)
        references public.accounts (household_id, id) on delete set null (paid_account_id);

-- ---------------------------------------------------------------------------------------------
-- Access
-- ---------------------------------------------------------------------------------------------
alter table public.accounts enable row level security;
alter table public.account_transfers enable row level security;
revoke all on table public.accounts, public.account_transfers from anon, authenticated;

grant select, delete on table public.accounts, public.account_transfers to authenticated;
grant insert (id, household_id, name, kind, opening_kurus, opened_on, visibility),
    update (id, household_id, name, kind, opening_kurus, opened_on, visibility)
    on table public.accounts to authenticated;
grant insert (id, household_id, from_account_id, to_account_id, amount_kurus, moved_on),
    update (id, household_id, from_account_id, to_account_id, amount_kurus, moved_on)
    on table public.account_transfers to authenticated;
grant insert (account_id), update (account_id) on table public.expenses to authenticated;

create policy accounts_visible_member on public.accounts
    for all to authenticated
    using (
        household_id in (select private.my_household_ids())
        and (visibility <> 'personal' or owner_id = (select auth.uid()))
    )
    with check (
        household_id in (select private.my_household_ids())
        and (visibility <> 'personal' or owner_id = (select auth.uid()))
    );

-- Money moved to somebody's personal account also left a shared one, so either side is enough to
-- see it. The accounts read here are the ones the caller can see.
create policy account_transfers_visible_member on public.account_transfers
    for all to authenticated
    using (
        household_id in (select private.my_household_ids())
        and (
            from_account_id in (select a.id from public.accounts a)
            or to_account_id in (select a.id from public.accounts a)
        )
    )
    with check (
        household_id in (select private.my_household_ids())
        and (
            from_account_id in (select a.id from public.accounts a)
            or to_account_id in (select a.id from public.accounts a)
        )
    );

-- ---------------------------------------------------------------------------------------------
-- Balances
-- ---------------------------------------------------------------------------------------------
-- Security definer: a shared account also pays for things only their owner may see. The others
-- learn the balance, never the record.
create function private.account_balances(home uuid)
returns table (account_id uuid, balance_kurus bigint)
language sql
stable
security definer
set search_path = ''
as $$
    select a.id, (
        a.opening_kurus
        - coalesce((
            select sum(e.amount_kurus) from public.expenses e
            where e.household_id = home and e.account_id = a.id and e.spent_on >= a.opened_on), 0)
        - coalesce((
            select sum(s.amount_kurus) from public.card_statements s
            where s.household_id = home and s.paid_account_id = a.id
              and s.paid_on >= a.opened_on), 0)
        - coalesce((
            select sum(t.amount_kurus) from public.account_transfers t
            where t.household_id = home and t.from_account_id = a.id
              and t.moved_on >= a.opened_on), 0)
        + coalesce((
            select sum(t.amount_kurus) from public.account_transfers t
            where t.household_id = home and t.to_account_id = a.id
              and t.moved_on >= a.opened_on), 0)
    )::bigint
    from public.accounts a
    where a.household_id = home
      and home in (select private.my_household_ids())
      and (a.visibility <> 'personal' or a.owner_id = (select auth.uid()));
$$;

revoke all on function private.account_balances(uuid) from public;
grant execute on function private.account_balances(uuid) to authenticated;

-- What version 1.0 knows as "money in the accounts": everything shared that can be spent.
create function private.spendable_kurus(home uuid)
returns bigint
language sql
stable
security definer
set search_path = ''
as $$
    select sum(b.balance_kurus)::bigint
    from private.account_balances(home) b
    join public.accounts a on a.id = b.account_id
    where a.visibility = 'household' and a.kind <> 'savings';
$$;

revoke all on function private.spendable_kurus(uuid) from public;
grant execute on function private.spendable_kurus(uuid) to authenticated;

-- Version 1.0 writes the total. The difference goes to the oldest shared account, so a bill paid
-- on an old phone lowers the balance once for everybody.
create function private.apply_written_cash()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
    total bigint := private.spendable_kurus(new.household_id);
begin
    if total is null then
        if new.cash_kurus <> 0 then
            insert into public.accounts (id, household_id, name, kind, opening_kurus, opened_on)
            values (gen_random_uuid(), new.household_id, 'Ortak hesap', 'bank', new.cash_kurus,
                current_date);
        end if;
    elsif new.cash_kurus <> total then
        update public.accounts a
        set opening_kurus = a.opening_kurus + new.cash_kurus - total
        where a.id = (
            select o.id from public.accounts o
            where o.household_id = new.household_id
              and o.visibility = 'household' and o.kind <> 'savings'
            order by o.created_at, o.id
            limit 1);
    end if;
    return null;
end;
$$;

revoke all on function private.apply_written_cash() from public;

-- Only an update: an upsert that changes another setting proposes a row with the default cash.
create trigger budget_settings_apply_written_cash
    after update of cash_kurus on public.budget_settings
    for each row execute function private.apply_written_cash();

insert into public.accounts (id, household_id, name, kind, opening_kurus, opened_on, owner_id)
select gen_random_uuid(), s.household_id, 'Ortak hesap', 'bank', s.cash_kurus, current_date, null
from public.budget_settings s
where s.cash_kurus <> 0;

-- Leaving takes the personal records along. What they took out of a shared account stays gone.
create or replace function private.remove_personal_records()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
    update public.accounts a
    set opening_kurus = a.opening_kurus - gone.amount
    from (
        select e.account_id, sum(e.amount_kurus) as amount
        from public.expenses e
        join public.accounts x on x.id = e.account_id and e.spent_on >= x.opened_on
        where e.household_id = old.household_id
          and e.owner_id = old.user_id
          and e.visibility = 'personal'
        group by e.account_id
    ) gone
    where a.id = gone.account_id and a.visibility = 'household';
    delete from public.expenses e
    where e.household_id = old.household_id
      and e.owner_id = old.user_id
      and e.visibility = 'personal';
    delete from public.installment_plans p
    where p.household_id = old.household_id
      and p.owner_id = old.user_id
      and p.visibility = 'personal';
    delete from public.accounts a
    where a.household_id = old.household_id
      and a.owner_id = old.user_id
      and a.visibility = 'personal';
    return old;
end;
$$;

-- ---------------------------------------------------------------------------------------------
-- The snapshot gains accounts and transfers; everything version 1.0 reads stays.
-- ---------------------------------------------------------------------------------------------
create or replace function public.household_snapshot()
returns jsonb
language sql
stable
security invoker
set search_path = ''
as $$
    select jsonb_build_object(
        'me', (select auth.uid()),
        'household', to_jsonb(h),
        'members', (
            select coalesce(jsonb_agg(to_jsonb(m) order by m.joined_at, m.user_id), '[]')
            from public.household_members m where m.household_id = h.id),
        'shopping', (
            select coalesce(jsonb_agg(to_jsonb(i) order by i.created_at, i.id), '[]')
            from public.shopping_items i where i.household_id = h.id),
        'stock', (
            select coalesce(jsonb_agg(to_jsonb(s) order by s.name, s.id), '[]')
            from public.stock_items s where s.household_id = h.id),
        'belongings', (
            select coalesce(jsonb_agg(to_jsonb(b) order by b.name, b.id), '[]')
            from public.belongings b where b.household_id = h.id),
        'settings', (
            select to_jsonb(s) || jsonb_build_object(
                'cash_kurus', coalesce(private.spendable_kurus(h.id), 0))
            from public.budget_settings s where s.household_id = h.id),
        'accounts', (
            select coalesce(jsonb_agg(
                to_jsonb(a) || jsonb_build_object('balance_kurus', b.balance_kurus)
                order by a.created_at, a.id), '[]')
            from public.accounts a
            join private.account_balances(h.id) b on b.account_id = a.id
            where a.household_id = h.id),
        'transfers', (
            select coalesce(jsonb_agg(to_jsonb(t) order by t.moved_on desc, t.created_at desc), '[]')
            from public.account_transfers t
            where t.household_id = h.id and t.moved_on >= current_date - 400),
        'categories', (
            select coalesce(jsonb_agg(to_jsonb(c) order by c.created_at, c.name), '[]')
            from public.budget_categories c where c.household_id = h.id),
        'expenses', (
            select coalesce(jsonb_agg(to_jsonb(e) order by e.spent_on desc, e.created_at desc), '[]')
            from public.expenses e
            where e.household_id = h.id and e.spent_on >= current_date - 400),
        'installments', (
            select coalesce(jsonb_agg(to_jsonb(p) order by p.started_on desc, p.id), '[]')
            from public.installment_plans p where p.household_id = h.id),
        'subscriptions', (
            select coalesce(jsonb_agg(to_jsonb(s) order by s.day, s.name), '[]')
            from public.subscriptions s where s.household_id = h.id),
        'statements', (
            select coalesce(jsonb_agg(to_jsonb(s) order by s.due_on, s.id), '[]')
            from public.card_statements s where s.household_id = h.id and s.paid_on is null),
        'goals', (
            select coalesce(jsonb_agg(to_jsonb(g) order by g.deadline, g.id), '[]')
            from public.savings_goals g where g.household_id = h.id),
        'incomes', (
            select coalesce(jsonb_agg(to_jsonb(i) order by i.day, i.id), '[]')
            from public.incomes i where i.household_id = h.id)
    )
    from public.households h
    order by h.created_at
    limit 1;
$$;
