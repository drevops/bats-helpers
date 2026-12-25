#!/usr/bin/env bash
##
# @file
# Background processes that run beside a test.
#

##
# Starts a command in the background under a name.
#
# The process is registered for cleanup, so 'cleanup_run' stops it when the test
# has not. The name can be used again once the process has stopped.
#
# The command runs with an empty STDIN and, as under 'run', without 'set -e'.
#
# Arguments:
#   1. name: Name to refer to the process by. Letters, digits, '.', '_' and '-',
#      not starting with a dot.
#   2. command: Command or function to run.
#   3+. args: Arguments to pass to the command. Optional.
#
# Globals:
#   BATS_TEST_TMPDIR: Per-test sandbox holding the state of the process.
##
process_start() {
  if [ "$#" -lt 2 ] || [ -z "${1}" ] || [ -z "${2}" ]; then
    flunk "A process name and a command are required."
    return 1
  fi

  local name="${1}"
  shift

  local dir
  dir="$(_process_dir "${name}")" || return 1

  if ! command -v "${1}" >/dev/null 2>&1; then
    flunk "Command '${1}' is not a valid command."
    return 1
  fi

  if ! _file_is_owned "${dir%/*}"; then
    flunk "Process directory '${dir%/*}' is a symlink or belongs to another user."
    return 1
  fi

  if [ -d "${dir}" ] && ! _process_is_stopped "${dir}"; then
    flunk "Process '${name}' is already running."
    return 1
  fi

  if ! rm -rf "${dir}" || ! (umask 077 && mkdir -p "${dir}"); then
    flunk "Process directory '${dir}' cannot be created."
    return 1
  fi

  cleanup_register process_stop "${name}" || return 1

  : >"${dir}/output"

  # The supervisor holds the substitution open until it has recorded the process
  # group, so a caller can stop the process as soon as this returns.
  : "$(_process_supervise "${dir}" "$@" &)"
}

##
## Waiting.
##

##
# Waits until the output of a process matches a regular expression, ignoring
# case.
#
# Fails without waiting for the deadline when the process exits first.
#
# Arguments:
#   1. name: Name the process was started under.
#   2. pattern: Extended regular expression to match against the whole output.
#
# Globals:
#   BATS_HELPERS_PROCESS_TIMEOUT: Whole seconds to wait. Defaults to 30.
##
process_wait_matches() {
  _process_wait_match 0 "$@"
}

##
# Waits until the output of a process matches a regular expression,
# case-sensitively.
#
# Fails without waiting for the deadline when the process exits first.
#
# Arguments:
#   1. name: Name the process was started under.
#   2. pattern: Extended regular expression to match against the whole output.
#
# Globals:
#   BATS_HELPERS_PROCESS_TIMEOUT: Whole seconds to wait. Defaults to 30.
##
process_wait_matches_case() {
  _process_wait_match 1 "$@"
}

##
## Stopping.
##

##
# Stops a process together with the processes it started.
#
# Sends SIGTERM, then SIGKILL to whatever is still running after the grace
# period. A process that has already stopped is left alone.
#
# Arguments:
#   1. name: Name the process was started under.
#
# Globals:
#   BATS_HELPERS_PROCESS_STOP_TIMEOUT: Whole seconds between SIGTERM and
#     SIGKILL. Defaults to 5.
##
process_stop() {
  local dir
  dir="$(_process_resolve "$@")" || return 1

  if _process_is_stopped "${dir}"; then
    return 0
  fi

  local timeout="${BATS_HELPERS_PROCESS_STOP_TIMEOUT:-5}"

  if ! _process_validate_timeout "${timeout}"; then
    # The cleanup is the last chance to stop the process.
    _process_signal "${dir}" KILL
    return 1
  fi

  _process_signal "${dir}" TERM
  _process_poll "${timeout}" _process_is_stopped "${dir}" && return 0

  _process_signal "${dir}" KILL

  # Only the status is waited for. Killed descendants stay in the group as
  # zombies where no init process reaps them.
  _process_poll 5 test -s "${dir}/status" && return 0

  format_error "Process is running, but should have stopped" "process" "${1}" "output" "$(_process_read_output "${dir}")" | flunk
}

##
## Results.
##

##
# Prints what a process has written to STDOUT and STDERR so far.
#
# Arguments:
#   1. name: Name the process was started under.
#
# Outputs:
#   STDOUT: The output of the process.
##
process_output() {
  local dir
  dir="$(_process_resolve "$@")" || return 1

  cat "${dir}/output"
}

