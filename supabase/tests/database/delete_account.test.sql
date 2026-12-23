-- Account deletion (FR-007): what goes, what stays, and who may ask for it.
begin;
create extension if not exists pgtap with schema extensions;

select plan(14);

insert into auth.users (id, email, aud, role) values
    ('11111111-1111-4111-8111-111111111111', 'alice@example.test', 'authenticated', 'authenticated'),
    ('22222222-2222-4222-8222-222222222222', 'bora@example.test', 'authenticated', 'authenticated'),
    ('33333333-3333-4333-8333-333333333333', 'cem@example.test', 'authenticated', 'authenticated'),
    ('44444444-4444-4444-8444-444444444444', 'deniz@example.test', 'authenticated', 'authenticated');

-- Alice and Bora share a household, Cem lives alone, Deniz has none.
insert into public.households (id, name) values
    ('aaaaaaaa-0000-4000-8000-000000000001', 'Ortak Ev'),
    ('aaaaaaaa-0000-4000-8000-000000000002', 'Cem Evi');
insert into public.household_members (household_id, user_id, role) values
    ('aaaaaaaa-0000-4000-8000-000000000001', '11111111-1111-4111-8111-111111111111', 'owner'),
    ('aaaaaaaa-0000-4000-8000-000000000001', '22222222-2222-4222-8222-222222222222', 'member'),
    ('aaaaaaaa-0000-4000-8000-000000000002', '33333333-3333-4333-8333-333333333333', 'owner');
insert into public.shopping_items (id, household_id, name, created_by) values
    ('bbbbbbbb-0000-4000-8000-000000000001', 'aaaaaaaa-0000-4000-8000-000000000001', 'Süt',
     '22222222-2222-4222-8222-222222222222'),
    ('bbbbbbbb-0000-4000-8000-000000000002', 'aaaaaaaa-0000-4000-8000-000000000002', 'Çay',
     '33333333-3333-4333-8333-333333333333');

-- Nobody can call it from the app, not even for themselves.
set local role authenticated;
select set_config(
    'request.jwt.claims',
    '{"sub":"22222222-2222-4222-8222-222222222222","role":"authenticated"}',
    true
);
select throws_ok(
    $$ select public.delete_account('22222222-2222-4222-8222-222222222222') $$,
    '42501', null, 'a signed-in user cannot call it directly'
);
select throws_ok(
    $$ select public.delete_account('33333333-3333-4333-8333-333333333333') $$,
    '42501', null, 'a signed-in user cannot delete somebody else'
);
reset role;
set local role anon;
select throws_ok(
    $$ select public.delete_account('22222222-2222-4222-8222-222222222222') $$,
    '42501', null, 'anon cannot call it'
);
reset role;

-- The only owner of a shared household is stopped and nothing changes.
set local role service_role;
select throws_ok(
    $$ select public.delete_account('11111111-1111-4111-8111-111111111111') $$,
    'HM002', null, 'the only owner must transfer a shared household first'
);
reset role;
select is(
    (select count(*)::int from auth.users where id = '11111111-1111-4111-8111-111111111111'),
    1, 'a refused deletion keeps the account'
);

-- A member leaves; the household and its items stay.
set local role service_role;
select lives_ok(
    $$ select public.delete_account('22222222-2222-4222-8222-222222222222') $$,
    'a member can be deleted'
);
reset role;
select is(
    (select count(*)::int from auth.users where id = '22222222-2222-4222-8222-222222222222'),
    0, 'the member is gone'
);
select results_eq(
    $$ select name, created_by from public.shopping_items
       where household_id = 'aaaaaaaa-0000-4000-8000-000000000001' $$,
    $$ values ('Süt'::text, null::uuid) $$,
    'shared items stay without an author'
);

-- Now alone, the owner takes the household along.
set local role service_role;
select lives_ok(
    $$ select public.delete_account('11111111-1111-4111-8111-111111111111') $$,
    'an owner left alone can be deleted'
);
reset role;
select is(
    (select count(*)::int from public.households
     where id = 'aaaaaaaa-0000-4000-8000-000000000001'),
    0, 'a household without members is deleted'
);
select is(
    (select count(*)::int from public.shopping_items
     where household_id = 'aaaaaaaa-0000-4000-8000-000000000001'),
    0, 'and so are its items'
);

select is(
    (select count(*)::int from public.households h
     join public.household_members m on m.household_id = h.id
     join public.shopping_items i on i.household_id = h.id
     where h.id = 'aaaaaaaa-0000-4000-8000-000000000002'),
    1, 'other households are untouched'
);

set local role service_role;
select lives_ok(
    $$ select public.delete_account('44444444-4444-4444-8444-444444444444') $$,
    'a user without a household can be deleted'
);
select lives_ok(
    $$ select public.delete_account('44444444-4444-4444-8444-444444444444') $$,
    'repeating a finished deletion is harmless'
);
reset role;

select * from finish();
rollback;
