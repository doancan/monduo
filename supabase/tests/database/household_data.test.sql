-- Shared household data: isolation, personal records, stock movements and the snapshot.
begin;
create extension if not exists pgtap with schema extensions;

select plan(29);

insert into auth.users (id, email, aud, role) values
    ('11111111-1111-4111-8111-111111111111', 'alice@example.test', 'authenticated', 'authenticated'),
    ('22222222-2222-4222-8222-222222222222', 'bora@example.test', 'authenticated', 'authenticated'),
    ('33333333-3333-4333-8333-333333333333', 'cem@example.test', 'authenticated', 'authenticated');
insert into public.households (id, name) values
    ('aaaaaaaa-0000-4000-8000-000000000001', 'Ortak Ev'),
    ('aaaaaaaa-0000-4000-8000-000000000002', 'Cem Evi');
insert into public.household_members (household_id, user_id, role) values
    ('aaaaaaaa-0000-4000-8000-000000000001', '11111111-1111-4111-8111-111111111111', 'owner'),
    ('aaaaaaaa-0000-4000-8000-000000000001', '22222222-2222-4222-8222-222222222222', 'member'),
    ('aaaaaaaa-0000-4000-8000-000000000002', '33333333-3333-4333-8333-333333333333', 'owner');

create function pg_temp.act_as(who uuid) returns void language sql as $$
    select set_config('request.jwt.claims',
        json_build_object('sub', who, 'role', 'authenticated')::text, true);
$$;

select is(
    (select count(*)::int from public.budget_categories
     where household_id = 'aaaaaaaa-0000-4000-8000-000000000001'),
    6, 'a new household starts with the usual categories'
);
select is(
    (select count(*)::int from public.budget_settings), 2, 'and with budget settings'
);
select is(
    (select count(*)::int from pg_tables where schemaname = 'public' and not rowsecurity),
    0, 'every public table has row level security enabled'
);

-- Alice
set local role authenticated;
select pg_temp.act_as('11111111-1111-4111-8111-111111111111');

select lives_ok($$
    insert into public.stock_items (id, household_id, name, unit, minimum)
    values ('bbbbbbbb-0000-4000-8000-000000000001', 'aaaaaaaa-0000-4000-8000-000000000001',
        'Süt', 'litre', 2) $$, 'a member adds a stock item');
select throws_ok($$
    insert into public.stock_items (id, household_id, name, unit)
    values (gen_random_uuid(), 'aaaaaaaa-0000-4000-8000-000000000001', 'Süt', 'litre') $$,
    '23505', null, 'the same name and unit cannot repeat');
select throws_ok($$ update public.stock_items set quantity = 50 $$,
    '42501', null, 'the quantity cannot be written directly');
select lives_ok($$
    insert into public.stock_movements (id, household_id, stock_item_id, delta) values
        ('cccccccc-0000-4000-8000-000000000001', 'aaaaaaaa-0000-4000-8000-000000000001',
         'bbbbbbbb-0000-4000-8000-000000000001', 3),
        ('cccccccc-0000-4000-8000-000000000002', 'aaaaaaaa-0000-4000-8000-000000000001',
         'bbbbbbbb-0000-4000-8000-000000000001', -1) $$, 'movements are recorded');
select is((select quantity from public.stock_items), 2, 'and change the quantity');
select lives_ok($$
    insert into public.stock_movements (id, household_id, stock_item_id, delta) values
        ('cccccccc-0000-4000-8000-000000000001', 'aaaaaaaa-0000-4000-8000-000000000001',
         'bbbbbbbb-0000-4000-8000-000000000001', 3) on conflict (id) do nothing $$,
    'a resent movement is accepted');
select is((select quantity from public.stock_items), 2, 'but counted once');
select lives_ok($$
    insert into public.stock_movements (id, household_id, stock_item_id, delta) values
        (gen_random_uuid(), 'aaaaaaaa-0000-4000-8000-000000000001',
         'bbbbbbbb-0000-4000-8000-000000000001', -9) $$, 'using more than there is works');
select is((select quantity from public.stock_items), 0, 'and stops at zero');

