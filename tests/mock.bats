#!/usr/bin/env bats
#
# Tests for mocking helpers.
#
# shellcheck disable=SC2016,SC2129,SC2030,SC2031,SC2034,SC2329

load _test_helper

# Matches the library's minimum, and silences the warning flags on 'run' emit.
bats_require_minimum_version 1.13.0

##
## Mocks.
##

@test "mock_get_call_args and mock_get_call_num record every call" {
  mock_curl="$(mock_command "curl")"

  "${BATS_TEST_DIRNAME}/fixtures/mock_script.sh"

  assert_equal 2 "$(mock_get_call_num "${mock_curl}")"

  assert_equal "-L -s -o /dev/null -w %{http_code} example.com" "$(mock_get_call_args "${mock_curl}" 1)"
  assert_equal "example.com" "$(mock_get_call_args "${mock_curl}" 2)"
}

# 'echo' would read a leading '-n', '-e' or '-E' as one of its own flags and
# swallow it, losing the argument from the record.
@test "mock_get_call_args records arguments that look like echo flags" {
  mock_curl="$(mock_command "curl")"

  curl -n -e -E "trailing"

  assert_equal "-n -e -E trailing" "$(mock_get_call_args "${mock_curl}" 1)"
}

@test "mock_set_output sets per-call output" {
  mock_curl="$(mock_command "curl")"
  mock_set_output "${mock_curl}" "testoutput1" 1
  mock_set_output "${mock_curl}" "testoutput2" 2

  run "${BATS_TEST_DIRNAME}/fixtures/mock_script.sh"
  assert_success
  assert_equal 2 "$(mock_get_call_num "${mock_curl}")"
  assert_output_contains "testoutput1"
  assert_output_contains "testoutput2"
}

@test "mock_set_output writes the value literally" {
  mock_curl="$(mock_command "curl")"
  mock_set_output "${mock_curl}" "-n" 1
  mock_set_output "${mock_curl}" 'first\nsecond' 2

  run curl example.com
  assert_success
  assert_output "-n"

  run curl example.com
  assert_success
  assert_output 'first\nsecond'
}

@test "mock_set_stderr writes to STDERR on every call" {
  mock_curl="$(mock_command "curl")"
  mock_set_stderr "${mock_curl}" "connection refused"

  run --separate-stderr curl example.com
  assert_success
  assert_output ""
  assert_stderr "connection refused"

  run --separate-stderr curl example.org
  assert_success
  assert_output ""
  assert_stderr "connection refused"
}

@test "mock_set_stderr combines with the output and the exit status" {
  mock_curl="$(mock_command "curl")"
  mock_set_output "${mock_curl}" "partial body" 1
  mock_set_stderr "${mock_curl}" "transfer closed" 1
  mock_set_status "${mock_curl}" 18 1

  run --separate-stderr curl example.com
  assert_failure_status 18
  assert_output "partial body"
  assert_stderr "transfer closed"
}

@test "mock_set_stderr for a call index overrides the default" {
  mock_curl="$(mock_command "curl")"
  mock_set_stderr "${mock_curl}" "default"
  mock_set_stderr "${mock_curl}" "second" 2

  run --separate-stderr curl example.com
  assert_stderr "default"

  run --separate-stderr curl example.com
  assert_stderr "second"
}

@test "mock_set_stderr for a call index is an expectation" {
  mock_curl="$(mock_command "curl")"
  mock_set_stderr "${mock_curl}" "refused" 1

  run mock_verify
  assert_failure
  assert_output_contains "Mock 'curl' has a response configured for call 1, but was called 0 time(s)"

  run --separate-stderr curl example.com
  assert_success
  assert_stderr "refused"

  mock_verify

  run --separate-stderr curl example.org
  assert_failure
  assert_stderr_contains "Mock 'curl' received a call that no expectation covers: curl 'example.org'"
}

@test "mock_set_stderr writes the value literally" {
  mock_curl="$(mock_command "curl")"
  mock_set_stderr "${mock_curl}" "-n" 1
  mock_set_stderr "${mock_curl}" 'first\nsecond' 2
  mock_set_stderr "${mock_curl}" - 3 <<<$'from\nstdin'

  run --separate-stderr curl example.com
  assert_stderr "-n"

  run --separate-stderr curl example.com
  assert_stderr 'first\nsecond'

  run --separate-stderr curl example.com
  assert_stderr $'from\nstdin'
}

@test "mock_spec_set_stderr" {
  mock_git="$(mock_command "git")"

  push="$(mock_spec_add "${mock_git}")"
  mock_spec_arg "${push}" 1 equals "push"
  mock_spec_set_output "${push}" "Pushing"
  mock_spec_set_stderr "${push}" "rejected"
  mock_spec_set_status "${push}" 3

  log="$(mock_spec_add "${mock_git}")"
  mock_spec_arg "${log}" 1 equals "log"
  mock_spec_set_stderr "${log}" - <<<"from stdin"

  run --separate-stderr git push
  assert_failure_status 3
  assert_output "Pushing"
  assert_stderr "rejected"

  run mock_verify
  assert_failure
  assert_output_contains "Mock 'git' argument specification 2 never accepted a call"

  run --separate-stderr git log
  assert_success
  assert_output ""
  assert_stderr "from stdin"

  mock_verify

  run --separate-stderr git status
  assert_failure
  assert_stderr_contains "Mock 'git' received a call that no expectation covers: git 'status'"

  run mock_spec_set_stderr "${BATS_TEST_TMPDIR}/not_a_spec" "value"
  assert_failure
  assert_output_contains "Create it with 'mock_spec_add' first."
}

@test "A mock without a STDERR response writes nothing to STDERR" {
  mock_curl="$(mock_command "curl")"
  mock_set_output "${mock_curl}" "body"

  run --separate-stderr curl example.com
  assert_success
  assert_output "body"
  assert_stderr_empty

  # A write to the closed descriptor would fail the mock.
  assert_equal "body" "$(curl example.com 2>&-)"
  curl example.com 2>&-
}

@test "mock_set_status sets the exit status" {
  mock_curl="$(mock_command "curl")"
  mock_set_status "${mock_curl}" 1 1

  run "${BATS_TEST_DIRNAME}/fixtures/mock_script.sh"
  assert_failure
  assert_equal 1 "$(mock_get_call_num "${mock_curl}")"
}

@test "mock_assert_call_args with an exact match" {
  mock_curl="$(mock_command "curl")"

  curl -L -s -o /dev/null -w '%{http_code}' example.com

  mock_assert_call_args "${mock_curl}" "-L -s -o /dev/null -w %{http_code} example.com" 1
}

@test "mock_assert_call_args with a wildcard" {
  mock_curl="$(mock_command "curl")"

  curl -L -s -o /dev/null -w '%{http_code}' example.com

  mock_assert_call_args "${mock_curl}" "*" 1
}

@test "mock_assert_call_args with a mismatch" {
  mock_curl="$(mock_command "curl")"

  curl -L -s -o /dev/null -w '%{http_code}' example.com

  run mock_assert_call_args "${mock_curl}" "different args" 1
  assert_failure
}

@test "mock_assert_call_args with a wildcard across multiple calls" {
  mock_curl="$(mock_command "curl")"

  curl -L -s -o /dev/null -w '%{http_code}' example.com
  curl example.com

  mock_assert_call_args "${mock_curl}" "*" 1

  mock_assert_call_args "${mock_curl}" "*" 2
}

@test "_mock_resolve_n when the mock was not called enough times" {
  mock_curl="$(mock_command "curl")"

  curl example.com

  run _mock_resolve_n "${mock_curl}" 2
  assert_failure
  assert_output_contains "Mock must be called at least '2' time(s)"
}

@test "_mock_resolve_n when the mock was not called enough times and the caller recovers" {
  mock_curl="$(mock_command "curl")"

  curl example.com

  recovered=0
  _mock_resolve_n "${mock_curl}" 2 2>/dev/null || recovered=1

  assert_equal 1 "${recovered}"
}

@test "mock_get_call_args when not called enough times and the caller recovers" {
  mock_curl="$(mock_command "curl")"

  curl example.com

  recovered=0
  mock_get_call_args "${mock_curl}" 2 2>/dev/null || recovered=1

  assert_equal 1 "${recovered}"
}

@test "mock_get_call_user when not called enough times and the caller recovers" {
  mock_curl="$(mock_command "curl")"

  curl example.com

  recovered=0
  mock_get_call_user "${mock_curl}" 2 2>/dev/null || recovered=1

  assert_equal 1 "${recovered}"
}

@test "mock_get_call_user reports the calling user" {
  unset BATS_HELPERS_MOCK_USER
  mock_curl="$(mock_command "curl")"

  curl example.com
  assert_equal "$(id -un)" "$(mock_get_call_user "${mock_curl}")"

  export BATS_HELPERS_MOCK_USER="someoneelse"
  curl example.com

  assert_equal "someoneelse" "$(mock_get_call_user "${mock_curl}" 2)"
}

@test "_mock_prepare_tmp defaults to a directory under BATS_TEST_TMPDIR" {
  assert_equal "${BATS_TEST_TMPDIR}/bats-helpers-mock" "${BATS_HELPERS_MOCK_TMPDIR}"

  mock_curl="$(mock_command "curl")"

  assert_equal "${BATS_HELPERS_MOCK_TMPDIR}" "$(dirname "${mock_curl}")"
  assert_symlink_exists "${BATS_HELPERS_MOCK_TMPDIR}/curl"
}

@test "_mock_prepare_tmp with a custom directory" {
  export BATS_HELPERS_MOCK_TMPDIR="${BATS_TEST_TMPDIR}/custom"

  run _mock_prepare_tmp
  assert_success
  assert_output "${BATS_TEST_TMPDIR}/custom/bats-helpers-mock"

  # A trailing slash does not produce a double separator.
  export BATS_HELPERS_MOCK_TMPDIR="${BATS_TEST_TMPDIR}/custom/"

  run _mock_prepare_tmp
  assert_success
  assert_output "${BATS_TEST_TMPDIR}/custom/bats-helpers-mock"
}

@test "mock_command with spaces in the temporary directory" {
  export BATS_HELPERS_MOCK_TMPDIR="${BATS_TEST_TMPDIR}/bats mock with spaces"
  mkdir -p "${BATS_HELPERS_MOCK_TMPDIR}"
  mock_curl="$(mock_command "curl")"

  PATH="${BATS_HELPERS_MOCK_TMPDIR}":${PATH} run curl example.com

  assert_success
}

@test "mock_command with shell metacharacters in the temporary directory" {
  export BATS_HELPERS_MOCK_TMPDIR="${BATS_TEST_TMPDIR}/\$(touch pwned) mock"
  mkdir -p "${BATS_HELPERS_MOCK_TMPDIR}"
  mock_curl="$(mock_command "curl")"

  # The injected 'touch' would write to the mock process's working directory,
  # which it inherits from here, so the assertion below has to watch that one.
  cd "${BATS_TEST_TMPDIR}" || return 1

  PATH="${BATS_HELPERS_MOCK_TMPDIR}":${PATH} run curl example.com

  assert_success
  assert_file_not_exists "${BATS_TEST_TMPDIR}/pwned"
  assert_equal "curl 'example.com'" "$(mock_log_print)"
}

@test "_mock_prepare_tmp when the directory cannot be created" {
  touch "${BATS_TEST_TMPDIR}/regular_file"
  export BATS_HELPERS_MOCK_TMPDIR="${BATS_TEST_TMPDIR}/regular_file/custom"

  run _mock_prepare_tmp
  assert_failure
}

@test "_mock_prepare_tmp rejects a directory created in its place" {
  export BATS_HELPERS_MOCK_TMPDIR="${BATS_TEST_TMPDIR}/custom"
  mkdir -p "${BATS_HELPERS_MOCK_TMPDIR}/bats-helpers-mock"

  # The directory is still there after the removal, as if it were recreated.
  # shellcheck disable=SC2329
  rm() { return 0; }
  run _mock_prepare_tmp
  unset -f rm

  assert_failure
}

@test "A mock keeps its records private and the mask of its caller" {
  skip_without_modes

  umask 022
  assert_file_mode "${BATS_HELPERS_MOCK_TMPDIR}" 700

  mock_curl="$(mock_command "curl")"
  mock_set_side_effect "${mock_curl}" "touch '${BATS_TEST_TMPDIR}/side_effect'"
  curl example.com

  assert_file_mode "${mock_curl}.env.1" 600
  assert_file_mode "${mock_curl}.args.1" 600
  assert_file_mode "${BATS_HELPERS_MOCK_TMPDIR}/mock.log" 600
  assert_file_mode "${BATS_TEST_TMPDIR}/side_effect" 644

  mock_touch="$(mock_command "touch")"
  mock_set_forward "${mock_touch}"
  touch "${BATS_TEST_TMPDIR}/forwarded"

  assert_file_mode "${BATS_TEST_TMPDIR}/forwarded" 644
}

@test "A mock keeps the 'mask' variable of its caller" {
  mock_curl="$(mock_command "curl")"
  # shellcheck disable=SC2016
  mock_set_side_effect "${mock_curl}" 'echo "side effect: ${mask}"'

  mask="keep" run curl example.com
  assert_success
  assert_output_contains "side effect: keep"
  assert_equal "keep" "$(mock_get_call_env "${mock_curl}" "mask" 1)"
}

@test "_mock_prepare_tmp without a sandbox" {
  local original="${BATS_TEST_TMPDIR}"

  BATS_HELPERS_MOCK_TMPDIR=""
  BATS_TEST_TMPDIR=""
  run _mock_prepare_tmp
  BATS_TEST_TMPDIR="${original}"

  assert_failure
  assert_output_contains "Set BATS_HELPERS_MOCK_TMPDIR to a writable directory"
}

@test "mock_create without a sandbox" {
  local original="${BATS_TEST_TMPDIR}"

  BATS_HELPERS_MOCK_TMPDIR=""
  BATS_TEST_TMPDIR=""
  run mock_create
  BATS_TEST_TMPDIR="${original}"

  assert_failure
  assert_output_contains "Set BATS_HELPERS_MOCK_TMPDIR to a writable directory"
}

@test "_mock_paths" {
  mock_curl="$(mock_command "curl")"
  mock_git="$(mock_command "git")"

  assert_string_contains "$(_mock_paths)" "${mock_curl}"
  assert_string_contains "$(_mock_paths)" "${mock_git}"

  local original="${BATS_TEST_TMPDIR}"

  BATS_HELPERS_MOCK_TMPDIR=""
  BATS_TEST_TMPDIR=""
  run _mock_paths
  BATS_TEST_TMPDIR="${original}"

  assert_failure
  assert_output_contains "Set BATS_HELPERS_MOCK_TMPDIR to a writable directory"
}

@test "_mock_names" {
  mock_command "curl" >/dev/null
  mock_command "git" >/dev/null

  assert_string_contains "$(_mock_names)" "curl"
  assert_string_contains "$(_mock_names)" "git"

  local original="${BATS_TEST_TMPDIR}"

  BATS_HELPERS_MOCK_TMPDIR=""
  BATS_TEST_TMPDIR=""
  run _mock_names
  BATS_TEST_TMPDIR="${original}"

  assert_failure
  assert_output_contains "Set BATS_HELPERS_MOCK_TMPDIR to a writable directory"
}

@test "mock_get_call_env" {
  mock_curl="$(mock_command "curl")"

  MOCK_TEST_VAR="testvalue1" curl example.com
  MOCK_TEST_VAR="testvalue2" curl example.com

  assert_equal "testvalue1" "$(mock_get_call_env "${mock_curl}" "MOCK_TEST_VAR" 1)"
  assert_equal "testvalue2" "$(mock_get_call_env "${mock_curl}" "MOCK_TEST_VAR" 2)"
}

@test "mock_get_call_env defaults to the last call" {
  mock_curl="$(mock_command "curl")"

  MOCK_TEST_VAR="testvalue" curl example.com

  set -u
  actual="$(mock_get_call_env "${mock_curl}" "MOCK_TEST_VAR")"
  set +u

  assert_equal "testvalue" "${actual}"
}

@test "mock_get_call_env keeps a rewritten record out of the test shell" {
  mock_curl="$(mock_command "curl")"
  curl example.com

  # shellcheck disable=SC2034
  local unexported="private"
  # shellcheck disable=SC2016
  echo 'MOCK_TEST_VAR="[${unexported-}]"' >"${mock_curl}.env.1"

  mock_get_call_env "${mock_curl}" "MOCK_TEST_VAR" 1 >"${BATS_TEST_TMPDIR}/value"
  assert_equal "[]" "$(cat "${BATS_TEST_TMPDIR}/value")"
  assert_variable_not_set "MOCK_TEST_VAR"
}

