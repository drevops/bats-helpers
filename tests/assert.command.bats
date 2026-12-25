#!/usr/bin/env bats
#
# Tests for command assertions.
#
# shellcheck disable=SC2129,SC2034

load _test_helper

# Matches the library's minimum, and silences the warning flags on 'run' emit.
bats_require_minimum_version 1.13.0

# A report carries the captured output, so each case clears the capture the
# previous 'run' left behind. Otherwise the text of an earlier failure could
# satisfy a later assertion.
@test "assert_success" {
  status=0
  assert_success

  output=""
  status=1
  run assert_success
  [ "${status}" -eq 1 ]
  assert_output_contains "-- Command failed --"
  assert_output_contains "status : 1"
  assert_output_not_contains "output :"
  assert_output_not_contains "stderr :"

  output=""
  status=127
  run assert_success
  [ "${status}" -eq 1 ]
  assert_output_contains "status : 127 (command not found)"

  output=""
  status=137
  run assert_success
  [ "${status}" -eq 1 ]
  assert_output_contains "status : 137 (killed by SIGKILL)"

  output="captured output"
  stderr="stderr needle"
  status=1
  run assert_success
  [ "${status}" -eq 1 ]
  assert_output_contains "output : captured output"
  assert_output_contains "stderr : stderr needle"
}

@test "assert_failure" {
  status=1
  assert_failure

  output=""
  unset stderr
  status=0
  run assert_failure
  [ "${status}" -eq 1 ]
  assert_output_contains "-- Command succeeded, but should have failed --"
  assert_output_not_contains "output :"
  assert_output_not_contains "stderr :"

  output="captured output"
  stderr="stderr needle"
  status=0
  run assert_failure
  [ "${status}" -eq 1 ]
  assert_output_contains "output : captured output"
  assert_output_contains "stderr : stderr needle"

  output="some output"
  status=2
  assert_failure "some output"
}

@test "assert_failure_status" {
  status=2
  output=""
  assert_failure_status 2

  output="some output"
  assert_failure_status 2 "some output"

  status=0
  output=""
  run assert_failure_status 2
  assert_failure
  assert_output_contains "-- Command succeeded, but should have failed --"

  status=3
  output=""
  run assert_failure_status 2
  assert_failure
  assert_output_contains "-- Command exited with an unexpected status --"
  assert_output_contains "expected : 2"
  assert_output_contains "actual   : 3"

  status=2
  output=""
  run assert_failure_status 0
  assert_failure
  assert_output_contains "A failure cannot have exit status 0. Use 'assert_success' instead."

  status=2
  output=""
  run assert_failure_status two
  assert_failure
  assert_output_contains "Exit status 'two' is not an integer between 0 and 255."
}

@test "assert_failure_clean" {
  status=1
  output=""
  assert_failure_clean

  status=2
  output="some output"
  assert_failure_clean "some output"

  # High statuses that stand for no signal are the program's own.
  status=128
  assert_failure_clean

  status=255
  assert_failure_clean

  status=1
  output="some output"
  run assert_failure_clean "other output"
  assert_failure
  assert_output_contains "-- Output does not equal string --"

  status=1
  output="some output"
  run assert_failure_clean ""
  assert_failure
  assert_output_contains "-- Output does not equal string --"

  status=0
  output=""
  run assert_failure_clean
  assert_failure
  assert_output_contains "-- Command succeeded, but should have failed --"

  status=139
  output=""
  run assert_failure_clean
  assert_failure
  assert_output_contains "-- Command did not fail cleanly --"
  assert_output_contains "status : 139 (killed by SIGSEGV)"
  assert_output_not_contains "output :"
  assert_output_not_contains "stderr :"

  # The status is reported even when the output does not match either.
  status=137
  output="captured output"
  stderr="stderr needle"
  run assert_failure_clean "other output"
  assert_failure
  assert_output_contains "status : 137 (killed by SIGKILL)"
  assert_output_contains "output : captured output"
  assert_output_contains "stderr : stderr needle"
  assert_output_not_contains "Output does not equal string"
  unset stderr
}

