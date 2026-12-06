WITH checkin_differences AS (
    (
        SELECT goal_id, checkin_date, status, urge_level
        FROM public.daily_checkins
        EXCEPT ALL
        SELECT goal_id, checkin_date, status, urge_level
        FROM role3_analytics.checkin_facts
    )
    UNION ALL
    (
        SELECT goal_id, checkin_date, status, urge_level
        FROM role3_analytics.checkin_facts
        EXCEPT ALL
        SELECT goal_id, checkin_date, status, urge_level
        FROM public.daily_checkins
    )
),
panic_differences AS (
    (
        SELECT id, user_id, goal_id, occurred_at, urge_level, outcome
        FROM public.panic_events
        EXCEPT ALL
        SELECT id, user_id, goal_id, occurred_at, urge_level, outcome
        FROM role3_analytics.panic_facts
    )
    UNION ALL
    (
        SELECT id, user_id, goal_id, occurred_at, urge_level, outcome
        FROM role3_analytics.panic_facts
        EXCEPT ALL
        SELECT id, user_id, goal_id, occurred_at, urge_level, outcome
        FROM public.panic_events
    )
),
analytics_tables AS (
    SELECT c.oid, c.relname, c.relrowsecurity, c.relispartition
    FROM pg_class c
    JOIN pg_namespace n ON n.oid = c.relnamespace
    WHERE n.nspname = 'role3_analytics'
      AND c.relkind IN ('r', 'p')
),
api_functions AS (
    SELECT
        p.oid,
        p.proname,
        p.prosecdef,
        p.proconfig,
        pg_get_userbyid(p.proowner) AS function_owner,
        has_function_privilege(
            'authenticated', p.oid, 'EXECUTE'
        ) AS authenticated_execute,
        has_function_privilege(
            'anon', p.oid, 'EXECUTE'
        ) AS anonymous_execute,
        has_function_privilege(
            'service_role', p.oid, 'EXECUTE'
        ) AS service_role_execute
    FROM pg_proc p
    WHERE p.oid IN (
        to_regprocedure(
            'public.role3_recovery_trends(uuid,date,date,text,boolean)'
        ),
        to_regprocedure(
            'public.role3_journal_stress(uuid,date,date,text,boolean)'
        )
    )
)
SELECT
    current_database() AS database_name,

    (SELECT COUNT(*) FROM public.daily_checkins) AS checkins,
    (SELECT COUNT(*) FROM role3_analytics.checkin_facts) AS checkin_facts,

    (SELECT COUNT(*) FROM public.panic_events) AS panic_events,
    (SELECT COUNT(*) FROM role3_analytics.panic_facts) AS panic_facts,

    (SELECT COUNT(*) FROM checkin_differences)
        AS checkin_differences,

    (SELECT COUNT(*) FROM panic_differences)
        AS panic_differences,

    (SELECT COUNT(*) FROM analytics_tables)
        AS analytics_table_count,

    (SELECT COUNT(*) FROM analytics_tables WHERE relispartition)
        AS partition_count,

    (SELECT COUNT(*) FROM analytics_tables WHERE NOT relrowsecurity)
        AS tables_without_rls,

    (
        SELECT COUNT(*)
        FROM pg_index i
        JOIN analytics_tables t ON t.oid = i.indrelid
        WHERE NOT i.indisvalid OR NOT i.indisready
    ) AS unhealthy_indexes,

    (
        SELECT COUNT(*)
        FROM analytics_tables t
        CROSS JOIN (
            VALUES ('anon'), ('authenticated'), ('service_role')
        ) AS r(role_name)
        WHERE has_table_privilege(
            r.role_name, t.oid,
            'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER'
        )
    ) AS application_table_access_count,

    (
        SELECT COUNT(*)
        FROM (
            VALUES ('anon'), ('authenticated'), ('service_role')
        ) AS r(role_name)
        WHERE has_schema_privilege(
            r.role_name, 'role3_analytics', 'USAGE,CREATE'
        )
    ) AS application_schema_access_count,

    (
        SELECT COUNT(*)
        FROM pg_trigger t
        WHERE NOT t.tgisinternal
          AND t.tgenabled IN ('O', 'A')
          AND (
              (
                  t.tgrelid = to_regclass('public.daily_checkins')
                  AND t.tgname IN (
                      'role3_sync_checkin_fact',
                      'role3_prevent_checkin_truncate'
                  )
              )
              OR
              (
                  t.tgrelid = to_regclass('public.panic_events')
                  AND t.tgname IN (
                      'role3_sync_panic_fact',
                      'role3_prevent_panic_truncate'
                  )
              )
          )
    ) AS enabled_analytics_source_triggers,

    (
        SELECT COUNT(*) = 2 AND COALESCE(bool_and(
            authenticated_execute
            AND NOT anonymous_execute
            AND NOT service_role_execute
        ), false)
        FROM api_functions
    ) AS analytics_api_permissions_correct,

    (
        SELECT COALESCE(jsonb_agg(to_jsonb(f)), '[]'::jsonb)
        FROM api_functions f
    ) AS api_details,

    (
        SELECT COUNT(*)
        FROM (
            VALUES ('anon'), ('authenticated'), ('service_role')
        ) AS r(role_name)
        WHERE has_function_privilege(
            r.role_name,
            to_regprocedure(
                'role3_analytics.ensure_monthly_partitions(date)'
            ),
            'EXECUTE'
        )
    ) AS application_partition_maintenance_access,

    to_regprocedure(
        'role3_analytics.ensure_monthly_partitions(date)'
    ) IS NOT NULL AS partition_maintenance_installed;
