#!/usr/bin/env bats
#
# Fixture for the background process teardown tests.
#
# Run by the tests in 'tests/process.bats', not by the suite.
#
# shellcheck disable=SC2016

load ../../load.bash

teardown() {
  [ -n "${PROCESS_FIXTURE_LEAVE-}" ] || cleanup_run
}

server_start() {
  process_start server bash -c 'echo "$$" >"${1}"; echo ready; exec sleep 60' _ "${PROCESS_FIXTURE_DIR}/pid"
  process_wait_matches server "ready"
}

@test "passing test with a process" {
  server_start
}

@test "failing test with a process" {
  server_start

  false
}