@test "assert_failure_clean with real commands" {
  run bash -c 'exit 3'
  assert_failure_clean

  run -127 this-command-does-not-exist
  run assert_failure_clean
  assert_failure
  assert_output_contains "status : 127 (command not found)"

  # Windows ignores the mode of a file, but no platform executes a directory.
  run -126 "${BATS_TEST_TMPDIR}"
  run assert_failure_clean
  assert_failure
  assert_output_contains "status : 126 (command not executable)"

  run bash -c 'kill -KILL $$'
  run assert_failure_clean
  assert_failure
  assert_output_contains "status : 137 (killed by SIGKILL)"
}

@test "assert_status" {
  status=0
  assert_status 0

  status=2
  assert_status 2

  # A real signal checks the 128 offset against the status that Bash sets.
  run bash -c 'kill -KILL $$'
  assert_status 137

  output=""
  status=2
  run assert_status 3
  assert_failure
  assert_output_contains "-- Command exited with an unexpected status --"
  assert_output_contains "expected : 3"
  assert_output_contains "actual   : 2"

  output=""
  status=127
  run assert_status 2
  assert_failure
  assert_output_contains "actual   : 127 (command not found)"

  output=""
  status=137
  run assert_status 2
  assert_failure
  assert_output_contains "actual   : 137 (killed by SIGKILL)"

  output="captured output"
  stderr="stderr needle"
  status=2
  run assert_status 3
  assert_failure
  assert_output_contains "output   : captured output"
  assert_output_contains "stderr   : stderr needle"
  unset stderr

  status=2
  run assert_status
  assert_failure
  assert_output_contains "An expected exit status is required."

  status=2
  run assert_status two
  assert_failure
  assert_output_contains "Exit status 'two' is not an integer between 0 and 255."

  status=2
  run assert_status 256
  assert_failure
  assert_output_contains "Exit status '256' is not an integer between 0 and 255."

  status=2
  run assert_status 99999999999999999999
  assert_failure
  assert_output_contains "Exit status '99999999999999999999' is not an integer between 0 and 255."

  status=2
  assert_status 0002
}

@test "assert_status_general_error" {
  status=1
  assert_status_general_error

  status=2
  run assert_status_general_error
  assert_failure
  assert_output_contains "expected : 1"
  assert_output_contains "actual   : 2"
}

@test "assert_status_command_not_found" {
  # The status is asserted by 'run' as well, so the case proves that a missing
  # command is 127 on this platform before the library is asked about it.
  run -127 this-command-does-not-exist
  assert_status_command_not_found

  status=1
  run assert_status_command_not_found
  assert_failure
  assert_output_contains "expected : 127"
  assert_output_contains "actual   : 1"
}

# 'run' assigns 'status' only after the command has finished, so the assertion
# reads the value set before it. The result is checked without the library,
# whose own status assertions are under test.
@test "Status assertions fail when no status was captured" {
  local -a assertions=(
    "assert_success"
    "assert_success output"
    "assert_failure"
    "assert_failure output"
    "assert_failure_status 2"
    "assert_failure_clean"
    "assert_status 0"
    "assert_status 2"
    "assert_status_general_error"
    "assert_status_command_not_found"
  )
  local assertion
  local value
  local -a call

  for assertion in "${assertions[@]}"; do
    read -r -a call <<<"${assertion}"

    unset status output stderr
    run "${call[@]}"
    [ "${status}" -eq 1 ]
    assert_output_contains "Exit status was not captured. Run the command with 'run'."
    assert_output_not_contains "integer expression expected"

    for value in "" "done" "-1" "1 2" $'0\n1'; do
      status="${value}"
      run "${call[@]}"
      [ "${status}" -eq 1 ]
      assert_output_contains "Exit status was not captured. Run the command with 'run'."
    done
  done
}

