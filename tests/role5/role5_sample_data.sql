-- =====================================================================
-- Anchor | Role 5: sample data (journal entries + anonymous feed)
-- For the report's "initial state of the database".
--
-- Supabase: create two test users in Authentication > Users first
-- (Kenny's trigger gives each a profile + pseudonym), then put their ids
-- in the seed_users insert below and run this in the SQL Editor.
-- Local test DB: tests/role5/run_local.sh creates the users for you.
-- =====================================================================

begin;

-- >>> Put your two test users' ids here <<<
create temp table seed_users (label text primary key, id uuid not null) on commit drop;
insert into seed_users values
    ('a', '11111111-1111-1111-1111-111111111111'),
    ('b', '22222222-2222-2222-2222-222222222222');

-- Friendlier handles for screenshots (owners can rename their own anyway).
update public.pseudonyms set handle = 'QuietHarbor' where user_id = (select id from seed_users where label = 'a');
update public.pseudonyms set handle = 'SteadyOak'   where user_id = (select id from seed_users where label = 'b');

-- A goal for each user so entries can link to one (Sahar's table).
insert into public.recovery_goals (goal_id, user_id, goal_name, start_date) values
    ('aaaaaaaa-0000-0000-0000-000000000001', (select id from seed_users where label = 'a'), 'Quit vaping',         '2026-10-01'),
    ('bbbbbbbb-0000-0000-0000-000000000001', (select id from seed_users where label = 'b'), 'Reduce social media', '2026-10-10')
on conflict (goal_id) do nothing;

-- ---------------------------------------------------------------------
-- Journal entries
-- ---------------------------------------------------------------------
insert into public.journal_entries
    (id, user_id, goal_id, entry_date, title, body, stress_level, trigger_category_id, tags, details)
values
    ('e0000000-0000-0000-0000-000000000001', (select id from seed_users where label = 'a'), 'aaaaaaaa-0000-0000-0000-000000000001', '2026-10-03',
     'Craving after work',
     'Long shift and my manager added another deadline. Strong craving on the drive home. Called my sister instead and the urge passed in about twenty minutes.',
     8, (select id from public.trigger_categories where name = 'Stress'), array['work', 'evening'],
     '{"location": "car on the way home", "coping_used": ["called sister"], "urge_resisted": true, "duration_min": 20}'),

    ('e0000000-0000-0000-0000-000000000002', (select id from seed_users where label = 'a'), 'aaaaaaaa-0000-0000-0000-000000000001', '2026-10-08',
     'Party on Saturday',
     'Friends were vaping outside the party. I left early. Felt left out but proud I did not give in.',
     6, (select id from public.trigger_categories where name = 'Social pressure'), array['weekend', 'friends'],
     '{"location": "friend''s apartment", "people": ["college friends"], "coping_used": ["left early"], "urge_resisted": true}'),

    ('e0000000-0000-0000-0000-000000000003', (select id from seed_users where label = 'a'), 'aaaaaaaa-0000-0000-0000-000000000001', '2026-10-15',
     'Bored Sunday',
     'Nothing planned all day and I kept thinking about it. Went for a walk around the lake which helped.',
     4, (select id from public.trigger_categories where name = 'Boredom'), array['weekend'],
     '{"location": "home", "coping_used": ["walk"], "urge_resisted": true, "duration_min": 45}'),

    ('e0000000-0000-0000-0000-000000000004', (select id from seed_users where label = 'a'), 'aaaaaaaa-0000-0000-0000-000000000001', '2026-10-22',
     'Slipped',
     'Exam stress and no sleep. I bought one at the gas station near work and used it. Not starting over from zero in my head, just logging it honestly.',
     9, (select id from public.trigger_categories where name = 'Stress'), array['school', 'relapse'],
     '{"location": "gas station near work", "urge_resisted": false}'),

    ('e0000000-0000-0000-0000-000000000005', (select id from seed_users where label = 'a'), null, '2026-11-02',
     null,
     'Good week. Fewer cravings in the evening. Sleeping better since I stopped looking at my phone in bed.',
     2, null, array['progress'], '{}'),

    ('e0000000-0000-0000-0000-000000000006', (select id from seed_users where label = 'b'), 'bbbbbbbb-0000-0000-0000-000000000001', '2026-10-20',
     'Doomscrolling at work',
     'Stress at work and I opened the app eleven times before lunch. Moved it off my home screen.',
     7, (select id from public.trigger_categories where name = 'Stress'), array['work'],
     '{"location": "office", "coping_used": ["moved app"], "urge_resisted": false}'),

    ('e0000000-0000-0000-0000-000000000007', (select id from seed_users where label = 'b'), null, '2026-10-28',
     'Lonely evening',
     'Roommate away, felt lonely and scrolled for two hours. Tomorrow I will call someone instead.',
     5, (select id from public.trigger_categories where name = 'Loneliness'), array['evening'],
     '{"location": "home", "urge_resisted": false}')
on conflict (id) do nothing;

-- ---------------------------------------------------------------------
-- Anonymous feed
-- ---------------------------------------------------------------------
insert into public.feed_posts (id, author_id, body, created_at) values
    ('f0000000-0000-0000-0000-000000000001',
     (select id from public.pseudonyms where user_id = (select id from seed_users where label = 'a')),
     'Three weeks today. Evenings are still the hardest part. Anyone have tricks for the drive home?',
     '2026-10-22 18:30-05'),
    ('f0000000-0000-0000-0000-000000000002',
     (select id from public.pseudonyms where user_id = (select id from seed_users where label = 'b')),
     'Moved the app off my home screen and opened it half as often today. Small wins.',
     '2026-10-29 21:10-05')
on conflict (id) do nothing;

insert into public.feed_replies (id, post_id, author_id, body) values
    ('d0000000-0000-0000-0000-000000000001', 'f0000000-0000-0000-0000-000000000001',
     (select id from public.pseudonyms where user_id = (select id from seed_users where label = 'b')),
     'Podcasts helped me. Three weeks is huge, keep going.')
on conflict (id) do nothing;

insert into public.feed_reactions (post_id, pseudonym_id, reaction) values
    ('f0000000-0000-0000-0000-000000000001', (select id from public.pseudonyms where user_id = (select id from seed_users where label = 'b')), 'proud'),
    ('f0000000-0000-0000-0000-000000000002', (select id from public.pseudonyms where user_id = (select id from seed_users where label = 'a')), 'support')
on conflict do nothing;

commit;
