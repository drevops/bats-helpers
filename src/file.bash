#!/usr/bin/env bash
##
# @file
# Utilities for working with files.
#

##
# Creates a file and any missing parent directories.
#
# Arguments:
#   1. file: Path to create.
##
file_mktouch() {
  local file="${1}"
  mkdir -p "$(dirname "${file}")" && touch "${file}"
}

##
# Removes the last line of a file in place.
#
# Arguments:
#   1. file: File to trim.
##
file_trim() {
  local -a sed_opts

  if [ "$(uname)" = "Darwin" ]; then
    sed_opts=(-i '')
  else
    sed_opts=(-i)
  fi

  sed_opts+=(-e '$ d')
  sed "${sed_opts[@]}" "${1}"
}

##
# Evaluates an expression with the variables from the './.env' file in scope.
#
# Variables that were already exported are restored to their previous values
# once the expression has been evaluated. Variables that './.env' introduces
# stay exported. The file is sourced, so any command it holds runs.
#
# Every local is prefixed with '_file_env_', because a plain name would hide a
# variable of the same name from the file and from the expression.
#
# Arguments:
#   1. expression: Expression to evaluate.
#
# Outputs:
#   STDOUT: The evaluated expression.
#
# Returns:
#   The status of the evaluation.
##
file_read_env() {
  local -a _file_env_names=()
  local -A _file_env_values=()
  local _file_env_name
  local _file_env_status=0
  local _file_env_allexport=0

  if [ -f "./.env" ]; then
    mapfile -t _file_env_names < <(compgen -e)

    for _file_env_name in "${_file_env_names[@]}"; do
      _file_env_values["${_file_env_name}"]="${!_file_env_name-}"
    done

    case "$-" in *a*) _file_env_allexport=1 ;; esac

    set -a
    # shellcheck disable=SC1091
    . "./.env" || true
    [ "${_file_env_allexport}" = "1" ] || set +a
  fi

  # shellcheck disable=SC2294
  eval echo "$@" || _file_env_status="$?"

  # Bash before 4.4 treats an empty array as unset under 'set -u'.
  for _file_env_name in ${_file_env_names[@]+"${_file_env_names[@]}"}; do
    # With 'set -a' on in the caller, the locals are exported too.
    if [ "${_file_env_name:0:10}" = "_file_env_" ]; then
      continue
    fi

    # An unchanged variable can be read-only, so it is not assigned.
    if [ -n "${!_file_env_name+x}" ] && [ "${!_file_env_name}" = "${_file_env_values["${_file_env_name}"]}" ]; then
      continue
    fi

    export "${_file_env_name}=${_file_env_values["${_file_env_name}"]}"
  done

  return "${_file_env_status}"
}

##
# Resolves the backup location of a file.
#
# The source path is mirrored below the backup root, so files in different
# directories keep separate backups. The path is used as written, without its
# leading slash, and is not resolved, so a relative and an absolute path to the
# same location can have separate backups. Paths with a parent directory
# reference are rejected, as they resolve outside of that root.
#
# Arguments:
#   1. file: File whose backup path to resolve.
#
# Globals:
#   BATS_HELPERS_FILE_BACKUP_DIR: Backup root. Defaults to a directory within
#     the per-test temporary directory, so that BATS removes the backups with
#     the rest of the test sandbox.
#   BATS_TEST_TMPDIR: Per-test sandbox, used when no directory is set.
#
# Outputs:
#   STDOUT: The backup path.
##
file_backup_path() {
  local file="${1}"

  case "/${file}/" in
    */../*)
      flunk "Unable to resolve the backup path: file '${file}' contains a parent directory reference."
      return 1
      ;;
  esac

  local root
  if [ -n "${BATS_HELPERS_FILE_BACKUP_DIR-}" ]; then
    root="${BATS_HELPERS_FILE_BACKUP_DIR}"
  else
    root="${BATS_TEST_TMPDIR:+${BATS_TEST_TMPDIR}/bats-helpers-backup}"
  fi

  if [ -z "${root}" ]; then
    flunk "Unable to resolve the backup directory: 'BATS_TEST_TMPDIR' is not set. Set BATS_HELPERS_FILE_BACKUP_DIR to a writable directory."
    return 1
  fi

  printf '%s\n' "${root%/}/${file#/}"
}

##
# Reports whether a path is absent or belongs to the current user.
#
# A symlink is never owned, because the write or the read that follows would
# land on its target.
#
# Arguments:
#   1. path: Path to check.
#
# Returns:
#   0 when the path is absent or owned, 1 when it is a symlink or belongs to
#   another user.
##
_file_is_owned() {
  local path="${1}"

  [ -L "${path}" ] && return 1
  [ -e "${path}" ] || return 0

  [ -O "${path}" ]
}

##
# Validates that a file to change is not a symlink.
#
# A write to a symlink lands on its target.
#
# Arguments:
#   1. file: File to check.
##
_file_validate_target() {
  local file="${1}"

  if [ -L "${file}" ]; then
    format_error "File is a symlink, but should not be" "file" "${file}" | flunk
    return 1
  fi
}

##
# Validates that every component of a backup path belongs to the current user.
#
# The backup root itself is left out, because it may be a shared directory.
#
# Arguments:
#   1. file: File the backup is of.
#   2. backup: Path returned by 'file_backup_path'.
##
_file_validate_backup() {
  local file="${1}"
  local backup="${2}"

  local remainder="${file#/}"
  local walked="${backup%"/${remainder}"}"
  local component

  while [ -n "${remainder}" ]; do
    component="${remainder%%/*}"

    if [ "${component}" = "${remainder}" ]; then
      remainder=""
    else
      remainder="${remainder#*/}"
    fi

    # Both name the directory already walked, which may be the backup root.
    if [ -z "${component}" ] || [ "${component}" = "." ]; then
      continue
    fi

    walked="${walked}/${component}"

    if ! _file_is_owned "${walked}"; then
      flunk "Backup path '${walked}' is a symlink or belongs to another user."
      return 1
    fi
  done

  return 0
}