@test "mock_get_call_env when not called enough times" {
  mock_curl="$(mock_command "curl")"

  curl example.com

  run mock_get_call_env "${mock_curl}" "MOCK_TEST_VAR" 2
  assert_failure
  assert_output_contains "Mock must be called at least '2' time(s)"
}

@test "mock_get_call_env when not called enough times and the caller recovers" {
  mock_curl="$(mock_command "curl")"

  curl example.com

  recovered=0
  mock_get_call_env "${mock_curl}" "MOCK_TEST_VAR" 2 2>/dev/null || recovered=1

  assert_equal 1 "${recovered}"
}

##
## Functions.
##

@test "mock_function records the calls in the shared log" {
  deploy() { echo "original"; }
  local mock_deploy
  mock_function "deploy" mock_deploy
  mock_command "curl" >/dev/null

  deploy "first arg" ""
  curl example.com
  deploy

  mock_assert_calls "deploy 'first arg' ''" "curl 'example.com'" "deploy"
  mock_assert_called "deploy"
  assert_equal 2 "$(mock_get_call_num "${mock_deploy}")"
  assert_equal "first arg " "$(mock_get_call_args "${mock_deploy}" 1)"
}

@test "mock_function responds as a command mock does" {
  deploy() { echo "original"; }
  local mock_deploy
  mock_function "deploy" mock_deploy
  mock_set_output "${mock_deploy}" "one" 1
  mock_set_status "${mock_deploy}" 3 2
  mock_set_side_effect "${mock_deploy}" "echo effect; changed=1" 2

  local changed=0
  run deploy
  assert_success
  assert_output "one"

  deploy >"${BATS_TEST_TMPDIR}/output" || assert_equal 3 "$?"
  assert_file_contains "${BATS_TEST_TMPDIR}/output" "effect"

  # The side effect runs in the mock's own process.
  assert_equal 0 "${changed}"
}

@test "mock_function with argument specifications and strictness" {
  deploy() { echo "original"; }
  local mock_deploy
  mock_function "deploy" mock_deploy

  local spec
  spec="$(mock_spec_add "${mock_deploy}")"
  mock_spec_arg "${spec}" 1 equals "production"
  mock_spec_set_output "${spec}" "matched"

  run deploy production
  assert_success
  assert_output "matched"
  mock_verify

  run deploy staging
  assert_failure
  assert_output_contains "Mock 'deploy' received a call that no expectation covers: deploy 'staging'"

  run mock_verify
  assert_failure
}

@test "mock_function records the input" {
  deploy() { echo "original"; }
  local mock_deploy
  mock_function "deploy" mock_deploy
  mock_set_record_stdin "${mock_deploy}"

  echo "body" | deploy

  mock_assert_call_stdin "${mock_deploy}" $'body\n'
}

@test "mock_function assigns the path to a variable called 'mock'" {
  deploy() { echo "original"; }
  local mock="" name="kept"
  mock_function "deploy" mock

  assert_file_exists "${mock}"
  assert_equal "kept" "${name}"
}

@test "mock_function reaches a child Bash process" {
  deploy() { echo "original"; }
  local mock_deploy
  mock_function "deploy" mock_deploy
  mock_set_output "${mock_deploy}" "mocked"

  printf '#!/usr/bin/env bash\ndeploy "from script"\n' >"${BATS_TEST_TMPDIR}/script.sh"
  chmod +x "${BATS_TEST_TMPDIR}/script.sh"

  run "${BATS_TEST_TMPDIR}/script.sh"
  assert_success
  assert_output "mocked"
  mock_assert_calls "deploy 'from script'"

  mock_function_restore "deploy"
  run -127 "${BATS_TEST_TMPDIR}/script.sh"
}

@test "mock_function inside the sandbox" {
  deploy() { echo "original"; }
  local mock_deploy
  mock_function "deploy" mock_deploy
  mock_sandbox_enable

  deploy one
  bash -c 'deploy two'

  mock_assert_calls "deploy 'one'" "deploy 'two'"
}

@test "mock_function with shell metacharacters in the temporary directory" {
  export BATS_HELPERS_MOCK_TMPDIR="${BATS_TEST_TMPDIR}/\$(touch pwned) mock"
  mkdir -p "${BATS_HELPERS_MOCK_TMPDIR}"
  cd "${BATS_TEST_TMPDIR}"

  deploy() { echo "original"; }
  local mock_deploy
  mock_function "deploy" mock_deploy
  deploy one

  mock_assert_calls "deploy 'one'"
  assert_file_not_exists "${BATS_TEST_TMPDIR}/pwned"
}

@test "mock_function_restore brings back the function unchanged" {
  deploy() {
    local text="two
lines"
    counter=$((counter + 1))
    cat <<EOF
${text} ${1-}
EOF
    return 4
  }
  local before
  before="$(declare -pf deploy)"
  local counter=0
  local mock_deploy

  # A second cycle covers mocking a function that was already restored.
  local cycle
  for cycle in 1 2; do
    mock_function "deploy" mock_deploy
    deploy
    assert_equal 0 "${counter}"
    mock_function_restore "deploy"
    assert_equal "${before}" "$(declare -pf deploy)"
  done

  deploy "end" >"${BATS_TEST_TMPDIR}/output" || assert_equal 4 "$?"
  assert_equal 1 "${counter}"
  assert_equal $'two\nlines end' "$(cat "${BATS_TEST_TMPDIR}/output")"

  # The records outlive the function.
  assert_equal 1 "$(mock_get_call_num "${mock_deploy}")"
}

@test "mock_function_restore keeps the export attribute" {
  deploy() { echo "original"; }
  export -f deploy
  local before
  before="$(declare -pf deploy)"
  local mock_deploy
  mock_function "deploy" mock_deploy
  mock_function_restore "deploy"

  assert_equal "${before}" "$(declare -pf deploy)"
  assert_equal "original" "$(bash -c deploy)"
}

@test "mock_function_restore with an extended pattern in the function" {
  shopt -s extglob
  # shellcheck disable=SC1091,SC2016 # The code comes from the here-string.
  source /dev/stdin <<<'deploy() { case "${1}" in +(a)) echo "matched" ;; esac; }'
  shopt -u extglob

  local mock_deploy
  mock_function "deploy" mock_deploy
  mock_function_restore "deploy"

  run shopt -q extglob
  assert_failure
  shopt -s extglob
  assert_equal "matched" "$(deploy aaa)"

  mock_function "deploy" mock_deploy
  mock_function_restore "deploy"
  shopt -q extglob
}

@test "mock_function_restore ignores aliases" {
  deploy() { echo "original"; }
  shopt -s expand_aliases
  alias echo='echo changed'

  local mock_deploy
  mock_function "deploy" mock_deploy
  mock_function_restore "deploy"

  shopt -q expand_aliases
  unalias echo
  shopt -u expand_aliases
  assert_equal "original" "$(deploy)"
}

@test "mock_function keeps each conditional on 1 trace line" {
  deploy() { echo "original"; }
  local trace="${BATS_TEST_TMPDIR}/trace.log"

  trace_run "${trace}" mock_function "deploy" $'bad\nname' 2>/dev/null
  trace_run "${trace}" mock_function $'bad\nname' mock_deploy 2>/dev/null

  assert_trace_single_line "${trace}" '+ _mock_function_validate '
}

@test "mock_function_restore restores one of several functions" {
  deploy() { echo "original deploy"; }
  ns::build-all() { echo "original build"; }
  local mock_deploy mock_build
  mock_function "deploy" mock_deploy
  mock_function "ns::build-all" mock_build
  mock_set_output "${mock_build}" "mocked build"

  mock_function_restore "deploy"

  assert_equal "original deploy" "$(deploy)"
  assert_equal "mocked build" "$(ns::build-all)"

  mock_function_restore "ns::build-all"
  assert_equal "original build" "$(ns::build-all)"
}

@test "mock_function_restore when the function is not mocked" {
  deploy() { echo "original"; }

  run mock_function_restore "deploy"
  assert_failure
  assert_output_contains "Function 'deploy' is not mocked. Mock it with 'mock_function' first."
}

@test "mock_function_restore when the function became read-only" {
  deploy() { echo "original"; }
  local mock_deploy
  mock_function "deploy" mock_deploy
  readonly -f deploy

  run mock_function_restore "deploy"
  assert_failure
}

@test "mock_function refuses the functions the library and BATS need" {
  cat() { command cat "$@"; }
  cd() { builtin cd "$@"; }
  function time { :; }

  local name
  for name in flunk mock_command _mock_log_quote assert_equal run bats_readlinkf cat cd time; do
    run mock_function "${name}" mock_refused
    assert_failure
    assert_output_contains "Function '${name}' cannot be mocked: the library or BATS needs it"
  done

  unset -f cat cd time
}

@test "mock_function accepts a function called 'help'" {
  help() { echo "original"; }
  local mock_help
  mock_function "help" mock_help
  mock_set_output "${mock_help}" "mocked"

  assert_equal "mocked" "$(help)"
}

@test "mock_function with invalid input" {
  deploy() { echo "original"; }
  frozen() { echo "original"; }
  readonly -f frozen

  run mock_function
  assert_failure
  assert_output_contains "Mocked function must be specified"

  run mock_function "deploy"
  assert_failure
  assert_output_contains "Variable name must be specified"

  # shellcheck disable=SC2016 # The substitution must stay unexpanded.
  run mock_function "deploy" 'a[$(id)]'
  assert_failure
  assert_output_contains "Variable name 'a[\$(id)]' is not valid."

  # The function stays in place when the variable cannot be assigned.
  local -r mock_frozen_path=""
  local -u mock_upper_path
  local -i mock_integer_path
  local variable
  for variable in mock_frozen_path mock_upper_path mock_integer_path _mock_function_path; do
    mock_function "deploy" "${variable}" 2>"${BATS_TEST_TMPDIR}/error" || true
    assert_file_contains "${BATS_TEST_TMPDIR}/error" "Variable '${variable}' cannot be assigned."
    assert_equal "original" "$(deploy)"
  done

  run mock_function "a/b" mock_deploy
  assert_failure
  assert_output_contains "Function name 'a/b' is not supported."

  run mock_function "missing" mock_missing
  assert_failure
  assert_output_contains "Function 'missing' is not defined."

  run mock_function "frozen" mock_frozen
  assert_failure
  assert_output_contains "Function 'frozen' cannot be mocked: it is read-only."

  local mock_deploy
  mock_function "deploy" mock_deploy
  run mock_function "deploy" mock_again
  assert_failure
  assert_output_contains "Function 'deploy' is already mocked. Restore it with 'mock_function_restore' first."
}

@test "mock_function without a sandbox" {
  deploy() { echo "original"; }

  BATS_HELPERS_MOCK_TMPDIR="" BATS_TEST_TMPDIR="" run mock_function "deploy" mock_deploy
  assert_failure
  assert_output_contains "Mock directory cannot be resolved"
}

@test "mock_set_forward with a mocked function" {
  deploy() { echo "original"; }
  local mock_deploy
  mock_function "deploy" mock_deploy

  run mock_set_forward "${mock_deploy}"
  assert_failure
  assert_output_contains "Mock 'deploy' stands in for a function, so it cannot forward calls."

  mock_set_forward "${mock_deploy}" 0
}

##
## Recorded input.
##

@test "mock_set_record_stdin records the input byte for byte" {
  mock_curl="$(mock_command "curl")"
  mock_set_record_stdin "${mock_curl}"

  printf 'first\nsecond\n\n\n' >"${BATS_TEST_TMPDIR}/text"
  printf 'a\0b\377\r\n' >"${BATS_TEST_TMPDIR}/binary"
  printf '' >"${BATS_TEST_TMPDIR}/empty"

  local name
  for name in text binary empty; do
    curl -d @- example.com <"${BATS_TEST_TMPDIR}/${name}"
    mock_get_call_stdin "${mock_curl}" >"${BATS_TEST_TMPDIR}/${name}.actual"
    cmp "${BATS_TEST_TMPDIR}/${name}" "${BATS_TEST_TMPDIR}/${name}.actual"
  done
}

@test "mock_set_record_stdin stores the input of each call separately" {
  mock_curl="$(mock_command "curl")"
  mock_set_record_stdin "${mock_curl}"

  echo "one" | curl example.com
  echo "two" | curl example.com

  assert_equal "one" "$(mock_get_call_stdin "${mock_curl}" 1)"
  assert_equal "two" "$(mock_get_call_stdin "${mock_curl}" 2)"
  assert_equal "two" "$(mock_get_call_stdin "${mock_curl}")"
}

@test "mock_set_record_stdin leaves the input readable to a side effect" {
  mock_curl="$(mock_command "curl")"
  mock_set_record_stdin "${mock_curl}"
  mock_set_side_effect "${mock_curl}" "cat >'${BATS_TEST_TMPDIR}/side_effect'"

  printf 'body\n\n' | curl example.com

  mock_assert_call_stdin "${mock_curl}" $'body\n\n'
  cmp <(printf 'body\n\n') "${BATS_TEST_TMPDIR}/side_effect"
}

@test "mock_set_record_stdin leaves the input readable to a forwarded command" {
  mock_sort="$(mock_command "sort")"
  mock_set_record_stdin "${mock_sort}"
  mock_set_forward "${mock_sort}"

  printf 'b\na\n' | sort >"${BATS_TEST_TMPDIR}/sorted"

  mock_assert_call_stdin "${mock_sort}" $'b\na\n'
  cmp <(printf 'a\nb\n') "${BATS_TEST_TMPDIR}/sorted"
}

@test "mock_set_record_stdin records the input of a rejected call" {
  mock_curl="$(mock_command "curl")"
  mock_set_record_stdin "${mock_curl}"
  mock_set_status "${mock_curl}" 0 2

  run curl example.com <<<"body"
  assert_failure
  assert_output_contains "received a call that no expectation covers"

  mock_assert_call_stdin "${mock_curl}" $'body\n'
}

@test "mock_set_record_stdin with a closed STDIN" {
  mock_curl="$(mock_command "curl")"
  mock_set_record_stdin "${mock_curl}"
  mock_set_output "${mock_curl}" "response"

  # Under 'run', the pipe that captures the output would take the closed
  # descriptor.
  curl example.com <&- >"${BATS_TEST_TMPDIR}/output" 2>&1

  assert_equal "response" "$(cat "${BATS_TEST_TMPDIR}/output")"
  mock_assert_call_stdin "${mock_curl}" ""
}

@test "mock_set_record_stdin keeps the recorded input private" {
  skip_without_modes

  umask 022
  mock_curl="$(mock_command "curl")"
  mock_set_record_stdin "${mock_curl}"

  echo "secret" | curl example.com

  assert_file_mode "${mock_curl}.stdin.1" 600
}

@test "A mock without recording leaves STDIN to the caller" {
  mock_curl="$(mock_command "curl")"
  mock_set_output "${mock_curl}" "response"

  local -a seen=()
  local line
  while IFS= read -r line; do
    curl "${line}" >/dev/null
    seen+=("${line}")
  done < <(printf 'one\ntwo\nthree\n')

  assert_equal "one two three" "${seen[*]}"
  assert_file_not_exists "${mock_curl}.stdin.1"
}

@test "mock_set_record_stdin can be turned off" {
  mock_curl="$(mock_command "curl")"
  mock_set_record_stdin "${mock_curl}"
  echo "one" | curl example.com

  mock_set_record_stdin "${mock_curl}" 0
  curl example.com < <(echo "two")

  mock_assert_call_stdin "${mock_curl}" $'one\n' 1

  run mock_get_call_stdin "${mock_curl}" 2
  assert_failure
  assert_output_contains "Mock 'curl' did not record the input of call '2'."
}

@test "mock_set_record_stdin with invalid arguments" {
  mock_curl="$(mock_command "curl")"

  run mock_set_record_stdin "${mock_curl}" "yes"
  assert_failure
  assert_output_contains "STDIN recording must be '0' or '1', got 'yes'."

  run mock_set_record_stdin "${BATS_TEST_TMPDIR}/not_a_mock"
  assert_failure
  assert_output_contains "does not exist. Create it with 'mock_command' first."
}

@test "mock_get_call_stdin and mock_assert_call_stdin without a recording" {
  mock_curl="$(mock_command "curl")"

  curl example.com <<<"body"

  run mock_get_call_stdin "${mock_curl}"
  assert_failure
  assert_output_contains "Mock 'curl' did not record the input of call '1'. Enable recording with 'mock_set_record_stdin' before the call."

  run mock_assert_call_stdin "${mock_curl}" ""
  assert_failure
  assert_output_contains "Mock 'curl' did not record the input of call '1'."
}

