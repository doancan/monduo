-- Deletes a user for good, together with a household nobody else belongs to (FR-007).
-- Called only by the delete-account Edge Function, which first confirms Apple users with Apple.
create function public.delete_account(target uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
    home uuid;
begin
    -- The lock create_household takes, so a household cannot appear halfway through.
    perform pg_advisory_xact_lock(hashtextextended(target::text, 0));

    for home in
        select m.household_id
        from public.household_members m
        where m.user_id = target
        order by m.household_id
    loop
        -- Members leaving at the same time wait here, so the last one sees an empty household.
        perform 1 from public.households h where h.id = home for update;

        if not exists (
            select 1
            from public.household_members m
            where m.household_id = home and m.user_id <> target
        ) then
            delete from public.households h where h.id = home;
        elsif not exists (
            select 1
            from public.household_members m
            where m.household_id = home and m.user_id <> target and m.role = 'owner'
        ) then
            raise exception 'transfer the household before deleting its only owner'
                using errcode = 'HM002';
        end if;
    end loop;

    -- Memberships and sessions cascade; shared rows stay and lose their author.
    delete from auth.users u where u.id = target;
end;
$$;

revoke all on function public.delete_account(uuid) from public, anon, authenticated;
grant execute on function public.delete_account(uuid) to service_role;
