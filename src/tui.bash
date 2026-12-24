#!/usr/bin/env bash
##
# @file
# Helpers for testing Terminal User Interface (TUI) scripts.
#

##
# Runs a TUI script, feeding it a list of answers on STDIN.
#
# Each answer is submitted followed by a newline. An empty answer submits a
# blank line, so a prompt can be left at its default.
#
# The script is given a deadline, so one that keeps asking after its answers are
# spent is terminated and reported with everything it printed, rather than
# blocking until the suite is killed.
#
# Arguments:
#   1+. answers: Answers to submit, one per argument, in the order the script
#      prompts for them. Optional.
#
# Globals:
#   SCRIPT_FILE: Path to the script to run. Relative paths resolve against the
#     current directory.
#   BATS_HELPERS_TUI_TIMEOUT: Seconds the script is given to finish. Defaults
#     to 60.
#   BATS_HELPERS_TUI_ANSWERS: Set to the number of answers submitted.
#   BATS_TEST_TMPDIR: Per-test sandbox holding the script's input and output.
#   output: Set by 'run' to what the script printed.
#   status: Set by 'run' to the exit status of the script.
#   BATS_HELPERS_DEPRECATION_QUIET: Non-empty suppresses this library's
#     deprecation notices.
##
tui_run() {
  ##
  ## Input validation.
  ##

  _tui_validate || return 1

  local timeout="${BATS_HELPERS_TUI_TIMEOUT:-60}"
  local dir="${BATS_TEST_TMPDIR}"

  ##
  ## Runner.
  ##

  local -a answers=("$@")
  local input=""
  local answer

  for answer in "${answers[@]}"; do
    if [ "${answer}" = "nothing" ]; then
      [ -n "${BATS_HELPERS_DEPRECATION_QUIET-}" ] || echo "Deprecated: the 'nothing' answer will be removed in v2.1. Use an empty string instead." >&3
      answer=""
    fi

    input="${input}${answer}"$'\n'
  done

  BATS_HELPERS_TUI_ANSWERS="${#answers[@]}"

  local script_path
  _tui_resolve_script_path

  local input_file="${dir%/}/bats-helpers-tui.in"
  local output_file="${dir%/}/bats-helpers-tui.out"
  local expiry_file="${dir%/}/bats-helpers-tui.expiry"

  # Written with '%s' rather than '%b' so that an apostrophe, a '%' directive, a
  # backslash escape or a space reaches the script literally.
  printf '%s' "${input}" >"${input_file}"
  rm -f "${expiry_file}"

  run _tui_exec "${script_path}" "${input_file}" "${output_file}" "${expiry_file}" "${timeout}"

  ##
  ## Failure report.
  ##

  [ -f "${expiry_file}" ] || return 0

  local elapsed
  elapsed="$(cat "${expiry_file}")"

  format_error "Script did not finish within the deadline" \
    "script" "${SCRIPT_FILE}" \
    "deadline" "${timeout} second(s)" \
    "elapsed" "${elapsed} second(s)" \
    "output" "${output-}" | flunk
}

