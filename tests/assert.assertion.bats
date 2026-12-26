#!/usr/bin/env bats
#
# Tests for assertions that test custom assertions.
#
# shellcheck disable=SC2030,SC2031,SC2034,SC2154

load _test_helper

# Silences the warning that flags on 'run' emit.
bats_require_minimum_version 1.13.0

##
# Custom assertions under test.
##
assert_custom_passes() {
  echo "custom details"
}

assert_custom_reports() {
  format_error "Server is not running" "server" "${1-web}" | flunk
}

assert_custom_message() {
  flunk "Port ${1-} is closed."
}

assert_custom_prints() {
  echo "Plain failure"
  return 3
}

assert_custom_silent() {
  return 1
}

assert_custom_misspelled() {
  assert_no_such_assertion "value"
}

assert_custom_two_reports() {
  assert_custom_reports || true
  format_error "Cluster is down" | flunk
}

assert_custom_trace_in_value() {
  format_error "Log is wrong" "log" $'before\n-- stack trace --\nafter' | flunk
}

assert_custom_banner() {
  _report_banner $'-- Some title --\nfirst\nsecond'
  return 1
}

assert_custom_diff() {
  format_error "Values differ" "expected" $'a\nb' "actual" $'a\nc' | flunk
}

assert_custom_changes_result() {
  run printf 'changed\nresult'
  status=9
  stderr="changed"
}

print_streams() {
  printf 'first\nsecond\n'
  echo "problem" >&2
  return 4
}

##
# Checks the result of 'print_streams', as a custom assertion would.
##
assert_custom_reads_result() {
  assert_equal "4" "${status}" || return 1
  assert_equal $'first\nsecond' "${output}" || return 1
  assert_equal "problem" "${stderr}" || return 1
  assert_array_equal lines "first" "second" || return 1

  flunk "Every value was read."
}

@test "assert_assertion_passes" {
  assert_assertion_passes assert_custom_passes
  assert_assertion_passes assert_equal "some text" "some text"

  run assert_assertion_passes assert_custom_reports "db"
  assert_failure
  assert_output_contains_case "-- Assertion failed --"
  assert_output_contains_case "assert_custom_reports"
  assert_output_contains_case "-- Server is not running --"
  assert_output_contains_case "server : db"

  run assert_assertion_passes assert_custom_silent
  assert_failure
  assert_output_contains_case "assertion : assert_custom_silent"
  assert_output_contains_case "status    : 1"
  assert_output_not_contains_case "report"
}

@test "assert_assertion_fails" {
  assert_assertion_fails assert_custom_reports
  assert_assertion_fails assert_custom_silent
  assert_assertion_fails assert_custom_prints

  run assert_assertion_fails assert_custom_passes
  assert_failure
  assert_output_contains_case "-- Assertion passed, but should have failed --"
  assert_output_contains_case "assertion : assert_custom_passes"
  assert_output_contains_case "report    : custom details"
}

@test "assert_assertion_fails_with_title" {
  assert_assertion_fails_with_title "Server is not running" assert_custom_reports "db"

  run assert_assertion_fails_with_title "Server is not" assert_custom_reports "db"
  assert_failure
  assert_output_contains_case "-- Assertion failed without the expected title --"
  assert_output_contains_case "-- Server is not running --"
  assert_output_contains_case "server : db"

  run assert_assertion_fails_with_title "server is not running" assert_custom_reports
  assert_failure

  run assert_assertion_fails_with_title "Server" assert_custom_silent
  assert_failure
  assert_output_contains_case "expected  : Server"
  assert_output_contains_case "actual    : no title"

  # The title is compared as text, so a pattern does not match.
  run assert_assertion_fails_with_title "Server*" assert_custom_reports
  assert_failure

  # A message without a report has no title.
  run assert_assertion_fails_with_title "Port 80 is closed." assert_custom_message 80
  assert_failure
  assert_output_contains_case "Port 80 is closed."

  run assert_assertion_fails_with_title "Server is not running" assert_custom_passes
  assert_failure
  assert_output_contains_case "-- Assertion passed, but should have failed --"
}

