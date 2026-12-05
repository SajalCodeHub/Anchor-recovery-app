
\pset pager off

BEGIN;

DO $$
BEGIN
    IF current_database() NOT LIKE 'anchor_role3_deployment_%' THEN
        RAISE EXCEPTION 'Incorrect integration database.';
    END IF;

    IF (SELECT COUNT(*) FROM public.daily_checkins) <> 180
       OR (SELECT COUNT(*) FROM public.panic_events) <> 60
    THEN
        RAISE EXCEPTION 'Unexpected baseline record counts.';
    END IF;

    IF EXISTS (
        SELECT 1 FROM public.daily_checkins
        WHERE checkin_date IN (
            DATE '2027-01-31',
            DATE '2027-02-01',
            DATE '2028-01-01'
        )
    ) OR EXISTS (
        SELECT 1 FROM public.panic_events
        WHERE id = '33333333-3333-4333-8333-333333333333'
    ) THEN
        RAISE EXCEPTION 'Test records already exist.';
    END IF;
END;
$$;

SET LOCAL TIME ZONE 'UTC';
SET LOCAL lock_timeout = '10s';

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
BEGIN
    IF auth.uid() IS DISTINCT FROM
       '11111111-1111-4111-8111-111111111111'::uuid
    THEN
        RAISE EXCEPTION 'Authentication simulation failed.';
    END IF;
END;
$$;


INSERT INTO public.daily_checkins
(goal_id, checkin_date, status, urge_level)
VALUES
(
    'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
    DATE '2027-01-31',
    'success',
    4
);

INSERT INTO public.panic_events
(id, user_id, goal_id, occurred_at, urge_level, outcome)
VALUES
(
    '33333333-3333-4333-8333-333333333333',
    auth.uid(),
    'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
    TIMESTAMPTZ '2027-01-31 23:59:00+00',
    7,
    'resolved'
);

RESET ROLE;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1
        FROM role3_analytics.checkin_facts
        WHERE goal_id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'
        AND checkin_date = DATE '2027-01-31'
        AND status = 'success'
        AND urge_level = 4
        AND tableoid =
            'role3_analytics.checkin_facts_2027_01'::regclass
    ) THEN
        RAISE EXCEPTION 'Check-in insert synchronization failed.';
    END IF;

    IF NOT EXISTS (
        SELECT 1
        FROM role3_analytics.panic_facts
        WHERE id = '33333333-3333-4333-8333-333333333333'
        AND urge_level = 7
        AND outcome = 'resolved'
        AND tableoid =
            'role3_analytics.panic_facts_2027_01'::regclass
    ) THEN
        RAISE EXCEPTION 'Panic insert synchronization failed.';
    END IF;

END;
$$;


SET LOCAL ROLE authenticated;

UPDATE public.daily_checkins
SET status = 'relapse', urge_level = 8
WHERE goal_id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'
AND checkin_date = DATE '2027-01-31';

UPDATE public.panic_events
SET urge_level = 9, outcome = 'still_struggling'
WHERE id = '33333333-3333-4333-8333-333333333333'
AND occurred_at = TIMESTAMPTZ '2027-01-31 23:59:00+00';

RESET ROLE;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM role3_analytics.checkin_facts
        WHERE goal_id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'
        AND checkin_date = DATE '2027-01-31'
        AND status = 'relapse'
        AND urge_level = 8
    ) THEN
        RAISE EXCEPTION 'Check-in update synchronization failed.';
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM role3_analytics.panic_facts
        WHERE id = '33333333-3333-4333-8333-333333333333'
        AND urge_level = 9
        AND outcome = 'still_struggling'
    ) THEN
        RAISE EXCEPTION 'Panic update synchronization failed.';
    END IF;

END;
$$;


SET LOCAL ROLE authenticated;

INSERT INTO public.daily_checkins
(goal_id, checkin_date, status, urge_level)
VALUES
(
    'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
    DATE '2027-01-31',
    'success',
    3
)
ON CONFLICT (goal_id, checkin_date)
DO UPDATE SET
    status = EXCLUDED.status,
    urge_level = EXCLUDED.urge_level;

INSERT INTO public.panic_events
(id, user_id, goal_id, occurred_at, urge_level, outcome)
VALUES
(
    '33333333-3333-4333-8333-333333333333',
    auth.uid(),
    'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
    TIMESTAMPTZ '2027-01-31 23:59:00+00',
    5,
    'resolved'
)
ON CONFLICT (id, occurred_at)
DO UPDATE SET
    urge_level = EXCLUDED.urge_level,
    outcome = EXCLUDED.outcome;

RESET ROLE;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM role3_analytics.checkin_facts
        WHERE goal_id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'
        AND checkin_date = DATE '2027-01-31'
        AND status = 'success'
        AND urge_level = 3
    ) THEN
        RAISE EXCEPTION 'Check-in upsert failed.';
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM role3_analytics.panic_facts
        WHERE id = '33333333-3333-4333-8333-333333333333'
        AND urge_level = 5
        AND outcome = 'resolved'
    ) THEN
        RAISE EXCEPTION 'Panic upsert failed.';
    END IF;

