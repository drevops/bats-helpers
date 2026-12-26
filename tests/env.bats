#!/usr/bin/env bats
#
# Tests for environment isolation.
#
# shellcheck disable=SC2030,SC2031

load _test_helper

##
# Prints the environment a program sees, without what the test runner adds.
##
print_env() {
  env | grep -vE '^(BATS_|KCOV_|BASH_ENV=|BASH_XTRACEFD=|LD_PRELOAD=|PS4=|_=)' | LC_ALL=C sort
}

@test "env_isolate gives the same environment on 2 machines" {
  machine_one() {
    export HOME="/home/one" LANG="de_DE.UTF-8" LC_NUMERIC="de_DE.UTF-8" TZ="Australia/Melbourne"
    export TERM="xterm-256color" PAGER="less" EDITOR="vim" CDPATH="/" GREP_OPTIONS="--invert-match"
    env_isolate
    print_env
  }

  machine_two() {
    unset LANG TZ TERM PAGER EDITOR HOME
    export CI="true" LC_ALL="POSIX" XDG_DATA_DIRS="/opt/share" GIT_AUTHOR_NAME="Developer" MULTILINE=$'one\ntwo'
    env_isolate
    print_env
  }

  one="$(machine_one)"
  two="$(machine_two)"

  assert_equal "${one}" "${two}"
  assert_string_contains_case "${one}" "TZ=UTC"
}

@test "env_isolate points the directories below the test sandbox" {
  env_isolate

  dir="${BATS_TEST_TMPDIR}/bats-helpers-env"

  assert_equal "${dir}/home" "${HOME}"
  assert_equal "${dir}/tmp" "${TMPDIR}"
  assert_equal "${dir}/home/.config" "${XDG_CONFIG_HOME}"
  assert_equal "${dir}/home/.cache" "${XDG_CACHE_HOME}"
  assert_equal "${dir}/home/.local/share" "${XDG_DATA_HOME}"
  assert_equal "${dir}/home/.local/state" "${XDG_STATE_HOME}"
  assert_equal "${dir}/runtime" "${XDG_RUNTIME_DIR}"

  for path in "${HOME}" "${TMPDIR}" "${XDG_CONFIG_HOME}" "${XDG_CACHE_HOME}" "${XDG_DATA_HOME}" "${XDG_STATE_HOME}" "${XDG_RUNTIME_DIR}"; do
    assert_dir_exists "${path}"
  done

  # A program that the test runs writes to the new home directory.
  bash -c 'echo "written" >"${HOME}/file.txt"'
  assert_file_contains "${dir}/home/file.txt" "written"

  # shellcheck disable=SC2088
  assert_equal "${dir}/home" "$(bash -c 'echo ~')"
}

@test "env_isolate makes the directories private" {
  skip_without_modes

  umask 022
  env_isolate

  assert_file_mode "${BATS_TEST_TMPDIR}/bats-helpers-env" "700"
  assert_file_mode "${HOME}" "700"
  assert_file_mode "${TMPDIR}" "700"
  assert_file_mode "${XDG_RUNTIME_DIR}" "700"
  assert_equal "0022" "$(umask)"
}

@test "env_isolate sets fixed values" {
  env_isolate

  assert_equal "C" "${LANG}"
  assert_equal "C" "${LC_ALL}"
  assert_equal "UTC" "${TZ}"
  assert_equal "dumb" "${TERM}"
  assert_equal "cat" "${PAGER}"
  assert_equal "true" "${EDITOR}"
  assert_equal "true" "${VISUAL}"
  assert_equal "+0000" "$(date +%z)"
}

@test "env_isolate unsets the inherited variables" {
  # The names of its own locals must not hide a variable of the machine.
  export CDPATH="/" GREP_OPTIONS="--invert-match" POSIXLY_CORRECT="1" kept="1" name="1" names="1" home="1" dir="1"

  env_isolate

  for variable in CDPATH GREP_OPTIONS POSIXLY_CORRECT kept name names home dir; do
    assert_equal "" "${!variable+set}"
  done
}

@test "env_isolate stops exporting readonly variables" {
  export SHELLOPTS
  readonly READONLY_VARIABLE="value"
  export READONLY_VARIABLE

  env_isolate

  run env
  assert_success
  assert_output_not_contains_case "SHELLOPTS="
  assert_output_not_contains_case "READONLY_VARIABLE="
}

@test "env_isolate unsets the exported functions" {
  inherited_function() { echo "inherited"; }
  kept_function() { echo "kept"; }
  local_function() { echo "local"; }
  bats_custom_function() { echo "bats"; }
  export -f inherited_function kept_function bats_custom_function

  env_isolate kept_function

  run bash -c 'type inherited_function'
  assert_failure

  assert_equal "kept" "$(bash -c 'kept_function')"
  assert_equal "bats" "$(bash -c 'bats_custom_function')"
  assert_equal "local" "$(local_function)"
}