@test "assert_assertion_fails_with_title ignores the case setting of the shell" {
  shopt -s nocasematch
  run assert_assertion_fails_with_title "SERVER IS NOT RUNNING" assert_custom_reports
  shopt -u nocasematch

  assert_failure
  assert_output_contains_case "-- Assertion failed without the expected title --"
}

@test "assert_assertion_fails_with_title matches the title of any report" {
  assert_assertion_fails_with_title "Server is not running" assert_custom_two_reports
  assert_assertion_fails_with_title "Cluster is down" assert_custom_two_reports

  run assert_assertion_fails_with_title "stack trace" assert_custom_two_reports
  assert_failure
}

@test "assert_assertion_fails_contains" {
  assert_assertion_fails_contains "port 80 IS closed" assert_custom_message 80
  assert_assertion_fails_contains "server : db" assert_custom_reports "db"
  assert_assertion_fails_contains "plain failure" assert_custom_prints

  run assert_assertion_fails_contains "port 81" assert_custom_message 80
  assert_failure
  assert_output_contains_case "-- Report does not contain substring --"
  assert_output_contains_case "report     : Port 80 is closed."
  assert_output_contains_case "substring  : port 81"

  run assert_assertion_fails_contains "details" assert_custom_passes
  assert_failure
  assert_output_contains_case "-- Assertion passed, but should have failed --"
}

@test "assert_assertion_fails_contains_case" {
  assert_assertion_fails_contains_case "Port 80 is closed" assert_custom_message 80

  run assert_assertion_fails_contains_case "port 80" assert_custom_message 80
  assert_failure
  assert_output_contains_case "it matches without the '_case' suffix"
}

@test "assert_assertion_fails_contains does not search the banner or the stack trace" {
  local needle
  for needle in "error message" "stack trace" "assert_custom_message" "#####"; do
    run assert_assertion_fails_contains "${needle}" assert_custom_message 80
    assert_failure
    assert_output_contains_case "-- Report does not contain substring --"
  done

  # Text that follows a stack trace belongs to the message again.
  assert_assertion_fails_contains "Cluster is down" assert_custom_two_reports

  # A reported value can hold the title of a stack trace.
  assert_assertion_fails_contains "after" assert_custom_trace_in_value
}

@test "Assertion checks report the stack trace of the inner assertion" {
  run assert_assertion_passes assert_custom_message 80
  assert_failure
  assert_output_contains_case ": flunk"

  # Only the outer failure has a banner.
  local count
  count="$(grep -c "BEGIN ERROR MESSAGE" <<<"${output}")"
  assert_equal "1" "${count}"
}

@test "Assertion checks pass the result of an earlier run through" {
  run --separate-stderr print_streams

  assert_assertion_fails_contains_case "Every value was read." assert_custom_reads_result
  assert_assertion_passes assert_failure_status 4
  assert_assertion_passes assert_line 1 "second"
  assert_assertion_fails_with_title "Command failed" assert_success
}

@test "Assertion checks leave the result of an earlier run unchanged" {
  run --separate-stderr print_streams

  local before
  before="$(declare -p output status lines stderr)"

  assert_assertion_passes assert_custom_changes_result
  assert_assertion_fails assert_custom_reports
  assert_assertion_fails_with_title "Server is not running" assert_custom_reports
  assert_assertion_fails_contains "server" assert_custom_reports
  assert_assertion_fails_contains_case "Server" assert_custom_reports

  assert_equal "${before}" "$(declare -p output status lines stderr)"

  # A check that fails leaves them unchanged too.
  assert_assertion_fails assert_custom_passes 2>/dev/null || true
  assert_equal "${before}" "$(declare -p output status lines stderr)"
}