##
# Appends a variable assignment to a file, backing the file up first.
#
# The value is written verbatim, so the caller quotes a value that a shell will
# read, as 'file_read_env' does.
#
# Arguments:
#   1. file: File to append to.
#   2. name: Variable name.
#   3. value: Variable value.
##
file_add_var() {
  local file="${1}"
  local name="${2}"
  local value="${3}"

  _file_validate_target "${file}" || return 1

  if [ ! -f "${file}" ]; then
    format_error "File does not exist" "file" "${file}" | flunk
    return 1
  fi

  local backup
  backup="$(file_backup_path "${file}")" || return 1

  # 'mkdir' follows a symlink on the path, so the path is validated before the
  # directories are created. The second check covers a change in between.
  _file_validate_backup "${file}" "${backup}" || return 1

  # The subshells scope the mask that keeps the backups private.
  (umask 077 && mkdir -p "$(dirname "${backup}")") || return 1
  _file_validate_backup "${file}" "${backup}" || return 1

  # Replacing the backup would otherwise remove the file.
  if [ "${file}" -ef "${backup}" ]; then
    flunk "Backup path '${backup}' is the same file as '${file}'."
    return 1
  fi

  _file_write_backup "${file}" "${backup}" || return 1

  printf '%s\n' "${name}=${value}" >>"${file}"
}

##
# Writes the backup of a file as a new private file.
#
# In a shared directory, another user can put a link to a different file at the
# path of the backup, so an existing entry is replaced and never written to.
#
# Arguments:
#   1. file: File to back up.
#   2. backup: Path returned by 'file_backup_path'.
##
_file_write_backup() {
  local file="${1}"
  local backup="${2}"

  # The previous backup is kept when the file cannot be read.
  if [ ! -r "${file}" ]; then
    flunk "File '${file}' cannot be read."
    return 1
  fi

  rm -f "${backup}" || return 1

  if ! (umask 077 && set -C && cat <"${file}" >"${backup}"); then
    flunk "Backup '${backup}' cannot be written."
    return 1
  fi

  [ ! -x "${file}" ] || chmod u+x "${backup}"
}

##
# Restores a file from the backup taken by 'file_add_var'.
#
# Arguments:
#   1. file: File to restore.
##
file_restore() {
  local file="${1}"

  _file_validate_target "${file}" || return 1

  local backup
  backup="$(file_backup_path "${file}")" || return 1

  _file_validate_backup "${file}" "${backup}" || return 1

  if [ ! -f "${backup}" ]; then
    format_error "Backup does not exist" "file" "${file}" "backup" "${backup}" | flunk
    return 1
  fi

  # The path can change after it was validated, so the backup is copied from an
  # open file whose own owner is checked.
  local is_new=0
  [ -e "${file}" ] || is_new=1

  local is_owned=1
  local copy_status=0
  # shellcheck disable=SC2094 # The ownership check does not write the file.
  {
    if ! _file_is_owned "${backup}" || [ ! -O /dev/fd/9 ]; then
      is_owned=0
    else
      (umask 077 && cp -f /dev/fd/9 "${file}") || copy_status="$?"
    fi
  } 9<"${backup}" || return 1

  if [ "${is_owned}" = "0" ]; then
    flunk "Backup path '${backup}' is a symlink or belongs to another user."
    return 1
  fi

  [ "${copy_status}" -eq 0 ] || return "${copy_status}"

  # A new file takes the mode of the descriptor on some platforms, which can be
  # read-only.
  if [ "${is_new}" = "1" ]; then
    chmod u+rw "${file}" || return 1
    [ ! -x "${backup}" ] || chmod u+x "${file}"
  fi
}
