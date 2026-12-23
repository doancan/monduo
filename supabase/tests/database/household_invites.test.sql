-- Inviting, joining, leaving and roles (FR-004, FR-005, FR-006).
begin;
create extension if not exists pgtap with schema extensions;

select plan(24);

insert into auth.users (id, email, aud, role) values
    ('11111111-1111-4111-8111-111111111111', 'alice@example.test', 'authenticated', 'authenticated'),
    ('22222222-2222-4222-8222-222222222222', 'bora@example.test', 'authenticated', 'authenticated'),
    ('33333333-3333-4333-8333-333333333333', 'cem@example.test', 'authenticated', 'authenticated');

create temporary table ctx (code text, old_code text) on commit drop;
insert into ctx default values;
grant all on ctx to authenticated;
create function pg_temp.act_as(who uuid) returns void language sql as $$
    select set_config('request.jwt.claims',
        json_build_object('sub', who, 'role', 'authenticated')::text, true);
$$;

set local role authenticated;
select pg_temp.act_as('11111111-1111-4111-8111-111111111111');
select lives_ok($$ select public.create_household('Ev') $$, 'Alice creates a household');
select lives_ok($$ update ctx set old_code = (select code from public.create_invite()) $$,
    'an owner creates a code');
select lives_ok($$ update ctx set code = (select code from public.create_invite()) $$,
    'and another one');
select matches((select code from ctx), '^[2-9A-HJ-NP-Z]{8}$', 'codes are eight clear characters');
select throws_ok($$ select * from public.household_invites $$, '42501', null,
    'the invites cannot be read');
reset role;
select is(
    (select count(*)::int from public.household_invites i, ctx where i.code_hash = ctx.code), 0,
    'the code itself is not stored');
set local role authenticated;

select pg_temp.act_as('22222222-2222-4222-8222-222222222222');
select throws_ok($$ select public.create_invite() $$, '42501', null,
    'somebody without a household cannot invite');
select is(public.accept_invite('YANLISKD', 'Bora'), null, 'an unknown code joins nothing');
select is(public.accept_invite((select old_code from ctx), 'Bora'), null,
    'a replaced code joins nothing');
select isnt(
    public.accept_invite(
        lower(substr((select code from ctx), 1, 4)) || ' - ' || substr((select code from ctx), 5),
        ' Bora '),
    null, 'the code works in any case and spacing');
select is((select display_name from public.household_members where role = 'member'), 'Bora',
    'the new member has a name');
select throws_ok($$ select public.create_invite() $$, '42501', null, 'a member cannot invite');
select throws_ok($$ select public.accept_invite('YANLISKD', 'Bora') $$, 'HM001', null,
    'nobody joins twice');
select throws_ok($$ select public.set_member_role('22222222-2222-4222-8222-222222222222', 'owner') $$,
    '42501', null, 'a member cannot change roles');
select throws_ok($$ select public.remove_member('11111111-1111-4111-8111-111111111111') $$,
    '42501', null, 'a member cannot remove others');

select pg_temp.act_as('33333333-3333-4333-8333-333333333333');
select is(public.accept_invite((select code from ctx), 'Cem'), null, 'a code works once');
do $$ begin
    for i in 1..9 loop perform public.accept_invite('YANLISKD', 'Cem'); end loop;
end $$;
select throws_ok($$ select public.accept_invite('YANLISKD', 'Cem') $$, 'HM003', null,
    'guessing is cut off after ten attempts');

select pg_temp.act_as('11111111-1111-4111-8111-111111111111');
select throws_ok($$ select public.leave_household() $$, 'HM002', null,
    'the only owner cannot leave others behind');
select throws_ok($$ select public.set_member_role('11111111-1111-4111-8111-111111111111', 'member') $$,
    'HM002', null, 'nor step down');
select throws_ok($$ select public.remove_member('33333333-3333-4333-8333-333333333333') $$,
    '42501', null, 'people of other households cannot be removed');
select lives_ok($$ select public.set_member_role('22222222-2222-4222-8222-222222222222', 'owner') $$,
    'an owner promotes a member');
select lives_ok($$ select public.leave_household() $$, 'and can then leave');

select pg_temp.act_as('22222222-2222-4222-8222-222222222222');
select lives_ok($$ select public.leave_household() $$, 'the last member leaves');
reset role;
select is((select count(*)::int from public.households), 0, 'and the household is gone');

select * from finish();
rollback;