@test "env_isolate keeps a function whose name is not a variable name" {
  kept-function() { echo "kept"; }
  export -f kept-function

  env_isolate kept-function

  assert_equal "kept" "$(bash -c 'kept-function')"
}

@test "env_isolate does not run an exported function in place of a command" {
  # shellcheck disable=SC2329 # Called by name when the isolation is broken.
  mkdir() { echo "wrapped"; }
  export -f mkdir

  env_isolate

  assert_equal "${BATS_TEST_TMPDIR}/bats-helpers-env/home" "${HOME}"
  assert_dir_exists "${HOME}"
}

@test "env_isolate keeps the named variables" {
  export HOME="${BATS_TEST_TMPDIR}/real-home" CUSTOM="custom value" OTHER="other" GIT_CONFIG_NOSYSTEM="0"
  unset TZ

  env_isolate HOME CUSTOM TZ GIT_CONFIG_NOSYSTEM

  assert_equal "${BATS_TEST_TMPDIR}/real-home" "${HOME}"
  assert_equal "custom value" "$(bash -c 'echo "${CUSTOM}"')"
  assert_equal "0" "${GIT_CONFIG_NOSYSTEM}"
  assert_equal "" "${TZ+set}"
  assert_equal "" "${OTHER+set}"
  assert_equal "${BATS_TEST_TMPDIR}/bats-helpers-env/home/.config" "${XDG_CONFIG_HOME}"
}

@test "env_isolate ignores the case setting of the shell" {
  other_function() { echo "other"; }
  Other_Function() { echo "kept"; }
  export -f other_function Other_Function
  export MY_VAR="kept" my_var="other" path="other" HOME="/home/one"

  shopt -s nocasematch
  env_isolate MY_VAR Other_Function home
  local is_kept=0
  shopt -q nocasematch && is_kept=1
  shopt -u nocasematch

  assert_equal "1" "${is_kept}"
  assert_equal "kept" "${MY_VAR}"
  assert_equal "" "${my_var+set}"
  assert_equal "" "${path+set}"
  assert_equal "${BATS_TEST_TMPDIR}/bats-helpers-env/home" "${HOME}"
  assert_equal "kept" "$(bash -c 'Other_Function')"

  run bash -c 'type other_function'
  assert_failure
}

@test "env_isolate restores the case setting of the shell after a failure" {
  touch "${BATS_TEST_TMPDIR}/file"

  isolate_and_print() {
    shopt -s nocasematch
    env_isolate || shopt nocasematch
  }

  BATS_TEST_TMPDIR="${BATS_TEST_TMPDIR}/file" run isolate_and_print
  assert_success
  assert_output_matches 'nocasematch[[:blank:]]+on'
}

@test "env_isolate reports a variable that cannot be set" {
  isolate_with_readonly() {
    export GIT_CONFIG_VALUE_0="value"
    readonly GIT_CONFIG_VALUE_0
    env_isolate
  }

  run isolate_with_readonly
  assert_failure
  assert_output_contains "GIT_CONFIG_VALUE_0: readonly variable"
}

@test "env_isolate rejects an invalid name" {
  test_invalid_name() {
    run env_isolate "${1}"
    assert_failure
    assert_output_contains "is not valid"
  }

  declare -a TEST_CASES=("" "1NAME" "NAME=value" "GIT_*" "TWO NAMES" $'TWO\nLINES')
  for invalid in "${TEST_CASES[@]}"; do
    test_invalid_name "${invalid}"
  done

  assert_dir_not_exists "${BATS_TEST_TMPDIR}/bats-helpers-env"
}

@test "env_isolate leaves the inputs of the library in the test shell" {
  export NO_COLOR="1" SCRIPT_FILE="script.sh"
  path="${PATH}"

  env_isolate

  assert_equal "1" "${NO_COLOR}"
  assert_equal "script.sh" "${SCRIPT_FILE}"
  assert_equal "0" "${BATS_HELPERS_REPORT_COLOR}"
  assert_equal "${path}" "${PATH}"
  assert_equal "" "$(bash -c 'echo "${NO_COLOR-}${SCRIPT_FILE-}"')"
}

@test "env_isolate leaves the variables of kcov alone" {
  export KCOV_CUSTOM="1" CUSTOM="1"
  # Without a coverage run, the value names a file that Bash can read.
  export BASH_ENV="${BASH_ENV:-/dev/null}"
  bash_env="${BASH_ENV}"

  env_isolate

  assert_equal "1" "${KCOV_CUSTOM}"
  assert_equal "${bash_env}" "${BASH_ENV}"
  assert_equal "" "${CUSTOM+set}"
}

