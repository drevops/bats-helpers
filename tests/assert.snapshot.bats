#!/usr/bin/env bats
#
# Tests for snapshot assertions.
#
# shellcheck disable=SC2030,SC2031,SC2034

load _test_helper

##
# Points the snapshots of the current test at its temporary directory.
#
# Globals:
#   BATS_TEST_DIRNAME: Set to a directory below the temporary one.
#   snapshot_dir: Set to the directory holding the snapshots of this file.
#   snapshot_file: Set to the default snapshot of the current test.
##
snapshot_sandbox() {
  BATS_TEST_DIRNAME="${BATS_TEST_TMPDIR}/suite"
  snapshot_dir="${BATS_TEST_DIRNAME}/__snapshots__/assert.snapshot.bats"
  snapshot_file="${snapshot_dir}/${BATS_TEST_NAME}.snap"
  mkdir -p "${snapshot_dir}"
  unset BATS_HELPERS_SNAPSHOT_UPDATE
}

##
# Asserts the exact bytes of a snapshot.
#
# Arguments:
#   1. expected: Expected contents.
#   2. file: Snapshot to read. Optional, defaults to the one of the test.
##
assert_snapshot_bytes() {
  local contents
  IFS= read -r -d '' contents <"${2:-${snapshot_file}}" || true
  assert_equal "${1}" "${contents}"
}

@test "assert_output_equals_snapshot" {
  snapshot_sandbox
  printf 'first\nsecond' >"${snapshot_file}"

  run printf 'first\nsecond\n'
  assert_output_equals_snapshot

  run printf 'first\nchanged\n'
  run assert_output_equals_snapshot
  assert_failure
  assert_output_contains_case "Output does not equal snapshot"
  assert_output_contains_case "/__snapshots__/assert.snapshot.bats/${BATS_TEST_NAME}.snap"
  assert_output_contains_case "+++ output"
  assert_output_contains_case "-second"
  assert_output_contains_case "+changed"
  assert_output_contains_case "BATS_HELPERS_SNAPSHOT_UPDATE=1"
  assert_snapshot_bytes $'first\nsecond'
}

@test "assert_output_equals_snapshot single line reports a diff" {
  snapshot_sandbox
  printf 'one' >"${snapshot_file}"

  run echo "two"
  run assert_output_equals_snapshot
  assert_failure
  assert_output_matches_case '--- [^ ]*\.snap'
  assert_output_contains_case "-one"
  assert_output_contains_case "+two"
}

@test "assert_stderr_equals_snapshot" {
  bats_require_minimum_version 1.5.0
  snapshot_sandbox
  printf 'warning' >"${snapshot_dir}/${BATS_TEST_NAME}.err.snap"

  run --separate-stderr bash -c 'echo out; echo warning >&2'
  assert_stderr_equals_snapshot "err"

  run --separate-stderr bash -c 'echo out; echo error >&2'
  run assert_stderr_equals_snapshot "err"
  assert_failure
  assert_output_contains_case "Stderr does not equal snapshot"
  assert_output_contains_case "+error"

  run true
  unset stderr
  run assert_stderr_equals_snapshot "err"
  assert_failure
  assert_output_contains_case "--separate-stderr"
}

@test "assert_string_equals_snapshot" {
  snapshot_sandbox
  printf 'value' >"${snapshot_file}"

  assert_string_equals_snapshot "value"

  run assert_string_equals_snapshot "Value"
  assert_failure
  assert_output_contains_case "String does not equal snapshot"

  run assert_string_equals_snapshot
  assert_failure
  assert_output_contains_case "A string is required."
}

@test "assert_file_equals_snapshot" {
  snapshot_sandbox
  printf 'line\n' >"${snapshot_file}"
  printf 'line\n' >"${BATS_TEST_TMPDIR}/same.txt"
  printf 'line' >"${BATS_TEST_TMPDIR}/other.txt"
  printf 'a\0b' >"${BATS_TEST_TMPDIR}/binary"

  assert_file_equals_snapshot "${BATS_TEST_TMPDIR}/same.txt"

  run assert_file_equals_snapshot "${BATS_TEST_TMPDIR}/other.txt"
  assert_failure
  assert_output_contains_case "File does not equal snapshot"
  assert_output_contains_case "/other.txt"

  run assert_file_equals_snapshot "${BATS_TEST_TMPDIR}/other.txt" "missing"
  assert_failure
  assert_output_contains_case "contents : line"

  run assert_file_equals_snapshot "${BATS_TEST_TMPDIR}/absent.txt"
  assert_failure
  assert_output_contains_case "File does not exist"

  run assert_file_equals_snapshot "${BATS_TEST_TMPDIR}"
  assert_failure
  assert_output_contains_case "File is not a regular file"

  run assert_file_equals_snapshot "${BATS_TEST_TMPDIR}/binary"
  assert_failure
  assert_output_contains_case "File is not a text file"

  run assert_file_equals_snapshot
  assert_failure
  assert_output_contains_case "A file is required."
}

