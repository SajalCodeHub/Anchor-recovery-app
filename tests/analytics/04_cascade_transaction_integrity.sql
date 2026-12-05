
\pset pager off

DO $$
BEGIN
    IF current_database() NOT LIKE 'anchor_role3_deployment_%' THEN
        RAISE EXCEPTION 'Incorrect integration database.';
    END IF;

    IF (SELECT COUNT(*) FROM auth.users) <> 2
       OR (SELECT COUNT(*) FROM public.recovery_goals) <> 2
       OR (SELECT COUNT(*) FROM public.daily_checkins) <> 180
       OR (SELECT COUNT(*) FROM public.panic_events) <> 60
    THEN
        RAISE EXCEPTION 'Unexpected baseline dataset.';
    END IF;
END;
$$;

SET TIME ZONE 'UTC';
SET lock_timeout = '10s';
SET statement_timeout = '120s';


CREATE TEMP TABLE baseline_checkins AS
SELECT * FROM public.daily_checkins;

CREATE TEMP TABLE baseline_panic AS
SELECT * FROM public.panic_events;

CREATE TEMP TABLE baseline_goals AS
SELECT * FROM public.recovery_goals;

CREATE TEMP TABLE baseline_checkin_facts AS
SELECT * FROM role3_analytics.checkin_facts;

CREATE TEMP TABLE baseline_panic_facts AS
SELECT * FROM role3_analytics.panic_facts;

CREATE TEMP TABLE baseline_profiles AS
SELECT * FROM public.profiles;

CREATE TEMP TABLE baseline_users AS
SELECT * FROM auth.users;

CREATE TEMP TABLE baseline_pseudonyms AS
SELECT * FROM public.pseudonyms;

CREATE TEMP TABLE baseline_streaks AS
SELECT * FROM public.streak_stats;

DO $$
BEGIN
    IF EXISTS (
        SELECT goal_id, checkin_date, status, urge_level
        FROM public.daily_checkins
        EXCEPT ALL
        SELECT * FROM role3_analytics.checkin_facts
    ) OR EXISTS (
        SELECT * FROM role3_analytics.checkin_facts
        EXCEPT ALL
        SELECT goal_id, checkin_date, status, urge_level
        FROM public.daily_checkins
    ) THEN
        RAISE EXCEPTION 'Baseline check-in mismatch.';
    END IF;

    IF EXISTS (
        SELECT id, user_id, goal_id, occurred_at, urge_level, outcome
        FROM public.panic_events
        EXCEPT ALL
        SELECT * FROM role3_analytics.panic_facts
    ) OR EXISTS (
        SELECT * FROM role3_analytics.panic_facts
        EXCEPT ALL
        SELECT id, user_id, goal_id, occurred_at, urge_level, outcome
        FROM public.panic_events
    ) THEN
        RAISE EXCEPTION 'Baseline panic-event mismatch.';
    END IF;

END;
$$;

BEGIN;


ALTER TABLE role3_analytics.checkin_facts
ADD CONSTRAINT role3_test_failure_guard
CHECK (checkin_date <> DATE '2027-06-15');

SET LOCAL ROLE authenticated;

SELECT set_config(
    'request.jwt.claim.sub',
    '11111111-1111-4111-8111-111111111111',
    true
);

SELECT set_config(
    'request.jwt.claims',
    '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}',
    true
);

DO $$
DECLARE
    failed_constraint text;
BEGIN
    IF auth.uid() IS DISTINCT FROM
       '11111111-1111-4111-8111-111111111111'::uuid
    THEN
        RAISE EXCEPTION 'Authentication simulation failed.';
    END IF;

    BEGIN
        INSERT INTO public.daily_checkins
        (goal_id, checkin_date, status, urge_level)
        VALUES (
            'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
            DATE '2027-06-15',
            'success',
            5
        );

        RAISE EXCEPTION 'Expected synchronization failure did not occur.';

    EXCEPTION
        WHEN check_violation THEN
            GET STACKED DIAGNOSTICS
                failed_constraint = CONSTRAINT_NAME;

            IF failed_constraint IS DISTINCT FROM
               'role3_test_failure_guard'
            THEN
                RAISE;
            END IF;

    END;
END;
$$;

RESET ROLE;

DO $$
BEGIN
    IF EXISTS (
        SELECT 1
        FROM public.daily_checkins
        WHERE checkin_date = DATE '2027-06-15'
        AND goal_id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'
    ) OR EXISTS (
        SELECT 1
        FROM role3_analytics.checkin_facts
        WHERE checkin_date = DATE '2027-06-15'
        AND goal_id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'
    ) THEN
        RAISE EXCEPTION 'Failed write left inconsistent records.';
    END IF;

END;
$$;


SET LOCAL ROLE authenticated;

DO $$
DECLARE
    affected_rows integer;
