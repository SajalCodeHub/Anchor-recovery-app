-- =====================================================================
-- Anchor | Role 5: Anonymous Support Feed
-- File 09: feed_posts, feed_replies, feed_reactions, feed_reports,
--          RLS, feed_timeline view
-- Run AFTER 01 (Kenny: profiles, pseudonyms, pseudonym_directory).
-- Safe to run more than once.
--
-- Privacy design (with Kenny's file 01):
--   every feed table references pseudonyms(id), never profiles(id).
--   pseudonyms.user_id is visible only to its owner (Kenny's RLS), and
--   handles come from pseudonym_directory (id + handle only), so no feed
--   query can link a post back to a person.
--   Deleting an account cascades profiles -> pseudonyms -> all feed rows.
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1. TABLES
-- ---------------------------------------------------------------------
create table if not exists public.feed_posts (
    id          uuid primary key default gen_random_uuid(),
    author_id   uuid not null references public.pseudonyms (id) on delete cascade,
    body        text not null check (char_length(body) between 1 and 1000),
    is_hidden   boolean not null default false,  -- moderation only
    -- Rounded to the minute so exact timing can't be matched to other data.
    created_at  timestamptz not null default date_trunc('minute', now())
);
create index if not exists feed_posts_timeline_idx
    on public.feed_posts (created_at desc) where not is_hidden;
create index if not exists feed_posts_author_idx
    on public.feed_posts (author_id);

create table if not exists public.feed_replies (
    id          uuid primary key default gen_random_uuid(),
    post_id     uuid not null references public.feed_posts (id) on delete cascade,
    author_id   uuid not null references public.pseudonyms (id) on delete cascade,
    body        text not null check (char_length(body) between 1 and 500),
    created_at  timestamptz not null default date_trunc('minute', now())
);
create index if not exists feed_replies_post_idx
    on public.feed_replies (post_id, created_at);

create table if not exists public.feed_reactions (
    post_id      uuid not null references public.feed_posts (id) on delete cascade,
    pseudonym_id uuid not null references public.pseudonyms (id) on delete cascade,
    reaction     text not null check (reaction in ('support', 'strength', 'proud')),
    created_at   timestamptz not null default now(),
    primary key (post_id, pseudonym_id, reaction)
);

create table if not exists public.feed_reports (
    post_id      uuid not null references public.feed_posts (id) on delete cascade,
    reporter_id  uuid not null references public.pseudonyms (id) on delete cascade,
    reason       text not null check (reason in ('harmful', 'spam', 'identifying_info', 'crisis')),
    created_at   timestamptz not null default now(),
    primary key (post_id, reporter_id)
);

-- ---------------------------------------------------------------------
-- 2. HELPER: the caller's own pseudonym id (null if signed out).
-- Reads Kenny's pseudonyms table under the caller's RLS, which only
-- ever returns the caller's own row.
-- ---------------------------------------------------------------------
create or replace function public.my_pseudonym_id()
returns uuid
language sql
stable
security invoker
set search_path = ''
as $$
    select id from public.pseudonyms where user_id = (select auth.uid())
$$;

revoke all on function public.my_pseudonym_id() from public, anon;
grant execute on function public.my_pseudonym_id() to authenticated;

-- ---------------------------------------------------------------------
-- 3. ROW-LEVEL SECURITY
-- ---------------------------------------------------------------------
alter table public.feed_posts     enable row level security;
alter table public.feed_replies   enable row level security;
alter table public.feed_reactions enable row level security;
alter table public.feed_reports   enable row level security;

-- Posts: everyone sees visible posts; authors also see their own hidden ones.
drop policy if exists feed_posts_select on public.feed_posts;
create policy feed_posts_select on public.feed_posts
    for select to authenticated
    using (not is_hidden or author_id = (select public.my_pseudonym_id()));

-- Post only as yourself, and you can't pre-hide.
drop policy if exists feed_posts_insert_own on public.feed_posts;
create policy feed_posts_insert_own on public.feed_posts
    for insert to authenticated
    with check (author_id = (select public.my_pseudonym_id()) and not is_hidden);

-- Edit own visible posts; can't un-hide a moderated post.
drop policy if exists feed_posts_update_own on public.feed_posts;
create policy feed_posts_update_own on public.feed_posts
    for update to authenticated
    using (author_id = (select public.my_pseudonym_id()) and not is_hidden)
    with check (author_id = (select public.my_pseudonym_id()) and not is_hidden);

drop policy if exists feed_posts_delete_own on public.feed_posts;
create policy feed_posts_delete_own on public.feed_posts
    for delete to authenticated
    using (author_id = (select public.my_pseudonym_id()));

-- Replies: visible when the parent post is visible to you.
drop policy if exists feed_replies_select on public.feed_replies;
create policy feed_replies_select on public.feed_replies
    for select to authenticated
    using (exists (select 1 from public.feed_posts p where p.id = feed_replies.post_id));

drop policy if exists feed_replies_insert_own on public.feed_replies;
create policy feed_replies_insert_own on public.feed_replies
    for insert to authenticated
    with check (
        author_id = (select public.my_pseudonym_id())
        and exists (select 1 from public.feed_posts p where p.id = feed_replies.post_id)
    );

drop policy if exists feed_replies_delete_own on public.feed_replies;
create policy feed_replies_delete_own on public.feed_replies
    for delete to authenticated
    using (author_id = (select public.my_pseudonym_id()));

-- Reactions: readable on visible posts; add/remove only your own.
drop policy if exists feed_reactions_select on public.feed_reactions;
create policy feed_reactions_select on public.feed_reactions
    for select to authenticated
    using (exists (select 1 from public.feed_posts p where p.id = feed_reactions.post_id));

drop policy if exists feed_reactions_insert_own on public.feed_reactions;
create policy feed_reactions_insert_own on public.feed_reactions
    for insert to authenticated
    with check (
        pseudonym_id = (select public.my_pseudonym_id())
        and exists (select 1 from public.feed_posts p where p.id = feed_reactions.post_id)
    );

drop policy if exists feed_reactions_delete_own on public.feed_reactions;
create policy feed_reactions_delete_own on public.feed_reactions
    for delete to authenticated
    using (pseudonym_id = (select public.my_pseudonym_id()));

-- Reports: reporters see only their own; the team reviews with the service role.
drop policy if exists feed_reports_select_own on public.feed_reports;
create policy feed_reports_select_own on public.feed_reports
    for select to authenticated
    using (reporter_id = (select public.my_pseudonym_id()));

drop policy if exists feed_reports_insert_own on public.feed_reports;
create policy feed_reports_insert_own on public.feed_reports
    for insert to authenticated
    with check (
        reporter_id = (select public.my_pseudonym_id())
        and exists (select 1 from public.feed_posts p where p.id = feed_reports.post_id)
    );

-- ---------------------------------------------------------------------
-- 4. FEED TIMELINE VIEW (what the Community page reads)
-- security_invoker: the caller's RLS applies to posts/replies/reactions.
-- Handles come from Kenny's pseudonym_directory. No user_id is exposed.
-- ---------------------------------------------------------------------
drop view if exists public.feed_timeline;
create view public.feed_timeline
with (security_invoker = true)
as
select
    p.id,
    p.body,
    p.created_at,
    d.handle                                                   as author_handle,
    (p.author_id = public.my_pseudonym_id())                   as is_mine,
    (select count(*) from public.feed_replies r where r.post_id = p.id)::int    as reply_count,
    (select count(*) from public.feed_reactions x
       where x.post_id = p.id and x.reaction = 'support')::int                  as support_count,
    (select count(*) from public.feed_reactions x
       where x.post_id = p.id and x.reaction = 'strength')::int                 as strength_count,
    (select count(*) from public.feed_reactions x
       where x.post_id = p.id and x.reaction = 'proud')::int                    as proud_count,
    array(select x.reaction from public.feed_reactions x
          where x.post_id = p.id and x.pseudonym_id = public.my_pseudonym_id()) as my_reactions
from public.feed_posts p
join public.pseudonym_directory d on d.id = p.author_id
where not p.is_hidden;

revoke all on public.feed_timeline from anon;
grant select on public.feed_timeline to authenticated;

-- Replies with handles, for the expanded post.
drop view if exists public.feed_reply_list;
create view public.feed_reply_list
with (security_invoker = true)
as
select r.id, r.post_id, r.body, r.created_at, d.handle as author_handle,
       (r.author_id = public.my_pseudonym_id()) as is_mine
from public.feed_replies r
join public.pseudonym_directory d on d.id = r.author_id;

revoke all on public.feed_reply_list from anon;
grant select on public.feed_reply_list to authenticated;
