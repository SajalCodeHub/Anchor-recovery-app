BEGIN;

DO $$
DECLARE
    v_user_a uuid;
    v_goal_a uuid;
    v_goal_b uuid;
BEGIN
    SELECT g.user_id, g.goal_id
    INTO v_user_a, v_goal_a
    FROM public.recovery_goals g
    WHERE EXISTS (
        SELECT 1
        FROM public.daily_checkins d
        WHERE d.goal_id = g.goal_id
    )
    ORDER BY g.goal_id
    LIMIT 1;

    SELECT g.goal_id
    INTO v_goal_b
    FROM public.recovery_goals g
    WHERE g.user_id <> v_user_a
    ORDER BY g.goal_id
    LIMIT 1;

    IF v_goal_a IS NULL OR v_goal_b IS NULL THEN
        RAISE EXCEPTION
            'Two test users with separate recovery goals are required.';
    END IF;

    PERFORM set_config(
        'request.jwt.claim.sub',
        v_user_a::text,
        true
    );

    PERFORM set_config(
        'request.jwt.claims',
        json_build_object(
            'sub', v_user_a,
            'role', 'authenticated'
        )::text,
        true
    );

    PERFORM set_config(
        'role3.test.user_a',
        v_user_a::text,
        true
    );

    PERFORM set_config(
        'role3.test.goal_a',
        v_goal_a::text,
        true
    );

    PERFORM set_config(
        'role3.test.goal_b',
        v_goal_b::text,
        true
    );
END;
$$;

SET LOCAL ROLE authenticated;

DO $$
DECLARE
    v_goal_a uuid := current_setting('role3.test.goal_a')::uuid;
    v_goal_b uuid := current_setting('role3.test.goal_b')::uuid;
    v_user_a uuid := current_setting('role3.test.user_a')::uuid;
    v_today date;
    v_start date;
    v_end date;
    v_expected bigint;
    v_daily bigint;
    v_weekly bigint;
    v_monthly bigint;
    v_future_rows bigint;
BEGIN
    IF auth.uid() IS DISTINCT FROM v_user_a THEN
        RAISE EXCEPTION 'Authenticated identity mismatch.';
    END IF;

    SELECT (CURRENT_TIMESTAMP AT TIME ZONE timezone)::date
    INTO v_today
    FROM public.profiles
    WHERE id = v_user_a;

    IF v_today IS NULL THEN
        RAISE EXCEPTION 'Authenticated profile unavailable.';
    END IF;

    SELECT MIN(checkin_date),
           MAX(checkin_date) + 1,
           COUNT(*)
    INTO v_start, v_end, v_expected
    FROM public.daily_checkins
    WHERE goal_id = v_goal_a
      AND checkin_date <= v_today;

    IF v_expected = 0 THEN
        RAISE EXCEPTION 'Historical test data unavailable.';
    END IF;

    SELECT COALESCE(SUM(recorded_checkins), 0)
    INTO v_daily
    FROM public.role3_recovery_trends(
        v_goal_a, v_start, v_end, 'daily', false
    );

    SELECT COALESCE(SUM(recorded_checkins), 0)
    INTO v_weekly
    FROM public.role3_recovery_trends(
        v_goal_a, v_start, v_end, 'weekly', false
    );

    SELECT COALESCE(SUM(recorded_checkins), 0)
    INTO v_monthly
    FROM public.role3_recovery_trends(
        v_goal_a, v_start, v_end, 'monthly', false
    );

    IF v_daily <> v_expected
       OR v_weekly <> v_expected
       OR v_monthly <> v_expected THEN
        RAISE EXCEPTION 'Analytics aggregation mismatch.';
    END IF;



    SELECT COUNT(*)
    INTO v_future_rows
    FROM public.role3_recovery_trends(
        v_goal_a,
        v_today + 1,
        v_today + 10,
        'daily',
        false
    );

    IF v_future_rows <> 0 THEN
        RAISE EXCEPTION 'Future dates were included.';
    END IF;



    IF EXISTS (
        SELECT 1
        FROM public.role3_recovery_trends(
            v_goal_a,
            v_today - 7,
            v_today + 10,
            'daily',
            false
        )
        WHERE period_end_exclusive > v_today + 1
    ) THEN
        RAISE EXCEPTION 'Future calendar buckets detected.';
    END IF;



    BEGIN
        PERFORM *
        FROM public.role3_recovery_trends(
            v_goal_b,
            v_start,
            v_end,
            'monthly',
            false
        );

        RAISE EXCEPTION 'Cross-user access was incorrectly allowed.';

    EXCEPTION
        WHEN insufficient_privilege THEN
    END;


    BEGIN
        PERFORM *
        FROM public.role3_recovery_trends(
            v_goal_b,
            v_start,
            v_end,
            'monthly',
            true
        );

        RAISE EXCEPTION 'Cross-user all-panic access was allowed.';

    EXCEPTION
        WHEN insufficient_privilege THEN
    END;
END;
$$;

RESET ROLE;

DO $$
BEGIN
    IF has_function_privilege(
        'anon',
        'public.role3_recovery_trends(uuid,date,date,text,boolean)',
        'EXECUTE'
    ) THEN
        RAISE EXCEPTION 'Anonymous RPC execution is permitted.';
    END IF;


    IF (SELECT COUNT(*) FROM public.daily_checkins)
       <> (SELECT COUNT(*) FROM role3_analytics.checkin_facts) THEN
        RAISE EXCEPTION 'Check-in synchronization mismatch.';
    END IF;

    IF (SELECT COUNT(*) FROM public.panic_events)
       <> (SELECT COUNT(*) FROM role3_analytics.panic_facts) THEN
        RAISE EXCEPTION 'Panic synchronization mismatch.';
    END IF;

END;
$$;

ROLLBACK;