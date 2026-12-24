#!/usr/bin/env bash
##
# @file
# Assertions comparing values with snapshots stored beside the test file.
#

##
# Asserts that the output of the last command equals a stored snapshot.
#
# Arguments:
#   1. name: Name telling several snapshots of one test apart. Optional.
#
# Globals:
#   output: Output captured by the last 'run' call.
#   BATS_HELPERS_SNAPSHOT_UPDATE: Set to '1' to write the snapshot.
##
assert_output_equals_snapshot() {
  # shellcheck disable=SC2154
  _snapshot_assert "output" "${output-}" "${1-}"
}

##
# Asserts that the standard error of the last command equals a stored snapshot.
#
# Arguments:
#   1. name: Name telling several snapshots of one test apart. Optional.
#
# Globals:
#   stderr: Standard error captured by the last 'run --separate-stderr' call.
#   BATS_HELPERS_SNAPSHOT_UPDATE: Set to '1' to write the snapshot.
##
assert_stderr_equals_snapshot() {
  assert_stderr_captured || return 1

  # shellcheck disable=SC2154
  _snapshot_assert "stderr" "${stderr-}" "${1-}"
}

##
# Asserts that a string equals a stored snapshot.
#
# Arguments:
#   1. string: String to compare.
#   2. name: Name telling several snapshots of one test apart. Optional.
#
# Globals:
#   BATS_HELPERS_SNAPSHOT_UPDATE: Set to '1' to write the snapshot.
##
assert_string_equals_snapshot() {
  if [ "$#" -eq 0 ]; then
    flunk "A string is required."
    return 1
  fi

  _snapshot_assert "string" "${1}" "${2-}"
}

##
# Asserts that the contents of a text file equal a stored snapshot.
#
# Arguments:
#   1. file: File to compare.
#   2. name: Name telling several snapshots of one test apart. Optional.
#
# Globals:
#   BATS_HELPERS_SNAPSHOT_UPDATE: Set to '1' to write the snapshot.
##
assert_file_equals_snapshot() {
  if [ "$#" -eq 0 ]; then
    flunk "A file is required."
    return 1
  fi

  local file="${1}"

  if [ ! -e "${file}" ]; then
    format_error "File does not exist" "file" "${file}" | flunk
    return 1
  fi

  if [ ! -f "${file}" ]; then
    format_error "File is not a regular file" "file" "${file}" | flunk
    return 1
  fi

  if [ ! -r "${file}" ]; then
    flunk "Unable to read the file '${file}'."
    return 1
  fi

  local contents

  # 'read' keeps the trailing newlines command substitution would strip, and
  # succeeds only when it finds a NUL byte.
  if IFS= read -r -d '' contents <"${file}"; then
    format_error "File is not a text file" "file" "${file}" | flunk
    return 1
  fi

  _snapshot_assert "file" "${contents}" "${2-}" "${file}"
}

##
## Comparison.
##

