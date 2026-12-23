-- Bills that come once a year.
begin;
create extension if not exists pgtap with schema extensions;

select plan(4);

insert into auth.users (id, email, aud, role) values
    ('11111111-1111-4111-8111-111111111111', 'alice@example.test', 'authenticated', 'authenticated');

create temporary table ctx (household_id uuid) on commit drop;
grant all on ctx to authenticated;

set local role authenticated;
select set_config(
    'request.jwt.claims',
    '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}',
    true
);
insert into ctx select id from public.create_household('Yılmaz Ailesi');

select lives_ok(
    $$insert into public.subscriptions
          (id, household_id, name, amount_kurus, day, month, symbol, started_on)
      select '44444444-4444-4444-8444-444444444444', household_id, 'Kasko', 1200000, 15, 3,
             'car', current_date from ctx$$,
    'a member adds a yearly bill');

select is(
    (public.household_snapshot() -> 'subscriptions' -> 0 ->> 'month')::int, 3,
    'the snapshot has its month');

-- What version 1.0 sends: every column it knows, and no month.
update public.subscriptions set amount_kurus = 1300000, day = 16
where id = '44444444-4444-4444-8444-444444444444';
select is(
    (select month from public.subscriptions
     where id = '44444444-4444-4444-8444-444444444444')::int, 3,
    'an earlier version does not turn it into a monthly bill');

select throws_ok(
    $$update public.subscriptions set month = 13$$, '23514', null,
    'there is no thirteenth month');

select * from finish();
rollback;
