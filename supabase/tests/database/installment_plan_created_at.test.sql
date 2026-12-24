-- When a purchase was recorded decides who shares its instalments.
begin;
create extension if not exists pgtap with schema extensions;

select plan(5);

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

-- As version 1.0 sends it.
insert into public.installment_plans
    (id, household_id, title, card, monthly_kurus, total_count, started_on, visibility)
select '44444444-4444-4444-8444-444444444441', household_id, 'Telefon', 'Kart', 100, 6,
    current_date, 'household' from ctx;
select is((select created_at from public.installment_plans where title = 'Telefon'), now(),
    'an earlier version need not send it');

insert into public.installment_plans
    (id, household_id, title, card, monthly_kurus, total_count, started_on, visibility, created_at)
select '44444444-4444-4444-8444-444444444442', household_id, 'Fırın', 'Kart', 100, 6,
    current_date, 'household', '2026-12-02' from ctx;
select is((select created_at from public.installment_plans where title = 'Fırın'),
    '2026-12-02'::timestamptz, 'a purchase taken back keeps when it was recorded');

update public.installment_plans set created_at = '2020-01-01', monthly_kurus = 200
where title = 'Fırın';
select is((select created_at from public.installment_plans where title = 'Fırın'),
    '2026-12-02'::timestamptz, 'an edit does not change it');

insert into public.installment_plans
    (id, household_id, title, card, monthly_kurus, total_count, started_on, visibility, created_at)
select '44444444-4444-4444-8444-444444444443', household_id, 'Dolap', 'Kart', 100, 6,
    current_date, 'household', null from ctx;
select is((select created_at from public.installment_plans where title = 'Dolap'), now(),
    'a missing time is now');

select ok(
    (select bool_and(plan ? 'created_at')
     from jsonb_array_elements(public.household_snapshot() -> 'installments') plan),
    'the snapshot has it');

select * from finish();
rollback;