select lives_ok($$
    insert into public.expenses (id, household_id, title, amount_kurus, spent_on, visibility, paid_by)
    values
        ('dddddddd-0000-4000-8000-000000000001', 'aaaaaaaa-0000-4000-8000-000000000001', 'Migros',
         84250, current_date, 'household', '11111111-1111-4111-8111-111111111111'),
        ('dddddddd-0000-4000-8000-000000000002', 'aaaaaaaa-0000-4000-8000-000000000001', 'Kitap',
         32000, current_date, 'personal', '11111111-1111-4111-8111-111111111111') $$,
    'a member records shared and personal spending');
select throws_ok($$
    insert into public.expenses (id, household_id, title, amount_kurus, spent_on, paid_by)
    values (gen_random_uuid(), 'aaaaaaaa-0000-4000-8000-000000000001', 'X', 1, current_date,
        '33333333-3333-4333-8333-333333333333') $$,
    '23503', null, 'the payer must be a member');
select throws_ok($$
    insert into public.expenses (id, household_id, title, amount_kurus, spent_on, owner_id)
    values (gen_random_uuid(), 'aaaaaaaa-0000-4000-8000-000000000001', 'X', 1, current_date,
        '22222222-2222-4222-8222-222222222222') $$,
    '42501', null, 'the owner is assigned by the server');
select is(jsonb_array_length(public.household_snapshot() -> 'expenses'), 2,
    'the owner sees both in the snapshot');

-- Bora shares the household but not the personal record.
select pg_temp.act_as('22222222-2222-4222-8222-222222222222');
select is(jsonb_array_length(public.household_snapshot() -> 'expenses'), 1,
    'a partner does not see personal spending in the snapshot');
select is((select count(*)::int from public.expenses where visibility = 'personal'), 0,
    'nor in the table');
update public.expenses set visibility = 'household'
    where id = 'dddddddd-0000-4000-8000-000000000002';
delete from public.expenses where id = 'dddddddd-0000-4000-8000-000000000002';
select throws_ok($$ update public.expenses set visibility = 'personal' $$,
    '42501', null, 'nobody hides another member''s shared record');
select lives_ok($$ update public.household_members set display_name = 'Bora' $$,
    'a member sets their own name');
select is(
    (select array_agg(display_name order by user_id) from public.household_members),
    array[null, 'Bora'], 'and only their own');
select throws_ok($$ update public.household_members set role = 'owner' $$,
    '42501', null, 'nobody promotes themselves');

-- Cem lives elsewhere.
select pg_temp.act_as('33333333-3333-4333-8333-333333333333');
select is(
    (select count(*)::int from public.expenses) + (select count(*)::int from public.stock_items)
        + (select count(*)::int from public.stock_movements),
    0, 'another household sees nothing');
select is(public.household_snapshot() -> 'household' ->> 'name', 'Cem Evi',
    'the snapshot is the caller''s own household');
select throws_ok($$
    insert into public.belongings (id, household_id, name)
    values (gen_random_uuid(), 'aaaaaaaa-0000-4000-8000-000000000001', 'Klima') $$,
    '42501', null, 'another household cannot be written to');

reset role;
select is(
    (select count(*)::int from public.expenses
     where id = 'dddddddd-0000-4000-8000-000000000002' and visibility = 'personal'),
    1, 'the partner''s attempts left the personal record alone');

set local role anon;
select throws_ok($$ select public.household_snapshot() $$, '42501', null, 'anon has no snapshot');
select throws_ok($$ select * from public.expenses $$, '42501', null, 'anon reads no spending');
reset role;

-- Alice is not the only owner any more and leaves.
update public.household_members set role = 'owner'
    where user_id = '22222222-2222-4222-8222-222222222222';
delete from public.household_members where user_id = '11111111-1111-4111-8111-111111111111';
select results_eq(
    $$ select title, paid_by, owner_id from public.expenses $$,
    $$ values ('Migros'::text, null::uuid, null::uuid) $$,
    'leaving removes personal spending and keeps shared spending');

select * from finish();
rollback;