@test "mock_get_call_stdin and mock_assert_call_stdin when not called enough times" {
  mock_curl="$(mock_command "curl")"
  mock_set_record_stdin "${mock_curl}"
  echo "body" | curl example.com

  run mock_get_call_stdin "${mock_curl}" 2
  assert_failure
  assert_output_contains "Mock must be called at least '2' time(s)"

  run mock_assert_call_stdin "${mock_curl}" "body" 2
  assert_failure
  assert_output_contains "Mock must be called at least '2' time(s)"
}

@test "mock_assert_call_stdin" {
  mock_curl="$(mock_command "curl")"
  mock_set_record_stdin "${mock_curl}"

  printf 'one' | curl example.com
  printf 'two\n' | curl example.com

  mock_assert_call_stdin "${mock_curl}" "one" 1
  mock_assert_call_stdin "${mock_curl}" $'two\n' 2
  mock_assert_call_stdin "${mock_curl}" $'two\n'
}

@test "mock_assert_call_stdin with a mismatch" {
  mock_curl="$(mock_command "curl")"
  mock_set_record_stdin "${mock_curl}"

  printf 'one' | curl example.com
  printf 'two\n' | curl example.com

  run mock_assert_call_stdin "${mock_curl}" "other" 1
  assert_failure
  assert_output_contains "Mock received unexpected input"
  assert_output_contains "command  : curl"
  assert_output_contains "call     : 1"
  assert_output_contains "expected : other"
  assert_output_contains "actual   : one"

  # A pattern character is compared literally.
  run mock_assert_call_stdin "${mock_curl}" "*" 1
  assert_failure

  # A missing trailing newline is a mismatch.
  run mock_assert_call_stdin "${mock_curl}" "two" 2
  assert_failure
  assert_output_contains "--- expected"
}

@test "mock_assert_call_stdin with a NUL byte in the input" {
  mock_curl="$(mock_command "curl")"
  mock_set_record_stdin "${mock_curl}"

  printf 'a\0b' | curl example.com

  run mock_assert_call_stdin "${mock_curl}" "a"
  assert_failure
  assert_output_contains "Input of call '1' holds a NUL byte"
}

@test "mock_assert_call_stdin keeps each conditional on 1 trace line" {
  local trace="${BATS_TEST_TMPDIR}/trace.log"
  mock_curl="$(mock_command "curl")"
  mock_set_record_stdin "${mock_curl}"
  printf 'first\nsecond\n' | curl example.com

  trace_run "${trace}" mock_assert_call_stdin "${mock_curl}" $'first\nsecond\n'

  assert_trace_single_line "${trace}" '+ mock_assert_call_stdin '
}

##
## Argument specifications.
##

@test "mock_spec_add" {
  mock_git="$(mock_command "git")"

  assert_equal "${mock_git}.spec.1" "$(mock_spec_add "${mock_git}")"
  assert_equal "${mock_git}.spec.2" "$(mock_spec_add "${mock_git}")"

  run mock_spec_add "${BATS_TEST_TMPDIR}/not_a_mock"
  assert_failure
  assert_output_contains "does not exist. Create it with 'mock_command' first."
}

@test "mock_spec_arg equals" {
  mock_git="$(mock_command "git")"
  spec="$(mock_spec_add "${mock_git}")"
  mock_spec_arg "${spec}" 1 equals "status"

  _mock_spec_matches "${spec}" "status"

  run _mock_spec_matches "${spec}" "log"
  assert_failure
  run _mock_spec_matches "${spec}" "STATUS"
  assert_failure
  run _mock_spec_matches "${spec}"
  assert_failure
}

@test "mock_spec_arg not_equals" {
  mock_git="$(mock_command "git")"
  spec="$(mock_spec_add "${mock_git}")"
  mock_spec_arg "${spec}" 1 not_equals "status"

  _mock_spec_matches "${spec}" "log"

  run _mock_spec_matches "${spec}" "status"
  assert_failure
}

@test "mock_spec_arg starts_with" {
  mock_git="$(mock_command "git")"
  spec="$(mock_spec_add "${mock_git}")"
  mock_spec_arg "${spec}" 1 starts_with "https://"

  _mock_spec_matches "${spec}" "https://example.com"
  _mock_spec_matches "${spec}" "HTTPS://example.com"

  run _mock_spec_matches "${spec}" "git@example.com"
  assert_failure
}

@test "mock_spec_arg not_starts_with" {
  mock_git="$(mock_command "git")"
  spec="$(mock_spec_add "${mock_git}")"
  mock_spec_arg "${spec}" 1 not_starts_with "https://"

  _mock_spec_matches "${spec}" "git@example.com"

  run _mock_spec_matches "${spec}" "https://example.com"
  assert_failure
  run _mock_spec_matches "${spec}" "HTTPS://example.com"
  assert_failure
}

@test "mock_spec_arg starts_with_case" {
  mock_git="$(mock_command "git")"
  spec="$(mock_spec_add "${mock_git}")"
  mock_spec_arg "${spec}" 1 starts_with_case "https://"

  _mock_spec_matches "${spec}" "https://example.com"

  run _mock_spec_matches "${spec}" "HTTPS://example.com"
  assert_failure
}

@test "mock_spec_arg not_starts_with_case" {
  mock_git="$(mock_command "git")"
  spec="$(mock_spec_add "${mock_git}")"
  mock_spec_arg "${spec}" 1 not_starts_with_case "https://"

  _mock_spec_matches "${spec}" "HTTPS://example.com"

  run _mock_spec_matches "${spec}" "https://example.com"
  assert_failure
}

@test "mock_spec_arg ends_with" {
  mock_git="$(mock_command "git")"
  spec="$(mock_spec_add "${mock_git}")"
  mock_spec_arg "${spec}" 1 ends_with ".git"

  _mock_spec_matches "${spec}" "https://example.com/repo.git"
  _mock_spec_matches "${spec}" "https://example.com/repo.GIT"

  run _mock_spec_matches "${spec}" "https://example.com/repo"
  assert_failure
}

@test "mock_spec_arg not_ends_with" {
  mock_git="$(mock_command "git")"
  spec="$(mock_spec_add "${mock_git}")"
  mock_spec_arg "${spec}" 1 not_ends_with ".git"

  _mock_spec_matches "${spec}" "https://example.com/repo"

  run _mock_spec_matches "${spec}" "https://example.com/repo.git"
  assert_failure
  run _mock_spec_matches "${spec}" "https://example.com/repo.GIT"
  assert_failure
}

@test "mock_spec_arg ends_with_case" {
  mock_git="$(mock_command "git")"
  spec="$(mock_spec_add "${mock_git}")"
  mock_spec_arg "${spec}" 1 ends_with_case ".git"

  _mock_spec_matches "${spec}" "https://example.com/repo.git"

  run _mock_spec_matches "${spec}" "https://example.com/repo.GIT"
  assert_failure
}

@test "mock_spec_arg not_ends_with_case" {
  mock_git="$(mock_command "git")"
  spec="$(mock_spec_add "${mock_git}")"
  mock_spec_arg "${spec}" 1 not_ends_with_case ".git"

  _mock_spec_matches "${spec}" "https://example.com/repo.GIT"

  run _mock_spec_matches "${spec}" "https://example.com/repo.git"
  assert_failure
}

@test "mock_spec_arg contains" {
  mock_git="$(mock_command "git")"
  spec="$(mock_spec_add "${mock_git}")"
  mock_spec_arg "${spec}" 1 contains "example"

  _mock_spec_matches "${spec}" "https://example.com/repo.git"
  _mock_spec_matches "${spec}" "https://EXAMPLE.com/repo.git"

  run _mock_spec_matches "${spec}" "https://other.com/repo.git"
  assert_failure
}

@test "mock_spec_arg not_contains" {
  mock_git="$(mock_command "git")"
  spec="$(mock_spec_add "${mock_git}")"
  mock_spec_arg "${spec}" 1 not_contains "example"

  _mock_spec_matches "${spec}" "https://other.com/repo.git"

  run _mock_spec_matches "${spec}" "https://example.com/repo.git"
  assert_failure
  run _mock_spec_matches "${spec}" "https://EXAMPLE.com/repo.git"
  assert_failure
}

@test "mock_spec_arg contains_case" {
  mock_git="$(mock_command "git")"
  spec="$(mock_spec_add "${mock_git}")"
  mock_spec_arg "${spec}" 1 contains_case "example"

  _mock_spec_matches "${spec}" "https://example.com/repo.git"

  run _mock_spec_matches "${spec}" "https://EXAMPLE.com/repo.git"
  assert_failure
}

@test "mock_spec_arg not_contains_case" {
  mock_git="$(mock_command "git")"
  spec="$(mock_spec_add "${mock_git}")"
  mock_spec_arg "${spec}" 1 not_contains_case "example"

  _mock_spec_matches "${spec}" "https://EXAMPLE.com/repo.git"

  run _mock_spec_matches "${spec}" "https://example.com/repo.git"
  assert_failure
}

@test "mock_spec_arg matches" {
  mock_git="$(mock_command "git")"
  spec="$(mock_spec_add "${mock_git}")"
  mock_spec_arg "${spec}" 1 matches '^v[0-9]+$'

  _mock_spec_matches "${spec}" "v42"
  _mock_spec_matches "${spec}" "V42"

  run _mock_spec_matches "${spec}" "v42.1"
  assert_failure
}

@test "mock_spec_arg not_matches" {
  mock_git="$(mock_command "git")"
  spec="$(mock_spec_add "${mock_git}")"
  mock_spec_arg "${spec}" 1 not_matches '^v[0-9]+$'

  _mock_spec_matches "${spec}" "v42.1"

  run _mock_spec_matches "${spec}" "v42"
  assert_failure
  run _mock_spec_matches "${spec}" "V42"
  assert_failure
}

@test "mock_spec_arg matches_case" {
  mock_git="$(mock_command "git")"
  spec="$(mock_spec_add "${mock_git}")"
  mock_spec_arg "${spec}" 1 matches_case '^v[0-9]+$'

  _mock_spec_matches "${spec}" "v42"

  run _mock_spec_matches "${spec}" "V42"
  assert_failure
}

@test "mock_spec_arg not_matches_case" {
  mock_git="$(mock_command "git")"
  spec="$(mock_spec_add "${mock_git}")"
  mock_spec_arg "${spec}" 1 not_matches_case '^v[0-9]+$'

  _mock_spec_matches "${spec}" "V42"

  run _mock_spec_matches "${spec}" "v42"
  assert_failure
}

@test "mock_spec_arg present" {
  mock_git="$(mock_command "git")"
  spec="$(mock_spec_add "${mock_git}")"
  mock_spec_arg "${spec}" 2 present

  _mock_spec_matches "${spec}" "status" "--short"
  # An empty argument is still an argument.
  _mock_spec_matches "${spec}" "status" ""

  run _mock_spec_matches "${spec}" "status"
  assert_failure
}

@test "mock_spec_arg not_present" {
  mock_git="$(mock_command "git")"
  spec="$(mock_spec_add "${mock_git}")"
  mock_spec_arg "${spec}" 2 not_present

  _mock_spec_matches "${spec}" "status"

  run _mock_spec_matches "${spec}" "status" "--short"
  assert_failure
}

@test "mock_spec_arg equals at any position" {
  mock_git="$(mock_command "git")"
  spec="$(mock_spec_add "${mock_git}")"
  mock_spec_arg "${spec}" '*' equals "--force"

  _mock_spec_matches "${spec}" "push" "--force"
  _mock_spec_matches "${spec}" "--force" "push"

  run _mock_spec_matches "${spec}" "push"
  assert_failure
}

@test "mock_spec_arg not_equals at any position" {
  mock_git="$(mock_command "git")"
  spec="$(mock_spec_add "${mock_git}")"
  mock_spec_arg "${spec}" '*' not_equals "--force"

  _mock_spec_matches "${spec}" "push" "origin"

  # At '*' the negation requires that no argument matches.
  run _mock_spec_matches "${spec}" "push" "--force"
  assert_failure
}

@test "mock_spec_arg present at any position" {
  mock_git="$(mock_command "git")"
  spec="$(mock_spec_add "${mock_git}")"
  mock_spec_arg "${spec}" '*' present

  _mock_spec_matches "${spec}" "status"

  run _mock_spec_matches "${spec}"
  assert_failure
}

@test "mock_spec_arg repeated at any position" {
  mock_git="$(mock_command "git")"
  spec="$(mock_spec_add "${mock_git}")"
  mock_spec_arg "${spec}" '*' equals "--force"
  mock_spec_arg "${spec}" '*' equals "--quiet"

  _mock_spec_matches "${spec}" "push" "--force" "--quiet"

  run _mock_spec_matches "${spec}" "push" "--force"
  assert_failure
}

@test "mock_spec_arg reads line endings as the assertions do" {
  mock_git="$(mock_command "git")"

  spec="$(mock_spec_add "${mock_git}")"
  mock_spec_arg "${spec}" 1 ends_with ".json"
  _mock_spec_matches "${spec}" $'config.json\r'
  run _mock_spec_matches "${spec}" $'config.yml\r'
  assert_failure

  spec="$(mock_spec_add "${mock_git}")"
  mock_spec_arg "${spec}" 1 equals "config.json"
  _mock_spec_matches "${spec}" "config.json"
  run _mock_spec_matches "${spec}" $'config.json\r'
  assert_failure

  spec="$(mock_spec_add "${mock_git}")"
  mock_spec_arg "${spec}" 1 contains $'\r'
  _mock_spec_matches "${spec}" $'config.json\r'
  run _mock_spec_matches "${spec}" "config.json"
  assert_failure

  spec="$(mock_spec_add "${mock_git}")"
  mock_spec_arg "${spec}" 1 matches $'^[^\r]*$'
  _mock_spec_matches "${spec}" "config.json"
  run _mock_spec_matches "${spec}" $'config.json\r'
  assert_failure
}

@test "mock_spec_arg with invalid input" {
  mock_git="$(mock_command "git")"
  spec="$(mock_spec_add "${mock_git}")"
  mock_spec_arg "${spec}" 1 equals "status"

  run mock_spec_arg "${BATS_TEST_TMPDIR}/not_a_spec" 1 equals "status"
  assert_failure
  assert_output_contains "Create it with 'mock_spec_add' first."

  run mock_spec_arg "${spec}" 0 equals "status"
  assert_failure
  assert_output_contains "Position '0' is not a positive integer or '*'."

  run mock_spec_arg "${spec}" "first" equals "status"
  assert_failure
  assert_output_contains "Position 'first' is not a positive integer or '*'."

  run mock_spec_arg "${spec}" 2 startswith "https://"
  assert_failure
  assert_output_contains "Matcher 'startswith' is not known."

  # 'equals' compares exactly and 'present' reads no needle, so neither takes
  # the '_case' suffix.
  run mock_spec_arg "${spec}" 2 equals_case "status"
  assert_failure
  assert_output_contains "Matcher 'equals_case' is not known."

  run mock_spec_arg "${spec}" 2 present_case
  assert_failure
  assert_output_contains "Matcher 'present_case' is not known."

  run mock_spec_arg "${spec}" 2 present "value"
  assert_failure
  assert_output_contains "Matcher 'present' takes no value."

  run mock_spec_arg "${spec}" 2 equals
  assert_failure
  assert_output_contains "Matcher 'equals' requires a value."

  run mock_spec_arg "${spec}" 2 matches '['
  assert_failure
  assert_output_contains "Invalid regular expression '['."

  run mock_spec_arg "${spec}" 2 matches_case '['
  assert_failure
  assert_output_contains "Invalid regular expression '['."

  # A position constrained twice would make the outcome depend on which of the
  # two constraints was consulted first.
  run mock_spec_arg "${spec}" 1 contains "stat"
  assert_failure
  assert_output_contains "Position '1' is already constrained by this specification."
}

@test "mock_spec_count" {
  mock_git="$(mock_command "git")"
  spec="$(mock_spec_add "${mock_git}")"
  mock_spec_count "${spec}" 2

  _mock_spec_matches "${spec}" "status" "--short"

  run _mock_spec_matches "${spec}" "status"
  assert_failure
  run _mock_spec_matches "${spec}" "status" "--short" "--branch"
  assert_failure

  run mock_spec_count "${BATS_TEST_TMPDIR}/not_a_spec" 2
  assert_failure
  assert_output_contains "Create it with 'mock_spec_add' first."

  run mock_spec_count "${spec}" "two"
  assert_failure
  assert_output_contains "Count 'two' is not a non-negative integer."
}

