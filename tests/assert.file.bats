#!/usr/bin/env bats
#
# Tests for file and directory assertions.
#
# shellcheck disable=SC2129,SC2030,SC2031,SC2034,SC2016,SC2329

load _test_helper

@test "assert_file_exists" {
  assert_file_exists "${BATS_TEST_FILENAME}"

  file_mktouch "${BATS_TEST_TMPDIR}/file1.txt"
  file_mktouch "${BATS_TEST_TMPDIR}/file2.txt"
  file_mktouch "${BATS_TEST_TMPDIR}/file3.md"
  file_mktouch "${BATS_TEST_TMPDIR}/a.b.c.d.doc"

  assert_file_exists "${BATS_TEST_TMPDIR}/file1.txt"
  assert_file_exists "${BATS_TEST_TMPDIR}/file2.txt"
  assert_file_exists "${BATS_TEST_TMPDIR}/file3.md"

  assert_file_exists "${BATS_TEST_TMPDIR}/file*"
  assert_file_exists "${BATS_TEST_TMPDIR}/*.txt"
  assert_file_exists "${BATS_TEST_TMPDIR}/*.doc"

  run assert_file_exists "some_file.txt"
  assert_failure

  run assert_file_exists "${BATS_TEST_TMPDIR}/*.rtf"
  assert_failure

  run assert_file_exists "${BATS_TEST_TMPDIR}/other*"
  assert_failure

  # The glob expansion is unquoted, so a literal path has to be tried first.
  file_mktouch "${BATS_TEST_TMPDIR}/some file.txt"
  assert_file_exists "${BATS_TEST_TMPDIR}/some file.txt"

  run assert_file_not_exists "${BATS_TEST_TMPDIR}/some file.txt"
  assert_failure
}

@test "assert_file_not_exists" {
  assert_file_not_exists "some_file.txt"

  file_mktouch "${BATS_TEST_TMPDIR}/file1.txt"
  file_mktouch "${BATS_TEST_TMPDIR}/file2.txt"
  file_mktouch "${BATS_TEST_TMPDIR}/file3.md"

  assert_file_not_exists "${BATS_TEST_TMPDIR}/otherfile1.txt"
  assert_file_not_exists "${BATS_TEST_TMPDIR}/otherfile*"
  assert_file_not_exists "${BATS_TEST_TMPDIR}/*.rtf"

  run assert_file_not_exists "${BATS_TEST_FILENAME}"
  assert_failure

  run assert_file_not_exists "${BATS_TEST_TMPDIR}/file1.txt"
  assert_failure

  run assert_file_not_exists "${BATS_TEST_TMPDIR}/file*"
  assert_failure

  run assert_file_not_exists "${BATS_TEST_TMPDIR}/*.txt"
  assert_failure
}

@test "assert_file_exists reports a failure once" {
  run assert_file_exists "${BATS_TEST_TMPDIR}/missing.txt"
  assert_failure

  banner_count="$(echo "${output}" | grep -c "BEGIN ERROR MESSAGE" || true)"
  assert_equal "1" "${banner_count}"
}

@test "assert_file_not_exists reports a failure once for a glob" {
  file_mktouch "${BATS_TEST_TMPDIR}/file1.txt"
  file_mktouch "${BATS_TEST_TMPDIR}/file2.txt"
  file_mktouch "${BATS_TEST_TMPDIR}/file3.txt"

  run assert_file_not_exists "${BATS_TEST_TMPDIR}/*.txt"
  assert_failure

  banner_count="$(echo "${output}" | grep -c "BEGIN ERROR MESSAGE" || true)"
  assert_equal "1" "${banner_count}"
}

@test "assert_dir_exists" {
  assert_dir_exists "${BATS_TEST_DIRNAME}"

  run assert_dir_exists "some dir"
  assert_failure
}

@test "assert_dir_exists defaults to the current directory" {
  assert_dir_exists
}

@test "assert_dir_not_exists" {
  assert_dir_not_exists "some dir"

  run assert_dir_not_exists "${BATS_TEST_DIRNAME}"
  assert_failure
}

@test "assert_symlink_exists" {
  fixture_prepare_dir "${BATS_TEST_TMPDIR}/fixture_symlink"

  echo "some existing text" >"${BATS_TEST_TMPDIR}/fixture_symlink/src.txt"
  ln -s "${BATS_TEST_TMPDIR}/fixture_symlink/src.txt" "${BATS_TEST_TMPDIR}/fixture_symlink/dst.txt"
  assert_symlink_exists "${BATS_TEST_TMPDIR}/fixture_symlink/dst.txt"

  run assert_symlink_exists "${BATS_TEST_TMPDIR}/fixture_symlink/not-existing.txt"
  assert_failure

  mkdir "${BATS_TEST_TMPDIR}/fixture_symlink/symlink_src"
  ln -s "${BATS_TEST_TMPDIR}/fixture_symlink/symlink_src" "${BATS_TEST_TMPDIR}/fixture_symlink/symlink_dst"
  assert_symlink_exists "${BATS_TEST_TMPDIR}/fixture_symlink/symlink_dst"
  run assert_symlink_exists "${BATS_TEST_TMPDIR}/fixture_symlink/symlink_dst_not_exisitng"
  assert_failure
}

@test "assert_symlink_not_exists" {
  fixture_prepare_dir "${BATS_TEST_TMPDIR}/fixture_symlink"

  echo "some existing text" >"${BATS_TEST_TMPDIR}/fixture_symlink/src.txt"
  ln -s "${BATS_TEST_TMPDIR}/fixture_symlink/src.txt" "${BATS_TEST_TMPDIR}/fixture_symlink/dst.txt"

  assert_symlink_not_exists "${BATS_TEST_TMPDIR}/fixture_symlink/src.txt"
  assert_symlink_not_exists "${BATS_TEST_TMPDIR}/fixture_symlink/other_dst.txt"
  assert_symlink_not_exists "${BATS_TEST_TMPDIR}/fixture_symlink/some_dir"

  run assert_symlink_not_exists "${BATS_TEST_TMPDIR}/fixture_symlink/dst.txt"
  assert_failure
}

@test "assert_file_mode" {
  case "$(uname)" in
    MINGW* | MSYS* | CYGWIN*) skip "POSIX file modes are not representable on this filesystem." ;;
  esac

  local file="${BATS_TEST_TMPDIR}/1.txt"
  local mode
  echo "some existing text" >"${file}"

  for mode in 0 600 644 664 666 755 775 777 4755; do
    chmod "${mode}" "${file}"
    assert_file_mode "${file}" "$(printf '%03d' "${mode}")"
  done

  mkdir "${BATS_TEST_TMPDIR}/sticky"
  # The last mode lets BATS remove the directory.
  for mode in 1000 1007 1777; do
    chmod "${mode}" "${BATS_TEST_TMPDIR}/sticky"
    assert_file_mode "${BATS_TEST_TMPDIR}/sticky" "${mode}"
  done

  run assert_file_mode "${BATS_TEST_TMPDIR}/non_existing.txt" "644"
  assert_failure
  assert_output_contains "-- File does not exist --"
}

@test "assert_file_mode reports the exact mode of a file that has another one" {
  case "$(uname)" in
    MINGW* | MSYS* | CYGWIN*) skip "POSIX file modes are not representable on this filesystem." ;;
  esac

  local file="${BATS_TEST_TMPDIR}/1.txt"
  local pair
  echo "some existing text" >"${file}"

  for pair in "666 644" "664 644" "775 755" "777 755" "4755 755" "755 4755"; do
    chmod "${pair% *}" "${file}"
    run assert_file_mode "${file}" "${pair#* }"
    assert_failure
    assert_output_contains "-- File does not have the expected permissions --"
    assert_output_contains "expected : ${pair#* }"
    assert_output_contains "actual   : ${pair% *}"
  done
}

@test "assert_file_mode reads the same mode with every 'stat' dialect" {
  local file="${BATS_TEST_TMPDIR}/file.txt"
  local row gnu_mode bsd_mode expected
  echo "text" >"${file}"

  for row in "0 0000 000" "7 0007 007" "644 0644 644" "666 0666 666" "1007 1007 1007" "1777 1777 1777" "2755 2755 2755" "4755 4755 4755"; do
    read -r gnu_mode bsd_mode expected <<<"${row}"

    # GNU 'stat' prints no leading zeros.
    stat() {
      [ "${1} ${2}" = "-c %a" ] || return 1
      echo "${gnu_mode}"
    }
    assert_file_mode "${file}" "${expected}"

    # BSD 'stat' prints 4 digits with this format.
    stat() {
      [ "${1} ${2}" = "-f %Mp%03Lp" ] || return 1
      echo "${bsd_mode}"
    }
    assert_file_mode "${file}" "${expected}"
  done
}

