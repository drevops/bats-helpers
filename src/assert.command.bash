#!/usr/bin/env bash
##
# @file
# Assertions for commands executed with 'run'.
#

##
# Asserts that the last command succeeded.
#
# Arguments:
#   1. output: Exact output to additionally assert on. Optional.
#
# Globals:
#   status: Exit status of the last 'run' call.
#   output: Output captured by the last 'run' call.
#   stderr: Standard error captured by the last 'run --separate-stderr' call.
##
assert_success() {
  # shellcheck disable=SC2154
  if [ "${status-}" -ne 0 ]; then
    local -a rows=("status" "$(_command_describe_status "${status}")")
    [ -z "${output-}" ] || rows+=("output" "${output}")
    [ -z "${stderr-}" ] || rows+=("stderr" "${stderr}")

    format_error "Command failed" "${rows[@]}" | flunk
  elif [ "$#" -gt 0 ]; then
    assert_output "${1}"
  fi
}

##
# Asserts that the last command failed.
#
# Arguments:
#   1. --status expected: Exact exit status to assert on, as two arguments.
#      Optional, recognised only in first position. Deprecated, use
#      'assert_failure_status' instead.
#   2. output: Exact output to additionally assert on. Optional.
#
# Globals:
#   status: Exit status of the last 'run' call.
#   output: Output captured by the last 'run' call.
#   stderr: Standard error captured by the last 'run --separate-stderr' call.
#   BATS_HELPERS_DEPRECATION_QUIET: Non-empty suppresses this library's
#     deprecation notices.
##
assert_failure() {
  local expected=""

  if [ "${1-}" = "--status" ]; then
    [ -n "${BATS_HELPERS_DEPRECATION_QUIET-}" ] || echo "Deprecated: 'assert_failure --status' will be removed in v2.1. Use 'assert_failure_status' instead." >&3

    if [ "$#" -lt 2 ]; then
      flunk "Option '--status' requires an exit status."
      return 1
    fi

    _command_validate_status "${2}" || return 1

    if [ "${2}" -eq 0 ]; then
      flunk "A failure cannot have exit status 0. Use 'assert_success' instead."
      return 1
    fi

    expected="${2}"
    shift 2
  fi

  # shellcheck disable=SC2154
  if [ "${status-}" -eq 0 ]; then
    local -a rows=()
    [ -z "${output-}" ] || rows+=("output" "${output}")
    [ -z "${stderr-}" ] || rows+=("stderr" "${stderr}")

    format_error "Command succeeded, but should have failed" "${rows[@]}" | flunk
    return 1
  fi

  if [ -n "${expected}" ]; then
    assert_status "${expected}" || return 1
  fi

  if [ "$#" -gt 0 ]; then
    assert_output "${1}"
  fi
}

##
# Asserts that the last command failed with an exact exit status.
#
# Arguments:
#   1. expected: Exit status to assert on.
#   2. output: Exact output to additionally assert on. Optional.
#
# Globals:
#   status: Exit status of the last 'run' call.
#   output: Output captured by the last 'run' call.
#   stderr: Standard error captured by the last 'run --separate-stderr' call.
##
assert_failure_status() {
  _command_validate_status "${1-}" || return 1

  if [ "${1}" -eq 0 ]; then
    flunk "A failure cannot have exit status 0. Use 'assert_success' instead."
    return 1
  fi

  local expected="${1}"
  shift

  assert_failure "$@" || return 1
  assert_status "${expected}"
}

##
# Asserts that the last command failed with a status of its own.
#
# Rejects a success, a command that was not found or not executable, and
# a status that stands for a signal on the current platform.
#
# Arguments:
#   1. output: Exact output to additionally assert on. Optional.
#
# Globals:
#   status: Exit status of the last 'run' call.
#   output: Output captured by the last 'run' call.
#   stderr: Standard error captured by the last 'run --separate-stderr' call.
##
assert_failure_clean() {
  assert_failure || return 1

  # shellcheck disable=SC2154
  if _command_status_meaning "${status}" >/dev/null; then
    local -a rows=("status" "$(_command_describe_status "${status}")")
    [ -z "${output-}" ] || rows+=("output" "${output}")
    [ -z "${stderr-}" ] || rows+=("stderr" "${stderr}")

    format_error "Command did not fail cleanly" "${rows[@]}" | flunk
    return 1
  fi

  if [ "$#" -gt 0 ]; then
    assert_output "${1}"
  fi
}

