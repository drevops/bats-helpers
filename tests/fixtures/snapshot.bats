#!/usr/bin/env bats
#
# Fixture for the snapshot naming tests.
#
# Copied and run by the tests in 'tests/assert.snapshot.bats', not by the suite.
#

load "${SNAPSHOT_FIXTURE_LIBRARY}/load.bash"

@test "prints usage: --help" {
  run echo "Usage: tool"
  assert_output_equals_snapshot
  assert_string_equals_snapshot "${BATS_TEST_TMPDIR}/file" "path"
}

snapshot_parameterised() {
  assert_string_equals_snapshot "${1}"
}

bats_test_function --description "parameterised" -- snapshot_parameterised "a/b c"
