-- Everything a household shares: members' names, stock, belongings and the budget (ADR-0010).
-- Money is whole kuruş. Ids come from the device, so a resent write is harmless.

-- The caller's households as a set: a policy that says "household_id in (select ...)" evaluates it
-- once per query, where is_household_member(household_id) ran once per row.
create function private.my_household_ids()
returns setof uuid
language sql
stable
security definer
set search_path = ''
as $$
    select m.household_id
    from public.household_members m
    where m.user_id = (select auth.uid());
$$;

revoke all on function private.my_household_ids() from public;
grant execute on function private.my_household_ids() to authenticated;

alter policy household_members_select_member on public.household_members
    using (household_id in (select private.my_household_ids()));
alter policy shopping_items_select_member on public.shopping_items
    using (household_id in (select private.my_household_ids()));
alter policy shopping_items_update_member on public.shopping_items
    using (household_id in (select private.my_household_ids()))
    with check (household_id in (select private.my_household_ids()));
alter policy shopping_items_delete_member on public.shopping_items
    using (household_id in (select private.my_household_ids()));

-- ---------------------------------------------------------------------------------------------
-- Members
-- ---------------------------------------------------------------------------------------------
alter table public.household_members
    add column display_name text
        constraint household_members_display_name_length check (
            display_name = btrim(display_name) and char_length(display_name) between 1 and 40
        );

grant update (display_name) on table public.household_members to authenticated;

create policy household_members_update_self on public.household_members
    for update to authenticated
    using (user_id = (select auth.uid()))
    with check (user_id = (select auth.uid()));

-- ---------------------------------------------------------------------------------------------
-- Stock and belongings
-- ---------------------------------------------------------------------------------------------
create table public.stock_items (
    id uuid primary key,
    household_id uuid not null references public.households (id) on delete cascade,
    name text not null
        constraint stock_items_name_length check (
            name = btrim(name) and char_length(name) between 1 and 80
        ),
    unit text not null
        constraint stock_items_unit_length check (
            unit = btrim(unit) and char_length(unit) between 1 and 20
        ),
    minimum integer not null default 0
        constraint stock_items_minimum_range check (minimum between 0 and 9999),
    place text not null default ''
        constraint stock_items_place_length check (char_length(place) <= 60),
    symbol text not null default 'shippingbox'
        constraint stock_items_symbol_length check (char_length(symbol) between 1 and 60),
    -- Only changed by stock_movements.
    quantity integer not null default 0
        constraint stock_items_quantity_not_negative check (quantity >= 0),
    created_at timestamptz not null default now(),
    unique (household_id, id),
    unique (household_id, name, unit)
);

-- A change of quantity, never a new total: two people using something at once both count.
create table public.stock_movements (
    id uuid primary key,
    household_id uuid not null,
    stock_item_id uuid not null,
    delta integer not null
        constraint stock_movements_delta_range check (delta <> 0 and delta between -9999 and 9999),
    created_by uuid default auth.uid() references auth.users (id) on delete set null,
    created_at timestamptz not null default now(),
    foreign key (household_id, stock_item_id)
        references public.stock_items (household_id, id) on delete cascade
);

create function private.apply_stock_movement()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
    update public.stock_items s
    set quantity = greatest(0, s.quantity + new.delta)
    where s.id = new.stock_item_id and s.household_id = new.household_id;
    return null;
end;
$$;

revoke all on function private.apply_stock_movement() from public;

create trigger stock_movements_apply
    after insert on public.stock_movements
    for each row execute function private.apply_stock_movement();

create table public.belongings (
    id uuid primary key,
    household_id uuid not null references public.households (id) on delete cascade,
    name text not null
        constraint belongings_name_length check (
            name = btrim(name) and char_length(name) between 1 and 120
        ),
    symbol text not null default 'shippingbox'
        constraint belongings_symbol_length check (char_length(symbol) between 1 and 60),
    room text not null default ''
        constraint belongings_room_length check (char_length(room) <= 60),
    place text not null default ''
        constraint belongings_place_length check (char_length(place) <= 120),
    purchased_on date,
    price_kurus bigint constraint belongings_price_not_negative check (price_kurus >= 0),
    store text not null default ''
        constraint belongings_store_length check (char_length(store) <= 80),
    warranty_ends_on date,
    maintenance text not null default ''
        constraint belongings_maintenance_length check (char_length(maintenance) <= 200),
    created_at timestamptz not null default now()
);