@test "mock_spec_env selects the response of calls with the same arguments" {
  mock_deploy="$(mock_command "deploy")"

  production="$(mock_spec_add "${mock_deploy}")"
  mock_spec_arg "${production}" 1 equals "start"
  mock_spec_env "${production}" "APP_ENV" equals "production"
  mock_spec_set_output "${production}" "to production"

  empty="$(mock_spec_add "${mock_deploy}")"
  mock_spec_env "${empty}" "APP_ENV" equals ""
  mock_spec_set_output "${empty}" "to empty"

  unset="$(mock_spec_add "${mock_deploy}")"
  mock_spec_env "${unset}" "APP_ENV" not_present
  mock_spec_set_output "${unset}" "to unset"

  unset APP_ENV

  APP_ENV="production" run deploy start
  assert_success
  assert_output "to production"

  APP_ENV="" run deploy start
  assert_success
  assert_output "to empty"

  run deploy start
  assert_success
  assert_output "to unset"

  # The argument constraint of the first specification does not hold.
  APP_ENV="production" run deploy stop
  assert_failure
}

@test "mock_spec_env with every matcher" {
  mock_deploy="$(mock_command "deploy")"
  local env_file="${BATS_TEST_TMPDIR}/env"

  # Matcher, needle, then whether 'Release-42', an empty value and an unset
  # variable are accepted.
  declare -a TEST_CASES=(
    "equals" "Release-42" 1 0 0
    "not_equals" "Release-42" 0 1 1
    "equals" "release-42" 0 0 0
    "starts_with" "release" 1 0 0
    "not_starts_with" "release" 0 1 1
    "starts_with_case" "release" 0 0 0
    "not_starts_with_case" "release" 1 1 1
    "ends_with" "-42" 1 0 0
    "not_ends_with" "-42" 0 1 1
    "ends_with_case" "-42" 1 0 0
    "not_ends_with_case" "-42" 0 1 1
    "contains" "LEASE" 1 0 0
    "not_contains" "LEASE" 0 1 1
    "contains_case" "LEASE" 0 0 0
    "not_contains_case" "LEASE" 1 1 1
    "matches" "^release-[0-9]+$" 1 0 0
    "not_matches" "^release-[0-9]+$" 0 1 1
    "matches_case" "^release-[0-9]+$" 0 0 0
    "not_matches_case" "^release-[0-9]+$" 1 1 1
    "present" "" 1 1 0
    "not_present" "" 0 0 1
  )

  local i
  local j
  for ((i = 0; i < ${#TEST_CASES[@]}; i += 5)); do
    local matcher="${TEST_CASES[i]}"
    spec="$(mock_spec_add "${mock_deploy}")"

    case "${matcher}" in
      present | not_present) mock_spec_env "${spec}" "APP_TAG" "${matcher}" ;;
      *) mock_spec_env "${spec}" "APP_TAG" "${matcher}" "${TEST_CASES[i + 1]}" ;;
    esac

    local -a records=('declare -x APP_TAG="Release-42"' 'declare -x APP_TAG=""' '')
    for j in 0 1 2; do
      printf '%s\n' "${records[j]}" >"${env_file}"

      local accepted=0
      _mock_spec_env_matches "${spec}" "${env_file}" && accepted=1
      assert_equal "${matcher} ${j}: ${TEST_CASES[i + 2 + j]}" "${matcher} ${j}: ${accepted}"
    done
  done
}

@test "mock_spec_env requires every constraint" {
  mock_deploy="$(mock_command "deploy")"

  spec="$(mock_spec_add "${mock_deploy}")"
  mock_spec_env "${spec}" "APP_ENV" equals "production"
  mock_spec_env "${spec}" "APP_REGION" starts_with "eu-"
  mock_spec_set_output "${spec}" "matched"

  APP_ENV="production" APP_REGION="eu-west-1" run deploy
  assert_success
  assert_output "matched"

  APP_ENV="production" APP_REGION="us-east-1" run deploy
  assert_failure

  APP_REGION="eu-west-1" run deploy
  assert_failure
}

@test "mock_spec_env with the names of the variables the mock uses" {
  mock_deploy="$(mock_command "deploy")"

  # Every name is a variable of the generated mock or of the functions that
  # match the call.
  local -a names=(mock call_num var name line spec spec_num env_file env_num i matcher value negate actual actuals position)
  local variable

  for variable in "${names[@]}"; do
    spec="$(mock_spec_add "${mock_deploy}")"
    mock_spec_arg "${spec}" 1 equals "${variable}"
    mock_spec_env "${spec}" "${variable}" equals "from the caller"
    mock_spec_set_output "${spec}" "matched"

    spec="$(mock_spec_add "${mock_deploy}")"
    mock_spec_arg "${spec}" 1 equals "${variable}"
    mock_spec_env "${spec}" "${variable}" not_present
    mock_spec_set_output "${spec}" "unset"
  done

  for variable in "${names[@]}"; do
    run env "${variable}=from the caller" deploy "${variable}"
    assert_success
    assert_output "matched"

    run env -u "${variable}" deploy "${variable}"
    assert_success
    assert_output "unset"
  done
}

@test "mock_spec_env sees only exported variables" {
  mock_deploy="$(mock_command "deploy")"

  spec="$(mock_spec_add "${mock_deploy}")"
  mock_spec_env "${spec}" "APP_LOCAL" present
  mock_spec_set_output "${spec}" "matched"

  APP_LOCAL="value"
  run deploy
  assert_failure

  export APP_LOCAL
  run deploy
  assert_success
  assert_output "matched"
}

@test "mock_spec_env compares a value that spans lines" {
  mock_deploy="$(mock_command "deploy")"

  spec="$(mock_spec_add "${mock_deploy}")"
  mock_spec_env "${spec}" "APP_KEY" equals $'first\nsecond\n'
  mock_spec_set_output "${spec}" "matched"

  APP_KEY=$'first\nsecond\n' run deploy
  assert_success
  assert_output "matched"

  APP_KEY=$'first\nsecond' run deploy
  assert_failure

  # A value that looks like a record does not declare a variable.
  spec="$(mock_spec_add "${mock_deploy}")"
  mock_spec_env "${spec}" "APP_FAKE" present

  APP_KEY=$'first\ndeclare -x APP_FAKE="1"' run deploy
  assert_failure
}

@test "mock_spec_env with a mocked function" {
  deploy() { echo "original"; }
  mock_function "deploy" mock_deploy

  # shellcheck disable=SC2154
  spec="$(mock_spec_add "${mock_deploy}")"
  mock_spec_env "${spec}" "APP_ENV" equals "production"
  mock_spec_set_output "${spec}" "matched"

  APP_ENV="production" run deploy
  assert_success
  assert_output "matched"

  APP_ENV="preview" run deploy
  assert_failure
}

@test "mock_spec_env constraints are listed for a rejected call" {
  mock_deploy="$(mock_command "deploy")"

  spec="$(mock_spec_add "${mock_deploy}")"
  mock_spec_arg "${spec}" 1 equals "start"
  mock_spec_env "${spec}" "APP_ENV" equals "production"
  mock_spec_env "${spec}" "APP_DEBUG" not_present

  APP_ENV="secret" run deploy start
  assert_failure
  assert_output_contains "specification 1: argument 1 equals 'start', variable APP_ENV equals 'production', variable APP_DEBUG not_present"
  assert_output_not_contains "secret"

  run mock_verify
  assert_failure
  assert_output_contains "variable APP_ENV equals 'production', variable APP_DEBUG not_present"
}

@test "mock_spec_env with invalid input" {
  mock_deploy="$(mock_command "deploy")"
  spec="$(mock_spec_add "${mock_deploy}")"
  mock_spec_env "${spec}" "APP_ENV" equals "production"

  run mock_spec_env "${BATS_TEST_TMPDIR}/not_a_spec" "APP_ENV" present
  assert_failure
  assert_output_contains "Create it with 'mock_spec_add' first."

  local name
  for name in "" "1APP" "APP-ENV" "APP ENV" "APP[0]" $'APP\nENV'; do
    run mock_spec_env "${spec}" "${name}" present
    assert_failure
    assert_output_contains "Variable name '${name}' is not valid."
  done

  run mock_spec_env "${spec}" "APP_TAG" startswith "v"
  assert_failure
  assert_output_contains "Matcher 'startswith' is not known."

  run mock_spec_env "${spec}" "APP_TAG" present "value"
  assert_failure
  assert_output_contains "Matcher 'present' takes no value."

  run mock_spec_env "${spec}" "APP_TAG" equals
  assert_failure
  assert_output_contains "Matcher 'equals' requires a value."

  run mock_spec_env "${spec}" "APP_TAG" matches '['
  assert_failure
  assert_output_contains "Invalid regular expression '['."

  run mock_spec_env "${spec}" "APP_ENV" contains "prod"
  assert_failure
  assert_output_contains "Variable 'APP_ENV' is already constrained by this specification."

  # A rejected constraint leaves the specification unchanged.
  assert_equal "variable APP_ENV equals 'production'" "$(_mock_spec_describe "${spec}")"
}

@test "mock_get_call_env returns the value the caller gave a variable the mock uses" {
  mock_curl="$(mock_command "curl")"

  mock="first" call_num="second" var="third" curl example.com

  assert_equal "first" "$(mock_get_call_env "${mock_curl}" "mock")"
  assert_equal "second" "$(mock_get_call_env "${mock_curl}" "call_num")"
  assert_equal "third" "$(mock_get_call_env "${mock_curl}" "var")"
}

@test "_mock_env_read" {
  local env_file="${BATS_TEST_TMPDIR}/env"
  printf '%s\n' 'declare -x APP_ENV="production"' 'declare -x APP_BARE' 'declare -rx SHELLOPTS="braceexpand"' >"${env_file}"

  run _mock_env_read "${env_file}" "APP_ENV"
  assert_success
  assert_output "production."

  # Exported without a value.
  run _mock_env_read "${env_file}" "APP_BARE"
  assert_failure

  run _mock_env_read "${env_file}" "APP_MISSING"
  assert_failure
}

@test "_mock_match_value with an unknown matcher" {
  run _mock_match_value "value" "unknown" "needle"
  assert_failure
}

@test "_mock_match_index picks the first matching specification" {
  mock_git="$(mock_command "git")"

  broad="$(mock_spec_add "${mock_git}")"
  mock_spec_arg "${broad}" 1 starts_with "s"
  mock_spec_set_output "${broad}" "broad"

  narrow="$(mock_spec_add "${mock_git}")"
  mock_spec_arg "${narrow}" 1 equals "status"
  mock_spec_set_output "${narrow}" "narrow"

  run git status
  assert_success
  assert_output "broad"

  assert_equal "1" "$(_mock_match_index "${mock_git}" 1 "status")"

  run _mock_match_index "${mock_git}" 1 "log"
  assert_failure
}

@test "_mock_spec_set_property through its wrappers" {
  mock_git="$(mock_command "git")"

  spec="$(mock_spec_add "${mock_git}")"
  mock_spec_arg "${spec}" 1 equals "push"
  mock_spec_set_status "${spec}" 3
  mock_spec_set_output "${spec}" "rejected"
  mock_spec_set_side_effect "${spec}" "touch ${BATS_TEST_TMPDIR}/pushed"

  other="$(mock_spec_add "${mock_git}")"
  mock_spec_arg "${other}" 1 equals "status"
  mock_spec_set_output "${other}" "clean"

  run git push
  assert_failure_status 3
  assert_output "rejected"
  assert_file_exists "${BATS_TEST_TMPDIR}/pushed"

  run git status
  assert_success
  assert_output "clean"
}

@test "_mock_spec_set_property from STDIN" {
  mock_git="$(mock_command "git")"

  spec="$(mock_spec_add "${mock_git}")"
  mock_spec_arg "${spec}" 1 equals "status"
  mock_spec_set_output "${spec}" - <<<"from stdin"

  run git status
  assert_success
  assert_output "from stdin"

  run mock_spec_set_output "${BATS_TEST_TMPDIR}/not_a_spec" "value"
  assert_failure
  assert_output_contains "Create it with 'mock_spec_add' first."
}

@test "_mock_set_property and _mock_spec_set_property keep each conditional on 1 trace line" {
  local trace="${BATS_TEST_TMPDIR}/trace.log"
  mock_git="$(mock_command "git")"
  spec="$(mock_spec_add "${mock_git}")"

  trace_run "${trace}" mock_set_output "${mock_git}" $'first\nsecond'
  trace_run "${trace}" mock_spec_set_output "${spec}" $'first\nsecond'
  trace_run "${trace}" mock_set_stderr "${mock_git}" $'first\nsecond'
  trace_run "${trace}" mock_spec_set_stderr "${spec}" $'first\nsecond'

  assert_trace_single_line "${trace}" '+ mock_set_output '
  assert_trace_single_line "${trace}" '+ mock_spec_set_output '
  assert_trace_single_line "${trace}" '+ mock_set_stderr '
  assert_trace_single_line "${trace}" '+ mock_spec_set_stderr '
}

@test "_mock_spec_set_property writes the value literally" {
  mock_git="$(mock_command "git")"

  flag="$(mock_spec_add "${mock_git}")"
  mock_spec_arg "${flag}" 1 equals "status"
  mock_spec_set_output "${flag}" "-n"

  escape="$(mock_spec_add "${mock_git}")"
  mock_spec_arg "${escape}" 1 equals "log"
  mock_spec_set_output "${escape}" 'first\nsecond'

  run git status
  assert_success
  assert_output "-n"

  run git log
  assert_success
  assert_output 'first\nsecond'
}

@test "Specification response falls back to the per-call and default responses" {
  mock_git="$(mock_command "git")"
  mock_set_output "${mock_git}" "default output"
  mock_set_output "${mock_git}" "first call output" 1

  spec="$(mock_spec_add "${mock_git}")"
  mock_spec_arg "${spec}" 1 equals "status"
  mock_spec_set_status "${spec}" 4

  run git status
  assert_failure_status 4
  assert_output "first call output"

  run git status
  assert_failure_status 4
  assert_output "default output"
}

@test "Argument specifications ignore the order of the calls" {
  mock_git="$(mock_command "git")"

  status_spec="$(mock_spec_add "${mock_git}")"
  mock_spec_arg "${status_spec}" 1 equals "status"
  mock_spec_set_output "${status_spec}" "clean"

  log_spec="$(mock_spec_add "${mock_git}")"
  mock_spec_arg "${log_spec}" 1 equals "log"
  mock_spec_set_output "${log_spec}" "commits"

  run git log
  assert_success
  assert_output "commits"

  run git status
  assert_success
  assert_output "clean"

  run git log
  assert_success
  assert_output "commits"
}

@test "_mock_spec_describe" {
  mock_git="$(mock_command "git")"

  spec="$(mock_spec_add "${mock_git}")"
  assert_equal "any call" "$(_mock_spec_describe "${spec}")"

  mock_spec_arg "${spec}" 1 equals "push"
  mock_spec_arg "${spec}" '*' not_equals "--force"
  mock_spec_arg "${spec}" 2 present
  mock_spec_count "${spec}" 3

  assert_equal "argument 1 equals 'push', some argument not_equals '--force', argument 2 present, 3 argument(s)" "$(_mock_spec_describe "${spec}")"
}

@test "_mock_spec_describe_all" {
  mock_git="$(mock_command "git")"

  assert_equal "" "$(_mock_spec_describe_all "${mock_git}")"

  first="$(mock_spec_add "${mock_git}")"
  mock_spec_arg "${first}" 1 equals "status"

  second="$(mock_spec_add "${mock_git}")"
  mock_spec_arg "${second}" 1 equals "push"

  assert_equal "  specification 1: argument 1 equals 'status'
  specification 2: argument 1 equals 'push'" "$(_mock_spec_describe_all "${mock_git}")"
}

@test "A call no specification accepts names the specifications" {
  mock_git="$(mock_command "git")"

  spec="$(mock_spec_add "${mock_git}")"
  mock_spec_arg "${spec}" 1 equals "status"

  run git log
  assert_failure
  assert_output_contains "Mock 'git' received a call that no expectation covers: git 'log'"
  assert_output_contains "specification 1: argument 1 equals 'status'"

  run mock_verify
  assert_failure
  assert_output_contains "Mock 'git' received a call that no expectation covers: git 'log'"
  assert_output_contains "specification 1: argument 1 equals 'status'"
}

@test "mock_set_forward" {
  mock_basename="$(mock_command "basename")"
  mock_set_forward "${mock_basename}"

  spec="$(mock_spec_add "${mock_basename}")"
  mock_spec_arg "${spec}" 1 equals "mocked"
  mock_spec_set_output "${spec}" "from the mock"

  run basename mocked
  assert_success
  assert_output "from the mock"

  run basename "${BATS_TEST_TMPDIR}/real.txt"
  assert_success
  assert_output "real.txt"

  # The forwarded call is recorded like any other.
  mock_assert_calls "basename 'mocked'" "basename '${BATS_TEST_TMPDIR}/real.txt'"

  mock_set_forward "${mock_basename}" 0
  assert_file_not_exists "${mock_basename}.forward"

  run mock_set_forward "${mock_basename}" "yes"
  assert_failure
  assert_output_contains "Forwarding must be '0' or '1', got 'yes'."

  run mock_set_forward "${BATS_TEST_TMPDIR}/not_a_mock"
  assert_failure
  assert_output_contains "does not exist. Create it with 'mock_command' first."
}

@test "mock_set_forward when the real command is not available" {
  mock_absent="$(mock_command "definitely_not_a_real_command")"
  mock_set_forward "${mock_absent}"

  # 'run -127' stops bats warning about the status it would otherwise read as a
  # mistake in the test.
  run -127 definitely_not_a_real_command
  assert_failure_status 127
  assert_output_contains "is not available to forward to"
}

@test "mock_set_forward when the real command is a shell builtin" {
  mock_echo="$(mock_command "echo")"
  mock_set_forward "${mock_echo}"

  # A builtin resolves to a bare name, which the forwarded lookup has to
  # resolve outside the mock directory rather than back into the mock.
  run _mock_forward_exec "${mock_echo}" "echo" "text"
  assert_success
  assert_output "text"
}

@test "_mock_forward_path keeps empty entries and entries that span lines" {
  assert_equal "/usr/bin:" "$(_mock_forward_path "/mock" "/mock:/usr/bin:")"
  assert_equal ":/usr/bin" "$(_mock_forward_path "/mock" ":/mock:/usr/bin")"
  assert_equal "/usr/bin::/bin" "$(_mock_forward_path "/mock" "/usr/bin::/mock:/bin")"
  assert_equal $'/one\ntwo:/bin' "$(_mock_forward_path "/mock" $'/one\ntwo:/mock:/bin')"
}

@test "_mock_forward_path removes the directory under another spelling" {
  local dir="${BATS_TEST_TMPDIR}/mocks"
  mkdir "${dir}" "${BATS_TEST_TMPDIR}/other"

  assert_equal "${BATS_TEST_TMPDIR}/other" "$(_mock_forward_path "${dir}" "${dir}/.:${BATS_TEST_TMPDIR}/other:${dir}//:${dir}/../mocks")"
}

@test "_mock_forward_path" {
  PATH="/one:${BATS_HELPERS_MOCK_TMPDIR}:/two" run _mock_forward_path "${BATS_HELPERS_MOCK_TMPDIR}"
  assert_success
  assert_output "/one:/two"
}

##
## Strictness.
##

@test "A mock without expectations answers every call" {
  mock_git="$(mock_command "git")"

  run git status
  assert_success
  assert_output ""

  mock_verify
}

@test "A response without a call index answers every call" {
  mock_git="$(mock_command "git")"
  mock_set_output "${mock_git}" "anything"

  run git status
  assert_success
  assert_output "anything"

  run git log
  assert_success
  assert_output "anything"

  mock_verify
}

@test "A call no expectation covers fails the call" {
  mock_git="$(mock_command "git")"
  mock_set_status "${mock_git}" 0 1

  git status

  run git log
  assert_failure
  assert_output_contains "Mock 'git' received a call that no expectation covers: git 'log'"
}

@test "mock_verify with an uncovered call" {
  mock_git="$(mock_command "git")"
  mock_set_status "${mock_git}" 0 1

  git status
  run git log
  assert_failure

  run mock_verify
  assert_failure
  assert_output_contains "Mock 'git' received a call that no expectation covers: git 'log'"
}

@test "A call an argument specification covers is not unexpected" {
  mock_git="$(mock_command "git")"

  spec="$(mock_spec_add "${mock_git}")"
  mock_spec_arg "${spec}" 1 equals "status"

  run git status
  assert_success

  mock_verify

  run git log
  assert_failure
  assert_output_contains "Mock 'git' received a call that no expectation covers: git 'log'"
}

@test "mock_verify with an unused per-call response" {
  mock_git="$(mock_command "git")"
  mock_set_status "${mock_git}" 0 1
  mock_set_output "${mock_git}" "second" 2

  git status

  run mock_verify
  assert_failure
  assert_output_contains "Mock 'git' has a response configured for call 2, but was called 1 time(s)"
}

@test "mock_verify with an unused argument specification" {
  mock_git="$(mock_command "git")"

  used="$(mock_spec_add "${mock_git}")"
  mock_spec_arg "${used}" 1 equals "status"

  unused="$(mock_spec_add "${mock_git}")"
  mock_spec_arg "${unused}" 1 equals "log"

  git status

  run mock_verify
  assert_failure
  assert_output_contains "Mock 'git' argument specification 2 never accepted a call"
  assert_output_not_contains "argument specification 1"
}

@test "mock_verify with explicit mocks" {
  mock_git="$(mock_command "git")"
  mock_curl="$(mock_command "curl")"
  mock_set_status "${mock_git}" 0 1
  mock_set_status "${mock_curl}" 0 1

  git status

  # The unmet expectation of a mock that was not named is not reported.
  mock_verify "${mock_git}"

  run mock_verify "${mock_curl}"
  assert_failure
  assert_output_contains "Mock 'curl' has a response configured for call 1, but was called 0 time(s)"

  run mock_verify "${BATS_TEST_TMPDIR}/not_a_mock"
  assert_failure
  assert_output_contains "does not exist. Create it with 'mock_command' first."
}

@test "mock_verify covers every mock of the test" {
  mock_git="$(mock_command "git")"
  mock_curl="$(mock_command "curl")"
  mock_set_status "${mock_git}" 0 1
  mock_set_status "${mock_git}" 0 2
  mock_set_status "${mock_curl}" 0 1

  git status

  run mock_verify
  assert_failure
  assert_output_contains "Mock 'git' has a response configured for call 2, but was called 1 time(s)"
  assert_output_contains "Mock 'curl' has a response configured for call 1, but was called 0 time(s)"
}

@test "mock_verify without mocks" {
  mock_verify
}

@test "mock_set_strict" {
  mock_git="$(mock_command "git")"
  mock_set_status "${mock_git}" 0 1

  mock_set_strict "${mock_git}" 0

  run git status
  assert_success
  run git log
  assert_success

  mock_set_strict "${mock_git}"

  run git status
  assert_failure
  assert_output_contains "received a call that no expectation covers"

  run mock_set_strict "${mock_git}" "yes"
  assert_failure
  assert_output_contains "Strictness must be '0' or '1', got 'yes'."

  run mock_set_strict "${BATS_TEST_TMPDIR}/not_a_mock"
  assert_failure
  assert_output_contains "does not exist. Create it with 'mock_command' first."
}

@test "_mock_strict_enabled" {
  mock_git="$(mock_command "git")"

  _mock_strict_enabled "${mock_git}"

  mock_set_strict "${mock_git}" 0

  run _mock_strict_enabled "${mock_git}"
  assert_failure

  run _mock_strict_enabled "${BATS_TEST_TMPDIR}/not_a_mock"
  assert_failure
}

@test "Strictness disabled in the environment does not disable the verification" {
  export BATS_HELPERS_MOCK_STRICT=0

  mock_git="$(mock_command "git")"
  mock_set_status "${mock_git}" 0 1
  mock_set_status "${mock_git}" 0 3

  run git status
  assert_success
  run git log
  assert_success

  # The verification still reports the expectations that went unmet.
  run mock_verify
  assert_failure
  assert_output_contains "Mock 'git' has a response configured for call 3, but was called 2 time(s)"
  assert_output_not_contains "no expectation covers"
}

@test "_mock_expect_ordinal records an index once" {
  mock_git="$(mock_command "git")"
  mock_set_status "${mock_git}" 0 1
  mock_set_output "${mock_git}" "first" 1

  run mock_verify
  assert_failure
  assert_output_contains "Mock 'git' has a response configured for call 1, but was called 0 time(s)"

  assert_equal 1 "$(grep -c '^1$' "${mock_git}.expect_ordinal")"
}

@test "_mock_expectations_exist" {
  mock_git="$(mock_command "git")"

  run _mock_expectations_exist "${mock_git}"
  assert_failure

  mock_set_status "${mock_git}" 0 1

  _mock_expectations_exist "${mock_git}"
}

##
## Stopping on a rejected call.
##

##
# Mocks 'git' so that it rejects 'log', and writes a script that calls it.
#
# Arguments:
#   1. code: Code of the script.
#   2. stop: '1' to stop the script on a rejected call. Optional, defaults
#      to '1'.
##
strict_stop_prepare() {
  mock_git="$(mock_command "git")"
  mock_set_status "${mock_git}" 0 1
  mock_set_strict_stop "${mock_git}" "${2:-1}"

  printf '#!/usr/bin/env bash\ngit status\n%s\necho "after"\n' "${1}" >"${BATS_TEST_TMPDIR}/script.sh"
  chmod +x "${BATS_TEST_TMPDIR}/script.sh"
}

##
# Prepares a script with 'strict_stop_prepare' and runs it.
#
# Arguments:
#   1. code: Code of the script.
#   2. stop: '1' to stop the script on a rejected call. Optional, defaults
#      to '1'.
##
strict_stop_run() {
  strict_stop_prepare "$@"
  run "${BATS_TEST_TMPDIR}/script.sh"
}

@test "mock_set_strict_stop stops the script at the rejected call" {
  # shellcheck disable=SC2016 # The script under test expands the variables.
  local -a scripts=(
    'git log || echo "fallback"'
    'if ! git log; then echo "fallback"; fi'
    'git log | cat || echo "fallback"'
    'echo "input" | git log || echo "fallback"'
    'value="$(git log)" || echo "fallback"'
    'value="$(git log | cat)"; echo "fallback"'
    '(git log || echo "fallback")'
    '( (git log; echo "fallback") | cat; echo "fallback")'
    'bash -c "git log || echo fallback; echo fallback"'
    'call() { git log || echo "fallback"; }; call'
  )

  local script
  for script in "${scripts[@]}"; do
    strict_stop_run "${script}"
    assert_equal 143 "${status}"
    assert_output_contains "Mock 'git' received a call that no expectation covers: git 'log'"
    assert_output_not_contains "fallback"
    assert_output_not_contains "after"
    assert_equal 2 "$(mock_get_call_num "${mock_git}")"

    run mock_verify "${mock_git}"
    assert_failure
    assert_output_contains "Mock 'git' received a call that no expectation covers: git 'log'"
  done
}

@test "A rejected call does not stop the script by default" {
  mock_git="$(mock_command "git")"
  mock_set_status "${mock_git}" 0 1
  git status

  run bash -c 'git log || echo "fallback"'
  assert_success
  assert_output_contains "received a call that no expectation covers"
  assert_output_contains "fallback"

  strict_stop_run 'git log || echo "fallback"' 0
  assert_success
  assert_output_contains "fallback"
  assert_output_contains "after"
}

@test "BATS_HELPERS_MOCK_STRICT_STOP" {
  export BATS_HELPERS_MOCK_STRICT_STOP=1

  mock_git="$(mock_command "git")"
  mock_set_status "${mock_git}" 0 1
  git status

  run bash -c 'git log || echo "fallback"'
  assert_equal 143 "${status}"
  assert_output_not_contains "fallback"

  mock_set_strict_stop "${mock_git}" 0

  run bash -c 'git log || echo "fallback"'
  assert_success
  assert_output_contains "fallback"
}

@test "mock_set_strict_stop has no effect on a permissive mock" {
  mock_git="$(mock_command "git")"
  mock_set_status "${mock_git}" 0 1
  mock_set_strict "${mock_git}" 0
  mock_set_strict_stop "${mock_git}"

  run bash -c 'git status; git log; echo "after"'
  assert_success
  assert_output "after"
}

@test "mock_set_strict_stop with a STDERR that cannot be written" {
  local script
  for script in 'git log 2>&- || echo "fallback"' 'git log 2> >(exec true) || echo "fallback"' 'git log 2>&1 | true || echo "fallback"'; do
    strict_stop_run "${script}"
    assert_equal 143 "${status}"
    assert_output_not_contains "fallback"
    assert_output_not_contains "after"
    assert_file_contains "${mock_git}.unexpected" "git 'log'"
  done
}

@test "_mock_strict_stop with an ancestor that cannot be identified" {
  run bash -c 'source "${1}"; _mock_process_command() { :; }; _mock_strict_stop; echo "after"' _ "${BATS_TEST_DIRNAME}/../src/mock.bash"
  assert_success
  assert_output "after"
}

@test "mock_set_strict_stop with invalid arguments" {
  mock_git="$(mock_command "git")"

  run mock_set_strict_stop "${mock_git}" "yes"
  assert_failure
  assert_output_contains "Stopping on a rejected call must be '0' or '1', got 'yes'."

  run mock_set_strict_stop "${BATS_TEST_TMPDIR}/not_a_mock"
  assert_failure
  assert_output_contains "does not exist. Create it with 'mock_command' first."

  run _mock_strict_stop_enabled "${BATS_TEST_TMPDIR}/not_a_mock"
  assert_failure
}

@test "mock_set_strict_stop runs the traps of the script" {
  strict_stop_run 'trap "echo cleaned" EXIT; git log || echo "fallback"'
  assert_equal 143 "${status}"
  assert_output_contains "cleaned"
  assert_output_not_contains "fallback"

  strict_stop_run 'trap "exit 3" TERM; git log || echo "fallback"'
  assert_equal 3 "${status}"
  assert_output_not_contains "fallback"

  # A script that handles the signal without exiting carries on.
  strict_stop_run 'trap "echo handled" TERM; git log || echo "fallback"'
  assert_success
  assert_output_contains "handled"
  assert_output_contains "fallback"
}

@test "mock_set_strict_stop does not signal BATS" {
  run "${BATS_ROOT}/bin/bats" --tap "${BATS_TEST_DIRNAME}/fixtures/mock_strict_stop.bats"
  assert_failure
  assert_output_contains_case "not ok 1 direct call"
  assert_output_contains_case "Mock 'git' received a call that no expectation covers: git 'log'"
  assert_output_contains_case "still running"
  assert_output_contains_case "ok 3 call under run"
  assert_output_not_contains_case "not ok 3"
  assert_output_contains_case "ok 4 call from a script"
  assert_output_not_contains_case "not ok 4"
  assert_output_contains_case "ok 5 last test"
}

@test "mock_set_strict_stop with a mocked function" {
  local mock_notify
  notify() { :; }
  mock_function "notify" mock_notify
  mock_set_status "${mock_notify}" 0 1
  mock_set_strict_stop "${mock_notify}"

  notify

  # The caller is a subshell of the test, which is a BATS process.
  run notify "again"
  assert_equal 1 "${status}"

  run bash -c 'notify "again" || echo "fallback"'
  assert_equal 143 "${status}"
  assert_output_not_contains "fallback"
}

@test "mock_set_strict_stop in sandbox mode with a mocked 'ps'" {
  mock_ps="$(mock_command "ps")"
  mock_git="$(mock_command "git")"
  mock_set_status "${mock_git}" 0 1
  mock_set_strict_stop "${mock_git}"
  mock_sandbox_enable

  run bash -c 'git status; git log || echo "fallback"'
  mock_sandbox_disable

  assert_equal 143 "${status}"
  assert_output_not_contains "fallback"
  assert_equal 0 "$(mock_get_call_num "${mock_ps}")"
}

@test "mock_set_strict_stop with a background process" {
  mock_git="$(mock_command "git")"
  mock_set_status "${mock_git}" 0 1
  mock_set_strict_stop "${mock_git}"

  process_start job bash -c 'git status; git log || echo "fallback"'
  retry_run 100 0.1 process_status job

  run process_status job
  assert_output 143

  run process_output job
  assert_output_contains "received a call that no expectation covers"
  assert_output_not_contains "fallback"
}

@test "mock_set_strict_stop with a caller that outlived the script" {
  mock_git="$(mock_command "git")"
  mock_set_status "${mock_git}" 0 1
  mock_set_strict_stop "${mock_git}"
  git status

  # BATS is not an ancestor of the call, so nothing is signalled.
  bash -c '(until [ -e "${1}/exited" ]; do sleep 0.1; done; git log; touch "${1}/fallback") >/dev/null 2>&1 3>&- &' _ "${BATS_TEST_TMPDIR}"
  touch "${BATS_TEST_TMPDIR}/exited"
  retry_run 100 0.1 test -e "${BATS_TEST_TMPDIR}/fallback"
  assert_equal 2 "$(mock_get_call_num "${mock_git}")"
}

@test "mock_set_strict_stop with a pseudo-terminal" {
  # LCOV_EXCL_START
  case "$(uname)" in
    MINGW* | MSYS* | CYGWIN*) skip "Pseudo-terminals are not available on this platform." ;;
  esac
  # LCOV_EXCL_STOP

  strict_stop_prepare 'git log || echo "fallback"'
  export SCRIPT_FILE="${BATS_TEST_TMPDIR}/script.sh"

  tui_run_pty
  assert_equal 143 "${status}"
  assert_output_contains "Mock 'git' received a call that no expectation covers: git 'log'"
  assert_output_not_contains "fallback"
}

