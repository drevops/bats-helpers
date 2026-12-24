#!/usr/bin/env bats
#
# Fixture for the tests of stopping on a rejected mock call.
#
# Run by the tests in 'tests/mock.bats', not by the suite.
#

load ../../load.bash

setup() {
  mock_setup
  export BATS_HELPERS_MOCK_STRICT_STOP=1
  mock_git="$(mock_command "git")"
  mock_set_status "${mock_git}" 0 1
  git status
}

@test "direct call" {
  git log
}

@test "direct call in a pipeline, a substitution and a subshell" {
  git log | cat
  : "$(git log)"
  (git log) || true
  echo "still running" >&3
}

@test "call under run" {
  run git log
  [ "${status}" -eq 1 ]
}

@test "call from a script" {
  run bash -c 'git log || echo fallback'
  [ "${status}" -eq 143 ]
}

@test "last test" {
  true
}
