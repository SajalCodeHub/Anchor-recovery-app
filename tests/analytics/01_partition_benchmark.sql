
BEGIN;

DO $$
BEGIN
    IF current_database() <> 'anchor_role3_test' THEN
        RAISE EXCEPTION 'Incorrect database. Benchmark cancelled.';
    END IF;
END;
$$;

SET LOCAL TIME ZONE 'UTC';

CREATE SCHEMA analytics_benchmark;

REVOKE ALL ON SCHEMA analytics_benchmark
FROM PUBLIC, anon, authenticated, service_role;


CREATE TABLE analytics_benchmark.checkins_regular (
    goal_id integer NOT NULL,
    checkin_date date NOT NULL,
    status text NOT NULL,
    urge_level smallint,
    PRIMARY KEY (goal_id, checkin_date)
);


CREATE TABLE analytics_benchmark.checkins_partitioned (
    LIKE analytics_benchmark.checkins_regular
    INCLUDING ALL
)
PARTITION BY RANGE (checkin_date);


CREATE TABLE analytics_benchmark.panic_regular (
    event_id bigint NOT NULL,
    user_id integer NOT NULL,
    occurred_at timestamptz NOT NULL,
    urge_level smallint,
    PRIMARY KEY (event_id, occurred_at)
);


CREATE TABLE analytics_benchmark.panic_partitioned (
    LIKE analytics_benchmark.panic_regular
    INCLUDING ALL
)
PARTITION BY RANGE (occurred_at);


DO $$
DECLARE
    month_start date;
    month_end date;
BEGIN
    FOR month_start IN
        SELECT generate_series(
            DATE '2025-01-01',
            DATE '2026-12-01',
            INTERVAL '1 month'
        )::date
    LOOP
        month_end :=
            (month_start + INTERVAL '1 month')::date;

        EXECUTE format(
            'CREATE TABLE analytics_benchmark.%I
             PARTITION OF analytics_benchmark.checkins_partitioned
             FOR VALUES FROM (%L) TO (%L)',
            'checkins_' || to_char(month_start, 'YYYY_MM'),
            month_start,
            month_end
        );

        EXECUTE format(
            'CREATE TABLE analytics_benchmark.%I
             PARTITION OF analytics_benchmark.panic_partitioned
             FOR VALUES FROM (%L) TO (%L)',
            'panic_' || to_char(month_start, 'YYYY_MM'),
            month_start::timestamptz,
            month_end::timestamptz
        );
    END LOOP;
END;
$$;

CREATE TABLE analytics_benchmark.checkins_default
PARTITION OF analytics_benchmark.checkins_partitioned
DEFAULT;

CREATE TABLE analytics_benchmark.panic_default
PARTITION OF analytics_benchmark.panic_partitioned
DEFAULT;


INSERT INTO analytics_benchmark.checkins_regular
SELECT
    g,
    DATE '2025-01-01' + d,
    CASE
        WHEN (g + d) % 13 = 0 THEN 'relapse'
        ELSE 'success'
    END,
    ((g + d) % 11)::smallint
FROM generate_series(1, 1000) AS g
CROSS JOIN generate_series(0, 729) AS d;

INSERT INTO analytics_benchmark.checkins_partitioned
SELECT * FROM analytics_benchmark.checkins_regular;


INSERT INTO analytics_benchmark.panic_regular
SELECT
    n,
    ((n - 1) % 1000) + 1,
    TIMESTAMPTZ '2025-01-01 00:00:00+00'
        + ((n - 1) * INTERVAL '2 minutes'),
    (n % 11)::smallint
FROM generate_series(1, 500000) AS n;

INSERT INTO analytics_benchmark.panic_partitioned
SELECT * FROM analytics_benchmark.panic_regular;


CREATE INDEX benchmark_checkins_regular_date_idx
ON analytics_benchmark.checkins_regular
(checkin_date);

CREATE INDEX benchmark_checkins_partitioned_date_idx
ON analytics_benchmark.checkins_partitioned
(checkin_date);

CREATE INDEX benchmark_panic_regular_user_time_idx
ON analytics_benchmark.panic_regular
(user_id, occurred_at DESC);

CREATE INDEX benchmark_panic_partitioned_user_time_idx
ON analytics_benchmark.panic_partitioned
(user_id, occurred_at DESC);

CREATE INDEX benchmark_panic_regular_time_idx
ON analytics_benchmark.panic_regular
(occurred_at);

CREATE INDEX benchmark_panic_partitioned_time_idx
ON analytics_benchmark.panic_partitioned
(occurred_at);


DO $$
DECLARE
    r record;
BEGIN
    FOR r IN
        SELECT c.relname
        FROM pg_class c
        JOIN pg_namespace n ON n.oid = c.relnamespace
        WHERE n.nspname = 'analytics_benchmark'
        AND c.relkind IN ('r', 'p')
    LOOP
        EXECUTE format(
            'ALTER TABLE analytics_benchmark.%I
             ENABLE ROW LEVEL SECURITY',
            r.relname
        );
    END LOOP;
END;
$$;

REVOKE ALL ON ALL TABLES IN SCHEMA analytics_benchmark
FROM PUBLIC, anon, authenticated, service_role;


DO $$
BEGIN
    IF EXISTS (
        SELECT * FROM analytics_benchmark.checkins_regular
        EXCEPT ALL
        SELECT * FROM analytics_benchmark.checkins_partitioned
    )
    OR EXISTS (
        SELECT * FROM analytics_benchmark.checkins_partitioned
        EXCEPT ALL
        SELECT * FROM analytics_benchmark.checkins_regular
    ) THEN
        RAISE EXCEPTION 'Check-in benchmark data mismatch.';
    END IF;

    IF EXISTS (
        SELECT * FROM analytics_benchmark.panic_regular
        EXCEPT ALL
        SELECT * FROM analytics_benchmark.panic_partitioned
    )
    OR EXISTS (
        SELECT * FROM analytics_benchmark.panic_partitioned
        EXCEPT ALL
        SELECT * FROM analytics_benchmark.panic_regular
    ) THEN
        RAISE EXCEPTION 'Panic benchmark data mismatch.';
    END IF;

END;
$$;

ANALYZE analytics_benchmark.checkins_regular;
ANALYZE analytics_benchmark.checkins_partitioned;
ANALYZE analytics_benchmark.panic_regular;
ANALYZE analytics_benchmark.panic_partitioned;

COMMIT;
