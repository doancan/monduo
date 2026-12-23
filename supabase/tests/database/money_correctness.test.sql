-- Bill links, settlement payments, today's movements, reopening and hidden accounts.
begin;
create extension if not exists pgtap with schema extensions;

select plan(33);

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
create function pg_temp.account(wanted text) returns jsonb language sql as $$
    select a from jsonb_array_elements(public.household_snapshot() -> 'accounts') a
    where a ->> 'name' = wanted;
$$;
create function pg_temp.listed(key text) returns integer language sql as $$
    select jsonb_array_length(public.household_snapshot() -> key);
$$;

set local role authenticated;
select pg_temp.act_as('11111111-1111-4111-8111-111111111111');
insert into public.accounts (id, household_id, name, kind, opening_kurus, opened_on, visibility)
values
    ('acacacac-0000-4000-8000-000000000001', 'aaaaaaaa-0000-4000-8000-000000000001', 'Banka',
     'bank', 1000000, current_date - 10, 'household'),
    ('acacacac-0000-4000-8000-000000000003', 'aaaaaaaa-0000-4000-8000-000000000001', 'Gizli',
     'bank', 500000, current_date - 10, 'personal');
insert into public.account_transfers
    (id, household_id, from_account_id, to_account_id, amount_kurus, moved_on)
values ('eeeeeeee-0000-4000-8000-000000000001', 'aaaaaaaa-0000-4000-8000-000000000001',
    'acacacac-0000-4000-8000-000000000003', 'acacacac-0000-4000-8000-000000000001', 1000,
    current_date - 5);
insert into public.subscriptions
    (id, household_id, name, amount_kurus, day, symbol, started_on)
values ('bbbbbbbb-0000-4000-8000-000000000001', 'aaaaaaaa-0000-4000-8000-000000000001',
    'Elektrik', 40000, 5, 'bolt', current_date - 100);
insert into public.card_statements (id, household_id, bank, amount_kurus, due_on)
values ('ffffffff-0000-4000-8000-000000000001', 'aaaaaaaa-0000-4000-8000-000000000001', 'Kart',
    5000, current_date);

-- A statement that was paid and the payment taken back.
update public.card_statements
set paid_on = current_date, paid_account_id = 'acacacac-0000-4000-8000-000000000001';
select is(pg_temp.listed('statements'), 0, 'a paid statement is not waiting');
select is(pg_temp.listed('paid_statements'), 1, 'but the new app still learns of it');
update public.card_statements set paid_on = null, paid_account_id = null;
select is(pg_temp.listed('statements'), 1, 'taking the payment back opens it again');

-- What the other member spends privately from the shared account.
select pg_temp.act_as('22222222-2222-4222-8222-222222222222');
insert into public.expenses
    (id, household_id, title, amount_kurus, spent_on, visibility, account_id)
values ('dddddddd-0000-4000-8000-000000000001', 'aaaaaaaa-0000-4000-8000-000000000001', 'Hediye',
    7000, current_date, 'personal', 'acacacac-0000-4000-8000-000000000001');
select pg_temp.act_as('11111111-1111-4111-8111-111111111111');
select is(pg_temp.account('Banka') -> 'counted_days',
    jsonb_build_array(jsonb_build_object('day', current_date, 'kurus', -7000)),
    'today''s movements are counted, the hidden ones too');
select is((pg_temp.account('Banka') ->> 'balance_kurus')::bigint, 994000::bigint,
    'and the balance follows them');
select is(pg_temp.account('Gizli') -> 'counted_days', '[]'::jsonb, 'older days are not listed');

-- Accounts the caller cannot see.
select pg_temp.act_as('22222222-2222-4222-8222-222222222222');
select throws_ok($$
    insert into public.expenses
        (id, household_id, title, amount_kurus, spent_on, visibility, account_id)
    values (gen_random_uuid(), 'aaaaaaaa-0000-4000-8000-000000000001', 'X', 1, current_date,
        'personal', 'acacacac-0000-4000-8000-000000000003') $$,
    '23503', null, 'nobody spends from a hidden account');
select throws_ok($$
    update public.card_statements
    set paid_on = current_date, paid_account_id = 'acacacac-0000-4000-8000-000000000003' $$,
    '23503', null, 'nor pays a statement from it');
select throws_ok($$
    insert into public.account_transfers
        (id, household_id, from_account_id, to_account_id, amount_kurus, moved_on)
    values (gen_random_uuid(), 'aaaaaaaa-0000-4000-8000-000000000001',
        'acacacac-0000-4000-8000-000000000003', 'acacacac-0000-4000-8000-000000000001', 1,
        current_date) $$,
    '23503', null, 'nor transfers out of it');