@test "assert_file_executable" {
  local file="${BATS_TEST_TMPDIR}/script.sh"
  local plain="${BATS_TEST_TMPDIR}/plain.txt"

  # Windows derives the executable bit from the shebang.
  printf '#!/bin/sh\n' >"${file}"
  chmod 755 "${file}"
  echo "text" >"${plain}"

  assert_file_executable "${file}"

  run assert_file_executable "${plain}"
  assert_failure
  assert_output_contains "-- File is not executable --"
  assert_output_contains 'file     : ${BATS_TEST_TMPDIR}/plain.txt'
  assert_output_contains "expected : executable"
  assert_output_contains "actual   : not executable"
  assert_output_matches 'mode     : [0-7]{3}'

  run assert_file_executable "${BATS_TEST_TMPDIR}/missing.sh"
  assert_failure
  assert_output_contains "-- File does not exist --"

  run assert_file_executable "${BATS_TEST_TMPDIR}"
  assert_failure
  assert_output_contains "-- File is not a regular file --"
}

@test "assert_file_not_executable" {
  local file="${BATS_TEST_TMPDIR}/script.sh"
  local plain="${BATS_TEST_TMPDIR}/plain.txt"

  printf '#!/bin/sh\n' >"${file}"
  chmod 755 "${file}"
  echo "text" >"${plain}"

  assert_file_not_executable "${plain}"

  run assert_file_not_executable "${file}"
  assert_failure
  assert_output_contains "-- File is executable, but should not be --"
  assert_output_contains "expected : not executable"
  assert_output_contains "actual   : executable"
  assert_output_contains "mode     : 755"

  run assert_file_not_executable "${BATS_TEST_TMPDIR}/missing.sh"
  assert_failure
  assert_output_contains "-- File does not exist --"

  run assert_file_not_executable "${BATS_TEST_TMPDIR}"
  assert_failure
  assert_output_contains "-- File is not a regular file --"
}

@test "assert_file_empty" {
  : >"${BATS_TEST_TMPDIR}/empty file.txt"
  printf 'text' >"${BATS_TEST_TMPDIR}/full.txt"

  assert_file_empty "${BATS_TEST_TMPDIR}/empty file.txt"

  run assert_file_empty "${BATS_TEST_TMPDIR}/full.txt"
  assert_failure
  assert_output_contains "-- File is not empty --"
  assert_output_contains "expected : 0 bytes"
  assert_output_contains "actual   : 4 bytes"

  run assert_file_empty "${BATS_TEST_TMPDIR}/missing.txt"
  assert_failure
  assert_output_contains "-- File does not exist --"

  run assert_file_empty "${BATS_TEST_TMPDIR}"
  assert_failure
  assert_output_contains "-- File is not a regular file --"
}

@test "assert_file_not_empty" {
  : >"${BATS_TEST_TMPDIR}/empty.txt"
  printf 'text' >"${BATS_TEST_TMPDIR}/full.txt"

  assert_file_not_empty "${BATS_TEST_TMPDIR}/full.txt"

  run assert_file_not_empty "${BATS_TEST_TMPDIR}/empty.txt"
  assert_failure
  assert_output_contains "-- File is empty, but should not be --"
  assert_output_contains "expected : more than 0 bytes"
  assert_output_contains "actual   : 0 bytes"

  run assert_file_not_empty "${BATS_TEST_TMPDIR}/missing.txt"
  assert_failure
  assert_output_contains "-- File does not exist --"

  run assert_file_not_empty "${BATS_TEST_TMPDIR}"
  assert_failure
  assert_output_contains "-- File is not a regular file --"
}

@test "assert_file_size" {
  printf '12345678' >"${BATS_TEST_TMPDIR}/file.txt"

  assert_file_size "${BATS_TEST_TMPDIR}/file.txt" 8
  assert_file_size "${BATS_TEST_TMPDIR}/file.txt" 08

  # A size above 64 bits does not wrap to the size of the file.
  run assert_file_size "${BATS_TEST_TMPDIR}/file.txt" 18446744073709551624
  assert_failure
  assert_output_contains "expected : 18446744073709551624"

  run assert_file_size "${BATS_TEST_TMPDIR}/file.txt" 9
  assert_failure
  assert_output_contains "-- File does not have the expected size in bytes --"
  assert_output_contains "expected : 9"
  assert_output_contains "actual   : 8"

  run assert_file_size "${BATS_TEST_TMPDIR}/missing.txt" 8
  assert_failure
  assert_output_contains "-- File does not exist --"

  run assert_file_size "${BATS_TEST_TMPDIR}" 8
  assert_failure
  assert_output_contains "-- File is not a regular file --"

  run assert_file_size "${BATS_TEST_TMPDIR}/file.txt" "8K"
  assert_failure
  assert_output_contains "File size '8K' is not a whole number of bytes."

  run assert_file_size "${BATS_TEST_TMPDIR}/file.txt"
  assert_failure
  assert_output_contains "A file and a size are required."
}

@test "assert_file_not_size" {
  printf '12345678' >"${BATS_TEST_TMPDIR}/file.txt"

  assert_file_not_size "${BATS_TEST_TMPDIR}/file.txt" 9

  run assert_file_not_size "${BATS_TEST_TMPDIR}/file.txt" 8
  assert_failure
  assert_output_contains "-- File has the size in bytes, but should not --"
  assert_output_contains "expected : not 8"
  assert_output_contains "actual   : 8"

  run assert_file_not_size "${BATS_TEST_TMPDIR}/missing.txt" 8
  assert_failure
  assert_output_contains "-- File does not exist --"

  run assert_file_not_size "${BATS_TEST_TMPDIR}/file.txt" ""
  assert_failure
  assert_output_contains "File size '' is not a whole number of bytes."
}

@test "assert_file_owner" {
  local user
  user="$(id -un)"
  echo "text" >"${BATS_TEST_TMPDIR}/file.txt"

  assert_file_owner "${BATS_TEST_TMPDIR}/file.txt" "${user}"
  assert_file_owner "${BATS_TEST_TMPDIR}/file.txt" "$(id -u)"
  assert_file_owner "${BATS_TEST_TMPDIR}/file.txt" "00$(id -u)"
  assert_file_owner "${BATS_TEST_TMPDIR}" "${user}"

  run assert_file_owner "${BATS_TEST_TMPDIR}/file.txt" "no-such-user"
  assert_failure
  assert_output_contains "-- File does not have the expected owner --"
  assert_output_contains "expected : no-such-user"
  assert_output_contains "actual   : ${user}"

  run assert_file_owner "${BATS_TEST_TMPDIR}/file.txt" 99999
  assert_failure
  assert_output_contains "expected : 99999"
  assert_output_contains "actual   : $(id -u)"

  run assert_file_owner "${BATS_TEST_TMPDIR}/missing.txt" "${user}"
  assert_failure
  assert_output_contains "-- File does not exist --"

  run assert_file_owner "${BATS_TEST_TMPDIR}/file.txt" ""
  assert_failure
  assert_output_contains "A file and an owner are required."
}

@test "assert_file_not_owner" {
  local user
  user="$(id -un)"
  echo "text" >"${BATS_TEST_TMPDIR}/file.txt"

  assert_file_not_owner "${BATS_TEST_TMPDIR}/file.txt" "no-such-user"
  assert_file_not_owner "${BATS_TEST_TMPDIR}/file.txt" 99999

  run assert_file_not_owner "${BATS_TEST_TMPDIR}/file.txt" "${user}"
  assert_failure
  assert_output_contains "-- File has the owner, but should not --"
  assert_output_contains "expected : not ${user}"
  assert_output_contains "actual   : ${user}"

  run assert_file_not_owner "${BATS_TEST_TMPDIR}/missing.txt" "no-such-user"
  assert_failure
  assert_output_contains "-- File does not exist --"

  run assert_file_not_owner "${BATS_TEST_TMPDIR}/file.txt"
  assert_failure
  assert_output_contains "A file and an owner are required."
}

@test "File attribute assertions follow symlinks" {
  printf '#!/bin/sh\n' >"${BATS_TEST_TMPDIR}/script.sh"
  chmod 755 "${BATS_TEST_TMPDIR}/script.sh"
  ln -s "script.sh" "${BATS_TEST_TMPDIR}/link"

  assert_file_executable "${BATS_TEST_TMPDIR}/link"
  assert_file_not_empty "${BATS_TEST_TMPDIR}/link"
  assert_file_size "${BATS_TEST_TMPDIR}/link" 10
  assert_file_owner "${BATS_TEST_TMPDIR}/link" "$(id -u)"

  rm "${BATS_TEST_TMPDIR}/script.sh"
  run assert_file_not_size "${BATS_TEST_TMPDIR}/link" 1
  assert_failure
  assert_output_contains "-- File does not exist --"
}

@test "File attributes are read with the dialect 'stat' supports" {
  echo "text" >"${BATS_TEST_TMPDIR}/file.txt"

  # GNU 'stat' on macOS.
  uname() { echo "Darwin"; }
  stat() {
    [ "${1}" = "-c" ] || return 1
    echo "gnu ${2}"
  }
  assert_equal "gnu %s" "$(_file_stat '%s' '%z' -L -- "${BATS_TEST_TMPDIR}/file.txt")"

  # BSD 'stat' on another platform.
  uname() { echo "Linux"; }
  stat() {
    [ "${1}" = "-f" ] || return 1
    echo "bsd ${2}"
  }
  assert_equal "bsd %z" "$(_file_stat '%s' '%z' -L -- "${BATS_TEST_TMPDIR}/file.txt")"
}