@test "Assertion checks leave unset results unset" {
  unset output status lines stderr

  assert_assertion_passes assert_custom_changes_result

  assert_variable_not_set output
  assert_variable_not_set status
  assert_variable_not_set lines
  assert_variable_not_set stderr
}

@test "Assertion checks do not hide the variables an assertion reads" {
  assert_custom_variables() {
    assert_equal "a b c d e" "${title} ${report} ${message} ${assertion} ${name}"
  }

  local title="a"
  local report="b"
  local message="c"
  local assertion="d"
  local name="e"

  assert_assertion_passes assert_custom_variables

  title="changed"
  assert_assertion_fails assert_custom_variables
  assert_assertion_fails_with_title "Strings are not equal" assert_custom_variables
  assert_assertion_fails_contains "changed b c d e" assert_custom_variables
}

@test "Assertion checks pass arguments and standard input through" {
  run echo "some text"

  assert_assertion_passes assert_output_contains <<<"some text"
  assert_assertion_fails assert_output_contains <<<"other text"

  assert_assertion_passes assert_equal "with  space" "with  space"
  assert_assertion_passes assert_empty ""
}

@test "Assertion checks reject a name that is not a function" {
  local name
  for name in assert_no_such_assertion false ""; do
    run assert_assertion_passes "${name}"
    assert_failure
    assert_output_contains_case "Assertion "

    run assert_assertion_fails "${name}"
    assert_failure

    run assert_assertion_fails_with_title "Title" "${name}"
    assert_failure

    run assert_assertion_fails_contains "not" "${name}"
    assert_failure
  done

  run assert_assertion_fails assert_no_such_assertion
  assert_failure
  assert_output_contains_case "Assertion 'assert_no_such_assertion' is not a valid function."
}

@test "Assertion checks reject a misspelled name inside the assertion" {
  local -a checks=("assert_assertion_fails" "assert_assertion_fails_contains not" "assert_assertion_fails_with_title Title")
  local check
  local -a words

  for check in "${checks[@]}"; do
    read -r -a words <<<"${check}"

    run "${words[@]}" assert_custom_misspelled
    assert_failure
    assert_output_contains_case "-- Assertion did not fail cleanly --"
    assert_output_contains_case "127 (command not found)"
    assert_output_contains_case "assert_no_such_assertion"
  done
}

@test "Assertion checks require their arguments" {
  run assert_assertion_passes
  assert_failure
  assert_output_contains_case "Assertion name must not be empty."

  run assert_assertion_fails
  assert_failure
  assert_output_contains_case "Assertion name must not be empty."

  run assert_assertion_fails_with_title "Title"
  assert_failure
  assert_output_contains_case "A title and an assertion are required."

  run assert_assertion_fails_with_title "" assert_custom_reports
  assert_failure
  assert_output_contains_case "A title and an assertion are required."

  run assert_assertion_fails_contains "text"
  assert_failure
  assert_output_contains_case "A substring and an assertion are required."

  run assert_assertion_fails_contains_case "" assert_custom_reports
  assert_failure
  assert_output_contains_case "A substring and an assertion are required."
}

@test "Assertion checks read a diff without colour" {
  export BATS_HELPERS_REPORT_COLOR=1

  assert_assertion_fails_contains_case $'-b\n+c' assert_custom_diff

  assert_equal "1" "${BATS_HELPERS_REPORT_COLOR}"
}

@test "Assertion checks run inside the mock sandbox" {
  mock_sandbox_enable

  assert_assertion_passes assert_custom_passes
  assert_assertion_fails_with_title "Server is not running" assert_custom_reports
}

@test "Assertion checks trace each conditional on one line" {
  local trace="${BATS_TEST_TMPDIR}/trace"

  trace_run "${trace}" assert_assertion_fails_with_title "Some title" assert_custom_banner
  trace_run "${trace}" assert_assertion_fails_contains $'first\nsecond' assert_custom_banner

  assert_trace_single_line "${trace}" "_assertion_parse_output"
}
