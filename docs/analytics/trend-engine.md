# ANCHOR - Time-Series Analytics and Trend Engine

Author: Sajal Bhattarai

## Architecture

The original daily_checkins and panic_events tables remain
authoritative. Transactional synchronization triggers maintain
private partitioned analytics tables.

The analytics API verifies the authenticated user's recovery goal
ownership before accessing private analytics records.

## API

Function: public.role3_recovery_trends

Parameters:

- p_goal_id: recovery goal UUID
- p_start_date: inclusive starting date
- p_end_date: exclusive ending date
- p_granularity: daily, weekly, or monthly
- p_all_user_panic: false for goal-specific panic events;
  true for all panic events belonging to the authenticated user

The requested date range is limited to 731 days.

## Metrics

- Recorded, successful and relapse check-ins
- Recorded success and relapse percentages
- Unrecorded calendar dates
- Recorded, missing and positive check-in urge values
- Average check-in urge intensity
- Panic-event counts
- Panic-event urge recordings and intensity
- Resolved, still struggling and contacted support outcomes
- Missing panic outcomes
- Previous-period percentage-point and urge changes
- Previous-period panic-event count changes

Missing values are not interpreted as zero or relapse.
Percentages and averages without observations return NULL.

Unrecorded days represent dates within the requested interval
without a check-in, including dates before a goal began or
future dates if requested. They are not adherence failures.

Weekly aggregation uses Monday-start calendar weeks.
Monthly aggregation uses calendar months.
Partial boundary periods are clipped to the requested interval.

Panic events are grouped using the selected recovery goal's
configured time zone, including when all-user panic scope is used.

Trend comparisons use the immediately preceding returned bucket.
Partial periods may not be directly comparable with full periods.

## Security

The analytics API is a SECURITY DEFINER function with an empty
search path, explicit authentication and goal ownership checks.

Application roles cannot access the private analytics tables
directly. Anonymous API execution is denied.

The local function owner is anchor_dev. Production deployment
requires a separate ownership, privilege and security review.

## Partition Maintenance

Monthly partitions can be created using the administrator-only
role3_analytics.ensure_monthly_partitions(date) function.

Occupied default partitions are protected against unsafe
partition creation. Automatic scheduling and default-record
relocation are not implemented.

## Verification

The SQL regression tests cover reference calculations,
daily and weekly buckets, time-zone aggregation, permissions,
cross-user isolation, invalid parameters, missing values,
trend comparisons and exclusive date boundaries.

Temporary test records are rolled back. Exact source data
preservation and synchronized projections are checked.

## Remaining Integration

- Verify journal schema and implement stress analytics.
- Integrate the analytics API into the team's frontend.
- Validate API access through actual Supabase/PostgREST.
- Benchmark the complete analytics API.
- Review production migration compatibility and ownership.
- Coordinate deployment and pull request with the team.

Local development only. No live deployment is implied.