@test "File attributes that cannot be read fail both forms" {
  echo "text" >"${BATS_TEST_TMPDIR}/file.txt"

  stat() { return 1; }

  local assertion
  for assertion in assert_file_size assert_file_not_size assert_file_owner assert_file_not_owner assert_file_mode; do
    run "${assertion}" "${BATS_TEST_TMPDIR}/file.txt" 644
    assert_failure
    assert_output_contains "Unable to read the attributes of file '\${BATS_TEST_TMPDIR}/file.txt'."
  done

  for assertion in assert_file_empty assert_file_not_empty; do
    run "${assertion}" "${BATS_TEST_TMPDIR}/file.txt"
    assert_failure
    assert_output_contains "Unable to read the attributes of file"
  done
}

@test "assert_symlink_target" {
  local dir="${BATS_TEST_TMPDIR}/links"
  mkdir "${dir}"
  echo "text" >"${dir}/file.txt"
  ln -s "file.txt" "${dir}/relative"
  ln -s "${dir}/file.txt" "${dir}/absolute"

  assert_symlink_target "${dir}/relative" "file.txt"
  assert_symlink_target "${dir}/absolute" "${dir}/file.txt"

  run assert_symlink_target "${dir}/relative" "${dir}/file.txt"
  assert_failure
  assert_output_contains "-- Symlink does not have the expected target --"
  assert_output_contains 'file     : ${BATS_TEST_TMPDIR}/links/relative'
  assert_output_contains 'expected : ${BATS_TEST_TMPDIR}/links/file.txt'
  assert_output_contains "actual   : file.txt"

  run assert_symlink_target "${dir}/absolute" "file.txt"
  assert_failure

  # The target does not have to exist.
  rm "${dir}/file.txt"
  assert_symlink_target "${dir}/relative" "file.txt"

  run assert_symlink_target "${dir}/missing" "file.txt"
  assert_failure
  assert_output_contains "-- Symlink does not exist --"

  echo "text" >"${dir}/regular"
  run assert_symlink_target "${dir}/regular" "file.txt"
  assert_failure
  assert_output_contains "-- Regular file exists, but should be a symlink --"

  run assert_symlink_target "${dir}/relative"
  assert_failure
  assert_output_contains "A symlink and a target are required."
}

@test "assert_symlink_target compares the whole target" {
  # A fake covers the platforms that cannot create such a link.
  echo "text" >"${BATS_TEST_TMPDIR}/file.txt"
  ln -s "file.txt" "${BATS_TEST_TMPDIR}/link"
  readlink() { printf 'file.txt\n\n'; }

  assert_symlink_target "${BATS_TEST_TMPDIR}/link" $'file.txt\n'
  assert_symlink_not_target "${BATS_TEST_TMPDIR}/link" "file.txt"
}

@test "assert_symlink_target with a link named as an option" {
  cd "${BATS_TEST_TMPDIR}"
  echo "text" >"file.txt"
  ln -s "file.txt" "./--help"

  assert_symlink_target "--help" "file.txt"

  run assert_symlink_not_target "--help" "file.txt"
  assert_failure
}

@test "A symlink target that cannot be read fails both forms" {
  echo "text" >"${BATS_TEST_TMPDIR}/file.txt"
  ln -s "file.txt" "${BATS_TEST_TMPDIR}/link"
  readlink() { return 1; }

  run assert_symlink_target "${BATS_TEST_TMPDIR}/link" "file.txt"
  assert_failure
  assert_output_contains "Unable to read the target of symlink '\${BATS_TEST_TMPDIR}/link'."

  run assert_symlink_not_target "${BATS_TEST_TMPDIR}/link" "other.txt"
  assert_failure
  assert_output_contains "Unable to read the target of symlink"
}

@test "_file_strip_zeros" {
  assert_equal "0" "$(_file_strip_zeros 0)"
  assert_equal "0" "$(_file_strip_zeros 000)"
  assert_equal "8" "$(_file_strip_zeros 08)"
  assert_equal "100" "$(_file_strip_zeros 00100)"
}

@test "assert_symlink_not_target" {
  local dir="${BATS_TEST_TMPDIR}/links"
  mkdir "${dir}"
  echo "text" >"${dir}/file.txt"
  ln -s "file.txt" "${dir}/relative"

  assert_symlink_not_target "${dir}/relative" "other.txt"
  assert_symlink_not_target "${dir}/relative" "${dir}/file.txt"

  # The target does not have to exist.
  rm "${dir}/file.txt"
  assert_symlink_not_target "${dir}/relative" "other.txt"

  run assert_symlink_not_target "${dir}/relative" "file.txt"
  assert_failure
  assert_output_contains "-- Symlink has the target, but should not --"
  assert_output_contains "expected : not file.txt"
  assert_output_contains "actual   : file.txt"

  run assert_symlink_not_target "${dir}/missing" "file.txt"
  assert_failure
  assert_output_contains "-- Symlink does not exist --"

  echo "text" >"${dir}/regular"
  run assert_symlink_not_target "${dir}/regular" "file.txt"
  assert_failure
  assert_output_contains "-- Regular file exists, but should be a symlink --"

  run assert_symlink_not_target "${dir}/relative" ""
  assert_failure
  assert_output_contains "A symlink and a target are required."
}

@test "assert_file_contains" {
  fixture_prepare_dir "${BATS_TEST_TMPDIR}/fixture_file_assert"
  echo "some existing text" >>"${BATS_TEST_TMPDIR}/fixture_file_assert/1.txt"
  echo "other existing text" >>"${BATS_TEST_TMPDIR}/fixture_file_assert/1.txt"
  echo "one more line of existing text" >>"${BATS_TEST_TMPDIR}/fixture_file_assert/1.txt"

  assert_file_contains "${BATS_TEST_TMPDIR}/fixture_file_assert/1.txt" "some existing text"
  assert_file_contains "${BATS_TEST_TMPDIR}/fixture_file_assert/1.txt" "some EXISTING text"

  printf 'first line\r\nsecond line\r\n' >"${BATS_TEST_TMPDIR}/fixture_file_assert/crlf.txt"
  assert_file_contains "${BATS_TEST_TMPDIR}/fixture_file_assert/crlf.txt" $'first line\nsecond line'
  assert_file_contains "${BATS_TEST_TMPDIR}/fixture_file_assert/crlf.txt" $'\r\n'

  run assert_file_contains "${BATS_TEST_TMPDIR}/fixture_file_assert/1.txt" $'\r'
  assert_failure

  run assert_file_contains "${BATS_TEST_TMPDIR}/fixture_file_assert/non_existing.txt" "some existing text"
  assert_failure
  assert_output_contains "does not exist"
  assert_output_not_contains "does not contain"

  run assert_file_contains "${BATS_TEST_TMPDIR}/fixture_file_assert/1.txt" "other non-existing text"
  assert_failure

  run assert_file_contains "${BATS_TEST_TMPDIR}/fixture_file_assert/1.txt"
  assert_failure
  assert_output_contains "A file and a string are required."

  # Only a regular file has contents to read.
  run assert_file_contains "${BATS_TEST_TMPDIR}/fixture_file_assert" "some existing text"
  assert_failure
  assert_output_contains "is not a regular file"

  run assert_file_contains "${BATS_TEST_TMPDIR}/fixture_file_assert/*.txt" "some existing text"
  assert_failure
  assert_output_contains "is not a regular file"
}

@test "assert_file_contains_case" {
  fixture_prepare_dir "${BATS_TEST_TMPDIR}/fixture_file_assert"
  echo "some existing text" >>"${BATS_TEST_TMPDIR}/fixture_file_assert/1.txt"

  assert_file_contains_case "${BATS_TEST_TMPDIR}/fixture_file_assert/1.txt" "some existing text"

  run assert_file_contains_case "${BATS_TEST_TMPDIR}/fixture_file_assert/1.txt" "some EXISTING text"
  assert_failure

  run assert_file_contains_case "${BATS_TEST_TMPDIR}/fixture_file_assert/non_existing.txt" "some existing text"
  assert_failure
  assert_output_contains "does not exist"
}

@test "assert_file_not_contains" {
  fixture_prepare_dir "${BATS_TEST_TMPDIR}/fixture_file_assert"
  echo "some existing text" >>"${BATS_TEST_TMPDIR}/fixture_file_assert/1.txt"
  echo "other existing text" >>"${BATS_TEST_TMPDIR}/fixture_file_assert/1.txt"
  echo "one more line of existing text" >>"${BATS_TEST_TMPDIR}/fixture_file_assert/1.txt"

  assert_file_not_contains "${BATS_TEST_TMPDIR}/fixture_file_assert/1.txt" "other non-existing text"
  assert_file_not_contains "${BATS_TEST_TMPDIR}/fixture_file_assert/1.txt" $'\r'

  run assert_file_not_contains "${BATS_TEST_TMPDIR}/fixture_file_assert/1.txt" "some existing text"
  assert_failure

  run assert_file_not_contains "${BATS_TEST_TMPDIR}/fixture_file_assert/1.txt" "some EXISTING text"
  assert_failure

  printf 'first line\r\nsecond line\r\n' >"${BATS_TEST_TMPDIR}/fixture_file_assert/crlf.txt"
  run assert_file_not_contains "${BATS_TEST_TMPDIR}/fixture_file_assert/crlf.txt" $'first line\nsecond line'
  assert_failure

  run assert_file_not_contains "${BATS_TEST_TMPDIR}/fixture_file_assert/non_existing.txt" "some existing text"
  assert_failure
  assert_output_contains "-- File does not exist --"
}

