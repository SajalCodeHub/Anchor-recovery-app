# Analytics Integration

## Components

- Partitioned recovery and panic-event facts
- Transactional synchronization triggers
- Restricted analytics storage
- Monthly partition maintenance
- Daily, weekly and monthly recovery trends
- Recovery success and relapse analytics
- Check-in and panic urge intensity
- Counts of check-ins with positive urge levels
- Panic-event frequency and outcomes
- Journal stress measurements and trends
- Authenticated Trends dashboard
- Independent automatic analytics refresh

## Verification

Local SQL regression scripts cover synchronization, authorization,
cascade operations, rollback, partition routing, aggregation,
timezone boundaries and invalid parameters.

The journal integration test uses the original journal schema and
RLS definitions.

Journal testing verifies stress calculations, missing values,
goal-specific and user-wide results, updates, deletions and
ownership restrictions.

The standalone frontend regression suite verifies aggregate totals,
missing values, RPC parameter mapping and error handling.

The integrated frontend has been registered in the shared application.
The standalone synthetic demonstration dataset is not imported by
the integrated frontend.

## Deployment

The Role 3 installation consists of four SQL migrations.

Shared deployment requires compatible authentication, recovery,
panic-event and journal schemas.

The deployment runbook defines installation order, verification,
recovery precautions and acceptance criteria.

Local database authentication tests simulate user identities.
Actual Supabase authentication and complete browser behavior
require separate live acceptance testing.

## Maintenance

Future monthly partitions can be created using the administrator-only
partition maintenance function.

Occupied default partitions require a separate data relocation
procedure before the corresponding monthly partition is created.

Automatic maintenance scheduling is not implemented.

## Performance

Local benchmarks use equivalent synthetic workloads.

Measured database execution times do not include network transfer,
browser rendering or production concurrent-user load.
