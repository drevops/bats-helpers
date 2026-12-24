#!/usr/bin/env bash
##
# @file
# Skipping of a test when the machine lacks something the test requires.
#

##
# Skips the test unless every listed command is available.
#
# Only an executable file on PATH is available. A mock, a function and a builtin
# are not. A command that the mock sandbox denies is, because the machine has it.
#
# Arguments:
#   1+. commands: Names of the commands.
#
# Globals:
#   BATS_HELPERS_SKIP_FAIL: Any value except an empty one and '0' fails the test
#     instead of skipping it.
#   PATH: Searched for the commands, without the mock directory.
##
skip_unless_command() {
  if [ "$#" -eq 0 ]; then
    flunk "At least one command name is required."
    return 1
  fi

  local path
  path="$(_skip_real_path)"

  local missing=""
  local count=0
  local name

  for name in "$@"; do
    if [ -z "${name}" ]; then
      flunk "Command name must not be empty."
      return 1
    fi

    _skip_command_available "${path}" "${name}" && continue

    missing="${missing:+${missing}, }'${name}'"
    count=$((count + 1))
  done

  [ "${count}" -eq 0 ] && return 0

  if [ "${count}" -eq 1 ]; then
    _skip_test "Command ${missing} is not available." "Command is not available" "command" "${missing}"
    return
  fi

  _skip_test "Commands ${missing} are not available." "Commands are not available" "commands" "${missing}"
}

##
# Skips the test on any of the listed platforms.
#
# Arguments:
#   1+. platforms: 'linux', 'macos' or 'windows'.
#
# Globals:
#   BATS_HELPERS_SKIP_FAIL: Any value except an empty one and '0' fails the test
#     instead of skipping it.
#   OSTYPE: Read to detect the current platform.
##
skip_on_platform() {
  _skip_validate_platforms "$@" || return 1

  local platform
  platform="$(_skip_platform)"

  case " $* " in
    *" ${platform} "*) _skip_test "Test does not run on platform '${platform}'." "Platform is not supported" "platform" "${platform}" ;;
  esac
}

##
# Skips the test unless it runs on one of the listed platforms.
#
# Arguments:
#   1+. platforms: 'linux', 'macos' or 'windows'.
#
# Globals:
#   BATS_HELPERS_SKIP_FAIL: Any value except an empty one and '0' fails the test
#     instead of skipping it.
#   OSTYPE: Read to detect the current platform.
##
skip_unless_platform() {
  _skip_validate_platforms "$@" || return 1

  local platform
  platform="$(_skip_platform)"

  case " $* " in
    *" ${platform} "*) return 0 ;;
  esac

  local required
  printf -v required "'%s', " "$@"
  required="${required%, }"

  _skip_test "Test requires platform ${required//, / or }, but runs on '${platform}'." "Platform is not supported" "platform" "${platform}" "required" "${required}"
}

##
# Skips the test, or fails it when skips are turned into failures.
#
# Arguments:
#   1. reason: Reason to skip with.
#   2. title: Title of the failure report.
#   3+. key value: Rows of the failure report, given as a key and a value each.
#
# Globals:
#   BATS_HELPERS_SKIP_FAIL: Any value except an empty one and '0' fails the test
#     instead of skipping it.
##
_skip_test() {
  local reason="${1}"
  shift

  case "${BATS_HELPERS_SKIP_FAIL-}" in
    '' | 0) skip "${reason}" ;;
  esac

  format_error "$@" "note" "BATS_HELPERS_SKIP_FAIL turns this skip into a failure" | flunk
}

##
# Writes PATH without the directories that mocking adds.
#
# Globals:
#   PATH: Used as it is when no mock directory can be resolved, as in
#     'setup_file'.
#
# Outputs:
#   STDOUT: The PATH.
##
_skip_real_path() {
  _mock_sandbox_real_path 2>/dev/null || printf '%s\n' "${PATH}"
}

##
# Reports whether PATH holds an executable file for a command.
#
# Arguments:
#   1. path: PATH to search.
#   2. name: Name of the command.
#
# Returns:
#   0 when the command is available, 1 when it is not.
##
_skip_command_available() {
  # 'type -P' prints a remembered location before it searches. Assigning PATH
  # makes Bash forget the locations, and the subshell keeps the change here.
  (
    PATH="${1}"
    type -P -- "${2}" >/dev/null
  )
}

##
# Validates the names of platforms.
#
# Arguments:
#   1+. platforms: Names to validate.
##
_skip_validate_platforms() {
  if [ "$#" -eq 0 ]; then
    flunk "At least one platform name is required."
    return 1
  fi

  local platform
  for platform in "$@"; do
    case "${platform}" in
      linux | macos | windows) ;;
      *)
        flunk "Platform '${platform}' is not known. Use 'linux', 'macos' or 'windows'."
        return 1
        ;;
    esac
  done
}

##
# Writes the name of the current platform.
#
# Globals:
#   OSTYPE: Set by Bash, so a mocked 'uname' does not change the result.
#
# Outputs:
#   STDOUT: 'linux', 'macos' or 'windows', or the value of OSTYPE on any other
#     platform.
##
_skip_platform() {
  case "${OSTYPE}" in
    linux*) echo "linux" ;;
    darwin*) echo "macos" ;;
    msys* | cygwin* | mingw* | win32) echo "windows" ;;
    *) printf '%s\n' "${OSTYPE}" ;;
  esac
}