##
## Exit status assertions.
##

##
# Asserts that the last command exited with an exact status.
#
# Arguments:
#   1. expected: Expected exit status.
#
# Globals:
#   status: Exit status of the last 'run' call.
#   output: Output captured by the last 'run' call.
#   stderr: Standard error captured by the last 'run --separate-stderr' call.
##
assert_status() {
  if [ "$#" -eq 0 ]; then
    flunk "An expected exit status is required."
    return 1
  fi

  _command_validate_status "${1}" || return 1

  # shellcheck disable=SC2154
  if [ "${status-}" -eq "${1}" ]; then
    return 0
  fi

  local -a rows=("expected" "${1}" "actual" "$(_command_describe_status "${status}")")
  [ "${output-}" = "" ] || rows+=("output" "${output}")
  [ "${stderr-}" = "" ] || rows+=("stderr" "${stderr}")

  format_error "Command exited with an unexpected status" "${rows[@]}" | flunk
}

##
# Asserts that the last command exited with the general error status.
#
# Globals:
#   status: Exit status of the last 'run' call.
##
assert_status_general_error() {
  assert_status 1
}

##
# Asserts that the last command exited with the command not found status.
#
# Globals:
#   status: Exit status of the last 'run' call.
##
assert_status_command_not_found() {
  assert_status 127
}

##
# Validates a value given as an expected exit status.
#
# Arguments:
#   1. expected: Value to validate.
##
_command_validate_status() {
  if ! [[ ${1-} =~ ^0*[0-9]{1,3}$ ]] || [ "${1}" -gt 255 ]; then
    flunk "Exit status '${1-}' is not an integer between 0 and 255."
    return 1
  fi
}

##
# Prints what an exit status means when it means more than a failure.
#
# A shell returns 126 for a command it could not execute and 127 for a command
# it could not find. A status above 128 is how it reports a process a signal
# killed rather than one that chose its own status.
#
# Arguments:
#   1. status: Exit status to look up.
#
# Outputs:
#   STDOUT: The meaning of the status. Nothing when it has none.
#
# Returns:
#   0 when the status has a meaning, 1 otherwise.
##
_command_status_meaning() {
  local code="${1}"

  if [ "${code}" -eq 126 ]; then
    printf 'command not executable\n'
    return 0
  fi

  if [ "${code}" -eq 127 ]; then
    printf 'command not found\n'
    return 0
  fi

  local signal=$((code - 128))

  if [ "${signal}" -ge 1 ]; then
    local name
    # A number the platform does not name is not one of its signals, so the
    # status is left to stand for itself rather than named as one.
    if name="$(kill -l "${signal}" 2>/dev/null)" && [ -n "${name}" ]; then
      printf 'killed by SIG%s\n' "${name}"
      return 0
    fi
  fi

  return 1
}

##
# Describes an exit status, naming the ones that mean more than a failure.
#
# Arguments:
#   1. status: Exit status to describe.
#
# Outputs:
#   STDOUT: The status, followed by what it means when it means something.
##
_command_describe_status() {
  local meaning

  if meaning="$(_command_status_meaning "${1}")"; then
    printf '%s (%s)\n' "${1}" "${meaning}"
    return 0
  fi

  printf '%s\n' "${1}"
}

##
# Asserts that the output of the last command equals a string.
#
# Arguments:
#   1. expected: Expected output. Optional, read from STDIN when omitted.
#
# Globals:
#   output: Output captured by the last 'run' call.
##
assert_output() {
  # shellcheck disable=SC2154
  _command_assert_equal "output" "${output-}" "$@"
}

