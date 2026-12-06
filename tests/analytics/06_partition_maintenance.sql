BEGIN;

SET LOCAL TIME ZONE 'UTC';
SET LOCAL datestyle = 'ISO, YMD';

DO $$
DECLARE
    v_created integer;
    v_blocked boolean := false;
    v_count integer;
BEGIN
    IF current_database() NOT LIKE 'anchor_role3_deployment_%' THEN
        RAISE EXCEPTION 'Incorrect test database.';
    END IF;

    IF (
        SELECT COUNT(*)
        FROM pg_class c
        JOIN pg_namespace n
            ON n.oid = c.relnamespace
        WHERE n.nspname = 'role3_analytics'
        AND c.relkind IN ('r', 'p')
    ) <> 52 THEN
        RAISE EXCEPTION 'Unexpected initial partition count.';
    END IF;


    v_created := role3_analytics.ensure_monthly_partitions(
        DATE '2028-01-01'
    );

    IF v_created <> 2 THEN
        RAISE EXCEPTION 'Expected two new monthly partitions.';
    END IF;


    v_created := role3_analytics.ensure_monthly_partitions(
        DATE '2028-01-01'
    );

    IF v_created <> 0 THEN
        RAISE EXCEPTION 'Repeated creation was not idempotent.';
    END IF;

    v_created := role3_analytics.ensure_monthly_partitions(
        DATE '2027-12-01'
    );

    IF v_created <> 0 THEN
        RAISE EXCEPTION 'Existing partition validation failed.';
    END IF;


    BEGIN
        PERFORM role3_analytics.ensure_monthly_partitions(
            DATE '2028-01-15'
        );
    EXCEPTION
        WHEN invalid_parameter_value THEN
            v_blocked := true;
    END;

    IF NOT v_blocked THEN
        RAISE EXCEPTION 'Invalid month was accepted.';
    END IF;


    IF (
        SELECT COUNT(*)
        FROM pg_class c
        JOIN pg_namespace n
            ON n.oid = c.relnamespace
        WHERE n.nspname = 'role3_analytics'
        AND c.relkind IN ('r', 'p')
    ) <> 54 THEN
        RAISE EXCEPTION 'Unexpected expanded partition count.';
    END IF;

    IF EXISTS (
        SELECT 1
        FROM pg_class c
        JOIN pg_namespace n
            ON n.oid = c.relnamespace
        WHERE n.nspname = 'role3_analytics'
        AND c.relkind IN ('r', 'p')
        AND (
            NOT c.relrowsecurity
            OR has_table_privilege('anon', c.oid, 'SELECT')
            OR has_table_privilege('authenticated', c.oid, 'SELECT')
            OR has_table_privilege('service_role', c.oid, 'SELECT')
        )
    ) THEN
        RAISE EXCEPTION 'Partition security verification failed.';
    END IF;


    SELECT COUNT(*)
    INTO v_count
    FROM pg_index
    WHERE indrelid =
        'role3_analytics.checkin_facts_2028_01'::regclass
    AND indisvalid
    AND indisready;

    IF v_count <> 3 THEN
        RAISE EXCEPTION 'Expected three valid check-in indexes.';
    END IF;

    SELECT COUNT(*)
    INTO v_count
    FROM pg_index
    WHERE indrelid =
        'role3_analytics.panic_facts_2028_01'::regclass
    AND indisvalid
    AND indisready;

    IF v_count <> 4 THEN
        RAISE EXCEPTION 'Expected four valid panic indexes.';
    END IF;


    IF has_function_privilege(
        'anon',
        'role3_analytics.ensure_monthly_partitions(date)',
        'EXECUTE'
    ) OR has_function_privilege(
        'authenticated',
        'role3_analytics.ensure_monthly_partitions(date)',
        'EXECUTE'
    ) OR has_function_privilege(
        'service_role',
        'role3_analytics.ensure_monthly_partitions(date)',
        'EXECUTE'
    ) THEN
        RAISE EXCEPTION 'Unauthorized maintenance execution privilege.';
    END IF;

END;
$$;

INSERT INTO public.daily_checkins (
    goal_id,
    checkin_date,
    status,
    urge_level
)
VALUES (
    'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
    DATE '2028-01-01',
    'success',
    4
);

INSERT INTO public.panic_events (
    id,
    user_id,
    goal_id,
    occurred_at,
    urge_level,
    outcome
)
VALUES (
    '77777777-7777-4777-8777-777777777777',
    '11111111-1111-4111-8111-111111111111',
    'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
    TIMESTAMPTZ '2028-01-01 00:00:00+00',
    6,
    'resolved'
);