BEGIN
    DELETE FROM public.recovery_goals
    WHERE goal_id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';

    GET DIAGNOSTICS affected_rows = ROW_COUNT;

    IF affected_rows <> 1 THEN
        RAISE EXCEPTION 'Expected one recovery goal deletion.';
    END IF;
END;
$$;

RESET ROLE;

SET CONSTRAINTS ALL IMMEDIATE;
SET CONSTRAINTS ALL DEFERRED;

DO $$
BEGIN
    IF EXISTS (
        SELECT 1 FROM public.recovery_goals
        WHERE goal_id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'
    ) OR EXISTS (
        SELECT 1 FROM public.daily_checkins
        WHERE goal_id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'
    ) OR EXISTS (
        SELECT 1 FROM role3_analytics.checkin_facts
        WHERE goal_id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'
    ) THEN
        RAISE EXCEPTION 'Goal deletion left dependent check-in records.';
    END IF;

END;
$$;


DO $$
DECLARE
    expected_events bigint;
    surviving_events bigint;
BEGIN
    SELECT COUNT(*) INTO expected_events
    FROM baseline_panic
    WHERE goal_id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';

    IF expected_events = 0 THEN
        RAISE EXCEPTION 'No panic events available for SET NULL test.';
    END IF;

    SELECT COUNT(*) INTO surviving_events
    FROM baseline_panic b
    JOIN public.panic_events p
        ON p.id = b.id
        AND p.occurred_at = b.occurred_at
    JOIN role3_analytics.panic_facts f
        ON f.id = b.id
        AND f.occurred_at = b.occurred_at
    WHERE b.goal_id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'
      AND p.goal_id IS NULL
      AND f.goal_id IS NULL
      AND p.user_id = b.user_id
      AND f.user_id = b.user_id
      AND p.urge_level IS NOT DISTINCT FROM b.urge_level
      AND f.urge_level IS NOT DISTINCT FROM b.urge_level
      AND p.outcome IS NOT DISTINCT FROM b.outcome
      AND f.outcome IS NOT DISTINCT FROM b.outcome;

    IF surviving_events <> expected_events THEN
        RAISE EXCEPTION 'Panic event SET NULL synchronization failed.';
    END IF;

END;
$$;


DELETE FROM auth.users
WHERE id = '11111111-1111-4111-8111-111111111111';

SET CONSTRAINTS ALL IMMEDIATE;

DO $$
BEGIN
    IF EXISTS (
        SELECT 1 FROM auth.users
        WHERE id = '11111111-1111-4111-8111-111111111111'
    ) OR EXISTS (
        SELECT 1 FROM public.profiles
        WHERE id = '11111111-1111-4111-8111-111111111111'
    ) OR EXISTS (
        SELECT 1 FROM public.pseudonyms
        WHERE user_id = '11111111-1111-4111-8111-111111111111'
    ) OR EXISTS (
        SELECT 1 FROM public.recovery_goals
        WHERE user_id = '11111111-1111-4111-8111-111111111111'
    ) OR EXISTS (
        SELECT 1 FROM public.panic_events
        WHERE user_id = '11111111-1111-4111-8111-111111111111'
    ) OR EXISTS (
        SELECT 1 FROM role3_analytics.panic_facts
        WHERE user_id = '11111111-1111-4111-8111-111111111111'
    ) OR EXISTS (
        SELECT 1
        FROM role3_analytics.checkin_facts f
        JOIN baseline_goals g USING (goal_id)
        WHERE g.user_id = '11111111-1111-4111-8111-111111111111'
    ) THEN
        RAISE EXCEPTION 'Account deletion left dependent records.';
    END IF;

END;
$$;


SELECT COUNT(*) AS retained_deleted_goal_summary_rows
FROM public.streak_summary
WHERE goal_id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';


DO $$
BEGIN
    IF (SELECT COUNT(*) FROM auth.users) <> 1
       OR (SELECT COUNT(*) FROM public.recovery_goals) <> 1
       OR (SELECT COUNT(*) FROM public.daily_checkins) <> 90
       OR (SELECT COUNT(*) FROM role3_analytics.checkin_facts) <> 90
       OR (SELECT COUNT(*) FROM public.panic_events) <> 30
       OR (SELECT COUNT(*) FROM role3_analytics.panic_facts) <> 30
    THEN
        RAISE EXCEPTION 'Unexpected surviving record counts.';
    END IF;

    IF EXISTS (
        SELECT * FROM public.daily_checkins
        EXCEPT ALL
        SELECT * FROM baseline_checkins
        WHERE goal_id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'
    ) OR EXISTS (
        SELECT * FROM baseline_checkins
        WHERE goal_id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'
        EXCEPT ALL
        SELECT * FROM public.daily_checkins
    ) THEN
        RAISE EXCEPTION 'Other user check-in data changed.';
    END IF;

    IF EXISTS (
        SELECT * FROM public.panic_events
        EXCEPT ALL
        SELECT * FROM baseline_panic
        WHERE user_id = '22222222-2222-4222-8222-222222222222'
    ) OR EXISTS (
        SELECT * FROM baseline_panic
        WHERE user_id = '22222222-2222-4222-8222-222222222222'
        EXCEPT ALL
        SELECT * FROM public.panic_events
    ) THEN
        RAISE EXCEPTION 'Other user panic-event data changed.';
    END IF;

    IF EXISTS (
        SELECT goal_id, checkin_date, status, urge_level
        FROM public.daily_checkins
        EXCEPT ALL
        SELECT * FROM role3_analytics.checkin_facts
    ) OR EXISTS (
        SELECT id, user_id, goal_id, occurred_at, urge_level, outcome
        FROM public.panic_events
        EXCEPT ALL
        SELECT * FROM role3_analytics.panic_facts
    ) THEN
        RAISE EXCEPTION 'Surviving analytics records do not match.';
    END IF;

