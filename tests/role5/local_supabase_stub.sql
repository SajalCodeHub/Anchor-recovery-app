-- Minimal stand-in for Supabase's auth schema so the team's SQL can be
-- tested on a plain local PostgreSQL (15+). NOT for the real Supabase
-- project, which already has all of this.

create extension if not exists pgcrypto;

do $$ begin
    if not exists (select 1 from pg_roles where rolname = 'authenticated') then
        create role authenticated nologin;
    end if;
    if not exists (select 1 from pg_roles where rolname = 'anon') then
        create role anon nologin;
    end if;
end $$;

create schema if not exists auth;

create table if not exists auth.users (
    id    uuid primary key default gen_random_uuid(),
    email text unique
);

-- Same behaviour as Supabase: the signed-in user's id from the JWT claims.
create or replace function auth.uid()
returns uuid
language sql
stable
as $$
    select nullif(
        coalesce(current_setting('request.jwt.claim.sub', true),
                 (nullif(current_setting('request.jwt.claims', true), '')::jsonb ->> 'sub')),
        '')::uuid
$$;

grant usage on schema auth to authenticated, anon;
grant execute on function auth.uid() to authenticated, anon;
grant usage on schema public to authenticated, anon;

-- Supabase grants table privileges by default; RLS decides which rows.
alter default privileges in schema public
    grant select, insert, update, delete on tables to authenticated;
alter default privileges in schema public
    grant usage, select on sequences to authenticated;
