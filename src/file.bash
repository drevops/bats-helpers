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
# Arguments:
#   1. expression: Expression to evaluate.
#
# Globals:
#   BATS_TEST_TMPDIR: Per-test sandbox the snapshot of exported variables is
#     written to.
#
# Outputs:
#   STDOUT: The evaluated expression.
##
file_read_env() {
  local t
  # The snapshot lives in the per-test sandbox so that bats removes it even when
  # the restore below never runs.
  # shellcheck disable=SC1090,SC1091
  [ -f "./.env" ] && t="$(mktemp "${BATS_TEST_TMPDIR}/bats-helpers-env.XXXXXX")" && export -p >"${t}" && set -a && . "./.env" && set +a && . "${t}" && rm "${t}" && unset t

  # shellcheck disable=SC2294
  eval echo "$@"
}

##
# Resolves the backup location of a file.
#
# The source path is mirrored below the backup root, so files in different
# directories keep separate backups. A leading slash is stripped, so relative
# and absolute paths to the same location share one backup. Paths with a parent
# directory reference are rejected, as they resolve outside of that root.
#
# Arguments:
#   1. file: File whose backup path to resolve.
#
# Globals:
#   BATS_HELPERS_FILE_BACKUP_DIR: Backup root. Defaults to a directory within
#     the per-test temporary directory, so that BATS removes the backups with
#     the rest of the test sandbox.
#   BATS_HELPERS_BACKUP_DIR: Deprecated name of the above.
#   BATS_TEST_TMPDIR: Per-test sandbox, used when no directory is set.
#   BATS_HELPERS_DEPRECATION_QUIET: Non-empty suppresses this library's
#     deprecation notices.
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
  elif [ -n "${BATS_HELPERS_BACKUP_DIR-}" ]; then
    [ -n "${BATS_HELPERS_DEPRECATION_QUIET-}" ] || echo "Deprecated: 'BATS_HELPERS_BACKUP_DIR' will be removed in v2.1. Use 'BATS_HELPERS_FILE_BACKUP_DIR' instead." >&3
    root="${BATS_HELPERS_BACKUP_DIR}"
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

  if [ ! -f "${file}" ]; then
    format_error "File does not exist" "file" "${file}" | flunk
    return 1
  fi

  local backup
  backup="$(file_backup_path "${file}")" || return 1

  # The subshells scope the mask that keeps the backups private.
  (umask 077 && mkdir -p "$(dirname "${backup}")") || return 1
  _file_validate_backup "${file}" "${backup}" || return 1

  # Making the backup private would otherwise change the mode of the file.
  if [ "${file}" -ef "${backup}" ]; then
    flunk "Backup path '${backup}' is the same file as '${file}'."
    return 1
  fi

  # A copy over an existing backup keeps the mode of that backup.
  if [ -f "${backup}" ]; then
    chmod go= "${backup}" || return 1
  fi

  (umask 077 && cp -f "${file}" "${backup}") || return 1

  printf '%s\n' "${name}=${value}" >>"${file}"
}

##
# Restores a file from the backup taken by 'file_add_var'.
#
# Arguments:
#   1. file: File to restore.
##
file_restore() {
  local file="${1}"

  local backup
  backup="$(file_backup_path "${file}")" || return 1

  _file_validate_backup "${file}" "${backup}" || return 1

  if [ ! -f "${backup}" ]; then
    format_error "Backup does not exist" "file" "${file}" "backup" "${backup}" | flunk
    return 1
  fi

  cp -f "${backup}" "${file}"
}

##
## Deprecated aliases, removed in v2.1.
##

mktouch() {
  [ -n "${BATS_HELPERS_DEPRECATION_QUIET-}" ] || echo "Deprecated: 'mktouch' will be removed in v2.1. Use 'file_mktouch' instead." >&3
  file_mktouch "$@"
}

trim_file() {
  [ -n "${BATS_HELPERS_DEPRECATION_QUIET-}" ] || echo "Deprecated: 'trim_file' will be removed in v2.1. Use 'file_trim' instead." >&3
  file_trim "$@"
}

read_env() {
  [ -n "${BATS_HELPERS_DEPRECATION_QUIET-}" ] || echo "Deprecated: 'read_env' will be removed in v2.1. Use 'file_read_env' instead." >&3
  file_read_env "$@"
}

add_var_to_file() {
  [ -n "${BATS_HELPERS_DEPRECATION_QUIET-}" ] || echo "Deprecated: 'add_var_to_file' will be removed in v2.1. Use 'file_add_var' instead." >&3
  file_add_var "$@"
}

restore_file() {
  [ -n "${BATS_HELPERS_DEPRECATION_QUIET-}" ] || echo "Deprecated: 'restore_file' will be removed in v2.1. Use 'file_restore' instead." >&3
  file_restore "$@"
}
