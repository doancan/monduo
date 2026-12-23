-- Joining, leaving and roles (FR-004, FR-005, FR-006).

create table public.household_invites (
    id uuid primary key default gen_random_uuid(),
    household_id uuid not null unique references public.households (id) on delete cascade,
    -- SHA-256 of the code; the code itself is shown once and never stored.
    code_hash text not null unique,
    created_by uuid references auth.users (id) on delete set null,
    expires_at timestamptz not null default now() + interval '72 hours'
);

-- Reached only through the functions below.
alter table public.household_invites enable row level security;
revoke all on table public.household_invites from anon, authenticated;

create table private.invite_attempts (
    user_id uuid not null references auth.users (id) on delete cascade,
    attempted_at timestamptz not null default now()
);
create index invite_attempts_user_id_idx on private.invite_attempts (user_id, attempted_at);
revoke all on table private.invite_attempts from public, anon, authenticated;

create function private.role_in(target_household uuid, target_user uuid)
returns public.household_role
language sql
stable
security definer
set search_path = ''
as $$
    select m.role
    from public.household_members m
    where m.household_id = target_household and m.user_id = target_user;
$$;

create function private.invite_hash(code text)
returns text
language sql
immutable
set search_path = ''
as $$
    -- Case, spaces and dashes do not matter when typing a code.
    select encode(sha256(convert_to(
        upper(regexp_replace(code, '[^0-9A-Za-z]', '', 'g')), 'UTF8')), 'hex');
$$;

-- Removes one member under a lock on the household. The last person takes the household along;
-- the only owner of a shared one is refused.
create function private.leave_household(home uuid, target uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
    perform 1 from public.households h where h.id = home for update;

    if not exists (
        select 1 from public.household_members m
        where m.household_id = home and m.user_id <> target
    ) then
        delete from public.households h where h.id = home;
    elsif not exists (
        select 1 from public.household_members m
        where m.household_id = home and m.user_id <> target and m.role = 'owner'
    ) then
        raise exception 'transfer the household before its only owner leaves'
            using errcode = 'HM002';
    else
        delete from public.household_members m
        where m.household_id = home and m.user_id = target;
    end if;
end;
$$;

revoke all on function private.role_in(uuid, uuid) from public;
revoke all on function private.invite_hash(text) from public;
revoke all on function private.leave_household(uuid, uuid) from public;

create or replace function public.delete_account(target uuid)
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
        select m.household_id from public.household_members m
        where m.user_id = target order by m.household_id
    loop
        perform private.leave_household(home, target);
    end loop;
    -- Sessions cascade; shared rows stay and lose their author.
    delete from auth.users u where u.id = target;
end;
$$;

-- Replaces an earlier unused code, so at most one works at a time.
create function public.create_invite()
returns table (code text, expires_at timestamptz)
language plpgsql
security definer
set search_path = ''
as $$
declare
    home uuid;
    fresh text := '';
    random bytea;
    -- 32 characters without the ones people mix up (0/O, 1/I).
    alphabet constant text := '23456789ABCDEFGHJKLMNPQRSTUVWXYZ';
begin
    select m.household_id into home
    from public.household_members m
    where m.user_id = (select auth.uid()) and m.role in ('owner', 'admin');
    if home is null then
        raise exception 'only owners and admins invite' using errcode = '42501';
    end if;

    -- Bytes 0–5 and 9–10 of a version 4 UUID are entirely random.
    random := uuid_send(gen_random_uuid());
    for place in 0..7 loop
        fresh := fresh || substr(
            alphabet,
            get_byte(random, case when place < 6 then place else place + 3 end) % 32 + 1,
            1);
    end loop;

    return query
        insert into public.household_invites as i (household_id, code_hash, created_by)
        values (home, private.invite_hash(fresh), (select auth.uid()))
        on conflict (household_id) do update
            set code_hash = excluded.code_hash,
                created_by = excluded.created_by,
                expires_at = excluded.expires_at
        returning fresh, i.expires_at;
end;
$$;

-- Null for a code that is unknown, used or expired: the caller cannot tell which.
create function public.accept_invite(invite_code text, member_name text)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
    caller uuid := auth.uid();
    home uuid;
begin
    if caller is null then
        raise exception 'authentication required' using errcode = '42501';
    end if;
    perform pg_advisory_xact_lock(hashtextextended(caller::text, 0));

    if exists (select 1 from public.household_members m where m.user_id = caller) then
        raise exception 'user already belongs to a household' using errcode = 'HM001';
    end if;

    delete from private.invite_attempts a where a.attempted_at < now() - interval '1 hour';
    if (select count(*) from private.invite_attempts a where a.user_id = caller) >= 10 then
        raise exception 'too many attempts' using errcode = 'HM003';
    end if;
    insert into private.invite_attempts (user_id) values (caller);

    delete from public.household_invites i
    where i.code_hash = private.invite_hash(invite_code) and i.expires_at > now()
    returning i.household_id into home;
    if home is null then
        return null;
    end if;

    insert into public.household_members (household_id, user_id, role, display_name)
    values (home, caller, 'member', nullif(btrim(member_name), ''));
    return home;
end;
$$;

create function public.leave_household()
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
    caller uuid := auth.uid();
    home uuid;
begin
    if caller is null then
        raise exception 'authentication required' using errcode = '42501';
    end if;
    perform pg_advisory_xact_lock(hashtextextended(caller::text, 0));
    for home in select m.household_id from public.household_members m where m.user_id = caller loop
        perform private.leave_household(home, caller);
    end loop;
end;
$$;

create function public.remove_member(target uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
    home uuid;
begin
    select m.household_id into home
    from public.household_members m
    where m.user_id = (select auth.uid()) and m.role = 'owner';
    if home is null or target = (select auth.uid())
        or private.role_in(home, target) is null then
        raise exception 'only an owner removes another member' using errcode = '42501';
    end if;
    perform private.leave_household(home, target);
end;
$$;

create function public.set_member_role(target uuid, new_role public.household_role)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
    home uuid;
begin
    select m.household_id into home
    from public.household_members m
    where m.user_id = (select auth.uid()) and m.role = 'owner';
    if home is null then
        raise exception 'only an owner changes roles' using errcode = '42501';
    end if;
    perform 1 from public.households h where h.id = home for update;

    update public.household_members m
    set role = new_role
    where m.household_id = home and m.user_id = target;

    if not exists (
        select 1 from public.household_members m where m.household_id = home and m.role = 'owner'
    ) then
        raise exception 'a household needs an owner' using errcode = 'HM002';
    end if;
end;
$$;

revoke all on function public.create_invite() from public, anon;
revoke all on function public.accept_invite(text, text) from public, anon;
revoke all on function public.leave_household() from public, anon;
revoke all on function public.remove_member(uuid) from public, anon;
revoke all on function public.set_member_role(uuid, public.household_role) from public, anon;
grant execute on function public.create_invite() to authenticated;
grant execute on function public.accept_invite(text, text) to authenticated;
grant execute on function public.leave_household() to authenticated;
grant execute on function public.remove_member(uuid) to authenticated;
grant execute on function public.set_member_role(uuid, public.household_role) to authenticated;
