#!/usr/bin/env bats
#
# Tests for skipping on missing requirements.
#
# shellcheck disable=SC2016,SC2030,SC2031

load _test_helper

##
# Runs a skip helper with a stand-in for the 'skip' of BATS.
#
# Call this under 'run', because the stand-in ends the shell.
#
# Arguments:
#   1. helper: Helper to run, followed by its arguments.
#
# Outputs:
#   STDOUT: The skip reason, or a line saying that the test continued.
##
skip_capture() {
  # shellcheck disable=SC2329 # Called by the helper.
  skip() {
    printf 'Skipped: %s\n' "${1}"
    exit 0
  }

  "$@" || return 1

  echo "Continued"
}

##
# Runs one test of the skip fixture in a nested BATS process.
#
# Arguments:
#   1. name: Name of the fixture test to run.
##
skip_fixture_run() {
  run "${BATS_ROOT}/bin/bats" --tap --filter "^${1}\$" "${BATS_TEST_DIRNAME}/fixtures/skip.bats"
}

@test "skip_unless_command" {
  run skip_capture skip_unless_command bash cat
  assert_success
  assert_output "Continued"

  run skip_capture skip_unless_command bash bats_helpers_missing
  assert_success
  assert_output "Skipped: Command 'bats_helpers_missing' is not available."

  run skip_capture skip_unless_command bats_helpers_one bash bats_helpers_two
  assert_success
  assert_output "Skipped: Commands 'bats_helpers_one', 'bats_helpers_two' are not available."
}

@test "skip_unless_command does not count a mocked command" {
  mock_command bats_helpers_mocked >/dev/null
  # The call makes Bash remember the location of the mock.
  bats_helpers_mocked

  run skip_capture skip_unless_command bats_helpers_mocked
  assert_output "Skipped: Command 'bats_helpers_mocked' is not available."

  # A mock does not hide the real command either.
  mock_command cat >/dev/null
  run skip_capture skip_unless_command cat
  assert_output "Continued"
}

@test "skip_unless_command does not count a function or a builtin" {
  # shellcheck disable=SC2329 # Never called.
  bats_helpers_function() { :; }

  run skip_capture skip_unless_command bats_helpers_function
  assert_output "Skipped: Command 'bats_helpers_function' is not available."

  run skip_capture skip_unless_command mapfile
  assert_output "Skipped: Command 'mapfile' is not available."
}

@test "skip_unless_command does not count a mocked function" {
  tool_function() { :; }
  local mock_path=""
  mock_function tool_function mock_path
  mock_set_output "${mock_path}" "mocked"
  assert_equal "mocked" "$(tool_function)"

  run skip_capture skip_unless_command tool_function
  assert_output "Skipped: Command 'tool_function' is not available."
}

@test "skip_unless_command looks past the mock sandbox" {
  mkdir "${BATS_TEST_TMPDIR}/bin"
  printf '#!/usr/bin/env bash\n' >"${BATS_TEST_TMPDIR}/bin/bats_helpers_tool"
  chmod +x "${BATS_TEST_TMPDIR}/bin/bats_helpers_tool"
  PATH="${PATH}:${BATS_TEST_TMPDIR}/bin"

  mock_command bats_helpers_mocked >/dev/null
  mock_sandbox_enable

  run skip_capture skip_unless_command bats_helpers_tool
  assert_output "Continued"

  run skip_capture skip_unless_command bats_helpers_mocked
  assert_output "Skipped: Command 'bats_helpers_mocked' is not available."

  assert_equal "" "$(mock_sandbox_report)"
}

@test "skip_unless_command without a mock directory" {
  unset BATS_HELPERS_MOCK_TMPDIR

  BATS_TEST_TMPDIR="" run skip_capture skip_unless_command bash
  assert_success
  assert_output "Continued"

  BATS_TEST_TMPDIR="" run skip_capture skip_unless_command bats_helpers_missing
  assert_success
  assert_output "Skipped: Command 'bats_helpers_missing' is not available."
}

@test "skip_unless_command with invalid arguments" {
  run skip_capture skip_unless_command
  assert_failure
  assert_output_contains "At least one command name is required."

  run skip_capture skip_unless_command bash ""
  assert_failure
  assert_output_contains "Command name must not be empty."
}

@test "skip_on_platform" {
  test_skip_on_platform() {
    OSTYPE="${1}" run skip_capture skip_on_platform "${@:3}"
    assert_success
    assert_output "${2}"
  }

  test_skip_on_platform "linux-gnu" "Skipped: Test does not run on platform 'linux'." linux
  test_skip_on_platform "linux-musl" "Skipped: Test does not run on platform 'linux'." macos linux
  test_skip_on_platform "darwin27" "Skipped: Test does not run on platform 'macos'." macos
  test_skip_on_platform "msys" "Skipped: Test does not run on platform 'windows'." windows
  test_skip_on_platform "cygwin" "Skipped: Test does not run on platform 'windows'." windows
  test_skip_on_platform "linux-gnu" "Continued" macos windows
  test_skip_on_platform "freebsd14.0" "Continued" linux macos windows
}

@test "skip_unless_platform" {
  test_skip_unless_platform() {
    OSTYPE="${1}" run skip_capture skip_unless_platform "${@:3}"
    assert_success
    assert_output "${2}"
  }

  test_skip_unless_platform "linux-gnu" "Continued" linux
  test_skip_unless_platform "darwin27" "Continued" linux macos
  test_skip_unless_platform "msys" "Skipped: Test requires platform 'linux', but runs on 'windows'." linux
  test_skip_unless_platform "msys" "Skipped: Test requires platform 'linux' or 'macos', but runs on 'windows'." linux macos
  test_skip_unless_platform "freebsd14.0" "Skipped: Test requires platform 'linux', but runs on 'freebsd14.0'." linux
}