@test "assert_file_not_contains_case" {
  fixture_prepare_dir "${BATS_TEST_TMPDIR}/fixture_file_assert"
  echo "some existing text" >>"${BATS_TEST_TMPDIR}/fixture_file_assert/1.txt"

  assert_file_not_contains_case "${BATS_TEST_TMPDIR}/fixture_file_assert/1.txt" "other non-existing text"
  assert_file_not_contains_case "${BATS_TEST_TMPDIR}/fixture_file_assert/1.txt" "some EXISTING text"

  run assert_file_not_contains_case "${BATS_TEST_TMPDIR}/fixture_file_assert/non_existing.txt" "some existing text"
  assert_failure
  assert_output_contains "-- File does not exist --"

  run assert_file_not_contains_case "${BATS_TEST_TMPDIR}/fixture_file_assert/1.txt" "some existing text"
  assert_failure
}

@test "assert_file_matches" {
  fixture_prepare_dir "${BATS_TEST_TMPDIR}/fixture_file_assert"
  echo "Deleted 12 files in 0.5s" >>"${BATS_TEST_TMPDIR}/fixture_file_assert/1.txt"

  assert_file_matches "${BATS_TEST_TMPDIR}/fixture_file_assert/1.txt" 'Deleted [0-9]+ files'
  assert_file_matches "${BATS_TEST_TMPDIR}/fixture_file_assert/1.txt" 'DELETED [0-9]+ files'

  run assert_file_matches "${BATS_TEST_TMPDIR}/fixture_file_assert/non_existing.txt" 'Deleted [0-9]+ files'
  assert_failure
  assert_output_contains "does not exist"

  run assert_file_matches "${BATS_TEST_TMPDIR}/fixture_file_assert/1.txt" 'Removed [0-9]+ files'
  assert_failure
}

@test "assert_file_matches_case" {
  fixture_prepare_dir "${BATS_TEST_TMPDIR}/fixture_file_assert"
  echo "Deleted 12 files in 0.5s" >>"${BATS_TEST_TMPDIR}/fixture_file_assert/1.txt"

  assert_file_matches_case "${BATS_TEST_TMPDIR}/fixture_file_assert/1.txt" 'Deleted [0-9]+ files'

  run assert_file_matches_case "${BATS_TEST_TMPDIR}/fixture_file_assert/1.txt" 'DELETED [0-9]+ files'
  assert_failure

  run assert_file_matches_case "${BATS_TEST_TMPDIR}/fixture_file_assert/non_existing.txt" 'Deleted [0-9]+ files'
  assert_failure
  assert_output_contains "does not exist"
}

@test "assert_file_not_matches" {
  fixture_prepare_dir "${BATS_TEST_TMPDIR}/fixture_file_assert"
  echo "Deleted 12 files in 0.5s" >>"${BATS_TEST_TMPDIR}/fixture_file_assert/1.txt"

  assert_file_not_matches "${BATS_TEST_TMPDIR}/fixture_file_assert/1.txt" 'Removed [0-9]+ files'

  run assert_file_not_matches "${BATS_TEST_TMPDIR}/fixture_file_assert/non_existing.txt" 'Deleted [0-9]+ files'
  assert_failure
  assert_output_contains "-- File does not exist --"

  run assert_file_not_matches "${BATS_TEST_TMPDIR}/fixture_file_assert/1.txt" 'Deleted [0-9]+ files'
  assert_failure

  run assert_file_not_matches "${BATS_TEST_TMPDIR}/fixture_file_assert/1.txt" 'DELETED [0-9]+ files'
  assert_failure
}

@test "assert_file_not_matches_case" {
  fixture_prepare_dir "${BATS_TEST_TMPDIR}/fixture_file_assert"
  echo "Deleted 12 files in 0.5s" >>"${BATS_TEST_TMPDIR}/fixture_file_assert/1.txt"

  assert_file_not_matches_case "${BATS_TEST_TMPDIR}/fixture_file_assert/1.txt" 'Removed [0-9]+ files'
  assert_file_not_matches_case "${BATS_TEST_TMPDIR}/fixture_file_assert/1.txt" 'DELETED [0-9]+ files'

  run assert_file_not_matches_case "${BATS_TEST_TMPDIR}/fixture_file_assert/non_existing.txt" 'Deleted [0-9]+ files'
  assert_failure
  assert_output_contains "-- File does not exist --"

  run assert_file_not_matches_case "${BATS_TEST_TMPDIR}/fixture_file_assert/1.txt" 'Deleted [0-9]+ files'
  assert_failure
}

@test "assert_file_matches_format" {
  fixture_prepare_dir "${BATS_TEST_TMPDIR}/fixture_file_assert"
  echo "Deleted 12 files in 0.5s" >>"${BATS_TEST_TMPDIR}/fixture_file_assert/1.txt"

  assert_file_matches_format "${BATS_TEST_TMPDIR}/fixture_file_assert/1.txt" "Deleted %d files in %fs"
  assert_file_matches_format "${BATS_TEST_TMPDIR}/fixture_file_assert/1.txt" "DELETED %d files"

  run assert_file_matches_format "${BATS_TEST_TMPDIR}/fixture_file_assert/non_existing.txt" "Deleted %d files"
  assert_failure
  assert_output_contains "does not exist"

  run assert_file_matches_format "${BATS_TEST_TMPDIR}/fixture_file_assert/1.txt" "Removed %d files"
  assert_failure
}

@test "assert_file_matches_format_case" {
  fixture_prepare_dir "${BATS_TEST_TMPDIR}/fixture_file_assert"
  echo "Deleted 12 files in 0.5s" >>"${BATS_TEST_TMPDIR}/fixture_file_assert/1.txt"

  assert_file_matches_format_case "${BATS_TEST_TMPDIR}/fixture_file_assert/1.txt" "Deleted %d files"

  run assert_file_matches_format_case "${BATS_TEST_TMPDIR}/fixture_file_assert/1.txt" "DELETED %d files"
  assert_failure

  run assert_file_matches_format_case "${BATS_TEST_TMPDIR}/fixture_file_assert/non_existing.txt" "Deleted %d files"
  assert_failure
  assert_output_contains "does not exist"
}

@test "assert_file_not_matches_format" {
  fixture_prepare_dir "${BATS_TEST_TMPDIR}/fixture_file_assert"
  echo "Deleted 12 files in 0.5s" >>"${BATS_TEST_TMPDIR}/fixture_file_assert/1.txt"

  assert_file_not_matches_format "${BATS_TEST_TMPDIR}/fixture_file_assert/1.txt" "Removed %d files"

  run assert_file_not_matches_format "${BATS_TEST_TMPDIR}/fixture_file_assert/non_existing.txt" "Deleted %d files"
  assert_failure
  assert_output_contains "-- File does not exist --"

  run assert_file_not_matches_format "${BATS_TEST_TMPDIR}/fixture_file_assert/1.txt" "Deleted %d files"
  assert_failure

  run assert_file_not_matches_format "${BATS_TEST_TMPDIR}/fixture_file_assert/1.txt" "DELETED %d files"
  assert_failure
}

@test "assert_file_not_matches_format_case" {
  fixture_prepare_dir "${BATS_TEST_TMPDIR}/fixture_file_assert"
  echo "Deleted 12 files in 0.5s" >>"${BATS_TEST_TMPDIR}/fixture_file_assert/1.txt"

  assert_file_not_matches_format_case "${BATS_TEST_TMPDIR}/fixture_file_assert/1.txt" "Removed %d files"
  assert_file_not_matches_format_case "${BATS_TEST_TMPDIR}/fixture_file_assert/1.txt" "DELETED %d files"

  run assert_file_not_matches_format_case "${BATS_TEST_TMPDIR}/fixture_file_assert/non_existing.txt" "Deleted %d files"
  assert_failure
  assert_output_contains "-- File does not exist --"

  run assert_file_not_matches_format_case "${BATS_TEST_TMPDIR}/fixture_file_assert/1.txt" "Deleted %d files"
  assert_failure
}

@test "Negated file content assertions reject a path that is not a regular file" {
  fixture_prepare_dir "${BATS_TEST_TMPDIR}/fixture_file_assert"
  echo "some existing text" >"${BATS_TEST_TMPDIR}/fixture_file_assert/1.txt"

  run assert_file_not_contains "${BATS_TEST_TMPDIR}/fixture_file_assert" "absent"
  assert_failure
  assert_output_contains "-- File is not a regular file --"

  run assert_file_not_contains "${BATS_TEST_TMPDIR}/fixture_file_assert/*.txt" "absent"
  assert_failure
  assert_output_contains "-- File is not a regular file --"

  run assert_file_not_contains "" "absent"
  assert_failure
  assert_output_contains "-- File does not exist --"
}

