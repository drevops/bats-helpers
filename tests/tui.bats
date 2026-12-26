#!/usr/bin/env bats
#
# Tests for TUI helpers.
#
# shellcheck disable=SC2030,SC2031

load _test_helper

process_is_gone() {
  ! kill -0 "${1}" 2>/dev/null
}

@test "tui_run" {
  export SCRIPT_FILE="tests/fixtures/tui_script.sh"

  declare -a answers=(
    "custom answer1"
    "custom answer2"
  )
  tui_run "${answers[@]}"

  assert_output_contains "Static script output"
  assert_output_contains "custom answer1"
  assert_output_contains "custom answer2"
}

@test "tui_run with an empty answer" {
  export SCRIPT_FILE="tests/fixtures/tui_script.sh"

  declare -a answers=(
    ""
    "custom answer2"
  )
  tui_run "${answers[@]}"

  assert_output_contains "Static script output"
  assert_output_contains "default answer1"
  assert_output_contains "custom answer2"
}

@test "tui_run passes the answers verbatim" {
  export SCRIPT_FILE="tests/fixtures/tui_script.sh"

  declare -a answers=(
    "it's a quoted answer"
    "100% of %s answers"
  )
  tui_run "${answers[@]}"

  assert_output_contains "it's a quoted answer"
  assert_output_contains "100% of %s answers"
}

@test "tui_run does not decode backslash escapes in answers" {
  export SCRIPT_FILE="tests/fixtures/tui_script.sh"

  declare -a answers=(
    'literal\nnewline'
    'literal\ctruncate'
  )
  tui_run "${answers[@]}"

  assert_output_contains 'literal\nnewline'
  assert_output_contains 'literal\ctruncate'
}

@test "tui_run publishes the answer count" {
  export SCRIPT_FILE="tests/fixtures/tui_script.sh"

  tui_run "custom answer1" "custom answer2"

  assert_equal 2 "${BATS_HELPERS_TUI_ANSWERS}"
}

@test "tui_run with an absolute script path containing a space" {
  cp "${BATS_TEST_DIRNAME}/fixtures/tui_script.sh" "${BATS_TEST_TMPDIR}/tui script.sh"
  export SCRIPT_FILE="${BATS_TEST_TMPDIR}/tui script.sh"

  tui_run "custom answer1" "custom answer2"

  assert_output_contains "Static script output"
  assert_output_contains "custom answer1"
}

@test "tui_run with a relative script path containing a space" {
  cp "${BATS_TEST_DIRNAME}/fixtures/tui_script.sh" "${BATS_TEST_TMPDIR}/tui script.sh"
  export SCRIPT_FILE="tui script.sh"
  pushd "${BATS_TEST_TMPDIR}"

  tui_run "custom answer1" "custom answer2"

  assert_output_contains "Static script output"
  assert_output_contains "custom answer1"

  popd
}

@test "tui_run without SCRIPT_FILE" {
  unset SCRIPT_FILE

  declare -a answers=(
    ""
    "custom answer2"
  )
  run tui_run "${answers[@]}"
  assert_failure
  assert_output_contains "SCRIPT_FILE is not set."
}

@test "tui_run without SCRIPT_FILE and the caller recovers" {
  unset SCRIPT_FILE

  declare -a answers=(
    ""
    "custom answer2"
  )

  recovered=0
  tui_run "${answers[@]}" 2>/dev/null || recovered=1

  assert_equal 1 "${recovered}"
}

@test "tui_run with a missing script file" {
  export SCRIPT_FILE="tests/fixtures/tui_script_nonexisting.sh"

  declare -a answers=(
    ""
    "custom answer2"
  )
  run tui_run "${answers[@]}"
  assert_failure
  assert_output_contains "Script file 'tests/fixtures/tui_script_nonexisting.sh' does not exist."
}

@test "tui_run with a missing script file and the caller recovers" {
  export SCRIPT_FILE="tests/fixtures/tui_script_nonexisting.sh"

  declare -a answers=(
    ""
    "custom answer2"
  )

  recovered=0
  tui_run "${answers[@]}" 2>/dev/null || recovered=1

  assert_equal 1 "${recovered}"
}