##
# Runs a TUI script in a pseudo-terminal, answering each prompt as it appears.
#
# The script sees a terminal of 80 columns and 24 rows on STDIN, STDOUT and
# STDERR, with 'TERM' set to 'xterm'. The terminal echoes what is typed.
#
# Each prompt is searched for, ignoring case, in the output after the prompt
# before it. An answer is submitted followed by Enter, and one built by
# 'tui_keys' is sent as it is.
#
# Fails at the deadline when a prompt has not appeared or the script is still
# running, and without waiting for the deadline when the script exits before
# every answer was sent.
#
# Arguments:
#   1+. prompt answer: Prompt to wait for and the answer to it, given as a pair
#       each. Optional.
#
# Globals:
#   SCRIPT_FILE: Path to the script to run. Relative paths resolve against the
#     current directory.
#   BATS_HELPERS_TUI_TIMEOUT: Seconds the script is given to finish. Defaults
#     to 60.
#   BATS_HELPERS_TUI_ANSWERS: Set to the number of answers.
#   BATS_TEST_TMPDIR: Per-test sandbox holding the report of the run.
#   output: Set by 'run' to what the script printed.
#   status: Set by 'run' to the exit status of the script.
#
# Examples:
#   tui_run_pty "Site name" "My site" "Profile" "$(tui_keys down enter)"
##
tui_run_pty() {
  ##
  ## Input validation.
  ##

  _tui_validate || return 1

  if [ "$(($# % 2))" -ne 0 ]; then
    flunk "Every prompt requires an answer."
    return 1
  fi

  local -a prompts=()
  local -a steps=()

  while [ "$#" -gt 0 ]; do
    if [ -z "${1}" ]; then
      flunk "Prompt must not be empty."
      return 1
    fi

    prompts+=("${1}")
    steps+=("wait" "${1}")

    case "${2}" in
      $'\x1f'*) _tui_add_keys "${2}" || return 1 ;;
      *) steps+=("send" "${2}"$'\r') ;;
    esac

    shift 2
  done

  if ! type -P python3 >/dev/null; then
    flunk "Running a script in a pseudo-terminal requires 'python3', which is not on 'PATH'. Install it, or allow it with 'mock_sandbox_allow' when the mock sandbox is enabled."
    return 1
  fi

  ##
  ## Runner.
  ##

  local timeout="${BATS_HELPERS_TUI_TIMEOUT:-60}"
  local report_file="${BATS_TEST_TMPDIR%/}/bats-helpers-tui.report"

  BATS_HELPERS_TUI_ANSWERS="${#prompts[@]}"

  rm -f "${report_file}"

  local script_path
  _tui_resolve_script_path

  run _tui_exec_pty "${script_path}" "${report_file}" "${timeout}" "${steps[@]}"

  if [ ! -f "${report_file}" ]; then
    flunk "Unable to run script '${SCRIPT_FILE}' in a pseudo-terminal: ${output-}."
    return 1
  fi

  ##
  ## Failure report.
  ##

  local -a report=()
  mapfile -t report <"${report_file}"

  local state="${report[0]}"
  local matched="${report[1]}"
  local answered="${report[2]}"
  local count="${#prompts[@]}"

  local title="Script did not finish within the deadline"
  local -a rows=("script" "${SCRIPT_FILE}")

  if [ "${state}" = "finished" ]; then
    [ "${answered}" -eq "${count}" ] && return 0

    title="Script exited before its prompt was answered"
    rows+=("prompt" "${prompts[answered]}" "answered" "${answered} of ${count}" "status" "${status-}")
  else
    if [ "${matched}" -lt "${count}" ]; then
      title="Prompt did not appear within the deadline"
      rows+=("prompt" "${prompts[matched]}" "matched" "${matched} of ${count}")
    fi

    rows+=("deadline" "${timeout} second(s)" "elapsed" "${report[3]} second(s)")
  fi

  format_error "${title}" "${rows[@]}" "output" "${output-}" | flunk
}

##
# Prints an answer for 'tui_run_pty' that presses keys rather than submits text.
#
# The keys are 'up', 'down', 'left', 'right', 'enter', 'tab', 'escape', 'space',
# 'backspace', 'delete', 'home', 'end', 'page-up', 'page-down', 'ctrl-a' to
# 'ctrl-z', and any single printable character. 'tui_run_pty' reports any
# other name.
#
# Arguments:
#   1+. keys: Keys to press, one per argument, in order.
#
# Outputs:
#   STDOUT: The answer.
##
tui_keys() {
  # A failure inside a command substitution does not reach the caller, so the
  # names are passed on and validated by the function that receives them.
  printf '\x1f%s' "$@"
}

