
\pset pager off

SET TIME ZONE 'UTC';
SET lock_timeout = '10s';
SET statement_timeout = '120s';

DO $$
BEGIN
    IF current_database() NOT LIKE 'anchor_role3_deployment_%' THEN
        RAISE EXCEPTION 'Incorrect integration database.';
    END IF;

    IF (SELECT COUNT(*) FROM auth.users) <> 2
       OR (SELECT COUNT(*) FROM public.daily_checkins) <> 180
       OR (SELECT COUNT(*) FROM public.panic_events) <> 60
       OR (SELECT COUNT(*) FROM role3_analytics.checkin_facts) <> 180
       OR (SELECT COUNT(*) FROM role3_analytics.panic_facts) <> 60
    THEN
        RAISE EXCEPTION 'Unexpected baseline record counts.';
    END IF;

    IF EXISTS (
        SELECT 1 FROM public.daily_checkins
        WHERE checkin_date = DATE '2027-07-15'
    ) OR EXISTS (
        SELECT 1 FROM public.panic_events
        WHERE id = '55555555-5555-4555-8555-555555555555'
    ) THEN
        RAISE EXCEPTION 'Test records already exist.';
    END IF;
END;
$$;

CREATE TEMP TABLE persistence_baseline_checkins AS
SELECT * FROM public.daily_checkins;

CREATE TEMP TABLE persistence_baseline_panic AS
SELECT * FROM public.panic_events;

CREATE TEMP TABLE persistence_baseline_checkin_facts AS
SELECT * FROM role3_analytics.checkin_facts;

CREATE TEMP TABLE persistence_baseline_panic_facts AS
SELECT * FROM role3_analytics.panic_facts;

CREATE TEMP TABLE persistence_baseline_goals AS
SELECT * FROM public.recovery_goals;

CREATE TEMP TABLE persistence_baseline_users AS
SELECT * FROM auth.users;

CREATE TEMP TABLE persistence_baseline_profiles AS
SELECT * FROM public.profiles;

CREATE TEMP TABLE persistence_baseline_pseudonyms AS
SELECT * FROM public.pseudonyms;


BEGIN;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM public.recovery_goals
        WHERE goal_id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'
          AND user_id = '11111111-1111-4111-8111-111111111111'
    ) THEN
        RAISE EXCEPTION 'Required recovery goal missing.';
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
        SELECT 1 FROM public.daily_checkins
        WHERE goal_id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'
    ) OR EXISTS (
        SELECT 1 FROM role3_analytics.checkin_facts
        WHERE goal_id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'
    ) OR EXISTS (
        SELECT 1 FROM public.panic_events
        WHERE user_id = '11111111-1111-4111-8111-111111111111'
    ) OR EXISTS (
        SELECT 1 FROM role3_analytics.panic_facts
        WHERE user_id = '11111111-1111-4111-8111-111111111111'
    ) THEN
        RAISE EXCEPTION 'Direct account cascade failed.';
    END IF;

    IF (SELECT COUNT(*) FROM public.daily_checkins) <> 90
       OR (SELECT COUNT(*) FROM role3_analytics.checkin_facts) <> 90
       OR (SELECT COUNT(*) FROM public.panic_events) <> 30
       OR (SELECT COUNT(*) FROM role3_analytics.panic_facts) <> 30
    THEN
        RAISE EXCEPTION 'Unexpected surviving records.';
    END IF;

END;
$$;

ROLLBACK;


BEGIN;

ALTER TABLE role3_analytics.panic_facts
ADD CONSTRAINT role3_test_panic_failure
CHECK (
    id <> '55555555-5555-4555-8555-555555555555'
);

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
        INSERT INTO public.panic_events
        (id, user_id, goal_id, occurred_at, urge_level, outcome)
        VALUES (
            '55555555-5555-4555-8555-555555555555',
            auth.uid(),
            'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
            TIMESTAMPTZ '2027-07-15 12:00:00+00',
            6,
            'resolved'
        );

        RAISE EXCEPTION 'Expected panic synchronization failure did not occur.';

    EXCEPTION
        WHEN check_violation THEN
            GET STACKED DIAGNOSTICS
                failed_constraint = CONSTRAINT_NAME;

            IF failed_constraint IS DISTINCT FROM
               'role3_test_panic_failure'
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
        SELECT 1 FROM public.panic_events
        WHERE id = '55555555-5555-4555-8555-555555555555'
    ) OR EXISTS (
        SELECT 1 FROM role3_analytics.panic_facts
        WHERE id = '55555555-5555-4555-8555-555555555555'
    ) THEN
        RAISE EXCEPTION 'Failed panic insert left records.';
    END IF;

END;
$$;


SET LOCAL ROLE authenticated;

DO $$
DECLARE
    failed_constraint text;
