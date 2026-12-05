BEGIN;

SET LOCAL TIME ZONE 'UTC';
SET LOCAL lock_timeout = '10s';
SET LOCAL statement_timeout = '120s';

DO $$
BEGIN
    IF current_database() NOT LIKE 'anchor_role3_deployment_%' THEN
        RAISE EXCEPTION 'Incorrect database';
    END IF;
END;
$$;

SET LOCAL ROLE authenticated;

SELECT set_config('request.jwt.claim.sub', '', true);
SELECT set_config('request.jwt.claims', '{}', true);

DO $$
BEGIN
    IF auth.uid() IS NOT NULL THEN
        RAISE EXCEPTION 'Unexpected user identity';
    END IF;

    BEGIN
        PERFORM *
        FROM public.role3_recovery_trends(
            'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
            '2026-09-01', '2026-10-01', 'monthly', false
        );

        RAISE EXCEPTION 'Unauthenticated request accepted';
    EXCEPTION
        WHEN insufficient_privilege THEN NULL;
    END;

END;
$$;

RESET ROLE;

UPDATE public.profiles SET timezone = 'America/Chicago' WHERE id = '11111111-1111-4111-8111-111111111111';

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

INSERT INTO public.panic_events (
    id, user_id, goal_id, occurred_at, urge_level, outcome
)
SELECT
    gen_random_uuid(),
    auth.uid(),
    'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
    v.ts,
    v.urge,
    'resolved'
FROM (
    VALUES
        ('2025-03-09 05:59:59+00'::timestamptz, 1),
        ('2025-03-09 06:00:00+00'::timestamptz, 3),
        ('2025-03-10 04:59:59+00'::timestamptz, 7),
        ('2025-03-10 05:00:00+00'::timestamptz, 9),
        ('2025-11-02 06:30:00+00'::timestamptz, 4),
        ('2025-11-02 07:30:00+00'::timestamptz, 6),
        ('2025-11-03 05:59:59+00'::timestamptz, 8),
        ('2025-11-03 06:00:00+00'::timestamptz, 10)
) v(ts, urge);

DO $$
DECLARE
    r record;
BEGIN
    SELECT * INTO STRICT r
    FROM public.role3_recovery_trends(
        'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
        '2025-03-09', '2025-03-10', 'daily', false
    );

    IF r.panic_events <> 2
       OR r.average_panic_urge IS DISTINCT FROM 5.00 THEN
        RAISE EXCEPTION 'Spring daylight-saving mismatch';
    END IF;


    SELECT * INTO STRICT r
    FROM public.role3_recovery_trends(
        'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
        '2025-03-10', '2025-03-11', 'daily', false
    );

    IF r.panic_events <> 1
       OR r.average_panic_urge IS DISTINCT FROM 9.00 THEN
        RAISE EXCEPTION 'Exclusive date boundary mismatch';
    END IF;


    SELECT * INTO STRICT r
    FROM public.role3_recovery_trends(
        'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
        '2025-11-02', '2025-11-03', 'daily', false
    );

    IF r.panic_events <> 3
       OR r.average_panic_urge IS DISTINCT FROM 6.00 THEN
        RAISE EXCEPTION 'Autumn daylight-saving mismatch';
    END IF;


    BEGIN
        PERFORM *
        FROM public.role3_recovery_trends(
            'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
            '2020-01-01', '2026-12-01', 'daily', true
        );

        RAISE EXCEPTION 'Oversized date range accepted';
    EXCEPTION
        WHEN invalid_parameter_value THEN NULL;
    END;

    BEGIN
        PERFORM *
        FROM public.role3_recovery_trends(
            'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
            '2026-09-01', NULL, 'monthly', true
        );

        RAISE EXCEPTION 'Null date accepted';
    EXCEPTION
        WHEN invalid_parameter_value THEN NULL;
    END;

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
BEGIN
    IF (
        SELECT sum(panic_events)
        FROM public.role3_recovery_trends(
            'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
            '2025-03-01', '2025-12-01', 'monthly', true
        )
    ) IS DISTINCT FROM 0::numeric THEN
        RAISE EXCEPTION 'Cross-user panic data exposed';
    END IF;

END;
$$;

RESET ROLE;

SET CONSTRAINTS ALL IMMEDIATE;

DO $$
BEGIN
    IF (SELECT count(*) FROM public.panic_events) <> 68
       OR (SELECT count(*) FROM role3_analytics.panic_facts) <> 68 THEN
        RAISE EXCEPTION 'Test synchronization mismatch';
    END IF;
END;
$$;

ROLLBACK;

BEGIN TRANSACTION READ ONLY;

DO $$
BEGIN
    IF (SELECT count(*) FROM public.panic_events) <> 60
       OR (SELECT count(*) FROM role3_analytics.panic_facts) <> 60 THEN
        RAISE EXCEPTION 'Baseline counts not restored';
    END IF;

    IF (
        SELECT timezone FROM public.profiles WHERE id = '11111111-1111-4111-8111-111111111111'
    ) IS DISTINCT FROM 'UTC' THEN
        RAISE EXCEPTION 'Original time zone not restored';
    END IF;

END;
$$;

COMMIT;
