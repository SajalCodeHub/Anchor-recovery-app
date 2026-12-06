BEGIN;

CREATE OR REPLACE FUNCTION public.role3_journal_stress(
    p_goal_id uuid,
    p_start_date date,
    p_end_date date,
    p_granularity text DEFAULT 'daily',
    p_all_user_journal boolean DEFAULT false
)
RETURNS TABLE (
    period_start date,
    period_end_exclusive date,
    journal_entries bigint,
    recorded_stress_levels bigint,
    missing_stress_levels bigint,
    average_stress numeric,
    minimum_stress smallint,
    maximum_stress smallint,
    stress_change numeric
)
LANGUAGE plpgsql
STABLE
SECURITY INVOKER
SET search_path = ''
AS $function$
DECLARE
    v_user uuid := auth.uid();
    v_timezone text;
    v_step interval;
BEGIN
    IF v_user IS NULL THEN
        RAISE EXCEPTION 'Authentication required.'
            USING ERRCODE = '42501';
    END IF;

    IF p_goal_id IS NULL
       OR p_start_date IS NULL
       OR p_end_date IS NULL
       OR p_all_user_journal IS NULL
       OR NOT pg_catalog.isfinite(p_start_date)
       OR NOT pg_catalog.isfinite(p_end_date) THEN
        RAISE EXCEPTION 'Valid analytics parameters required.'
            USING ERRCODE = '22023';
    END IF;

    IF p_start_date < DATE '2000-01-01'
       OR p_end_date > DATE '2100-01-01'
       OR p_end_date <= p_start_date
       OR p_end_date - p_start_date > 731 THEN
        RAISE EXCEPTION 'Invalid analytics date range.'
            USING ERRCODE = '22023';
    END IF;

    IF p_granularity IS NULL
       OR p_granularity NOT IN ('daily', 'weekly', 'monthly') THEN
        RAISE EXCEPTION 'Invalid analytics granularity.'
            USING ERRCODE = '22023';
    END IF;

    SELECT p.timezone
    INTO v_timezone
    FROM public.recovery_goals g
    JOIN public.profiles p ON p.id = g.user_id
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
            GREATEST(s.bucket::date, p_start_date) AS bucket_start,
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
            j.total,
            j.recorded,
            j.total - j.recorded AS missing,
            j.average_level,
            j.minimum_level,
            j.maximum_level
        FROM buckets b
        CROSS JOIN LATERAL (
            SELECT
                COUNT(*) AS total,
                COUNT(e.stress_level) AS recorded,
                ROUND(AVG(e.stress_level), 2) AS average_level,
                MIN(e.stress_level) AS minimum_level,
                MAX(e.stress_level) AS maximum_level
            FROM public.journal_entries e
            WHERE e.user_id = v_user
              AND (
                  p_all_user_journal
                  OR e.goal_id = p_goal_id
              )
              AND e.entry_date >= b.bucket_start
              AND e.entry_date < b.bucket_end
        ) j
    )
    SELECT
        m.bucket_start,
        m.bucket_end,
        m.total,
        m.recorded,
        m.missing,
        m.average_level,
        m.minimum_level,
        m.maximum_level,
        m.average_level - LAG(m.average_level)
            OVER (ORDER BY m.bucket_start)
    FROM metrics m
    ORDER BY m.bucket_start;
END;
$function$;

REVOKE ALL ON FUNCTION public.role3_journal_stress(
    uuid, date, date, text, boolean
)
FROM PUBLIC, anon, authenticated, service_role;

GRANT EXECUTE ON FUNCTION public.role3_journal_stress(
    uuid, date, date, text, boolean
)
TO authenticated;

COMMIT;