##
# Asserts that a needle matches a captured stream.
#
# Arguments:
#   1. subject: Which stream the haystack is - 'output' or 'stderr'. Opens the
#      title and keys the row the stream is reported under.
#   2. anchor: Where the needle must sit - 'anywhere', 'start' or 'end'.
#   3. negate: '1' to assert that the needle does not match.
#   4. mode: How the needle is read - 'literal', 'regex' or 'format'.
#   5. case_sensitive: '1' to match case-sensitively, '0' to ignore case.
#   6. haystack: Captured stream to search.
#   7. needle: String to search for. Optional, read from STDIN when omitted.
##
_command_assert_match() {
  local needle

  if [ "$#" -eq 6 ]; then
    needle="$(cat -)"
  elif [ "$#" -eq 7 ]; then
    needle="${7}"
  else
    flunk "A needle is required."
    return 1
  fi

  _string_assert_match "${1}" "${2}" "${3}" "${4}" "${5}" "${6}" "${needle}"
}

##
# Asserts that a captured stream equals a string.
#
# Arguments:
#   1. subject: Which stream the value is - 'output' or 'stderr'. Opens the
#      title of the report.
#   2. actual: Captured stream to compare.
#   3. expected: Expected value. Optional, read from STDIN when omitted.
##
_command_assert_equal() {
  local subject="${1}"
  local actual="${2}"

  local expected
  if [ "$#" -eq 2 ]; then
    expected="$(cat -)"
  else
    expected="${3}"
  fi

  if [ "${expected}" = "${actual}" ]; then
    return 0
  fi

  format_error "$(_string_subject_noun "${subject}") does not equal string" "expected" "${expected}" "actual" "${actual}" | flunk
}

##
## Output containment assertions.
##

##
# Asserts that the output of the last command contains a substring,
# ignoring case.
#
# Arguments:
#   1. needle: Substring to search for. Optional, read from STDIN when omitted.
#
# Globals:
#   output: Output captured by the last 'run' call.
##
assert_output_contains() {
  # shellcheck disable=SC2154
  _command_assert_match "output" "anywhere" 0 "literal" 0 "${output-}" "$@"
}

##
# Asserts that the output of the last command contains a substring,
# case-sensitively.
#
# Arguments:
#   1. needle: Substring to search for. Optional, read from STDIN when omitted.
#
# Globals:
#   output: Output captured by the last 'run' call.
##
assert_output_contains_case() {
  # shellcheck disable=SC2154
  _command_assert_match "output" "anywhere" 0 "literal" 1 "${output-}" "$@"
}

##
# Asserts that the output of the last command does not contain a substring,
# ignoring case.
#
# Arguments:
#   1. needle: Substring to search for. Optional, read from STDIN when omitted.
#
# Globals:
#   output: Output captured by the last 'run' call.
##
assert_output_not_contains() {
  # shellcheck disable=SC2154
  _command_assert_match "output" "anywhere" 1 "literal" 0 "${output-}" "$@"
}

##
# Asserts that the output of the last command does not contain a substring,
# case-sensitively.
#
# Arguments:
#   1. needle: Substring to search for. Optional, read from STDIN when omitted.
#
# Globals:
#   output: Output captured by the last 'run' call.
##
assert_output_not_contains_case() {
  # shellcheck disable=SC2154
  _command_assert_match "output" "anywhere" 1 "literal" 1 "${output-}" "$@"
}

##
## Output regular expression assertions.
##

##
# Asserts that the output of the last command matches a regular expression,
# ignoring case.
#
# Arguments:
#   1. needle: Extended regular expression to match. Optional, read from STDIN
#      when omitted.
#
# Globals:
#   output: Output captured by the last 'run' call.
##
assert_output_matches() {
  # shellcheck disable=SC2154
  _command_assert_match "output" "anywhere" 0 "regex" 0 "${output-}" "$@"
}

##
# Asserts that the output of the last command matches a regular expression,
# case-sensitively.
#
# Arguments:
#   1. needle: Extended regular expression to match. Optional, read from STDIN
#      when omitted.
#
# Globals:
#   output: Output captured by the last 'run' call.
##
assert_output_matches_case() {
  # shellcheck disable=SC2154
  _command_assert_match "output" "anywhere" 0 "regex" 1 "${output-}" "$@"
}

