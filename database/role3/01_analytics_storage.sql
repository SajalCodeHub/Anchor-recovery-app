
BEGIN;



SET LOCAL TIME ZONE 'UTC';
SET LOCAL lock_timeout = '10s';

LOCK TABLE public.daily_checkins, public.panic_events
IN SHARE ROW EXCLUSIVE MODE;

CREATE SCHEMA role3_analytics;

REVOKE ALL ON SCHEMA role3_analytics
FROM PUBLIC, anon, authenticated, service_role;

CREATE TABLE role3_analytics.checkin_facts
(
    goal_id uuid NOT NULL,
    checkin_date date NOT NULL,
    status text NOT NULL,
    urge_level smallint,

    PRIMARY KEY (goal_id, checkin_date),

    CHECK (status IN ('success', 'relapse')),

    CHECK (urge_level BETWEEN 0 AND 10),

    FOREIGN KEY (goal_id, checkin_date)
        REFERENCES public.daily_checkins(goal_id, checkin_date)
        DEFERRABLE INITIALLY DEFERRED
)
PARTITION BY RANGE (checkin_date);

CREATE TABLE role3_analytics.panic_facts
(
    id uuid NOT NULL,
    user_id uuid NOT NULL,
    goal_id uuid,
    occurred_at timestamptz NOT NULL,
    urge_level smallint,
    outcome text,

    PRIMARY KEY (id, occurred_at),

    CHECK (urge_level BETWEEN 0 AND 10),

    CHECK (
        outcome IN (
            'resolved',
            'still_struggling',
            'contacted_support'
        )
    ),

    FOREIGN KEY (id, occurred_at)
        REFERENCES public.panic_events(id, occurred_at)
        DEFERRABLE INITIALLY DEFERRED
)
PARTITION BY RANGE (occurred_at);

DO $$
DECLARE
    month_start date;
    month_end date;
    month_suffix text;
BEGIN
    FOR month_start IN
        SELECT generate_series(
            DATE '2026-01-01',
            DATE '2027-12-01',
            INTERVAL '1 month'
        )::date
    LOOP
        month_end :=
            (month_start + INTERVAL '1 month')::date;

        month_suffix := to_char(month_start, 'YYYY_MM');

        EXECUTE format(
            'CREATE TABLE role3_analytics.%I
             PARTITION OF role3_analytics.checkin_facts
             FOR VALUES FROM (%L) TO (%L)',
            'checkin_facts_' || month_suffix,
            month_start,
            month_end
        );

        EXECUTE format(
            'CREATE TABLE role3_analytics.%I
             PARTITION OF role3_analytics.panic_facts
             FOR VALUES FROM (%L) TO (%L)',
            'panic_facts_' || month_suffix,
            month_start::timestamptz,
            month_end::timestamptz
        );
    END LOOP;
END;
$$;

CREATE TABLE role3_analytics.checkin_facts_default
PARTITION OF role3_analytics.checkin_facts
DEFAULT;

CREATE TABLE role3_analytics.panic_facts_default
PARTITION OF role3_analytics.panic_facts
DEFAULT;

CREATE INDEX role3_checkin_date_idx
ON role3_analytics.checkin_facts(checkin_date);

CREATE INDEX role3_checkin_urge_idx
ON role3_analytics.checkin_facts(goal_id, checkin_date)
INCLUDE (urge_level)
WHERE urge_level IS NOT NULL;

CREATE INDEX role3_panic_user_time_idx
ON role3_analytics.panic_facts(user_id, occurred_at DESC);

CREATE INDEX role3_panic_goal_time_idx
ON role3_analytics.panic_facts(goal_id, occurred_at DESC)
WHERE goal_id IS NOT NULL;

CREATE INDEX role3_panic_urge_idx
ON role3_analytics.panic_facts(user_id, occurred_at)
INCLUDE (urge_level)
WHERE urge_level IS NOT NULL;

DO $$
DECLARE
    relation_record record;
BEGIN
    FOR relation_record IN
        SELECT c.relname
        FROM pg_class c
        JOIN pg_namespace n ON n.oid = c.relnamespace
        WHERE n.nspname = 'role3_analytics'
        AND c.relkind IN ('r', 'p')
    LOOP
        EXECUTE format(
            'ALTER TABLE role3_analytics.%I
             ENABLE ROW LEVEL SECURITY',
            relation_record.relname
        );
    END LOOP;
END;
$$;

REVOKE ALL ON ALL TABLES IN SCHEMA role3_analytics
FROM PUBLIC, anon, authenticated, service_role;

ALTER DEFAULT PRIVILEGES IN SCHEMA role3_analytics
REVOKE ALL ON TABLES
FROM PUBLIC, anon, authenticated, service_role;

