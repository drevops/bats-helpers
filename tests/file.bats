#!/usr/bin/env bats
#
# Tests for file utilities.
#
# shellcheck disable=SC2129,SC2030,SC2031

load _test_helper

@test "file_mktouch" {
  assert_file_not_exists "${BATS_TEST_TMPDIR}/dir1/dir2/dir3/file.txt"
  file_mktouch "${BATS_TEST_TMPDIR}/dir1/dir2/dir3/file.txt"
  assert_file_exists "${BATS_TEST_TMPDIR}/dir1/dir2/dir3/file.txt"
}

@test "file_trim" {
  echo "line1" >>"${BATS_TEST_TMPDIR}/file.txt"
  echo "line2" >>"${BATS_TEST_TMPDIR}/file.txt"
  echo "line3" >>"${BATS_TEST_TMPDIR}/file.txt"

  file_trim "${BATS_TEST_TMPDIR}/file.txt"

  assert_file_contains "${BATS_TEST_TMPDIR}/file.txt" "line1"
  assert_file_contains "${BATS_TEST_TMPDIR}/file.txt" "line2"
  assert_file_not_contains "${BATS_TEST_TMPDIR}/file.txt" "line3"

  file_trim "${BATS_TEST_TMPDIR}/file.txt"

  assert_file_contains "${BATS_TEST_TMPDIR}/file.txt" "line1"
  assert_file_not_contains "${BATS_TEST_TMPDIR}/file.txt" "line2"
  assert_file_not_contains "${BATS_TEST_TMPDIR}/file.txt" "line3"
}

@test "file_read_env" {
  pushd "${BATS_TEST_TMPDIR}"

  assert_file_not_exists ".env"

  echo "VAR1=val1" >>.env
  echo "VAR2=val2" >>.env
  # shellcheck disable=SC2016
  run file_read_env '$VAR1'
  assert_success
  assert_output_contains "val1"
  # shellcheck disable=SC2016
  run file_read_env '$VAR2'
  assert_success
  assert_output_contains "val2"

  popd
}

@test "file_read_env restores exported variables after the evaluation" {
  pushd "${BATS_TEST_TMPDIR}"

  export ENV_CHANGED=$'before\nsecond line'
  export ENV_REMOVED="unset"
  export ENV_KEPT="kept"
  readonly ENV_KEPT
  printf '%s\n' 'ENV_CHANGED=fromenv' 'unset ENV_REMOVED' 'ENV_ADDED=added' 'name=plain' 'false' >.env

  # shellcheck disable=SC2016
  file_read_env '${ENV_CHANGED} ${ENV_REMOVED-none} ${ENV_KEPT} ${ENV_ADDED} ${name}' >actual

  assert_equal "fromenv none kept added plain" "$(cat actual)"
  assert_equal $'before\nsecond line' "${ENV_CHANGED}"
  assert_equal "unset" "${ENV_REMOVED}"
  assert_variable_exported ENV_REMOVED
  assert_equal "added" "${ENV_ADDED}"
  assert_variable_exported ENV_ADDED

  # A later assignment is not exported.
  # shellcheck disable=SC2034
  ENV_LATER="value"
  assert_variable_not_exported ENV_LATER

  popd
}

@test "file_read_env with the shell options of the caller" {
  pushd "${BATS_TEST_TMPDIR}"
  echo "ENV_ADDED=added" >.env

  # The closed descriptor makes the evaluation fail.
  local is_failed=0
  local is_kept=0
  set -a
  file_read_env 'value' >&- 2>/dev/null || is_failed=1
  case "$-" in *a*) is_kept=1 ;; esac
  set +a

  assert_equal "1" "${is_failed}"
  assert_equal "1" "${is_kept}"

  rm .env
  # shellcheck disable=SC2329
  read_unset() {
    set -u
    file_read_env 'value'
  }
  run read_unset
  assert_success
  assert_output "value"

  popd
}

@test "file_read_env without a file" {
  pushd "${BATS_TEST_TMPDIR}"
  export ENV_CHANGED="before"

  # shellcheck disable=SC2016
  run file_read_env '${ENV_CHANGED}'
  assert_success
  assert_output "before"

  popd
}

@test "file_backup_path" {
  run file_backup_path "${BATS_TEST_TMPDIR}/.env"
  assert_success
  assert_output "${BATS_TEST_TMPDIR}/bats-helpers-backup/${BATS_TEST_TMPDIR#/}/.env"

  run file_backup_path ".env"
  assert_success
  assert_output "${BATS_TEST_TMPDIR}/bats-helpers-backup/.env"
}