@test "tui_run with a script that is not a regular file" {
  export SCRIPT_FILE="tests/fixtures"

  declare -a answers=(
    ""
    "custom answer2"
  )
  run tui_run "${answers[@]}"
  assert_failure
  assert_output_contains "Script file 'tests/fixtures' is not a regular file."
}

@test "tui_run when the sandbox cannot be resolved" {
  export SCRIPT_FILE="tests/fixtures/tui_script.sh"
  sandbox="${BATS_TEST_TMPDIR}"
  BATS_TEST_TMPDIR=""

  run tui_run "custom answer1" "custom answer2"

  BATS_TEST_TMPDIR="${sandbox}"

  assert_failure
  assert_output_contains "TUI sandbox cannot be resolved: 'BATS_TEST_TMPDIR' is not set."
}

##
## Deadline.
##

@test "tui_run with a script that prompts more times than it has answers" {
  export SCRIPT_FILE="tests/fixtures/tui_script_prompts.sh"
  export BATS_HELPERS_TUI_TIMEOUT=2

  run tui_run "one"

  assert_failure
  assert_output_contains "Script did not finish within the deadline"
  assert_output_contains "tests/fixtures/tui_script_prompts.sh"
  assert_output_contains "elapsed"
  assert_output_matches_format "%d second(s)"
  assert_output_contains "Static script output"
  assert_output_contains "Answer2 [default answer2]:"
}

@test "tui_run ends the processes the script started at the deadline" {
  export SCRIPT_FILE="tests/fixtures/tui_script_worker.sh"
  export WORKER_PID_FILE="${BATS_TEST_TMPDIR}/worker.pid"
  export BATS_HELPERS_TUI_TIMEOUT=2

  run tui_run "one"
  assert_failure

  worker_pid="$(cat "${WORKER_PID_FILE}")"
  retry_run 20 0.1 process_is_gone "${worker_pid}"
}

@test "tui_run ends a process that ignores the first signal at the deadline" {
  # shellcheck disable=SC2016 # The script expands the variables.
  printf '%s\n' '#!/usr/bin/env bash' '(trap "" TERM; while true; do sleep 0.1; done) &' 'echo "$!" >"${WORKER_PID_FILE}"' 'while true; do sleep 0.1; done' >"${BATS_TEST_TMPDIR}/parent.sh"
  chmod +x "${BATS_TEST_TMPDIR}/parent.sh"
  export SCRIPT_FILE="${BATS_TEST_TMPDIR}/parent.sh"
  export WORKER_PID_FILE="${BATS_TEST_TMPDIR}/worker.pid"
  # A deadline of 1 second can pass at once, because the clock counts whole
  # seconds.
  export BATS_HELPERS_TUI_TIMEOUT=2

  run tui_run
  assert_failure
  assert_output_contains "Script did not finish within the deadline"

  worker_pid="$(cat "${WORKER_PID_FILE}")"
  retry_run 20 0.1 process_is_gone "${worker_pid}"
}

@test "tui_run with a configured deadline" {
  export SCRIPT_FILE="tests/fixtures/tui_script_prompts.sh"
  export BATS_HELPERS_TUI_TIMEOUT=30

  tui_run "one" "two"

  assert_output_contains "one"
  assert_output_contains "two"
}

@test "tui_run with a fractional deadline" {
  export SCRIPT_FILE="tests/fixtures/tui_script.sh"
  export BATS_HELPERS_TUI_TIMEOUT="1.5"

  run tui_run "custom answer1" "custom answer2"

  assert_failure
  assert_output_contains "Timeout '1.5' is not a whole number of seconds."
}

@test "tui_run with a deadline of zero or less" {
  export SCRIPT_FILE="tests/fixtures/tui_script.sh"

  export BATS_HELPERS_TUI_TIMEOUT=0
  run tui_run "custom answer1" "custom answer2"
  assert_failure
  assert_output_contains "Timeout must be greater than zero."

  export BATS_HELPERS_TUI_TIMEOUT=-1
  run tui_run "custom answer1" "custom answer2"
  assert_failure
  assert_output_contains "Timeout must be greater than zero."
}

