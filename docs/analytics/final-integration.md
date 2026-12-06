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


## Deployment and integration validation

The analytics migrations were deployed to the shared Supabase PostgreSQL database on December 6, 2026.

A logical database backup was created before deployment. Backup checksum and archive readability were verified. Full restoration was not tested.

| Verification | Result |
|---|---|
| Analytics tables | 52 |
| Leaf partitions | 50 |
| Source check-ins | 3 |
| Analytics check-in facts | 3 |
| Source panic events | 13 |
| Analytics panic facts | 13 |
| Check-in discrepancies | 0 |
| Panic-event discrepancies | 0 |
| Analytics tables without RLS | 0 |
| Unhealthy analytics indexes | 0 |
| Unauthorized analytics table privileges | 0 |
| Unauthorized analytics schema privileges | 0 |
| Enabled source protection and synchronization triggers | 4 |
| Analytics API permissions | Verified |
| Partition maintenance permissions | Verified |

Authenticated browser testing verified daily, weekly and monthly recovery trends, goal-specific filtering, user-wide panic and journal filtering, and journal stress analytics.

A recorded check-in urge was changed from 5 to 8 and restored to 5. The analytics dashboard reflected both updates without duplicating the recorded check-in.

Two separate authenticated browser sessions demonstrated isolation of private goals, check-ins and journal entries. Additional database tests under simulated authenticated identities confirmed denial of cross-user analytics requests and zero exposed private records.

Direct cross-user HTTP requests using separate real access tokens were not independently tested.

| Regression suite | Passed | Failed |
|---|---:|---:|
| Integrated analytics frontend | 10 | 0 |
| Standalone analytics frontend | 8 | 0 |
| Journal database | 11 | 0 |
| Full-text search | 9 | 0 |
| Community database | 14 | 0 |
| Total | 52 | 0 |

The Role 5 database tests ran in an isolated local PostgreSQL database using controlled synthetic fixtures. The shared database was not modified by those tests.

The integrated production build completed successfully after the journal and community frontend corrections. Vite transformed 92 modules and generated the JavaScript and CSS production assets.

Journal editing preserves missing stress measurements and additional JSONB details. Community write operations check that the user's pseudonym is available.

The revised Role 5 shell runner references the correct sample-data path and no longer automatically deletes existing databases.

The standalone analytics dashboard is retained as a development demonstration. The integrated application retrieves recovery data through authenticated Supabase RPC requests.

Remaining acceptance coverage includes browser verification of journal editing edge cases, community interactions, profile information and persistence after a hard refresh. The revised shell runner has not been independently executed.

An operational community moderation workflow has not been verified.

The analytics dashboard refreshes while visible and when the browser regains focus. Administrative partition maintenance is installed, but automatic scheduling has not been configured as part of this verification.