alter table public.shopping_items
    add column quantity text
        constraint shopping_items_quantity_length check (
            quantity = btrim(quantity) and char_length(quantity) between 1 and 20
        ),
    add column stock_item_id uuid,
    add foreign key (household_id, stock_item_id)
        references public.stock_items (household_id, id) on delete set null (stock_item_id);

grant insert (quantity, stock_item_id) on table public.shopping_items to authenticated;

-- ---------------------------------------------------------------------------------------------
-- Budget
-- ---------------------------------------------------------------------------------------------
create table public.budget_settings (
    household_id uuid primary key references public.households (id) on delete cascade,
    monthly_budget_kurus bigint not null default 0
        constraint budget_settings_budget_not_negative check (monthly_budget_kurus >= 0),
    cash_kurus bigint not null default 0,
    buffer_kurus bigint not null default 100000
        constraint budget_settings_buffer_not_negative check (buffer_kurus >= 0),
    method text not null default 'payday'
        constraint budget_settings_method_allowed check (
            method in ('payday', 'monthly', 'envelope', 'zeroBased')
        ),
    split_rule text not null default 'equal'
        constraint budget_settings_split_allowed check (split_rule in ('equal', 'byIncome'))
);

create table public.budget_categories (
    id uuid primary key,
    household_id uuid not null references public.households (id) on delete cascade,
    name text not null
        constraint budget_categories_name_length check (
            name = btrim(name) and char_length(name) between 1 and 40
        ),
    symbol text not null
        constraint budget_categories_symbol_length check (char_length(symbol) between 1 and 60),
    color text not null
        constraint budget_categories_color_format check (color ~ '^#[0-9A-F]{6}$'),
    limit_kurus bigint not null default 0
        constraint budget_categories_limit_not_negative check (limit_kurus >= 0),
    created_at timestamptz not null default now(),
    unique (household_id, id),
    unique (household_id, name)
);

create table public.installment_plans (
    id uuid primary key,
    household_id uuid not null references public.households (id) on delete cascade,
    title text not null
        constraint installment_plans_title_length check (
            title = btrim(title) and char_length(title) between 1 and 120
        ),
    card text not null default ''
        constraint installment_plans_card_length check (char_length(card) <= 60),
    category_id uuid,
    monthly_kurus bigint not null
        constraint installment_plans_monthly_positive check (monthly_kurus > 0),
    total_count integer not null
        constraint installment_plans_count_range check (total_count between 2 and 60),
    started_on date not null,
    visibility text not null default 'household'
        constraint installment_plans_visibility_allowed check (
            visibility in ('household', 'partners', 'personal')
        ),
    paid_by uuid,
    owner_id uuid default auth.uid(),
    created_at timestamptz not null default now(),
    unique (household_id, id),
    foreign key (household_id, category_id)
        references public.budget_categories (household_id, id) on delete set null (category_id),
    foreign key (household_id, paid_by)
        references public.household_members (household_id, user_id) on delete set null (paid_by),
    foreign key (household_id, owner_id)
        references public.household_members (household_id, user_id) on delete set null (owner_id)
);

create table public.expenses (
    id uuid primary key,
    household_id uuid not null references public.households (id) on delete cascade,
    title text not null
        constraint expenses_title_length check (
            title = btrim(title) and char_length(title) between 1 and 120
        ),
    -- Null means "other": the category was deleted or never chosen.
    category_id uuid,
    -- Negative for a refund.
    amount_kurus bigint not null constraint expenses_amount_not_zero check (amount_kurus <> 0),
    spent_on date not null,
    visibility text not null default 'household'
        constraint expenses_visibility_allowed check (
            visibility in ('household', 'partners', 'personal')
        ),
    installment_plan_id uuid,
    -- Both become null when the member leaves; the shared record stays.
    paid_by uuid,
    owner_id uuid default auth.uid(),
    created_at timestamptz not null default now(),
    foreign key (household_id, category_id)
        references public.budget_categories (household_id, id) on delete set null (category_id),
    foreign key (household_id, installment_plan_id)
        references public.installment_plans (household_id, id) on delete cascade,
    foreign key (household_id, paid_by)
        references public.household_members (household_id, user_id) on delete set null (paid_by),
    foreign key (household_id, owner_id)
        references public.household_members (household_id, user_id) on delete set null (owner_id)
);