@test "_mock_process_parent" {
  assert_equal "${PPID}" "$(_mock_process_parent "$$")"

  run _mock_process_parent 99999999
  assert_success
  assert_output ""
}

@test "_mock_process_is_harness" {
  _mock_process_is_harness "$$"

  run _mock_process_is_harness 99999999
  assert_equal 2 "${status}"

  sleep 60 3>&- &
  local pid="$!"
  # The new process has the command line of BATS until it runs 'sleep'.
  retry_run 50 0.1 eval "! _mock_process_is_harness ${pid}"
  kill "${pid}"
}

##
## Sandbox mode.
##
## Every test here disables the sandbox before it ends, so that the assertions
## that follow and BATS' own bookkeeping run with the real PATH.
##

@test "mock_sandbox_enable" {
  mock_command "curl" >/dev/null

  mock_sandbox_enable

  run curl --version
  assert_success

  # 'run -127' stops bats warning about the status it would otherwise read as a
  # mistake in the test.
  run -127 definitely_not_a_real_command
  mock_sandbox_disable

  assert_failure_status 127
  assert_output_contains "Command 'definitely_not_a_real_command' is not mocked and the mock sandbox is enabled"
}

@test "mock_sandbox_enable keeps the library working inside the sandbox" {
  mock_command "curl" >/dev/null

  mock_sandbox_enable

  curl --version

  # These assertions run 'diff', 'cat' and 'sed', so they pass only when the
  # commands of the library stay available.
  mock_assert_calls "curl '--version'"
  mock_verify

  run assert_equal "one" "two"
  mock_sandbox_disable

  assert_failure
}

