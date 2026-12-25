#!/usr/bin/env bash
##
# @file
# Deferred cleanup for the current test.
#

# The key signs the lines of the registry. It is never exported, so a subshell
# of the test has it and a process that the test runs does not. Without 'od',
# the library still loads, and only the cleanup functions fail.
if [ -z "${_BATS_HELPERS_CLEANUP_KEY-}" ]; then
  _BATS_HELPERS_CLEANUP_KEY="$(! type -P od >/dev/null || od -An -N 32 -t x1 /dev/urandom)"
  _BATS_HELPERS_CLEANUP_KEY="${_BATS_HELPERS_CLEANUP_KEY//[!0-9a-f]/}"
fi

# The path is resolved before a test can mock the command or change PATH.
_BATS_HELPERS_CLEANUP_SUM="$(type -P sha256sum || type -P shasum || true)"
export -n _BATS_HELPERS_CLEANUP_KEY _BATS_HELPERS_CLEANUP_SUM

##
# Resolves the file that the current test's cleanup registry is stored in.
#
# Globals:
#   BATS_HELPERS_CLEANUP_DIR: Directory holding the registry. Defaults to the
#     per-test temporary directory, so that BATS removes the registry with the
#     rest of the test sandbox.
#   BATS_TEST_TMPDIR: Per-test sandbox, used when no directory is set.
#
# Outputs:
#   STDOUT: The registry path.
#   STDERR: The error message when the directory cannot be resolved.
#
# Returns:
#   1 when neither of the globals is set.
##
cleanup_registry_path() {
  local dir="${BATS_HELPERS_CLEANUP_DIR:-${BATS_TEST_TMPDIR-}}"

  if [ -z "${dir}" ]; then
    # Written directly rather than through 'flunk', whose path rewriting needs
    # the non-empty BATS_TEST_TMPDIR that is missing here.
    echo "Cleanup registry cannot be resolved: 'BATS_TEST_TMPDIR' is not set. Set BATS_HELPERS_CLEANUP_DIR to a writable directory." >&2
    return 1
  fi

  printf '%s\n' "${dir%/}/bats-helpers-cleanup"
}

##
# Registers a command to run once the current test has finished.
#
# The registry lives in a file rather than in a variable, so a registration
# made inside a subshell - under 'run', a command substitution or a pipeline -
# still reaches the runner.
#
# Arguments:
#   1. command: Command to run.
#   2+. args: Arguments to pass to the command. Optional.
##
cleanup_register() {
  if [ "$#" -eq 0 ] || [ -z "${1}" ]; then
    flunk "Cleanup command is required."
    return 1
  fi

  local registry
  registry="$(cleanup_registry_path)" || return 1

  local dir
  dir="$(dirname "${registry}")"

  if ! mkdir -p "${dir}"; then
    flunk "Cleanup registry directory '${dir}' cannot be created."
    return 1
  fi

  _cleanup_validate_registry "${registry}" || return 1

  # Quoting the arguments here snapshots them, so reassigning a variable after
  # the call cannot redirect the command that was registered. '%q' escapes a
  # newline as well, keeping one registration on one line.
  local line
  line="$(printf '%q ' "$@")"
  line="${line% }"

  local signature
  signature="$(_cleanup_sign "${line}")" || return 1

  # The subshell scopes the mask that keeps the registry private.
  (umask 077 && printf '%s %s\n' "${signature}" "${line}" >>"${registry}")
}

##
# Runs the commands registered for the current test, in reverse order.
#
# Call this function from your test's teardown() method.
#
# Only a line that the current test process or its subshells registered runs.
# Any other line fails the cleanup.
#
# The registry is drained before the commands run, so a second call runs only
# what was registered after that point, and a command that registers another one
# does not re-enter this function.
##
cleanup_run() {
  local registry
  registry="$(cleanup_registry_path)" || return 1

  _cleanup_validate_registry "${registry}" || return 1

  if [ ! -f "${registry}" ]; then
    return 0
  fi

  # The path can change after it was validated, so the lines are read from an
  # open file whose own owner is checked.
  local is_owned=1
  local -a registered=()
  # shellcheck disable=SC2094 # The ownership check does not write the file.
  {
    if ! _file_is_owned "${registry}" || [ ! -O /dev/fd/9 ]; then
      is_owned=0
    else
      mapfile -t registered <&9
    fi
  } 9<"${registry}" || return 1

  if [ "${is_owned}" = "0" ]; then
    flunk "Cleanup registry '${registry}' is a symlink or belongs to another user."
    return 1
  fi

  local run_status=0
  local -a commands=()
  local line
  local signature
  for line in ${registered[@]+"${registered[@]}"}; do
    signature="$(_cleanup_sign "${line#* }")"

    if [ -z "${signature}" ] || [ "${line%% *}" != "${signature}" ]; then
      flunk "Cleanup registry '${registry}' holds a line that this test did not register: '${line}'." || run_status=1
      continue
    fi

    commands+=("${line#* }")
  done

  if ! rm -f "${registry}"; then
    flunk "Cleanup registry '${registry}' cannot be removed."
    return 1
  fi

  local command_status
  local i
  for ((i = ${#commands[@]} - 1; i >= 0; i--)); do
    command_status=0
    # 'eval' undoes the quoting that 'cleanup_register' applied. Without it,
    # Bash would look for 1 command named after the whole line.
    eval "${commands[i]}" || command_status="$?"

    if [ "${command_status}" -ne 0 ]; then
      # 'flunk' returns non-zero, so the assignment both records the failure and
      # keeps the remaining commands running under errexit.
      flunk "Cleanup command '${commands[i]}' failed with exit status '${command_status}'." || run_status=1
    fi
  done

  return "${run_status}"
}

##
# Prints the signature of a registry line.
#
# Arguments:
#   1. line: Quoted command.
#
# Globals:
#   _BATS_HELPERS_CLEANUP_KEY: Key of the current test process.
#   _BATS_HELPERS_CLEANUP_SUM: Path to the checksum command.
#
# Outputs:
#   STDOUT: The signature.
##
_cleanup_sign() {
  local line="${1}"

  if [ -z "${_BATS_HELPERS_CLEANUP_SUM}" ] || [ -z "${_BATS_HELPERS_CLEANUP_KEY}" ]; then
    flunk "Cleanup needs the 'od' command, the 'sha256sum' or 'shasum' command, and '/dev/urandom'."
    return 1
  fi

  local -a sum=("${_BATS_HELPERS_CLEANUP_SUM}")
  case "${sum[0]}" in
    *shasum | *shasum.exe) sum+=(-a 256) ;;
  esac

  local digest
  digest="$(printf '%s\n' "${_BATS_HELPERS_CLEANUP_KEY}" "${line}" "${_BATS_HELPERS_CLEANUP_KEY}" | "${sum[@]}")" || return 1

  printf '%s\n' "${digest%% *}"
}

##
# Validates that a registry was written by the current user.
#
# The lines of the registry are evaluated as shell code, so one planted by
# another user in a shared directory must not be read.
#
# Arguments:
#   1. registry: Path to the registry. One that does not exist is valid.
##
_cleanup_validate_registry() {
  local registry="${1}"

  _file_is_owned "${registry}" && return 0

  flunk "Cleanup registry '${registry}' is a symlink or belongs to another user."
}