@test "tui_run does not write through a symlink that an earlier script left" {
  echo "kept" >"${BATS_TEST_TMPDIR}/outside"
  # shellcheck disable=SC2016 # The script expands the variable.
  printf '#!/usr/bin/env bash\nfor name in in out; do ln -sf "%s" "%s.${name}"; done\n' "${BATS_TEST_TMPDIR}/outside" "${BATS_TEST_TMPDIR}/bats-helpers-tui" >"${BATS_TEST_TMPDIR}/script"
  chmod +x "${BATS_TEST_TMPDIR}/script"
  export SCRIPT_FILE="${BATS_TEST_TMPDIR}/script"

  tui_run
  assert_symlink_exists "${BATS_TEST_TMPDIR}/bats-helpers-tui.in"

  export SCRIPT_FILE="tests/fixtures/tui_script.sh"
  tui_run "custom answer1" "custom answer2"

  assert_output_contains "custom answer1"
  assert_equal "kept" "$(cat "${BATS_TEST_TMPDIR}/outside")"
}

@test "tui_run does not write the deadline through a symlink" {
  echo "kept" >"${BATS_TEST_TMPDIR}/outside"
  printf '#!/usr/bin/env bash\nln -s "%s" "%s.expiry"\nexec sleep 60\n' "${BATS_TEST_TMPDIR}/outside" "${BATS_TEST_TMPDIR}/bats-helpers-tui" >"${BATS_TEST_TMPDIR}/script"
  chmod +x "${BATS_TEST_TMPDIR}/script"
  export SCRIPT_FILE="${BATS_TEST_TMPDIR}/script"
  export BATS_HELPERS_TUI_TIMEOUT=1

  # shellcheck disable=SC2329
  tui_run_unwrapped() {
    tui_run
  }
  run tui_run_unwrapped

  assert_failure
  assert_output_contains "Script did not finish within the deadline"
  assert_equal "kept" "$(cat "${BATS_TEST_TMPDIR}/outside")"
}

@test "tui_run when its files cannot be created" {
  export SCRIPT_FILE="tests/fixtures/tui_script.sh"
  mkdir "${BATS_TEST_TMPDIR}/bats-helpers-tui.in"

  run tui_run
  assert_failure
  assert_output_contains "The input and output files of the script cannot be created in"
}

##
## Prompt assertions.
##

@test "tui_assert_prompts" {
  export SCRIPT_FILE="tests/fixtures/tui_script_prompts.sh"

  tui_run "one" "two"
  tui_assert_prompts "Answer1" "Answer2"

  tui_run "one" "two"
  tui_assert_prompts "ANSWER1" "ANSWER2"

  tui_run "one" "two"
  run tui_assert_prompts "Answer1" "Answer3"
  assert_failure
  assert_output_contains "Prompt does not appear in the remaining output"
  assert_output_contains "Answer3"
  assert_output_contains "1 of 2"
  assert_output_contains 'match mode (1 line):
literal'
  assert_output_contains 'case (1 line):
insensitive'
  assert_output_not_contains "note"

  tui_run "one" "two"
  run tui_assert_prompts "Answer2" "Answer1"
  assert_failure
  assert_output_contains "Prompt does not appear in the remaining output"
  assert_output_contains "1 of 2"
}

@test "tui_assert_prompts_case" {
  export SCRIPT_FILE="tests/fixtures/tui_script_prompts.sh"

  tui_run "one" "two"
  tui_assert_prompts_case "Answer1" "Answer2"

  tui_run "one" "two"
  run tui_assert_prompts_case "ANSWER1" "ANSWER2"
  assert_failure
  assert_output_contains "Prompt does not appear in the remaining output"
  assert_output_contains "ANSWER1"
  assert_output_contains "0 of 2"
  assert_output_contains 'case (1 line):
sensitive'
  assert_output_contains "it matches without the '_case' suffix"
}

@test "tui_assert_prompts with a mismatched answer count" {
  export SCRIPT_FILE="tests/fixtures/tui_script_prompts.sh"

  tui_run "one" "two"
  run tui_assert_prompts "Answer1"
  assert_failure
  assert_output_contains "Answer count does not match the prompt count"
  assert_output_contains "answers : 2"
  assert_output_contains "prompts : 1"

  tui_run "one" "two"
  run tui_assert_prompts "Answer1" "Answer2" "Answer3"
  assert_failure
  assert_output_contains "Answer count does not match the prompt count"
  assert_output_contains "answers : 2"
  assert_output_contains "prompts : 3"
}