END;
$$;


SET LOCAL ROLE authenticated;

UPDATE public.daily_checkins
SET checkin_date = DATE '2027-02-01'
WHERE goal_id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'
AND checkin_date = DATE '2027-01-31';

UPDATE public.panic_events
SET occurred_at = TIMESTAMPTZ '2027-02-01 00:01:00+00'
WHERE id = '33333333-3333-4333-8333-333333333333'
AND occurred_at = TIMESTAMPTZ '2027-01-31 23:59:00+00';

RESET ROLE;

DO $$
BEGIN
    IF EXISTS (
        SELECT 1 FROM role3_analytics.checkin_facts
        WHERE goal_id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'
        AND checkin_date = DATE '2027-01-31'
    ) OR NOT EXISTS (
        SELECT 1 FROM role3_analytics.checkin_facts
        WHERE goal_id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'
        AND checkin_date = DATE '2027-02-01'
        AND tableoid =
            'role3_analytics.checkin_facts_2027_02'::regclass
    ) THEN
        RAISE EXCEPTION 'Check-in partition movement failed.';
    END IF;

    IF EXISTS (
        SELECT 1 FROM role3_analytics.panic_facts
        WHERE id = '33333333-3333-4333-8333-333333333333'
        AND occurred_at =
            TIMESTAMPTZ '2027-01-31 23:59:00+00'
    ) OR NOT EXISTS (
        SELECT 1 FROM role3_analytics.panic_facts
        WHERE id = '33333333-3333-4333-8333-333333333333'
        AND occurred_at =
            TIMESTAMPTZ '2027-02-01 00:01:00+00'
        AND tableoid =
            'role3_analytics.panic_facts_2027_02'::regclass
    ) THEN
        RAISE EXCEPTION 'Panic partition movement failed.';
    END IF;

END;
$$;

SET CONSTRAINTS ALL IMMEDIATE;
SET CONSTRAINTS ALL DEFERRED;


SET LOCAL ROLE authenticated;

UPDATE public.daily_checkins
SET checkin_date = DATE '2028-01-01'
WHERE goal_id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'
AND checkin_date = DATE '2027-02-01';

UPDATE public.panic_events
SET occurred_at = TIMESTAMPTZ '2028-01-01 00:00:00+00'
WHERE id = '33333333-3333-4333-8333-333333333333'
AND occurred_at = TIMESTAMPTZ '2027-02-01 00:01:00+00';

RESET ROLE;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM role3_analytics.checkin_facts
        WHERE goal_id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'
        AND checkin_date = DATE '2028-01-01'
        AND tableoid =
            'role3_analytics.checkin_facts_default'::regclass
    ) THEN
        RAISE EXCEPTION 'Check-in default routing failed.';
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM role3_analytics.panic_facts
        WHERE id = '33333333-3333-4333-8333-333333333333'
        AND occurred_at =
            TIMESTAMPTZ '2028-01-01 00:00:00+00'
        AND tableoid =
            'role3_analytics.panic_facts_default'::regclass
    ) THEN
        RAISE EXCEPTION 'Panic default routing failed.';
    END IF;

END;
$$;

SET CONSTRAINTS ALL IMMEDIATE;
SET CONSTRAINTS ALL DEFERRED;


SET LOCAL ROLE authenticated;

DO $$
BEGIN
    BEGIN
        INSERT INTO public.daily_checkins
        (goal_id, checkin_date, status, urge_level)
        VALUES
        (
            'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
            DATE '2028-01-01',
            'success',
            2
        );

        RAISE EXCEPTION 'Unauthorized check-in insert succeeded.';
    EXCEPTION
        WHEN insufficient_privilege THEN
    END;

    BEGIN
        INSERT INTO public.panic_events
        (user_id, goal_id, urge_level)
        VALUES
        (
            '22222222-2222-4222-8222-222222222222',
            'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
            5
        );

        RAISE EXCEPTION 'Unauthorized panic insert succeeded.';
    EXCEPTION
        WHEN insufficient_privilege THEN
    END;

    BEGIN
        INSERT INTO public.panic_events
        (user_id, goal_id, urge_level)
        VALUES
        (
            auth.uid(),
            'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
            5
        );

        RAISE EXCEPTION 'Foreign goal association succeeded.';
    EXCEPTION
        WHEN insufficient_privilege THEN
    END;
END;
$$;


DO $$
DECLARE
    affected_rows integer;