@test "Snapshot missing" {
  snapshot_sandbox

  run assert_string_equals_snapshot "value"
  assert_failure
  assert_output_contains_case "Snapshot does not exist"
  assert_output_contains_case "string   : value"
  assert_output_contains_case "run the test with BATS_HELPERS_SNAPSHOT_UPDATE=1 to create the snapshot"
  assert_file_not_exists "${snapshot_file}"

  BATS_HELPERS_SNAPSHOT_UPDATE=0
  run assert_string_equals_snapshot "value"
  assert_failure
  assert_file_not_exists "${snapshot_file}"
}

@test "Snapshot trailing newlines" {
  snapshot_sandbox
  printf 'value\n' >"${snapshot_file}"

  assert_string_equals_snapshot $'value\n'

  run assert_string_equals_snapshot "value"
  assert_failure
  assert_output_contains_case "No newline at end of file"

  run assert_string_equals_snapshot $'value\n\n'
  assert_failure

  BATS_HELPERS_SNAPSHOT_UPDATE=1
  assert_string_equals_snapshot $'value\n\n' "two"
  assert_snapshot_bytes $'value\n\n' "${snapshot_dir}/${BATS_TEST_NAME}.two.snap"

  assert_string_equals_snapshot "" "empty"
  assert_snapshot_bytes "" "${snapshot_dir}/${BATS_TEST_NAME}.empty.snap"
  BATS_HELPERS_SNAPSHOT_UPDATE=0
  assert_string_equals_snapshot "" "empty"
}

@test "Snapshot line endings" {
  snapshot_sandbox
  printf 'took %%d\nsize %%d\r\n' >"${snapshot_file}"

  # Git Bash reads CRLF in a $'' literal as LF, so 'printf' builds the values.
  local value
  printf -v value 'took 1\nsize 2\r\n'
  assert_string_equals_snapshot "${value}"

  printf -v value 'took 1\r\nsize 2\r\n'
  run assert_string_equals_snapshot "${value}"
  assert_failure

  printf -v value 'took 1\nsize 2\n'
  run assert_string_equals_snapshot "${value}"
  assert_failure
}

@test "Snapshot ignores the case setting of the shell" {
  snapshot_sandbox
  printf 'value\nuser %%s' >"${snapshot_file}"

  shopt -s nocasematch
  run assert_string_equals_snapshot $'VALUE\nuser x'
  local literal_status="${status}"
  run assert_string_equals_snapshot $'value\nUSER x'
  local placeholder_status="${status}"
  shopt -u nocasematch

  assert_equal 1 "${literal_status}"
  assert_equal 1 "${placeholder_status}"
}

@test "Snapshot placeholders" {
  snapshot_sandbox
  printf '100%%%% of (%%d) files\nin %%fs by %%s' >"${snapshot_file}"

  assert_string_equals_snapshot $'100% of (12) files\nin 1.5s by me'

  run assert_string_equals_snapshot $'100% of (x) files\nin 1.5s by me'
  assert_failure
  assert_output_contains_case "+100%% of (x) files"
  # A line that matches its placeholders is not part of the difference.
  assert_output_contains_case " in %fs by %s"
  assert_output_not_contains_case "in 1.5s"

  run assert_string_equals_snapshot $'100% of (1) files\nin 1.5s by me and you'
  assert_failure
}

@test "Snapshot with an unknown placeholder" {
  snapshot_sandbox
  BATS_HELPERS_SNAPSHOT_UPDATE=1

  local line
  for line in '%x' '100%' '%d %%%'; do
    printf 'ok\n%s' "${line}" >"${snapshot_file}"

    run assert_string_equals_snapshot "value"
    assert_failure
    assert_output_contains_case "has an unknown placeholder on line 2."
    assert_snapshot_bytes "ok"$'\n'"${line}"
  done
}

@test "Snapshot normalises paths" {
  snapshot_sandbox
  BATS_HELPERS_SNAPSHOT_UPDATE=1

  # shellcheck disable=SC2016
  local expected='Built ${BATS_TEST_TMPDIR}/out'
  assert_string_equals_snapshot "Built ${BATS_TEST_TMPDIR}/out"
  assert_snapshot_bytes "${expected}"

  BATS_HELPERS_SNAPSHOT_UPDATE=0
  assert_string_equals_snapshot "Built ${BATS_TEST_TMPDIR}/out"
}

@test "Snapshot normalises only whole values of the path variables" {
  snapshot_sandbox
  printf '/work/app' >"${snapshot_file}"

  PWD="/work/appx" assert_string_equals_snapshot "/work/app"
}