@test "_command_assert_status_captured" {
  run true
  _command_assert_status_captured

  run false
  _command_assert_status_captured

  unset status
  run _command_assert_status_captured
  [ "${status}" -eq 1 ]
  assert_output_contains "Exit status was not captured. Run the command with 'run'."
}

@test "_command_describe_status" {
  run _command_describe_status 0
  assert_success
  assert_output "0"

  run _command_describe_status 3
  assert_success
  assert_output "3"

  run _command_describe_status 126
  assert_success
  assert_output "126 (command not executable)"

  run _command_describe_status 127
  assert_success
  assert_output "127 (command not found)"

  # Only the two signals every supported platform numbers the same way.
  run _command_describe_status 137
  assert_success
  assert_output "137 (killed by SIGKILL)"

  run _command_describe_status 143
  assert_success
  assert_output "143 (killed by SIGTERM)"

  # The offset leaves signal zero, which is not a signal.
  run _command_describe_status 128
  assert_success
  assert_output "128"

  # No supported platform numbers a signal this high.
  run _command_describe_status 255
  assert_success
  assert_output "255"
}

@test "assert_output" {
  output="output needle"
  assert_output "output needle"

  output="output not needle"
  run assert_output "output needle"
  assert_failure

  # Equality compares bytes, so CRLF output does not equal its LF counterpart.
  output=$'first\r\nsecond'
  assert_output $'first\r\nsecond'
  run assert_output $'first\nsecond'
  assert_failure
}

@test "assert_output_contains" {
  run echo "some existing text"
  assert_output_contains "some existing text"
  assert_output_contains "some EXISTING text"
  assert_output_contains "existing"
  assert_output_contains <<<"existing"

  run assert_output_contains "non-existing"
  assert_failure

  run printf 'first\r\nsecond\r\n'
  assert_output_contains $'first\nsecond'

  run printf 'first\nsecond\n'
  run assert_output_contains $'\r'
  assert_failure
}

@test "assert_output_contains_case" {
  run echo "some existing text"
  assert_output_contains_case "some existing text"
  assert_output_contains_case <<<"existing"

  run echo "some existing text"
  run assert_output_contains_case "some EXISTING text"
  assert_failure

  run echo "some existing text"
  run assert_output_contains_case "non-existing"
  assert_failure
}

@test "assert_output_not_contains" {
  run echo "some existing text"
  assert_output_not_contains "non-existing"
  assert_output_not_contains <<<"non-existing"

  run assert_output_not_contains "some existing text"
  assert_failure

  run assert_output_not_contains "some EXISTING text"
  assert_failure

  run assert_output_not_contains "existing"
  assert_failure

  run printf 'first\nsecond\n'
  assert_output_not_contains $'\r'

  run printf 'first\r\nsecond\r\n'
  run assert_output_not_contains $'first\nsecond'
  assert_failure
}

@test "assert_output_not_contains_case" {
  run echo "some existing text"
  assert_output_not_contains_case "non-existing"
  assert_output_not_contains_case "some EXISTING text"

  run echo "some existing text"
  run assert_output_not_contains_case "some existing text"
  assert_failure
}

@test "assert_output_matches" {
  run echo "some existing 42 text"
  assert_output_matches 'existing [0-9]+'
  assert_output_matches 'EXISTING [0-9]+'
  assert_output_matches '^some'
  assert_output_matches 'text$'
  assert_output_matches <<<'existing [0-9]+'

  run echo "some existing text"
  run assert_output_matches 'existing [0-9]+'
  assert_failure

  run printf 'Done\r\n'
  assert_output_matches '^Done$'

  run printf 'Done\n'
  run assert_output_matches $'\r$'
  assert_failure
}

@test "assert_output_matches_case" {
  run echo "some existing 42 text"
  assert_output_matches_case 'existing [0-9]+'

  run echo "some EXISTING 42 text"
  run assert_output_matches_case 'existing [0-9]+'
  assert_failure

  run echo "some existing text"
  run assert_output_matches_case 'existing [0-9]+'
  assert_failure
}