@test "mock_sandbox_enable keeps the directory search working inside the sandbox" {
  mkdir -p "${BATS_TEST_TMPDIR}/dir"
  printf 'needle\n' >"${BATS_TEST_TMPDIR}/dir/text.txt"
  printf 'binary\000needle\n' >"${BATS_TEST_TMPDIR}/dir/binary.dat"

  mock_sandbox_enable

  assert_dir_contains_string "${BATS_TEST_TMPDIR}/dir" "needle"
  assert_dir_not_contains_string "${BATS_TEST_TMPDIR}/dir" "binary"

  mock_verify
}

@test "mock_sandbox_enable keeps the binary comparison working inside the sandbox" {
  printf 'one\000\n' >"${BATS_TEST_TMPDIR}/one.dat"
  printf 'two\000\n' >"${BATS_TEST_TMPDIR}/two.dat"

  mock_sandbox_enable

  assert_binary_files_equal "${BATS_TEST_TMPDIR}/one.dat" "${BATS_TEST_TMPDIR}/one.dat"
  assert_binary_files_not_equal "${BATS_TEST_TMPDIR}/one.dat" "${BATS_TEST_TMPDIR}/two.dat"

  mock_verify
}

@test "mock_sandbox_enable keeps the file helpers working inside the sandbox" {
  printf 'line1\nline2\n' >"${BATS_TEST_TMPDIR}/file.txt"

  mock_sandbox_enable

  file_trim "${BATS_TEST_TMPDIR}/file.txt"

  assert_file_contains "${BATS_TEST_TMPDIR}/file.txt" "line1"
  assert_file_not_contains "${BATS_TEST_TMPDIR}/file.txt" "line2"

  mock_verify
}

@test "mock_sandbox_enable keeps the fixture helpers working inside the sandbox" {
  fixture_create_dir "${BATS_TEST_TMPDIR}/tree" <<'FIXTURE'
-- b.txt --
two
-- a.txt --
one
FIXTURE

  mock_sandbox_enable

  run fixture_dump_dir "${BATS_TEST_TMPDIR}/tree"
  assert_success
  assert_output_contains $'-- a.txt --\none\n-- b.txt --\ntwo'

  mock_verify
}

@test "mock_sandbox_enable keeps retry_run working inside the sandbox" {
  ready_on_second_attempt() {
    [ -e "${BATS_TEST_TMPDIR}/attempted" ] && return 0
    touch "${BATS_TEST_TMPDIR}/attempted"
    return 1
  }

  mock_sandbox_enable

  retry_run 2 0 ready_on_second_attempt

  assert_equal 2 "${BATS_HELPERS_RETRY_ATTEMPTS}"

  mock_verify
}

@test "mock_sandbox_enable keeps tui_run working inside the sandbox" {
  export SCRIPT_FILE="tests/fixtures/tui_script.sh"

  declare -a answers=(
    "custom answer1"
    "custom answer2"
  )

  mock_sandbox_enable

  tui_run "${answers[@]}"

  assert_output_contains "custom answer2"

  mock_verify
}

@test "mock_sandbox_enable keeps the BATS harness working inside the sandbox" {
  mock_curl="$(mock_command "curl")"

  mock_sandbox_enable

  export MY_VAR="my value"

  # 'run --separate-stderr' shells out to 'mktemp' for the stream it splits off.
  run --separate-stderr curl "arg"
  mock_sandbox_disable

  assert_success
  assert_stderr ""
  assert_equal "my value" "$(mock_get_call_env "${mock_curl}" "MY_VAR")"
}

@test "mock_sandbox_enable with a seeded allow-list" {
  mock_sandbox_enable "basename"

  run basename "${BATS_TEST_TMPDIR}/real.txt"
  mock_sandbox_disable

  assert_success
  assert_output "real.txt"
}

@test "mock_sandbox_allow" {
  mock_sandbox_enable

  run -127 basename "${BATS_TEST_TMPDIR}/real.txt"
  assert_failure_status 127

  mock_sandbox_allow "basename"

  run basename "${BATS_TEST_TMPDIR}/real.txt"
  mock_sandbox_disable

  assert_success
  assert_output "real.txt"

  run mock_sandbox_report
  assert_success
  assert_output_contains "Command 'basename' is not mocked and the mock sandbox denied it"
  assert_output_contains "Command 'basename' ran for real, allowed by the mock sandbox"
}

@test "mock_sandbox_allow before the sandbox is enabled" {
  echo "content" >"${BATS_TEST_TMPDIR}/file.txt"

  # 'cat' is one of the commands the library itself runs, so enabling the
  # sandbox after it was allowed has a shim to leave alone.
  mock_sandbox_allow "cat"
  mock_sandbox_enable

  run cat "${BATS_TEST_TMPDIR}/file.txt"
  mock_sandbox_disable

  assert_success
  assert_output "content"

  run mock_sandbox_report 'allowed'
  assert_success
  assert_output_contains "Command 'cat' ran for real, allowed by the mock sandbox"
}

@test "mock_sandbox_allow keeps the real files of the base commands" {
  local -a names=()
  read -ra names <<<"$(_mock_sandbox_base_commands)"

  # Scripts stand in for the real commands, so that a write that reaches one
  # does not change the machine.
  local real_dir="${BATS_TEST_TMPDIR}/real"
  mkdir "${real_dir}"

  local name
  for name in "${names[@]}"; do
    printf '#!/bin/sh\nexec %q "$@"\n' "$(type -P "${name}")" >"${real_dir}/${name}"
    chmod +x "${real_dir}/${name}"
  done

  cp -R "${real_dir}" "${BATS_TEST_TMPDIR}/expected"
  PATH="${real_dir}:${PATH}"
  echo "content" >"${BATS_TEST_TMPDIR}/file.txt"

  # The first call allows the commands with the mode, and the second one after
  # the mode was enabled.
  mock_sandbox_enable "${names[@]}"
  mock_sandbox_allow "${names[@]}"

  run cat "${BATS_TEST_TMPDIR}/file.txt"
  assert_success
  assert_output "content"

  run bash -c 'echo "from bash"'
  mock_sandbox_disable
  assert_success
  assert_output "from bash"

  assert_dirs_equal "${BATS_TEST_TMPDIR}/expected" "${real_dir}"
  assert_symlink_not_exists "${BATS_HELPERS_MOCK_TMPDIR}/.sandbox/bin/cat"

  run mock_sandbox_report 'allowed'
  assert_success
  assert_output_contains "Command 'cat' ran for real, allowed by the mock sandbox"
  assert_output_contains "Command 'bash' ran for real, allowed by the mock sandbox"
}

@test "mock_sandbox_allow with invalid input" {
  run mock_sandbox_allow
  assert_failure
  assert_output_contains "At least one command name is required."

  run mock_sandbox_allow "definitely_not_a_real_command"
  assert_failure
  assert_output_contains "Command 'definitely_not_a_real_command' cannot be allowed: it is not on 'PATH'."
}

@test "mock_sandbox_disable" {
  path_before="${PATH}"

  mock_sandbox_enable
  mock_sandbox_disable

  assert_equal "${path_before}" "${PATH}"

  # The handler is gone, so the shell reports the failed lookup in its own words.
  run -127 definitely_not_a_real_command
  assert_failure_status 127
  assert_output_not_contains "the mock sandbox is enabled"

  run mock_sandbox_disable
  assert_failure
  assert_output_contains "Mock sandbox is not enabled. Enable it with 'mock_sandbox_enable' first."
}

@test "mock_sandbox_enabled" {
  run mock_sandbox_enabled
  assert_failure

  mock_sandbox_enable
  mock_sandbox_enabled
  mock_sandbox_disable

  run mock_sandbox_enabled
  assert_failure
}

@test "mock_sandbox_report" {
  run mock_sandbox_report
  assert_success
  assert_output ""

  run mock_sandbox_report "elsewhere"
  assert_failure
  assert_output_contains "Kind 'elsewhere' is not known. Use 'denied' or 'allowed'."

  mock_sandbox_enable

  run -127 definitely_not_a_real_command
  run -127 definitely_not_a_real_command
  mock_sandbox_disable

  # Named once, however many times it was called.
  run mock_sandbox_report 'denied'
  assert_success
  assert_output "Command 'definitely_not_a_real_command' is not mocked and the mock sandbox denied it"

  run mock_sandbox_report 'allowed'
  assert_success
  assert_output ""
}

@test "_mock_sandbox_deny" {
  # Without a report to write to, the diagnostic still names the command.
  run -127 _mock_sandbox_deny "curl"
  assert_failure_status 127
  assert_output_contains "Command 'curl' is not mocked and the mock sandbox is enabled"

  mock_sandbox_enable

  run -127 _mock_sandbox_deny "curl"
  mock_sandbox_disable

  assert_failure_status 127

  run mock_sandbox_report 'denied'
  assert_success
  assert_output "Command 'curl' is not mocked and the mock sandbox denied it"
}

@test "_mock_sandbox_deny escapes a name with control characters" {
  mock_sandbox_enable
  run -127 _mock_sandbox_deny $'one\nallowed two\e[2J'
  mock_sandbox_disable

  assert_failure_status 127
  assert_output_not_contains $'\e'
  assert_equal "1" "${#lines[@]}"

  run mock_sandbox_report 'allowed'
  assert_success
  assert_output ""

  run mock_sandbox_report 'denied'
  assert_success
  assert_output_contains_case 'one\nallowed two\E[2J'
}

@test "_mock_sandbox_real_path" {
  assert_equal "$(_mock_forward_path "${BATS_HELPERS_MOCK_TMPDIR}")" "$(_mock_sandbox_real_path)"

  path_before="${PATH}"

  mock_sandbox_enable
  real_path="$(_mock_sandbox_real_path)"
  mock_sandbox_disable

  assert_equal "$(_mock_forward_path "${BATS_HELPERS_MOCK_TMPDIR}" "${path_before}")" "${real_path}"
}

@test "_mock_sandbox_link_base skips a command the machine does not have" {
  mkdir -p "${BATS_HELPERS_MOCK_TMPDIR}/.sandbox/bin"
  mkdir -p "${BATS_TEST_TMPDIR}/empty"

  # A directory holding nothing resolves no command, where an empty PATH would
  # resolve the working directory instead.
  echo "${BATS_TEST_TMPDIR}/empty" >"${BATS_HELPERS_MOCK_TMPDIR}/.sandbox/path"

  _mock_sandbox_link_base "${BATS_HELPERS_MOCK_TMPDIR}/.sandbox/bin"

  assert_dir_empty "${BATS_HELPERS_MOCK_TMPDIR}/.sandbox/bin"

  # PATH was never replaced here, so only the saved value has to go back.
  rm -f "${BATS_HELPERS_MOCK_TMPDIR}/.sandbox/path"
}

@test "_mock_sandbox_link_base writes wrappers on Windows" {
  mkdir -p "${BATS_HELPERS_MOCK_TMPDIR}/.sandbox/bin"

  # Shell syntax in the path runs if the wrapper interpolates it raw.
  real_dir="${BATS_TEST_TMPDIR}/real \$(echo hijacked) dir"
  mkdir -p "${real_dir}"
  printf '%s\n' '#!/usr/bin/env bash' 'printf "<%s>\n" "$@"' >"${real_dir}/cat"
  chmod +x "${real_dir}/cat"
  echo "${real_dir}" >"${BATS_HELPERS_MOCK_TMPDIR}/.sandbox/path"

  uname() {
    echo "MINGW64_NT-10.0"
  }

  _mock_sandbox_link_base "${BATS_HELPERS_MOCK_TMPDIR}/.sandbox/bin"

  unset -f uname
  rm -f "${BATS_HELPERS_MOCK_TMPDIR}/.sandbox/path"

  assert_file_exists "${BATS_HELPERS_MOCK_TMPDIR}/.sandbox/bin/cat"
  assert_symlink_not_exists "${BATS_HELPERS_MOCK_TMPDIR}/.sandbox/bin/cat"

  run "${BATS_HELPERS_MOCK_TMPDIR}/.sandbox/bin/cat" "a" "b c"
  assert_success
  assert_output "<a>
<b c>"
}

@test "The sandbox reaches a Bash script under test" {
  script="${BATS_TEST_TMPDIR}/script.sh"
  echo '#!/usr/bin/env bash' >"${script}"
  echo 'definitely_not_a_real_command' >>"${script}"
  chmod +x "${script}"

  mock_sandbox_enable

  run -127 "${script}"
  mock_sandbox_disable

  assert_failure_status 127
  assert_output_contains "Command 'definitely_not_a_real_command' is not mocked and the mock sandbox is enabled"

  run mock_sandbox_report 'denied'
  assert_success
  assert_output "Command 'definitely_not_a_real_command' is not mocked and the mock sandbox denied it"
}

@test "A forwarding mock inside the sandbox needs the command allowed" {
  mock_basename="$(mock_command "basename")"
  mock_set_forward "${mock_basename}"

  spec="$(mock_spec_add "${mock_basename}")"
  mock_spec_arg "${spec}" 1 equals "mocked"
  mock_spec_set_output "${spec}" "from the mock"

  mock_sandbox_enable

  run -127 basename "${BATS_TEST_TMPDIR}/real.txt"
  assert_failure_status 127
  assert_output_contains "is not available to forward to"

  mock_sandbox_allow "basename"

  # The command is both mocked and allowed, so the shim has to hold the real
  # command rather than the mock that would hand the call straight back to it.
  assert_file_not_contains "${BATS_HELPERS_MOCK_TMPDIR}/.sandbox/bin/basename" "${BATS_HELPERS_MOCK_TMPDIR}/mock."

  run basename "${BATS_TEST_TMPDIR}/real.txt"
  mock_sandbox_disable

  assert_success
  assert_output "real.txt"
}

@test "mock_verify with a denied command" {
  mock_sandbox_enable

  run -127 definitely_not_a_real_command
  mock_sandbox_disable

  run mock_verify
  assert_failure
  assert_output_contains "Command 'definitely_not_a_real_command' is not mocked and the mock sandbox denied it"
}