##
# Validates what every run of a script requires.
#
# Globals:
#   SCRIPT_FILE: Path to the script to run.
#   BATS_HELPERS_TUI_TIMEOUT: Seconds the script is given to finish. Defaults
#     to 60.
#   BATS_TEST_TMPDIR: Per-test sandbox.
##
_tui_validate() {
  if [ -z "${SCRIPT_FILE-}" ]; then
    flunk "SCRIPT_FILE is not set."
    return 1
  fi

  if [ ! -e "${SCRIPT_FILE}" ]; then
    flunk "Script file '${SCRIPT_FILE}' does not exist."
    return 1
  fi

  if [ ! -f "${SCRIPT_FILE}" ]; then
    flunk "Script file '${SCRIPT_FILE}' is not a regular file."
    return 1
  fi

  local timeout="${BATS_HELPERS_TUI_TIMEOUT:-60}"

  if ! [[ ${timeout} =~ ^-?[0-9]+$ ]]; then
    flunk "Timeout '${timeout}' is not a whole number of seconds."
    return 1
  fi

  if [ "${timeout}" -le 0 ]; then
    flunk "Timeout must be greater than zero."
    return 1
  fi

  if [ -z "${BATS_TEST_TMPDIR-}" ]; then
    flunk "TUI sandbox cannot be resolved: 'BATS_TEST_TMPDIR' is not set."
    return 1
  fi
}