-- Bills and subscriptions that come back every month.
create table public.subscriptions (
    id uuid primary key,
    household_id uuid not null references public.households (id) on delete cascade,
    name text not null
        constraint subscriptions_name_length check (
            name = btrim(name) and char_length(name) between 1 and 80
        ),
    amount_kurus bigint not null constraint subscriptions_amount_positive check (amount_kurus > 0),
    day integer not null constraint subscriptions_day_range check (day between 1 and 31),
    symbol text not null
        constraint subscriptions_symbol_length check (char_length(symbol) between 1 and 60),
    started_on date not null,
    last_paid_on date,
    created_at timestamptz not null default now()
);

create table public.card_statements (
    id uuid primary key,
    household_id uuid not null references public.households (id) on delete cascade,
    bank text not null
        constraint card_statements_bank_length check (
            bank = btrim(bank) and char_length(bank) between 1 and 60
        ),
    amount_kurus bigint not null constraint card_statements_amount_positive check (amount_kurus > 0),
    due_on date not null,
    paid_on date,
    created_at timestamptz not null default now()
);

create table public.savings_goals (
    id uuid primary key,
    household_id uuid not null references public.households (id) on delete cascade,
    name text not null
        constraint savings_goals_name_length check (
            name = btrim(name) and char_length(name) between 1 and 80
        ),
    symbol text not null
        constraint savings_goals_symbol_length check (char_length(symbol) between 1 and 60),
    saved_kurus bigint not null default 0
        constraint savings_goals_saved_not_negative check (saved_kurus >= 0),
    target_kurus bigint not null constraint savings_goals_target_positive check (target_kurus > 0),
    deadline date not null,
    created_at timestamptz not null default now()
);

create table public.incomes (
    id uuid primary key,
    household_id uuid not null references public.households (id) on delete cascade,
    member_id uuid not null,
    title text not null
        constraint incomes_title_length check (
            title = btrim(title) and char_length(title) between 1 and 80
        ),
    amount_kurus bigint not null constraint incomes_amount_positive check (amount_kurus > 0),
    day integer not null constraint incomes_day_range check (day between 1 and 31),
    created_at timestamptz not null default now(),
    foreign key (household_id, member_id)
        references public.household_members (household_id, user_id) on delete cascade
);

-- Leaving a household takes the personal records along; shared ones stay (FR-006).
create function private.remove_personal_records()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
    delete from public.expenses e
    where e.household_id = old.household_id
      and e.owner_id = old.user_id
      and e.visibility = 'personal';
    delete from public.installment_plans p
    where p.household_id = old.household_id
      and p.owner_id = old.user_id
      and p.visibility = 'personal';
    return old;
end;
$$;

revoke all on function private.remove_personal_records() from public;

create trigger household_members_remove_personal_records
    before delete on public.household_members
    for each row execute function private.remove_personal_records();

-- ---------------------------------------------------------------------------------------------
-- Access
-- ---------------------------------------------------------------------------------------------
do $$
declare
    shared text;
begin
    foreach shared in array array[
        'stock_items', 'stock_movements', 'belongings', 'budget_settings', 'budget_categories',
        'installment_plans', 'expenses', 'subscriptions', 'card_statements', 'savings_goals',
        'incomes'
    ] loop
        execute format('alter table public.%I enable row level security', shared);
        execute format('revoke all on table public.%I from anon, authenticated', shared);
        execute format('grant select on table public.%I to authenticated', shared);
    end loop;

    -- Records every member may read and write.
    foreach shared in array array[
        'belongings', 'budget_settings', 'budget_categories', 'subscriptions', 'card_statements',
        'savings_goals', 'incomes'
    ] loop
        execute format(
            'grant insert, update, delete on table public.%I to authenticated', shared);
        execute format(
            'create policy %I on public.%I for all to authenticated
                 using (household_id in (select private.my_household_ids()))
                 with check (household_id in (select private.my_household_ids()))',
            shared || '_member', shared);
    end loop;
