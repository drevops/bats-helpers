#!/usr/bin/env bash
##
# @file
# Isolation of a test from the environment of the machine it runs on.
#

##
# Replaces the inherited environment with one that is the same everywhere.
#
# Call this first in the test's 'setup' function. It changes the shell it runs
# in, so calling it through 'run' or in a subshell isolates nothing.
#
# Arguments:
#   1+. names: Names of variables and exported functions to keep. A named
#     variable is left as it is, whether or not it is set. Optional.
#
# Globals:
#   BATS_TEST_TMPDIR: Per-test sandbox the directories are created in.
#   HOME, TMPDIR, XDG_*: Set to new directories.
#   LANG, LC_ALL, TZ, TERM, PAGER, EDITOR, VISUAL: Set to fixed values.
#   GIT_CONFIG_*, GIT_ATTR_NOSYSTEM: Set to ignore the configuration of the
#     machine.
#
# Outputs:
#   STDERR: The error message when the sandbox cannot be resolved.
#
# Examples:
#   env_isolate
#   env_isolate DOCKER_HOST NODE_EXTRA_CA_CERTS
##
env_isolate() {
  # A local with the name of an inherited variable would be unset in its place,
  # so these names are ones that no machine exports.
  local _env_kept=" "
  local _env_name

  for _env_name in "$@"; do
    case "${_env_name}" in
      '' | [0-9]* | *[!a-zA-Z0-9_]*)
        # A function name can hold characters that a variable name cannot.
        if ! declare -F "${_env_name}" >/dev/null; then
          flunk "Variable name '${_env_name}' is not valid."
          return 1
        fi
        ;;
    esac

    _env_kept="${_env_kept}${_env_name} "
  done

  # With 'nocasematch' on in the consumer's shell, 'case' would treat names that
  # differ only in case as equal.
  local _env_nocasematch=0

  if shopt -q nocasematch; then
    _env_nocasematch=1
    shopt -u nocasematch
  fi

  # An inherited function can stand in for a command that creates the
  # directories.
  _env_unset_functions "${_env_kept}"

  local _env_dir

  if ! _env_dir="$(_env_prepare_dir)"; then
    [ "${_env_nocasematch}" = "0" ] || shopt -s nocasematch
    return 1
  fi

  _env_unset_variables "${_env_kept}"

  ##
  ## Directories.
  ##

  _env_isolate_git "${_env_kept}" "${_env_dir}/home"

  _env_export "${_env_kept}" TMPDIR "${_env_dir}/tmp"
  _env_export "${_env_kept}" XDG_CACHE_HOME "${_env_dir}/home/.cache"
  _env_export "${_env_kept}" XDG_DATA_HOME "${_env_dir}/home/.local/share"
  _env_export "${_env_kept}" XDG_STATE_HOME "${_env_dir}/home/.local/state"
  _env_export "${_env_kept}" XDG_RUNTIME_DIR "${_env_dir}/runtime"

  # Native Windows programs read these instead of 'HOME' and 'TMPDIR'.
  case "$(uname)" in
    MINGW* | MSYS* | CYGWIN*)
      _env_export "${_env_kept}" USERPROFILE "${_env_dir}/home"
      _env_export "${_env_kept}" APPDATA "${_env_dir}/home/.config"
      _env_export "${_env_kept}" LOCALAPPDATA "${_env_dir}/home/.local/share"
      _env_export "${_env_kept}" TEMP "${_env_dir}/tmp"
      _env_export "${_env_kept}" TMP "${_env_dir}/tmp"
      ;;
  esac

  ##
  ## Fixed values.
  ##

  _env_export "${_env_kept}" LANG C
  _env_export "${_env_kept}" LC_ALL C
  _env_export "${_env_kept}" TZ UTC
  _env_export "${_env_kept}" TERM dumb
  _env_export "${_env_kept}" PAGER cat
  _env_export "${_env_kept}" EDITOR true
  _env_export "${_env_kept}" VISUAL true

  # Git otherwise derives an identity from the user and host names, which
  # succeeds on some machines only.
  _env_export "${_env_kept}" GIT_CONFIG_COUNT 1
  _env_export "${_env_kept}" GIT_CONFIG_KEY_0 user.useConfigOnly

  local _env_status=0
  _env_export "${_env_kept}" GIT_CONFIG_VALUE_0 true || _env_status="$?"

  [ "${_env_nocasematch}" = "0" ] || shopt -s nocasematch

  return "${_env_status}"
}

