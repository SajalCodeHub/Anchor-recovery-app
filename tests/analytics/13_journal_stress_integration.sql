BEGIN;

DO $$
BEGIN
    IF current_database() !~ '^anchor_role3_stress_[0-9]{8}_[0-9]{6}$' THEN
        RAISE EXCEPTION 'Invalid test database.';
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM public.recovery_goals
        WHERE goal_id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'
          AND user_id = '11111111-1111-4111-8111-111111111111'
    ) OR NOT EXISTS (
        SELECT 1 FROM public.recovery_goals
        WHERE goal_id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'
          AND user_id = '22222222-2222-4222-8222-222222222222'
    ) THEN
        RAISE EXCEPTION 'Required test accounts are missing.';
    END IF;
END;
$$;

SET LOCAL ROLE authenticated;

SELECT set_config(
    'request.jwt.claim.sub',
    '11111111-1111-4111-8111-111111111111',
    true
);

INSERT INTO public.journal_entries
    (id, user_id, goal_id, entry_date, body, stress_level)
VALUES
    ('10000000-0000-4000-8000-000000000001',
     auth.uid(), 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
     DATE '2026-11-16', 'Stress calculation test', 0),
    ('10000000-0000-4000-8000-000000000002',
     auth.uid(), 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
     DATE '2026-11-16', 'Stress calculation test', 8),
    ('10000000-0000-4000-8000-000000000003',
     auth.uid(), 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
     DATE '2026-11-16', 'Missing measurement test', NULL),
    ('10000000-0000-4000-8000-000000000004',
     auth.uid(), 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
     DATE '2026-11-17', 'Stress calculation test', 6),
    ('10000000-0000-4000-8000-000000000005',
     auth.uid(), NULL,
     DATE '2026-11-16', 'Unlinked journal test', 10);

SELECT set_config(
    'request.jwt.claim.sub',
    '22222222-2222-4222-8222-222222222222',
    true
);

INSERT INTO public.journal_entries
    (id, user_id, goal_id, entry_date, body, stress_level)
VALUES
    ('20000000-0000-4000-8000-000000000001',
     auth.uid(), 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
     DATE '2026-11-16', 'Ownership isolation test', 9);

SELECT set_config(
    'request.jwt.claim.sub',
    '11111111-1111-4111-8111-111111111111',
    true
);

DO $$
DECLARE
    r record;
    v_interval text;