@test "assert_output_not_matches" {
  run echo "some existing text"
  assert_output_not_matches 'existing [0-9]+'

  run echo "some existing 42 text"
  run assert_output_not_matches 'existing [0-9]+'
  assert_failure

  run echo "some existing 42 text"
  run assert_output_not_matches 'EXISTING [0-9]+'
  assert_failure

  run printf 'Done\n'
  assert_output_not_matches $'\r$'

  run printf 'Done\r\n'
  run assert_output_not_matches '^Done$'
  assert_failure
}

@test "assert_output_not_matches_case" {
  run echo "some existing text"
  assert_output_not_matches_case 'existing [0-9]+'

  run echo "some EXISTING 42 text"
  assert_output_not_matches_case 'existing [0-9]+'

  run echo "some existing 42 text"
  run assert_output_not_matches_case 'existing [0-9]+'
  assert_failure
}

@test "assert_output_matches_format" {
  run echo "Deleted 12 files in 0.5s"
  assert_output_matches_format "Deleted %d files in %fs"
  assert_output_matches_format "DELETED %d files"
  assert_output_matches_format <<<"Deleted %d files"

  run echo "Deleted some files"
  run assert_output_matches_format "Deleted %d files"
  assert_failure
}

@test "assert_output_matches_format_case" {
  run echo "Deleted 12 files"
  assert_output_matches_format_case "Deleted %d files"

  run echo "DELETED 12 files"
  run assert_output_matches_format_case "Deleted %d files"
  assert_failure
}

@test "assert_output_not_matches_format" {
  run echo "Deleted some files"
  assert_output_not_matches_format "Deleted %d files"

  run echo "Deleted 12 files"
  run assert_output_not_matches_format "Deleted %d files"
  assert_failure

  run echo "DELETED 12 files"
  run assert_output_not_matches_format "Deleted %d files"
  assert_failure
}

@test "assert_output_not_matches_format_case" {
  run echo "Deleted some files"
  assert_output_not_matches_format_case "Deleted %d files"

  run echo "DELETED 12 files"
  assert_output_not_matches_format_case "Deleted %d files"

  run echo "Deleted 12 files"
  run assert_output_not_matches_format_case "Deleted %d files"
  assert_failure
}

@test "assert_stderr_captured" {
  run --separate-stderr bash -c 'echo "some error" >&2'
  assert_stderr_captured

  # A command that wrote nothing to STDERR was still captured.
  run --separate-stderr echo "some output"
  assert_stderr_captured

  unset stderr
  run assert_stderr_captured
  assert_failure
  assert_output_contains "run --separate-stderr"
}

# Each negative case re-captures: a plain 'run' clears 'stderr', so a case that
# reused an earlier capture would only ever reach the guard.
@test "assert_stderr" {
  run --separate-stderr bash -c 'echo "some output"; echo "some error" >&2'
  assert_stderr "some error"
  assert_output "some output"

  run --separate-stderr bash -c 'echo "some error" >&2'
  run assert_stderr "some other error"
  assert_failure

  unset stderr
  run assert_stderr "some error"
  assert_failure
  assert_output_contains "run --separate-stderr"
}

@test "assert_stderr_contains" {
  run --separate-stderr bash -c 'echo "some existing error" >&2'
  assert_stderr_contains "some existing error"
  assert_stderr_contains "some EXISTING error"
  assert_stderr_contains "existing"
  assert_stderr_contains <<<"existing"

  run --separate-stderr bash -c 'echo "some existing error" >&2'
  run assert_stderr_contains "non-existing"
  assert_failure

  unset stderr
  run assert_stderr_contains "existing"
  assert_failure
  assert_output_contains "run --separate-stderr"
}

@test "assert_stderr_contains_case" {
  run --separate-stderr bash -c 'echo "some existing error" >&2'
  assert_stderr_contains_case "some existing error"

  run --separate-stderr bash -c 'echo "some existing error" >&2'
  run assert_stderr_contains_case "some EXISTING error"
  assert_failure

  unset stderr
  run assert_stderr_contains_case "existing"
  assert_failure
  assert_output_contains "run --separate-stderr"
}

