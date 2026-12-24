-- When a purchase was recorded decides who shares its instalments (ADR-0014). As for expenses, it
-- survives a deletion that is taken back. Versions that do not send it get the time of the insert.
grant insert (created_at), update (created_at) on table public.installment_plans to authenticated;

create function private.keep_created_at()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
begin
    new.created_at := case
        when tg_op = 'UPDATE' then old.created_at
        else least(coalesce(new.created_at, now()), now())
    end;
    return new;
end;
$$;

revoke all on function private.keep_created_at() from public;

create trigger installment_plans_keep_created_at
    before insert or update on public.installment_plans
    for each row execute function private.keep_created_at();
