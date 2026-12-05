# Time-Series Trend Engine

## Recovery Analytics API

Function: public.role3_recovery_trends

Parameters:

- p_goal_id: recovery goal UUID
- p_start_date: inclusive starting date
- p_end_date: exclusive ending date
- p_granularity: daily, weekly or monthly
- p_all_user_panic: include all panic events owned by the user
  instead of only events associated with the selected goal

## Recovery Metrics

- Recorded, successful and relapse check-ins
- Recorded success and relapse percentages
- Unrecorded calendar dates
- Recorded, missing and positive check-in urge values
- Average check-in urge intensity
- Panic-event frequency
- Panic-event urge recordings and intensity
- Resolved, still struggling and contacted support outcomes
- Missing panic outcomes
- Previous-period percentage-point and urge changes
- Previous-period panic-event count changes

A positive-urge check-in is a recorded check-in with an urge level
greater than zero. This metric does not count individual urge
episodes experienced between check-ins.

## Journal Stress API

Function: public.role3_journal_stress

Parameters:

- p_goal_id: recovery goal UUID
- p_start_date: inclusive starting date
- p_end_date: exclusive ending date
- p_granularity: daily, weekly or monthly
- p_all_user_journal: include all journal entries owned by the user
  instead of only entries associated with the selected goal

## Journal Metrics

- Journal entry counts
- Recorded stress measurement counts
- Missing stress measurement counts
- Average stress level
- Minimum and maximum stress levels
- Previous-period average stress changes

Stress levels are recorded on a zero-to-ten scale.

Missing measurements are excluded from averages and are not
interpreted as zero.

User-wide journal scope includes unlinked journal entries belonging
to the authenticated user.

## Calendar Boundaries

Both APIs support date ranges of up to 731 days within the supported
calendar boundaries of January 1, 2000 and January 1, 2100.

The requested exclusive end date is limited to the user's current
local date plus one day.

Future-only intervals return no observations.

Unrecorded days represent calendar dates within the returned
interval without a check-in, including dates before a goal began.
They are not adherence failures or relapses.

Weekly aggregation uses Monday-start calendar weeks.

Monthly aggregation uses calendar months.

Partial boundary periods are clipped to the requested interval.

Panic timestamps are grouped using the authenticated user's profile
timezone. Future panic timestamps are excluded.

Trend comparisons use the immediately preceding returned period.
Partial periods may not be directly comparable with full periods.

## Security

The recovery API is a SECURITY DEFINER function with an empty search
path and explicit authentication and ownership checks.

The journal API uses SECURITY INVOKER with an empty search path and
the journal table's existing RLS policies.

Both APIs restrict application execution to authenticated users.

Private analytics projections cannot be queried directly by
application roles.

## Partition Maintenance

The administrator-only
role3_analytics.ensure_monthly_partitions(date) function supports
future monthly partition creation.

Occupied default partitions are protected against unsafe creation
of overlapping partitions.

Automatic scheduling and default-record relocation are not implemented.

## Validation

Local database regression testing covers aggregation, ownership,
permissions, invalid parameters, date boundaries and missing values.

The journal integration suite verifies actual table writes and
subsequent stress calculations inside a rollback-protected transaction.

Shared Supabase authentication and browser acceptance testing are
separate deployment requirements.