@test "tui_run with a script that prompts for nothing" {
  export SCRIPT_FILE="tests/fixtures/tui_script_silent.sh"

  tui_run
  assert_output_contains "Static script output"
  tui_assert_prompts

  tui_run
  run tui_assert_prompts "Answer1"
  assert_failure
  assert_output_contains "Answer count does not match the prompt count"
  assert_output_contains "answers : 0"
  assert_output_contains "prompts : 1"
}

@test "tui_assert_prompts before a script has run" {
  unset BATS_HELPERS_TUI_ANSWERS

  run tui_assert_prompts "Answer1"

  assert_failure
  assert_output_contains "No script has been run. Run 'tui_run' or 'tui_run_pty' first."
}

@test "tui_assert_prompts with an empty prompt" {
  export SCRIPT_FILE="tests/fixtures/tui_script_prompts.sh"

  tui_run "one" "two"

  run tui_assert_prompts "Answer1" ""

  assert_failure
  assert_output_contains "Prompt must not be empty."
}

@test "_tui_prompts_assert_match" {
  export SCRIPT_FILE="tests/fixtures/tui_script_prompts.sh"

  tui_run "one" "two"
  _tui_prompts_assert_match 0 "Answer1" "Answer2"

  run _tui_prompts_assert_match
  assert_failure
  assert_output_contains "A case sensitivity flag is required."
}

##
## Pseudo-terminal.
##

# Python has no pseudo-terminal support on Windows.
skip_without_pty() {
  # LCOV_EXCL_START
  case "$(uname)" in
    MINGW* | MSYS* | CYGWIN*) skip "Pseudo-terminals are not available on this platform." ;;
  esac
  # LCOV_EXCL_STOP
}

@test "tui_run_pty" {
  skip_without_pty
  export SCRIPT_FILE="tests/fixtures/tui_script.sh"

  tui_run_pty "Answer1" "custom answer1" "answer2" ""

  assert_success
  assert_output_contains_case "Answer1 [default answer1]: custom answer1"
  assert_output_contains_case "Answer2 [default answer2]: "
  assert_equal "custom answer1" "${lines[-2]}"
  assert_equal "default answer2" "${lines[-1]}"
  assert_equal 2 "${BATS_HELPERS_TUI_ANSWERS}"

  tui_assert_prompts "answer1" "answer2"
  tui_assert_prompts_case "Answer1" "Answer2"

  run tui_assert_prompts_case "answer1 [" "answer2 ["
  assert_failure
}

@test "tui_run_pty passes the answers verbatim" {
  skip_without_pty
  export SCRIPT_FILE="tests/fixtures/tui_script.sh"

  tui_run_pty "Answer1" "it's 100% of %s" "Answer2" 'literal\nnewline'

  assert_equal "it's 100% of %s" "${lines[-2]}"
  assert_equal 'literal\nnewline' "${lines[-1]}"
}

@test "tui_run_pty provides a terminal of a fixed size" {
  skip_without_pty
  export SCRIPT_FILE="tests/fixtures/tui_script_terminal.sh"
  export COLUMNS=33 LINES=11 TERM=dumb
  unset LC_ALL LC_CTYPE LANG

  tui_run_pty

  assert_success
  assert_output 'terminal: 0
terminal: 1
terminal: 2
size: 24 80
variables: xterm unset unset unset
arguments: 0
controlling terminal'
  tui_assert_prompts

  export LC_CTYPE=C
  tui_run_pty
  assert_output_contains_case "variables: xterm unset unset C"
}

@test "tui_run_pty publishes the exit status" {
  skip_without_pty
  export SCRIPT_FILE="tests/fixtures/tui_script_terminal.sh"
  export TERMINAL_STATUS=7

  tui_run_pty

  assert_equal 7 "${status}"
}

@test "tui_run_pty publishes the status of a script ended by a signal" {
  skip_without_pty
  printf '%s\n' '#!/usr/bin/env bash' 'kill -TERM "$$"' >"${BATS_TEST_TMPDIR}/signalled script.sh"
  chmod +x "${BATS_TEST_TMPDIR}/signalled script.sh"
  export SCRIPT_FILE="${BATS_TEST_TMPDIR}/signalled script.sh"

  tui_run_pty

  assert_equal 143 "${status}"
}