@test "file_backup_path with a custom directory" {
  export BATS_HELPERS_FILE_BACKUP_DIR="${BATS_TEST_TMPDIR}/custom"

  run file_backup_path "${BATS_TEST_TMPDIR}/.env"
  assert_success
  assert_output "${BATS_TEST_TMPDIR}/custom/${BATS_TEST_TMPDIR#/}/.env"

  # A trailing slash does not produce a double separator.
  export BATS_HELPERS_FILE_BACKUP_DIR="${BATS_TEST_TMPDIR}/custom/"

  run file_backup_path ".env"
  assert_success
  assert_output "${BATS_TEST_TMPDIR}/custom/.env"
}

@test "file_backup_path with a parent directory reference" {
  run file_backup_path "${BATS_TEST_TMPDIR}/../.env"
  assert_failure
  assert_output_contains "contains a parent directory reference"

  run file_backup_path "../.env"
  assert_failure

  run file_backup_path "${BATS_TEST_TMPDIR}/..hidden.env"
  assert_success
  assert_output "${BATS_TEST_TMPDIR}/bats-helpers-backup/${BATS_TEST_TMPDIR#/}/..hidden.env"
}

@test "file_backup_path without a sandbox" {
  local original="${BATS_TEST_TMPDIR}"

  BATS_TEST_TMPDIR=""
  run file_backup_path ".env"
  BATS_TEST_TMPDIR="${original}"

  assert_failure
}

@test "file_add_var and file_restore" {
  local backup="${BATS_TEST_TMPDIR}/bats-helpers-backup/${BATS_TEST_TMPDIR#/}/.env"

  echo "line1" >>"${BATS_TEST_TMPDIR}/.env"
  echo "line2" >>"${BATS_TEST_TMPDIR}/.env"

  file_add_var "${BATS_TEST_TMPDIR}/.env" "VAR" "value"

  assert_file_exists "${BATS_TEST_TMPDIR}/.env"
  assert_file_contains "${BATS_TEST_TMPDIR}/.env" "line1"
  assert_file_contains "${BATS_TEST_TMPDIR}/.env" "line2"
  assert_file_contains "${BATS_TEST_TMPDIR}/.env" "VAR=value"

  assert_file_exists "${backup}"
  assert_file_contains "${backup}" "line1"
  assert_file_contains "${backup}" "line2"
  assert_file_not_contains "${backup}" "VAR=value"

  file_restore "${BATS_TEST_TMPDIR}/.env"

  assert_file_exists "${BATS_TEST_TMPDIR}/.env"
  assert_file_contains "${BATS_TEST_TMPDIR}/.env" "line1"
  assert_file_contains "${BATS_TEST_TMPDIR}/.env" "line2"
  assert_file_not_contains "${BATS_TEST_TMPDIR}/.env" "VAR=value"
}

@test "file_add_var and file_restore in a custom directory" {
  export BATS_HELPERS_FILE_BACKUP_DIR="${BATS_TEST_TMPDIR}/custom"

  echo "line1" >>"${BATS_TEST_TMPDIR}/.env"

  file_add_var "${BATS_TEST_TMPDIR}/.env" "VAR" "value"

  assert_file_exists "${BATS_HELPERS_FILE_BACKUP_DIR}/${BATS_TEST_TMPDIR#/}/.env"
  assert_file_not_exists "${BATS_TEST_TMPDIR}/bats-helpers-backup/${BATS_TEST_TMPDIR#/}/.env"

  file_restore "${BATS_TEST_TMPDIR}/.env"

  assert_file_not_contains "${BATS_TEST_TMPDIR}/.env" "VAR=value"
}

@test "file_add_var preserves the value verbatim" {
  echo "line1" >>"${BATS_TEST_TMPDIR}/.env"

  file_add_var "${BATS_TEST_TMPDIR}/.env" "VAR" "*"

  assert_file_contains "${BATS_TEST_TMPDIR}/.env" "VAR=*"
}

@test "file_add_var backs up files independently" {
  echo "first" >>"${BATS_TEST_TMPDIR}/first.env"
  echo "second" >>"${BATS_TEST_TMPDIR}/second.env"

  file_add_var "${BATS_TEST_TMPDIR}/first.env" "VAR" "1"
  file_add_var "${BATS_TEST_TMPDIR}/second.env" "VAR" "2"

  file_restore "${BATS_TEST_TMPDIR}/first.env"

  assert_file_contains "${BATS_TEST_TMPDIR}/first.env" "first"
  assert_file_not_contains "${BATS_TEST_TMPDIR}/first.env" "VAR=1"

  assert_file_contains "${BATS_TEST_TMPDIR}/second.env" "second"
  assert_file_contains "${BATS_TEST_TMPDIR}/second.env" "VAR=2"
}