##
# Asserts that a value equals a snapshot, or writes the snapshot in update mode.
#
# Arguments:
#   1. subject: What the value is - 'string', 'output', 'stderr' or 'file'.
#   2. value: Value to compare.
#   3. name: Name of the snapshot within the test. Empty for the default one.
#   4. file: Path the value was read from. Required with subject 'file'.
#
# Globals:
#   BATS_HELPERS_SNAPSHOT_UPDATE: Set to '1' to write the snapshot.
##
_snapshot_assert() {
  local subject="${1}"
  local value="${2}"
  local name="${3}"

  local path
  path="$(_snapshot_path "${name}")" || return 1

  local text="${value}"
  _report_normalize_paths_in_place
  value="${text}"

  local update=0
  [ "${BATS_HELPERS_SNAPSHOT_UPDATE-}" = "1" ] && update=1

  if [ "${update}" = "1" ] && ! _file_is_owned "${BATS_TEST_TMPDIR}/bats-helpers-snapshots"; then
    flunk "Snapshot record '${BATS_TEST_TMPDIR}/bats-helpers-snapshots' is a symlink or belongs to another user."
    return 1
  fi

  local noun
  noun="$(_string_subject_noun "${subject}")"

  local -a rows=()
  [ "${subject}" = "file" ] && rows+=("file" "${4}")
  rows+=("snapshot" "${path}")

  ##
  ## Missing snapshot.
  ##

  if [ ! -e "${path}" ] && [ ! -L "${path}" ]; then
    if [ "${update}" = "1" ]; then
      _snapshot_write "${path}" "${value//'%'/%%}"
      return
    fi

    local value_row="${subject}"
    [ "${subject}" = "file" ] && value_row="contents"
    rows+=("${value_row}" "${value}" "note" "run the test with BATS_HELPERS_SNAPSHOT_UPDATE=1 to create the snapshot")

    format_error "Snapshot does not exist" "${rows[@]}" | flunk
    return 1
  fi

  ##
  ## Comparison.
  ##

  local -a snapshot_lines=()
  local -a snapshot_regexes=()
  _snapshot_read "${path}" || return 1

  # The here-string ends the value with one more newline, so a trailing newline
  # in the value becomes a last empty line.
  local -a actual_lines=()
  mapfile -t actual_lines <<<"${value}"

  local -a merged_lines=()
  local -a lost_lines=()
  local limit_exceeded=0

  if _snapshot_align; then
    [ "${update}" = "0" ] || _snapshot_mark_used "${path}"
    return
  fi

  local expected
  local merged
  printf -v expected '%s\n' "${snapshot_lines[@]}"
  printf -v merged '%s\n' "${merged_lines[@]}"
  expected="${expected%$'\n'}"
  merged="${merged%$'\n'}"

  local difference
  difference="$(diff -u -L "${path}" -L "${subject}" <(printf '%s' "${expected}") <(printf '%s' "${merged}"))" || true

  if [ "${update}" = "0" ]; then
    rows+=("difference" "${difference}" "note" "run the test with BATS_HELPERS_SNAPSHOT_UPDATE=1 to update the snapshot")

    format_error "${noun} does not equal snapshot" "${rows[@]}" | flunk
    return 1
  fi

  ##
  ## Update.
  ##

  if [ "${#lost_lines[@]}" -gt 0 ]; then
    local title="Snapshot has placeholders that match no line, but an update should keep them"
    [ "${limit_exceeded}" = "0" ] || title="Snapshot has placeholders, but the difference is too large to keep them"

    local lost
    printf -v lost '%s\n' "${lost_lines[@]}"
    rows+=("placeholders" "${lost%$'\n'}" "difference" "${difference}" "note" "edit the snapshot, or delete it to record it again")

    format_error "${title}" "${rows[@]}" | flunk
    return 1
  fi

  if _snapshot_is_used "${path}"; then
    flunk "Snapshot '${path}' is compared with different values in one test. Pass a name to each assertion."
    return 1
  fi

  _snapshot_write "${path}" "${merged}"
}