@test "Directory content assertions reject a path that is not a directory" {
  fixture_prepare_dir "${BATS_TEST_TMPDIR}/fixture"
  echo "some existing text" >"${BATS_TEST_TMPDIR}/fixture/1.txt"

  run assert_dir_not_contains_string "${BATS_TEST_TMPDIR}/fixture/1.txt" "absent"
  assert_failure
  assert_output_contains "-- Directory does not exist --"

  # An empty path is not read as the current directory.
  run assert_dir_not_contains_string "" "absent"
  assert_failure
  assert_output_contains "-- Directory does not exist --"

  run assert_dir_contains_string "" "existing"
  assert_failure
  assert_output_contains "-- Directory does not exist --"
}

@test "Failure report names the file and its contents" {
  fixture_prepare_dir "${BATS_TEST_TMPDIR}/fixture_file_report"
  echo "some existing text" >"${BATS_TEST_TMPDIR}/fixture_file_report/1.txt"

  run assert_file_contains "${BATS_TEST_TMPDIR}/fixture_file_report/1.txt" "absent"
  assert_failure
  assert_output_contains '-- File does not contain substring --
file       : ${BATS_TEST_TMPDIR}/fixture_file_report/1.txt
contents   : some existing text
substring  : absent
match mode : literal
case       : insensitive
--'

  run assert_file_not_contains "${BATS_TEST_TMPDIR}/fixture_file_report/1.txt" "existing"
  assert_failure
  assert_output_contains "-- File contains substring, but should not --"
}

@test "assert_dir_empty" {
  fixture_prepare_dir "${BATS_TEST_TMPDIR}/fixture/dir1"
  fixture_prepare_dir "${BATS_TEST_TMPDIR}/fixture/dir2"
  echo "some existing text" >"${BATS_TEST_TMPDIR}/fixture/dir2/1.txt"

  assert_dir_empty "${BATS_TEST_TMPDIR}/fixture/dir1"

  run assert_dir_empty "${BATS_TEST_TMPDIR}/fixture/dir2"
  assert_failure

  run assert_dir_empty "${BATS_TEST_TMPDIR}/non_existing"
  assert_failure
}

@test "assert_dir_not_empty" {
  fixture_prepare_dir "${BATS_TEST_TMPDIR}/fixture/dir1"
  fixture_prepare_dir "${BATS_TEST_TMPDIR}/fixture/dir2"
  echo "some existing text" >"${BATS_TEST_TMPDIR}/fixture/dir2/1.txt"

  assert_dir_not_empty "${BATS_TEST_TMPDIR}/fixture/dir2"

  run assert_dir_not_empty "${BATS_TEST_TMPDIR}/non_existing"
  assert_failure
  assert_output_contains "does not exist"
  assert_output_not_contains "is empty, but should not be"

  run assert_dir_not_empty "${BATS_TEST_TMPDIR}/fixture/dir1"
  assert_failure
}

@test "assert_dir_contains_string" {
  fixture_prepare_dir "${BATS_TEST_TMPDIR}/fixture"
  echo "some existing text" >"${BATS_TEST_TMPDIR}/fixture/1.txt"

  assert_dir_contains_string "${BATS_TEST_TMPDIR}/fixture" "existing"
  assert_dir_contains_string "${BATS_TEST_TMPDIR}/fixture" "EXISTING"

  run assert_dir_contains_string "${BATS_TEST_TMPDIR}/fixture" "non-existing"
  assert_failure
  assert_output_contains "-- Directory does not contain substring --"
  assert_output_contains "match mode : literal"
  assert_output_contains "case       : insensitive"

  # The string is a literal, not a regular expression.
  run assert_dir_contains_string "${BATS_TEST_TMPDIR}/fixture" "exist.*"
  assert_failure

  run assert_dir_contains_string "${BATS_TEST_TMPDIR}/non_existing"
  assert_failure

  rm "${BATS_TEST_TMPDIR}/fixture/1.txt"

  mkdir -p "${BATS_TEST_TMPDIR}/fixture/scripts/vendor"
  echo "some existing text" >"${BATS_TEST_TMPDIR}/fixture/scripts/vendor/2.txt"
  run assert_dir_contains_string "${BATS_TEST_TMPDIR}/fixture" "existing"
  assert_failure

  mkdir -p "${BATS_TEST_TMPDIR}/fixture/scripts/vendor2"
  echo "some existing text" >"${BATS_TEST_TMPDIR}/fixture/scripts/vendor2/2.txt"
  mkdir -p "${BATS_TEST_TMPDIR}/fixture/scripts/vendor three"
  echo "some existing text" >"${BATS_TEST_TMPDIR}/fixture/scripts/vendor three/2.txt"
  declare -a BATS_HELPERS_ASSERT_DIR_EXCLUDE=(vendor2 "vendor three")
  run assert_dir_contains_string "${BATS_TEST_TMPDIR}/fixture" "existing"
  assert_failure
}

@test "assert_dir_not_contains_string" {
  fixture_prepare_dir "${BATS_TEST_TMPDIR}/fixture"
  echo "some existing text" >"${BATS_TEST_TMPDIR}/fixture/1.txt"
  echo "some other text" >"${BATS_TEST_TMPDIR}/fixture/2.txt"
  echo "some existing text" >"${BATS_TEST_TMPDIR}/fixture/3.txt"

  assert_dir_not_contains_string "${BATS_TEST_TMPDIR}/fixture" "non-existing"

  # The string is a literal, not a regular expression.
  assert_dir_not_contains_string "${BATS_TEST_TMPDIR}/fixture" "exist.*"

  run assert_dir_not_contains_string "${BATS_TEST_TMPDIR}/fixture" "existing"
  assert_failure
  assert_output_contains "-- Directory contains substring, but should not --"
  assert_output_contains "fixture/1.txt"
  assert_output_contains "fixture/3.txt"
  assert_output_not_contains "fixture/2.txt"

  run assert_dir_not_contains_string "${BATS_TEST_TMPDIR}/fixture" "EXISTING"
  assert_failure
  assert_output_contains "it does not match with the '_case' suffix"

  run assert_dir_not_contains_string "${BATS_TEST_TMPDIR}/non_existing" "existing"
  assert_failure
  assert_output_contains "-- Directory does not exist --"

  rm "${BATS_TEST_TMPDIR}/fixture/1.txt"
  rm "${BATS_TEST_TMPDIR}/fixture/2.txt"
  rm "${BATS_TEST_TMPDIR}/fixture/3.txt"

  mkdir -p "${BATS_TEST_TMPDIR}/fixture/scripts/vendor"
  echo "some existing text" >"${BATS_TEST_TMPDIR}/fixture/scripts/vendor/2.txt"
  assert_dir_not_contains_string "${BATS_TEST_TMPDIR}/fixture" "existing"

  mkdir -p "${BATS_TEST_TMPDIR}/fixture/scripts/vendor2"
  echo "some existing text" >"${BATS_TEST_TMPDIR}/fixture/scripts/vendor2/2.txt"
  mkdir -p "${BATS_TEST_TMPDIR}/fixture/scripts/vendor three"
  echo "some existing text" >"${BATS_TEST_TMPDIR}/fixture/scripts/vendor three/2.txt"
  declare -a BATS_HELPERS_ASSERT_DIR_EXCLUDE=(vendor2 "vendor three")
  assert_dir_not_contains_string "${BATS_TEST_TMPDIR}/fixture" "existing"
}

@test "assert_dir_contains_string_case" {
  fixture_prepare_dir "${BATS_TEST_TMPDIR}/fixture"
  echo "some existing text" >"${BATS_TEST_TMPDIR}/fixture/1.txt"

  assert_dir_contains_string_case "${BATS_TEST_TMPDIR}/fixture" "existing"

  run assert_dir_contains_string_case "${BATS_TEST_TMPDIR}/fixture" "EXISTING"
  assert_failure
  assert_output_contains "case       : sensitive"
  assert_output_contains "note       : it matches without the '_case' suffix"

  run assert_dir_contains_string_case "${BATS_TEST_TMPDIR}/non_existing" "existing"
  assert_failure
  assert_output_contains "does not exist"
}

@test "assert_dir_not_contains_string_case" {
  fixture_prepare_dir "${BATS_TEST_TMPDIR}/fixture"
  echo "some existing text" >"${BATS_TEST_TMPDIR}/fixture/1.txt"

  assert_dir_not_contains_string_case "${BATS_TEST_TMPDIR}/fixture" "EXISTING"

  run assert_dir_not_contains_string_case "${BATS_TEST_TMPDIR}/non_existing" "existing"
  assert_failure
  assert_output_contains "-- Directory does not exist --"

  run assert_dir_not_contains_string_case "${BATS_TEST_TMPDIR}/fixture" "existing"
  assert_failure
  assert_output_contains "-- Directory contains substring, but should not --"
  assert_output_contains "fixture/1.txt"
}