BEGIN
    UPDATE public.daily_checkins
    SET urge_level = 1
    WHERE goal_id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';

    GET DIAGNOSTICS affected_rows = ROW_COUNT;

    IF affected_rows <> 0 THEN
        RAISE EXCEPTION 'Cross-user check-in update succeeded.';
    END IF;

    UPDATE public.panic_events
    SET urge_level = 1
    WHERE user_id = '22222222-2222-4222-8222-222222222222';

    GET DIAGNOSTICS affected_rows = ROW_COUNT;

    IF affected_rows <> 0 THEN
        RAISE EXCEPTION 'Cross-user panic update succeeded.';
    END IF;

    DELETE FROM public.daily_checkins
    WHERE goal_id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';

    GET DIAGNOSTICS affected_rows = ROW_COUNT;

    IF affected_rows <> 0 THEN
        RAISE EXCEPTION 'Cross-user check-in delete succeeded.';
    END IF;

    DELETE FROM public.panic_events
    WHERE user_id = '22222222-2222-4222-8222-222222222222';

    GET DIAGNOSTICS affected_rows = ROW_COUNT;

    IF affected_rows <> 0 THEN
        RAISE EXCEPTION 'Cross-user panic delete succeeded.';
    END IF;

END;
$$;


DO $$
BEGIN
    BEGIN
        PERFORM 1 FROM role3_analytics.checkin_facts;

        RAISE EXCEPTION 'Private check-in read succeeded.';
    EXCEPTION
        WHEN insufficient_privilege THEN
    END;

    BEGIN
        PERFORM 1 FROM role3_analytics.panic_facts;

        RAISE EXCEPTION 'Private panic read succeeded.';
    EXCEPTION
        WHEN insufficient_privilege THEN
    END;

    BEGIN
        UPDATE role3_analytics.checkin_facts
        SET urge_level = 0;

        RAISE EXCEPTION 'Direct analytics update succeeded.';
    EXCEPTION
        WHEN insufficient_privilege THEN
    END;
END;
$$;


DELETE FROM public.daily_checkins
WHERE goal_id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'
AND checkin_date = DATE '2028-01-01';

DELETE FROM public.panic_events
WHERE id = '33333333-3333-4333-8333-333333333333'
AND occurred_at = TIMESTAMPTZ '2028-01-01 00:00:00+00';

RESET ROLE;

DO $$
BEGIN
    IF EXISTS (
        SELECT 1 FROM role3_analytics.checkin_facts
        WHERE goal_id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'
        AND checkin_date IN (
            DATE '2027-01-31',
            DATE '2027-02-01',
            DATE '2028-01-01'
        )
    ) OR EXISTS (
        SELECT 1 FROM role3_analytics.panic_facts
        WHERE id = '33333333-3333-4333-8333-333333333333'
    ) THEN
        RAISE EXCEPTION 'Delete synchronization failed.';
    END IF;

END;
$$;

SET CONSTRAINTS ALL IMMEDIATE;


SET LOCAL ROLE anon;

SELECT set_config('request.jwt.claim.sub', '', true);
SELECT set_config('request.jwt.claims', '{"role":"anon"}', true);

DO $$
BEGIN
    IF auth.uid() IS NOT NULL THEN
        RAISE EXCEPTION 'Anonymous authentication simulation failed.';
    END IF;

    BEGIN
        INSERT INTO public.daily_checkins
        (goal_id, checkin_date, status, urge_level)
        VALUES
        (
            'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
            DATE '2028-01-01',
            'success',
            2
        );

        RAISE EXCEPTION 'Anonymous check-in insert succeeded.';
    EXCEPTION
        WHEN insufficient_privilege THEN
    END;

    BEGIN
        INSERT INTO public.panic_events
        (user_id, urge_level)
        VALUES
        (
            '11111111-1111-4111-8111-111111111111',
            5
        );

        RAISE EXCEPTION 'Anonymous panic insert succeeded.';
    EXCEPTION
        WHEN insufficient_privilege THEN
    END;
END;
$$;

RESET ROLE;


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
        RAISE EXCEPTION 'Check-in data mismatch.';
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
        RAISE EXCEPTION 'Panic data mismatch.';
    END IF;

    IF (SELECT COUNT(*) FROM public.daily_checkins) <> 180
       OR (SELECT COUNT(*) FROM public.panic_events) <> 60
    THEN
        RAISE EXCEPTION 'Baseline record counts changed.';
    END IF;

END;
$$;

SET CONSTRAINTS ALL IMMEDIATE;


ROLLBACK;

BEGIN TRANSACTION READ ONLY;

DO $$
BEGIN
    IF (SELECT COUNT(*) FROM public.daily_checkins) <> 180
       OR (SELECT COUNT(*) FROM public.panic_events) <> 60
       OR (SELECT COUNT(*) FROM role3_analytics.checkin_facts) <> 180
       OR (SELECT COUNT(*) FROM role3_analytics.panic_facts) <> 60
    THEN
        RAISE EXCEPTION 'Post-rollback record counts incorrect.';
    END IF;

END;
$$;

SELECT goal_id, current_streak, longest_streak
FROM public.streak_stats
ORDER BY goal_id;

COMMIT;