@test "tui_run_pty keeps all of a long output" {
  skip_without_pty
  # shellcheck disable=SC2016 # The script expands the variables.
  printf '%s\n' '#!/usr/bin/env bash' 'for ((i = 1; i <= 20000; i++)); do echo "row ${i}"; done' >"${BATS_TEST_TMPDIR}/long.sh"
  chmod +x "${BATS_TEST_TMPDIR}/long.sh"
  export SCRIPT_FILE="${BATS_TEST_TMPDIR}/long.sh"

  tui_run_pty

  assert_equal 20000 "${#lines[@]}"
  assert_equal "row 20000" "${lines[19999]}"
}

@test "tui_run_pty drives a menu with keys" {
  skip_without_pty
  export SCRIPT_FILE="tests/fixtures/tui_script_menu.sh"

  tui_run_pty "> First" "$(tui_keys down)" "> Second" "$(tui_keys down)" "> Third" "$(tui_keys up)" "> Second" "$(tui_keys enter)"
  assert_success
  assert_output_contains_case "Selected Second"

  tui_run_pty "Pick an item" "$(tui_keys down down enter)"
  assert_success
  assert_output_contains_case "Selected Third"
}

@test "tui_run_pty triggers the trap of the script with Ctrl-C" {
  skip_without_pty
  export SCRIPT_FILE="tests/fixtures/tui_script_menu.sh"

  tui_run_pty "> First" "$(tui_keys down)" "> Second" "$(tui_keys ctrl-c)"

  assert_equal 3 "${status}"
  assert_output_contains "Interrupted at Second"
}

@test "tui_run_pty sends the bytes of every key" {
  skip_without_pty
  export SCRIPT_FILE="tests/fixtures/tui_script_keys.sh"

  export KEYS_COUNT=18
  tui_run_pty "Press keys" "$(tui_keys up down right left home end)"
  assert_output_contains_case "bytes: 1b5b411b5b421b5b431b5b441b5b481b5b46"

  export KEYS_COUNT=22
  tui_run_pty "Press keys" "$(tui_keys delete page-up page-down enter tab escape space backspace ctrl-a ctrl-j ctrl-z y '*')"
  assert_output_contains_case "bytes: 1b5b337e1b5b357e1b5b367e0d091b207f010a1a792a"
}

@test "tui_run_pty sends cursor keys in the form the script asked for" {
  skip_without_pty
  export SCRIPT_FILE="tests/fixtures/tui_script_keys.sh"
  export KEYS_COUNT=6

  export KEYS_MODE='\033[?1h'
  tui_run_pty "Press keys" "$(tui_keys up home)"
  assert_output_contains "bytes: 1b4f411b4f48"

  # Text is typed as it is.
  tui_run_pty "Press keys" $'\e[Aab'
  assert_output_contains "bytes: 1b5b4161620d"

  export KEYS_MODE='\033[?1h\033[?1l'
  tui_run_pty "Press keys" "$(tui_keys up home)"
  assert_output_contains "bytes: 1b5b411b5b48"
}

@test "tui_run_pty with an unknown key" {
  export SCRIPT_FILE="tests/fixtures/tui_script_menu.sh"

  run tui_run_pty "> First" "$(tui_keys down entr)"
  assert_failure
  assert_output_contains "Key 'entr' is not valid."

  run tui_run_pty "> First" "$(tui_keys)"
  assert_failure
  assert_output_contains "Key '' is not valid."
}

@test "tui_run_pty with a prompt that does not appear" {
  skip_without_pty
  export SCRIPT_FILE="tests/fixtures/tui_script.sh"
  export BATS_HELPERS_TUI_TIMEOUT=2

  run tui_run_pty "Answer1" "one" "Answer3" "three"

  assert_failure
  assert_output_contains "Prompt did not appear within the deadline"
  assert_output_contains "Answer3"
  assert_output_contains "1 of 2"
  assert_output_matches_format "%d second(s)"
  assert_output_contains "Static script output"
  assert_output_contains "Answer2 [default answer2]:"
}

