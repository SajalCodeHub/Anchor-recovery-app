-- =====================================================================
-- Anchor | Role 5: Journaling & Search
-- File 08: trigger_categories, journal_entries, RLS, search_journal()
-- Run in the Supabase SQL Editor AFTER 01 (Kenny: profiles) and
-- 02/07 (Sahar: recovery_goals + its RLS). Safe to run more than once.
-- Follows the team convention in 01_auth_profiles_rls.sql:
--   user_id uuid not null default auth.uid() references profiles(id)
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1. TRIGGER CATEGORIES (global lookup; keeps journal_entries in 3NF)
-- ---------------------------------------------------------------------
create table if not exists public.trigger_categories (
    id          smallint generated always as identity primary key,
    name        text not null unique check (char_length(name) between 1 and 50),
    description text check (char_length(description) <= 200),
    is_active   boolean not null default true
);

insert into public.trigger_categories (name, description) values
    ('Stress',             'Work, school, money or other pressure'),
    ('Loneliness',         'Feeling isolated or disconnected'),
    ('Boredom',            'Unstructured time with nothing to do'),
    ('Social pressure',    'Being around others who are using or encouraging it'),
    ('Conflict',           'Arguments or tension with someone'),
    ('Celebration',        'Parties, holidays, good news'),
    ('Tiredness',          'Low energy, poor sleep'),
    ('Places and cues',    'A location, smell, song or routine linked to the habit'),
    ('Difficult emotions', 'Sadness, anger, shame, anxiety'),
    ('Other',              'Anything that does not fit above')
on conflict (name) do nothing;

-- ---------------------------------------------------------------------
-- 2. JOURNAL ENTRIES (private to the owner)
-- Fixed, filterable fields are columns; optional, varying details are
-- JSONB. Expected keys in details (all optional):
--   location text, people text[], coping_used text[],
--   urge_resisted boolean, duration_min integer
-- stress_level (0-10) is the structured measurement Role 3 (Trends)
-- uses for stress curves. Role 3 must never read title/body/details.
-- ---------------------------------------------------------------------
create table if not exists public.journal_entries (
    id                  uuid primary key default gen_random_uuid(),
    user_id             uuid not null default auth.uid()
                          references public.profiles (id) on delete cascade,
    goal_id             uuid references public.recovery_goals (goal_id) on delete set null,
    entry_date          date not null default current_date,
    title               text check (char_length(title) <= 150),
    body                text not null check (char_length(body) between 1 and 10000),
    stress_level        smallint check (stress_level between 0 and 10),
    trigger_category_id smallint references public.trigger_categories (id) on delete set null,
    tags                text[] not null default '{}' check (cardinality(tags) <= 20),
    details             jsonb not null default '{}'::jsonb
                          check (jsonb_typeof(details) = 'object'),
    created_at          timestamptz not null default now(),
    updated_at          timestamptz not null default now(),

    -- Full-text search document, kept in sync by Postgres.
    -- Weights: title (A) > body (B) > location (C).
    search_vector tsvector generated always as (
        setweight(to_tsvector('english', coalesce(title, '')), 'A') ||
        setweight(to_tsvector('english', body), 'B') ||
        setweight(to_tsvector('english', coalesce(details ->> 'location', '')), 'C')
    ) stored
);

create index if not exists journal_entries_search_idx
    on public.journal_entries using gin (search_vector);
create index if not exists journal_entries_details_idx
    on public.journal_entries using gin (details jsonb_path_ops);
create index if not exists journal_entries_tags_idx
    on public.journal_entries using gin (tags);
create index if not exists journal_entries_user_date_idx
    on public.journal_entries (user_id, entry_date desc, created_at desc);

-- updated_at: reuses Kenny's touch_updated_at() from file 01.
drop trigger if exists journal_entries_touch on public.journal_entries;
create trigger journal_entries_touch
    before update on public.journal_entries
    for each row execute function public.touch_updated_at();

-- ---------------------------------------------------------------------
-- 3. ROW-LEVEL SECURITY
-- ---------------------------------------------------------------------
alter table public.trigger_categories enable row level security;
alter table public.journal_entries    enable row level security;

drop policy if exists trigger_categories_read on public.trigger_categories;
create policy trigger_categories_read on public.trigger_categories
    for select to authenticated
    using (is_active);

drop policy if exists journal_entries_select_own on public.journal_entries;
create policy journal_entries_select_own on public.journal_entries
    for select to authenticated
    using (user_id = (select auth.uid()));

-- Insert/update: also check that a linked goal belongs to the same user.
drop policy if exists journal_entries_insert_own on public.journal_entries;
create policy journal_entries_insert_own on public.journal_entries
    for insert to authenticated
    with check (
        user_id = (select auth.uid())
        and (goal_id is null or exists (
            select 1 from public.recovery_goals g
            where g.goal_id = journal_entries.goal_id
              and g.user_id = (select auth.uid())))
    );

drop policy if exists journal_entries_update_own on public.journal_entries;
create policy journal_entries_update_own on public.journal_entries
    for update to authenticated
    using (user_id = (select auth.uid()))
    with check (
        user_id = (select auth.uid())
        and (goal_id is null or exists (
            select 1 from public.recovery_goals g
            where g.goal_id = journal_entries.goal_id
              and g.user_id = (select auth.uid())))
    );

drop policy if exists journal_entries_delete_own on public.journal_entries;
create policy journal_entries_delete_own on public.journal_entries
    for delete to authenticated
    using (user_id = (select auth.uid()));

-- ---------------------------------------------------------------------
-- 4. SEARCH (callable from the app: supabase.rpc('search_journal', {...}))
-- SECURITY INVOKER: runs as the caller, so RLS limits it to their entries.
-- q accepts what people type: two words, "a phrase", -exclude, a or b.
-- Empty / null / stopword-only q lists entries newest first.
-- ---------------------------------------------------------------------
create or replace function public.search_journal(
    q           text     default null,
    from_date   date     default null,
    to_date     date     default null,
    category_id smallint default null,
    tag         text     default null,
    max_results integer  default 50
)
returns table (
    id                  uuid,
    entry_date          date,
    title               text,
    snippet             text,
    stress_level        smallint,
    trigger_category_id smallint,
    tags                text[],
    rank                real
)
language sql
stable
security invoker
set search_path = ''
as $$
    with query as (
        select websearch_to_tsquery('english', coalesce(q, '')) as tsq
    )
    select
        j.id,
        j.entry_date,
        j.title,
        case when numnode(query.tsq) = 0 then left(j.body, 160)
             else ts_headline('english', j.body, query.tsq,
                  'MaxFragments=2, MinWords=5, MaxWords=20, StartSel=<mark>, StopSel=</mark>')
        end,
        j.stress_level,
        j.trigger_category_id,
        j.tags,
        ts_rank(j.search_vector, query.tsq)
    from public.journal_entries j, query
    where (numnode(query.tsq) = 0 or j.search_vector @@ query.tsq)
      and (from_date   is null or j.entry_date >= from_date)
      and (to_date     is null or j.entry_date <= to_date)
      and (category_id is null or j.trigger_category_id = category_id)
      and (tag         is null or j.tags @> array[tag])
    order by ts_rank(j.search_vector, query.tsq) desc, j.entry_date desc, j.created_at desc
    limit least(greatest(coalesce(max_results, 50), 1), 200);
$$;

revoke all on function public.search_journal(text, date, date, smallint, text, integer) from public, anon;
grant execute on function public.search_journal(text, date, date, smallint, text, integer) to authenticated;