# The file assertions glob their argument, so a path with spaces is read back
# with "cat" instead.
@test "file_add_var and file_restore with spaces in the path" {
  mkdir -p "${BATS_TEST_TMPDIR}/dir with spaces"
  echo "line1" >>"${BATS_TEST_TMPDIR}/dir with spaces/.env"

  file_add_var "${BATS_TEST_TMPDIR}/dir with spaces/.env" "VAR" "value"

  run cat "${BATS_TEST_TMPDIR}/dir with spaces/.env"
  assert_success
  assert_output_contains "VAR=value"

  file_restore "${BATS_TEST_TMPDIR}/dir with spaces/.env"

  run cat "${BATS_TEST_TMPDIR}/dir with spaces/.env"
  assert_success
  assert_output_contains "line1"
  assert_output_not_contains "VAR=value"
}

@test "file_add_var and file_restore for a file named '-'" {
  cd "${BATS_TEST_TMPDIR}"
  echo "line1" >"-"

  file_add_var "-" "VAR" "value" </dev/null
  assert_equal $'line1\nVAR=value' "$(cat <"-")"

  file_restore "-"
  assert_equal "line1" "$(cat <"-")"
}

@test "file_add_var for a missing file" {
  run file_add_var "${BATS_TEST_TMPDIR}/missing.env" "VAR" "value"
  assert_failure
  assert_output_contains "does not exist"

  assert_file_not_exists "${BATS_TEST_TMPDIR}/missing.env"
}

@test "file_restore without a backup" {
  echo "line1" >>"${BATS_TEST_TMPDIR}/.env"

  run file_restore "${BATS_TEST_TMPDIR}/.env"
  assert_failure
  assert_output_contains "-- Backup does not exist --"

  assert_file_contains "${BATS_TEST_TMPDIR}/.env" "line1"
}

@test "file_add_var and file_restore reject a symlink on the backup path" {
  export BATS_HELPERS_FILE_BACKUP_DIR="${BATS_TEST_TMPDIR}/custom"
  mkdir "${BATS_HELPERS_FILE_BACKUP_DIR}" "${BATS_TEST_TMPDIR}/project" "${BATS_TEST_TMPDIR}/target"
  cd "${BATS_TEST_TMPDIR}/project"
  mkdir "config"
  echo "line1" >"config/.env"
  echo "planted" >"${BATS_TEST_TMPDIR}/target/.env"
  ln -s "${BATS_TEST_TMPDIR}/target" "${BATS_HELPERS_FILE_BACKUP_DIR}/config"

  run file_add_var "config/.env" "VAR" "value"
  assert_failure
  assert_output_contains "is a symlink or belongs to another user"
  assert_file_contains "${BATS_TEST_TMPDIR}/target/.env" "planted"
  assert_file_not_contains "config/.env" "VAR=value"

  run file_restore "config/.env"
  assert_failure
  assert_output_contains "is a symlink or belongs to another user"
  assert_file_contains "config/.env" "line1"
}

@test "file_add_var creates no directory through a symlink on the backup path" {
  export BATS_HELPERS_FILE_BACKUP_DIR="${BATS_TEST_TMPDIR}/custom"
  mkdir -p "${BATS_HELPERS_FILE_BACKUP_DIR}" "${BATS_TEST_TMPDIR}/project/config/nested" "${BATS_TEST_TMPDIR}/target"
  cd "${BATS_TEST_TMPDIR}/project"
  echo "line1" >"config/nested/.env"
  ln -s "${BATS_TEST_TMPDIR}/target" "${BATS_HELPERS_FILE_BACKUP_DIR}/config"

  run file_add_var "config/nested/.env" "VAR" "value"
  assert_failure
  assert_output_contains "is a symlink or belongs to another user"
  assert_dir_empty "${BATS_TEST_TMPDIR}/target"
}

@test "file_add_var and file_restore reject a file that is a symlink" {
  local file="${BATS_TEST_TMPDIR}/file.env"
  local target="${BATS_TEST_TMPDIR}/target.env"
  echo "ONE=1" >"${file}"
  file_add_var "${file}" "TWO" "2"

  echo "target" >"${target}"
  rm "${file}"
  ln -s "${target}" "${file}"

  run file_add_var "${file}" "THREE" "3"
  assert_failure
  assert_output_contains "File is a symlink, but should not be"

  run file_restore "${file}"
  assert_failure
  assert_output_contains "File is a symlink, but should not be"

  run cat "${target}"
  assert_output "target"
}

