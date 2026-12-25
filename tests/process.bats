#!/usr/bin/env bats
#
# Tests for background processes.
#
# shellcheck disable=SC2016,SC2030,SC2031

load _test_helper

##
# Runs one test of the teardown fixture in a nested BATS process.
#
# Arguments:
#   1. name: Name of the fixture test to run.
#
# Globals:
#   PROCESS_FIXTURE_DIR: Set to the directory the fixture writes its PID to.
##
process_fixture_run() {
  export PROCESS_FIXTURE_DIR="${BATS_TEST_TMPDIR}/fixture"
  mkdir -p "${PROCESS_FIXTURE_DIR}"

  run "${BATS_ROOT}/bin/bats" --tap --filter "^${1}\$" "${BATS_TEST_DIRNAME}/fixtures/process_teardown.bats"
}

##
# Asserts that no process has the PID held in a file.
#
# Arguments:
#   1. file: File holding the PID.
##
assert_pid_not_running() {
  local pid
  pid="$(cat "${1}")"

  assert_not_empty "${pid}"

  if kill -0 "${pid}" 2>/dev/null; then
    flunk "Process '${pid}' is still running."
  fi
}

@test "process_start" {
  process_start job echo "one" "two words" ""

  process_wait_matches job "one two words"
  retry_run 50 0.1 process_status job

  run process_status job
  assert_success
  assert_output 0

  run process_start job
  assert_failure
  assert_output_contains "A process name and a command are required."
}

@test "process_start returns while the command is running" {
  process_start server sleep 60

  run process_status server
  assert_failure
  assert_output_contains "-- Process is running, but should have exited --"
  assert_output_contains "process : server"
}

@test "process_start with a function" {
  # shellcheck disable=SC2329
  greet() {
    false
    echo "Hello ${1}"
    return 4
  }

  process_start job greet "world"
  process_wait_matches job "Hello world"
  retry_run 50 0.1 process_status job

  assert_equal 4 "$(process_status job)"
}

@test "process_start gives the command an empty STDIN" {
  process_start job bash -c 'cat; echo done'

  process_wait_matches job "^done$"
}

@test "process_start from a subshell" {
  run process_start server bash -c 'echo ready; exec sleep 60'
  assert_success

  process_wait_matches server "ready"
  process_stop server

  assert_equal 143 "$(process_status server)"
}

@test "process_start keeps the umask of the command" {
  skip_without_modes

  umask 022
  process_start job touch "${BATS_TEST_TMPDIR}/created"
  retry_run 50 0.1 process_status job

  assert_file_mode "${BATS_TEST_TMPDIR}/created" 644
  assert_file_mode "${BATS_TEST_TMPDIR}/bats-helpers-process/job" 700
}

@test "process_start with a name in use" {
  process_start server sleep 60

  run process_start server echo "second"
  assert_failure
  assert_output_contains "Process 'server' is already running."

  process_stop server
  process_start server echo "second"
  process_wait_matches server "second"
}

@test "process_start with invalid arguments" {
  local name

  run process_start "" true
  assert_failure
  assert_output_contains "A process name and a command are required."

  run process_start job ""
  assert_failure
  assert_output_contains "A process name and a command are required."

  for name in "../job" "." ".." "a/b" "a b" $'a\nb'; do
    run process_start "${name}" true
    assert_failure
    assert_output_contains "is invalid. Use letters, digits"
  done

  run process_start job bats_helpers_no_such_command
  assert_failure
  assert_output_contains "Command 'bats_helpers_no_such_command' is not a valid command."

  assert_file_not_exists "$(cleanup_registry_path)"
}

@test "process_start without a sandbox" {
  local original="${BATS_TEST_TMPDIR}"

  BATS_TEST_TMPDIR=""
  run process_start job true
  BATS_TEST_TMPDIR="${original}"

  assert_failure
  assert_output_contains "'BATS_TEST_TMPDIR' is not set."
}

@test "process_start when the directory cannot be created" {
  touch "${BATS_TEST_TMPDIR}/bats-helpers-process"

  run process_start job true
  assert_failure
  assert_output_contains "cannot be created."
}

@test "process_start rejects a directory that is a symlink" {
  mkdir "${BATS_TEST_TMPDIR}/planted"
  touch "${BATS_TEST_TMPDIR}/planted/job"
  ln -s "${BATS_TEST_TMPDIR}/planted" "${BATS_TEST_TMPDIR}/bats-helpers-process"

  run process_start job true
  assert_failure
  assert_output_contains "is a symlink or belongs to another user."
  assert_file_exists "${BATS_TEST_TMPDIR}/planted/job"
}

