-- Accounts and transfers: computed balances, who sees what, and version 1.0 phones.
begin;
create extension if not exists pgtap with schema extensions;

select plan(31);

insert into auth.users (id, email, aud, role) values
    ('11111111-1111-4111-8111-111111111111', 'alice@example.test', 'authenticated', 'authenticated'),
    ('22222222-2222-4222-8222-222222222222', 'bora@example.test', 'authenticated', 'authenticated'),
    ('33333333-3333-4333-8333-333333333333', 'cem@example.test', 'authenticated', 'authenticated');
insert into public.households (id, name) values
    ('aaaaaaaa-0000-4000-8000-000000000001', 'Ortak Ev'),
    ('aaaaaaaa-0000-4000-8000-000000000002', 'Cem Evi');
insert into public.household_members (household_id, user_id, role) values
    ('aaaaaaaa-0000-4000-8000-000000000001', '11111111-1111-4111-8111-111111111111', 'owner'),
    ('aaaaaaaa-0000-4000-8000-000000000001', '22222222-2222-4222-8222-222222222222', 'owner'),
    ('aaaaaaaa-0000-4000-8000-000000000002', '33333333-3333-4333-8333-333333333333', 'owner');

create function pg_temp.act_as(who uuid) returns void language sql as $$
    select set_config('request.jwt.claims',
        json_build_object('sub', who, 'role', 'authenticated')::text, true);
$$;
-- The balance as the snapshot shows it to the caller.
create function pg_temp.balance(account text) returns bigint language sql as $$
    select (a ->> 'balance_kurus')::bigint
    from jsonb_array_elements(public.household_snapshot() -> 'accounts') a
    where a ->> 'name' = account;
$$;

set local role authenticated;
select pg_temp.act_as('11111111-1111-4111-8111-111111111111');

select is(public.household_snapshot() -> 'accounts', '[]'::jsonb, 'a new household has no accounts');
select lives_ok($$
    insert into public.accounts (id, household_id, name, kind, opening_kurus, opened_on, visibility)
    values
        ('acacacac-0000-4000-8000-000000000001', 'aaaaaaaa-0000-4000-8000-000000000001',
         'Banka', 'bank', 100000, current_date - 10, 'household'),
        ('acacacac-0000-4000-8000-000000000002', 'aaaaaaaa-0000-4000-8000-000000000001',
         'Birikim', 'savings', 0, current_date - 10, 'household'),
        ('acacacac-0000-4000-8000-000000000003', 'aaaaaaaa-0000-4000-8000-000000000001',
         'Cüzdanım', 'cash', 5000, current_date - 10, 'personal') $$, 'a member adds accounts');
select throws_ok($$
    insert into public.accounts (id, household_id, name, kind, opening_kurus, opened_on, owner_id)
    values (gen_random_uuid(), 'aaaaaaaa-0000-4000-8000-000000000001', 'X', 'bank', 0,
        current_date, '22222222-2222-4222-8222-222222222222') $$,
    '42501', null, 'the owner is assigned by the server');

select lives_ok($$
    insert into public.expenses
        (id, household_id, title, amount_kurus, spent_on, visibility, paid_by, account_id) values
        ('dddddddd-0000-4000-8000-000000000001', 'aaaaaaaa-0000-4000-8000-000000000001', 'Migros',
         10000, current_date, 'household', '11111111-1111-4111-8111-111111111111',
         'acacacac-0000-4000-8000-000000000001'),
        ('dddddddd-0000-4000-8000-000000000002', 'aaaaaaaa-0000-4000-8000-000000000001', 'Kitap',
         3000, current_date, 'personal', '11111111-1111-4111-8111-111111111111',
         'acacacac-0000-4000-8000-000000000001'),
        ('dddddddd-0000-4000-8000-000000000003', 'aaaaaaaa-0000-4000-8000-000000000001', 'Eski',
         7000, current_date - 11, 'household', '11111111-1111-4111-8111-111111111111',
         'acacacac-0000-4000-8000-000000000001'),
        ('dddddddd-0000-4000-8000-000000000004', 'aaaaaaaa-0000-4000-8000-000000000001', 'Kartla',
         9000, current_date, 'household', '11111111-1111-4111-8111-111111111111', null) $$,
    'spending says which account it came from');
select is(pg_temp.balance('Banka'), 87000::bigint,
    'it lowers the balance, except by card or before the balance was entered');
select is((public.household_snapshot() -> 'settings' ->> 'cash_kurus')::bigint, 87000::bigint,
    'version 1.0 sees the shared money that can be spent');

-- Version 1.0 rewrites a record without knowing about accounts.
insert into public.expenses (id, household_id, title, amount_kurus, spent_on, visibility, paid_by)
values ('dddddddd-0000-4000-8000-000000000001', 'aaaaaaaa-0000-4000-8000-000000000001', 'Migros',
    12000, current_date, 'household', '11111111-1111-4111-8111-111111111111')
on conflict (id) do update set amount_kurus = excluded.amount_kurus, title = excluded.title;
select is(pg_temp.balance('Banka'), 85000::bigint, 'an amount corrected in 1.0 corrects the balance');

select lives_ok($$
    insert into public.account_transfers
        (id, household_id, from_account_id, to_account_id, amount_kurus, moved_on) values
        ('eeeeeeee-0000-4000-8000-000000000001', 'aaaaaaaa-0000-4000-8000-000000000001',
         'acacacac-0000-4000-8000-000000000001', 'acacacac-0000-4000-8000-000000000002', 20000,
         current_date),
        ('eeeeeeee-0000-4000-8000-000000000002', 'aaaaaaaa-0000-4000-8000-000000000001',
         'acacacac-0000-4000-8000-000000000001', 'acacacac-0000-4000-8000-000000000003', 1000,
         current_date) $$, 'money moves between accounts');
