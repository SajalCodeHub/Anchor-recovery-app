# Time-Series Analytics and Trend Engine

## Architecture

The analytics engine integrates recovery goals, daily check-ins, panic events,
journal stress measurements, and authenticated user profiles.

Recovery and panic analytics use partitioned PostgreSQL projection tables in
the role3_analytics schema. Transactional synchronization maintains these
projections when source records are inserted, updated, or deleted.

Monthly range partitioning supports bounded time-series queries. Partition
maintenance manages future monthly partitions and the default partitions.

Journal stress analytics queries the original journal_entries table using
user and date predicates supported by its existing index. Journal content is not duplicated
into analytics storage.

## Data Sources

| Source | Analytics contribution |
| --- | --- |
| profiles | Authenticated ownership and profile timezone |
| recovery_goals | Goal selection and ownership validation |
| daily_checkins | Success, relapse, and urge measurements |
| panic_events | Event frequency, intensity, and outcomes |
| journal_entries | Journal frequency and stress measurements |

## Database Deployment

Apply the Role 3 SQL files in the following order after the required
authentication, recovery, panic, and journal schemas are available.

1. database/role3/01_analytics_storage.sql
2. database/role3/02_partition_maintenance.sql
3. database/role3/03_analytics_trend_engine.sql
4. database/role3/04_journal_stress_analytics.sql

The journal stress function depends on the original journal schema and its
row-level security policies.

## Recovery Analytics

The role3_recovery_trends function supports daily, weekly, and monthly
aggregation. Results include recorded and unrecorded check-in days, recovery
success and relapse percentages, urge measurements, panic frequency,
panic outcomes, and changes between consecutive periods.

Date ranges use an inclusive starting date and an exclusive ending date.
Future periods are excluded using the authenticated user's profile timezone.

## Journal Stress Analytics

The role3_journal_stress function reads stress_level measurements directly
from public.journal_entries.

Stress measurements range from zero to ten. Missing measurements remain
null and are not interpreted as zero.

The function returns journal entry counts, recorded and missing measurement
counts, average stress, minimum stress, maximum stress, and changes in
average stress between consecutive periods.

Goal-specific mode includes journal entries associated with the selected
recovery goal. User-wide mode includes all journal entries owned by the
authenticated user.

The analytics function does not return journal titles, body text, tags,
details, or full-text search content.

## Security

The recovery analytics function validates the authenticated user's ownership
of the requested recovery goal before querying private analytics projections.

The journal stress function uses SECURITY INVOKER, explicit ownership
validation, and the journal table's existing row-level security policies.

Both analytics functions restrict execution to authenticated users.
Anonymous and service-role execution privileges are revoked.

## Application Integration

The Trends feature is registered in the shared application feature registry.

The dashboard retrieves analytics through the authenticated Supabase client.
The integrated application does not import the standalone demonstration
dataset.

Recovery and stress requests execute independently when Trends opens or
filters change. Visible-page polling runs every thirty seconds. Requests
also refresh on browser focus, visibility changes and manual refresh.

Outdated asynchronous responses are prevented from replacing results for
a newer selection. Journal analytics errors are handled separately from
recovery analytics errors.

Requests use a fifteen-second timeout and cancel obsolete requests.
The default ninety-day date range follows the local calendar date.
Custom historical ranges remain fixed until reset.
The refresh mechanism uses polling rather than a Supabase Realtime
subscription.

## Validation

Local PostgreSQL testing verified transactional synchronization,
partition maintenance, ownership restrictions, date aggregation,
and authenticated database function execution.

The journal integration test installed the original journal SQL and RLS
files and verified:

- Daily, weekly, and monthly aggregation.
- Goal-specific and user-wide stress calculations.
- Zero and missing stress measurements.
- Consecutive-period stress changes.
- Journal update and deletion visibility.
- Cross-user journal isolation.
- Foreign goal access and association rejection.
- Invalid stress value rejection.
- Anonymous execution denial.
- Transaction rollback.

After journal integration testing, the database retained 180 check-in
records and 180 corresponding analytics records, together with 60 panic
events and 60 corresponding analytics records. Temporary journal test
entries were rolled back.

Local tests used dedicated synthetic records and simulated authenticated
database claims. These results establish local database behavior and do
not substitute for live Supabase authentication or application acceptance
testing.

## Performance

See performance-results.md for the measured partition-pruning and
scalability benchmarks.

## Deployment Validation

Shared Supabase deployment requires verification of the final teammate
schemas, migration permissions, and a database recovery procedure.

Live acceptance testing must verify actual authenticated application
writes, corresponding analytics results, cross-user isolation, and
browser refresh behavior.