end;
$$;

-- The quantity follows the movements and cannot be written directly.
grant insert (id, household_id, name, unit, minimum, place, symbol),
    update (id, household_id, name, unit, minimum, place, symbol),
    delete
    on table public.stock_items to authenticated;
create policy stock_items_member on public.stock_items
    for all to authenticated
    using (household_id in (select private.my_household_ids()))
    with check (household_id in (select private.my_household_ids()));

grant insert (id, household_id, stock_item_id, delta)
    on table public.stock_movements to authenticated;
create policy stock_movements_select_member on public.stock_movements
    for select to authenticated
    using (household_id in (select private.my_household_ids()));
create policy stock_movements_insert_member on public.stock_movements
    for insert to authenticated
    with check (household_id in (select private.my_household_ids()));

-- Personal records exist only for their owner; owner_id is assigned by the server.
grant insert (id, household_id, title, category_id, amount_kurus, spent_on, visibility,
        installment_plan_id, paid_by),
    update (id, household_id, title, category_id, amount_kurus, spent_on, visibility,
        installment_plan_id, paid_by),
    delete
    on table public.expenses to authenticated;
create policy expenses_visible_member on public.expenses
    for all to authenticated
    using (
        household_id in (select private.my_household_ids())
        and (visibility <> 'personal' or owner_id = (select auth.uid()))
    )
    with check (
        household_id in (select private.my_household_ids())
        and (visibility <> 'personal' or owner_id = (select auth.uid()))
    );

grant insert (id, household_id, title, card, category_id, monthly_kurus, total_count, started_on,
        visibility, paid_by),
    update (id, household_id, title, card, category_id, monthly_kurus, total_count, started_on,
        visibility, paid_by),
    delete
    on table public.installment_plans to authenticated;
create policy installment_plans_visible_member on public.installment_plans
    for all to authenticated
    using (
        household_id in (select private.my_household_ids())
        and (visibility <> 'personal' or owner_id = (select auth.uid()))
    )
    with check (
        household_id in (select private.my_household_ids())
        and (visibility <> 'personal' or owner_id = (select auth.uid()))
    );

-- ---------------------------------------------------------------------------------------------
-- A new household starts with settings and the usual categories (FR-011)
-- ---------------------------------------------------------------------------------------------
create function private.seed_household(target uuid)
returns void
language sql
set search_path = ''
as $$
    insert into public.budget_settings (household_id) values (target)
    on conflict do nothing;
    insert into public.budget_categories (id, household_id, name, symbol, color)
    select gen_random_uuid(), target, c.name, c.symbol, c.color
    from (values
        ('Market', 'cart', '#298C6B'),
        ('Faturalar', 'bolt', '#C7731F'),
        ('Ulaşım', 'car', '#2970BD'),
        ('Eğlence', 'popcorn', '#8554BF'),
        ('Sağlık', 'cross.case', '#CC404D'),
        ('Ev', 'sofa', '#80664D')
    ) as c (name, symbol, color)
    on conflict do nothing;
$$;

revoke all on function private.seed_household(uuid) from public;

create function private.seed_new_household()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
    perform private.seed_household(new.id);
    return null;
end;
$$;

revoke all on function private.seed_new_household() from public;

create trigger households_seed
    after insert on public.households
    for each row execute function private.seed_new_household();

select private.seed_household(h.id) from public.households h;

-- ---------------------------------------------------------------------------------------------
-- The whole household in one round trip. Runs as the caller, so row level security applies.
-- ---------------------------------------------------------------------------------------------
create function public.household_snapshot()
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
            select to_jsonb(s) from public.budget_settings s where s.household_id = h.id),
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

revoke all on function public.household_snapshot() from public, anon;
grant execute on function public.household_snapshot() to authenticated;