@test "assert_stderr_not_contains" {
  run --separate-stderr bash -c 'echo "some existing error" >&2'
  assert_stderr_not_contains "non-existing"

  run --separate-stderr bash -c 'echo "some existing error" >&2'
  run assert_stderr_not_contains "some existing error"
  assert_failure

  run --separate-stderr bash -c 'echo "some existing error" >&2'
  run assert_stderr_not_contains "some EXISTING error"
  assert_failure

  unset stderr
  run assert_stderr_not_contains "non-existing"
  assert_failure
  assert_output_contains "run --separate-stderr"
}

@test "assert_stderr_not_contains_case" {
  run --separate-stderr bash -c 'echo "some existing error" >&2'
  assert_stderr_not_contains_case "non-existing"
  assert_stderr_not_contains_case "some EXISTING error"

  run --separate-stderr bash -c 'echo "some existing error" >&2'
  run assert_stderr_not_contains_case "some existing error"
  assert_failure

  unset stderr
  run assert_stderr_not_contains_case "non-existing"
  assert_failure
  assert_output_contains "run --separate-stderr"
}

@test "assert_stderr_matches" {
  run --separate-stderr bash -c 'echo "some existing 42 error" >&2'
  assert_stderr_matches 'existing [0-9]+'
  assert_stderr_matches 'EXISTING [0-9]+'
  assert_stderr_matches '^some'
  assert_stderr_matches 'error$'

  run --separate-stderr bash -c 'echo "some existing error" >&2'
  run assert_stderr_matches 'existing [0-9]+'
  assert_failure

  unset stderr
  run assert_stderr_matches 'existing'
  assert_failure
  assert_output_contains "run --separate-stderr"
}

@test "assert_stderr_matches_case" {
  run --separate-stderr bash -c 'echo "some existing 42 error" >&2'
  assert_stderr_matches_case 'existing [0-9]+'

  run --separate-stderr bash -c 'echo "some EXISTING 42 error" >&2'
  run assert_stderr_matches_case 'existing [0-9]+'
  assert_failure

  unset stderr
  run assert_stderr_matches_case 'existing'
  assert_failure
  assert_output_contains "run --separate-stderr"
}

@test "assert_stderr_not_matches" {
  run --separate-stderr bash -c 'echo "some existing error" >&2'
  assert_stderr_not_matches 'existing [0-9]+'

  run --separate-stderr bash -c 'echo "some existing 42 error" >&2'
  run assert_stderr_not_matches 'existing [0-9]+'
  assert_failure

  run --separate-stderr bash -c 'echo "some existing 42 error" >&2'
  run assert_stderr_not_matches 'EXISTING [0-9]+'
  assert_failure

  unset stderr
  run assert_stderr_not_matches 'existing'
  assert_failure
  assert_output_contains "run --separate-stderr"
}

@test "assert_stderr_not_matches_case" {
  run --separate-stderr bash -c 'echo "some existing error" >&2'
  assert_stderr_not_matches_case 'existing [0-9]+'

  run --separate-stderr bash -c 'echo "some EXISTING 42 error" >&2'
  assert_stderr_not_matches_case 'existing [0-9]+'

  run --separate-stderr bash -c 'echo "some existing 42 error" >&2'
  run assert_stderr_not_matches_case 'existing [0-9]+'
  assert_failure

  unset stderr
  run assert_stderr_not_matches_case 'existing'
  assert_failure
  assert_output_contains "run --separate-stderr"
}

@test "assert_stderr_matches_format" {
  run --separate-stderr bash -c 'echo "Deleted 12 files in 0.5s" >&2'
  assert_stderr_matches_format "Deleted %d files in %fs"
  assert_stderr_matches_format "DELETED %d files"

  run --separate-stderr bash -c 'echo "Deleted some files" >&2'
  run assert_stderr_matches_format "Deleted %d files"
  assert_failure

  unset stderr
  run assert_stderr_matches_format "Deleted %d files"
  assert_failure
  assert_output_contains "run --separate-stderr"
}

