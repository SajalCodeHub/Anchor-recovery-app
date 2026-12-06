BEGIN;

DO $$
BEGIN
    IF current_database() NOT LIKE 'anchor_role3_deployment_%' THEN
        RAISE EXCEPTION 'Incorrect test database.';
    END IF;

    IF has_function_privilege(
        'anon',
        'public.role3_recovery_trends(uuid,date,date,text,boolean)',
        'EXECUTE'
    ) OR has_function_privilege(
        'service_role',
        'public.role3_recovery_trends(uuid,date,date,text,boolean)',
        'EXECUTE'
    ) OR NOT has_function_privilege(
        'authenticated',
        'public.role3_recovery_trends(uuid,date,date,text,boolean)',
        'EXECUTE'
    ) THEN
        RAISE EXCEPTION 'Unexpected analytics execution permissions.';
    END IF;

END;
$$;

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
    r record;
    v_count bigint;
    v_blocked boolean := false;
BEGIN
    IF auth.uid() IS DISTINCT FROM
        '11111111-1111-4111-8111-111111111111'::uuid
    THEN
        RAISE EXCEPTION 'Incorrect test authentication.';
    END IF;

    SELECT *
    INTO STRICT r
    FROM public.role3_recovery_trends(
        'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
        DATE '2026-09-01',
        DATE '2026-12-01',
        'monthly',
        true
    )
    WHERE period_start = DATE '2026-09-01';

    IF r.recorded_checkins <> 30
       OR r.successful_checkins <> 28
       OR r.relapse_checkins <> 2
       OR r.success_percentage IS DISTINCT FROM 93.33
       OR r.average_checkin_urge IS DISTINCT FROM 5.20
    THEN
        RAISE EXCEPTION 'September reference metrics mismatch.';
    END IF;


    SELECT COUNT(*)
    INTO v_count
    FROM public.role3_recovery_trends(
        'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
        DATE '2026-09-01',
        DATE '2026-11-30',
        'daily',
        false
    );

    IF v_count <> 90 THEN
        RAISE EXCEPTION 'Unexpected daily bucket count.';
    END IF;


    SELECT COUNT(*)
    INTO v_count
    FROM public.role3_recovery_trends(
        'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
        DATE '2026-09-01',
        DATE '2026-11-30',
        'weekly',
        false
    );

    IF v_count <> 13 THEN
        RAISE EXCEPTION 'Unexpected weekly bucket count.';
    END IF;


    IF EXISTS (
        SELECT 1
        FROM public.role3_recovery_trends(
            'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
            DATE '2026-09-01',
            DATE '2026-11-30',
            'monthly',
            true
        ) t
        WHERE t.panic_events <> (
            SELECT COUNT(*)
            FROM public.panic_events p
            JOIN public.recovery_goals g
                ON g.goal_id =
                    'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'
            WHERE p.user_id = auth.uid()
            AND p.occurred_at >= (
                t.period_start::timestamp
                AT TIME ZONE (SELECT pz.timezone FROM public.profiles pz WHERE pz.id = g.user_id)
            )
            AND p.occurred_at < (
                t.period_end_exclusive::timestamp
                AT TIME ZONE (SELECT pz.timezone FROM public.profiles pz WHERE pz.id = g.user_id)
            )
        )
    ) THEN
        RAISE EXCEPTION 'Panic time-zone aggregation mismatch.';
    END IF;


    BEGIN
        PERFORM *
        FROM public.role3_recovery_trends(
            'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
            DATE '2026-09-01',
            DATE '2026-12-01',
            'monthly',
            true
        );
    EXCEPTION
        WHEN insufficient_privilege THEN
            v_blocked := true;
    END;

    IF NOT v_blocked THEN
        RAISE EXCEPTION 'Cross-user goal access was permitted.';
    END IF;


    v_blocked := false;

    BEGIN
        PERFORM *
        FROM public.role3_recovery_trends(
            'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
            DATE '2026-12-01',
            DATE '2026-09-01',
            'monthly',
            false
        );
    EXCEPTION
        WHEN invalid_parameter_value THEN
            v_blocked := true;
    END;

    IF NOT v_blocked THEN
        RAISE EXCEPTION 'Invalid date range accepted.';
    END IF;


    v_blocked := false;

    BEGIN
        PERFORM *
        FROM public.role3_recovery_trends(
            'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
            DATE '2026-09-01',
            DATE '2026-12-01',
            'yearly',
            false
        );
    EXCEPTION
        WHEN invalid_parameter_value THEN
            v_blocked := true;
    END;

    IF NOT v_blocked THEN
        RAISE EXCEPTION 'Invalid granularity accepted.';
    END IF;


    SELECT *
    INTO STRICT r
    FROM public.role3_recovery_trends(
        'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
        DATE '2026-08-01',
        DATE '2026-08-02',
        'daily',
        true
    );

    IF r.recorded_checkins <> 0
       OR r.unrecorded_days <> 1
       OR r.success_percentage IS NOT NULL
       OR r.average_checkin_urge IS NOT NULL
       OR r.panic_events <> 0
    THEN
        RAISE EXCEPTION 'Empty-period semantics failed.';
    END IF;


    SELECT *
    INTO STRICT r
    FROM public.role3_recovery_trends(
        'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
        DATE '2026-09-01',
        DATE '2026-12-01',
        'monthly',
        false
    )
    WHERE period_start = DATE '2026-10-01';

    IF r.success_change_percentage_points
        IS DISTINCT FROM 0.22
    OR r.checkin_urge_change
        IS DISTINCT FROM -0.23 THEN
        RAISE EXCEPTION 'Trend comparison mismatch.';
    END IF;