@test "assert_dir_matches" {
  fixture_prepare_dir "${BATS_TEST_TMPDIR}/fixture"
  echo "Deleted 12 files in 0.5s" >"${BATS_TEST_TMPDIR}/fixture/1.txt"

  assert_dir_matches "${BATS_TEST_TMPDIR}/fixture" 'Deleted [0-9]+ files'
  assert_dir_matches "${BATS_TEST_TMPDIR}/fixture" 'DELETED [0-9]+ files'

  run assert_dir_matches "${BATS_TEST_TMPDIR}/fixture" 'Removed [0-9]+ files'
  assert_failure
  assert_output_contains "-- Directory does not match regular expression --"

  run assert_dir_matches "${BATS_TEST_TMPDIR}/non_existing" 'Deleted [0-9]+ files'
  assert_failure
  assert_output_contains "does not exist"

  run assert_dir_matches "${BATS_TEST_TMPDIR}/fixture" '['
  assert_failure
  assert_output_contains "Invalid regular expression '['."
}

@test "assert_dir_matches_case" {
  fixture_prepare_dir "${BATS_TEST_TMPDIR}/fixture"
  echo "Deleted 12 files in 0.5s" >"${BATS_TEST_TMPDIR}/fixture/1.txt"

  assert_dir_matches_case "${BATS_TEST_TMPDIR}/fixture" 'Deleted [0-9]+ files'

  run assert_dir_matches_case "${BATS_TEST_TMPDIR}/fixture" 'DELETED [0-9]+ files'
  assert_failure
  assert_output_contains "it matches without the '_case' suffix"

  run assert_dir_matches_case "${BATS_TEST_TMPDIR}/non_existing" 'Deleted [0-9]+ files'
  assert_failure
  assert_output_contains "does not exist"
}

@test "assert_dir_not_matches" {
  fixture_prepare_dir "${BATS_TEST_TMPDIR}/fixture"
  echo "Deleted 12 files in 0.5s" >"${BATS_TEST_TMPDIR}/fixture/1.txt"

  assert_dir_not_matches "${BATS_TEST_TMPDIR}/fixture" 'Removed [0-9]+ files'

  run assert_dir_not_matches "${BATS_TEST_TMPDIR}/non_existing" 'Deleted [0-9]+ files'
  assert_failure
  assert_output_contains "-- Directory does not exist --"

  run assert_dir_not_matches "${BATS_TEST_TMPDIR}/fixture" 'DELETED [0-9]+ files'
  assert_failure
  assert_output_contains "-- Directory matches regular expression, but should not --"
  assert_output_contains "fixture/1.txt"

  # An expression that does not compile is an error rather than a mismatch.
  run assert_dir_not_matches "${BATS_TEST_TMPDIR}/fixture" '['
  assert_failure
  assert_output_contains "Invalid regular expression '['."
}

@test "assert_dir_not_matches_case" {
  fixture_prepare_dir "${BATS_TEST_TMPDIR}/fixture"
  echo "Deleted 12 files in 0.5s" >"${BATS_TEST_TMPDIR}/fixture/1.txt"

  assert_dir_not_matches_case "${BATS_TEST_TMPDIR}/fixture" 'DELETED [0-9]+ files'

  run assert_dir_not_matches_case "${BATS_TEST_TMPDIR}/non_existing" 'Deleted [0-9]+ files'
  assert_failure
  assert_output_contains "-- Directory does not exist --"

  run assert_dir_not_matches_case "${BATS_TEST_TMPDIR}/fixture" 'Deleted [0-9]+ files'
  assert_failure
  assert_output_contains "-- Directory matches regular expression, but should not --"
}

@test "assert_dir_contains_string matches a needle spanning lines" {
  fixture_prepare_dir "${BATS_TEST_TMPDIR}/fixture"
  printf 'first line\nsecond line\n' >"${BATS_TEST_TMPDIR}/fixture/multiline.txt"

  assert_dir_contains_string "${BATS_TEST_TMPDIR}/fixture" "$(printf 'first line\nsecond line')"

  assert_dir_not_contains_string "${BATS_TEST_TMPDIR}/fixture" "$(printf 'first line\nabsent line')"
}

@test "assert_dir_matches anchors the expression to the whole file" {
  fixture_prepare_dir "${BATS_TEST_TMPDIR}/fixture"
  printf 'alpha\nbeta\n' >"${BATS_TEST_TMPDIR}/fixture/anchored.txt"

  # Extended regular expressions have no '\n' escape, so the newline is
  # provided by the shell.
  assert_dir_matches "${BATS_TEST_TMPDIR}/fixture" "$(printf '^alpha\nbeta$')"

  # '^beta$' anchors at the file boundaries, not at the line boundaries.
  run assert_dir_matches "${BATS_TEST_TMPDIR}/fixture" '^beta$'
  assert_failure
}

@test "assert_dir_contains_string skips binary files" {
  fixture_prepare_dir "${BATS_TEST_TMPDIR}/fixture"
  printf 'secret-in-binary\x00binarytail\n' >"${BATS_TEST_TMPDIR}/fixture/binary.dat"
  echo "readable text" >"${BATS_TEST_TMPDIR}/fixture/text.txt"

  assert_dir_not_contains_string "${BATS_TEST_TMPDIR}/fixture" "secret-in-binary"

  assert_dir_contains_string "${BATS_TEST_TMPDIR}/fixture" "readable text"

  run assert_dir_contains_string "${BATS_TEST_TMPDIR}/fixture" "secret-in-binary"
  assert_failure
}

@test "assert_dir_contains_string matches a needle spanning CRLF lines" {
  fixture_prepare_dir "${BATS_TEST_TMPDIR}/fixture"
  printf 'alpha\r\nbeta\r\n' >"${BATS_TEST_TMPDIR}/fixture/crlf.txt"

  assert_dir_contains_string "${BATS_TEST_TMPDIR}/fixture" $'alpha\nbeta'

  run assert_dir_not_contains_string "${BATS_TEST_TMPDIR}/fixture" $'alpha\nbeta'
  assert_failure
}

@test "assert_dir_matches anchors the expression to the whole CRLF file" {
  fixture_prepare_dir "${BATS_TEST_TMPDIR}/fixture"
  printf 'alpha\r\nbeta\r\n' >"${BATS_TEST_TMPDIR}/fixture/crlf.txt"

  assert_dir_matches "${BATS_TEST_TMPDIR}/fixture" $'^alpha\nbeta$'

  run assert_dir_not_matches "${BATS_TEST_TMPDIR}/fixture" $'^alpha\nbeta$'
  assert_failure
}

@test "assert_dir_contains_string matches a CR byte for byte" {
  fixture_prepare_dir "${BATS_TEST_TMPDIR}/fixture/crlf"
  fixture_prepare_dir "${BATS_TEST_TMPDIR}/fixture/lf"
  printf 'alpha\r\nbeta\r\n' >"${BATS_TEST_TMPDIR}/fixture/crlf/a.txt"
  printf 'alpha\nbeta\n' >"${BATS_TEST_TMPDIR}/fixture/lf/a.txt"

  assert_dir_contains_string "${BATS_TEST_TMPDIR}/fixture/crlf" $'\r\n'
  assert_dir_not_contains_string "${BATS_TEST_TMPDIR}/fixture/lf" $'\r'

  run assert_dir_contains_string "${BATS_TEST_TMPDIR}/fixture/lf" $'\r'
  assert_failure

  run assert_dir_not_contains_string "${BATS_TEST_TMPDIR}/fixture/crlf" $'\r'
  assert_failure
}

@test "assert_files_equal" {
  cp "${BATS_TEST_DIRNAME}/fixtures/text.txt" "${BATS_TEST_TMPDIR}/text.txt"
  cp "${BATS_TEST_DIRNAME}/fixtures/text_newline.txt" "${BATS_TEST_TMPDIR}/text_newline.txt"
  cp "${BATS_TEST_DIRNAME}/fixtures/text_changed.txt" "${BATS_TEST_TMPDIR}/text_changed.txt"

  assert_files_equal "${BATS_TEST_TMPDIR}/text.txt" "${BATS_TEST_TMPDIR}/text.txt"

  run assert_files_equal "${BATS_TEST_TMPDIR}/text.txt" "${BATS_TEST_TMPDIR}/text_changed.txt"
  assert_failure
  assert_output_contains "difference (7 lines):"
  assert_output_contains $'--- file\n+++ other file\n@@ -1,3 +1,3 @@'
  assert_output_contains "-Third line"
  assert_output_contains "+Third line changed"

  run assert_files_equal "${BATS_TEST_TMPDIR}/text.txt" "${BATS_TEST_TMPDIR}/text_newline.txt"
  assert_failure
  assert_output_contains "-- Files are not equal --"

  run assert_files_equal "${BATS_TEST_TMPDIR}/missing.txt" "${BATS_TEST_TMPDIR}/missing_other.txt"
  assert_failure

  run assert_files_equal "${BATS_TEST_TMPDIR}/text.txt" "${BATS_TEST_TMPDIR}/missing.txt"
  assert_failure

  cp "${BATS_TEST_DIRNAME}/fixtures/text.txt" "${BATS_TEST_TMPDIR}/text.txt"
  cp "${BATS_TEST_DIRNAME}/fixtures/text_newline.txt" "${BATS_TEST_TMPDIR}/text_newline.txt"
  cp "${BATS_TEST_DIRNAME}/fixtures/text_changed.txt" "${BATS_TEST_TMPDIR}/text_changed.txt"

  assert_files_equal "${BATS_TEST_TMPDIR}/text.txt" "${BATS_TEST_TMPDIR}/text.txt"

  run assert_files_equal "${BATS_TEST_TMPDIR}/text.txt" "${BATS_TEST_TMPDIR}/text_changed.txt"
  assert_failure
  assert_output_contains "-Third line"
  assert_output_contains "+Third line changed"

  run assert_files_equal "${BATS_TEST_TMPDIR}/missing.txt" "${BATS_TEST_TMPDIR}/missing_other.txt"
  assert_failure

  run assert_files_equal "${BATS_TEST_TMPDIR}/text.txt" "${BATS_TEST_TMPDIR}/missing.txt"
  assert_failure
}