##
# Aligns the lines of a value with the lines of a snapshot.
#
# The arrays are resolved through Bash dynamic scoping, so the caller declares
# them as locals and this function fills them in place.
#
# Globals:
#   snapshot_lines: Lines of the snapshot.
#   snapshot_regexes: Expression of each line with a placeholder, or empty.
#   actual_lines: Lines of the value. Each '%' is escaped in place as '%%'.
#   merged_lines: Filled with the lines of the value, where each line that
#     matches a snapshot line with a placeholder is replaced by that line.
#   lost_lines: Filled with the snapshot lines whose placeholders match nothing.
#   limit_exceeded: Set to '1' when the difference is too large to align, so
#     'lost_lines' holds every placeholder line of the differing part.
#
# Returns:
#   0 when every line matches, 1 when the value differs from the snapshot.
##
_snapshot_align() {
  # The alignment below is quadratic. Above this number of line pairs, the
  # placeholders of the differing part are reported as lost.
  local pairs_limit=40000

  # Bash parses the values of a combined 'local -a name=(...)' again, and Git
  # Bash drops a carriage return there.
  local -a raw_lines
  raw_lines=("${actual_lines[@]}")
  actual_lines=("${actual_lines[@]//'%'/%%}")

  ##
  ## Common start and end.
  ##

  local start=0
  local snapshot_end="${#snapshot_lines[@]}"
  local actual_end="${#actual_lines[@]}"

  while [ "${start}" -lt "${snapshot_end}" ] && [ "${start}" -lt "${actual_end}" ]; do
    _snapshot_line_matches "${start}" "${start}" || break
    merged_lines+=("${snapshot_lines[start]}")
    start=$((start + 1))
  done

  if [ "${start}" -eq "${snapshot_end}" ] && [ "${start}" -eq "${actual_end}" ]; then
    return 0
  fi

  while [ "${snapshot_end}" -gt "${start}" ] && [ "${actual_end}" -gt "${start}" ]; do
    _snapshot_line_matches "$((snapshot_end - 1))" "$((actual_end - 1))" || break
    snapshot_end=$((snapshot_end - 1))
    actual_end=$((actual_end - 1))
  done

  ##
  ## Longest common subsequence of the rest.
  ##

  local height=$((snapshot_end - start))
  local columns=$((actual_end - start))
  local width=$((columns + 1))
  local has_placeholder=0
  local i
  local j

  for ((i = start; i < snapshot_end; i++)); do
    [ -z "${snapshot_regexes[i]}" ] || has_placeholder=1
  done

  local -a weights=()
  local -a scores=()
  local cell
  local score

  i=0
  j=0

  # Without a placeholder there is nothing to carry over from the snapshot.
  if [ "${has_placeholder}" = "1" ] && [ $((height * columns)) -gt "${pairs_limit}" ]; then
    limit_exceeded=1
  elif [ "${has_placeholder}" = "1" ]; then
    for ((i = height - 1; i >= 0; i--)); do
      for ((j = columns - 1; j >= 0; j--)); do
        cell=$((i * width + j))
        weights[cell]=0

        # An identical line outweighs a placeholder that happens to match.
        if _snapshot_line_matches "$((start + i))" "$((start + j))"; then
          weights[cell]=2
          [ -z "${snapshot_regexes[start + i]}" ] || weights[cell]=1
        fi

        score=$((weights[cell] > 0 ? weights[cell] + ${scores[cell + width + 1]:-0} : 0))
        [ "${scores[cell + width]:-0}" -le "${score}" ] || score="${scores[cell + width]}"
        [ "${scores[cell + 1]:-0}" -le "${score}" ] || score="${scores[cell + 1]}"
        scores[cell]="${score}"
      done
    done

    i=0
    j=0

    while [ "${i}" -lt "${height}" ] && [ "${j}" -lt "${columns}" ]; do
      cell=$((i * width + j))

      if [ "${weights[cell]}" -gt 0 ] && [ "${scores[cell]}" -eq $((weights[cell] + ${scores[cell + width + 1]:-0})) ]; then
        merged_lines+=("${snapshot_lines[start + i]}")
        i=$((i + 1))
        j=$((j + 1))
      elif [ "${scores[cell + width]:-0}" -eq "${scores[cell]}" ]; then
        [ -z "${snapshot_regexes[start + i]}" ] || lost_lines+=("${snapshot_lines[start + i]}")
        i=$((i + 1))
      else
        merged_lines+=("${actual_lines[start + j]}")
        j=$((j + 1))
      fi
    done
  fi

  ##
  ## Lines left on one side only.
  ##

  for ((i = start + i; i < snapshot_end; i++)); do
    [ -z "${snapshot_regexes[i]}" ] || lost_lines+=("${snapshot_lines[i]}")
  done

  for ((j = start + j; j < actual_end; j++)); do
    merged_lines+=("${actual_lines[j]}")
  done

  for ((i = snapshot_end; i < ${#snapshot_lines[@]}; i++)); do
    merged_lines+=("${snapshot_lines[i]}")
  done

  return 1
}

##
# Reports whether a line of a value matches a line of a snapshot.
#
# Arguments:
#   1. snapshot_index: Index of the snapshot line.
#   2. actual_index: Index of the line of the value.
#
# Globals:
#   snapshot_lines, snapshot_regexes, actual_lines: See '_snapshot_align'.
#   raw_lines: Lines of the value before '%' was escaped.
#
# Returns:
#   0 when the line matches, 1 when it does not.
##
_snapshot_line_matches() {
  local regex="${snapshot_regexes[${1}]}"

  if [ -z "${regex}" ]; then
    [ "${snapshot_lines[${1}]}" = "${actual_lines[${2}]}" ]
    return
  fi

  local line="${raw_lines[${2}]}"

  # 'string_match' ignores a carriage return at the end of a line unless the
  # expression holds one.
  case "${line}" in
    *$'\r')
      case "${regex}" in *$'\r') ;; *) return 1 ;; esac
      ;;
  esac

  string_match "${line}" "^${regex}\$" "regex" 1 "anywhere"
}

##
## Storage.
##

