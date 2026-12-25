#!/usr/bin/env bash
##
# @file
# Assertions for testing custom assertions.
#

##
# Asserts that an assertion passes.
#
# The assertion runs in a subshell, the way 'run' runs a command. It reads the
# result of an earlier 'run' and cannot change it. The same applies to every
# function in this file.
#
# Arguments:
#   1. assertion: Name of the assertion.
#   2+. args: Arguments to pass to the assertion. Optional.
#
# Examples:
#   run ./server.sh status
#   assert_assertion_passes assert_server_running "web"
##
assert_assertion_passes() {
  local BATS_HELPERS_ASSERTION_STATUS
  local BATS_HELPERS_ASSERTION_OUTPUT
  _assertion_run "$@" || return 1

  if [ "${BATS_HELPERS_ASSERTION_STATUS}" -ne 0 ]; then
    _assertion_flunk "Assertion failed" "${1}"
  fi
}

##
# Asserts that an assertion fails.
#
# A status that stands for a command that was not found or not executable, or
# for a signal, is an error in the assertion and does not count as a failure.
#
# Arguments:
#   1. assertion: Name of the assertion.
#   2+. args: Arguments to pass to the assertion. Optional.
##
assert_assertion_fails() {
  local BATS_HELPERS_ASSERTION_STATUS
  local BATS_HELPERS_ASSERTION_OUTPUT
  _assertion_run_failing "$@"
}

##
# Asserts that an assertion fails with a title.
#
# The title is compared exactly. When the assertion prints more than 1 report,
# the title of any of them matches.
#
# Arguments:
#   1. title: Title given to 'format_error', without the dashes around it.
#   2. assertion: Name of the assertion.
#   3+. args: Arguments to pass to the assertion. Optional.
#
# Examples:
#   assert_assertion_fails_with_title "Server is not running" assert_server_running "web"
##
assert_assertion_fails_with_title() {
  if [ "$#" -lt 2 ] || [ -z "${1}" ]; then
    flunk "A title and an assertion are required."
    return 1
  fi

  local BATS_HELPERS_ASSERTION_STATUS
  local BATS_HELPERS_ASSERTION_OUTPUT
  _assertion_run_failing "${@:2}" || return 1

  local report
  local message
  local -a titles
  _assertion_parse_output

  local title
  for title in "${titles[@]}"; do
    # 'case' would follow the 'nocasematch' option of the consumer's shell.
    [ "${title}" = "${1}" ] && return 0
  done

  local -a rows=("assertion" "${2}" "expected" "${1}" "actual" "$(printf '%s\n' "${titles[@]-no title}")")
  [ -z "${report}" ] || rows+=("report" "${report}")

  format_error "Assertion failed without the expected title" "${rows[@]}" | flunk
}

##
# Asserts that an assertion fails with a message that contains a substring,
# ignoring case.
#
# The message is everything the assertion prints, without the banner and the
# stack trace that 'flunk' adds.
#
# Arguments:
#   1. needle: Substring to search for.
#   2. assertion: Name of the assertion.
#   3+. args: Arguments to pass to the assertion. Optional.
##
assert_assertion_fails_contains() {
  _assertion_assert_contains 0 "$@"
}

##
# Asserts that an assertion fails with a message that contains a substring,
# case-sensitively.
#
# The message is everything the assertion prints, without the banner and the
# stack trace that 'flunk' adds.
#
# Arguments:
#   1. needle: Substring to search for.
#   2. assertion: Name of the assertion.
#   3+. args: Arguments to pass to the assertion. Optional.
##
assert_assertion_fails_contains_case() {
  _assertion_assert_contains 1 "$@"
}

##
# Asserts that an assertion fails with a message that contains a substring.
#
# Arguments:
#   1. case_sensitive: '1' to match case-sensitively, '0' to ignore case.
#   2. needle: Substring to search for.
#   3. assertion: Name of the assertion.
#   4+. args: Arguments to pass to the assertion. Optional.
##
_assertion_assert_contains() {
  if [ "$#" -lt 3 ] || [ -z "${2}" ]; then
    flunk "A substring and an assertion are required."
    return 1
  fi

  local BATS_HELPERS_ASSERTION_STATUS
  local BATS_HELPERS_ASSERTION_OUTPUT
  _assertion_run_failing "${@:3}" || return 1

  local report
  local message
  local -a titles
  _assertion_parse_output

  _string_assert_match "report" "anywhere" 0 "literal" "${1}" "${message}" "${2}"
}

##
## Running.
##