@test "mock_verify reports an allowed command without failing" {
  notice="${BATS_TEST_TMPDIR}/notice.txt"

  mock_sandbox_enable "basename"

  basename "${BATS_TEST_TMPDIR}/real.txt" >/dev/null

  mock_sandbox_disable

  mock_verify 3>"${notice}"

  assert_file_contains "${notice}" "Command 'basename' ran for real, allowed by the mock sandbox"
}

@test "mock_path_check" {
  notice="${BATS_TEST_TMPDIR}/notice.txt"
  path_before="${PATH}"

  mock_path_check 3>"${notice}"
  assert_equal "" "$(cat "${notice}")"

  PATH="${PATH}:${BATS_TEST_TMPDIR}/extra"
  mock_path_check 3>"${notice}"
  PATH="${path_before}"
  assert_file_contains "${notice}" "Warning: 'PATH' changed after 'mock_setup'. The mocks are still found, but a command the test did not mock may resolve differently."

  PATH="/usr/bin:/bin"
  mock_path_check 3>"${notice}"
  PATH="${path_before}"
  assert_file_contains "${notice}" "and no longer holds the mock directory"
  assert_file_contains "${notice}" "Mocked commands are not found and the real commands run instead."
}

@test "mock_path_check without a record" {
  notice="${BATS_TEST_TMPDIR}/notice.txt"

  rm -f "${BATS_HELPERS_MOCK_TMPDIR}/.path"
  PATH="/usr/bin:/bin"

  mock_path_check 3>"${notice}"

  assert_equal "" "$(cat "${notice}")"
}

@test "_mock_path_contains" {
  _mock_path_contains "${BATS_HELPERS_MOCK_TMPDIR}"

  run _mock_path_contains "${BATS_TEST_TMPDIR}/not-on-path"
  assert_failure
}

##
## Call log.
##

@test "_mock_log_quote" {
  assert_equal "'value'" "$(_mock_log_quote "value")"
  assert_equal "''" "$(_mock_log_quote "")"
  assert_equal "''" "$(_mock_log_quote)"
  assert_equal "'two words'" "$(_mock_log_quote "two words")"
  assert_equal "' leading and trailing '" "$(_mock_log_quote " leading and trailing ")"
  assert_equal "'it\\'s'" "$(_mock_log_quote "it's")"
  assert_equal "'back\\\\slash'" "$(_mock_log_quote 'back\slash')"
  assert_equal "'tab\\tseparated'" "$(_mock_log_quote "$(printf 'tab\tseparated')")"
  assert_equal "'first\\nsecond'" "$(_mock_log_quote "$(printf 'first\nsecond')")"
}

@test "_mock_log_line" {
  assert_equal "git" "$(_mock_log_line "git")"
  assert_equal "git 'status'" "$(_mock_log_line "git" "status")"
  assert_equal "git 'commit' '-m' 'two words'" "$(_mock_log_line "git" "commit" "-m" "two words")"
  assert_equal "git '' 'after empty'" "$(_mock_log_line "git" "" "after empty")"
}

@test "_mock_log_path" {
  assert_equal "${BATS_HELPERS_MOCK_TMPDIR}/mock.log" "$(_mock_log_path)"
}

@test "mock_log_print" {
  mock_command "curl" >/dev/null

  assert_equal "" "$(mock_log_print)"

  curl example.com

  assert_equal "curl 'example.com'" "$(mock_log_print)"
}

@test "_mock_log_calls_of" {
  mock_command "curl" >/dev/null
  mock_command "git" >/dev/null

  assert_equal "" "$(_mock_log_calls_of "curl")"

  curl example.com
  git status

  assert_equal "curl 'example.com'" "$(_mock_log_calls_of "curl")"
  assert_equal "git 'status'" "$(_mock_log_calls_of "git")"
}

@test "_mock_name_registered" {
  mock_command "curl" >/dev/null

  _mock_name_registered "curl"

  run _mock_name_registered "crul"
  assert_failure
}

@test "mock_log_exclude" {
  mock_command "curl" >/dev/null
  mock_command "logger" >/dev/null

  mock_log_exclude "logger"

  logger "noise"
  curl example.com

  # The call is recorded and stays visible outside sequence comparisons.
  assert_string_contains "$(mock_log_print)" "logger 'noise'"
  mock_assert_called "logger"

  mock_assert_calls "curl 'example.com'"

  run mock_log_exclude
  assert_failure
  assert_output_contains "At least one command name is required."
}

@test "mock_assert_calls" {
  mock_command "curl" >/dev/null
  mock_command "git" >/dev/null

  "${BATS_TEST_DIRNAME}/fixtures/mock_interleaved.sh"

  mock_assert_calls \
    "git 'clone' 'https://example.com/repo.git'" \
    "curl '-s' 'https://example.com/hook'" \
    "git 'checkout' 'main'"

  # The order of the calls is part of the assertion.
  run mock_assert_calls \
    "curl '-s' 'https://example.com/hook'" \
    "git 'clone' 'https://example.com/repo.git'" \
    "git 'checkout' 'main'"
  assert_failure
  assert_output_contains "Call log does not match the expected sequence"
  assert_output_contains "--- expected"
  assert_output_contains "+++ actual"

  run mock_assert_calls "git 'clone' 'https://example.com/repo.git'"
  assert_failure
}

@test "mock_assert_calls with empty and whitespace arguments" {
  mock_command "curl" >/dev/null

  curl "" "two words" " padded "

  mock_assert_calls "curl '' 'two words' ' padded '"

  # An empty argument is not the same as an absent one.
  run mock_assert_calls "curl 'two words' ' padded '"
  assert_failure
}

@test "mock_assert_calls_in_order" {
  mock_command "curl" >/dev/null
  mock_command "git" >/dev/null

  "${BATS_TEST_DIRNAME}/fixtures/mock_interleaved.sh"

  # Calls may be left out at the start, in the middle and at the end.
  mock_assert_calls_in_order "git 'clone' 'https://example.com/repo.git'"
  mock_assert_calls_in_order "curl '-s' 'https://example.com/hook'"
  mock_assert_calls_in_order "git 'checkout' 'main'"
  mock_assert_calls_in_order "git 'clone' 'https://example.com/repo.git'" "git 'checkout' 'main'"
  mock_assert_calls_in_order \
    "git 'clone' 'https://example.com/repo.git'" \
    "curl '-s' 'https://example.com/hook'" \
    "git 'checkout' 'main'"
}

@test "mock_assert_calls_in_order with a call out of order" {
  mock_command "curl" >/dev/null
  mock_command "git" >/dev/null

  "${BATS_TEST_DIRNAME}/fixtures/mock_interleaved.sh"

  # The first call that breaks the order is the one reported.
  run mock_assert_calls_in_order \
    "curl '-s' 'https://example.com/hook'" \
    "git 'clone' 'https://example.com/repo.git'" \
    "git 'pull'"
  assert_failure
  assert_output_contains "-- Call was not found in the expected order --"
  assert_output_contains "call (1 line):
git 'clone' 'https://example.com/repo.git'
after (1 line):
curl '-s' 'https://example.com/hook'
log (3 lines):
git 'clone' 'https://example.com/repo.git'
curl '-s' 'https://example.com/hook'
git 'checkout' 'main'"

  run mock_assert_calls_in_order "git 'pull'"
  assert_failure
  assert_output_contains "git 'pull'"
  assert_output_not_contains "after"
}

@test "mock_assert_calls_in_order with a repeated call" {
  mock_command "curl" >/dev/null
  mock_command "git" >/dev/null

  git fetch
  curl example.com
  git fetch

  mock_assert_calls_in_order "git 'fetch'" "git 'fetch'"
  mock_assert_calls_in_order "curl 'example.com'" "git 'fetch'"
}

@test "mock_assert_calls_in_order with a call repeated too few times" {
  mock_command "curl" >/dev/null
  mock_command "git" >/dev/null

  git fetch
  curl example.com
  git fetch

  # One recorded call cannot stand for two expected ones.
  run mock_assert_calls_in_order "git 'fetch'" "git 'fetch'" "git 'fetch'"
  assert_failure
  assert_output_contains "Call was not found in the expected order"

  run mock_assert_calls_in_order "curl 'example.com'" "curl 'example.com'"
  assert_failure
}

@test "mock_assert_calls_in_order compares the whole call literally" {
  mock_command "curl" >/dev/null

  curl "" "two words" "*"

  mock_assert_calls_in_order "curl '' 'two words' '*'"
}

@test "mock_assert_calls_in_order with a call that matches in part" {
  mock_command "curl" >/dev/null

  curl "" "two words" "*"

  run mock_assert_calls_in_order "curl"
  assert_failure

  run mock_assert_calls_in_order "curl '' 'two words' 'any'"
  assert_failure

  run mock_assert_calls_in_order "curl *"
  assert_failure
}

@test "mock_assert_calls_in_order without recorded calls" {
  mock_command "curl" >/dev/null

  run mock_assert_calls_in_order "curl"
  assert_failure
  assert_output_contains "Call was not found in the expected order"
}

@test "mock_assert_calls_in_order with excluded commands" {
  mock_command "curl" >/dev/null
  mock_command "logger" >/dev/null
  mock_log_exclude "logger"

  curl first
  logger "noise"
  curl second

  mock_assert_calls_in_order "curl 'first'" "curl 'second'"
}

@test "mock_assert_calls_in_order with an expected call of an excluded command" {
  mock_command "curl" >/dev/null
  mock_command "logger" >/dev/null
  mock_log_exclude "logger"

  curl first
  logger "noise"
  curl second

  run mock_assert_calls_in_order "curl 'first'" "logger 'noise'"
  assert_failure
  assert_output_contains "log (2 lines):
curl 'first'
curl 'second'"
}

@test "mock_assert_calls_in_order with invalid input" {
  mock_command "curl" >/dev/null

  curl example.com

  run mock_assert_calls_in_order
  assert_failure
  assert_output_contains "At least one expected call is required."

  # The command is checked even when an earlier call is not found.
  run mock_assert_calls_in_order "curl 'missing'" "crul 'example.com'"
  assert_failure
  assert_output_contains "Command 'crul' is not mocked. Register it with 'mock_command' first."

  run mock_assert_calls_in_order ""
  assert_failure
  assert_output_contains "Command '' is not mocked."
}

@test "mock_assert_no_calls" {
  mock_command "curl" >/dev/null

  mock_assert_no_calls

  curl example.com

  run mock_assert_no_calls
  assert_failure
  assert_output_contains "Mocked commands were called, but none should have been"
  assert_output_contains "curl 'example.com'"
}

@test "mock_assert_called" {
  mock_command "curl" >/dev/null
  mock_command "git" >/dev/null

  curl example.com

  mock_assert_called "curl"

  run mock_assert_called "git"
  assert_failure
  assert_output_contains "-- Command was not called --
command : git
--"

  run mock_assert_called "crul"
  assert_failure
  assert_output_contains "Command 'crul' is not mocked. Register it with 'mock_command' first."
}

@test "mock_assert_not_called" {
  mock_command "curl" >/dev/null
  mock_command "git" >/dev/null

  curl example.com

  mock_assert_not_called "git"

  run mock_assert_not_called "curl"
  assert_failure
  assert_output_contains "-- Command was called, but should not have been --
command : curl
calls   : curl 'example.com'
--"

  run mock_assert_not_called "crul"
  assert_failure
  assert_output_contains "Command 'crul' is not mocked. Register it with 'mock_command' first."
}

@test "Call assertions with a command name that holds a space" {
  mock_command "my" >/dev/null
  mock_command "my tool" >/dev/null
  mock_command "my other" >/dev/null

  "my tool" a
  "my tool"

  mock_assert_called "my tool"
  mock_assert_call_count "my tool" 2
  mock_assert_not_called "my"
  mock_assert_not_called "my other"
  mock_assert_calls_in_order "my tool 'a'" "my tool"

  run mock_assert_not_called "my tool"
  assert_failure
  assert_output_contains "Command was called, but should not have been"
}

@test "mock_assert_calls_in_order names an unregistered command that holds a space" {
  mock_command "my tool" >/dev/null
  "my tool" a

  mock_assert_calls_in_order "my tool 'a'"

  run mock_assert_calls_in_order "my other 'a'"
  assert_failure
  assert_output_contains "Command 'my other' is not mocked."
}

@test "mock_assert_call_count" {
  mock_command "curl" >/dev/null
  mock_command "git" >/dev/null

  mock_assert_call_count "curl" 0

  curl first
  git status
  curl second

  mock_assert_call_count "curl" 2
  mock_assert_call_count "git" 1
}

@test "mock_assert_call_count with a mismatch" {
  mock_command "curl" >/dev/null

  curl first
  curl second

  run mock_assert_call_count "curl" 3
  assert_failure
  assert_output_contains "-- Command was called an unexpected number of times --"
  assert_output_contains "command (1 line):
curl
expected (1 line):
exactly 3
actual (1 line):
2
calls (2 lines):
curl 'first'
curl 'second'"

  run mock_assert_call_count "curl" 1
  assert_failure
}

@test "mock_assert_call_count_at_least" {
  mock_command "curl" >/dev/null

  mock_assert_call_count_at_least "curl" 0

  curl first
  curl second

  mock_assert_call_count_at_least "curl" 1
  mock_assert_call_count_at_least "curl" 2
}

@test "mock_assert_call_count_at_least with too few calls" {
  mock_command "curl" >/dev/null

  curl first
  curl second

  run mock_assert_call_count_at_least "curl" 3
  assert_failure
  assert_output_contains "Command was called an unexpected number of times"
  assert_output_contains "at least 3"
  assert_output_contains "curl 'second'"
}

@test "mock_assert_call_count_at_most" {
  mock_command "curl" >/dev/null

  mock_assert_call_count_at_most "curl" 0

  curl first

  mock_assert_call_count_at_most "curl" 1
  mock_assert_call_count_at_most "curl" 2
}

@test "mock_assert_call_count_at_most with too many calls" {
  mock_command "curl" >/dev/null

  curl first

  run mock_assert_call_count_at_most "curl" 0
  assert_failure
  assert_output_contains "-- Command was called an unexpected number of times --
command  : curl
expected : at most 0
actual   : 1
calls    : curl 'first'
--"
}

@test "Call count assertions count an argument that spans lines once" {
  mock_command "git" >/dev/null

  git commit -m $'first\nsecond\n'

  mock_assert_call_count "git" 1
}

@test "Call count assertions count excluded commands" {
  mock_command "logger" >/dev/null
  mock_log_exclude "logger"

  logger "noise"

  mock_assert_call_count "logger" 1
  mock_assert_call_count_at_least "logger" 1
  mock_assert_call_count_at_most "logger" 1
}

@test "Call count assertions report the calls of excluded commands" {
  mock_command "logger" >/dev/null
  mock_log_exclude "logger"

  logger "noise"

  run mock_assert_call_count "logger" 0
  assert_failure
  assert_output_contains "logger 'noise'"
}

@test "Call count assertions with invalid input" {
  mock_command "curl" >/dev/null

  local assertion
  local count

  for assertion in mock_assert_call_count mock_assert_call_count_at_least mock_assert_call_count_at_most; do
    run "${assertion}" "crul" 0
    assert_failure
    assert_output_contains "Command 'crul' is not mocked. Register it with 'mock_command' first."

    for count in "" "two" "-1" "1.5"; do
      run "${assertion}" "curl" "${count}"
      assert_failure
      assert_output_contains "Count '${count}' is not a non-negative integer."
    done
  done
}

@test "Call log assertions keep each conditional on 1 trace line" {
  local trace="${BATS_TEST_TMPDIR}/trace"

  mock_command "curl" >/dev/null
  curl first
  curl second

  trace_run "${trace}" mock_assert_call_count "curl" $'1\n2' 2>/dev/null
  trace_run "${trace}" mock_assert_call_count "curl" 3 2>/dev/null
  trace_run "${trace}" mock_assert_calls_in_order "curl 'first'" $'curl first\nsecond' 2>/dev/null

  assert_trace_single_line "${trace}" "mock_assert_calls_in_order"
}

@test "_mock_log_path without a sandbox" {
  local original="${BATS_TEST_TMPDIR}"

  BATS_HELPERS_MOCK_TMPDIR=""
  BATS_TEST_TMPDIR=""
  run _mock_log_path
  BATS_TEST_TMPDIR="${original}"

  assert_failure
  assert_output_contains "Set BATS_HELPERS_MOCK_TMPDIR to a writable directory"
}

@test "mock_assert_calls without a sandbox" {
  local original="${BATS_TEST_TMPDIR}"

  BATS_HELPERS_MOCK_TMPDIR=""
  BATS_TEST_TMPDIR=""
  run mock_assert_calls "curl 'example.com'"
  BATS_TEST_TMPDIR="${original}"

  assert_failure
  assert_output_contains "Set BATS_HELPERS_MOCK_TMPDIR to a writable directory"
}

