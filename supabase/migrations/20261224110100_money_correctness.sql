-- Money correctness (ADR-0014): bills linked to their payments, settlement between members, what a
-- phone cannot see of an account today, and accounts only their viewers can charge.

-- ---------------------------------------------------------------------------------------------
-- A payment of a bill remembers the bill, so that deleting it opens the bill again.
-- ---------------------------------------------------------------------------------------------
alter table public.expenses
    add column subscription_id uuid,
    add foreign key (household_id, subscription_id)
        references public.subscriptions (household_id, id) on delete set null (subscription_id);
grant insert (subscription_id), update (subscription_id) on table public.expenses to authenticated;

-- ---------------------------------------------------------------------------------------------
-- What decides later who owes whom is fixed when an expense is recorded: whether it was household
-- money, which is nobody's debt, and when it was recorded. Both survive an account that is deleted or
-- changes hands, a deletion that is taken back, and a restored backup.
-- ---------------------------------------------------------------------------------------------
alter table public.expenses add column from_shared_money boolean not null default false;

update public.expenses e set from_shared_money = true
from public.accounts a
where a.id = e.account_id and a.visibility = 'household';

-- Without a default a missing mark arrives as null, and the trigger below fills it in.
alter table public.expenses alter column from_shared_money drop default;
grant insert (from_shared_money, created_at), update (from_shared_money, created_at)
    on table public.expenses to authenticated;

create function private.keep_expense_origin()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
declare
    -- Null for an account the writer cannot see: somebody else's personal one.
    is_shared constant boolean := (
        select a.visibility = 'household' from public.accounts a where a.id = new.account_id);
begin
    if tg_op = 'INSERT' then
        new.created_at := least(coalesce(new.created_at, now()), now());
        -- The app knows the account as it was when the money was spent.
        new.from_shared_money := coalesce(new.from_shared_money, is_shared, false);
        return new;
    end if;

    -- Assigned, not left alone: an upsert has already passed through the insert above.
    new.created_at := old.created_at;
    if new.account_id is not distinct from old.account_id then
        new.from_shared_money := old.from_shared_money;
    elsif new.account_id is not null then
        new.from_shared_money := coalesce(is_shared, new.from_shared_money, false);
    else
        -- Taken off by a member; when the account itself is gone, it is no longer found.
        new.from_shared_money := old.from_shared_money
            and not exists (select 1 from public.accounts a where a.id = old.account_id);
    end if;
    return new;
end;
$$;

revoke all on function private.keep_expense_origin() from public;

create trigger expenses_keep_origin
    before insert or update on public.expenses
    for each row execute function private.keep_expense_origin();

-- ---------------------------------------------------------------------------------------------
-- Money one member paid another to even out shared spending. Not spending.
-- ---------------------------------------------------------------------------------------------
create table public.settlement_payments (
    id uuid primary key,
    household_id uuid not null references public.households (id) on delete cascade,
    -- Null once that member has left.
    from_member uuid,
    to_member uuid,
    amount_kurus bigint not null
        constraint settlement_payments_amount_positive check (amount_kurus > 0),
    paid_on date not null,
    created_at timestamptz not null default now(),
    constraint settlement_payments_two_members check (from_member <> to_member),
    foreign key (household_id, from_member)
        references public.household_members (household_id, user_id) on delete set null (from_member),
    foreign key (household_id, to_member)
        references public.household_members (household_id, user_id) on delete set null (to_member)
);

alter table public.settlement_payments enable row level security;
revoke all on table public.settlement_payments from anon, authenticated;
grant select, delete on table public.settlement_payments to authenticated;
grant insert (id, household_id, from_member, to_member, amount_kurus, paid_on),
    update (id, household_id, from_member, to_member, amount_kurus, paid_on)
    on table public.settlement_payments to authenticated;

create policy settlement_payments_member on public.settlement_payments
    for all to authenticated
    using (household_id in (select private.my_household_ids()))
    with check (
        household_id in (select private.my_household_ids())
        and from_member is not null and to_member is not null
    );

-- ---------------------------------------------------------------------------------------------
-- Foreign keys bypass row level security: without this a member could charge an account they
-- cannot see. A link that is already stored may stay. 23503, so that the app's fallback saves the
-- record without the account.
-- ---------------------------------------------------------------------------------------------
create function private.check_visible_account()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
declare
    link text;
    wanted uuid;
    kept boolean;
begin
    foreach link in array tg_argv loop
        wanted := (to_jsonb(new) ->> link)::uuid;
        continue when wanted is null
            or exists (select 1 from public.accounts a where a.id = wanted);
        -- An upsert proposes an insert first, so the stored row is looked up by id.
        execute format('select exists (select 1 from public.%I t where t.id = $1 and t.%I = $2)',
            tg_table_name, link) into kept using new.id, wanted;
        if not kept then
            raise exception 'unknown account' using errcode = '23503';
        end if;
    end loop;
    return new;
end;
$$;

revoke all on function private.check_visible_account() from public;