@test "Platform helpers ignore a mocked uname" {
  mock_uname="$(mock_command uname)"
  mock_set_output "${mock_uname}" "Darwin"

  OSTYPE="linux-gnu" run skip_capture skip_unless_platform linux
  assert_output "Continued"
}

@test "Skip helpers do not depend on IFS" {
  IFS=$'\n\t'

  OSTYPE="linux-gnu" run skip_capture skip_on_platform linux macos
  assert_output "Skipped: Test does not run on platform 'linux'."

  OSTYPE="linux-gnu" run skip_capture skip_unless_platform linux macos
  assert_output "Continued"

  run skip_capture skip_unless_command bats_helpers_one bats_helpers_two
  assert_output "Skipped: Commands 'bats_helpers_one', 'bats_helpers_two' are not available."
}

@test "Skip helpers keep each comparison on 1 trace line" {
  local trace="${BATS_TEST_TMPDIR}/trace.log"

  BATS_HELPERS_SKIP_FAIL=1 trace_run "${trace}" skip_unless_command $'first\nsecond'
  OSTYPE=$'first\nsecond' trace_run "${trace}" skip_on_platform linux

  assert_trace_single_line "${trace}" '+ case "${name}" in'

  # A value traced by '[ ]' would open a record that has no closing bracket.
  while IFS= read -r line; do
    case "${line}" in
      '+ [ '* | '++ [ '*) assert_string_ends_with_case "${line}" " ]" ;;
    esac
  done <"${trace}"
}

@test "skip_unless_command does not count a mock found through another spelling" {
  mock_command bats_helpers_mocked >/dev/null
  PATH="${PATH}:${BATS_HELPERS_MOCK_TMPDIR}/."

  run skip_capture skip_unless_command bats_helpers_mocked
  assert_output "Skipped: Command 'bats_helpers_mocked' is not available."
}

@test "Platform helpers with invalid arguments" {
  for helper in skip_on_platform skip_unless_platform; do
    run skip_capture "${helper}"
    assert_failure
    assert_output_contains "At least one platform name is required."

    for platform in "" "Linux" "darwin" "linux macos"; do
      run skip_capture "${helper}" linux "${platform}"
      assert_failure
      assert_output_contains "Platform '${platform}' is not known. Use 'linux', 'macos' or 'windows'."
    done
  done
}

@test "BATS_HELPERS_SKIP_FAIL fails the test instead of skipping it" {
  export BATS_HELPERS_SKIP_FAIL=1

  run skip_capture skip_unless_command bats_helpers_missing
  assert_failure
  assert_output_contains "-- Command is not available --
command : bats_helpers_missing
note    : BATS_HELPERS_SKIP_FAIL turns this skip into a failure
--"

  run skip_capture skip_unless_command bats_helpers_one bats_helpers_two
  assert_failure
  assert_output_contains "-- Commands are not available --
commands : bats_helpers_one, bats_helpers_two
note     : BATS_HELPERS_SKIP_FAIL"

  OSTYPE="msys" run skip_capture skip_on_platform windows
  assert_failure
  assert_output_contains "-- Platform is not supported --
platform : windows
note     : BATS_HELPERS_SKIP_FAIL"

  OSTYPE="msys" run skip_capture skip_unless_platform linux macos
  assert_failure
  assert_output_contains "-- Platform is not supported --
platform : windows
required : linux, macos
note     : BATS_HELPERS_SKIP_FAIL"

  # A requirement that is met still passes.
  run skip_capture skip_unless_command bash
  assert_success
  assert_output "Continued"
}

@test "BATS_HELPERS_SKIP_FAIL values" {
  for value in "" "0"; do
    BATS_HELPERS_SKIP_FAIL="${value}" run skip_capture skip_unless_command bats_helpers_missing
    assert_success
    assert_output_contains "Skipped: "
  done

  for value in "1" "true" "yes"; do
    BATS_HELPERS_SKIP_FAIL="${value}" run skip_capture skip_unless_command bats_helpers_missing
    assert_failure
    assert_output_not_contains "Skipped: "
  done
}

@test "Skip helpers skip a test in BATS" {
  for from in setup_file setup test; do
    export SKIP_FIXTURE_FROM="${from}"

    unset BATS_HELPERS_SKIP_FAIL
    skip_fixture_run "missing command"
    assert_success
    assert_output_contains "# skip Command 'bats_helpers_missing' is not available."
    assert_output_not_contains "The test continued."

    export BATS_HELPERS_SKIP_FAIL=1
    skip_fixture_run "missing command"
    assert_failure
    assert_output_contains "not ok 1"
    assert_output_contains "Command is not available"
    assert_output_not_contains "The test continued."
  done
}

@test "Platform helpers skip a test in BATS" {
  unset BATS_HELPERS_SKIP_FAIL
  skip_fixture_run "other platform"
  assert_success
  assert_output_contains "ok 1 other platform # skip Test does not run on platform 'windows'."

  export BATS_HELPERS_SKIP_FAIL=1
  skip_fixture_run "other platform"
  assert_failure
  assert_output_contains "not ok 1 other platform"
  assert_output_contains "Platform is not supported"
  assert_output_not_contains "The test continued."
}