##
# Asserts that the output of the last command does not match a regular
# expression, ignoring case.
#
# Arguments:
#   1. needle: Extended regular expression to match. Optional, read from STDIN
#      when omitted.
#
# Globals:
#   output: Output captured by the last 'run' call.
##
assert_output_not_matches() {
  # shellcheck disable=SC2154
  _command_assert_match "output" "anywhere" 1 "regex" 0 "${output-}" "$@"
}

##
# Asserts that the output of the last command does not match a regular
# expression, case-sensitively.
#
# Arguments:
#   1. needle: Extended regular expression to match. Optional, read from STDIN
#      when omitted.
#
# Globals:
#   output: Output captured by the last 'run' call.
##
assert_output_not_matches_case() {
  # shellcheck disable=SC2154
  _command_assert_match "output" "anywhere" 1 "regex" 1 "${output-}" "$@"
}

##
## Output format assertions.
##

##
# Asserts that the output of the last command matches a format string, ignoring
# case.
#
# Arguments:
#   1. needle: Format string, see 'string_format_to_regex'. Optional, read
#      from STDIN when omitted.
#
# Globals:
#   output: Output captured by the last 'run' call.
##
assert_output_matches_format() {
  # shellcheck disable=SC2154
  _command_assert_match "output" "anywhere" 0 "format" 0 "${output-}" "$@"
}

##
# Asserts that the output of the last command matches a format string,
# case-sensitively.
#
# Arguments:
#   1. needle: Format string, see 'string_format_to_regex'. Optional, read
#      from STDIN when omitted.
#
# Globals:
#   output: Output captured by the last 'run' call.
##
assert_output_matches_format_case() {
  # shellcheck disable=SC2154
  _command_assert_match "output" "anywhere" 0 "format" 1 "${output-}" "$@"
}

##
# Asserts that the output of the last command does not match a format string,
# ignoring case.
#
# Arguments:
#   1. needle: Format string, see 'string_format_to_regex'. Optional, read
#      from STDIN when omitted.
#
# Globals:
#   output: Output captured by the last 'run' call.
##
assert_output_not_matches_format() {
  # shellcheck disable=SC2154
  _command_assert_match "output" "anywhere" 1 "format" 0 "${output-}" "$@"
}

##
# Asserts that the output of the last command does not match a format string,
# case-sensitively.
#
# Arguments:
#   1. needle: Format string, see 'string_format_to_regex'. Optional, read
#      from STDIN when omitted.
#
# Globals:
#   output: Output captured by the last 'run' call.
##
assert_output_not_matches_format_case() {
  # shellcheck disable=SC2154
  _command_assert_match "output" "anywhere" 1 "format" 1 "${output-}" "$@"
}

##
## Standard error assertions.
##

##
# Asserts that standard error was captured separately from the output.
#
# Only 'run --separate-stderr' populates 'stderr'. The check is that the
# variable is set rather than that it holds text, so that a command which wrote
# nothing to standard error is told apart from one whose standard error was
# never captured at all.
#
# Globals:
#   stderr: Standard error captured by the last 'run --separate-stderr' call.
##
assert_stderr_captured() {
  if [ -z "${stderr+set}" ]; then
    flunk "Stderr was not captured. Run the command with 'run --separate-stderr'."
    return 1
  fi
}

##
# Asserts that the standard error of the last command equals a string.
#
# Arguments:
#   1. expected: Expected standard error. Optional, read from STDIN when
#      omitted.
#
# Globals:
#   stderr: Standard error captured by the last 'run --separate-stderr' call.
##
assert_stderr() {
  assert_stderr_captured || return 1

  _command_assert_equal "stderr" "${stderr}" "$@"
}

##
# Asserts that the last command wrote nothing to standard error.
#
# Globals:
#   stderr: Standard error captured by the last 'run --separate-stderr' call.
##
assert_stderr_empty() {
  assert_stderr_captured || return 1

  if [ -z "${stderr}" ]; then
    return 0
  else
    format_error "Stderr is not empty" "stderr" "${stderr}" | flunk
  fi
}

##
## Standard error containment assertions.
##