select lives_ok($$
    update public.account_transfers set amount_kurus = 1000 $$,
    'a link that is already there may stay');

-- A shared account that becomes personal keeps the partner's expense editable.
insert into public.expenses
    (id, household_id, title, amount_kurus, spent_on, visibility, account_id)
values ('dddddddd-0000-4000-8000-000000000002', 'aaaaaaaa-0000-4000-8000-000000000001', 'Ekmek',
    100, current_date, 'household', 'acacacac-0000-4000-8000-000000000001');
select pg_temp.act_as('11111111-1111-4111-8111-111111111111');
update public.accounts set visibility = 'personal' where name = 'Banka';
select pg_temp.act_as('22222222-2222-4222-8222-222222222222');
select lives_ok($$
    insert into public.expenses
        (id, household_id, title, amount_kurus, spent_on, visibility, account_id)
    values ('dddddddd-0000-4000-8000-000000000002', 'aaaaaaaa-0000-4000-8000-000000000001',
        'Ekmek 2', 100, current_date, 'household', 'acacacac-0000-4000-8000-000000000001')
    on conflict (id) do update set title = excluded.title, account_id = excluded.account_id $$,
    'editing it keeps working');
select pg_temp.act_as('11111111-1111-4111-8111-111111111111');
update public.accounts set visibility = 'household' where name = 'Banka';

-- The link between a payment and its bill.
select lives_ok($$
    insert into public.expenses
        (id, household_id, title, amount_kurus, spent_on, visibility, account_id, subscription_id)
    values ('dddddddd-0000-4000-8000-000000000003', 'aaaaaaaa-0000-4000-8000-000000000001',
        'Elektrik', 40000, current_date, 'household', 'acacacac-0000-4000-8000-000000000001',
        'bbbbbbbb-0000-4000-8000-000000000001') $$, 'a payment names its bill');
delete from public.subscriptions;
select is((select subscription_id from public.expenses where title = 'Elektrik'), null,
    'the payment outlives the bill');

-- Household money stays marked when its account goes, not when a member takes it off.
insert into public.expenses
    (id, household_id, title, amount_kurus, spent_on, visibility, account_id)
values ('dddddddd-0000-4000-8000-000000000004', 'aaaaaaaa-0000-4000-8000-000000000001', 'Kira',
    100, current_date, 'household', 'acacacac-0000-4000-8000-000000000001');
select is((select from_shared_money from public.expenses where title = 'Kira'), true,
    'paid from a shared account');
update public.expenses set account_id = null where title = 'Kira';
select is((select from_shared_money from public.expenses where title = 'Kira'), false,
    'moved to the card by a member');
update public.expenses set from_shared_money = false where title = 'Elektrik';
select is((select from_shared_money from public.expenses where title = 'Elektrik'), true,
    'a member cannot change the mark while the account stays the same');

-- The app saves with an upsert, which proposes an insert first.
update public.accounts set visibility = 'personal' where name = 'Banka';
insert into public.expenses
    (id, household_id, title, amount_kurus, spent_on, visibility, account_id, from_shared_money)
values ('dddddddd-0000-4000-8000-000000000003', 'aaaaaaaa-0000-4000-8000-000000000001', 'Elektrik',
    41000, current_date, 'household', 'acacacac-0000-4000-8000-000000000001', false)
on conflict (id) do update set amount_kurus = excluded.amount_kurus,
    account_id = excluded.account_id, from_shared_money = excluded.from_shared_money;
select is((select from_shared_money from public.expenses where title = 'Elektrik'), true,
    'an account made personal rewrites no payment of before');
insert into public.expenses
    (id, household_id, title, amount_kurus, spent_on, visibility, account_id, from_shared_money)
values ('dddddddd-0000-4000-8000-000000000005', 'aaaaaaaa-0000-4000-8000-000000000001', 'Su',
    100, current_date, 'household', 'acacacac-0000-4000-8000-000000000001', null);
select is((select from_shared_money from public.expenses where title = 'Su'), false,
    'without a mark a new payment follows the account as it is now');
-- Deleted and taken back: the row is inserted again.
delete from public.expenses where title = 'Su';
insert into public.expenses (id, household_id, title, amount_kurus, spent_on, visibility,
    account_id, from_shared_money, created_at)
values ('dddddddd-0000-4000-8000-000000000005', 'aaaaaaaa-0000-4000-8000-000000000001', 'Su',
    100, current_date, 'household', 'acacacac-0000-4000-8000-000000000001', true, '2026-12-02');
