#!/usr/bin/env bats
#
# Tests for deferred cleanup.
#
# shellcheck disable=SC2030,SC2031

load _test_helper

##
# Runs one test of the teardown fixture in a nested BATS process.
#
# Filtering down to a single test keeps the captured output specific to the
# scenario the caller names.
#
# Arguments:
#   1. name: Name of the fixture test to run.
#
# Globals:
#   CLEANUP_FIXTURE_DIR: Set to the directory the fixture writes its markers to.
##
cleanup_fixture_run() {
  export CLEANUP_FIXTURE_DIR="${BATS_TEST_TMPDIR}/fixture"
  mkdir -p "${CLEANUP_FIXTURE_DIR}"

  run "${BATS_ROOT}/bin/bats" --tap --filter "^${1}\$" "${BATS_TEST_DIRNAME}/fixtures/cleanup_teardown.bats"
}

@test "cleanup_register and cleanup_run" {
  cleanup_register touch "${BATS_TEST_TMPDIR}/marker"

  assert_file_not_exists "${BATS_TEST_TMPDIR}/marker"

  cleanup_run

  assert_file_exists "${BATS_TEST_TMPDIR}/marker"
}

@test "cleanup_run in reverse order of registration" {
  cleanup_register echo "third"
  cleanup_register echo "second"
  cleanup_register echo "first"

  run cleanup_run
  assert_success
  assert_output "first
second
third"
}

@test "cleanup_run without registrations" {
  assert_file_not_exists "$(cleanup_registry_path)"

  run cleanup_run
  assert_success
  assert_output ""
}

@test "cleanup_run twice" {
  cleanup_register touch "${BATS_TEST_TMPDIR}/marker"

  cleanup_run
  assert_file_exists "${BATS_TEST_TMPDIR}/marker"

  rm -f "${BATS_TEST_TMPDIR}/marker"

  cleanup_run
  assert_file_not_exists "${BATS_TEST_TMPDIR}/marker"
}

@test "cleanup_register without a command" {
  run cleanup_register
  assert_failure
  assert_output_contains "Cleanup command is required."

  # An empty command would register a line that evaluates to nothing at all.
  run cleanup_register ""
  assert_failure
  assert_output_contains "Cleanup command is required."

  assert_file_not_exists "$(cleanup_registry_path)"
}

@test "cleanup_register from a subshell" {
  run cleanup_register touch "${BATS_TEST_TMPDIR}/marker"
  assert_success

  cleanup_run

  assert_file_exists "${BATS_TEST_TMPDIR}/marker"
}

@test "cleanup_register preserves arguments verbatim" {
  local dir="${BATS_TEST_TMPDIR}/dir with spaces"
  mkdir -p "${dir}"

  cleanup_register touch "${dir}/file with spaces.txt"
  cleanup_register touch "${dir}/*"
  cleanup_register touch "${dir}/quote'd.txt"

  cleanup_run

  run ls "${dir}"
  assert_success
  assert_output_contains "file with spaces.txt"
  assert_output_contains "*"
  assert_output_contains "quote'd.txt"
}

# A newline that was not escaped would split the registration across two lines
# of the registry, so the two words would come back reversed or not at all.
@test "cleanup_register preserves a newline in an argument" {
  cleanup_register echo "one
two"

  run cleanup_run
  assert_success
  assert_output "one
two"
}

@test "cleanup_run with a failing command" {
  cleanup_register false

  run cleanup_run
  assert_failure
  assert_output_contains "Cleanup command 'false' failed with exit status '1'."
}

@test "cleanup_run continues past a failing command" {
  cleanup_register touch "${BATS_TEST_TMPDIR}/first.marker"
  cleanup_register bash -c "exit 3"
  cleanup_register touch "${BATS_TEST_TMPDIR}/last.marker"

  run cleanup_run
  assert_failure
  assert_output_contains "failed with exit status '3'"

  assert_file_exists "${BATS_TEST_TMPDIR}/first.marker"
  assert_file_exists "${BATS_TEST_TMPDIR}/last.marker"
}

