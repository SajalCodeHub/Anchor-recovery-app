# Analytics Integration

## Components

- Partitioned recovery and panic-event facts
- Transactional synchronization triggers
- Restricted analytics storage
- Monthly partition maintenance
- Daily, weekly and monthly recovery trends
- Relapse and urge analytics
- Panic-event outcome analysis
- Authenticated analytics retrieval
- React recovery dashboard

## Verification

SQL regression scripts cover synchronization, authorization,
cascade operations, rollback, partition routing, aggregation,
time-zone boundaries and invalid parameters.

The frontend regression tests cover aggregate totals, missing values,
RPC parameter mapping and error handling.

The standalone dashboard uses synthetic records obtained from
the local database rather than fabricated analytics responses.

## Deployment

The existing migration files are intended for local development.
Production deployment requires reconciliation with the team's schema,
migration order and database ownership.

The dashboard component is designed for integration with the
authenticated application frontend.

Journal-based stress metrics require the journal schema and a verified
stress measurement definition.

Database-level authentication tests simulate user identities.
Actual Supabase API authentication must be verified separately.

## Maintenance

Future monthly partitions can be created with the administrator-only
partition maintenance function.

Occupied default partitions require a separate data relocation
procedure before the corresponding monthly partition is created.

## Performance

The partition benchmarks compare equivalent synthetic datasets.

The API performance script measures local analytics execution over
multiple aggregation intervals. These measurements are not
production-scale load tests.