SET CONSTRAINTS ALL IMMEDIATE;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1
        FROM role3_analytics.checkin_facts
        WHERE goal_id =
            'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'
        AND checkin_date = DATE '2028-01-01'
        AND urge_level = 4
        AND tableoid =
            'role3_analytics.checkin_facts_2028_01'::regclass
    ) THEN
        RAISE EXCEPTION 'New check-in partition routing failed.';
    END IF;

    IF NOT EXISTS (
        SELECT 1
        FROM role3_analytics.panic_facts
        WHERE id =
            '77777777-7777-4777-8777-777777777777'
        AND urge_level = 6
        AND tableoid =
            'role3_analytics.panic_facts_2028_01'::regclass
    ) THEN
        RAISE EXCEPTION 'New panic partition routing failed.';
    END IF;

END;
$$;

INSERT INTO public.daily_checkins (
    goal_id,
    checkin_date,
    status,
    urge_level
)
VALUES (
    'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
    DATE '2028-03-01',
    'success',
    2
);

INSERT INTO public.panic_events (
    id,
    user_id,
    goal_id,
    occurred_at,
    urge_level,
    outcome
)
VALUES (
    '88888888-8888-4888-8888-888888888888',
    '11111111-1111-4111-8111-111111111111',
    'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
    TIMESTAMPTZ '2028-03-01 00:00:00+00',
    7,
    'resolved'
);

DO $$
DECLARE
    v_blocked boolean := false;
BEGIN
    IF NOT EXISTS (
        SELECT 1
        FROM role3_analytics.checkin_facts_default
        WHERE checkin_date = DATE '2028-03-01'
        AND goal_id =
            'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'
    ) OR NOT EXISTS (
        SELECT 1
        FROM role3_analytics.panic_facts_default
        WHERE id =
            '88888888-8888-4888-8888-888888888888'
    ) THEN
        RAISE EXCEPTION 'Expected default partition records missing.';
    END IF;

    BEGIN
        PERFORM role3_analytics.ensure_monthly_partitions(
            DATE '2028-03-01'
        );
    EXCEPTION
        WHEN SQLSTATE '55000' THEN
            IF SQLERRM NOT LIKE
                'Default partition % contains records for requested month.'
            THEN
                RAISE;
            END IF;

            v_blocked := true;
    END;

    IF NOT v_blocked THEN
        RAISE EXCEPTION 'Occupied default partition was not protected.';
    END IF;

    IF to_regclass(
        'role3_analytics.checkin_facts_2028_03'
    ) IS NOT NULL OR to_regclass(
        'role3_analytics.panic_facts_2028_03'
    ) IS NOT NULL THEN
        RAISE EXCEPTION 'Unexpected partially created partitions.';
    END IF;

    IF NOT EXISTS (
        SELECT 1
        FROM role3_analytics.checkin_facts_default
        WHERE checkin_date = DATE '2028-03-01'
        AND goal_id =
            'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'
        AND urge_level = 2
    ) OR NOT EXISTS (
        SELECT 1
        FROM role3_analytics.panic_facts_default
        WHERE id =
            '88888888-8888-4888-8888-888888888888'
        AND urge_level = 7
    ) THEN
        RAISE EXCEPTION 'Default partition records were not preserved.';
    END IF;

END;
$$;

DO $$
BEGIN
    IF (SELECT COUNT(*) FROM public.daily_checkins) <> 182
    OR (SELECT COUNT(*) FROM role3_analytics.checkin_facts) <> 182
    OR (SELECT COUNT(*) FROM public.panic_events) <> 62
    OR (SELECT COUNT(*) FROM role3_analytics.panic_facts) <> 62 THEN
        RAISE EXCEPTION 'Unexpected temporary test record counts.';
    END IF;

    IF EXISTS (
        SELECT goal_id, checkin_date, status, urge_level
        FROM public.daily_checkins
        EXCEPT ALL
        SELECT goal_id, checkin_date, status, urge_level
        FROM role3_analytics.checkin_facts
    ) OR EXISTS (
        SELECT goal_id, checkin_date, status, urge_level
        FROM role3_analytics.checkin_facts
        EXCEPT ALL
        SELECT goal_id, checkin_date, status, urge_level
        FROM public.daily_checkins
    ) THEN
        RAISE EXCEPTION 'Check-in projection mismatch.';
    END IF;

    IF EXISTS (
        SELECT id, user_id, goal_id, occurred_at, urge_level, outcome
        FROM public.panic_events
        EXCEPT ALL
        SELECT id, user_id, goal_id, occurred_at, urge_level, outcome
        FROM role3_analytics.panic_facts
    ) OR EXISTS (
        SELECT id, user_id, goal_id, occurred_at, urge_level, outcome
        FROM role3_analytics.panic_facts
        EXCEPT ALL
        SELECT id, user_id, goal_id, occurred_at, urge_level, outcome
        FROM public.panic_events
    ) THEN
        RAISE EXCEPTION 'Panic projection mismatch.';
    END IF;

END;
$$;


ROLLBACK;