@test "tui_run_pty with a script that prompts more times than it has answers" {
  skip_without_pty
  export SCRIPT_FILE="tests/fixtures/tui_script.sh"
  export BATS_HELPERS_TUI_TIMEOUT=2

  run tui_run_pty "Answer1" "one"

  assert_failure
  assert_output_contains "Script did not finish within the deadline"
  assert_output_contains "Answer2 [default answer2]:"
}

@test "tui_run_pty with a script that exits before its prompt" {
  skip_without_pty
  export SCRIPT_FILE="tests/fixtures/tui_script_terminal.sh"
  export TERMINAL_STATUS=7

  # The deadline is longer than the test may take, so waiting for it shows.
  local start="${SECONDS}"
  run tui_run_pty "Answer1" "one"

  assert_failure
  assert_output_contains "Script exited before its prompt was answered"
  assert_output_contains "0 of 1"
  assert_output_contains 'status (1 line):
7'
  assert_output_contains "size: 24 80"
  [ "$((SECONDS - start))" -lt 30 ]
}

@test "tui_run_pty with a script that exits without reading its answer" {
  skip_without_pty
  printf '%s\n' '#!/usr/bin/env bash' 'printf "Name: Email: "' >"${BATS_TEST_TMPDIR}/unread.sh"
  chmod +x "${BATS_TEST_TMPDIR}/unread.sh"
  export SCRIPT_FILE="${BATS_TEST_TMPDIR}/unread.sh"

  run tui_run_pty "Name:" "Alice" "Email:" "alice"

  assert_failure
  assert_output_contains "Script exited before its prompt was answered"
  assert_output_contains "prompt   : Name:"
  assert_output_contains "0 of 2"
}

@test "tui_run_pty with a script that exits without reading all of its answer" {
  skip_without_pty
  printf '%s\n' '#!/usr/bin/env bash' 'stty raw' 'printf "Name:"' 'sleep 1' >"${BATS_TEST_TMPDIR}/partial.sh"
  chmod +x "${BATS_TEST_TMPDIR}/partial.sh"
  export SCRIPT_FILE="${BATS_TEST_TMPDIR}/partial.sh"

  # The answer is longer than the input buffer of a terminal.
  local answer
  printf -v answer '%100000s' ''

  run tui_run_pty "Name:" "${answer}"

  assert_failure
  assert_output_contains "Script exited before its prompt was answered"
  assert_output_contains "0 of 1"
}

@test "The runners keep a newline at the end of the script path" {
  skip_without_pty
  export SCRIPT_FILE="${BATS_TEST_TMPDIR}/script"$'\n'
  cp "${BATS_TEST_DIRNAME}/fixtures/tui_script_silent.sh" "${SCRIPT_FILE}"

  tui_run
  assert_success

  tui_run_pty
  assert_success
}

@test "tui_run_pty ends the processes the script started at the deadline" {
  skip_without_pty
  export SCRIPT_FILE="tests/fixtures/tui_script_worker.sh"
  export WORKER_PID_FILE="${BATS_TEST_TMPDIR}/worker.pid"
  export BATS_HELPERS_TUI_TIMEOUT=2

  run tui_run_pty
  assert_failure
  assert_output_contains "Script did not finish within the deadline"

  worker_pid="$(cat "${WORKER_PID_FILE}")"
  retry_run 20 0.1 process_is_gone "${worker_pid}"
}

@test "tui_run_pty ends a script that ignores the first signal" {
  skip_without_pty
  # shellcheck disable=SC2016 # The script expands the variables.
  printf '%s\n' '#!/usr/bin/env bash' 'trap "" TERM HUP' 'echo "$$" >"${WORKER_PID_FILE}"' 'while true; do sleep 0.1; done' >"${BATS_TEST_TMPDIR}/stubborn.sh"
  chmod +x "${BATS_TEST_TMPDIR}/stubborn.sh"
  export SCRIPT_FILE="${BATS_TEST_TMPDIR}/stubborn.sh"
  export WORKER_PID_FILE="${BATS_TEST_TMPDIR}/worker.pid"
  export BATS_HELPERS_TUI_TIMEOUT=1

  run tui_run_pty
  assert_failure

  worker_pid="$(cat "${WORKER_PID_FILE}")"
  retry_run 20 0.1 process_is_gone "${worker_pid}"
}

