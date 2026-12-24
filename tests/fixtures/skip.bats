#!/usr/bin/env bats
#
# Fixture for the skip tests.
#
# Run by the tests in 'tests/skip.bats', not by the suite.
#

load ../../load.bash

setup_file() {
  if [ "${SKIP_FIXTURE_FROM-}" = "setup_file" ]; then
    skip_unless_command bats_helpers_missing
  fi
}

setup() {
  mock_setup

  if [ "${SKIP_FIXTURE_FROM-}" = "setup" ]; then
    skip_unless_command bats_helpers_missing
  fi
}

@test "missing command" {
  if [ "${SKIP_FIXTURE_FROM-}" = "test" ]; then
    skip_unless_command bats_helpers_missing
  fi

  echo "The test continued." >&3
}

@test "other platform" {
  OSTYPE="msys"

  skip_on_platform windows

  echo "The test continued." >&3
}
