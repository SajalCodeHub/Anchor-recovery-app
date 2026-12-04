# Regression Results

## Local PostgreSQL

| Test | Result |
| --- | --- |
| 03_synchronization_security.sql | Passed |
| 04_cascade_transaction_integrity.sql | Passed |
| 05_transaction_persistence.sql | Passed |
| 06_partition_maintenance.sql | Passed |
| 07_trend_engine.sql | Passed |
| 08_advanced_analytics_security.sql | Passed |
| 09_api_performance.sql | Completed |
| 12_authenticated_integration.sql | Passed |
| 13_journal_stress_integration.sql | Passed |

The journal integration test executed against the original journal
schema and row-level security definitions.

Temporary journal entries were rolled back successfully.

| Records after rollback | Count |
| --- | ---: |
| Daily check-ins | 180 |
| Check-in facts | 180 |
| Panic events | 60 |
| Panic facts | 60 |
| Journal entries | 0 |

## Frontend

The standalone JavaScript regression suite passed eight tests.

Integrated and standalone production builds completed successfully
during local integration.

The integrated analytics client export and RPC contract inspection
also passed.

## Scope

Database tests used isolated PostgreSQL databases, synthetic test
records and simulated authenticated claims.

These results do not establish live Supabase authentication,
production network performance or complete browser acceptance.


## Integrated Analytics Validation

Ten integrated frontend validation tests passed.

The tests cover supported aggregation intervals, invalid calendar
dates, leap-day dates, reversed date ranges, maximum date-range
length, supported calendar boundaries, pre-RPC parameter validation
and the distinction between zero and missing measurements.

The tests do not simulate successful database responses or replace
live authenticated browser testing.