CREATE FUNCTION role3_analytics.sync_checkin_fact()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
    IF TG_OP = 'DELETE' THEN
        DELETE FROM role3_analytics.checkin_facts
        WHERE goal_id = OLD.goal_id
          AND checkin_date = OLD.checkin_date;

        RETURN OLD;
    END IF;

    IF TG_OP = 'UPDATE' THEN
        IF ROW(OLD.goal_id, OLD.checkin_date)
           IS DISTINCT FROM
           ROW(NEW.goal_id, NEW.checkin_date)
        THEN
            DELETE FROM role3_analytics.checkin_facts
            WHERE goal_id = OLD.goal_id
              AND checkin_date = OLD.checkin_date;
        END IF;
    END IF;

    INSERT INTO role3_analytics.checkin_facts
    (
        goal_id,
        checkin_date,
        status,
        urge_level
    )
    VALUES
    (
        NEW.goal_id,
        NEW.checkin_date,
        NEW.status,
        NEW.urge_level
    )
    ON CONFLICT (goal_id, checkin_date)
    DO UPDATE SET
        status = EXCLUDED.status,
        urge_level = EXCLUDED.urge_level;

    RETURN NEW;
END;
$$;

CREATE FUNCTION role3_analytics.sync_panic_fact()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
    IF TG_OP = 'DELETE' THEN
        DELETE FROM role3_analytics.panic_facts
        WHERE id = OLD.id
          AND occurred_at = OLD.occurred_at;

        RETURN OLD;
    END IF;

    IF TG_OP = 'UPDATE' THEN
        IF ROW(OLD.id, OLD.occurred_at)
           IS DISTINCT FROM
           ROW(NEW.id, NEW.occurred_at)
        THEN
            DELETE FROM role3_analytics.panic_facts
            WHERE id = OLD.id
              AND occurred_at = OLD.occurred_at;
        END IF;
    END IF;

    INSERT INTO role3_analytics.panic_facts
    (
        id,
        user_id,
        goal_id,
        occurred_at,
        urge_level,
        outcome
    )
    VALUES
    (
        NEW.id,
        NEW.user_id,
        NEW.goal_id,
        NEW.occurred_at,
        NEW.urge_level,
        NEW.outcome
    )
    ON CONFLICT (id, occurred_at)
    DO UPDATE SET
        user_id = EXCLUDED.user_id,
        goal_id = EXCLUDED.goal_id,
        urge_level = EXCLUDED.urge_level,
        outcome = EXCLUDED.outcome;

    RETURN NEW;
END;
$$;

CREATE FUNCTION role3_analytics.prevent_source_truncate()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $$
BEGIN
    RAISE EXCEPTION
        'TRUNCATE is disabled for synchronized analytics source tables.';
END;
$$;

REVOKE ALL ON ALL FUNCTIONS IN SCHEMA role3_analytics
FROM PUBLIC, anon, authenticated, service_role;

ALTER DEFAULT PRIVILEGES IN SCHEMA role3_analytics
REVOKE EXECUTE ON FUNCTIONS FROM PUBLIC;

CREATE TRIGGER role3_sync_checkin_fact
AFTER INSERT OR UPDATE OR DELETE
ON public.daily_checkins
FOR EACH ROW
EXECUTE FUNCTION role3_analytics.sync_checkin_fact();

CREATE TRIGGER role3_sync_panic_fact
AFTER INSERT OR UPDATE OR DELETE
ON public.panic_events
FOR EACH ROW
EXECUTE FUNCTION role3_analytics.sync_panic_fact();

CREATE TRIGGER role3_prevent_checkin_truncate
BEFORE TRUNCATE ON public.daily_checkins
FOR EACH STATEMENT
EXECUTE FUNCTION role3_analytics.prevent_source_truncate();

CREATE TRIGGER role3_prevent_panic_truncate
BEFORE TRUNCATE ON public.panic_events
FOR EACH STATEMENT
EXECUTE FUNCTION role3_analytics.prevent_source_truncate();

INSERT INTO role3_analytics.checkin_facts
(
    goal_id,
    checkin_date,
    status,
    urge_level
)
SELECT
    goal_id,
    checkin_date,
    status,
    urge_level
FROM public.daily_checkins;

INSERT INTO role3_analytics.panic_facts
(
    id,
    user_id,
    goal_id,
    occurred_at,
    urge_level,
    outcome
)
SELECT
    id,
    user_id,
    goal_id,
    occurred_at,
    urge_level,
    outcome
FROM public.panic_events;

DO $$
BEGIN
    IF EXISTS (
        SELECT goal_id, checkin_date, status, urge_level
        FROM public.daily_checkins
        EXCEPT ALL
        SELECT *
        FROM role3_analytics.checkin_facts
    )
    OR EXISTS (
        SELECT *
        FROM role3_analytics.checkin_facts
        EXCEPT ALL
        SELECT goal_id, checkin_date, status, urge_level
        FROM public.daily_checkins
    ) THEN
        RAISE EXCEPTION 'Check-in analytics backfill mismatch.';
    END IF;

    IF EXISTS (
        SELECT id, user_id, goal_id, occurred_at, urge_level, outcome
        FROM public.panic_events
        EXCEPT ALL
        SELECT *
        FROM role3_analytics.panic_facts
    )
    OR EXISTS (
        SELECT *
        FROM role3_analytics.panic_facts
        EXCEPT ALL
        SELECT id, user_id, goal_id, occurred_at, urge_level, outcome
        FROM public.panic_events
    ) THEN
        RAISE EXCEPTION 'Panic analytics backfill mismatch.';
    END IF;

END;
$$;

ANALYZE role3_analytics.checkin_facts;
ANALYZE role3_analytics.panic_facts;

COMMIT;
