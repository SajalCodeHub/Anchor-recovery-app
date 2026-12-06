#!/usr/bin/env bash
# Build a fresh local database with the team schema (Kenny 01/01b,
# Sahar 02-07) plus Role 5 (08-10), then run the Role 5 tests.
# Usage (from the repo root, with Kenny's and Sahar's files in database/):
#   tests/role5/run_local.sh
# Needs PostgreSQL 15+ with psql/createdb on PATH.
set -euo pipefail

DB=${DB:-anchor_role5_$(date +%Y%m%d_%H%M%S)}
case "$DB" in anchor_role5_*) ;; *) exit 1 ;; esac
createdb "$DB"

run() { echo "-> $1"; psql -q -X -v ON_ERROR_STOP=1 -d "$DB" -f "$1" > /dev/null; }

run tests/role5/local_supabase_stub.sql
run database/01_auth_profiles_rls.sql
run database/01b_backfill_and_ensure_profile.sql
for f in database/0[2-7]_*.sql; do run "$f"; done
run database/09_journal_search.sql
run database/10_anonymous_feed.sql

# Two demo users (the signup trigger creates their profile + pseudonym).
psql -q -X -d "$DB" -c "insert into auth.users (id, email) values
  ('11111111-1111-1111-1111-111111111111', 'demo.a@example.test'),
  ('22222222-2222-2222-2222-222222222222', 'demo.b@example.test')" > /dev/null
run tests/role5/role5_sample_data.sql

psql -q -X -v ON_ERROR_STOP=1 -d "$DB" -f tests/role5/role5_tests.sql 2>&1 | grep -E 'PASS|FAIL|ERROR|passed'