@test "env_isolate called twice starts from empty directories" {
  env_isolate
  touch "${HOME}/file.txt"
  export CUSTOM="1"

  env_isolate

  assert_file_not_exists "${HOME}/file.txt"
  assert_equal "" "${CUSTOM+set}"
}

@test "env_isolate does not follow a symlink in place of its directory" {
  target="${BATS_TEST_TMPDIR}/target"
  mkdir -p "${target}/home"
  touch "${target}/home/file.txt"
  ln -s "${target}" "${BATS_TEST_TMPDIR}/bats-helpers-env"

  env_isolate

  assert_file_exists "${target}/home/file.txt"
  assert_symlink_not_exists "${BATS_TEST_TMPDIR}/bats-helpers-env"
}

@test "env_isolate without a test sandbox" {
  home="${HOME}"

  BATS_TEST_TMPDIR="" run env_isolate
  assert_failure
  assert_output_contains "'BATS_TEST_TMPDIR' is not set"

  assert_equal "${home}" "${HOME}"
}

@test "env_isolate when the directory cannot be created" {
  touch "${BATS_TEST_TMPDIR}/file"

  BATS_TEST_TMPDIR="${BATS_TEST_TMPDIR}/file" run env_isolate
  assert_failure
  assert_output_contains "Unable to create the environment directory"
}

@test "env_isolate on Windows" {
  mock_uname="$(mock_command uname)"
  mock_set_output "${mock_uname}" "MINGW64_NT-10.0"
  export SYSTEMROOT='C:\Windows'

  env_isolate LOCALAPPDATA

  assert_equal "${HOME}" "${USERPROFILE}"
  assert_equal "${XDG_CONFIG_HOME}" "${APPDATA}"
  assert_equal "${TMPDIR}" "${TEMP}"
  assert_equal "${TMPDIR}" "${TMP}"
  assert_equal 'C:\Windows' "${SYSTEMROOT}"
}

@test "env_isolate works with the mock sandbox" {
  mock_curl="$(mock_command curl)"
  mock_set_output "${mock_curl}" "mocked"
  mock_sandbox_enable

  env_isolate

  assert_equal "mocked" "$(curl)"

  run bash -c 'unmocked_command || exit 1'
  assert_failure
  assert_output_contains "is not mocked and the mock sandbox is enabled"
}

@test "env_isolate keeps a mocked function" {
  notify() { echo "original"; }
  local mock_notify=""
  mock_function "notify" mock_notify
  mock_set_output "${mock_notify}" "mocked"

  env_isolate

  assert_equal "mocked" "$(notify)"
  assert_equal "mocked" "$(bash -c 'notify')"

  mock_function_restore "notify"
  assert_equal "original" "$(notify)"
}

@test "env_isolate ignores the git configuration of the machine" {
  machine="${BATS_TEST_TMPDIR}/machine"
  fixture_create_dir "${machine}" <<'FIXTURE'
-- .gitconfig --
[user]
  name = Developer
  email = developer@example.com
[init]
  defaultBranch = trunk
-- system --
[custom]
  key = value
FIXTURE
  export HOME="${machine}"
  export GIT_CONFIG_GLOBAL="${machine}/.gitconfig"
  export GIT_CONFIG_SYSTEM="${machine}/system"
  export GIT_AUTHOR_NAME="Developer"

  env_isolate

  run git config --list
  assert_output_not_contains "Developer"
  assert_output_not_contains "trunk"
  assert_output_not_contains "custom.key"

  # A commit without an identity fails on every machine.
  git init --quiet "${BATS_TEST_TMPDIR}/repo"
  run git -C "${BATS_TEST_TMPDIR}/repo" commit --allow-empty --message "Commit"
  assert_failure

  # The global configuration is writable, and stays below the test sandbox.
  git config --global user.name "Test"
  git config --global user.email "test@example.com"
  git -C "${BATS_TEST_TMPDIR}/repo" commit --quiet --allow-empty --message "Commit"
  assert_file_contains "${HOME}/.gitconfig" "test@example.com"
  assert_file_not_contains "${machine}/.gitconfig" "test@example.com"

  # Git fixtures have an identity of their own.
  fixture_create_repo "${BATS_TEST_TMPDIR}/fixture"
  fixture_create_commit "${BATS_TEST_TMPDIR}/fixture" "a.txt=one"
}

@test "env_isolate keeps each conditional on 1 trace line" {
  local trace="${BATS_TEST_TMPDIR}/trace.log"
  export MULTILINE=$'first\nsecond'

  trace_run "${trace}" env_isolate

  assert_trace_single_line "${trace}" '+ env_isolate'
}
