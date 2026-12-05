BEGIN;



CREATE OR REPLACE FUNCTION public.role3_recovery_trends(
    p_goal_id uuid,
    p_start_date date,
    p_end_date date,
    p_granularity text DEFAULT 'daily',
    p_all_user_panic boolean DEFAULT false
)
RETURNS TABLE (
    period_start date,
    period_end_exclusive date,
    calendar_days integer,
    recorded_checkins bigint,
    successful_checkins bigint,
    relapse_checkins bigint,
    unrecorded_days bigint,
    success_percentage numeric,
    relapse_percentage numeric,
    recorded_urge_levels bigint,
    missing_urge_levels bigint,
    positive_urge_checkins bigint,
    average_checkin_urge numeric,
    panic_events bigint,
    panic_urge_recordings bigint,
    positive_panic_urges bigint,
    average_panic_urge numeric,
    resolved_events bigint,
    still_struggling_events bigint,
    contacted_support_events bigint,
    missing_outcome_events bigint,
    success_change_percentage_points numeric,
    checkin_urge_change numeric,
    panic_event_count_change bigint
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
    v_user uuid;
    v_timezone text;
    v_step interval;
BEGIN
    v_user := auth.uid();

    IF v_user IS NULL THEN
        RAISE EXCEPTION 'Authentication required.'
            USING ERRCODE = '42501';
    END IF;

    IF p_goal_id IS NULL
       OR p_start_date IS NULL
       OR p_end_date IS NULL
       OR p_all_user_panic IS NULL
       OR NOT pg_catalog.isfinite(p_start_date)
       OR NOT pg_catalog.isfinite(p_end_date) THEN
        RAISE EXCEPTION 'Valid analytics parameters required.'
            USING ERRCODE = '22023';
    END IF;

    IF p_start_date < DATE '2000-01-01'
       OR p_end_date > DATE '2100-01-01' THEN
        RAISE EXCEPTION 'Date outside supported analytics range.'
            USING ERRCODE = '22023';
    END IF;

    IF p_end_date <= p_start_date
       OR p_end_date - p_start_date > 731 THEN
        RAISE EXCEPTION 'Invalid analytics date range.'
            USING ERRCODE = '22023';
    END IF;

    IF p_granularity IS NULL
       OR p_granularity NOT IN (
           'daily', 'weekly', 'monthly'
       ) THEN
        RAISE EXCEPTION 'Invalid analytics granularity.'
            USING ERRCODE = '22023';
    END IF;

        SELECT p.timezone
    INTO v_timezone
    FROM public.recovery_goals g
    JOIN public.profiles p
        ON p.id = g.user_id
    WHERE g.goal_id = p_goal_id
    AND g.user_id = v_user;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Recovery goal unavailable.'
            USING ERRCODE = '42501';
    END IF;

    IF v_timezone IS NULL OR NOT EXISTS (
        SELECT 1
        FROM pg_catalog.pg_timezone_names z
        WHERE z.name = v_timezone
    ) THEN
        RAISE EXCEPTION 'Invalid profile time zone.'
            USING ERRCODE = '22023';
    END IF;

    p_end_date := LEAST(
        p_end_date,
        (CURRENT_TIMESTAMP AT TIME ZONE v_timezone)::date + 1
    );

    IF p_end_date <= p_start_date THEN
        RETURN;
    END IF;

    v_step := CASE p_granularity
        WHEN 'daily' THEN INTERVAL '1 day'
        WHEN 'weekly' THEN INTERVAL '1 week'
        WHEN 'monthly' THEN INTERVAL '1 month'
    END;

    RETURN QUERY

    WITH buckets AS (
        SELECT
            GREATEST(s.bucket::date, p_start_date)
                AS bucket_start,

            LEAST(
                (s.bucket + v_step)::date,
                p_end_date
            ) AS bucket_end

        FROM pg_catalog.generate_series(
            pg_catalog.date_trunc(
                CASE p_granularity
                    WHEN 'daily' THEN 'day'
                    WHEN 'weekly' THEN 'week'
                    ELSE 'month'
                END,
                p_start_date::timestamp
            ),
            (p_end_date - 1)::timestamp,
            v_step
        ) AS s(bucket)
    ),

    metrics AS (
        SELECT
            b.bucket_start,
            b.bucket_end,

            b.bucket_end - b.bucket_start AS days,

            c.total,
            c.successes,
            c.relapses,

            (b.bucket_end - b.bucket_start)::bigint
                - c.total AS unrecorded,

            ROUND(
                100.0 * c.successes /
                NULLIF(c.total, 0),
                2
            ) AS success_rate,

            ROUND(
                100.0 * c.relapses /
                NULLIF(c.total, 0),
                2
            ) AS relapse_rate,

            c.urge_recordings,
            c.missing_urges,
            c.positive_urges,
            c.avg_urge,

            p.total AS panic_total,
            p.urge_recordings AS panic_urge_count,
            p.positive_urges AS panic_positive_urges,
            p.avg_urge AS panic_average_urge,
            p.resolved,
            p.struggling,
            p.support,
            p.missing_outcomes

        FROM buckets b

        CROSS JOIN LATERAL (
            SELECT
                COUNT(*) AS total,

                COUNT(*) FILTER (
                    WHERE f.status = 'success'
                ) AS successes,

                COUNT(*) FILTER (
                    WHERE f.status = 'relapse'
                ) AS relapses,

                COUNT(f.urge_level) AS urge_recordings,

                COUNT(*) FILTER (
                    WHERE f.urge_level IS NULL
                ) AS missing_urges,

                COUNT(*) FILTER (
                    WHERE f.urge_level > 0
                ) AS positive_urges,

                ROUND(AVG(f.urge_level), 2) AS avg_urge

            FROM role3_analytics.checkin_facts f
            WHERE f.goal_id = p_goal_id
            AND f.checkin_date >= b.bucket_start
            AND f.checkin_date < b.bucket_end
        ) c

        CROSS JOIN LATERAL (
            SELECT
                COUNT(*) AS total,

                COUNT(f.urge_level) AS urge_recordings,

                COUNT(*) FILTER (
                    WHERE f.urge_level > 0
                ) AS positive_urges,

                ROUND(AVG(f.urge_level), 2) AS avg_urge,

                COUNT(*) FILTER (
                    WHERE f.outcome = 'resolved'
                ) AS resolved,

                COUNT(*) FILTER (
                    WHERE f.outcome = 'still_struggling'
                ) AS struggling,

                COUNT(*) FILTER (
                    WHERE f.outcome = 'contacted_support'
                ) AS support,

                COUNT(*) FILTER (
                    WHERE f.outcome IS NULL
                ) AS missing_outcomes

            FROM role3_analytics.panic_facts f

            WHERE f.user_id = v_user
            AND f.occurred_at <= CURRENT_TIMESTAMP
            AND (
                p_all_user_panic
                OR f.goal_id = p_goal_id
            )

            AND f.occurred_at >= (
                b.bucket_start::timestamp
                AT TIME ZONE v_timezone
            )

            AND f.occurred_at < (
                b.bucket_end::timestamp
                AT TIME ZONE v_timezone
            )
        ) p
    )

    SELECT
        m.bucket_start,
        m.bucket_end,
        m.days,
        m.total,
        m.successes,
        m.relapses,
        m.unrecorded,
        m.success_rate,
        m.relapse_rate,
        m.urge_recordings,
        m.missing_urges,
        m.positive_urges,
        m.avg_urge,
        m.panic_total,
        m.panic_urge_count,
        m.panic_positive_urges,
        m.panic_average_urge,
        m.resolved,
        m.struggling,
        m.support,
        m.missing_outcomes,

        m.success_rate - LAG(m.success_rate)
            OVER (ORDER BY m.bucket_start),

        m.avg_urge - LAG(m.avg_urge)
            OVER (ORDER BY m.bucket_start),

        m.panic_total - LAG(m.panic_total)
            OVER (ORDER BY m.bucket_start)

    FROM metrics m
    ORDER BY m.bucket_start;
END;
$function$;

REVOKE ALL ON FUNCTION public.role3_recovery_trends(
    uuid, date, date, text, boolean
)
FROM PUBLIC, anon, authenticated, service_role;

GRANT EXECUTE ON FUNCTION public.role3_recovery_trends(
    uuid, date, date, text, boolean
)
TO authenticated;




COMMIT;