##
# Prints the exit status of a process that has exited.
#
# A process ended by a signal has the status 128 plus the signal number.
#
# Arguments:
#   1. name: Name the process was started under.
#
# Outputs:
#   STDOUT: The exit status.
##
process_status() {
  local dir
  dir="$(_process_resolve "$@")" || return 1

  if [ ! -s "${dir}/status" ]; then
    format_error "Process is running, but should have exited" "process" "${1}" "output" "$(_process_read_output "${dir}")" | flunk
    return 1
  fi

  cat "${dir}/status"
}

##
## Internals.
##

##
# Resolves the directory that holds the state of a process.
#
# Arguments:
#   1. name: Name of the process.
#
# Globals:
#   BATS_TEST_TMPDIR: Per-test sandbox.
#
# Outputs:
#   STDOUT: The directory path.
##
_process_dir() {
  local name="${1}"

  case "${name}" in
    .* | *[!A-Za-z0-9._-]*)
      flunk "Process name '${name}' is invalid. Use letters, digits, '.', '_' and '-', without a leading dot."
      return 1
      ;;
  esac

  if [ -z "${BATS_TEST_TMPDIR-}" ]; then
    flunk "Process directory cannot be resolved: 'BATS_TEST_TMPDIR' is not set."
    return 1
  fi

  printf '%s\n' "${BATS_TEST_TMPDIR%/}/bats-helpers-process/${name}"
}

##
# Resolves the state directory of a process that has been started.
#
# Arguments:
#   1. name: Name the process was started under.
#
# Outputs:
#   STDOUT: The directory path.
##
_process_resolve() {
  if [ -z "${1-}" ]; then
    flunk "A process name is required."
    return 1
  fi

  local dir
  dir="$(_process_dir "${1}")" || return 1

  if [ ! -d "${dir}" ]; then
    flunk "Process '${1}' has not been started."
    return 1
  fi

  printf '%s\n' "${dir}"
}

##
# Runs a command and records its process group and its exit status.
#
# Runs in the background. BATS waits for every copy of its output descriptors to
# close, so neither the command nor the supervisor keeps one open.
#
# Arguments:
#   1. dir: State directory of the process.
#   2. command: Command to run.
#   3+. args: Arguments to pass to the command. Optional.
##
_process_supervise() {
  local dir="${1}"
  shift

  set +eET

  # Besides 3 and 4, this closes the copies that Bash saves from 10 up while a
  # redirected block runs. A subshell inherits those.
  eval exec {3..255}'>&-'

  # Monitor mode gives the command a process group of its own.
  set -m
  "$@" </dev/null >>"${dir}/output" 2>&1 &
  local pid="$!"
  set +m

  _process_record "${dir}/group" "${pid}"

  # Closing STDOUT is what releases 'process_start'.
  exec >/dev/null 2>&1

  local exit_status=0
  wait "${pid}" || exit_status="$?"

  # The system can reuse the number of an empty group, so the group is marked
  # as ended before anything can signal it.
  kill -0 -- "-${pid}" || _process_record "${dir}/ended" ""

  _process_record "${dir}/status" "${exit_status}"
}

##
# Writes a state file of a process.
#
# The process can create files and symlinks in its state directory, so the file
# is always created anew and never written through a symlink.
#
# Arguments:
#   1. file: Path to the file.
#   2. value: Value to write.
##
_process_record() {
  # A test can mock 'rm', so it runs only when there is something to remove.
  if [ -e "${1}" ] || [ -L "${1}" ]; then
    rm -rf "${1}"
  fi

  (set -C && printf '%s\n' "${2}" >"${1}")
}

##
# Prints the process group of a process, or nothing when the group has ended.
#
# Arguments:
#   1. dir: State directory of the process.
#
# Outputs:
#   STDOUT: Number of the process group.
##
_process_read_group() {
  [ ! -e "${1}/ended" ] || return 0
  [ -e "${1}/group" ] || return 0

  cat "${1}/group"
}

##
# Reports whether a process and everything in its group have stopped.
#
# Arguments:
#   1. dir: State directory of the process.
#
# Returns:
#   0 when nothing is running, 1 otherwise.
##
_process_is_stopped() {
  [ -s "${1}/status" ] || return 1

  local group
  group="$(_process_read_group "${1}")"

  [ -n "${group}" ] || return 0

  ! kill -0 -- "-${group}" 2>/dev/null
}