##
# Asserts that the standard error of the last command contains a substring,
# ignoring case.
#
# Arguments:
#   1. needle: Substring to search for. Optional, read from STDIN when omitted.
#
# Globals:
#   stderr: Standard error captured by the last 'run --separate-stderr' call.
##
assert_stderr_contains() {
  assert_stderr_captured || return 1

  _command_assert_match "stderr" "anywhere" 0 "literal" 0 "${stderr}" "$@"
}

##
# Asserts that the standard error of the last command contains a substring,
# case-sensitively.
#
# Arguments:
#   1. needle: Substring to search for. Optional, read from STDIN when omitted.
#
# Globals:
#   stderr: Standard error captured by the last 'run --separate-stderr' call.
##
assert_stderr_contains_case() {
  assert_stderr_captured || return 1

  _command_assert_match "stderr" "anywhere" 0 "literal" 1 "${stderr}" "$@"
}

##
# Asserts that the standard error of the last command does not contain
# a substring, ignoring case.
#
# Arguments:
#   1. needle: Substring to search for. Optional, read from STDIN when omitted.
#
# Globals:
#   stderr: Standard error captured by the last 'run --separate-stderr' call.
##
assert_stderr_not_contains() {
  assert_stderr_captured || return 1

  _command_assert_match "stderr" "anywhere" 1 "literal" 0 "${stderr}" "$@"
}

##
# Asserts that the standard error of the last command does not contain
# a substring, case-sensitively.
#
# Arguments:
#   1. needle: Substring to search for. Optional, read from STDIN when omitted.
#
# Globals:
#   stderr: Standard error captured by the last 'run --separate-stderr' call.
##
assert_stderr_not_contains_case() {
  assert_stderr_captured || return 1

  _command_assert_match "stderr" "anywhere" 1 "literal" 1 "${stderr}" "$@"
}

##
## Standard error regular expression assertions.
##

##
# Asserts that the standard error of the last command matches a regular
# expression, ignoring case.
#
# Arguments:
#   1. needle: Extended regular expression to match. Optional, read from STDIN
#      when omitted.
#
# Globals:
#   stderr: Standard error captured by the last 'run --separate-stderr' call.
##
assert_stderr_matches() {
  assert_stderr_captured || return 1

  _command_assert_match "stderr" "anywhere" 0 "regex" 0 "${stderr}" "$@"
}

##
# Asserts that the standard error of the last command matches a regular
# expression, case-sensitively.
#
# Arguments:
#   1. needle: Extended regular expression to match. Optional, read from STDIN
#      when omitted.
#
# Globals:
#   stderr: Standard error captured by the last 'run --separate-stderr' call.
##
assert_stderr_matches_case() {
  assert_stderr_captured || return 1

  _command_assert_match "stderr" "anywhere" 0 "regex" 1 "${stderr}" "$@"
}

##
# Asserts that the standard error of the last command does not match a regular
# expression, ignoring case.
#
# Arguments:
#   1. needle: Extended regular expression to match. Optional, read from STDIN
#      when omitted.
#
# Globals:
#   stderr: Standard error captured by the last 'run --separate-stderr' call.
##
assert_stderr_not_matches() {
  assert_stderr_captured || return 1

  _command_assert_match "stderr" "anywhere" 1 "regex" 0 "${stderr}" "$@"
}

##
# Asserts that the standard error of the last command does not match a regular
# expression, case-sensitively.
#
# Arguments:
#   1. needle: Extended regular expression to match. Optional, read from STDIN
#      when omitted.
#
# Globals:
#   stderr: Standard error captured by the last 'run --separate-stderr' call.
##
assert_stderr_not_matches_case() {
  assert_stderr_captured || return 1

  _command_assert_match "stderr" "anywhere" 1 "regex" 1 "${stderr}" "$@"
}

##
## Standard error format assertions.
##

##
# Asserts that the standard error of the last command matches a format string,
# ignoring case.
#
# Arguments:
#   1. needle: Format string, see 'string_format_to_regex'. Optional, read
#      from STDIN when omitted.
#
# Globals:
#   stderr: Standard error captured by the last 'run --separate-stderr' call.
##
assert_stderr_matches_format() {
  assert_stderr_captured || return 1

  _command_assert_match "stderr" "anywhere" 0 "format" 0 "${stderr}" "$@"
}