@test "assert_stderr_matches_format_case" {
  run --separate-stderr bash -c 'echo "Deleted 12 files" >&2'
  assert_stderr_matches_format_case "Deleted %d files"

  run --separate-stderr bash -c 'echo "DELETED 12 files" >&2'
  run assert_stderr_matches_format_case "Deleted %d files"
  assert_failure

  unset stderr
  run assert_stderr_matches_format_case "Deleted %d files"
  assert_failure
  assert_output_contains "run --separate-stderr"
}

@test "assert_stderr_not_matches_format" {
  run --separate-stderr bash -c 'echo "Deleted some files" >&2'
  assert_stderr_not_matches_format "Deleted %d files"

  run --separate-stderr bash -c 'echo "Deleted 12 files" >&2'
  run assert_stderr_not_matches_format "Deleted %d files"
  assert_failure

  unset stderr
  run assert_stderr_not_matches_format "Deleted %d files"
  assert_failure
  assert_output_contains "run --separate-stderr"
}

@test "assert_stderr_not_matches_format_case" {
  run --separate-stderr bash -c 'echo "DELETED 12 files" >&2'
  assert_stderr_not_matches_format_case "Deleted %d files"

  run --separate-stderr bash -c 'echo "Deleted 12 files" >&2'
  run assert_stderr_not_matches_format_case "Deleted %d files"
  assert_failure

  unset stderr
  run assert_stderr_not_matches_format_case "Deleted %d files"
  assert_failure
  assert_output_contains "run --separate-stderr"
}

@test "assert_stderr_empty" {
  run --separate-stderr echo "some output"
  assert_stderr_empty

  run --separate-stderr bash -c 'echo "some error" >&2'
  run assert_stderr_empty
  assert_failure

  unset stderr
  run assert_stderr_empty
  assert_failure
  assert_output_contains "run --separate-stderr"
}

@test "_command_assert_match" {
  # The first 'run' supplies the output the assertion reads, before the second
  # replaces it with the failure report.
  run echo "some existing text"
  run assert_output_contains "some" "extra"
  assert_failure
  assert_output_contains "A needle is required."
}

@test "Failure report names the captured stream" {
  run echo "some text"
  run assert_output_contains "absent"
  assert_failure
  assert_output_contains "-- Output does not contain substring --
output     : some text
substring  : absent
match mode : literal
case       : insensitive
--"

  run echo "some text"
  run assert_output_not_contains "some"
  assert_failure
  assert_output_contains "-- Output contains substring, but should not --"

  output="some text"
  run assert_output "other text"
  assert_failure
  assert_output_contains "-- Output does not equal string --
expected : other text
actual   : some text
--"

  run --separate-stderr bash -c 'echo "some error" >&2'
  run assert_stderr_contains "absent"
  assert_failure
  assert_output_contains "-- Stderr does not contain substring --
stderr     : some error
substring  : absent
match mode : literal
case       : insensitive
--"

  run --separate-stderr bash -c 'echo "some error" >&2'
  run assert_stderr "other error"
  assert_failure
  assert_output_contains "-- Stderr does not equal string --
expected : other error
actual   : some error
--"

  run --separate-stderr bash -c 'echo "some error" >&2'
  run assert_stderr_empty
  assert_failure
  assert_output_contains "-- Stderr is not empty --
stderr : some error
--"
}