##
# Sends a signal to the group of a process.
#
# Arguments:
#   1. dir: State directory of the process.
#   2. signal: Name of the signal, without the 'SIG' prefix.
##
_process_signal() {
  local group
  group="$(_process_read_group "${1}")"

  [ -n "${group}" ] || return 0

  kill -s "${2}" -- "-${group}" 2>/dev/null && return 0

  # The process has no group of its own where monitor mode is not honoured.
  [ -s "${1}/status" ] || kill -s "${2}" "${group}" 2>/dev/null || true
}

##
# Runs a command until it succeeds or a deadline passes.
#
# Arguments:
#   1. timeout: Whole seconds to keep trying for.
#   2. command: Command to run.
#   3+. args: Arguments to pass to the command. Optional.
#
# Globals:
#   SECONDS: Bash's elapsed-time counter, read as the clock.
#
# Returns:
#   0 when the command succeeded, 1 when the deadline passed.
##
_process_poll() {
  local timeout="${1}"
  shift

  local start="${SECONDS}"

  until "$@"; do
    [ "$((SECONDS - start))" -lt "${timeout}" ] || return 1
    sleep 0.1
  done
}

##
# Validates a timeout.
#
# Arguments:
#   1. timeout: Value to validate.
##
_process_validate_timeout() {
  case "${1}" in
    *[!0-9]*) flunk "Timeout '${1}' is not a whole number of seconds." ;;
  esac
}

##
# Prints the output of a process without its NUL bytes.
#
# Bash can't hold a NUL byte in a variable, and warns when it drops one.
#
# Arguments:
#   1. dir: State directory of the process.
#
# Outputs:
#   STDOUT: The output.
##
_process_read_output() {
  { printf '%s\n' "$(cat "${1}/output")"; } 2>/dev/null
}

##
# Waits until the output of a process matches a regular expression.
#
# Arguments:
#   1. case_sensitive: '1' to match case-sensitively, '0' to ignore case.
#   2. name: Name the process was started under.
#   3. pattern: Extended regular expression to match.
#
# Globals:
#   BATS_HELPERS_PROCESS_TIMEOUT: Whole seconds to wait. Defaults to 30.
#   SECONDS: Bash's elapsed-time counter, read as the clock.
##
_process_wait_match() {
  if [ "$#" -ne 3 ] || [ -z "${3}" ]; then
    flunk "A process name and a regular expression are required."
    return 1
  fi

  local case_sensitive="${1}"
  local name="${2}"
  local pattern="${3}"

  local dir
  dir="$(_process_resolve "${name}")" || return 1

  local timeout="${BATS_HELPERS_PROCESS_TIMEOUT:-30}"
  _process_validate_timeout "${timeout}" || return 1

  ##
  ## Waiting.
  ##

  local start="${SECONDS}"
  local elapsed
  local exit_status
  local contents
  local match_status

  while true; do
    elapsed="$((SECONDS - start))"

    # The status is read before the output, so the last lines of a process that
    # has just exited are still matched.
    exit_status=""
    [ -s "${dir}/status" ] && exit_status="$(cat "${dir}/status")"

    contents="$(_process_read_output "${dir}")"

    match_status=0
    string_match "${contents}" "${pattern}" "regex" "${case_sensitive}" "anywhere" || match_status="$?"

    if [ "${match_status}" -eq 0 ]; then
      return 0
    fi

    if [ "${match_status}" -eq 2 ]; then
      flunk "Invalid regular expression '${pattern}'."
      return 1
    fi

    if [ -n "${exit_status}" ] || [ "${elapsed}" -ge "${timeout}" ]; then
      break
    fi

    sleep 0.1
  done

  ##
  ## Failure report.
  ##

  local opposite_outcome=""
  string_match "${contents}" "${pattern}" "regex" "$((1 - case_sensitive))" "anywhere" && opposite_outcome="matches"

  local -a footer=()
  mapfile -t footer < <(_string_match_rows "regex" "${case_sensitive}" "${opposite_outcome}")

  local title="Process output did not match regular expression within the deadline"
  local -a outcome=("deadline" "${timeout} second(s)")

  if [ -n "${exit_status}" ]; then
    title="Process exited before its output matched regular expression"
    outcome=("status" "${exit_status}")
  fi

  format_error "${title}" "process" "${name}" "${outcome[@]}" "regular expression" "${pattern}" "${footer[@]}" "output" "${contents}" | flunk
}
