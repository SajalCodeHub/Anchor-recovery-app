
BEGIN;

DO $$
BEGIN
    IF current_database() <> 'anchor_role3_test' THEN
        RAISE EXCEPTION 'Incorrect database. Benchmark cancelled.';
    END IF;
END;
$$;

SET LOCAL TIME ZONE 'UTC';

CREATE TEMP TABLE benchmark_results (
    workload text,
    table_type text,
    run_number integer,
    planning_ms numeric,
    execution_ms numeric,
    shared_hit_blocks bigint,
    shared_read_blocks bigint
);

DO $$
DECLARE
    workload_record record;
    table_variant text;
    table_name text;
    query_text text;
    execution_plan json;
    iteration integer;
BEGIN
    FOR workload_record IN
        SELECT *
        FROM (
            VALUES
            (
                'Individual checkin history',
                'checkins',
                'WHERE goal_id = 42
                 AND checkin_date >= DATE ''2026-11-01''
                 AND checkin_date < DATE ''2026-12-01'''
            ),
            (
                'Monthly checkin aggregation',
                'checkins',
                'WHERE checkin_date >= DATE ''2026-11-01''
                 AND checkin_date < DATE ''2026-12-01'''
            ),
            (
                'Individual panic history',
                'panic',
                'WHERE user_id = 42
                 AND occurred_at >= TIMESTAMPTZ ''2026-11-01 00:00:00+00''
                 AND occurred_at < TIMESTAMPTZ ''2026-12-01 00:00:00+00'''
            ),
            (
                'Monthly panic aggregation',
                'panic',
                'WHERE occurred_at >= TIMESTAMPTZ ''2026-11-01 00:00:00+00''
                 AND occurred_at < TIMESTAMPTZ ''2026-12-01 00:00:00+00'''
            )
        ) AS workloads(workload, table_prefix, filter_sql)
    LOOP
        FOR iteration IN 0..5
        LOOP
            FOREACH table_variant IN ARRAY
                CASE WHEN iteration % 2 = 0
                    THEN ARRAY['regular', 'partitioned']
                    ELSE ARRAY['partitioned', 'regular']
                END
            LOOP
                table_name :=
                    workload_record.table_prefix ||
                    '_' || table_variant;

                query_text := format(
                    'EXPLAIN (ANALYZE, BUFFERS, FORMAT JSON)
                     SELECT COUNT(*), AVG(urge_level)
                     FROM analytics_benchmark.%I %s',
                    table_name,
                    workload_record.filter_sql
                );

                EXECUTE query_text INTO execution_plan;

                IF iteration > 0 THEN
                    INSERT INTO benchmark_results
                    VALUES (
                        workload_record.workload,
                        table_variant,
                        iteration,
                        (execution_plan->0->>'Planning Time')::numeric,
                        (execution_plan->0->>'Execution Time')::numeric,
                        COALESCE(
                            (execution_plan->0->'Plan'
                            ->>'Shared Hit Blocks')::bigint, 0
                        ),
                        COALESCE(
                            (execution_plan->0->'Plan'
                            ->>'Shared Read Blocks')::bigint, 0
                        )
                    );
                END IF;
            END LOOP;
        END LOOP;
    END LOOP;
END;
$$;


SELECT *
FROM benchmark_results
ORDER BY workload, table_type, run_number;


SELECT
    workload,
    table_type,
    COUNT(*) AS measured_runs,
    ROUND(MIN(execution_ms), 3) AS minimum_ms,
    ROUND(AVG(execution_ms), 3) AS average_ms,
    ROUND(
        (percentile_cont(0.5)
        WITHIN GROUP (ORDER BY execution_ms))::numeric,
        3
    ) AS median_ms,
    ROUND(MAX(execution_ms), 3) AS maximum_ms,
    ROUND(AVG(planning_ms), 3) AS avg_planning_ms,
    ROUND(AVG(shared_hit_blocks), 1) AS avg_buffer_hits,
    ROUND(AVG(shared_read_blocks), 1) AS avg_buffer_reads
FROM benchmark_results
GROUP BY workload, table_type
ORDER BY workload, table_type;


WITH medians AS (
    SELECT
        workload,
        table_type,
        percentile_cont(0.5)
        WITHIN GROUP (ORDER BY execution_ms)
            AS median_ms
    FROM benchmark_results
    GROUP BY workload, table_type
)
SELECT
    r.workload,
    ROUND(r.median_ms::numeric, 3)
        AS regular_ms,
    ROUND(p.median_ms::numeric, 3)
        AS partitioned_ms,
    ROUND(
        (
            (r.median_ms - p.median_ms)
            / NULLIF(r.median_ms, 0) * 100
        )::numeric,
        2
    ) AS execution_time_reduction_pct
FROM medians r
JOIN medians p ON r.workload = p.workload
WHERE r.table_type = 'regular'
AND p.table_type = 'partitioned'
ORDER BY r.workload;

ROLLBACK;