@test "tui_run_pty does not write the report through a symlink" {
  skip_without_pty

  echo "kept" >"${BATS_TEST_TMPDIR}/outside"
  printf '#!/usr/bin/env bash\nln -s "%s" "%s"\necho done\n' "${BATS_TEST_TMPDIR}/outside" "${BATS_TEST_TMPDIR}/bats-helpers-tui.report" >"${BATS_TEST_TMPDIR}/script"
  chmod +x "${BATS_TEST_TMPDIR}/script"
  export SCRIPT_FILE="${BATS_TEST_TMPDIR}/script"

  tui_run_pty

  assert_output "done"
  assert_equal "kept" "$(cat "${BATS_TEST_TMPDIR}/outside")"
  assert_symlink_not_exists "${BATS_TEST_TMPDIR}/bats-helpers-tui.report"
}

@test "tui_run_pty with a report that is not valid" {
  export SCRIPT_FILE="tests/fixtures/tui_script.sh"

  # The runner only checks that 'python3' exists, because the run is replaced.
  mock_command "python3" >/dev/null

  # shellcheck disable=SC2329
  _tui_exec_pty() { printf '%s\n' "${report_lines[@]}" >"${2}"; }

  test_report() {
    local -a report_lines=("$@")

    run tui_run_pty "Answer1" "one"
    assert_failure
    assert_output_contains "The report of script 'tests/fixtures/tui_script.sh' in a pseudo-terminal is not valid."
  }

  test_report "finished"
  test_report "finished" "0" "word" "0"
  test_report "finished" "0" "count[0]" "0"
  test_report "expired" "count[0]" "0" "0"
  test_report "expired" "-1" "0" "0"
  test_report "expired" "0" "0" ""
}

@test "tui_run_pty with invalid arguments" {
  export SCRIPT_FILE="tests/fixtures/tui_script.sh"

  run tui_run_pty "Answer1"
  assert_failure
  assert_output_contains "Every prompt requires an answer."

  run tui_run_pty "" "one"
  assert_failure
  assert_output_contains "Prompt must not be empty."

  export BATS_HELPERS_TUI_TIMEOUT=0
  run tui_run_pty
  assert_failure
  assert_output_contains "Timeout must be greater than zero."

  unset SCRIPT_FILE
  run tui_run_pty
  assert_failure
  assert_output_contains "SCRIPT_FILE is not set."
}

@test "tui_run_pty without python3" {
  export SCRIPT_FILE="tests/fixtures/tui_script.sh"
  mock_sandbox_enable

  run tui_run_pty "Answer1" "one"

  assert_failure
  assert_output_contains "Running a script in a pseudo-terminal requires 'python3', which is not on 'PATH'."
}

@test "tui_run_pty when python3 cannot open a pseudo-terminal" {
  export SCRIPT_FILE="tests/fixtures/tui_script.sh"
  local mock_python
  mock_python="$(mock_command "python3")"
  mock_set_output "${mock_python}" "No module named 'termios'"
  mock_set_status "${mock_python}" 1

  run tui_run_pty "Answer1" "one"

  assert_failure
  assert_output_contains "Unable to run script 'tests/fixtures/tui_script.sh' in a pseudo-terminal: No module named 'termios'."
}

@test "The runners keep each conditional on 1 trace line" {
  export SCRIPT_FILE="tests/fixtures/tui_script.sh"
  local trace="${BATS_TEST_TMPDIR}/trace.log"

  # The runner only checks that 'python3' exists, because the run is replaced.
  mock_command "python3" >/dev/null

  # shellcheck disable=SC2329
  _tui_exec_pty() { printf '%s\n' "finished" "1" "1" "0" >"${2}"; }

  BATS_HELPERS_TUI_TIMEOUT=$'1\n2' trace_run "${trace}" tui_run "one" 2>/dev/null
  trace_run "${trace}" tui_run_pty $'first\nsecond' $'one\ntwo'

  assert_trace_single_line "${trace}" '+ _tui_validate'
  assert_trace_single_line "${trace}" '+ _tui_exec_pty '
}
