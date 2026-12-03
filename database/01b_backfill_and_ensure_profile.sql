-- =====================================================================
-- Anchor | Role 1: 01b  Backfill + self-healing profile creation
-- Run in the Supabase SQL Editor AFTER 01_auth_profiles_rls.sql.
-- Safe to run more than once.
-- =====================================================================

-- 1. BACKFILL: users created before the signup trigger existed
--    (profiles first, because pseudonyms references profiles)
insert into public.profiles (id)
select u.id from auth.users u
where not exists (select 1 from public.profiles p where p.id = u.id);

insert into public.pseudonyms (user_id, handle)
select u.id, 'Anchor_' || substr(md5(random()::text || u.id::text), 1, 8)
from auth.users u
where not exists (select 1 from public.pseudonyms n where n.user_id = u.id);

-- 2. SELF-HEAL: the app calls this if a logged-in user has no profile.
--    It can only ever create rows for the caller (auth.uid()).
create or replace function public.ensure_profile()
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
    uid uuid := auth.uid();
begin
    if uid is null then
        raise exception 'not authenticated';
    end if;
    insert into public.profiles (id) values (uid) on conflict (id) do nothing;
    insert into public.pseudonyms (user_id, handle)
    values (uid, 'Anchor_' || substr(md5(random()::text || uid::text), 1, 8))
    on conflict (user_id) do nothing;
end;
$$;

revoke all on function public.ensure_profile() from public, anon;
grant execute on function public.ensure_profile() to authenticated;

-- 3. CHECK: both should return 0 rows
-- select u.id from auth.users u left join public.profiles   p on p.id = u.id      where p.id is null;
-- select u.id from auth.users u left join public.pseudonyms n on n.user_id = u.id where n.user_id is null;
