# Role 3: Time-Series Analytics and Trend Engine

## Architecture

Role 3 maintains partitioned analytics projections of daily check-ins and
panic events. Journal stress analytics queries the original journal table
directly without duplicating private journal content.

Authoritative application records remain in the source tables.
Transactional triggers synchronize check-in and panic facts with source
inserts, updates and deletes.

The analytics schema initially contains monthly partitions for 2026 and
2027, together with default partitions.

## Database Installation

Confirm the authentication, profile, recovery goal, daily check-in,
panic-event and journal schemas before deployment.

Execute the Role 3 migrations in this order:

1. 01_analytics_storage.sql
2. 02_partition_maintenance.sql
3. 03_analytics_trend_engine.sql
4. 04_journal_stress_analytics.sql

The storage installation creates new database objects and must not be
rerun blindly against an existing installation.

Review the deployment procedure in
[deployment-runbook.md](../../docs/analytics/deployment-runbook.md).

## Analytics APIs

The role3_recovery_trends function provides recovery success, relapse,
urge intensity, positive-urge check-in counts, panic frequency,
panic outcomes and previous-period changes.

The role3_journal_stress function provides journal entry counts,
recorded and missing stress measurement counts, average stress,
minimum stress, maximum stress and previous-period stress changes.

Both functions support daily, weekly and monthly aggregation.

Date intervals have an inclusive start and exclusive end.
Future dates are excluded using the user's profile timezone.
Missing measurements remain distinct from recorded zero values.

## Application Integration

The authenticated Trends component is registered in
anchor-app/src/features.jsx.

The shared application retrieves actual database results through
the authenticated Supabase client.

Recovery and journal analytics refresh independently on filter
changes, manual refresh, browser focus and thirty-second polling.

The default ninety-day range follows the user's local calendar date.
Manually selected historical ranges remain fixed until reset.

The integrated application contains no demonstration data fallback.
The separate role3-dashboard application is retained for isolated
development and regression testing.

## Security

Private analytics projections are inaccessible directly to
application roles.

The recovery analytics function verifies authentication and ownership
before querying private projections.

The journal stress function uses SECURITY INVOKER and the existing
journal row-level security policies.

Both public analytics functions restrict execution to authenticated
users. Partition maintenance is restricted to database administrators.

## Validation

Local testing verified transactional synchronization, partition
maintenance, aggregation, stress calculations and ownership restrictions.

Performance measurements and regression evidence are documented under
docs/analytics.

Live Supabase deployment and authenticated application acceptance
testing require the final shared database schema and coordinated
deployment authorization.