@test "assert_file_equals_snapshot with an unreadable file" {
  skip_without_modes
  snapshot_sandbox
  printf '' >"${snapshot_file}"
  printf 'value' >"${BATS_TEST_TMPDIR}/unreadable.txt"
  chmod 000 "${BATS_TEST_TMPDIR}/unreadable.txt"

  run assert_file_equals_snapshot "${BATS_TEST_TMPDIR}/unreadable.txt"
  assert_failure
  assert_output_contains_case "Unable to read the file"
}

@test "Snapshot update creates and rewrites" {
  snapshot_sandbox
  rm -r "${BATS_TEST_DIRNAME}"
  BATS_HELPERS_SNAPSHOT_UPDATE=1

  assert_string_equals_snapshot $'100%\nsecond %d'
  assert_snapshot_bytes $'100%%\nsecond %%d'

  BATS_HELPERS_SNAPSHOT_UPDATE=0
  assert_string_equals_snapshot $'100%\nsecond %d'

  # The record of used snapshots starts empty in the next run of the test.
  rm "${BATS_TEST_TMPDIR}/bats-helpers-snapshots"
  BATS_HELPERS_SNAPSHOT_UPDATE=1
  assert_string_equals_snapshot $'50%\nthird\n'
  assert_snapshot_bytes $'50%%\nthird\n'
}

##
# Updates a snapshot and asserts what it holds afterwards.
#
# Arguments:
#   1. before: Contents of the snapshot.
#   2. value: Value to update it with.
#
# Outputs:
#   STDOUT: The contents of the updated snapshot.
##
snapshot_update() {
  printf '%s' "${1}" >"${snapshot_file}"
  rm -f "${BATS_TEST_TMPDIR}/bats-helpers-snapshots"
  BATS_HELPERS_SNAPSHOT_UPDATE=1 assert_string_equals_snapshot "${2}" || return 1
  cat "${snapshot_file}"
}

@test "Snapshot update keeps placeholders" {
  snapshot_sandbox

  declare -a TEST_CASES=(
    # Changed line after the placeholder.
    $'took %ds\nold' $'took 5s\nnew' $'took %ds\nnew'
    # Changed line before the placeholder.
    $'old\ntook %ds' $'new\ntook 5s' $'new\ntook %ds'
    # Lines added around the placeholder.
    $'a\ntook %ds\nb' $'x\na\ny\ntook 5s\nz\nb\nw' $'x\na\ny\ntook %ds\nz\nb\nw'
    # Lines removed around the placeholder.
    $'x\na\ntook %ds\nb\nw' $'y\ntook 5s\nz' $'y\ntook %ds\nz'
    # An identical line wins over a placeholder that also matches it.
    $'old\nStart\n%s\nend' $'new\nStart\nabc\nEND' $'new\nStart\n%s\nEND'
    # Several placeholders and a literal percent sign.
    $'old\nv%d\n5%%\nin %fs\nend' $'new\nv2\nadded\n6%\nin 1.5s\nEND' $'new\nv%d\nadded\n6%%\nin %fs\nEND'
  )

  dataprovider_run "snapshot_update" 3 "assert_output"
}

@test "Snapshot update stops when a placeholder matches no line" {
  snapshot_sandbox
  BATS_HELPERS_SNAPSHOT_UPDATE=1

  local before
  for before in $'took %ds\nend' $'a\ntook %ds\nb' $'a\nc\ntook %ds\nb\nd'; do
    printf '%s' "${before}" >"${snapshot_file}"

    run assert_string_equals_snapshot $'a\nran 5s\nc\nb'
    assert_failure
    assert_output_contains_case "Snapshot has placeholders that match no line, but an update should keep them"
    assert_output_contains_case "took %ds"
    assert_output_contains_case "edit the snapshot, or delete it to record it again"
    assert_snapshot_bytes "${before}"
  done
}

@test "Snapshot update stops above the alignment limit" {
  snapshot_sandbox
  BATS_HELPERS_SNAPSHOT_UPDATE=1

  local before
  local value
  printf -v before 'old %s\n' {1..501}
  printf -v value 'new %s\n' {1..501}
  before="old"$'\n'"took %ds"$'\n'"${before}end"
  value="new"$'\n'"took 5s"$'\n'"${value}END"
  printf '%s' "${before}" >"${snapshot_file}"

  run assert_string_equals_snapshot "${value}"
  assert_failure
  assert_output_contains_case "Snapshot has placeholders, but the difference is too large to keep them"
  assert_snapshot_bytes "${before}"
}