@test "cleanup_registry_path" {
  run cleanup_registry_path
  assert_success
  assert_output "${BATS_TEST_TMPDIR}/bats-helpers-cleanup"
}

@test "cleanup_registry_path with a custom directory" {
  export BATS_HELPERS_CLEANUP_DIR="${BATS_TEST_TMPDIR}/custom"

  run cleanup_registry_path
  assert_success
  assert_output "${BATS_TEST_TMPDIR}/custom/bats-helpers-cleanup"

  # A trailing slash does not produce a double separator.
  export BATS_HELPERS_CLEANUP_DIR="${BATS_TEST_TMPDIR}/custom/"

  run cleanup_registry_path
  assert_success
  assert_output "${BATS_TEST_TMPDIR}/custom/bats-helpers-cleanup"
}

@test "cleanup_register and cleanup_run in a custom directory" {
  export BATS_HELPERS_CLEANUP_DIR="${BATS_TEST_TMPDIR}/custom"

  cleanup_register touch "${BATS_TEST_TMPDIR}/marker"

  assert_file_exists "${BATS_TEST_TMPDIR}/custom/bats-helpers-cleanup"
  assert_file_not_exists "${BATS_TEST_TMPDIR}/bats-helpers-cleanup"

  cleanup_run

  assert_file_exists "${BATS_TEST_TMPDIR}/marker"
}

@test "cleanup_register and cleanup_run reject a registry that is a symlink" {
  export BATS_HELPERS_CLEANUP_DIR="${BATS_TEST_TMPDIR}/custom"
  mkdir "${BATS_HELPERS_CLEANUP_DIR}"
  printf 'touch %q\n' "${BATS_TEST_TMPDIR}/planted.marker" >"${BATS_TEST_TMPDIR}/planted"
  ln -s "${BATS_TEST_TMPDIR}/planted" "$(cleanup_registry_path)"

  run cleanup_register touch "${BATS_TEST_TMPDIR}/marker"
  assert_failure
  assert_output_contains "is a symlink or belongs to another user"
  assert_file_not_contains "${BATS_TEST_TMPDIR}/planted" "${BATS_TEST_TMPDIR}/marker"

  run cleanup_run
  assert_failure
  assert_output_contains "is a symlink or belongs to another user"
  assert_file_not_exists "${BATS_TEST_TMPDIR}/planted.marker"

  rm "$(cleanup_registry_path)"
}

@test "cleanup_run rejects a registry of another user" {
  export BATS_HELPERS_CLEANUP_DIR="${BATS_TEST_TMPDIR}/custom"
  cleanup_register touch "${BATS_TEST_TMPDIR}/marker"

  # Only root can create a file of another user, so the check is replaced. The
  # subshell of 'run' keeps the replacement out of the teardown.
  # shellcheck disable=SC2329
  cleanup_run_not_owned() {
    _file_is_owned() { return 1; }
    cleanup_run
  }
  run cleanup_run_not_owned

  assert_failure
  assert_output_contains "is a symlink or belongs to another user"
  assert_file_not_exists "${BATS_TEST_TMPDIR}/marker"

  rm "$(cleanup_registry_path)"
}

@test "cleanup_run rejects a registry that is replaced after it was validated" {
  export BATS_HELPERS_CLEANUP_DIR="${BATS_TEST_TMPDIR}/custom"
  cleanup_register touch "${BATS_TEST_TMPDIR}/marker"

  # The subshell of 'run' keeps the replacement out of the teardown.
  # shellcheck disable=SC2329
  cleanup_run_replaced() {
    _cleanup_validate_registry() {
      mv "${1}" "${BATS_TEST_TMPDIR}/moved"
      ln -s "${BATS_TEST_TMPDIR}/moved" "${1}"
    }
    cleanup_run
  }
  run cleanup_run_replaced

  assert_failure
  assert_output_contains "is a symlink or belongs to another user"
  assert_file_not_exists "${BATS_TEST_TMPDIR}/marker"

  rm "$(cleanup_registry_path)"
}

