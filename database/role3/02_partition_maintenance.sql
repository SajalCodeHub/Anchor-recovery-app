BEGIN;



CREATE FUNCTION role3_analytics.ensure_monthly_partitions(
    p_month date
)
RETURNS integer
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
SET timezone = 'UTC'
SET datestyle = 'ISO, YMD'
AS $function$
DECLARE
    v_start date;
    v_end date;
    v_parent text;
    v_child text;
    v_default text;
    v_key text;
    v_lower text;
    v_upper text;
    v_expected_bounds text;
    v_actual_bounds text;
    v_child_oid oid;
    v_has_rows boolean;
    v_created integer := 0;
BEGIN
    IF p_month IS NULL OR NOT pg_catalog.isfinite(p_month) THEN
        RAISE EXCEPTION 'A finite partition month is required.'
            USING ERRCODE = '22023';
    END IF;

    v_start := pg_catalog.date_trunc(
        'month', p_month::timestamp
    )::date;

    IF p_month <> v_start THEN
        RAISE EXCEPTION 'Use the first day of the requested month.'
            USING ERRCODE = '22023';
    END IF;

    IF v_start < DATE '2000-01-01'
       OR v_start >= DATE '2100-01-01' THEN
        RAISE EXCEPTION 'Requested month is outside the supported range.'
            USING ERRCODE = '22023';
    END IF;

    v_end := (v_start + INTERVAL '1 month')::date;

    LOCK TABLE public.daily_checkins, public.panic_events
        IN SHARE ROW EXCLUSIVE MODE;

    LOCK TABLE role3_analytics.checkin_facts,
               role3_analytics.panic_facts
        IN ACCESS EXCLUSIVE MODE;

    FOREACH v_parent IN ARRAY ARRAY[
        'checkin_facts',
        'panic_facts'
    ]
    LOOP
        v_child := v_parent || '_' ||
            pg_catalog.to_char(v_start, 'YYYY_MM');

        v_default := v_parent || '_default';

        IF v_parent = 'checkin_facts' THEN
            v_key := 'checkin_date';
            v_lower := v_start::text;
            v_upper := v_end::text;
        ELSE
            v_key := 'occurred_at';
            v_lower := (v_start::timestamptz)::text;
            v_upper := (v_end::timestamptz)::text;
        END IF;

        v_expected_bounds := pg_catalog.format(
            'FOR VALUES FROM (%L) TO (%L)',
            v_lower,
            v_upper
        );

        v_child_oid := pg_catalog.to_regclass(
            pg_catalog.format(
                'role3_analytics.%I',
                v_child
            )
        );

        IF v_child_oid IS NOT NULL THEN
            SELECT pg_catalog.pg_get_expr(
                c.relpartbound,
                c.oid
            )
            INTO v_actual_bounds
            FROM pg_catalog.pg_class c
            JOIN pg_catalog.pg_inherits i
                ON i.inhrelid = c.oid
            WHERE c.oid = v_child_oid
            AND i.inhparent = pg_catalog.to_regclass(
                pg_catalog.format(
                    'role3_analytics.%I',
                    v_parent
                )
            );

            IF NOT FOUND
               OR v_actual_bounds IS DISTINCT FROM
                  v_expected_bounds THEN
                RAISE EXCEPTION
                    'Existing relation % has unexpected partition configuration.',
                    v_child;
            END IF;

        ELSE
            EXECUTE pg_catalog.format(
                'SELECT EXISTS (
                    SELECT 1
                    FROM role3_analytics.%I
                    WHERE %I >= %L
                    AND %I < %L
                )',
                v_default,
                v_key,
                v_lower,
                v_key,
                v_upper
            )
            INTO v_has_rows;

            IF v_has_rows THEN
                RAISE EXCEPTION
                    'Default partition % contains records for requested month.',
                    v_default
                    USING ERRCODE = '55000';
            END IF;

            EXECUTE pg_catalog.format(
                'CREATE TABLE role3_analytics.%I
                 PARTITION OF role3_analytics.%I
                 FOR VALUES FROM (%L) TO (%L)',
                v_child,
                v_parent,
                v_lower,
                v_upper
            );

            v_child_oid := pg_catalog.to_regclass(
                pg_catalog.format(
                    'role3_analytics.%I',
                    v_child
                )
            );

            v_created := v_created + 1;
        END IF;

        EXECUTE pg_catalog.format(
            'ALTER TABLE role3_analytics.%I
             ENABLE ROW LEVEL SECURITY',
            v_child
        );

        EXECUTE pg_catalog.format(
            'REVOKE ALL ON TABLE role3_analytics.%I
             FROM PUBLIC, anon, authenticated, service_role',
            v_child
        );

        IF EXISTS (
            SELECT 1
            FROM pg_catalog.pg_index i
            WHERE i.indrelid = v_child_oid
            AND (
                NOT i.indisvalid
                OR NOT i.indisready
            )
        ) THEN
            RAISE EXCEPTION
                'Unhealthy indexes detected for %.',
                v_child;
        END IF;
    END LOOP;

    RETURN v_created;
END;
$function$;

REVOKE ALL ON FUNCTION
    role3_analytics.ensure_monthly_partitions(date)
FROM PUBLIC, anon, authenticated, service_role;


COMMIT;
