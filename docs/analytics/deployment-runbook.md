# Role 3 Deployment and Recovery

## Preconditions

- Confirm the shared Supabase project and database.
- Confirm the final recovery goal and daily check-in migrations.
- Confirm the panic event schema and persistence behavior.
- Confirm the journal schema, indexes, and RLS policies.
- Verify authenticated table privileges.
- Coordinate a database change window with the project owner.
- Establish and verify a database backup and restoration procedure.
- Confirm the required database objects are compatible with the migrations.
- Ensure no concurrent teammate schema changes are being applied.

## Deployment

1. Execute the read-only preflight queries.
2. Compare the deployed schema with the reviewed source definitions.
3. Review the migration transaction boundaries and existing objects.
4. Apply migration 01 and verify storage and synchronization.
5. Apply migration 02 and verify partition maintenance.
6. Apply migration 03 and verify recovery analytics privileges.
7. Apply migration 04 and verify journal analytics privileges.
8. Execute the read-only postflight queries.
9. Confirm exact source and analytics record equivalence.
10. Confirm that all analytics tables have RLS enabled.
11. Confirm that no analytics indexes are invalid.
12. Perform authenticated application acceptance testing.

## Recovery

If a migration fails, stop before applying the next migration.

Determine whether the failed migration was rolled back or whether any
objects remain installed.

Do not remove source recovery, panic, journal, profile, or authentication
tables.

Disable application access to the affected analytics feature if necessary.

Identify Role 3-created functions, triggers, indexes, partitions, and
schemas through the installed migration definitions.

Prepare a dependency-aware recovery operation based on the actual deployed
state and obtain project-owner approval before executing it.

Do not execute unreviewed DROP CASCADE operations against shared Supabase.

Use the verified backup and recovery procedure when forward repair is
not appropriate. Coordinate restoration with the project owner to avoid
losing unrelated teammate or user changes.

## Acceptance Criteria

- Source and analytics projection record differences are zero.
- All analytics indexes are valid.
- Analytics row-level security is enabled.
- Authenticated users can execute both analytics functions.
- Anonymous and service-role execution is denied.
- Actual application writes appear in recovery and stress analytics.
- Cross-user access is rejected.
- Browser refresh and filter changes display the correct results.
- Production application contains no demonstration data fallback.

## Verification Queries

Run preflight.sql before the initial deployment. The required columns
must match, source tables must be available with RLS and appropriate
authenticated privileges, and source primary keys must be compatible.

Review the returned constraints, policies, indexes and view definitions
against the final teammate migrations.

The legacy recovery goal timezone migration and daily check-in
timestamp trigger must be finalized before coordinated deployment.

A fresh installation must not contain existing Role 3 objects.
If Role 3 objects already exist, inspect their installed definitions
before applying further migrations.

Run postflight.sql after all four migrations.

Required results:

- Source and projection differences: zero.
- Tables without RLS: zero.
- Unhealthy indexes: zero.
- Application access to private analytics tables and schema: zero.
- Enabled analytics source triggers: four.
- Analytics API permissions correct: true.
- Partition maintenance installed: true.
- Application partition maintenance access: zero.

The initial installation creates 52 analytics tables including
50 leaf partitions. Subsequent maintenance may increase these counts.

Inspect the returned function owners and security configuration.
The recovery API must retain its SECURITY DEFINER ownership checks.
The journal API must retain SECURITY INVOKER behavior.

These queries do not replace a verified backup, application testing
or a coordinated database change window.
