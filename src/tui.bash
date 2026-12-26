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
# A script that is still running at the deadline, such as one that keeps asking
# after its last answer, is terminated and reported with everything it printed.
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
    input="${input}${answer}"$'\n'
  done

  BATS_HELPERS_TUI_ANSWERS="${#answers[@]}"

  local script_path
  _tui_resolve_script_path

  local input_file="${dir%/}/bats-helpers-tui.in"
  local output_file="${dir%/}/bats-helpers-tui.out"
  local expiry_file="${dir%/}/bats-helpers-tui.expiry"

  # A script that ran earlier in the test can leave a symlink at these paths.
  rm -f "${input_file}" "${output_file}" "${expiry_file}"

  # Written with '%s' rather than '%b' so that an apostrophe, a '%' directive, a
  # backslash escape or a space reaches the script literally.
  if ! (umask 077 && set -C && printf '%s' "${input}" >"${input_file}" && : >"${output_file}"); then
    flunk "The input and output files of the script cannot be created in '${dir}'."
    return 1
  fi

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

  local state="${report[0]-}"
  local matched="${report[1]-}"
  local answered="${report[2]-}"
  local elapsed="${report[3]-}"
  local count="${#prompts[@]}"

  # Bash evaluates an array subscript as an expression, so the counts must hold
  # digits only.
  if ! [[ "${matched} ${answered} ${elapsed}" =~ ^[0-9]+\ [0-9]+\ [0-9]+$ ]]; then
    flunk "The report of script '${SCRIPT_FILE}' in a pseudo-terminal is not valid."
    return 1
  fi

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

    rows+=("deadline" "${timeout} second(s)" "elapsed" "${elapsed} second(s)")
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

  case "${timeout#-}" in
    '' | *[!0-9]*)
      flunk "Timeout '${timeout}' is not a whole number of seconds."
      return 1
      ;;
  esac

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
# Monitor mode gives the script a process group of its own, so the deadline also
# ends the processes the script started. The script is signalled as well as the
# group, because a shell may not honour monitor mode.
#
# Arguments:
#   1. script_path: Script to run.
#   2. input_file: File holding the answers.
#   3. output_file: File the script's STDOUT and STDERR are appended to.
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
  "${script_path}" <"${input_file}" >>"${output_file}" 2>&1 3>&- &
  local script_pid="$!"
  set +m

  # Killing the watchdog leaves its current 'sleep' running, so each one is
  # short.
  (
    while [ "$((SECONDS - start))" -lt "${timeout}" ]; do
      sleep 0.1
    done

    kill -0 "${script_pid}" 2>/dev/null || exit 0

    # The script can create a file or a symlink at this path.
    rm -rf "${expiry_file}"
    set -C
    printf '%s\n' "$((SECONDS - start))" >"${expiry_file}"

    kill -TERM -- -"${script_pid}" 2>/dev/null || true
    kill -TERM "${script_pid}" 2>/dev/null || true

    # A script can trap SIGTERM but not SIGKILL.
    sleep 1
    kill -KILL -- -"${script_pid}" 2>/dev/null || true
    kill -KILL "${script_pid}" 2>/dev/null || true
  ) >/dev/null 2>&1 3>&- &
  local watchdog_pid="$!"

  local script_status=0
  wait "${script_pid}" || script_status="$?"

  kill -TERM "${watchdog_pid}" 2>/dev/null || true
  wait "${watchdog_pid}" 2>/dev/null || true

  # A script that ends on SIGTERM can leave a process that ignores it.
  if [ -f "${expiry_file}" ]; then
    _tui_end_group "${script_pid}"
  fi

  cat "${output_file}"

  return "${script_status}"
}

##
# Ends a process group that has received SIGTERM.
#
# The processes have 1 second to exit before they receive SIGKILL.
#
# Arguments:
#   1. group: Process group ID.
##
_tui_end_group() {
  local group="${1}"
  local i

  for ((i = 0; i < 10; i++)); do
    kill -0 -- -"${group}" 2>/dev/null || return 0
    sleep 0.1
  done

  kill -KILL -- -"${group}" 2>/dev/null || true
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
# Each prompt is searched for in the output that follows the previous match, so
# prompts in another order fail the assertion. The number of prompts must match
# the number of answers the last run submitted, so an answer given to the wrong
# prompt is detected.
#
# The output does not mark prompts, so a script that echoes its answers can
# satisfy a prompt with an answer that holds the same text. Use prompt text that
# no answer contains.
#
# A prompt that an insensitive search misses is absent under either setting, so
# only a case-sensitive search can report the case setting as decisive.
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

    # Prefix removal gives the position of the match but does not honour
    # 'nocasematch', so both sides are folded.
    if [ "${case_sensitive}" != "1" ]; then
      haystack="${haystack,,}"
      needle="${needle,,}"
    fi

    # '%%' strips the longest matching suffix, leaving the text before the first
    # occurrence. The needle is quoted so that it is read literally.
    prefix="${haystack%%"${needle}"*}"

    if [ "${#prefix}" -eq "${#haystack}" ]; then
      # The case setting is reported only when the opposite one would find the
      # prompt.
      local opposite_case=$((1 - case_sensitive))
      local opposite_outcome=""
      string_match "${remaining}" "${prompt}" "literal" "${opposite_case}" "anywhere" && opposite_outcome="matches"

      local -a footer=()
      mapfile -t footer < <(_string_match_rows "literal" "${case_sensitive}" "${opposite_outcome}")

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