@test "cleanup_run runs only the lines that the test registered" {
  cleanup_register touch "${BATS_TEST_TMPDIR}/marker"

  local registry
  registry="$(cleanup_registry_path)"

  # A plain line, a line with the signature of another one, and a line that a
  # process with its own copy of the library registered.
  printf 'touch %q\n' "${BATS_TEST_TMPDIR}/plain.marker" >>"${registry}"
  local line
  IFS= read -r line <"${registry}"
  printf '%s touch %q\n' "${line%% *}" "${BATS_TEST_TMPDIR}/copied.marker" >>"${registry}"
  # shellcheck disable=SC2016
  bash -c 'source "${1}"; cleanup_register touch "${2}"' _ "${BATS_TEST_DIRNAME}/../load.bash" "${BATS_TEST_TMPDIR}/process.marker"

  run cleanup_run
  assert_failure
  assert_output_contains "holds a line that this test did not register"

  assert_file_exists "${BATS_TEST_TMPDIR}/marker"
  assert_file_not_exists "${BATS_TEST_TMPDIR}/plain.marker"
  assert_file_not_exists "${BATS_TEST_TMPDIR}/copied.marker"
  assert_file_not_exists "${BATS_TEST_TMPDIR}/process.marker"
}

@test "The key of the cleanup registry stays in the test process" {
  assert_string_matches_case "${_BATS_HELPERS_CLEANUP_KEY}" '^[0-9a-f]{64}$'

  run env
  assert_success
  assert_output_not_contains "${_BATS_HELPERS_CLEANUP_KEY}"
}

@test "cleanup_register and cleanup_run with each checksum command" {
  local name
  for name in sha256sum shasum; do
    _BATS_HELPERS_CLEANUP_SUM="$(type -P "${name}" || true)"
    [ -n "${_BATS_HELPERS_CLEANUP_SUM}" ] || continue

    cleanup_register touch "${BATS_TEST_TMPDIR}/${name}.marker"
    cleanup_run
    assert_file_exists "${BATS_TEST_TMPDIR}/${name}.marker"
  done
}

@test "cleanup_register without a checksum command" {
  _BATS_HELPERS_CLEANUP_SUM=""

  run cleanup_register touch "${BATS_TEST_TMPDIR}/marker"
  assert_failure
  assert_output_contains "Cleanup needs the 'od' command, the 'sha256sum' or 'shasum' command, and '/dev/urandom'."
  assert_file_not_exists "$(cleanup_registry_path)"
}

@test "cleanup_register without the 'od' command" {
  mock_sandbox_enable

  # shellcheck disable=SC2016 # The inner shell expands the argument.
  run bash -c 'source "${1}" && echo "loaded" && cleanup_register true' _ "${BATS_TEST_DIRNAME}/../load.bash"
  assert_failure
  assert_equal "loaded" "${lines[0]}"
  assert_output_contains "Cleanup needs the 'od' command"
  assert_file_not_exists "$(cleanup_registry_path)"
}

@test "cleanup_register keeps the registry private" {
  skip_without_modes

  umask 022
  cleanup_register true

  assert_file_mode "$(cleanup_registry_path)" 600
}

@test "cleanup_register when the registry directory cannot be created" {
  touch "${BATS_TEST_TMPDIR}/regular_file"
  export BATS_HELPERS_CLEANUP_DIR="${BATS_TEST_TMPDIR}/regular_file/custom"

  run cleanup_register touch "${BATS_TEST_TMPDIR}/marker"
  assert_failure
  assert_output_contains "cannot be created"

  assert_file_not_exists "${BATS_TEST_TMPDIR}/marker"
}

