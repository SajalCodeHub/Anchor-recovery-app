# Role 3: Time-Series Analytics and Trend Engine

## Architecture

Role 3 maintains partitioned analytics projections of daily check-ins and panic events.

Authoritative application records remain in public.daily_checkins and public.panic_events. Transactional triggers synchronize analytics facts with source inserts, updates and deletes.

The analytics schema contains monthly partitions for 2026 and 2027 and default partitions for dates outside that range.

## Database Installation

Apply authentication, recovery goal, daily check-in and panic-event schemas before installing Role 3.

Execute the files in database/role3 in numerical order:

1. 01_analytics_storage.sql
2. 02_partition_maintenance.sql
3. 03_analytics_trend_engine.sql

Apply these installation migrations only after reviewing the target database and confirming that the Role 3 storage schema has not already been installed.

## Analytics API

public.role3_recovery_trends accepts a recovery goal identifier, start date, exclusive end date, aggregation interval and an option to include all panic events owned by the authenticated user.

Supported aggregation intervals are daily, weekly and monthly.

The API returns recovery success percentages, relapse percentages, urge intensity, urge frequency, panic-event outcomes and changes between consecutive periods.

Future calendar dates and future panic timestamps are excluded.

Missing measurements remain distinct from recorded zero values.

## Frontend Integration

AnalyticsPage.jsx uses the shared Supabase client and authenticated session to load recovery goals and profile timezone settings.

The Trends component is located in anchor-app/src/pages/AnalyticsPage.jsx.

After the app-shell branch has been incorporated, register AnalyticsPage in anchor-app/src/features.jsx by applying docs/analytics/trends-feature-registry.patch or making the equivalent change to the existing analytics entry.

The standalone role3-dashboard application provides synthetic demonstration data.

## Security

Private analytics tables are inaccessible to anonymous and authenticated API users. The public analytics RPC validates authenticated identity and goal ownership.

Partition maintenance is restricted to authorized database administrators.

## Validation

Local deployment testing verified 52 RLS-enabled analytics tables, 182 index entries, 50 leaf partitions and exact synchronization of 240 source records.

Performance measurements are documented in docs/analytics/performance-results.md.

Stress analytics require an explicitly recorded stress measurement. The existing urge-level measurement is not treated as an independent stress score.

Shared Supabase deployment requires the final team schema and authorized project access.