@test "assert_files_equal keeps each conditional on 1 trace line" {
  local trace="${BATS_TEST_TMPDIR}/trace.log"
  cp "${BATS_TEST_DIRNAME}/fixtures/text.txt" "${BATS_TEST_TMPDIR}/text.txt"
  cp "${BATS_TEST_DIRNAME}/fixtures/text_changed.txt" "${BATS_TEST_TMPDIR}/text_changed.txt"

  trace_run "${trace}" assert_files_equal "${BATS_TEST_TMPDIR}/text.txt" "${BATS_TEST_TMPDIR}/text_changed.txt"

  assert_trace_single_line "${trace}" '+ assert_files_equal '
}

@test "assert_files_not_equal" {
  cp "${BATS_TEST_DIRNAME}/fixtures/text.txt" "${BATS_TEST_TMPDIR}/text.txt"
  cp "${BATS_TEST_DIRNAME}/fixtures/text_newline.txt" "${BATS_TEST_TMPDIR}/text_newline.txt"
  cp "${BATS_TEST_DIRNAME}/fixtures/text_changed.txt" "${BATS_TEST_TMPDIR}/text_changed.txt"

  assert_files_not_equal "${BATS_TEST_TMPDIR}/text.txt" "${BATS_TEST_TMPDIR}/text_changed.txt"
  assert_files_not_equal "${BATS_TEST_TMPDIR}/text.txt" "${BATS_TEST_TMPDIR}/text_newline.txt"

  run assert_files_not_equal "${BATS_TEST_TMPDIR}/text.txt" "${BATS_TEST_TMPDIR}/text.txt"
  assert_failure
  assert_output_not_contains "-Third line"
  assert_output_not_contains "+Third line changed"

  run assert_files_not_equal "${BATS_TEST_TMPDIR}/missing.txt" "${BATS_TEST_TMPDIR}/text.txt"
  assert_failure

  run assert_files_not_equal "${BATS_TEST_TMPDIR}/text.txt" "${BATS_TEST_TMPDIR}/missing.txt"
  assert_failure
}

@test "assert_files_equal_ignore_spaces" {
  cp "${BATS_TEST_DIRNAME}/fixtures/text.txt" "${BATS_TEST_TMPDIR}/text.txt"
  cp "${BATS_TEST_DIRNAME}/fixtures/text_newline.txt" "${BATS_TEST_TMPDIR}/text_newline.txt"
  cp "${BATS_TEST_DIRNAME}/fixtures/text_changed.txt" "${BATS_TEST_TMPDIR}/text_changed.txt"

  assert_files_equal_ignore_spaces "${BATS_TEST_TMPDIR}/text.txt" "${BATS_TEST_TMPDIR}/text_newline.txt"

  run assert_files_equal_ignore_spaces "${BATS_TEST_TMPDIR}/text.txt" "${BATS_TEST_TMPDIR}/text_changed.txt"
  assert_failure
  assert_output_contains "-- Files are not equal --"

  run assert_files_equal_ignore_spaces "${BATS_TEST_TMPDIR}/text.txt" "${BATS_TEST_TMPDIR}/missing.txt"
  assert_failure
}

@test "assert_files_not_equal_ignore_spaces" {
  cp "${BATS_TEST_DIRNAME}/fixtures/text.txt" "${BATS_TEST_TMPDIR}/text.txt"
  cp "${BATS_TEST_DIRNAME}/fixtures/text_newline.txt" "${BATS_TEST_TMPDIR}/text_newline.txt"
  cp "${BATS_TEST_DIRNAME}/fixtures/text_changed.txt" "${BATS_TEST_TMPDIR}/text_changed.txt"

  assert_files_not_equal_ignore_spaces "${BATS_TEST_TMPDIR}/text.txt" "${BATS_TEST_TMPDIR}/text_changed.txt"

  run assert_files_not_equal_ignore_spaces "${BATS_TEST_TMPDIR}/text.txt" "${BATS_TEST_TMPDIR}/text_newline.txt"
  assert_failure
  assert_output_contains "-- Files are equal, but should not be --"

  run assert_files_not_equal_ignore_spaces "${BATS_TEST_TMPDIR}/text.txt" "${BATS_TEST_TMPDIR}/missing.txt"
  assert_failure
}

@test "assert_binary_files_equal" {
  cp "${BATS_TEST_DIRNAME}/fixtures/binary.png" "${BATS_TEST_TMPDIR}/binary.png"
  echo "some other file" >"${BATS_TEST_TMPDIR}/binary_changed.png"

  assert_binary_files_equal "${BATS_TEST_TMPDIR}/binary.png" "${BATS_TEST_TMPDIR}/binary.png"

  run assert_binary_files_equal "${BATS_TEST_TMPDIR}/binary.png" "${BATS_TEST_TMPDIR}/binary_changed.png"
  assert_failure

  run assert_binary_files_equal "${BATS_TEST_TMPDIR}/missing.png" "${BATS_TEST_TMPDIR}/missing_other.png"
  assert_failure

  run assert_binary_files_equal "${BATS_TEST_TMPDIR}/binary.png" "${BATS_TEST_TMPDIR}/missing.png"
  assert_failure
}

@test "assert_binary_files_not_equal" {
  cp "${BATS_TEST_DIRNAME}/fixtures/binary.png" "${BATS_TEST_TMPDIR}/binary.png"
  echo "some other file" >"${BATS_TEST_TMPDIR}/binary_changed.png"

  assert_binary_files_not_equal "${BATS_TEST_TMPDIR}/binary.png" "${BATS_TEST_TMPDIR}/binary_changed.png"

  run assert_binary_files_not_equal "${BATS_TEST_TMPDIR}/binary.png" "${BATS_TEST_TMPDIR}/binary.png"
  assert_failure

  run assert_binary_files_not_equal "${BATS_TEST_TMPDIR}/missing.png" "${BATS_TEST_TMPDIR}/binary.png"
  assert_failure

  run assert_binary_files_not_equal "${BATS_TEST_TMPDIR}/binary.png" "${BATS_TEST_TMPDIR}/missing.png"
  assert_failure
}

# A directory passes the existence check, so 'diff' and 'cmp' receive an operand
# they cannot read.
@test "A comparison that could not run is an error rather than a difference" {
  cp "${BATS_TEST_DIRNAME}/fixtures/text.txt" "${BATS_TEST_TMPDIR}/text.txt"
  cp "${BATS_TEST_DIRNAME}/fixtures/binary.png" "${BATS_TEST_TMPDIR}/binary.png"
  mkdir -p "${BATS_TEST_TMPDIR}/empty-dir"

  run assert_files_equal "${BATS_TEST_TMPDIR}/text.txt" "${BATS_TEST_TMPDIR}/empty-dir"
  assert_failure
  assert_output_contains "Unable to compare the files."

  run assert_files_not_equal "${BATS_TEST_TMPDIR}/text.txt" "${BATS_TEST_TMPDIR}/empty-dir"
  assert_failure
  assert_output_contains "Unable to compare the files."

  run assert_binary_files_equal "${BATS_TEST_TMPDIR}/binary.png" "${BATS_TEST_TMPDIR}/empty-dir"
  assert_failure
  assert_output_contains "Unable to compare the files."

  run assert_binary_files_not_equal "${BATS_TEST_TMPDIR}/binary.png" "${BATS_TEST_TMPDIR}/empty-dir"
  assert_failure
  assert_output_contains "Unable to compare the files."
}

@test "A line holding 'diff:' is compared as content rather than read as an error" {
  printf 'lint:\n  diff: false\n' >"${BATS_TEST_TMPDIR}/changed.yml"
  printf 'lint:\n  diff: true\n' >"${BATS_TEST_TMPDIR}/changed_other.yml"
  printf 'diff: kept\nvalue: 1\n' >"${BATS_TEST_TMPDIR}/context.txt"
  printf 'diff: kept\nvalue: 2\n' >"${BATS_TEST_TMPDIR}/context_other.txt"

  assert_files_not_equal "${BATS_TEST_TMPDIR}/changed.yml" "${BATS_TEST_TMPDIR}/changed_other.yml"
  assert_files_not_equal "${BATS_TEST_TMPDIR}/context.txt" "${BATS_TEST_TMPDIR}/context_other.txt"

  run assert_files_equal "${BATS_TEST_TMPDIR}/changed.yml" "${BATS_TEST_TMPDIR}/changed_other.yml"
  assert_failure
  assert_output_contains "-- Files are not equal --"
  assert_output_not_contains "Unable to compare the files."
}