END;
$$;


DO $$
BEGIN
    BEGIN
        TRUNCATE TABLE
            public.daily_checkins,
            role3_analytics.checkin_facts;

        RAISE EXCEPTION 'Unexpected TRUNCATE success.';

    EXCEPTION
        WHEN raise_exception THEN
            IF SQLERRM <>
               'TRUNCATE is disabled for synchronized analytics source tables.'
            THEN
                RAISE;
            END IF;

    END;

    BEGIN
        TRUNCATE TABLE
            public.panic_events,
            role3_analytics.panic_facts;

        RAISE EXCEPTION 'Unexpected TRUNCATE success.';

    EXCEPTION
        WHEN raise_exception THEN
            IF SQLERRM <>
               'TRUNCATE is disabled for synchronized analytics source tables.'
            THEN
                RAISE;
            END IF;

    END;
END;
$$;


SELECT
    (SELECT COUNT(*) FROM auth.users) AS users,
    (SELECT COUNT(*) FROM public.recovery_goals) AS goals,
    (SELECT COUNT(*) FROM public.daily_checkins) AS checkins,
    (SELECT COUNT(*) FROM role3_analytics.checkin_facts) AS checkin_facts,
    (SELECT COUNT(*) FROM public.panic_events) AS panic_events,
    (SELECT COUNT(*) FROM role3_analytics.panic_facts) AS panic_facts;


ROLLBACK;

BEGIN TRANSACTION READ ONLY;

DO $$
DECLARE
    relation_pair record;
    mismatch boolean;
BEGIN
    FOR relation_pair IN
        SELECT *
        FROM (
            VALUES
                ('public.daily_checkins', 'baseline_checkins'),
                ('public.panic_events', 'baseline_panic'),
                ('public.recovery_goals', 'baseline_goals'),
                ('role3_analytics.checkin_facts', 'baseline_checkin_facts'),
                ('role3_analytics.panic_facts', 'baseline_panic_facts'),
                ('public.profiles', 'baseline_profiles'),
                ('auth.users', 'baseline_users'),
                ('public.pseudonyms', 'baseline_pseudonyms'),
                ('public.streak_stats', 'baseline_streaks')
        ) AS pairs(source_relation, baseline_relation)
    LOOP
        EXECUTE format(
            'SELECT EXISTS (
                SELECT * FROM %s
                EXCEPT ALL
                SELECT * FROM pg_temp.%I
            ) OR EXISTS (
                SELECT * FROM pg_temp.%I
                EXCEPT ALL
                SELECT * FROM %s
            )',
            relation_pair.source_relation,
            relation_pair.baseline_relation,
            relation_pair.baseline_relation,
            relation_pair.source_relation
        )
        INTO mismatch;

        IF mismatch THEN
            RAISE EXCEPTION 'Post-rollback mismatch: %',
                relation_pair.source_relation;
        END IF;

    END LOOP;

    IF EXISTS (
        SELECT 1
        FROM pg_constraint
        WHERE conname = 'role3_test_failure_guard'
    ) THEN
        RAISE EXCEPTION 'Temporary test constraint was not rolled back.';
    END IF;

END;
$$;


SELECT
    (SELECT COUNT(*) FROM auth.users) AS users,
    (SELECT COUNT(*) FROM public.recovery_goals) AS goals,
    (SELECT COUNT(*) FROM public.daily_checkins) AS checkins,
    (SELECT COUNT(*) FROM role3_analytics.checkin_facts) AS checkin_facts,
    (SELECT COUNT(*) FROM public.panic_events) AS panic_events,
    (SELECT COUNT(*) FROM role3_analytics.panic_facts) AS panic_facts;

SELECT goal_id, current_streak, longest_streak
FROM public.streak_stats
ORDER BY goal_id;

COMMIT;
