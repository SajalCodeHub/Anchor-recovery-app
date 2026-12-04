# Analytics Architecture

## Data Model

The daily_checkins, panic_events and journal_entries tables remain
authoritative application data sources.

The role3_analytics schema stores partitioned projections of recovery
check-ins and panic events.

Check-in facts contain the goal identifier, check-in date, status
and urge level.

Panic facts contain the event identifier, user identifier, optional
goal identifier, occurrence timestamp, urge level and outcome.

Monthly range partitions organize time-series records. Default
partitions accommodate dates outside the predefined monthly ranges.

Journal stress analytics reads stress_level directly from the original
journal table using user ownership and date-range filters.

Journal titles, body text, tags, details and search content are not
copied into the analytics schema or returned by the stress API.

## Synchronization

Database triggers maintain check-in and panic projections within
the same source transaction.

Deferred foreign keys preserve references to authoritative records.

Source inserts, updates, deletes and transaction rollbacks are
reflected in the analytics projections.

Journal stress retrieval does not require a separate synchronization
trigger because it queries the authoritative journal table directly.

## Retrieval

The role3_recovery_trends and role3_journal_stress functions generate
daily, weekly and monthly results.

Both functions validate authentication, goal ownership, date range
and aggregation interval.

Profile timezone determines the local calendar boundary and the
grouping of timestamp-based panic events.

## Security

Direct application-role access to private analytics storage is
restricted.

The recovery function uses SECURITY DEFINER, an empty search path
and explicit ownership validation.

The journal stress function uses SECURITY INVOKER, an empty search
path, explicit ownership validation and existing journal RLS policies.

Partition maintenance is restricted to database administrators.

## Frontend

The Trends feature is integrated into the authenticated React
application.

Independent recovery and stress requests provide summary metrics,
historical charts and detailed recovery records.

Filter changes and visible-page polling update the displayed results.
Obsolete requests are cancelled and prevented from replacing newer
results.

The shared application uses actual Supabase responses rather than
demonstration data.

## Performance

Time-range partitioning and indexes support historical retrieval.

The benchmark scripts use synthetic workloads to compare partition
pruning and analytics execution performance.

Partitioning does not guarantee faster execution for every query.
Performance depends on query selectivity and execution plans.