@test "Log covers a mock created without a command name" {
  mock="$(mock_create)"

  "${mock}" --flag

  assert_equal "${mock##*/} '--flag'" "$(mock_log_print)"
}

##
## Suggestions.
##

# Calls whose arguments need escaping in at least one of the forms.
suggest_make_calls() {
  git commit -m "it's \"quoted\" \$HOME \`id\` back\\slash"
  curl '{"key":"$value"}' 'a\tb'
  curl https://example.com/page#anchor '##' '\#'
  curl "first line
second line" $'ends with newlines\n\n' $'\n'
  curl '' "two  spaces" " leading" "trailing "
  curl ''
  curl '*'
  curl $'tab\there' $'\e[0m'
  curl '__ESCAPED_HASH__' '__ESCAPED_HASH#' '\0134 \0047' "' '" '%s\n' é
  git
  git status
  git status
  curl a b c d e f g h i j k
}

@test "_mock_log_args" {
  local -a expected=("" "two words" "it's" "' '" 'a\tb' "\\'" '\\0134' $'\t1' $'ends\n\n' "-n" "%b" "trailing ")
  local -a actual=()
  local argument

  while IFS= read -r -d '' argument; do
    actual+=("${argument}")
  done < <(_mock_log_args "$(_mock_log_line "git" "${expected[@]}")")

  assert_equal "$(declare -p expected | sed 's/expected//')" "$(declare -p actual | sed 's/actual//')"

  assert_equal "" "$(_mock_log_args "git")"
  assert_equal "" "$(_mock_log_args "my tool")"
}

@test "mock_spec_arg equals with trailing newlines" {
  mock_curl="$(mock_command "curl")"
  spec="$(mock_spec_add "${mock_curl}")"
  mock_spec_arg "${spec}" 1 equals $'body\n\n'

  curl $'body\n\n'

  run curl $'body\n'
  assert_failure

  run curl "body"
  assert_failure
}

@test "mock_log_suggest specs" {
  mock_command "git" >/dev/null
  mock_command "drush-launcher" >/dev/null

  git status
  drush-launcher
  git commit -m "two words"
  git status

  run mock_log_suggest "specs"
  assert_success

  local expected
  expected="$(
    cat <<'EXPECTED'
mock_git="$(mock_command "git")"

spec="$(mock_spec_add "${mock_git}")"
mock_spec_arg "${spec}" 1 equals "status"
mock_spec_count "${spec}" 1
mock_spec_set_status "${spec}" 0 # TODO: Set the exit status.
# TODO: Set the output: mock_spec_set_output "${spec}" "..."

spec="$(mock_spec_add "${mock_git}")"
mock_spec_arg "${spec}" 1 equals "commit"
mock_spec_arg "${spec}" 2 equals "-m"
mock_spec_arg "${spec}" 3 equals "two words"
mock_spec_count "${spec}" 3
mock_spec_set_status "${spec}" 0 # TODO: Set the exit status.
# TODO: Set the output: mock_spec_set_output "${spec}" "..."

mock_drush_launcher="$(mock_command "drush-launcher")"

spec="$(mock_spec_add "${mock_drush_launcher}")"
mock_spec_count "${spec}" 0
mock_spec_set_status "${spec}" 0 # TODO: Set the exit status.
# TODO: Set the output: mock_spec_set_output "${spec}" "..."
EXPECTED
  )"
  assert_equal "${expected}" "${output}"
}

@test "mock_log_suggest steps" {
  mock_command "git" >/dev/null

  git status
  git status
  git log '#1'
  git commit -m $'first\nsecond'

  run mock_log_suggest "steps"
  assert_success

  local expected
  expected="$(
    cat <<'EXPECTED'
declare -a STEPS=(
  "@git status # 0" # TODO: Set the exit status and the output.
  "@git status # 0" # TODO: Set the exit status and the output.
  '@git log \#1 # 0' # TODO: Set the exit status and the output.
  # A command step cannot hold these arguments, so '*' accepts any. The '=' step checks them.
  "@git * # 0" # TODO: Set the exit status and the output.

  "= git 'status'"
  "= git 'status'"
  "= git 'log' '#1'"
  "= git 'commit' '-m' 'first\\nsecond'"
)
EXPECTED
  )"
  assert_equal "${expected}" "${output}"
}

@test "_mock_suggest_step_args" {
  assert_equal 'a b\#c' "$(_mock_suggest_step_args "a" "b#c")"
  assert_equal "" "$(_mock_suggest_step_args)"

  local value
  for value in '*' ' a' 'a ' 'a  b' $'a\nb' $'a\rb' '__ESCAPED_HASH__'; do
    run _mock_suggest_step_args "${value}"
    assert_failure
    assert_output ""
  done
}

@test "mock_log_suggest calls" {
  mock_command "git" >/dev/null

  git
  git commit -m "it's"

  run mock_log_suggest "calls"
  assert_success

  local expected
  expected="$(
    cat <<'EXPECTED'
mock_assert_calls \
  "git" \
  "git 'commit' '-m' 'it\\'s'"
EXPECTED
  )"
  assert_equal "${expected}" "${output}"
}

@test "mock_log_suggest specs accepts the recorded calls" {
  mock_command "git" >/dev/null
  mock_command "curl" >/dev/null
  suggest_make_calls

  local suggestion
  suggestion="$(mock_log_suggest "specs")"
  assert_equal 12 "$(grep -c "mock_spec_add" <<<"${suggestion}")"

  mock_setup
  eval "${suggestion}"
  suggest_make_calls
  mock_verify

  run git status --short
  assert_failure
}

@test "mock_log_suggest steps accepts the recorded calls" {
  mock_command "git" >/dev/null
  mock_command "curl" >/dev/null
  suggest_make_calls

  local suggestion
  suggestion="$(mock_log_suggest "steps")"

  mock_setup
  eval "${suggestion}"
  mocks="$(steps_run "setup")"
  suggest_make_calls
  steps_run "assert" "${mocks}"
}

@test "mock_log_suggest steps checks the arguments a wildcard step accepts" {
  mock_command "git" >/dev/null
  git commit -m $'first\nsecond'

  local suggestion
  suggestion="$(mock_log_suggest "steps")"

  mock_setup
  eval "${suggestion}"
  mocks="$(steps_run "setup")"
  git commit -m $'first\nthird'

  run steps_run "assert" "${mocks}"
  assert_failure
  assert_output_contains "Call log does not match the expected sequence"
}

@test "mock_log_suggest calls accepts the recorded calls" {
  mock_command "git" >/dev/null
  mock_command "curl" >/dev/null
  suggest_make_calls

  local suggestion
  suggestion="$(mock_log_suggest "calls")"
  eval "${suggestion}"

  git extra
  run eval "${suggestion}"
  assert_failure
}

@test "mock_log_suggest with a carriage return" {
  mock_command "curl" >/dev/null
  curl $'first\r\nsecond'

  run mock_log_suggest "steps"
  assert_success
  assert_output_contains '"@curl * # 0"'
  assert_output_contains "# Bash on Windows drops the carriage return from this step. Use the 'calls' form there."

  local calls
  local specs
  calls="$(mock_log_suggest "calls")"
  specs="$(mock_log_suggest "specs")"
  eval "${calls}"

  mock_setup
  eval "${specs}"
  curl $'first\r\nsecond'
  mock_verify

  run curl $'first\nsecond'
  assert_failure
}

@test "mock_log_suggest prints every form by default" {
  mock_command "git" >/dev/null
  git status

  local expected
  expected="# Argument specifications.
$(mock_log_suggest "specs")

# Step runner.
$(mock_log_suggest "steps")

# Call sequence.
$(mock_log_suggest "calls")"

  assert_equal "${expected}" "$(mock_log_suggest)"
}

@test "mock_log_suggest leaves out excluded commands" {
  mock_command "git" >/dev/null
  mock_command "logger" >/dev/null
  mock_log_exclude "logger"

  logger "noise"
  assert_equal "# No calls were recorded." "$(mock_log_suggest)"

  git status

  run mock_log_suggest
  assert_success
  assert_output_contains "git"
  assert_output_not_contains "logger"
}

@test "mock_log_suggest without recorded calls" {
  local form
  for form in "" "specs" "steps" "calls"; do
    assert_equal "# No calls were recorded." "$(mock_log_suggest "${form}")"
  done
}

@test "mock_log_suggest with a mocked function" {
  notify() { :; }
  mock_command "git" >/dev/null
  mock_function "notify" mock_notify

  notify "sent"
  notify "sent again"
  git status

  local specs
  local steps
  specs="$(mock_log_suggest "specs")"
  steps="$(mock_log_suggest "steps")"

  assert_string_contains "${specs}" 'mock_function "notify" mock_notify'
  assert_string_not_contains "${steps}" "@notify"
  assert_equal 1 "$(grep -c "A step cannot mock the function 'notify'. Mock it with 'mock_function'." <<<"${steps}")"

  mock_function_restore "notify"
  mock_setup
  eval "${specs}"
  notify "sent"
  notify "sent again"
  git status
  mock_verify

  mock_function_restore "notify"
  mock_setup
  mock_function "notify" mock_notify
  eval "${steps}"
  mocks="$(steps_run "setup")"
  notify "sent"
  notify "sent again"
  git status
  steps_run "assert" "${mocks}"
}

@test "mock_log_suggest with a mock created without a command name" {
  mock="$(mock_create)"
  mock_other="$(mock_create)"

  "${mock}" --flag
  "${mock}" --flag
  "${mock_other}" --other

  run mock_log_suggest "specs"
  assert_success
  assert_output_contains 'mock_unnamed="$(mock_create)"'
  assert_output_contains 'mock_unnamed_2="$(mock_create)"'
  assert_output_contains 'mock_spec_add "${mock_unnamed_2}"'

  run mock_log_suggest "steps"
  assert_success
  assert_output_contains "A step cannot mock '${mock##*/}': 'mock_create' picks a new name on each run."
  assert_output_not_contains "@"

  run mock_log_suggest "calls"
  assert_success
  assert_output_contains "# The name '${mock##*/}' changes on each run, because 'mock_create' picks it."
  assert_output_contains "\"${mock##*/} '--flag'\""
}

@test "mock_log_suggest keeps the variables of similar names apart" {
  mock_command "a-b" >/dev/null
  mock_command "a_b" >/dev/null
  mock_command "a.b" >/dev/null

  a-b 1
  a_b 2
  a.b 3

  run mock_log_suggest "specs"
  assert_success
  assert_output_contains 'mock_a_b="$(mock_command "a-b")"'
  assert_output_contains 'mock_a_b_2="$(mock_command "a_b")"'
  assert_output_contains 'mock_a_b_3="$(mock_command "a.b")"'
}

@test "mock_log_suggest with a command name that a step cannot hold" {
  mock_command "my tool" >/dev/null
  mock_command "tool#2" >/dev/null
  mock_command "a=b" >/dev/null

  "a=b" status
  "my tool"
  "my tool" status
  "tool#2" status

  local specs
  local steps
  specs="$(mock_log_suggest "specs")"
  steps="$(mock_log_suggest "steps")"

  assert_string_not_contains "${steps}" "@"
  assert_equal 1 "$(grep -c "A step cannot hold the name 'my tool'. Mock it with 'mock_command'." <<<"${steps}")"
  assert_string_contains "${steps}" "A step cannot hold the name 'tool#2'."
  assert_string_contains "${steps}" "A step cannot hold the name 'a=b'."

  mock_setup
  eval "${specs}"
  "a=b" status
  "my tool"
  "my tool" status
  "tool#2" status
  mock_verify
  eval "${steps}"
  steps_run "assert"
}

@test "mock_log_suggest with a quote after a space in the command name" {
  mock_command "a 'b" >/dev/null
  "a 'b"

  run mock_log_suggest
  assert_failure
  assert_output_contains "Command name 'a 'b' holds a quote after a space, so its calls cannot be read from the log."
}

@test "mock_log_exclude with a space in the command name" {
  mock_command "my" >/dev/null
  mock_command "my tool" >/dev/null

  my status
  "my tool" status
  "my tool"

  mock_log_exclude "my"
  mock_assert_calls "my tool 'status'" "my tool"

  mock_log_exclude "my tool"
  mock_assert_no_calls
  assert_equal "# No calls were recorded." "$(mock_log_suggest)"
}

@test "mock_log_suggest with an unknown form" {
  run mock_log_suggest "yaml"
  assert_failure
  assert_output_contains "Form 'yaml' is not known. Use 'specs', 'steps' or 'calls'."
}

@test "mock_log_suggest keeps each conditional on 1 trace line" {
  local trace="${BATS_TEST_TMPDIR}/trace"

  mock_command "curl" >/dev/null
  curl $'first\nsecond' $'\n'

  trace_run "${trace}" mock_log_suggest >/dev/null

  assert_trace_single_line "${trace}" "_mock_suggest_specs"
}

@test "mock_log_suggest without a sandbox" {
  local original="${BATS_TEST_TMPDIR}"

  BATS_HELPERS_MOCK_TMPDIR=""
  BATS_TEST_TMPDIR=""
  run mock_log_suggest
  BATS_TEST_TMPDIR="${original}"

  assert_failure
  assert_output_contains "Set BATS_HELPERS_MOCK_TMPDIR to a writable directory"
}

@test "A call replaces a call counter that is not a number" {
  local mock
  mock="$(mock_command "example")"
  mock_set_output "${mock}" "answer"
  example one

  printf '%s' "a[\$(touch ${BATS_TEST_TMPDIR}/evaluated)0]" >"${mock}.call_num"
  run example two

  assert_success
  assert_output "answer"
  assert_equal 2 "$(mock_get_call_num "${mock}")"
  assert_file_not_exists "${BATS_TEST_TMPDIR}/evaluated"
}

@test "Calls that run at the same time have records of their own" {
  local mock
  mock="$(mock_command "example")"
  mock_set_output "${mock}" ""

  local i
  for ((i = 1; i <= 20; i++)); do
    EXAMPLE_CALL="value ${i}" example "${i}" 3>&- &
  done
  wait

  assert_equal 20 "$(mock_get_call_num "${mock}")"

  local args
  for ((i = 1; i <= 20; i++)); do
    args="$(mock_get_call_args "${mock}" "${i}")"
    assert_equal "value ${args}" "$(mock_get_call_env "${mock}" "EXAMPLE_CALL" "${i}")"
    echo "${args}"
  done >"${BATS_TEST_TMPDIR}/args"

  assert_equal 20 "$(sort -u "${BATS_TEST_TMPDIR}/args" | grep -c .)"
}

@test "A mock that cannot record a call fails" {
  run _mock_call_reserve "${BATS_TEST_TMPDIR}/absent/mock"
  assert_failure
  assert_output_contains "cannot record the call"
}

@test "A mock counter that is not a number is rejected and not evaluated" {
  local mock
  mock="$(mock_command "example")"
  local spec
  spec="$(mock_spec_add "${mock}")"
  mock_spec_arg "${spec}" 1 equals "one"
  mock_spec_env "${spec}" "EXAMPLE" equals "one"

  local marker="${BATS_TEST_TMPDIR}/evaluated"
  local expression="a[\$(touch ${marker})0]"

  declare -a cases=(
    "${mock}.spec_num" "mock_verify ${mock}"
    "${mock}.spec_num" "mock_spec_add ${mock}"
    "${mock}.spec_num" "example one"
    "${mock}.call_num" "mock_verify ${mock}"
    "${mock}.call_num" "mock_get_call_args ${mock}"
    "${spec}.arg_num" "mock_spec_arg ${spec} 2 present"
    "${spec}.arg_num" "example one"
    "${spec}.env_num" "mock_spec_env ${spec} OTHER present"
    "${BATS_HELPERS_MOCK_TMPDIR:-$(_mock_resolve_tmp)}/mock.$$.index" "mock_create"
  )

  assert_counter_rejected() {
    local file="${1}"
    local -a command=()
    read -ra command <<<"${2}"

    local saved
    saved="$(cat "${file}")"
    printf '%s' "${expression}" >"${file}"

    run "${command[@]}"
    assert_failure
    assert_output_contains "Mock counter '"
    assert_output_contains "' does not hold a number."
    assert_file_not_exists "${marker}"

    printf '%s' "${saved}" >"${file}"
  }

  local i
  for ((i = 0; i < ${#cases[@]}; i += 2)); do
    assert_counter_rejected "${cases[i]}" "${cases[i + 1]}"
  done
}