@test "Snapshot update with different values in one test" {
  snapshot_sandbox
  BATS_HELPERS_SNAPSHOT_UPDATE=1

  assert_string_equals_snapshot "one"
  assert_string_equals_snapshot "one"

  run assert_string_equals_snapshot "two"
  assert_failure
  assert_output_contains_case "is compared with different values in one test. Pass a name to each assertion."
  assert_snapshot_bytes "one"

  assert_string_equals_snapshot "two" "second"
  assert_snapshot_bytes "two" "${snapshot_dir}/${BATS_TEST_NAME}.second.snap"
}

@test "Snapshot names" {
  snapshot_sandbox

  local name
  for name in "a/b" "../up" "a b" $'a\nb'; do
    run assert_string_equals_snapshot "value" "${name}"
    assert_failure
    assert_output_contains_case "may hold only letters, digits, '_', '.' and '-'."
  done

  BATS_TEST_NAME="" run assert_string_equals_snapshot "value"
  assert_failure
  assert_output_contains_case "can only be compared within one."
}

@test "Snapshot that cannot be read or written" {
  snapshot_sandbox

  mkdir "${snapshot_file}"
  run assert_string_equals_snapshot "value"
  assert_failure
  assert_output_contains_case "Unable to read the snapshot"
  rmdir "${snapshot_file}"

  printf 'a\0b' >"${snapshot_file}"
  run assert_string_equals_snapshot "value"
  assert_failure
  assert_output_contains_case "is not a text file."

  rm -r "${snapshot_dir}"
  touch "${snapshot_dir}"
  BATS_HELPERS_SNAPSHOT_UPDATE=1
  run assert_string_equals_snapshot "value"
  assert_failure
  assert_output_contains_case "Unable to write the snapshot"
}

@test "Snapshot update through a symlink" {
  snapshot_sandbox
  BATS_HELPERS_SNAPSHOT_UPDATE=1
  local outside="${BATS_TEST_TMPDIR}/outside"
  mkdir "${outside}"

  # Creating a link is not permitted on every Windows machine.
  # LCOV_EXCL_START
  ln -s "${outside}/file" "${snapshot_file}" || skip "Symlinks are not available."
  # LCOV_EXCL_STOP

  run assert_string_equals_snapshot "value"
  assert_failure
  assert_file_not_exists "${outside}/file"

  echo "old" >"${outside}/file"
  run assert_string_equals_snapshot "value"
  assert_failure
  assert_output_contains_case "leads through the symlink"
  assert_file_contains_case "${outside}/file" "old"

  rm -r "${snapshot_dir}"
  ln -s "${outside}" "${snapshot_dir}"
  run assert_string_equals_snapshot "value"
  assert_failure
  assert_output_contains_case "leads through the symlink"

  rm "${snapshot_dir}"
  ln -s "${outside}/record" "${BATS_TEST_TMPDIR}/bats-helpers-snapshots"
  run assert_string_equals_snapshot "value"
  assert_failure
  assert_output_contains_case "is a symlink or belongs to another user."
  assert_file_not_exists "${outside}/record"
  assert_file_not_exists "${snapshot_file}"
}

@test "Snapshot files of a real test file" {
  local suite="${BATS_TEST_TMPDIR}/suite"
  local dir="${suite}/__snapshots__/snapshot.bats"
  mkdir "${suite}"
  cp "${BATS_TEST_DIRNAME}/fixtures/snapshot.bats" "${suite}/snapshot.bats"
  export SNAPSHOT_FIXTURE_LIBRARY="${BATS_TEST_DIRNAME}/.."

  run "${BATS_ROOT}/bin/bats" --tap "${suite}/snapshot.bats"
  assert_failure
  assert_output_contains_case "Snapshot does not exist"
  assert_dir_not_exists "${suite}/__snapshots__"

  BATS_HELPERS_SNAPSHOT_UPDATE=1 run "${BATS_ROOT}/bin/bats" --tap "${suite}/snapshot.bats"
  assert_success
  assert_snapshot_bytes "Usage: tool" "${dir}/test_prints_usage-3a_-2d-2dhelp.snap"
  # shellcheck disable=SC2016
  assert_snapshot_bytes '${BATS_TEST_TMPDIR}/file' "${dir}/test_prints_usage-3a_-2d-2dhelp.path.snap"

  run find "${dir}" -name 'snapshot_parameterised-20a-2fb*.snap'
  assert_line_count 1

  run "${BATS_ROOT}/bin/bats" --tap "${suite}/snapshot.bats"
  assert_success
}

@test "assert_string_equals_snapshot keeps each conditional on 1 trace line" {
  snapshot_sandbox
  local trace="${BATS_TEST_TMPDIR}/trace.log"
  printf 'one\ntook %%d' >"${snapshot_file}"

  trace_run "${trace}" assert_string_equals_snapshot $'one\ntook 1'

  assert_trace_single_line "${trace}" '+ assert_string_equals_snapshot '
}