@test "process_wait_matches" {
  process_start server bash -c 'sleep 0.3; echo "Listening on 8080"; exec sleep 60'

  process_wait_matches server "listening on [0-9]+"

  export BATS_HELPERS_PROCESS_TIMEOUT=0

  run process_wait_matches server "^stopped"
  assert_failure
  assert_output_contains "-- Process output did not match regular expression within the deadline --
process            : server
deadline           : 0 second(s)
regular expression : ^stopped
match mode         : regex
case               : insensitive
output             : Listening on 8080
--"
}

@test "process_wait_matches_case" {
  process_start server bash -c 'echo "Listening"; exec sleep 60'

  process_wait_matches_case server "Listening"

  export BATS_HELPERS_PROCESS_TIMEOUT=0

  run process_wait_matches_case server "listening"
  assert_failure
  assert_output_contains "note               : it matches without the '_case' suffix"
}

@test "process_wait_matches reaches the deadline" {
  export BATS_HELPERS_PROCESS_TIMEOUT=1

  process_start server bash -c 'echo starting; exec sleep 60'

  local start="${SECONDS}"
  run process_wait_matches server "ready"
  assert_failure
  assert_output_contains "deadline           : 1 second(s)"

  [ "$((SECONDS - start))" -lt 10 ]
}

@test "process_wait_matches with a process that exits early" {
  export BATS_HELPERS_PROCESS_TIMEOUT=60

  process_start server bash -c 'echo "Port in use" >&2; exit 3'

  local start="${SECONDS}"
  run process_wait_matches server "ready"
  assert_failure
  assert_output_contains "-- Process exited before its output matched regular expression --"
  assert_output_contains "status             : 3"
  assert_output_contains "output             : Port in use"

  [ "$((SECONDS - start))" -lt 30 ]
}

@test "process_wait_matches with a match printed before the exit" {
  process_start job echo "done"
  retry_run 50 0.1 process_status job

  process_wait_matches job "done"
}

@test "process_wait_matches with output holding NUL bytes" {
  process_start job printf 'a\0b\n'

  run process_wait_matches job "ab"
  assert_success
  assert_output ""
}

@test "process_wait_matches with invalid arguments" {
  run process_wait_matches
  assert_failure
  assert_output_contains "A process name and a regular expression are required."

  run process_wait_matches server ""
  assert_failure
  assert_output_contains "A process name and a regular expression are required."

  run process_wait_matches server "ready"
  assert_failure
  assert_output_contains "Process 'server' has not been started."

  process_start server sleep 60

  run process_wait_matches server "("
  assert_failure
  assert_output_contains "Invalid regular expression '('."

  export BATS_HELPERS_PROCESS_TIMEOUT="1.5"

  run process_wait_matches server "ready"
  assert_failure
  assert_output_contains "Timeout '1.5' is not a whole number of seconds."
}

@test "process_stop" {
  process_start server bash -c 'trap "echo bye; exit 7" TERM; echo ready; while true; do sleep 0.1; done'
  process_wait_matches server "ready"

  process_stop server

  assert_equal 7 "$(process_status server)"
  # Bash can report the 'sleep' that the signal ended between the 2 lines.
  assert_string_matches "$(process_output server)" "^ready.*bye$"

  # A process that has stopped is left alone.
  process_stop server
  assert_equal 7 "$(process_status server)"

  run process_stop
  assert_failure
  assert_output_contains "A process name is required."

  run process_stop other
  assert_failure
  assert_output_contains "Process 'other' has not been started."
}

@test "process_stop forces a process that ignores SIGTERM" {
  export BATS_HELPERS_PROCESS_STOP_TIMEOUT=1

  process_start server bash -c 'trap "" TERM; echo ready; while true; do sleep 0.1; done'
  process_wait_matches server "ready"

  process_stop server

  assert_equal 137 "$(process_status server)"
}

@test "process_stop stops the children of the process" {
  process_start server bash -c 'sleep 60 & echo "$!" >"${1}"; echo ready; wait' _ "${BATS_TEST_TMPDIR}/child"
  process_wait_matches server "ready"

  process_stop server

  retry_run 50 0.1 assert_pid_not_running "${BATS_TEST_TMPDIR}/child"
}

@test "process_stop stops the children of a process that has exited" {
  process_start server bash -c 'sleep 60 & echo "$!" >"${1}"' _ "${BATS_TEST_TMPDIR}/child"
  retry_run 50 0.1 process_status server

  process_stop server

  assert_equal 0 "$(process_status server)"
  retry_run 50 0.1 assert_pid_not_running "${BATS_TEST_TMPDIR}/child"
}

