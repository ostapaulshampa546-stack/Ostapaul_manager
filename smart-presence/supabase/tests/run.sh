#!/usr/bin/env bash
# Migrations + tests SQL sur un Postgres local jetable (données fictives).
# Usage : PGHOST=/chemin/socket PGPORT=54329 ./smart-presence/supabase/tests/run.sh
set -eo pipefail
cd "$(dirname "$0")/.."
DB=${TEST_DB:-smart_presence_test}
export PGUSER=${PGUSER:-postgres}
psql -q -d postgres -c "drop database if exists $DB" -c "create database $DB" >/dev/null
psql -q -v ON_ERROR_STOP=1 -d "$DB" -f tests/00_supabase_stub.sql >/dev/null
for f in migrations/*.sql; do psql -q -v ON_ERROR_STOP=1 -d "$DB" -f "$f" >/dev/null; echo "  ok  $f"; done
out=$(for f in tests/[1-9]*.sql; do psql -X -q -v ON_ERROR_STOP=1 -d "$DB" -f "$f" 2>&1 || echo "ERROR : $f s'est arrêté"; done)
echo "$out" | sed -E 's/^psql:[^:]+:[0-9]+: //' | grep -E "PASS|FAIL|ERROR"
pass=$(echo "$out" | grep -c PASS || true); fail=$(echo "$out" | grep -cE "FAIL|ERROR" || true)
echo "== $pass réussis, $fail échoués"; [ "$fail" = 0 ]