##
# Resolves the file a snapshot of the current test is stored in.
#
# Arguments:
#   1. name: Name of the snapshot within the test. Empty for the default one.
#
# Globals:
#   BATS_TEST_DIRNAME, BATS_TEST_FILENAME, BATS_TEST_NAME: Name the test the
#     snapshot belongs to.
#
# Outputs:
#   STDOUT: The path.
##
_snapshot_path() {
  local name="${1}"

  case "${name}" in
    *[!A-Za-z0-9_.-]*)
      flunk "Snapshot name '${name}' may hold only letters, digits, '_', '.' and '-'."
      return 1
      ;;
  esac

  if [ -z "${BATS_TEST_NAME-}" ]; then
    flunk "A snapshot is named after its test, so it can only be compared within one."
    return 1
  fi

  # A test registered with parameters has them in its name, so characters that
  # are not safe in a file name are encoded as bats-core encodes them.
  local rest="${BATS_TEST_NAME}"
  local encoded=""
  local safe
  local hex

  while [ -n "${rest}" ]; do
    safe="${rest%%[![:alnum:]_-]*}"
    encoded="${encoded}${safe}"
    rest="${rest#"${safe}"}"

    if [ -n "${rest}" ]; then
      printf -v hex -- '-%02x' "'${rest:0:1}"
      encoded="${encoded}${hex}"
      rest="${rest:1}"
    fi
  done

  printf '%s\n' "${BATS_TEST_DIRNAME}/__snapshots__/${BATS_TEST_FILENAME##*/}/${encoded}${name:+.${name}}.snap"
}

##
# Reads a snapshot into the caller's arrays.
#
# Arguments:
#   1. path: Snapshot to read.
#
# Globals:
#   snapshot_lines: Array the caller declares, filled with the lines.
#   snapshot_regexes: Array the caller declares, filled with the expression of
#     each line that has a placeholder, and an empty string for every other.
##
_snapshot_read() {
  local path="${1}"

  if [ ! -f "${path}" ] || [ ! -r "${path}" ]; then
    flunk "Unable to read the snapshot '${path}'."
    return 1
  fi

  local contents

  if IFS= read -r -d '' contents <"${path}"; then
    flunk "Snapshot '${path}' is not a text file."
    return 1
  fi

  mapfile -t snapshot_lines <<<"${contents}"

  local index
  local rest
  local regex

  for index in "${!snapshot_lines[@]}"; do
    regex=""
    rest="${snapshot_lines[index]//'%%'/}"

    case "${rest}" in
      *%*)
        case "${rest//'%'[dfs]/}" in
          *%*)
            flunk "Snapshot '${path}' has an unknown placeholder on line $((index + 1)). Use '%d', '%f', '%s' or '%%'."
            return 1
            ;;
        esac

        # Command substitution on Windows drops a carriage return at the end of
        # a line, so it is added back.
        regex="$(string_format_to_regex "${snapshot_lines[index]%$'\r'}")"
        case "${snapshot_lines[index]}" in *$'\r') regex="${regex}"$'\r' ;; esac
        ;;
    esac

    snapshot_regexes+=("${regex}")
  done

  return 0
}

##
# Writes a snapshot, creating its directory.
#
# Arguments:
#   1. path: Snapshot to write.
#   2. contents: Contents to write.
##
_snapshot_write() {
  local path="${1}"
  local contents="${2}"

  local dir="${path%/*}"
  local target

  # The code under test can leave a symlink here, which would send the write
  # outside the snapshot directory.
  for target in "${dir%/*}" "${dir}" "${path}"; do
    if [ -L "${target}" ]; then
      flunk "Snapshot '${path}' leads through the symlink '${target}'."
      return 1
    fi
  done

  if ! mkdir -p "${dir}" || ! printf '%s' "${contents}" >"${path}"; then
    flunk "Unable to write the snapshot '${path}'."
    return 1
  fi

  _snapshot_mark_used "${path}"
}

##
# Records that the current test has compared or written a snapshot.
#
# A file holds the record, because an assertion can run in a subshell.
#
# Arguments:
#   1. path: Snapshot to record.
#
# Globals:
#   BATS_TEST_TMPDIR: Directory the record is stored in.
##
_snapshot_mark_used() {
  printf '%s\n' "${1##*/}" >>"${BATS_TEST_TMPDIR}/bats-helpers-snapshots"
}

##
# Reports whether the current test has already used a snapshot.
#
# Arguments:
#   1. path: Snapshot to look for.
#
# Globals:
#   BATS_TEST_TMPDIR: Directory the record is stored in.
#
# Returns:
#   0 when the snapshot was used, 1 when it was not.
##
_snapshot_is_used() {
  local registry="${BATS_TEST_TMPDIR}/bats-helpers-snapshots"
  local entry

  [ -f "${registry}" ] || return 1

  while IFS= read -r entry; do
    [ "${entry}" = "${1##*/}" ] && return 0
  done <"${registry}"

  return 1
}
