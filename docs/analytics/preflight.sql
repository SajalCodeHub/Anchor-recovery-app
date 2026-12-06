WITH required_columns(table_name, column_name, expected_type) AS (
    VALUES
        ('profiles', 'id', 'uuid'),
        ('profiles', 'timezone', 'text'),
        ('recovery_goals', 'goal_id', 'uuid'),
        ('recovery_goals', 'user_id', 'uuid'),
        ('recovery_goals', 'goal_name', 'character varying(150)'),
        ('recovery_goals', 'start_date', 'date'),
        ('recovery_goals', 'is_active', 'boolean'),
        ('daily_checkins', 'goal_id', 'uuid'),
        ('daily_checkins', 'checkin_date', 'date'),
        ('daily_checkins', 'status', 'text'),
        ('daily_checkins', 'urge_level', 'smallint'),
        ('daily_checkins', 'updated_at', 'timestamp with time zone'),
        ('panic_events', 'id', 'uuid'),
        ('panic_events', 'user_id', 'uuid'),
        ('panic_events', 'goal_id', 'uuid'),
        ('panic_events', 'occurred_at', 'timestamp with time zone'),
        ('panic_events', 'urge_level', 'smallint'),
        ('panic_events', 'outcome', 'text'),
        ('journal_entries', 'id', 'uuid'),
        ('journal_entries', 'user_id', 'uuid'),
        ('journal_entries', 'goal_id', 'uuid'),
        ('journal_entries', 'entry_date', 'date'),
        ('journal_entries', 'stress_level', 'smallint'),
        ('trigger_categories', 'id', 'smallint')
),
actual_columns AS (
    SELECT
        c.relname AS table_name,
        a.attname AS column_name,
        format_type(a.atttypid, a.atttypmod) AS actual_type
    FROM pg_attribute a
    JOIN pg_class c ON c.oid = a.attrelid
    JOIN pg_namespace n ON n.oid = c.relnamespace
    WHERE n.nspname = 'public'
      AND a.attnum > 0
      AND NOT a.attisdropped
),
column_errors AS (
    SELECT
        r.table_name,
        r.column_name,
        r.expected_type,
        a.actual_type
    FROM required_columns r
    LEFT JOIN actual_columns a
      ON a.table_name = r.table_name
     AND a.column_name = r.column_name
    WHERE a.actual_type IS DISTINCT FROM r.expected_type
),
required_tables(table_name) AS (
    VALUES
        ('profiles'),
        ('recovery_goals'),
        ('daily_checkins'),
        ('panic_events'),
        ('journal_entries'),
        ('trigger_categories')
),
table_checks AS (
    SELECT
        r.table_name,
        c.oid IS NOT NULL AS installed,
        COALESCE(c.relrowsecurity, false) AS rls_enabled,
        COALESCE(
            has_table_privilege(
                'authenticated', c.oid, 'SELECT'
            ),
            false
        ) AS authenticated_select
    FROM required_tables r
    LEFT JOIN pg_class c
      ON c.oid = to_regclass('public.' || r.table_name)
)
SELECT
    current_database() AS database_name,
    current_user AS execution_role,
    version() AS postgres_version,

    NOT EXISTS (
        SELECT 1 FROM column_errors
    ) AS required_columns_match,

    COALESCE(
        (SELECT jsonb_agg(to_jsonb(e)) FROM column_errors e),
        '[]'::jsonb
    ) AS column_mismatches,

    COALESCE(
        (SELECT bool_and(
            installed AND rls_enabled AND authenticated_select
        ) FROM table_checks),
        false
    ) AS source_tables_ready,

    (
        SELECT jsonb_agg(to_jsonb(t))
        FROM table_checks t
    ) AS table_details,

    NOT EXISTS (
        SELECT 1
        FROM actual_columns
        WHERE table_name = 'recovery_goals'
          AND column_name = 'time_zone'
    ) AS legacy_timezone_removed,

    EXISTS (
        SELECT 1
        FROM pg_constraint c
        WHERE c.conrelid = to_regclass('public.recovery_goals')
          AND c.confrelid = to_regclass('public.profiles')
          AND c.contype = 'f'
          AND c.convalidated
    ) AS goal_profile_fk_present,

    EXISTS (
        SELECT 1
        FROM pg_trigger t
        WHERE t.tgrelid = to_regclass('public.daily_checkins')
          AND t.tgname = 'trg_daily_checkins_updated_at'
          AND t.tgfoid = to_regprocedure(
              'public.set_daily_checkin_updated_at()'
          )
          AND t.tgenabled IN ('O', 'A')
          AND NOT t.tgisinternal
    ) AS checkin_timestamp_trigger_ready,

    EXISTS (
        SELECT 1
        FROM pg_constraint c
        WHERE c.conrelid = to_regclass('public.daily_checkins')
          AND c.contype = 'p'
          AND pg_get_constraintdef(c.oid) =
              'PRIMARY KEY (goal_id, checkin_date)'
    ) AS checkin_primary_key_ready,

    EXISTS (
        SELECT 1
        FROM pg_constraint c
        WHERE c.conrelid = to_regclass('public.panic_events')
          AND c.contype = 'p'
          AND pg_get_constraintdef(c.oid) =
              'PRIMARY KEY (id, occurred_at)'
    ) AS panic_primary_key_ready,

    to_regnamespace('role3_analytics') IS NULL
        AND to_regprocedure(
            'public.role3_recovery_trends(uuid,date,date,text,boolean)'
        ) IS NULL
        AND to_regprocedure(
            'public.role3_journal_stress(uuid,date,date,text,boolean)'
        ) IS NULL
        AS fresh_analytics_installation,

    (
        SELECT COALESCE(jsonb_agg(jsonb_build_object(
            'table', c.conrelid::regclass::text,
            'name', c.conname,
            'definition', pg_get_constraintdef(c.oid),
            'validated', c.convalidated
        )), '[]'::jsonb)
        FROM pg_constraint c
        WHERE c.conrelid IN (
            SELECT to_regclass('public.' || table_name)
            FROM required_tables
        )
    ) AS source_constraints,

    (
        SELECT COALESCE(jsonb_agg(to_jsonb(p)), '[]'::jsonb)
        FROM pg_policies p
        WHERE p.schemaname = 'public'
          AND p.tablename IN (
              SELECT table_name FROM required_tables
          )
    ) AS source_policies,

    (
        SELECT COALESCE(jsonb_agg(to_jsonb(i)), '[]'::jsonb)
        FROM pg_indexes i
        WHERE i.schemaname = 'public'
          AND i.tablename IN (
              SELECT table_name FROM required_tables
          )
    ) AS source_indexes,

    pg_get_viewdef(
        to_regclass('public.streak_stats'), true
    ) AS streak_stats_definition,

    pg_get_viewdef(
        to_regclass('public.streak_periods_grace'), true
    ) AS streak_grace_definition;