END;
$$;


INSERT INTO public.daily_checkins (
    goal_id,
    checkin_date,
    status,
    urge_level
)
VALUES
(
    'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
    DATE '2026-08-15',
    'success',
    0
),
(
    'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
    DATE '2026-08-16',
    'relapse',
    NULL
);

INSERT INTO public.panic_events (
    id, user_id, goal_id,
    occurred_at, urge_level, outcome
)
SELECT
    '99999999-9999-4999-8999-999999999999',
    auth.uid(),
    NULL::uuid,
    TIMESTAMP '2026-08-15 12:00:00'
        AT TIME ZONE (SELECT pz.timezone FROM public.profiles pz WHERE pz.id = g.user_id),
    8,
    'resolved'
FROM public.recovery_goals g
WHERE g.goal_id =
    'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';

DO $$
DECLARE
    r record;
BEGIN
    SELECT *
    INTO STRICT r
    FROM public.role3_recovery_trends(
        'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
        DATE '2026-08-15',
        DATE '2026-08-18',
        'monthly',
        true
    );

    IF r.recorded_checkins <> 2
       OR r.successful_checkins <> 1
       OR r.relapse_checkins <> 1
       OR r.unrecorded_days <> 1
       OR r.success_percentage IS DISTINCT FROM 50.00
       OR r.recorded_urge_levels <> 1
       OR r.missing_urge_levels <> 1
       OR r.positive_urge_checkins <> 0
       OR r.average_checkin_urge IS DISTINCT FROM 0.00
       OR r.panic_events <> 1
       OR r.average_panic_urge IS DISTINCT FROM 8.00
    THEN
        RAISE EXCEPTION 'Synthetic edge-case calculations failed.';
    END IF;


    SELECT *
    INTO STRICT r
    FROM public.role3_recovery_trends(
        'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
        DATE '2026-08-15',
        DATE '2026-08-16',
        'daily',
        false
    );

    IF r.panic_events <> 0 THEN
        RAISE EXCEPTION 'Goal-only panic scope failed.';
    END IF;


    SELECT *
    INTO STRICT r
    FROM public.role3_recovery_trends(
        'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
        DATE '2026-08-15',
        DATE '2026-08-16',
        'daily',
        true
    );

    IF r.recorded_checkins <> 1
       OR r.panic_events <> 1
       OR r.relapse_checkins <> 0 THEN
        RAISE EXCEPTION 'Exclusive end-date verification failed.';
    END IF;

END;
$$;

SELECT set_config(
    'request.jwt.claim.sub',
    '22222222-2222-4222-8222-222222222222',
    true
);

SELECT set_config(
    'request.jwt.claims',
    '{"sub":"22222222-2222-4222-8222-222222222222","role":"authenticated"}',
    true
);

DO $$
DECLARE
    r record;
    v_blocked boolean := false;
BEGIN
    SELECT *
    INTO STRICT r
    FROM public.role3_recovery_trends(
        'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
        DATE '2026-08-15',
        DATE '2026-08-18',
        'monthly',
        true
    );

    IF r.recorded_checkins <> 0
       OR r.panic_events <> 0 THEN
        RAISE EXCEPTION 'User A records leaked to User B.';
    END IF;


    BEGIN
        PERFORM *
        FROM public.role3_recovery_trends(
            'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
            DATE '2026-08-15',
            DATE '2026-08-18',
            'monthly',
            true
        );
    EXCEPTION
        WHEN insufficient_privilege THEN
            v_blocked := true;
    END;

    IF NOT v_blocked THEN
        RAISE EXCEPTION 'Reverse cross-user access was permitted.';
    END IF;


    v_blocked := false;

    BEGIN
        PERFORM COUNT(*)
        FROM role3_analytics.checkin_facts;
    EXCEPTION
        WHEN insufficient_privilege THEN
            v_blocked := true;
    END;

    IF NOT v_blocked THEN
        RAISE EXCEPTION 'Private analytics table access was permitted.';
    END IF;

END;
$$;

RESET ROLE;

SET LOCAL ROLE anon;

DO $$
DECLARE
    v_blocked boolean := false;
BEGIN
    BEGIN
        PERFORM *
        FROM public.role3_recovery_trends(
            'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
            DATE '2026-09-01',
            DATE '2026-12-01',
            'monthly',
            false
        );
    EXCEPTION
        WHEN insufficient_privilege THEN
            v_blocked := true;
    END;

    IF NOT v_blocked THEN
        RAISE EXCEPTION 'Anonymous API access was permitted.';
    END IF;

END;
$$;

RESET ROLE;

SET CONSTRAINTS ALL IMMEDIATE;

DO $$
BEGIN
    IF (SELECT COUNT(*) FROM public.daily_checkins) <> 182
    OR (SELECT COUNT(*) FROM role3_analytics.checkin_facts) <> 182
    OR (SELECT COUNT(*) FROM public.panic_events) <> 61
    OR (SELECT COUNT(*) FROM role3_analytics.panic_facts) <> 61 THEN
        RAISE EXCEPTION 'Unexpected temporary test counts.';
    END IF;

END;
$$;


ROLLBACK;