##
# Points git at a home directory and turns off its system configuration.
#
# Git before 2.32 ignores 'GIT_CONFIG_GLOBAL', so the global configuration is
# replaced through the home directory.
#
# Arguments:
#   1. kept: Names of the variables to leave alone, each between spaces.
#   2. home: Home directory.
##
_env_isolate_git() {
  local kept="${1}"
  local home="${2}"

  _env_export "${kept}" HOME "${home}"
  _env_export "${kept}" XDG_CONFIG_HOME "${home}/.config"
  _env_export "${kept}" GIT_CONFIG_NOSYSTEM 1
  _env_export "${kept}" GIT_ATTR_NOSYSTEM 1
}

##
# Exports a variable, unless it is one to keep.
#
# Arguments:
#   1. kept: Names of the variables to leave alone, each between spaces.
#   2. name: Variable name.
#   3. value: Variable value.
##
_env_export() {
  case "${1}" in *" ${2} "*) return 0 ;; esac

  export "${2}=${3}"
}

##
# Creates the directories of the isolated environment.
#
# Globals:
#   BATS_TEST_TMPDIR: Per-test sandbox the directories are created in.
#
# Outputs:
#   STDOUT: Path to the directory holding them.
#   STDERR: The error message when the sandbox cannot be resolved.
##
_env_prepare_dir() {
  if [ -z "${BATS_TEST_TMPDIR-}" ]; then
    # Written directly rather than through 'flunk', whose path rewriting needs
    # the non-empty BATS_TEST_TMPDIR that is missing here.
    echo "Environment cannot be isolated: 'BATS_TEST_TMPDIR' is not set. Call 'env_isolate' from 'setup' or from a test." >&2
    return 1
  fi

  local dir="${BATS_TEST_TMPDIR%/}/bats-helpers-env"

  if ! rm -rf "${dir}" || ! (umask 077 && mkdir "${dir}" && mkdir -p "${dir}/tmp" "${dir}/runtime" "${dir}/home/.config" "${dir}/home/.cache" "${dir}/home/.local/share" "${dir}/home/.local/state"); then
    flunk "Unable to create the environment directory '${dir}'."
    return 1
  fi

  printf '%s\n' "${dir}"
}

##
# Unsets the inherited variables.
#
# Arguments:
#   1. kept: Names of the variables to leave alone, each between spaces.
##
_env_unset_variables() {
  local _env_kept="${1}"
  local _env_name
  local -a _env_names

  # Kcov traces the shell through these.
  if [ -n "${!KCOV_*}" ]; then
    _env_kept="${_env_kept}BASH_ENV BASH_XTRACEFD LD_PRELOAD PS4 "
  fi

  mapfile -t _env_names < <(compgen -e)

  for _env_name in "${_env_names[@]}"; do
    case "${_env_kept}" in *" ${_env_name} "*) continue ;; esac

    case "${_env_name}" in
      PATH | PWD | _ | BATS_* | KCOV_*) ;;
      # Windows programs and the MSYS runtime do not start without these.
      SYSTEMROOT | SYSTEMDRIVE | WINDIR | COMSPEC | PATHEXT | PROGRAMFILES | ProgramData | PROGRAMDATA | MSYS | MSYSTEM | CYGWIN) ;;
      # The library reads these in the test shell, so only the programs that
      # the test runs stop seeing them.
      NO_COLOR | SCRIPT_FILE | STEPS | TEST_CASES) export -n "${_env_name?}" ;;
      # 'SHELLOPTS' and 'BASHOPTS' are readonly, so they can only stop being
      # exported.
      *) unset -v "${_env_name}" 2>/dev/null || export -n "${_env_name?}" ;;
    esac
  done
}

##
# Unsets the exported functions, which shadow commands of the same name.
#
# Arguments:
#   1. kept: Names of the functions to leave alone, each between spaces.
##
_env_unset_functions() {
  local kept="${1}"
  local name

  while read -r _ _ name; do
    case "${kept}" in *" ${name} "*) continue ;; esac

    # The wrapper of a mocked function belongs to the test.
    _mock_function_index "${name}" >/dev/null && continue

    case "${name}" in
      bats_* | _mock_sandbox_deny | command_not_found_handle) ;;
      *) unset -f "${name}" ;;
    esac
  done < <(declare -Fx)
}