##
# Resolves the path that runs the script without a lookup on PATH.
#
# Globals:
#   SCRIPT_FILE: Path to the script to run.
#   script_path: Variable of the calling function that receives the path. A
#     command substitution would drop a newline at the end of it.
##
_tui_resolve_script_path() {
  # A bare './' would break an absolute path, and omitting it would look up a
  # relative one on PATH.
  case "${SCRIPT_FILE}" in
    /*) script_path="${SCRIPT_FILE}" ;;
    *) script_path="./${SCRIPT_FILE}" ;;
  esac
}

##
# Adds the keys of an answer to the steps of a run.
#
# Arguments:
#   1. answer: Answer built by 'tui_keys'.
#
# Globals:
#   steps: Array of the calling function that the keys are appended to.
##
_tui_add_keys() {
  local remaining="${1}"
  local key
  local sequence
  local code

  while [ -n "${remaining}" ]; do
    remaining="${remaining#$'\x1f'}"
    key="${remaining%%$'\x1f'*}"
    remaining="${remaining:${#key}}"

    case "${key}" in
      up) sequence=$'\e[A' ;;
      down) sequence=$'\e[B' ;;
      right) sequence=$'\e[C' ;;
      left) sequence=$'\e[D' ;;
      home) sequence=$'\e[H' ;;
      end) sequence=$'\e[F' ;;
      delete) sequence=$'\e[3~' ;;
      page-up) sequence=$'\e[5~' ;;
      page-down) sequence=$'\e[6~' ;;
      enter) sequence=$'\r' ;;
      tab) sequence=$'\t' ;;
      escape) sequence=$'\e' ;;
      space) sequence=' ' ;;
      backspace) sequence=$'\x7f' ;;
      ctrl-[a-z])
        # A control character is the lower 5 bits of its letter.
        printf -v code '%d' "'${key#ctrl-}"
        printf -v code '%03o' "$((code & 31))"
        printf -v sequence '%b' "\\0${code}"
        ;;
      ?) sequence="${key}" ;;
      *)
        flunk "Key '${key}' is not valid. Use a single character or a name that 'tui_keys' supports, such as 'down', 'enter' or 'ctrl-c'."
        return 1
        ;;
    esac

    steps+=("key" "${sequence}")
  done
}

##
# Runs a script in a pseudo-terminal, terminating it at a deadline.
#
# Arguments:
#   1. script_path: Script to run.
#   2. report_file: File the report of the run is written to. Left absent when
#      the pseudo-terminal could not be used.
#   3. timeout: Seconds the script is given to finish.
#   4+. kind value: Steps of the run, given as a kind and a value each: 'wait'
#       and a prompt, 'send' and the text to type, or 'key' and the bytes of a
#       key.
#
# Outputs:
#   STDOUT: Everything the script printed.
#
# Returns:
#   The exit status of the script.
##
_tui_exec_pty() {
  local script_path="${1}"
  local report_file="${2}"
  local timeout="${3}"
  shift 3

  # Python sets 'LC_CTYPE' in the C locale, so the original value is restored
  # for the script. Bash starts the script because it also runs one that has no
  # interpreter line.
  # shellcheck disable=SC2016 # The inner shell expands the variables.
  local launcher='export LC_CTYPE="${1}" TERM=xterm; [ -n "${1}" ] || unset LC_CTYPE; unset COLUMNS LINES; exec "${0}"'

  # Isolated mode keeps 'PYTHONPATH' and the current directory out of the
  # module lookup.
  python3 -I "${BASH_SOURCE[0]%/*}/tui.py" "${report_file}" "${timeout}" "$(($# / 2))" "$@" "${BASH}" -c "${launcher}" "${script_path}" "${LC_CTYPE-}" </dev/null 3>&-
}

##
# Runs a script with its answers on STDIN, terminating it at a deadline.
#
# The script runs in the background and a watchdog terminates it once the
# deadline has passed, because 'timeout' is absent on some of the platforms the
# library supports. Both background jobs redirect their own streams and close
# file descriptor 3, so neither can hold open the capture that 'run' reads from.
#
# Monitor mode gives the script a process group of its own, so that the deadline
# reaches whatever the script started rather than only the script itself. The
# group is signalled alongside the script rather than instead of it, so a shell
# that did not honour the request still leaves a bounded run.
#
# Arguments:
#   1. script_path: Script to run.
#   2. input_file: File holding the answers.
#   3. output_file: File the script's STDOUT and STDERR are written to.
#   4. expiry_file: File written with the elapsed seconds when the deadline
#      passes, and left absent when it does not.
#   5. timeout: Seconds the script is given to finish.
#
# Globals:
#   SECONDS: Bash's elapsed-time counter, read as the clock the deadline is
#     measured against.
#
# Outputs:
#   STDOUT: Everything the script printed, including what it printed before it
#     was terminated.
#
# Returns:
#   The exit status of the script.
##
_tui_exec() {
  local script_path="${1}"
  local input_file="${2}"
  local output_file="${3}"
  local expiry_file="${4}"
  local timeout="${5}"

  local start="${SECONDS}"

  set -m
  "${script_path}" <"${input_file}" >"${output_file}" 2>&1 3>&- &
  local script_pid="$!"
  set +m

  # The wait is broken into short sleeps so that killing the watchdog leaves at
  # most a fraction of a second of it behind.
  (
    while [ "$((SECONDS - start))" -lt "${timeout}" ]; do
      sleep 0.1
    done

    kill -0 "${script_pid}" 2>/dev/null || exit 0
    printf '%s\n' "$((SECONDS - start))" >"${expiry_file}"

    kill -TERM -- -"${script_pid}" 2>/dev/null || true
    kill -TERM "${script_pid}" 2>/dev/null || true

    # A script that traps the first signal is not given the choice twice.
    sleep 1
    kill -KILL -- -"${script_pid}" 2>/dev/null || true
    kill -KILL "${script_pid}" 2>/dev/null || true
  ) >/dev/null 2>&1 3>&- &
  local watchdog_pid="$!"

  local script_status=0
  wait "${script_pid}" || script_status="$?"

  kill -TERM "${watchdog_pid}" 2>/dev/null || true
  wait "${watchdog_pid}" 2>/dev/null || true

  cat "${output_file}"

  return "${script_status}"
}

##
## Assertions.
##

##
# Asserts that the script prompted in the given order, ignoring case.
#
# Arguments:
#   1+. prompts: Expected prompts, one per argument, in the order the script
#      printed them. Optional; no arguments asserts that no answer was
#      submitted.
##
tui_assert_prompts() {
  _tui_prompts_assert_match 0 "$@"
}

##
# Asserts that the script prompted in the given order, case-sensitively.
#
# Arguments:
#   1+. prompts: Expected prompts, one per argument, in the order the script
#      printed them. Optional; no arguments asserts that no answer was
#      submitted.
##
tui_assert_prompts_case() {
  _tui_prompts_assert_match 1 "$@"
}

##
# Asserts that the captured output holds the prompts in order.
#
# Each prompt is searched for in what is left of the output after the prompt
# before it matched, so a sequence that appears in another order is reported
# rather than passing. The number of prompts must match the number of answers
# the last run submitted, which is what catches an answer landing against the
# wrong prompt.
#
# Nothing in the output marks a prompt as one, so a script that echoes its
# answers back can satisfy a prompt with an answer holding the same text. Prompt
# text an answer cannot contain is what keeps the assertion honest.
#
# A sensitive match is a subset of an insensitive one and there is no negated
# form, so the failure note naming the case setting as decisive can only fire
# for a case-sensitive search: a prompt an insensitive search misses is absent
# under either setting.
#
# Arguments:
#   1. case_sensitive: '1' to match case-sensitively, '0' to ignore case.
#   2+. prompts: Expected prompts, in the order the script printed them.
#
# Globals:
#   BATS_HELPERS_TUI_ANSWERS: Number of answers of the last run.
#   output: Output captured by the last run.
##
_tui_prompts_assert_match() {
  if [ "$#" -lt 1 ]; then
    flunk "A case sensitivity flag is required."
    return 1
  fi

  local case_sensitive="${1}"
  shift

  if [ -z "${BATS_HELPERS_TUI_ANSWERS-}" ]; then
    flunk "No script has been run. Run 'tui_run' or 'tui_run_pty' first."
    return 1
  fi

  local count="$#"

  if [ "${count}" -ne "${BATS_HELPERS_TUI_ANSWERS}" ]; then
    format_error "Answer count does not match the prompt count" "answers" "${BATS_HELPERS_TUI_ANSWERS}" "prompts" "${count}" | flunk
    return 1
  fi

  local remaining="${output-}"
  local matched=0
  local prompt
  local haystack
  local needle
  local prefix

  for prompt in "$@"; do
    if [ -z "${prompt}" ]; then
      flunk "Prompt must not be empty."
      return 1
    fi

    haystack="${remaining}"
    needle="${prompt}"

    # Folding both sides is what makes the position of the match, rather than
    # only its presence, available for an insensitive comparison: prefix removal
    # does not honour 'nocasematch'.
    if [ "${case_sensitive}" != "1" ]; then
      haystack="${haystack,,}"
      needle="${needle,,}"
    fi

    # '%%' strips the longest matching suffix, leaving the text before the first
    # occurrence. The needle is quoted so that it is read literally.
    prefix="${haystack%%"${needle}"*}"

    if [ "${#prefix}" -eq "${#haystack}" ]; then
      # The setting that was in force is only worth naming when the other one
      # would have found the prompt.
      local opposite_case=$((1 - case_sensitive))
      local case_decided=0
      string_match "${remaining}" "${prompt}" "literal" "${opposite_case}" "anywhere" && case_decided=1

      local -a footer=()
      mapfile -t footer < <(_string_match_rows "literal" "${case_sensitive}" "${case_decided}")

      format_error "Prompt does not appear in the remaining output" \
        "prompt" "${prompt}" \
        "matched" "${matched} of ${count}" \
        "${footer[@]}" \
        "remaining output" "${remaining}" | flunk
      return 1
    fi

    remaining="${remaining:$((${#prefix} + ${#needle}))}"
    matched=$((matched + 1))
  done
}
