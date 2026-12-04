#!/usr/bin/env bash
# mysql/zz-devstack.cnf turns performance_schema off to save memory (4 Dec 2026). performance_schema.processlist is then
# empty, which made cleanup's "a live connection locks the run" and mysql-compact's "other clients connected" checks see
# nobody. lib.sh mysql_processlist reads information_schema.PROCESSLIST instead. Scratch mysqld only.
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$REPO/tests/lib/assert.sh"
source "$REPO/tests/lib/scratch-mysql.sh"
source "$REPO/tests/lib/cleanup-fixtures.sh"

SCRATCH_MYSQLD_ARGS="--performance-schema=OFF --innodb-buffer-pool-size=256M" scratch_mysql_start
trap 'release_connection; scratch_mysql_stop' EXIT
cleanup_fixture_env
make_fixtures
source "$REPO/bin/lib.sh"
set +e

assert_eq "0	268435456" "$(scratch_sql 'SELECT @@performance_schema, @@innodb_buffer_pool_size')" "scratch server runs the trimmed settings"
assert_eq "information_schema.PROCESSLIST" "$(mysql_processlist)" "mysql_processlist picks information_schema while performance_schema is off"

hold_connection suite_pr1_final_single_0 6
assert_eq "0" "$(scratch_sql 'SELECT COUNT(*) FROM performance_schema.processlist')" "performance_schema.processlist is empty (the trap)"
assert_match "suite_pr1_final_single_0" "$(mysql_new -N -e "SELECT DB FROM $(mysql_processlist) WHERE DB IS NOT NULL")" "mysql_processlist sees the held connection"
r="$("$REPO/bin/cleanup" --json | jq -c '.runs[] | select(.tag == "suite_pr1_final")')"
assert_jq locked '.state' "$r" "cleanup: a live connection still locks the run"
assert_jq connection '.locked_reason' "$r" "cleanup: the reason is the connection"
release_connection

export MYSQL_STOP_CMD="$REPO/tests/lib/scratch-mysql-stop" MYSQL_START_CMD="$REPO/tests/lib/scratch-mysql-start"
hold_connection suite_pr1_final_single_0 6
out="$("$REPO/bin/mysql-compact" --yes 2>&1)"; rc=$?
release_connection
assert_eq 1 "$rc" "mysql-compact: still refuses while another client is connected"
assert_match 'connected' "$out" "mysql-compact: says why"
test_summary
