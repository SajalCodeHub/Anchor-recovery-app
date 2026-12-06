-- Role 5 tests: journal CRUD, privacy (RLS), search, and anonymous feed.
-- Runs against the team schema: Kenny 01/01b, Sahar 02-07, Role 5 08-10.
-- Run with tests/role5/run_local.sh. Each test prints NOTICE: PASS ...;
-- any failure stops the script. Everything rolls back at the end.

\set ON_ERROR_STOP 1
\set A '11111111-1111-1111-1111-111111111111'
\set B '22222222-2222-2222-2222-222222222222'
\set C '33333333-3333-3333-3333-333333333333'

begin;

-- A third user for the new-user and account-deletion tests
-- (Kenny's signup trigger gives them a profile + pseudonym).
insert into auth.users (id, email) values (:'C', 'demo.c@example.test');

-- =========================================================================
-- JOURNAL: privacy and CRUD
-- =========================================================================
set role authenticated;
select set_config('request.jwt.claim.sub', :'A', false);

do $$ begin
    assert (select count(*) from public.journal_entries) = 5, 'A should see exactly her 5 entries';
    raise notice 'PASS J1  user A sees only her own 5 journal entries';
end $$;

select set_config('request.jwt.claim.sub', :'B', false);
do $$ begin
    assert (select count(*) from public.journal_entries) = 2, 'B should see 2 entries';
    assert not exists (select 1 from public.journal_entries
                       where id = 'e0000000-0000-0000-0000-000000000001'),
           'B must not see A''s entry even by id';
    raise notice 'PASS J2  user B sees only his 2 entries and cannot fetch A''s by id';
end $$;

select set_config('request.jwt.claim.sub', :'A', false);
do $$
declare new_id uuid;
begin
    -- user_id is left out on purpose: it defaults to auth.uid().
    insert into public.journal_entries (title, body, stress_level, tags, details)
    values ('Test entry', 'Felt a craving at the gym but did breathing exercises.',
            5, array['gym'], '{"location": "gym", "urge_resisted": true}')
    returning id into new_id;
    assert (select user_id from public.journal_entries where id = new_id) = auth.uid();
    assert (select details ->> 'location' from public.journal_entries where id = new_id) = 'gym';
    raise notice 'PASS J3  insert with JSONB details; user_id defaults to the signed-in user';
end $$;

do $$ begin
    insert into public.journal_entries (user_id, body)
    values ('22222222-2222-2222-2222-222222222222', 'Pretending to be B');
    raise exception 'FAIL J4 inserted an entry for another user';
exception when insufficient_privilege then
    raise notice 'PASS J4  cannot create an entry owned by another user (RLS)';
end $$;

do $$ begin
    insert into public.journal_entries (goal_id, body)
    values ('bbbbbbbb-0000-0000-0000-000000000001', 'Linking B''s goal');
    raise exception 'FAIL J5 linked another user''s goal';
exception when insufficient_privilege then
    raise notice 'PASS J5  cannot link an entry to another user''s goal (RLS)';
end $$;

do $$ begin
    insert into public.journal_entries (body, stress_level) values ('Too stressed', 11);
    raise exception 'FAIL J6 accepted stress_level 11';
exception when check_violation then
    raise notice 'PASS J6  rejects stress_level outside 0-10';
end $$;

do $$ begin
    insert into public.journal_entries (body) values ('');
    raise exception 'FAIL J7 accepted empty body';
exception when check_violation then
    raise notice 'PASS J7  rejects an empty body';
end $$;

do $$ begin
    insert into public.journal_entries (body, details) values ('Bad details', '["not", "an", "object"]');
    raise exception 'FAIL J8 accepted a JSON array for details';
exception when check_violation then
    raise notice 'PASS J8  rejects details that are not a JSON object';
end $$;

do $$
declare before_ts timestamptz;
begin
    select updated_at into before_ts from public.journal_entries
    where id = 'e0000000-0000-0000-0000-000000000003';
    perform pg_sleep(0.01);
    update public.journal_entries set title = 'Bored Sunday, kayaking helped'
    where id = 'e0000000-0000-0000-0000-000000000003';
    assert (select updated_at from public.journal_entries
            where id = 'e0000000-0000-0000-0000-000000000003') > before_ts;
    assert exists (select 1 from public.search_journal('kayaking')
                   where id = 'e0000000-0000-0000-0000-000000000003');
    raise notice 'PASS J9  update refreshes updated_at and the search index';
end $$;

select set_config('request.jwt.claim.sub', :'B', false);
do $$
declare n int;
begin
    update public.journal_entries set body = 'hacked' where id = 'e0000000-0000-0000-0000-000000000001';
    get diagnostics n = row_count;
    assert n = 0, 'B should not update A''s entry';
    delete from public.journal_entries where id = 'e0000000-0000-0000-0000-000000000001';
    get diagnostics n = row_count;
    assert n = 0, 'B should not delete A''s entry';
    raise notice 'PASS J10 user B cannot update or delete A''s entries';
end $$;

select set_config('request.jwt.claim.sub', :'A', false);
do $$
declare n int;
begin
    delete from public.journal_entries where id = 'e0000000-0000-0000-0000-000000000005';
    get diagnostics n = row_count;
    assert n = 1;
    raise notice 'PASS J11 user A can delete her own entry';
end $$;

-- =========================================================================
-- SEARCH
-- =========================================================================
do $$ begin
    assert (select id from public.search_journal('craving') limit 1)
           = 'e0000000-0000-0000-0000-000000000001', 'title match should rank first';
    raise notice 'PASS S1  "craving" ranks the title match first';
end $$;

do $$ begin
    assert (select count(*) from public.search_journal('stress')) = 1;
    raise notice 'PASS S2  "stress" returns only A''s matching entry';
end $$;

select set_config('request.jwt.claim.sub', :'B', false);
do $$ begin
    assert not exists (select 1 from public.search_journal('craving'));
    assert (select count(*) from public.search_journal('stress')) = 1;
    raise notice 'PASS S3  search runs under RLS: B never sees A''s entries';
end $$;

select set_config('request.jwt.claim.sub', :'A', false);
do $$ begin
    assert (select count(*) from public.search_journal('walking')) = 1;
    raise notice 'PASS S4  stemming: "walking" finds an entry that says "walk"';
end $$;

do $$ begin
    assert (select count(*) from public.search_journal('"drive home"')) = 1, 'phrase search';
    assert (select count(*) from public.search_journal('weekend -party')) = 0, 'exclusion';
    raise notice 'PASS S5  phrase search and word exclusion';
end $$;

do $$ begin
    assert (select count(*) from public.search_journal('')) = 5;
    assert (select count(*) from public.search_journal('the')) = 5;
    assert (select count(*) from public.search_journal(null)) = 5;
    raise notice 'PASS S6  empty, null and stopword-only queries fall back to listing';
end $$;

do $$ begin
    assert (select count(*) from public.search_journal('', from_date => '2026-10-10', to_date => '2026-10-31')) = 2;
    assert (select count(*) from public.search_journal('',
              category_id => (select id from public.trigger_categories where name = 'Stress'))) = 2;
    assert (select count(*) from public.search_journal('', tag => 'weekend')) = 2;
    raise notice 'PASS S7  date range, category and tag filters';
end $$;

do $$ begin
    assert (select count(*) from public.journal_entries where details @> '{"urge_resisted": false}') = 1;
    assert (select count(*) from public.journal_entries where details -> 'coping_used' ? 'walk') = 1;
    raise notice 'PASS S8  JSONB queries on details (resisted flag, coping list)';
end $$;

do $$ begin
    assert (select snippet from public.search_journal('craving') limit 1) like '%<mark>%';
    raise notice 'PASS S9  results include a highlighted snippet';
end $$;

-- =========================================================================
-- ANONYMOUS FEED (uses Kenny's pseudonyms + pseudonym_directory)
-- =========================================================================
select set_config('request.jwt.claim.sub', :'B', false);
do $$ begin
    assert (select count(*) from public.pseudonyms) = 1, 'B sees only his own pseudonym row';
    assert (select count(*) from public.pseudonym_directory) >= 3, 'directory lists all handles';
    raise notice 'PASS F1  pseudonym owners are private; directory shows handles only';
end $$;

do $$ begin
    assert not exists (select 1 from information_schema.columns
                       where table_schema = 'public' and table_name in ('feed_timeline', 'feed_reply_list')
                         and column_name in ('user_id', 'author_id', 'pseudonym_id'));
    assert (select count(*) from public.feed_timeline) = 2;
    assert (select author_handle from public.feed_timeline
            where id = 'f0000000-0000-0000-0000-000000000001') = 'QuietHarbor';
    raise notice 'PASS F2  timeline shows handles only, no account or pseudonym ids';
end $$;

do $$ begin
    insert into public.feed_posts (author_id, body)
    values ((select id from public.pseudonym_directory where handle = 'QuietHarbor'), 'Posting as someone else');
    raise exception 'FAIL F3 posted as another pseudonym';
exception when insufficient_privilege then
    raise notice 'PASS F3  cannot post under another user''s pseudonym (RLS)';
end $$;

do $$ begin
    insert into public.feed_posts (author_id, body) values (public.my_pseudonym_id(), 'One month tomorrow!');
    assert (select count(*) from public.feed_timeline) = 3;
    assert (select is_mine from public.feed_timeline where body = 'One month tomorrow!');
    assert not (select is_mine from public.feed_timeline where id = 'f0000000-0000-0000-0000-000000000001');
    raise notice 'PASS F4  user can post as their own pseudonym; is_mine is correct';
end $$;

do $$ begin
    insert into public.feed_posts (author_id, body) values (public.my_pseudonym_id(), '');
    raise exception 'FAIL F5 empty post accepted';
exception when check_violation then
    raise notice 'PASS F5  rejects an empty post';
end $$;

select set_config('request.jwt.claim.sub', :'C', false);
do $$ begin
    insert into public.feed_posts (author_id, body) values (public.my_pseudonym_id(), 'First post from C');
    insert into public.feed_reactions (post_id, pseudonym_id, reaction)
    values ('f0000000-0000-0000-0000-000000000001', public.my_pseudonym_id(), 'support');
    insert into public.feed_replies (post_id, author_id, body)
    values ('f0000000-0000-0000-0000-000000000001', public.my_pseudonym_id(), 'You got this');
    assert (select support_count from public.feed_timeline where id = 'f0000000-0000-0000-0000-000000000001') = 1;
    assert (select my_reactions from public.feed_timeline where id = 'f0000000-0000-0000-0000-000000000001') = array['support'];
    assert (select reply_count from public.feed_timeline where id = 'f0000000-0000-0000-0000-000000000001') = 2;
    raise notice 'PASS F6  new user posts, reacts and replies; counts update';
end $$;

do $$ begin
    insert into public.feed_reactions (post_id, pseudonym_id, reaction)
    values ('f0000000-0000-0000-0000-000000000001', public.my_pseudonym_id(), 'support');
    raise exception 'FAIL F7 duplicate reaction accepted';
exception when unique_violation then
    raise notice 'PASS F7  the same reaction can only be given once per post';
end $$;

do $$ begin
    insert into public.feed_reactions (post_id, pseudonym_id, reaction)
    values ('f0000000-0000-0000-0000-000000000001', public.my_pseudonym_id(), 'love');
    raise exception 'FAIL F8 unknown reaction accepted';
exception when check_violation then
    raise notice 'PASS F8  only support / strength / proud reactions allowed';
end $$;

select set_config('request.jwt.claim.sub', :'B', false);
do $$
declare n int;
begin
    delete from public.feed_posts where id = 'f0000000-0000-0000-0000-000000000001';
    get diagnostics n = row_count;
    assert n = 0, 'B must not delete A''s post';
    update public.feed_posts set body = 'edited' where id = 'f0000000-0000-0000-0000-000000000001';
    get diagnostics n = row_count;
    assert n = 0, 'B must not edit A''s post';
    raise notice 'PASS F9  user cannot edit or delete someone else''s post';
end $$;

-- Moderation: hide B's post with the admin role (as the team would).
reset role;
update public.feed_posts set is_hidden = true where id = 'f0000000-0000-0000-0000-000000000002';
set role authenticated;

select set_config('request.jwt.claim.sub', :'A', false);
do $$ begin
    assert not exists (select 1 from public.feed_posts where id = 'f0000000-0000-0000-0000-000000000002');
    assert not exists (select 1 from public.feed_timeline where id = 'f0000000-0000-0000-0000-000000000002');
    raise notice 'PASS F10 hidden posts disappear for other users';
end $$;

select set_config('request.jwt.claim.sub', :'B', false);
do $$
declare n int;
begin
    assert exists (select 1 from public.feed_posts where id = 'f0000000-0000-0000-0000-000000000002');
    update public.feed_posts set is_hidden = false where id = 'f0000000-0000-0000-0000-000000000002';
    get diagnostics n = row_count;
    assert n = 0, 'author must not un-hide a moderated post';
    raise notice 'PASS F11 author sees own hidden post but cannot un-hide it';
end $$;

do $$ begin
    insert into public.feed_reports (post_id, reporter_id, reason)
    values ('f0000000-0000-0000-0000-000000000001', public.my_pseudonym_id(), 'crisis');
    assert (select count(*) from public.feed_reports) = 1;
    raise notice 'PASS F12 user can report a post and sees only their own reports';
end $$;

-- Account deletion: auth.users -> profiles -> pseudonyms -> feed rows.
reset role;
delete from auth.users where id = :'C';
do $$ begin
    assert not exists (select 1 from public.feed_posts where body = 'First post from C');
    assert not exists (select 1 from public.feed_replies where body = 'You got this');
    assert (select count(*) from public.feed_reactions
            where post_id = 'f0000000-0000-0000-0000-000000000001' and reaction = 'support') = 0;
    raise notice 'PASS F13 deleting an account deletes its posts, replies and reactions';
end $$;

set role anon;
do $$ begin
    perform 1 from public.feed_timeline;
    raise exception 'FAIL F14 anon could read the feed';
exception when insufficient_privilege then
    raise notice 'PASS F14 signed-out visitors cannot read the feed';
end $$;
reset role;

rollback;
\echo 'All Role 5 tests passed.'