create trigger expenses_visible_account
    before insert or update on public.expenses
    for each row execute function private.check_visible_account('account_id');
create trigger card_statements_visible_account
    before insert or update on public.card_statements
    for each row execute function private.check_visible_account('paid_account_id');
create trigger account_transfers_visible_account
    before insert or update on public.account_transfers
    for each row execute function private.check_visible_account('from_account_id', 'to_account_id');

-- ---------------------------------------------------------------------------------------------
-- One definition of what moves a balance, for the balance itself and for today's part of it.
-- ---------------------------------------------------------------------------------------------
create function private.account_movements(home uuid)
returns table (account_id uuid, moved_on date, kurus bigint)
language sql
stable
security definer
set search_path = ''
as $$
    select e.account_id, e.spent_on, -e.amount_kurus
    from public.expenses e
    where e.household_id = home and e.account_id is not null
    union all
    select s.paid_account_id, s.paid_on, -s.amount_kurus
    from public.card_statements s
    where s.household_id = home and s.paid_account_id is not null and s.paid_on is not null
    union all
    select t.from_account_id, t.moved_on, -t.amount_kurus
    from public.account_transfers t
    where t.household_id = home and t.from_account_id is not null
    union all
    select t.to_account_id, t.moved_on, t.amount_kurus
    from public.account_transfers t
    where t.household_id = home and t.to_account_id is not null;
$$;

-- Only the security definer functions below read it.
revoke all on function private.account_movements(uuid) from public;

create or replace function private.account_balances(home uuid)
returns table (account_id uuid, balance_kurus bigint)
language sql
stable
security definer
set search_path = ''
as $$
    select a.id, (a.opening_kurus + coalesce(sum(m.kurus), 0))::bigint
    from public.accounts a
    left join private.account_movements(home) m
        on m.account_id = a.id and m.moved_on >= a.opened_on
    where a.household_id = home
      and home in (select private.my_household_ids())
      and (a.visibility <> 'personal' or a.owner_id = (select auth.uid()))
    group by a.id;
$$;

-- What the server counted per day lately. A phone cannot see every record behind it, and needs it
-- to correct a balance. Yesterday is included because the phone's today may still be that here.
create function private.account_recent_days(home uuid)
returns table (account_id uuid, counted_days jsonb)
language sql
stable
security definer
set search_path = ''
as $$
    select d.account_id,
        jsonb_agg(jsonb_build_object('day', d.moved_on, 'kurus', d.kurus) order by d.moved_on)
    from (
        select a.id as account_id, m.moved_on, sum(m.kurus)::bigint as kurus
        from public.accounts a
        join private.account_movements(home) m
            on m.account_id = a.id and m.moved_on >= a.opened_on
        where a.household_id = home
          and m.moved_on >= current_date - 1
          and home in (select private.my_household_ids())
          and (a.visibility <> 'personal' or a.owner_id = (select auth.uid()))
        group by a.id, m.moved_on
    ) d
    group by d.account_id;
$$;

revoke all on function private.account_recent_days(uuid) from public;
grant execute on function private.account_recent_days(uuid) to authenticated;

-- ---------------------------------------------------------------------------------------------
-- The snapshot gains keys; everything earlier versions read stays.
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
                to_jsonb(a) || jsonb_build_object(
                    'balance_kurus', b.balance_kurus,
                    'counted_days', coalesce(r.counted_days, '[]'))
                order by a.created_at, a.id), '[]')
            from public.accounts a
            join private.account_balances(h.id) b on b.account_id = a.id
            left join private.account_recent_days(h.id) r on r.account_id = a.id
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
            -- Shared spending that was not paid with household money stays a debt between the
            -- members however old it gets, so the settlement needs all of it.
            where e.household_id = h.id and (
                e.spent_on >= current_date - 400
                or (e.spent_on >= date '2026-12-01' and e.visibility <> 'personal'
                    and not e.from_shared_money))),
        'installments', (
            select coalesce(jsonb_agg(to_jsonb(p) order by p.started_on desc, p.id), '[]')
            from public.installment_plans p where p.household_id = h.id),
        'subscriptions', (
            select coalesce(jsonb_agg(to_jsonb(s) order by s.day, s.name), '[]')
            from public.subscriptions s where s.household_id = h.id),
        'statements', (
            select coalesce(jsonb_agg(to_jsonb(s) order by s.due_on, s.id), '[]')
            from public.card_statements s where s.household_id = h.id and s.paid_on is null),
        -- A key of its own: version 1.0 takes everything under 'statements' as waiting.
        'paid_statements', (
            select coalesce(jsonb_agg(to_jsonb(s) order by s.paid_on, s.id), '[]')
            from public.card_statements s
            where s.household_id = h.id and s.paid_on >= current_date - 400),
        'settlements', (
            select coalesce(jsonb_agg(to_jsonb(p) order by p.paid_on desc, p.id), '[]')
            from public.settlement_payments p where p.household_id = h.id),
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
