# Analytics Architecture

## Data model

The application retains daily_checkins and panic_events as authoritative
source tables.

The role3_analytics schema stores partitioned projections of the
source records. Check-in facts contain the recovery goal identifier,
check-in date, status and urge level. Panic facts contain the event
identifier, user identifier, goal identifier, occurrence time,
urge level and outcome.

Monthly range partitions organize historical records. Default
partitions retain records outside the predefined monthly ranges.

## Synchronization

Database triggers maintain the analytics facts within the source
transaction. Deferred foreign keys preserve references to the
authoritative records.

Source inserts, updates, deletes and transaction rollbacks are reflected
in the analytics storage.

## Retrieval

The role3_recovery_trends function generates daily, weekly and monthly
aggregations for the authenticated user's recovery goal.

The function returns counts, percentages, average urge measurements,
panic-event outcomes and previous-period changes.

## Security

Direct application-role access to the analytics schema is restricted.

The analytics function verifies authentication and recovery goal
ownership before retrieving records.

The partition maintenance function is restricted to the database
administrator.

## Frontend

The React analytics component provides summary metrics, historical
charts and detailed recovery records. Its RPC interface accepts
the application's authenticated Supabase client.

## Performance

Time-range partitioning and indexes support historical retrieval.
The benchmark scripts compare regular and partitioned storage
using synthetic data.

Partitioning does not guarantee faster execution for every query.
Performance depends on query selectivity and execution plans.