select is((select from_shared_money from public.expenses where title = 'Su'), true,
    'a payment taken back keeps its mark');
select is((select created_at from public.expenses where title = 'Su'), '2026-12-02'::timestamptz,
    'and when it was recorded');
update public.expenses set created_at = '2020-01-01' where title = 'Su';
select is((select created_at from public.expenses where title = 'Su'), '2026-12-02'::timestamptz,
    'which an edit does not change');
insert into public.expenses (id, household_id, title, amount_kurus, spent_on, visibility, created_at)
values ('dddddddd-0000-4000-8000-000000000007', 'aaaaaaaa-0000-4000-8000-000000000001', 'Yarin',
    100, current_date, 'household', now() + interval '1 year');
select ok((select created_at <= now() from public.expenses where title = 'Yarin'),
    'nothing is recorded in the future');
update public.accounts set visibility = 'household' where name = 'Banka';
select is((select from_shared_money from public.expenses where title = 'Su'), true,
    'changing the account again changes nothing');
insert into public.expenses
    (id, household_id, title, amount_kurus, spent_on, visibility, from_shared_money)
values ('dddddddd-0000-4000-8000-000000000006', 'aaaaaaaa-0000-4000-8000-000000000001', 'Eski kira',
    100, current_date, 'household', true);
select is((select from_shared_money from public.expenses where title = 'Eski kira'), true,
    'a restored record brings its mark');
delete from public.accounts where name = 'Banka';
select is((select from_shared_money from public.expenses where title = 'Elektrik'), true,
    'deleting the account keeps the mark');

-- Settlement payments.
select lives_ok($$
    insert into public.settlement_payments
        (id, household_id, from_member, to_member, amount_kurus, paid_on)
    values ('cccccccc-0000-4000-8000-000000000001', 'aaaaaaaa-0000-4000-8000-000000000001',
        '22222222-2222-4222-8222-222222222222', '11111111-1111-4111-8111-111111111111', 5000,
        current_date) $$, 'a member records a settlement');
select is(pg_temp.listed('settlements'), 1, 'it is in the snapshot');
select throws_ok($$
    insert into public.settlement_payments
        (id, household_id, from_member, to_member, amount_kurus, paid_on)
    values (gen_random_uuid(), 'aaaaaaaa-0000-4000-8000-000000000001',
        '11111111-1111-4111-8111-111111111111', '11111111-1111-4111-8111-111111111111', 1,
        current_date) $$, '23514', null, 'nobody pays themselves');
select throws_ok($$
    insert into public.settlement_payments
        (id, household_id, from_member, to_member, amount_kurus, paid_on)
    values (gen_random_uuid(), 'aaaaaaaa-0000-4000-8000-000000000001',
        '33333333-3333-4333-8333-333333333333', '11111111-1111-4111-8111-111111111111', 1,
        current_date) $$, '23503', null, 'only members of the household take part');

-- Old shared debts stay in the snapshot; other old spending does not.
insert into public.expenses (id, household_id, title, amount_kurus, spent_on, visibility)
values
    (gen_random_uuid(), 'aaaaaaaa-0000-4000-8000-000000000001', 'Eski ortak', 1,
     date '2026-12-01', 'household'),
    (gen_random_uuid(), 'aaaaaaaa-0000-4000-8000-000000000001', 'Eski kişisel', 1,
     date '2026-12-01', 'personal'),
    (gen_random_uuid(), 'aaaaaaaa-0000-4000-8000-000000000001', 'Kayıt öncesi', 1,
     current_date - 4000, 'household');
select is(
    (select count(*)::integer
     from jsonb_array_elements(public.household_snapshot() -> 'expenses') e
     where e ->> 'title' = 'Kayıt öncesi'),
    0, 'nothing from before the settlement started is kept');

select pg_temp.act_as('33333333-3333-4333-8333-333333333333');
select is((select count(*)::integer from public.settlement_payments), 0,
    'another household sees no settlement');
select throws_ok($$
    insert into public.settlement_payments
        (id, household_id, from_member, to_member, amount_kurus, paid_on)
    values (gen_random_uuid(), 'aaaaaaaa-0000-4000-8000-000000000001',
        '22222222-2222-4222-8222-222222222222', '11111111-1111-4111-8111-111111111111', 1,
        current_date) $$, '42501', null, 'and records none');
select is((select count(*)::integer from public.expenses), 0, 'nor any expense');

select * from finish();
rollback;