##
# Runs an assertion in a subshell and captures its verdict.
#
# The assertion can read any variable of the test, so every variable that is
# local to a caller of this function while the assertion runs carries the
# library's prefix.
#
# Arguments:
#   1. assertion: Name of the assertion.
#   2+. args: Arguments to pass to the assertion. Optional.
#
# Globals:
#   BATS_HELPERS_ASSERTION_STATUS: Set to the exit status of the assertion.
#   BATS_HELPERS_ASSERTION_OUTPUT: Set to its STDOUT and STDERR.
#   BATS_HELPERS_REPORT_COLOR: Set to '0' for the assertion only, so that a diff
#     in its report is plain text.
##
_assertion_run() {
  _dataprovider_validate_function "${1-}" "Assertion" || return 1

  BATS_HELPERS_ASSERTION_STATUS=0
  BATS_HELPERS_ASSERTION_OUTPUT="$(BATS_HELPERS_REPORT_COLOR=0 "$@" 2>&1)" || BATS_HELPERS_ASSERTION_STATUS="$?"
}

##
# Runs an assertion and fails unless the assertion fails with a status of its
# own.
#
# Arguments:
#   1. assertion: Name of the assertion.
#   2+. args: Arguments to pass to the assertion. Optional.
#
# Globals:
#   BATS_HELPERS_ASSERTION_STATUS: Set to the exit status of the assertion.
#   BATS_HELPERS_ASSERTION_OUTPUT: Set to its STDOUT and STDERR.
##
_assertion_run_failing() {
  _assertion_run "$@" || return 1

  if [ "${BATS_HELPERS_ASSERTION_STATUS}" -eq 0 ]; then
    _assertion_flunk "Assertion passed, but should have failed" "${1}"
    return 1
  fi

  if _command_status_meaning "${BATS_HELPERS_ASSERTION_STATUS}" >/dev/null; then
    _assertion_flunk "Assertion did not fail cleanly" "${1}"
    return 1
  fi
}

##
## Reporting.
##

##
# Fails with the status and the report of the assertion under test.
#
# Arguments:
#   1. title: Title of the failure.
#   2. assertion: Name of the assertion.
#
# Globals:
#   BATS_HELPERS_ASSERTION_STATUS: Exit status of the assertion.
#   BATS_HELPERS_ASSERTION_OUTPUT: STDOUT and STDERR of the assertion.
##
_assertion_flunk() {
  local report
  local message
  local -a titles
  _assertion_parse_output

  local -a rows=("assertion" "${2}" "status" "$(_command_describe_status "${BATS_HELPERS_ASSERTION_STATUS}")")
  [ -z "${report}" ] || rows+=("report" "${report}")

  format_error "${1}" "${rows[@]}" | flunk
}

##
# Splits the output of the assertion under test into its parts.
#
# Globals:
#   BATS_HELPERS_ASSERTION_OUTPUT: STDOUT and STDERR of the assertion.
#   report: Variable the caller declares, set to the output without banners.
#   message: Variable the caller declares, set to the report without stack
#     traces.
#   titles: Array the caller declares, set to the title of each report.
##
_assertion_parse_output() {
  local -a banner
  mapfile -t banner < <(_report_banner "")

  local -a output_lines
  mapfile -t output_lines <<<"${BATS_HELPERS_ASSERTION_OUTPUT}"

  local -a report_lines=()
  local -a message_lines=()
  local is_first=0
  local trace_start=-1
  local line
  local title

  titles=()

  for line in "${output_lines[@]}"; do
    case "${line}" in
      "${banner[1]}")
        is_first=1
        trace_start=-1
        continue
        ;;
      "${banner[5]}")
        # The last trace before the closing banner is the one 'flunk' added. An
        # earlier one is text of the report.
        if [ "${trace_start}" -ge 0 ]; then
          message_lines=("${message_lines[@]:0:trace_start}")
          trace_start=-1
        fi

        continue
        ;;
      "${banner[0]}") continue ;;
    esac

    report_lines+=("${line}")

    if [ "${is_first}" = "1" ]; then
      is_first=0

      case "${line}" in
        '-- '*' --')
          title="${line#-- }"
          titles+=("${title% --}")
          ;;
      esac
    fi

    if [ "${line}" = "-- stack trace --" ]; then
      trace_start="${#message_lines[@]}"
    fi

    message_lines+=("${line}")
  done

  # Command substitution drops the blank line that precedes a stack trace.
  report="$(printf '%s\n' "${report_lines[@]}")"
  message="$(printf '%s\n' "${message_lines[@]}")"
}