@test "process_stop with an invalid timeout still stops the process" {
  process_start server sleep 60

  BATS_HELPERS_PROCESS_STOP_TIMEOUT="abc" run process_stop server
  assert_failure
  assert_output_contains "Timeout 'abc' is not a whole number of seconds."

  retry_run 50 0.1 process_status server
  assert_equal 137 "$(process_status server)"
}

@test "process_stop reports a process that does not stop" {
  process_start server bash -c 'echo ready; exec sleep 60'
  process_wait_matches server "ready"

  # No process survives SIGKILL, so the signals are dropped. The subshell of
  # 'run' keeps the replacements out of the teardown.
  # shellcheck disable=SC2329
  process_stop_unsignalled() {
    _process_signal() { :; }
    _process_poll() { return 1; }
    process_stop server
  }
  run process_stop_unsignalled

  assert_failure
  assert_output_contains "-- Process is running, but should have stopped --
process : server
output  : ready
--"
}

@test "The status of a process is not written through a symlink" {
  local dir="${BATS_TEST_TMPDIR}/bats-helpers-process/job"
  echo "kept" >"${BATS_TEST_TMPDIR}/outside"

  # shellcheck disable=SC2016 # The process expands the arguments.
  process_start job bash -c 'ln -s "$1" "$2/status"; ln -s "$1" "$2/ended"; echo ready; sleep 0.3; exit 3' bash "${BATS_TEST_TMPDIR}/outside" "${dir}"
  process_wait_matches job "ready"
  process_wait_exit() { [ ! -L "${dir}/status" ] && process_status job; }
  retry_run 50 0.1 process_wait_exit

  assert_equal 3 "$(process_status job)"
  assert_equal "kept" "$(cat "${BATS_TEST_TMPDIR}/outside")"
}

@test "_process_signal without a process group" {
  local dir="${BATS_TEST_TMPDIR}/ungrouped"
  mkdir "${dir}"

  # Without monitor mode the process stays in the group of the test.
  sleep 60 3>&- 4>&- &
  local pid="$!"
  echo "${pid}" >"${dir}/group"

  _process_signal "${dir}" TERM

  local exit_status=0
  wait "${pid}" || exit_status="$?"
  assert_equal 143 "${exit_status}"
}

@test "process_output" {
  process_start job bash -c 'echo out; echo err >&2'
  retry_run 50 0.1 process_status job

  run process_output job
  assert_success
  assert_output "out
err"

  run process_output other
  assert_failure
  assert_output_contains "Process 'other' has not been started."
}

@test "process_status" {
  process_start job bash -c 'exit 5'
  retry_run 50 0.1 process_status job

  assert_equal 5 "$(process_status job)"

  run process_status other
  assert_failure
  assert_output_contains "Process 'other' has not been started."
}

@test "Processes run side by side" {
  process_start first bash -c 'echo one; exec sleep 60'
  process_start second bash -c 'echo two; exec sleep 60'

  process_wait_matches first "^one$"
  process_wait_matches second "^two$"

  process_stop first

  run process_status second
  assert_failure
}

@test "Processes run in sandbox mode" {
  mock_sandbox_enable

  process_start server bash -c 'echo ready; exec sleep 60'
  process_wait_matches server "ready"
  process_stop server

  mock_sandbox_disable
}

@test "Process is stopped after a passing test" {
  process_fixture_run "passing test with a process"

  assert_success
  assert_pid_not_running "${PROCESS_FIXTURE_DIR}/pid"
}

@test "Process is stopped after a failing test" {
  process_fixture_run "failing test with a process"

  assert_failure
  assert_output_contains "not ok 1 failing test with a process"
  assert_pid_not_running "${PROCESS_FIXTURE_DIR}/pid"
}

@test "Process left running does not hang the run" {
  export PROCESS_FIXTURE_LEAVE=1

  local start="${SECONDS}"
  process_fixture_run "passing test with a process"
  local elapsed="$((SECONDS - start))"

  # The process has already ended when the run waited for it, so the kill fails.
  kill "$(cat "${PROCESS_FIXTURE_DIR}/pid")"

  assert_success
  [ "${elapsed}" -lt 45 ]
}

@test "process_start keeps each conditional of a trace on 1 line" {
  local trace="${BATS_TEST_TMPDIR}/trace"

  trace_run "${trace}" process_start $'a\nb' true

  assert_trace_single_line "${trace}" "_process_dir"
}