@test "output_strip_ansi" {
  run printf '\033[31mfirst\033[0m\n\033]8;;https://example.com\033\\second\033]8;;\033\\ ✓\n'
  output_strip_ansi
  assert_success
  assert_output $'first\nsecond ✓'
  assert_equal 2 "${#lines[@]}"
  assert_equal "first" "${lines[0]}"
  assert_equal "second ✓" "${lines[1]}"

  # A second call finds nothing to remove.
  output_strip_ansi
  assert_output $'first\nsecond ✓'
  assert_equal 2 "${#lines[@]}"

  # The exit status is not touched.
  run bash -c 'printf "\033[31mfailed\033[0m"; exit 3'
  output_strip_ansi
  assert_failure_status 3 "failed"

  run true
  output_strip_ansi
  assert_output ""
  assert_equal 0 "${#lines[@]}"

  unset output
  run output_strip_ansi
  # 'run' assigns 'output' only after the command has finished.
  assert_failure
  assert_output_contains "Output was not captured. Run the command with 'run'."
}

@test "output_strip_ansi drops the lines that held only sequences" {
  run printf '\033[31m\nfirst\n\033[1m\033[0m\nsecond\n\033[0m'
  assert_equal 5 "${#lines[@]}"

  output_strip_ansi
  assert_output $'\nfirst\n\nsecond'
  assert_equal 2 "${#lines[@]}"
  assert_equal "first" "${lines[0]}"
  assert_equal "second" "${lines[1]}"
}

@test "output_strip_ansi keeps empty lines that 'run' kept" {
  run --keep-empty-lines printf '\033[31mfirst\033[0m\n\n\033[0m\nsecond\n'
  output_strip_ansi
  assert_output $'first\n\n\nsecond\n'
  assert_equal 4 "${#lines[@]}"
  assert_equal "first" "${lines[0]}"
  assert_empty "${lines[1]}"
  assert_empty "${lines[2]}"
  assert_equal "second" "${lines[3]}"

  # An empty line reveals the mode when the output has no trailing newline.
  run --keep-empty-lines printf 'first\n\n\033[31msecond'
  output_strip_ansi
  assert_output $'first\n\nsecond'
  assert_equal 3 "${#lines[@]}"

  run --keep-empty-lines --separate-stderr bash -c 'printf "first\n"; printf "\033[31m" >&2'
  output_strip_ansi
  assert_equal 1 "${#lines[@]}"
  assert_stderr_empty
  assert_equal 0 "${#stderr_lines[@]}"
}

@test "output_strip_ansi strips a captured STDERR" {
  run --separate-stderr bash -c 'printf "\033[32mresult\033[0m\n"; printf "\033[33mfirst\033[0m\n\033[1msecond\n\033[0m" >&2'
  output_strip_ansi
  assert_output "result"
  assert_equal 1 "${#lines[@]}"
  assert_stderr $'first\nsecond'
  assert_equal 2 "${#stderr_lines[@]}"
  assert_equal "first" "${stderr_lines[0]}"
  assert_equal "second" "${stderr_lines[1]}"

  # A stream that was not captured stays reported as such.
  run printf '\033[31mred'
  output_strip_ansi
  assert_output "red"
  run assert_stderr_empty
  assert_failure
}

@test "Escape sequences are asserted on unless 'output_strip_ansi' is called" {
  run --separate-stderr bash -c 'printf "\033[31mred\033[0m text"; printf "\033[31mred\033[0m text" >&2'
  assert_output $'\033[31mred\033[0m text'
  assert_output_not_contains "red text"
  assert_output_contains $'\033[31mred'
  assert_line 0 $'\033[31mred\033[0m text'
  assert_stderr $'\033[31mred\033[0m text'
  assert_stderr_not_contains "red text"
  assert_string_not_contains "${output}" "red text"

  output_strip_ansi
  assert_output "red text"
  assert_line 0 "red text"
  assert_stderr "red text"
}

@test "output_strip_ansi keeps each conditional on 1 trace line" {
  local trace="${BATS_TEST_TMPDIR}/trace.log"

  run --separate-stderr bash -c 'printf "\033[31mfirst\nsecond"; printf "\033[31mfirst\nsecond" >&2'
  trace_run "${trace}" output_strip_ansi

  assert_trace_single_line "${trace}" '+ output_strip_ansi'
}