##
# Asserts that the standard error of the last command matches a format string,
# case-sensitively.
#
# Arguments:
#   1. needle: Format string, see 'string_format_to_regex'. Optional, read
#      from STDIN when omitted.
#
# Globals:
#   stderr: Standard error captured by the last 'run --separate-stderr' call.
##
assert_stderr_matches_format_case() {
  assert_stderr_captured || return 1

  _command_assert_match "stderr" "anywhere" 0 "format" 1 "${stderr}" "$@"
}

##
# Asserts that the standard error of the last command does not match a format
# string, ignoring case.
#
# Arguments:
#   1. needle: Format string, see 'string_format_to_regex'. Optional, read
#      from STDIN when omitted.
#
# Globals:
#   stderr: Standard error captured by the last 'run --separate-stderr' call.
##
assert_stderr_not_matches_format() {
  assert_stderr_captured || return 1

  _command_assert_match "stderr" "anywhere" 1 "format" 0 "${stderr}" "$@"
}

##
# Asserts that the standard error of the last command does not match a format
# string, case-sensitively.
#
# Arguments:
#   1. needle: Format string, see 'string_format_to_regex'. Optional, read
#      from STDIN when omitted.
#
# Globals:
#   stderr: Standard error captured by the last 'run --separate-stderr' call.
##
assert_stderr_not_matches_format_case() {
  assert_stderr_captured || return 1

  _command_assert_match "stderr" "anywhere" 1 "format" 1 "${stderr}" "$@"
}

##
## Escape sequences.
##

##
# Removes ANSI escape sequences from the result of the last command.
#
# Globals:
#   output: Output captured by the last 'run' call. Rewritten.
#   lines: Lines captured by the last 'run' call. Rebuilt from 'output'.
#   stderr: Standard error captured by the last 'run --separate-stderr' call.
#     Rewritten when captured.
#   stderr_lines: Lines of the captured standard error. Rebuilt from 'stderr'
#     when captured.
##
output_strip_ansi() {
  if [ -z "${output+set}" ]; then
    flunk "Output was not captured. Run the command with 'run'."
    return 1
  fi

  # 'run' does not record '--keep-empty-lines'. Without it, the output has no
  # trailing newline and no line is empty.
  local keep_empty_lines=0
  local line

  case "${output}" in
    *$'\n') keep_empty_lines=1 ;;
  esac

  # shellcheck disable=SC2154
  for line in "${lines[@]}" "${stderr_lines[@]}"; do
    [ -n "${line}" ] || keep_empty_lines=1
  done

  if [ "${keep_empty_lines}" = "1" ]; then
    output="$(string_strip_ansi "${output}" && printf 'x')"
    output="${output%$'\n'x}"
  else
    output="$(string_strip_ansi "${output}")"
  fi

  _command_split_lines "lines" "${output}" "${keep_empty_lines}"

  [ -n "${stderr+set}" ] || return 0

  # 'run' trims the trailing newlines of the standard error in both modes.
  stderr="$(string_strip_ansi "${stderr}")"
  _command_split_lines "stderr_lines" "${stderr}" "${keep_empty_lines}"
}

##
# Splits a captured stream into an array of lines, as 'run' does.
#
# Arguments:
#   1. array_name: Name of the array to fill.
#   2. value: Captured stream.
#   3. keep_empty_lines: '1' to keep empty lines, '0' to drop them.
##
_command_split_lines() {
  local array_name="${1}"
  local value="${2}"
  local keep_empty_lines="${3}"

  if [ "${keep_empty_lines}" != "1" ]; then
    # 'read' fails at the end of its input, having filled the array.
    IFS=$'\n' read -d '' -r -a "${array_name}" <<<"${value}" || true
  elif [ -z "${value}" ]; then
    mapfile -t "${array_name}" </dev/null
  else
    mapfile -t "${array_name}" <<<"${value%$'\n'}"
  fi
}