BEGIN
    BEGIN
        INSERT INTO public.daily_checkins
        (goal_id, checkin_date, status, urge_level)
        VALUES (
            'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
            DATE '2027-07-15',
            'success',
            3
        );

        INSERT INTO public.panic_events
        (id, user_id, goal_id, occurred_at, urge_level)
        VALUES (
            '55555555-5555-4555-8555-555555555555',
            auth.uid(),
            'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
            TIMESTAMPTZ '2027-07-15 12:00:00+00',
            6
        );

        RAISE EXCEPTION 'Expected multi-record failure did not occur.';

    EXCEPTION
        WHEN check_violation THEN
            GET STACKED DIAGNOSTICS
                failed_constraint = CONSTRAINT_NAME;

            IF failed_constraint IS DISTINCT FROM
               'role3_test_panic_failure'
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
        SELECT 1 FROM public.daily_checkins
        WHERE goal_id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'
        AND checkin_date = DATE '2027-07-15'
    ) OR EXISTS (
        SELECT 1 FROM role3_analytics.checkin_facts
        WHERE goal_id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'
        AND checkin_date = DATE '2027-07-15'
    ) OR EXISTS (
        SELECT 1 FROM public.panic_events
        WHERE id = '55555555-5555-4555-8555-555555555555'
    ) OR EXISTS (
        SELECT 1 FROM role3_analytics.panic_facts
        WHERE id = '55555555-5555-4555-8555-555555555555'
    ) THEN
        RAISE EXCEPTION 'Atomicity verification failed.';
    END IF;

END;
$$;

ROLLBACK;


BEGIN;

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

INSERT INTO public.daily_checkins
(goal_id, checkin_date, status, urge_level)
VALUES (
    'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
    DATE '2027-07-15',
    'success',
    3
);

INSERT INTO public.panic_events
(id, user_id, goal_id, occurred_at, urge_level, outcome)
VALUES (
    '55555555-5555-4555-8555-555555555555',
    auth.uid(),
    'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
    TIMESTAMPTZ '2027-07-15 12:00:00+00',
    6,
    'resolved'
);

RESET ROLE;

COMMIT;


BEGIN TRANSACTION READ ONLY;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM public.daily_checkins
        WHERE goal_id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'
        AND checkin_date = DATE '2027-07-15'
        AND status = 'success'
        AND urge_level = 3
    ) OR NOT EXISTS (
        SELECT 1 FROM role3_analytics.checkin_facts
        WHERE goal_id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'
        AND checkin_date = DATE '2027-07-15'
        AND status = 'success'
        AND urge_level = 3
        AND tableoid =
            'role3_analytics.checkin_facts_2027_07'::regclass
    ) THEN
        RAISE EXCEPTION 'Committed check-in persistence failed.';
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM public.panic_events
        WHERE id = '55555555-5555-4555-8555-555555555555'
        AND occurred_at = TIMESTAMPTZ '2027-07-15 12:00:00+00'
        AND urge_level = 6
        AND outcome = 'resolved'
    ) OR NOT EXISTS (
        SELECT 1 FROM role3_analytics.panic_facts
        WHERE id = '55555555-5555-4555-8555-555555555555'
        AND occurred_at = TIMESTAMPTZ '2027-07-15 12:00:00+00'
        AND urge_level = 6
        AND outcome = 'resolved'
        AND tableoid =
            'role3_analytics.panic_facts_2027_07'::regclass
    ) THEN
        RAISE EXCEPTION 'Committed panic persistence failed.';
    END IF;

END;
$$;

COMMIT;


BEGIN;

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
    affected_rows integer;
BEGIN
    DELETE FROM public.daily_checkins
    WHERE goal_id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'
    AND checkin_date = DATE '2027-07-15';

    GET DIAGNOSTICS affected_rows = ROW_COUNT;

    IF affected_rows <> 1 THEN
        RAISE EXCEPTION 'Unexpected check-in cleanup count.';
    END IF;

    DELETE FROM public.panic_events
    WHERE id = '55555555-5555-4555-8555-555555555555'
    AND occurred_at = TIMESTAMPTZ '2027-07-15 12:00:00+00';

    GET DIAGNOSTICS affected_rows = ROW_COUNT;

    IF affected_rows <> 1 THEN
        RAISE EXCEPTION 'Unexpected panic cleanup count.';
    END IF;
END;
$$;

RESET ROLE;

COMMIT;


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
                ('public.daily_checkins',
                 'persistence_baseline_checkins'),
                ('public.panic_events',
                 'persistence_baseline_panic'),
                ('role3_analytics.checkin_facts',
                 'persistence_baseline_checkin_facts'),
                ('role3_analytics.panic_facts',
                 'persistence_baseline_panic_facts'),
                ('public.recovery_goals',
                 'persistence_baseline_goals'),
                ('auth.users',
                 'persistence_baseline_users'),
                ('public.profiles',
                 'persistence_baseline_profiles'),
                ('public.pseudonyms',
                 'persistence_baseline_pseudonyms')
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
            RAISE EXCEPTION 'Baseline mismatch: %',
                relation_pair.source_relation;
        END IF;

    END LOOP;

    IF EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conname = 'role3_test_panic_failure'
    ) THEN
        RAISE EXCEPTION 'Temporary constraint remains.';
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