BEGIN
    SELECT * INTO STRICT r
    FROM public.role3_journal_stress(
        'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
        '2026-11-16', '2026-11-17', 'daily', false
    );

    IF ROW(
        r.journal_entries,
        r.recorded_stress_levels,
        r.missing_stress_levels,
        r.average_stress,
        r.minimum_stress,
        r.maximum_stress
    ) IS DISTINCT FROM ROW(
        3::bigint, 2::bigint, 1::bigint,
        4::numeric, 0::smallint, 8::smallint
    ) THEN
        RAISE EXCEPTION 'Goal-specific stress calculation failed.';
    END IF;

    SELECT * INTO STRICT r
    FROM public.role3_journal_stress(
        'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
        '2026-11-16', '2026-11-17', 'daily', true
    );

    IF r.journal_entries IS DISTINCT FROM 4::bigint
       OR r.average_stress IS DISTINCT FROM 6::numeric THEN
        RAISE EXCEPTION 'User-wide stress calculation failed.';
    END IF;

    SELECT * INTO STRICT r
    FROM public.role3_journal_stress(
        'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
        '2026-11-16', '2026-11-19', 'daily', false
    )
    WHERE period_start = DATE '2026-11-17';

    IF r.stress_change IS DISTINCT FROM 2::numeric THEN
        RAISE EXCEPTION 'Period-to-period stress change failed.';
    END IF;

    SELECT * INTO STRICT r
    FROM public.role3_journal_stress(
        'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
        '2026-11-18', '2026-11-19', 'daily', false
    );

    IF r.journal_entries IS DISTINCT FROM 0::bigint
       OR r.average_stress IS NOT NULL THEN
        RAISE EXCEPTION 'Empty-period handling failed.';
    END IF;

    FOREACH v_interval IN ARRAY ARRAY['weekly', 'monthly']
    LOOP
        SELECT * INTO STRICT r
        FROM public.role3_journal_stress(
            'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
            '2026-11-16', '2026-11-19', v_interval, false
        );

        IF r.journal_entries IS DISTINCT FROM 4::bigint
           OR r.recorded_stress_levels IS DISTINCT FROM 3::bigint
           OR r.average_stress IS DISTINCT FROM 4.67::numeric THEN
            RAISE EXCEPTION 'Aggregation failed: %', v_interval;
        END IF;
    END LOOP;

    IF EXISTS (
        SELECT 1
        FROM public.journal_entries
        WHERE user_id = '22222222-2222-4222-8222-222222222222'
    ) THEN
        RAISE EXCEPTION 'Journal ownership isolation failed.';
    END IF;

    BEGIN
        PERFORM public.role3_journal_stress(
            'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
            '2026-11-16', '2026-11-19', 'daily', false
        );

        RAISE EXCEPTION 'Foreign goal access was allowed.';
    EXCEPTION
        WHEN insufficient_privilege THEN NULL;
    END;

    BEGIN
        PERFORM public.role3_journal_stress(
            'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
            '2026-11-16', '2026-11-19', 'daily', true
        );

        RAISE EXCEPTION 'Foreign goal access was allowed in user-wide mode.';
    EXCEPTION
        WHEN insufficient_privilege THEN NULL;
    END;

    BEGIN
        INSERT INTO public.journal_entries
            (user_id, goal_id, entry_date, body, stress_level)
        VALUES (
            auth.uid(),
            'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
            '2026-11-16',
            'Foreign goal association test',
            5
        );

        RAISE EXCEPTION 'Foreign goal association was allowed.';
    EXCEPTION
        WHEN insufficient_privilege THEN NULL;
    END;

    BEGIN
        INSERT INTO public.journal_entries
            (user_id, goal_id, entry_date, body, stress_level)
        VALUES (
            auth.uid(),
            'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
            '2026-11-16',
            'Invalid stress range test',
            11
        );

        RAISE EXCEPTION 'Invalid stress value was allowed.';
    EXCEPTION
        WHEN check_violation THEN NULL;
    END;

    UPDATE public.journal_entries
    SET stress_level = 10
    WHERE id = '10000000-0000-4000-8000-000000000002';

    SELECT * INTO STRICT r
    FROM public.role3_journal_stress(
        'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
        '2026-11-16', '2026-11-17', 'daily', false
    );

    IF r.average_stress IS DISTINCT FROM 5::numeric THEN
        RAISE EXCEPTION 'Stress update visibility failed.';
    END IF;

    DELETE FROM public.journal_entries
    WHERE id = '10000000-0000-4000-8000-000000000002';

    SELECT * INTO STRICT r
    FROM public.role3_journal_stress(
        'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
        '2026-11-16', '2026-11-17', 'daily', false
    );

    IF r.average_stress IS DISTINCT FROM 0::numeric
       OR r.recorded_stress_levels IS DISTINCT FROM 1::bigint THEN
        RAISE EXCEPTION 'Stress deletion visibility failed.';
    END IF;

    RAISE NOTICE 'Stress calculations, aggregation, updates, deletions and ownership tests passed.';
END;
$$;

SELECT *
FROM public.role3_journal_stress(
    'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
    '2026-11-16', '2026-11-19', 'daily', true
);

RESET ROLE;

SET LOCAL ROLE anon;

DO $$
BEGIN
    BEGIN
        PERFORM public.role3_journal_stress(
            'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
            '2026-11-16', '2026-11-19', 'daily', false
        );

        RAISE EXCEPTION 'Anonymous execution was allowed.';
    EXCEPTION
        WHEN insufficient_privilege THEN NULL;
    END;

    RAISE NOTICE 'Anonymous access test passed.';
END;
$$;

RESET ROLE;

ROLLBACK;

SELECT
    (SELECT COUNT(*) FROM public.journal_entries) AS journal_entries,
    (SELECT COUNT(*) FROM public.daily_checkins) AS checkins,
    (SELECT COUNT(*) FROM role3_analytics.checkin_facts) AS checkin_facts,
    (SELECT COUNT(*) FROM public.panic_events) AS panic_events,
    (SELECT COUNT(*) FROM role3_analytics.panic_facts) AS panic_facts;