@test "cleanup_run when the registry cannot be drained" {
  # A read-only directory does not stop root from removing the registry.
  if [ "$(id -u)" -eq 0 ]; then
    skip "Test requires a non-root user."
  fi

  case "$(uname)" in
    MINGW* | MSYS* | CYGWIN*) skip "POSIX directory modes are not representable on this filesystem." ;;
  esac

  export BATS_HELPERS_CLEANUP_DIR="${BATS_TEST_TMPDIR}/readonly"

  cleanup_register touch "${BATS_TEST_TMPDIR}/marker"

  chmod 500 "${BATS_HELPERS_CLEANUP_DIR}"
  run cleanup_run
  chmod 700 "${BATS_HELPERS_CLEANUP_DIR}"

  assert_failure
  assert_output_contains "cannot be removed"
  assert_file_not_exists "${BATS_TEST_TMPDIR}/marker"
}

@test "cleanup_registry_path without a sandbox" {
  local original="${BATS_TEST_TMPDIR}"

  BATS_TEST_TMPDIR=""
  run cleanup_registry_path
  BATS_TEST_TMPDIR="${original}"

  assert_failure
  assert_output_contains "Set BATS_HELPERS_CLEANUP_DIR to a writable directory"
}

@test "cleanup_register without a sandbox" {
  local original="${BATS_TEST_TMPDIR}"

  BATS_TEST_TMPDIR=""
  run cleanup_register touch "${original}/marker"
  BATS_TEST_TMPDIR="${original}"

  assert_failure
  assert_file_not_exists "${original}/marker"
}

@test "cleanup_run without a sandbox" {
  local original="${BATS_TEST_TMPDIR}"

  BATS_TEST_TMPDIR=""
  run cleanup_run
  BATS_TEST_TMPDIR="${original}"

  assert_failure
}

# The two tests below share one registry location, because with the per-test
# default nothing could leak between them in the first place.
@test "Cleanup registrations do not leak into the next test" {
  export BATS_HELPERS_CLEANUP_DIR="${BATS_FILE_TMPDIR}"

  cleanup_register touch "${BATS_FILE_TMPDIR}/leak.marker"

  assert_file_exists "$(cleanup_registry_path)"
  assert_file_not_exists "${BATS_FILE_TMPDIR}/leak.marker"
}

@test "Cleanup registrations from the previous test are already drained" {
  export BATS_HELPERS_CLEANUP_DIR="${BATS_FILE_TMPDIR}"

  assert_file_exists "${BATS_FILE_TMPDIR}/leak.marker"
  assert_file_not_exists "$(cleanup_registry_path)"
}

@test "cleanup_run from teardown after a passing test" {
  cleanup_fixture_run "passing test with a cleanup"

  assert_success
  assert_output_contains "ok 1 passing test with a cleanup"
  assert_file_exists "${CLEANUP_FIXTURE_DIR}/passing.marker"
}

@test "cleanup_run from teardown after a failing test" {
  cleanup_fixture_run "failing test with a cleanup"

  assert_failure
  assert_output_contains "not ok 1 failing test with a cleanup"
  assert_file_exists "${CLEANUP_FIXTURE_DIR}/failing.marker"
}

@test "cleanup_run from teardown fails an otherwise-passing test" {
  cleanup_fixture_run "passing test with a failing cleanup"

  assert_failure
  assert_output_contains "not ok 1 passing test with a failing cleanup"
  assert_output_contains "from function \`teardown'"
  assert_output_contains "Cleanup command 'false' failed with exit status '1'."
}

@test "cleanup_run from teardown does not mask a preceding failure" {
  cleanup_fixture_run "failing test with a failing cleanup"

  assert_failure
  assert_output_contains "not ok 1 failing test with a failing cleanup"
  # The reported failure is the test's own, not the one raised in teardown.
  assert_output_not_contains "from function \`teardown'"
  assert_output_contains "Cleanup command 'false' failed with exit status '1'."
}