@test "file_add_var does not check the ownership of the backup root" {
  export BATS_HELPERS_FILE_BACKUP_DIR="${BATS_TEST_TMPDIR}/link"
  mkdir "${BATS_TEST_TMPDIR}/custom"
  ln -s "${BATS_TEST_TMPDIR}/custom" "${BATS_HELPERS_FILE_BACKUP_DIR}"
  cd "${BATS_TEST_TMPDIR}"
  echo "line1" >".env"

  file_add_var "./.env" "VAR" "value"
  assert_file_contains "${BATS_TEST_TMPDIR}/custom/.env" "line1"

  file_restore "./.env"
  assert_file_not_contains ".env" "VAR=value"
}

@test "file_add_var keeps a file whose backup path is the file itself" {
  cd "${BATS_TEST_TMPDIR}"
  export BATS_HELPERS_FILE_BACKUP_DIR="."
  echo "line1" >".env"

  run file_add_var ".env" "VAR" "value"
  assert_failure
  assert_output_contains "is the same file as"
  assert_file_contains ".env" "line1"
  assert_file_not_contains ".env" "VAR=value"
}

@test "file_add_var keeps the previous backup when the file cannot be read" {
  skip_without_modes

  local file="${BATS_TEST_TMPDIR}/.env"
  echo "line1" >"${file}"
  file_add_var "${file}" "VAR" "value"

  chmod 200 "${file}"
  run file_add_var "${file}" "OTHER" "value"
  assert_failure
  chmod 600 "${file}"

  file_restore "${file}"
  assert_file_contains "${file}" "line1"
  assert_file_not_contains "${file}" "VAR=value"
}

@test "file_add_var replaces a hard link at the backup path" {
  export BATS_HELPERS_FILE_BACKUP_DIR="${BATS_TEST_TMPDIR}/custom"
  mkdir "${BATS_HELPERS_FILE_BACKUP_DIR}"
  cd "${BATS_TEST_TMPDIR}"
  echo "line1" >".env"
  echo "kept" >"other"
  ln "other" "custom/.env"

  file_add_var ".env" "VAR" "value"

  assert_equal "kept" "$(cat "other")"
  assert_equal "line1" "$(cat "custom/.env")"
}

@test "file_restore brings back a deleted file with access for the current user" {
  skip_without_modes

  local file="${BATS_TEST_TMPDIR}/script"
  echo "line1" >"${file}"
  chmod 755 "${file}"
  file_add_var "${file}" "VAR" "value"

  rm "${file}"
  file_restore "${file}"
  assert_file_mode "${file}" 700
  assert_equal "line1" "$(cat "${file}")"
}

@test "file_restore keeps the mode of an existing file" {
  skip_without_modes

  local file="${BATS_TEST_TMPDIR}/.env"
  echo "line1" >"${file}"
  chmod 640 "${file}"
  file_add_var "${file}" "VAR" "value"

  file_restore "${file}"
  assert_file_mode "${file}" 640
  assert_equal "line1" "$(cat "${file}")"
}

@test "file_add_var keeps the backup private" {
  skip_without_modes

  umask 022
  export BATS_HELPERS_FILE_BACKUP_DIR="${BATS_TEST_TMPDIR}/custom"
  echo "line1" >"${BATS_TEST_TMPDIR}/.env"
  chmod 644 "${BATS_TEST_TMPDIR}/.env"

  file_add_var "${BATS_TEST_TMPDIR}/.env" "VAR" "value"

  assert_file_mode "${BATS_HELPERS_FILE_BACKUP_DIR}" 700
  assert_file_mode "$(file_backup_path "${BATS_TEST_TMPDIR}/.env")" 600

  chmod 644 "$(file_backup_path "${BATS_TEST_TMPDIR}/.env")"
  file_add_var "${BATS_TEST_TMPDIR}/.env" "VAR" "value"
  assert_file_mode "$(file_backup_path "${BATS_TEST_TMPDIR}/.env")" 600
}

@test "_file_is_owned" {
  _file_is_owned "${BATS_TEST_TMPDIR}/absent"

  touch "${BATS_TEST_TMPDIR}/file"
  _file_is_owned "${BATS_TEST_TMPDIR}/file"

  ln -s "file" "${BATS_TEST_TMPDIR}/link"
  run _file_is_owned "${BATS_TEST_TMPDIR}/link"
  assert_failure

  ln -s "absent" "${BATS_TEST_TMPDIR}/dangling"
  run _file_is_owned "${BATS_TEST_TMPDIR}/dangling"
  assert_failure
}