@test "assert_dirs_equal" {
  mkdir -p "${BATS_TEST_TMPDIR}/t11"
  mkdir -p "${BATS_TEST_TMPDIR}/t12"
  cp "${BATS_TEST_DIRNAME}/fixtures/binary.png" "${BATS_TEST_TMPDIR}/t11/binary.png"
  cp "${BATS_TEST_DIRNAME}/fixtures/binary.png" "${BATS_TEST_TMPDIR}/t12/binary.png"
  assert_dirs_equal "${BATS_TEST_TMPDIR}/t11" "${BATS_TEST_TMPDIR}/t12"

  echo "some other file" >"${BATS_TEST_TMPDIR}/t12/binary.png"
  run assert_dirs_equal "${BATS_TEST_TMPDIR}/t11" "${BATS_TEST_TMPDIR}/t12"
  assert_failure

  mkdir -p "${BATS_TEST_TMPDIR}/t31/subdir"
  mkdir -p "${BATS_TEST_TMPDIR}/t32/subdir"
  cp "${BATS_TEST_DIRNAME}/fixtures/binary.png" "${BATS_TEST_TMPDIR}/t31/subdir/binary.png"
  cp "${BATS_TEST_DIRNAME}/fixtures/binary.png" "${BATS_TEST_TMPDIR}/t32/subdir/binary.png"
  assert_dirs_equal "${BATS_TEST_TMPDIR}/t31" "${BATS_TEST_TMPDIR}/t32"

  echo "some other file" >"${BATS_TEST_TMPDIR}/t32/subdir/binary.png"
  run assert_dirs_equal "${BATS_TEST_TMPDIR}/t31" "${BATS_TEST_TMPDIR}/t32"
  assert_failure

  mkdir -p "${BATS_TEST_TMPDIR}/t41/subdir"
  mkdir -p "${BATS_TEST_TMPDIR}/t42/subdir"
  cp "${BATS_TEST_DIRNAME}/fixtures/binary.png" "${BATS_TEST_TMPDIR}/t41/binary.png"
  cp "${BATS_TEST_DIRNAME}/fixtures/binary.png" "${BATS_TEST_TMPDIR}/t41/.hidden"
  cp "${BATS_TEST_DIRNAME}/fixtures/binary.png" "${BATS_TEST_TMPDIR}/t41/subdir/binary.png"
  cp "${BATS_TEST_DIRNAME}/fixtures/binary.png" "${BATS_TEST_TMPDIR}/t42/binary.png"
  cp "${BATS_TEST_DIRNAME}/fixtures/binary.png" "${BATS_TEST_TMPDIR}/t42/.hidden"
  cp "${BATS_TEST_DIRNAME}/fixtures/binary.png" "${BATS_TEST_TMPDIR}/t42/subdir/binary.png"
  assert_dirs_equal "${BATS_TEST_TMPDIR}/t41" "${BATS_TEST_TMPDIR}/t42"

  echo "some other file" >"${BATS_TEST_TMPDIR}/t42/subdir/binary.png"
  run assert_dirs_equal "${BATS_TEST_TMPDIR}/t41" "${BATS_TEST_TMPDIR}/t42"
  assert_failure

  mkdir -p "${BATS_TEST_TMPDIR}/t51/subdir"
  mkdir -p "${BATS_TEST_TMPDIR}/t52/subdir"
  cp "${BATS_TEST_DIRNAME}/fixtures/binary.png" "${BATS_TEST_TMPDIR}/t51/binary.png"
  cp "${BATS_TEST_DIRNAME}/fixtures/binary.png" "${BATS_TEST_TMPDIR}/t51/.hidden"
  cp "${BATS_TEST_DIRNAME}/fixtures/binary.png" "${BATS_TEST_TMPDIR}/t51/subdir/binary.png"
  cp "${BATS_TEST_DIRNAME}/fixtures/binary.png" "${BATS_TEST_TMPDIR}/t51/subdir/binary_extra.png"
  cp "${BATS_TEST_DIRNAME}/fixtures/binary.png" "${BATS_TEST_TMPDIR}/t52/binary.png"
  cp "${BATS_TEST_DIRNAME}/fixtures/binary.png" "${BATS_TEST_TMPDIR}/t52/.hidden"
  cp "${BATS_TEST_DIRNAME}/fixtures/binary.png" "${BATS_TEST_TMPDIR}/t52/subdir/binary.png"
  run assert_dirs_equal "${BATS_TEST_TMPDIR}/t51" "${BATS_TEST_TMPDIR}/t52"
  assert_failure

  run assert_dirs_equal "${BATS_TEST_TMPDIR}/t61" "${BATS_TEST_TMPDIR}/t62"
  assert_failure
}

@test "assert_dirs_equal with paths containing a space" {
  fixture_prepare_dir "${BATS_TEST_TMPDIR}/first dir/sub dir"
  fixture_prepare_dir "${BATS_TEST_TMPDIR}/second dir/sub dir"
  echo "some existing text" >"${BATS_TEST_TMPDIR}/first dir/sub dir/some file.txt"
  echo "some existing text" >"${BATS_TEST_TMPDIR}/second dir/sub dir/some file.txt"

  assert_dirs_equal "${BATS_TEST_TMPDIR}/first dir" "${BATS_TEST_TMPDIR}/second dir"

  echo "some other text" >"${BATS_TEST_TMPDIR}/second dir/sub dir/some file.txt"
  run assert_dirs_equal "${BATS_TEST_TMPDIR}/first dir" "${BATS_TEST_TMPDIR}/second dir"
  assert_failure
}

@test "assert_dirs_equal names both directories when a counterpart is missing" {
  fixture_prepare_dir "${BATS_TEST_TMPDIR}/t71"
  fixture_prepare_dir "${BATS_TEST_TMPDIR}/t72"
  echo "some existing text" >"${BATS_TEST_TMPDIR}/t71/only.txt"

  run assert_dirs_equal "${BATS_TEST_TMPDIR}/t71" "${BATS_TEST_TMPDIR}/t72"
  assert_failure
  assert_output_contains "-- Directory holds a file the other directory does not --"
  assert_output_contains 'directory       : ${BATS_TEST_TMPDIR}/t71'
  assert_output_contains 'other directory : ${BATS_TEST_TMPDIR}/t72'
}

@test "assert_dirs_equal compares symlinks by target" {
  local first="${BATS_TEST_TMPDIR}/first"
  local second="${BATS_TEST_TMPDIR}/second"
  mkdir "${first}" "${second}"
  echo "text" >"${first}/file.txt"
  echo "text" >"${second}/file.txt"

  ln -s "file.txt" "${first}/link"
  run assert_dirs_equal "${first}" "${second}"
  assert_failure
  assert_output_contains "-- Directory holds a file the other directory does not --"
  run assert_dirs_equal "${second}" "${first}"
  assert_failure

  ln -s "file.txt" "${second}/link"
  assert_dirs_equal "${first}" "${second}"

  # The contents are equal when the link is followed.
  rm "${second}/link"
  echo "text" >"${second}/link"
  run assert_dirs_equal "${first}" "${second}"
  assert_failure
  assert_output_contains "-- Files are not both regular files or both symlinks --"

  echo "text" >"${first}/other.txt"
  echo "text" >"${second}/other.txt"
  rm "${second}/link"
  ln -s "other.txt" "${second}/link"
  run assert_dirs_equal "${first}" "${second}"
  assert_failure
  assert_output_contains "-- Symlinks do not have the same target --"
}

@test "assert_dirs_equal rejects an entry that cannot be compared" {
  mkdir "${BATS_TEST_TMPDIR}/first" "${BATS_TEST_TMPDIR}/second"
  mkfifo "${BATS_TEST_TMPDIR}/first/entry"
  echo "text" >"${BATS_TEST_TMPDIR}/second/entry"

  run assert_dirs_equal "${BATS_TEST_TMPDIR}/first" "${BATS_TEST_TMPDIR}/second"
  assert_failure
  assert_output_contains "-- Files are not both regular files or both symlinks --"
}

@test "assert_dirs_equal when a directory cannot be read" {
  skip_without_modes

  mkdir -p "${BATS_TEST_TMPDIR}/first/sub" "${BATS_TEST_TMPDIR}/second/sub"
  echo "text" >"${BATS_TEST_TMPDIR}/first/sub/file.txt"

  chmod 000 "${BATS_TEST_TMPDIR}/first/sub"
  run assert_dirs_equal "${BATS_TEST_TMPDIR}/first" "${BATS_TEST_TMPDIR}/second"
  chmod 700 "${BATS_TEST_TMPDIR}/first/sub"

  assert_failure
  assert_output_contains "Unable to list the files of directory"
}