select results_eq(
    $$ select pg_temp.balance('Banka'), pg_temp.balance('Birikim'), pg_temp.balance('Cüzdanım') $$,
    $$ values (64000::bigint, 20000::bigint, 6000::bigint) $$, 'out of one and into the other');
select throws_ok($$
    insert into public.account_transfers
        (id, household_id, from_account_id, to_account_id, amount_kurus, moved_on)
    values (gen_random_uuid(), 'aaaaaaaa-0000-4000-8000-000000000001',
        'acacacac-0000-4000-8000-000000000001', 'acacacac-0000-4000-8000-000000000001', 1,
        current_date) $$, '23514', null, 'not into the same account');

select lives_ok($$
    insert into public.card_statements (id, household_id, bank, amount_kurus, due_on)
    values ('ffffffff-0000-4000-8000-000000000001', 'aaaaaaaa-0000-4000-8000-000000000001', 'Kart',
        9000, current_date) $$, 'a statement arrives');
select lives_ok($$
    update public.card_statements
    set paid_on = current_date, paid_account_id = 'acacacac-0000-4000-8000-000000000001'
    where household_id = 'aaaaaaaa-0000-4000-8000-000000000001'
      and id = 'ffffffff-0000-4000-8000-000000000001' $$, 'and is paid from an account');
select is(pg_temp.balance('Banka'), 55000::bigint, 'which lowers its balance');
select is(public.household_snapshot() -> 'statements', '[]'::jsonb, 'and it is no longer waiting');

-- Bora sees the shared accounts only.
select pg_temp.act_as('22222222-2222-4222-8222-222222222222');
select is(jsonb_array_length(public.household_snapshot() -> 'accounts'), 2,
    'a personal account is not in the partner''s snapshot');
select is((select count(*)::int from public.accounts), 2, 'nor in the table');
select is((select count(*)::int from private.account_balances(
    'aaaaaaaa-0000-4000-8000-000000000001')), 2, 'nor among the balances');
select is(pg_temp.balance('Banka'), 55000::bigint,
    'both see the same balance, also after personal spending');
select is(jsonb_array_length(public.household_snapshot() -> 'transfers'), 2,
    'and what left the shared account');
delete from public.accounts where name = 'Cüzdanım';
update public.accounts set visibility = 'household' where name = 'Cüzdanım';
select throws_ok($$ update public.accounts set visibility = 'personal' where name = 'Banka' $$,
    '42501', null, 'nobody hides an account somebody else added');

-- Version 1.0 pays a bill: the spending has no account and the new total is written.
insert into public.expenses (id, household_id, title, amount_kurus, spent_on, visibility, paid_by)
values (gen_random_uuid(), 'aaaaaaaa-0000-4000-8000-000000000001', 'Su', 5000, current_date,
    'household', '22222222-2222-4222-8222-222222222222');
insert into public.budget_settings (household_id, cash_kurus)
values ('aaaaaaaa-0000-4000-8000-000000000001', 50000)
on conflict (household_id) do update set cash_kurus = excluded.cash_kurus;
select is(pg_temp.balance('Banka'), 50000::bigint, 'a bill paid in 1.0 lowers the balance once');
insert into public.budget_settings (household_id, monthly_budget_kurus)
values ('aaaaaaaa-0000-4000-8000-000000000001', 1)
on conflict (household_id) do update set monthly_budget_kurus = excluded.monthly_budget_kurus;
select is(pg_temp.balance('Banka'), 50000::bigint, 'other settings leave it alone');

-- Cem lives elsewhere and still uses 1.0.
select pg_temp.act_as('33333333-3333-4333-8333-333333333333');
select is(
    (select count(*)::int from public.accounts)
        + (select count(*)::int from public.account_transfers)
        + (select count(*)::int from private.account_balances(
            'aaaaaaaa-0000-4000-8000-000000000001')),
    0, 'another household sees nothing');
select throws_ok($$
    insert into public.expenses (id, household_id, title, amount_kurus, spent_on, account_id)
    values (gen_random_uuid(), 'aaaaaaaa-0000-4000-8000-000000000002', 'X', 1, current_date,
        'acacacac-0000-4000-8000-000000000001') $$,
    '23503', null, 'and cannot spend from its accounts');
update public.budget_settings set cash_kurus = 40000;
select is(pg_temp.balance('Ortak hesap'), 40000::bigint, 'money entered in 1.0 becomes an account');
select is((public.household_snapshot() -> 'settings' ->> 'cash_kurus')::bigint, 40000::bigint,
    '1.0 reads back what it wrote');

set local role anon;
select throws_ok($$ select * from public.accounts $$, '42501', null, 'anon reads no accounts');
reset role;

-- Alice leaves: her accounts go, the shared balance stays what it was.
delete from public.household_members where user_id = '11111111-1111-4111-8111-111111111111';
set local role authenticated;
select pg_temp.act_as('22222222-2222-4222-8222-222222222222');
select is(pg_temp.balance('Banka'), 50000::bigint, 'leaving does not bring spent money back');
reset role;
select is((select count(*)::int from public.accounts where visibility = 'personal'), 0,
    'and takes the personal accounts along');

-- A deleted account keeps the records it paid for.
delete from public.accounts where name = 'Birikim';
set local role authenticated;
select is(pg_temp.balance('Banka'), 50000::bigint, 'deleting one account leaves the others');
reset role;
delete from public.households where id = 'aaaaaaaa-0000-4000-8000-000000000001';
select is((select count(*)::int from public.accounts where name = 'Banka'), 0,
    'a deleted household leaves nothing');

select * from finish();
rollback;
