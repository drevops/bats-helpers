#!/usr/bin/env bash
##
# @file
# Assertions for the individual lines of a captured stream.
#
# shellcheck disable=SC2154

##
## Line assertions.
##

##
# Asserts that the line at an index equals a string.
#
# Arguments:
#   1. index: Line index. A negative value counts back from the last line.
#   2. expected: String to compare against.
#
# Globals:
#   lines: Lines captured by the last 'run' call.
##
assert_line() {
  _line_assert_index_equal 0 "$@"
}

##
# Asserts that the line at an index does not equal a string.
#
# Arguments:
#   1. index: Line index. A negative value counts back from the last line.
#   2. expected: String to compare against.
#
# Globals:
#   lines: Lines captured by the last 'run' call.
##
assert_line_not() {
  _line_assert_index_equal 1 "$@"
}

##
## Line containment assertions.
##

##
# Asserts that the line at an index contains a string, ignoring case.
#
# Arguments:
#   1. index: Line index. A negative value counts back from the last line.
#   2. needle: String to search for.
#
# Globals:
#   lines: Lines captured by the last 'run' call.
##
assert_line_contains() {
  _line_assert_index_match 0 "literal" 0 "$@"
}

##
# Asserts that the line at an index contains a string, case-sensitively.
#
# Arguments:
#   1. index: Line index. A negative value counts back from the last line.
#   2. needle: String to search for.
#
# Globals:
#   lines: Lines captured by the last 'run' call.
##
assert_line_contains_case() {
  _line_assert_index_match 0 "literal" 1 "$@"
}

##
# Asserts that the line at an index does not contain a string, ignoring case.
#
# Arguments:
#   1. index: Line index. A negative value counts back from the last line.
#   2. needle: String to search for.
#
# Globals:
#   lines: Lines captured by the last 'run' call.
##
assert_line_not_contains() {
  _line_assert_index_match 1 "literal" 0 "$@"
}

##
# Asserts that the line at an index does not contain a string,
# case-sensitively.
#
# Arguments:
#   1. index: Line index. A negative value counts back from the last line.
#   2. needle: String to search for.
#
# Globals:
#   lines: Lines captured by the last 'run' call.
##
assert_line_not_contains_case() {
  _line_assert_index_match 1 "literal" 1 "$@"
}

##
## Line regular expression assertions.
##

##
# Asserts that the line at an index matches a regular expression, ignoring
# case.
#
# Arguments:
#   1. index: Line index. A negative value counts back from the last line.
#   2. needle: Extended regular expression to match.
#
# Globals:
#   lines: Lines captured by the last 'run' call.
##
assert_line_matches() {
  _line_assert_index_match 0 "regex" 0 "$@"
}

##
# Asserts that the line at an index matches a regular expression,
# case-sensitively.
#
# Arguments:
#   1. index: Line index. A negative value counts back from the last line.
#   2. needle: Extended regular expression to match.
#
# Globals:
#   lines: Lines captured by the last 'run' call.
##
assert_line_matches_case() {
  _line_assert_index_match 0 "regex" 1 "$@"
}

##
# Asserts that the line at an index does not match a regular expression,
# ignoring case.
#
# Arguments:
#   1. index: Line index. A negative value counts back from the last line.
#   2. needle: Extended regular expression to match.
#
# Globals:
#   lines: Lines captured by the last 'run' call.
##
assert_line_not_matches() {
  _line_assert_index_match 1 "regex" 0 "$@"
}

##
# Asserts that the line at an index does not match a regular expression,
# case-sensitively.
#
# Arguments:
#   1. index: Line index. A negative value counts back from the last line.
#   2. needle: Extended regular expression to match.
#
# Globals:
#   lines: Lines captured by the last 'run' call.
##
assert_line_not_matches_case() {
  _line_assert_index_match 1 "regex" 1 "$@"
}

##
## Line format assertions.
##

##
# Asserts that the line at an index matches a format string, ignoring case.
#
# Arguments:
#   1. index: Line index. A negative value counts back from the last line.
#   2. needle: Format string, see 'string_format_to_regex'.
#
# Globals:
#   lines: Lines captured by the last 'run' call.
##
assert_line_matches_format() {
  _line_assert_index_match 0 "format" 0 "$@"
}

##
# Asserts that the line at an index matches a format string, case-sensitively.
#
# Arguments:
#   1. index: Line index. A negative value counts back from the last line.
#   2. needle: Format string, see 'string_format_to_regex'.
#
# Globals:
#   lines: Lines captured by the last 'run' call.
##
assert_line_matches_format_case() {
  _line_assert_index_match 0 "format" 1 "$@"
}

##
# Asserts that the line at an index does not match a format string, ignoring
# case.
#
# Arguments:
#   1. index: Line index. A negative value counts back from the last line.
#   2. needle: Format string, see 'string_format_to_regex'.
#
# Globals:
#   lines: Lines captured by the last 'run' call.
##
assert_line_not_matches_format() {
  _line_assert_index_match 1 "format" 0 "$@"
}

##
# Asserts that the line at an index does not match a format string,
# case-sensitively.
#
# Arguments:
#   1. index: Line index. A negative value counts back from the last line.
#   2. needle: Format string, see 'string_format_to_regex'.
#
# Globals:
#   lines: Lines captured by the last 'run' call.
##
assert_line_not_matches_format_case() {
  _line_assert_index_match 1 "format" 1 "$@"
}

##
## Any line assertions.
##

##
# Asserts that some line equals a string.
#
# Arguments:
#   1. expected: String to compare against.
#
# Globals:
#   lines: Lines captured by the last 'run' call.
##
assert_any_line() {
  _line_assert_any_equal 0 "$@"
}

##
# Asserts that no line equals a string.
#
# Arguments:
#   1. expected: String to compare against.
#
# Globals:
#   lines: Lines captured by the last 'run' call.
##
assert_no_line() {
  _line_assert_any_equal 1 "$@"
}

##
## Any line containment assertions.
##

##
# Asserts that some line contains a string, ignoring case.
#
# Arguments:
#   1. needle: String to search for.
#
# Globals:
#   lines: Lines captured by the last 'run' call.
##
assert_any_line_contains() {
  _line_assert_any_match 0 "literal" 0 "$@"
}

##
# Asserts that some line contains a string, case-sensitively.
#
# Arguments:
#   1. needle: String to search for.
#
# Globals:
#   lines: Lines captured by the last 'run' call.
##
assert_any_line_contains_case() {
  _line_assert_any_match 0 "literal" 1 "$@"
}

##
# Asserts that no line contains a string, ignoring case.
#
# Arguments:
#   1. needle: String to search for.
#
# Globals:
#   lines: Lines captured by the last 'run' call.
##
assert_no_line_contains() {
  _line_assert_any_match 1 "literal" 0 "$@"
}

##
# Asserts that no line contains a string, case-sensitively.
#
# Arguments:
#   1. needle: String to search for.
#
# Globals:
#   lines: Lines captured by the last 'run' call.
##
assert_no_line_contains_case() {
  _line_assert_any_match 1 "literal" 1 "$@"
}

##
## Any line regular expression assertions.
##

##
# Asserts that some line matches a regular expression, ignoring case.
#
# Arguments:
#   1. needle: Extended regular expression to match.
#
# Globals:
#   lines: Lines captured by the last 'run' call.
##
assert_any_line_matches() {
  _line_assert_any_match 0 "regex" 0 "$@"
}

##
# Asserts that some line matches a regular expression, case-sensitively.
#
# Arguments:
#   1. needle: Extended regular expression to match.
#
# Globals:
#   lines: Lines captured by the last 'run' call.
##
assert_any_line_matches_case() {
  _line_assert_any_match 0 "regex" 1 "$@"
}

##
# Asserts that no line matches a regular expression, ignoring case.
#
# Arguments:
#   1. needle: Extended regular expression to match.
#
# Globals:
#   lines: Lines captured by the last 'run' call.
##
assert_no_line_matches() {
  _line_assert_any_match 1 "regex" 0 "$@"
}

##
# Asserts that no line matches a regular expression, case-sensitively.
#
# Arguments:
#   1. needle: Extended regular expression to match.
#
# Globals:
#   lines: Lines captured by the last 'run' call.
##
assert_no_line_matches_case() {
  _line_assert_any_match 1 "regex" 1 "$@"
}

##
## Any line format assertions.
##

##
# Asserts that some line matches a format string, ignoring case.
#
# Arguments:
#   1. needle: Format string, see 'string_format_to_regex'.
#
# Globals:
#   lines: Lines captured by the last 'run' call.
##
assert_any_line_matches_format() {
  _line_assert_any_match 0 "format" 0 "$@"
}

##
# Asserts that some line matches a format string, case-sensitively.
#
# Arguments:
#   1. needle: Format string, see 'string_format_to_regex'.
#
# Globals:
#   lines: Lines captured by the last 'run' call.
##
assert_any_line_matches_format_case() {
  _line_assert_any_match 0 "format" 1 "$@"
}

##
# Asserts that no line matches a format string, ignoring case.
#
# Arguments:
#   1. needle: Format string, see 'string_format_to_regex'.
#
# Globals:
#   lines: Lines captured by the last 'run' call.
##
assert_no_line_matches_format() {
  _line_assert_any_match 1 "format" 0 "$@"
}

##
# Asserts that no line matches a format string, case-sensitively.
#
# Arguments:
#   1. needle: Format string, see 'string_format_to_regex'.
#
# Globals:
#   lines: Lines captured by the last 'run' call.
##
assert_no_line_matches_format_case() {
  _line_assert_any_match 1 "format" 1 "$@"
}

##
## Line count assertions.
##

##
# Asserts the number of captured lines.
#
# Arguments:
#   1. expected: Number of lines to expect.
#
# Globals:
#   lines: Lines captured by the last 'run' call.
##
assert_line_count() {
  _line_assert_count 0 "$@"
}

##
# Asserts that the number of captured lines differs from a number.
#
# Arguments:
#   1. expected: Number of lines not to expect.
#
# Globals:
#   lines: Lines captured by the last 'run' call.
##
assert_line_count_not() {
  _line_assert_count 1 "$@"
}

##
## Line count containment assertions.
##

##
# Asserts how many lines contain a string, ignoring case.
#
# Arguments:
#   1. expected: Number of lines to expect.
#   2. needle: String to search for.
#
# Globals:
#   lines: Lines captured by the last 'run' call.
##
assert_line_count_contains() {
  _line_assert_count_match 0 "literal" 0 "$@"
}

##
# Asserts how many lines contain a string, case-sensitively.
#
# Arguments:
#   1. expected: Number of lines to expect.
#   2. needle: String to search for.
#
# Globals:
#   lines: Lines captured by the last 'run' call.
##
assert_line_count_contains_case() {
  _line_assert_count_match 0 "literal" 1 "$@"
}

##
# Asserts how many lines do not contain a string, ignoring case.
#
# Arguments:
#   1. expected: Number of lines to expect.
#   2. needle: String to search for.
#
# Globals:
#   lines: Lines captured by the last 'run' call.
##
assert_line_count_not_contains() {
  _line_assert_count_match 1 "literal" 0 "$@"
}

##
# Asserts how many lines do not contain a string, case-sensitively.
#
# Arguments:
#   1. expected: Number of lines to expect.
#   2. needle: String to search for.
#
# Globals:
#   lines: Lines captured by the last 'run' call.
##
assert_line_count_not_contains_case() {
  _line_assert_count_match 1 "literal" 1 "$@"
}

##
## Line count regular expression assertions.
##

##
# Asserts how many lines match a regular expression, ignoring case.
#
# Arguments:
#   1. expected: Number of lines to expect.
#   2. needle: Extended regular expression to match.
#
# Globals:
#   lines: Lines captured by the last 'run' call.
##
assert_line_count_matches() {
  _line_assert_count_match 0 "regex" 0 "$@"
}

##
# Asserts how many lines match a regular expression, case-sensitively.
#
# Arguments:
#   1. expected: Number of lines to expect.
#   2. needle: Extended regular expression to match.
#
# Globals:
#   lines: Lines captured by the last 'run' call.
##
assert_line_count_matches_case() {
  _line_assert_count_match 0 "regex" 1 "$@"
}

##
# Asserts how many lines do not match a regular expression, ignoring case.
#
# Arguments:
#   1. expected: Number of lines to expect.
#   2. needle: Extended regular expression to match.
#
# Globals:
#   lines: Lines captured by the last 'run' call.
##
assert_line_count_not_matches() {
  _line_assert_count_match 1 "regex" 0 "$@"
}

##
# Asserts how many lines do not match a regular expression, case-sensitively.
#
# Arguments:
#   1. expected: Number of lines to expect.
#   2. needle: Extended regular expression to match.
#
# Globals:
#   lines: Lines captured by the last 'run' call.
##
assert_line_count_not_matches_case() {
  _line_assert_count_match 1 "regex" 1 "$@"
}

##
## Line count format assertions.
##

##
# Asserts how many lines match a format string, ignoring case.
#
# Arguments:
#   1. expected: Number of lines to expect.
#   2. needle: Format string, see 'string_format_to_regex'.
#
# Globals:
#   lines: Lines captured by the last 'run' call.
##
assert_line_count_matches_format() {
  _line_assert_count_match 0 "format" 0 "$@"
}

##
# Asserts how many lines match a format string, case-sensitively.
#
# Arguments:
#   1. expected: Number of lines to expect.
#   2. needle: Format string, see 'string_format_to_regex'.
#
# Globals:
#   lines: Lines captured by the last 'run' call.
##
assert_line_count_matches_format_case() {
  _line_assert_count_match 0 "format" 1 "$@"
}

##
# Asserts how many lines do not match a format string, ignoring case.
#
# Arguments:
#   1. expected: Number of lines to expect.
#   2. needle: Format string, see 'string_format_to_regex'.
#
# Globals:
#   lines: Lines captured by the last 'run' call.
##
assert_line_count_not_matches_format() {
  _line_assert_count_match 1 "format" 0 "$@"
}

##
# Asserts how many lines do not match a format string, case-sensitively.
#
# Arguments:
#   1. expected: Number of lines to expect.
#   2. needle: Format string, see 'string_format_to_regex'.
#
# Globals:
#   lines: Lines captured by the last 'run' call.
##
assert_line_count_not_matches_format_case() {
  _line_assert_count_match 1 "format" 1 "$@"
}

##
## Matching.
##

##
# Resolves a line index into an offset into the captured lines.
#
# Arguments:
#   1. given: Line index. A negative value counts back from the last line, so
#      '-1' is the last one.
#
# Globals:
#   lines: Lines captured by the last 'run' call.
#
# Outputs:
#   STDOUT: The resolved offset.
##
_line_resolve_index() {
  local given="${1-}"

  case "${given#-}" in
    '' | *[!0-9]*)
      flunk "Line index '${given}' is not an integer."
      return 1
      ;;
  esac

  local total="${#lines[@]}"
  local index

  # Base 10 is explicit so that a zero-padded index is not read as octal.
  if [ "${given:0:1}" = "-" ]; then
    index=$((total - 10#${given#-}))
  else
    index=$((10#${given}))
  fi

  # An out-of-range index would otherwise compare against an empty string and
  # be reported as an ordinary mismatch.
  if [ "${index}" -lt 0 ] || [ "${index}" -ge "${total}" ]; then
    flunk "Line index '${given}' is out of range for output with $(_report_plural_lines "${total}")."
    return 1
  fi

  printf '%s\n' "${index}"
}

##
# Names a line by the offset it sits at and the index it was reached through.
#
# Arguments:
#   1. index: Index as it was given.
#   2. resolved: Offset the index resolved to.
#
# Outputs:
#   STDOUT: The label.
##
_line_label() {
  if [ "${1}" = "${2}" ]; then
    printf '%s\n' "${2}"
    return 0
  fi

  printf '%s (from index %s)\n' "${2}" "${1}"
}

##
# Prints the lines around one line, with that line marked.
#
# The mark overwrites the indent, so every line stays in the same column.
#
# Arguments:
#   1. index: Offset of the line to mark.
#
# Globals:
#   lines: Lines captured by the last 'run' call.
#
# Outputs:
#   STDOUT: The window of lines, one per line.
##
_line_context() {
  local index="${1}"
  local total="${#lines[@]}"
  local window=2

  local first=$((index - window))
  local last=$((index + window))

  [ "${first}" -lt 0 ] && first=0
  [ "${last}" -gt $((total - 1)) ] && last=$((total - 1))

  local width="${#last}"
  local i
  local marker

  for ((i = first; i <= last; i++)); do
    marker="  "
    [ "${i}" -eq "${index}" ] && marker="> "
    printf '%s%*d: %s\n' "${marker}" "${width}" "${i}" "${lines[i]}"
  done
}

##
# Names how a needle is read, as a participle for a failure report.
#
# Arguments:
#   1. mode: How the needle is read - 'literal', 'regex' or 'format'.
#   2. negate: '1' when the report is about the lines that do not match.
#
# Outputs:
#   STDOUT: The participle.
##
_line_participle() {
  local participle="containing"
  [ "${1}" != "literal" ] && participle="matching"

  if [ "${2}" = "1" ]; then
    printf 'not %s\n' "${participle}"
    return 0
  fi

  printf '%s\n' "${participle}"
}

##
# Validates a value given as a number of lines.
#
# Arguments:
#   1. count: Value to validate.
##
_line_validate_count() {
  case "${1-}" in
    '' | *[!0-9]*)
      flunk "Line count '${1-}' is not a non-negative integer."
      return 1
      ;;
  esac
}

##
# Lists the offsets of the lines a needle matches.
#
# Arguments:
#   1. negate: '1' to list the lines the needle does not match.
#   2. mode: How the needle is read - 'literal', 'regex' or 'format'.
#   3. case_sensitive: '1' to match case-sensitively, '0' to ignore case.
#   4. needle: String to search for.
#
# Globals:
#   lines: Lines captured by the last 'run' call.
#
# Outputs:
#   STDOUT: The matching offsets, separated by spaces.
##
_line_match_indices() {
  local negate="${1}"
  local mode="${2}"
  local case_sensitive="${3}"
  local needle="${4}"

  local pattern="${needle}"
  local pattern_mode="${mode}"

  if [ "${mode}" = "format" ]; then
    pattern="$(string_format_to_regex "${needle}")" || return 1
    pattern_mode="regex"
  fi

  # The empty string makes an unusable expression fail even when there are no
  # lines to match.
  local match_status=0
  string_match "" "${pattern}" "${pattern_mode}" "${case_sensitive}" "anywhere" || match_status=$?

  if [ "${match_status}" -eq 2 ]; then
    flunk "Invalid regular expression '${needle}'."
    return 1
  fi

  local total="${#lines[@]}"
  local matched=""
  local i

  for ((i = 0; i < total; i++)); do
    match_status=0
    string_match "${lines[i]}" "${pattern}" "${pattern_mode}" "${case_sensitive}" "anywhere" || match_status=$?

    if [ "${negate}" = "1" ]; then
      [ "${match_status}" -ne 0 ] && matched="${matched}${matched:+ }${i}"
    else
      [ "${match_status}" -eq 0 ] && matched="${matched}${matched:+ }${i}"
    fi
  done

  printf '%s\n' "${matched}"
}

##
# Lists the offsets of the lines equal to a string.
#
# Arguments:
#   1. expected: String to compare against.
#
# Globals:
#   lines: Lines captured by the last 'run' call.
#
# Outputs:
#   STDOUT: The matching offsets, separated by spaces.
##
_line_equal_indices() {
  local expected="${1}"
  local total="${#lines[@]}"
  local matched=""
  local i

  for ((i = 0; i < total; i++)); do
    [ "${lines[i]}" = "${expected}" ] && matched="${matched}${matched:+ }${i}"
  done

  printf '%s\n' "${matched}"
}

##
# Asserts that a needle matches the line at an index, reporting how on failure.
#
# Arguments:
#   1. negate: '1' to assert that the needle does not match.
#   2. mode: How the needle is read - 'literal', 'regex' or 'format'.
#   3. case_sensitive: '1' to match case-sensitively, '0' to ignore case.
#   4. index: Line index. A negative value counts back from the last line.
#   5. needle: String to search for.
#
# Globals:
#   lines: Lines captured by the last 'run' call.
##
_line_assert_index_match() {
  if [ "$#" -ne 5 ]; then
    flunk "A line index and a needle are required."
    return 1
  fi

  local negate="${1}"
  local mode="${2}"
  local case_sensitive="${3}"
  local given="${4}"
  local needle="${5}"

  local index
  index="$(_line_resolve_index "${given}")" || return 1

  local haystack="${lines[index]}"

  local pattern="${needle}"
  local pattern_mode="${mode}"

  if [ "${mode}" = "format" ]; then
    pattern="$(string_format_to_regex "${needle}")" || return 1
    pattern_mode="regex"
  fi

  local match_status=0
  string_match "${haystack}" "${pattern}" "${pattern_mode}" "${case_sensitive}" "anywhere" || match_status=$?

  if [ "${match_status}" -eq 2 ]; then
    flunk "Invalid regular expression '${needle}'."
    return 1
  fi

  if [ "${negate}" = "1" ]; then
    [ "${match_status}" -ne 0 ] && return 0
  else
    [ "${match_status}" -eq 0 ] && return 0
  fi

  local noun
  noun="$(_string_needle_noun "${mode}")"

  local verb="contain"
  local verb_third_person="contains"

  if [ "${mode}" != "literal" ]; then
    verb="match"
    verb_third_person="matches"
  fi

  local title
  if [ "${negate}" = "1" ]; then
    title="Line ${verb_third_person} ${noun}, but should not"
  else
    title="Line does not ${verb} ${noun}"
  fi

  local opposite_status=0
  string_match "${haystack}" "${pattern}" "${pattern_mode}" $((1 - case_sensitive)) "anywhere" || opposite_status=$?

  local opposite_outcome=""
  if [ "${opposite_status}" -ne "${match_status}" ]; then
    opposite_outcome="matches"
    [ "${opposite_status}" -eq 0 ] || opposite_outcome="does not match"
  fi

  local -a footer=()
  mapfile -t footer < <(_string_match_rows "${mode}" "${case_sensitive}" "${opposite_outcome}")

  format_error "${title}" "line" "$(_line_label "${given}" "${index}")" "${noun}" "${needle}" "${footer[@]}" "context" "$(_line_context "${index}")" | flunk
}

##
# Asserts that the line at an index equals a string, reporting it on failure.
#
# Arguments:
#   1. negate: '1' to assert that the line does not equal the string.
#   2. index: Line index. A negative value counts back from the last line.
#   3. expected: String to compare against.
#
# Globals:
#   lines: Lines captured by the last 'run' call.
##
_line_assert_index_equal() {
  if [ "$#" -ne 3 ]; then
    flunk "A line index and a string are required."
    return 1
  fi

  local negate="${1}"
  local given="${2}"
  local expected="${3}"

  local index
  index="$(_line_resolve_index "${given}")" || return 1

  local equal=0
  [ "${lines[index]}" = "${expected}" ] || equal=1

  if [ "${negate}" = "1" ]; then
    [ "${equal}" -ne 0 ] && return 0
  else
    [ "${equal}" -eq 0 ] && return 0
  fi

  local title
  local -a rows=("line" "$(_line_label "${given}" "${index}")")

  # A failed comparison reports both values. In a negated one they are equal, so
  # only 1 is reported.
  if [ "${negate}" = "1" ]; then
    title="Line equals string, but should not"
    rows+=("string" "${expected}")
  else
    title="Line does not equal string"
    rows+=("expected" "${expected}" "actual" "${lines[index]}")
  fi

  rows+=("context" "$(_line_context "${index}")")

  format_error "${title}" "${rows[@]}" | flunk
}

##
# Asserts that some or no line matches a needle, reporting how on failure.
#
# Arguments:
#   1. negate: '1' to assert that no line matches, '0' that some does.
#   2. mode: How the needle is read - 'literal', 'regex' or 'format'.
#   3. case_sensitive: '1' to match case-sensitively, '0' to ignore case.
#   4. needle: String to search for.
#
# Globals:
#   lines: Lines captured by the last 'run' call.
##
_line_assert_any_match() {
  if [ "$#" -ne 4 ]; then
    flunk "A needle is required."
    return 1
  fi

  local negate="${1}"
  local mode="${2}"
  local case_sensitive="${3}"
  local needle="${4}"

  local matched
  matched="$(_line_match_indices 0 "${mode}" "${case_sensitive}" "${needle}")" || return 1

  # shellcheck disable=SC2206
  local -a indices=(${matched})

  if [ "${negate}" = "1" ]; then
    [ "${#indices[@]}" -eq 0 ] && return 0
  else
    [ "${#indices[@]}" -gt 0 ] && return 0
  fi

  local opposite
  opposite="$(_line_match_indices 0 "${mode}" $((1 - case_sensitive)) "${needle}")" || return 1

  # shellcheck disable=SC2206
  local -a opposite_indices=(${opposite})

  local opposite_outcome=""
  if [ "${negate}" = "1" ]; then
    [ "${#opposite_indices[@]}" -eq 0 ] && opposite_outcome="does not match"
  else
    [ "${#opposite_indices[@]}" -gt 0 ] && opposite_outcome="matches"
  fi

  local noun
  noun="$(_string_needle_noun "${mode}")"

  local participle
  participle="$(_line_participle "${mode}" 0)"

  local title
  if [ "${negate}" = "1" ]; then
    title="Output has a line ${participle} ${noun}, but should not"
  else
    title="Output has no line ${participle} ${noun}"
  fi

  local -a footer=()
  mapfile -t footer < <(_string_match_rows "${mode}" "${case_sensitive}" "${opposite_outcome}")

  local -a rows=("${noun}" "${needle}" "${footer[@]}")

  if [ "${#indices[@]}" -gt 0 ]; then
    rows+=("context" "$(_line_context "${indices[0]}")")
  fi

  format_error "${title}" "${rows[@]}" | flunk
}

##
# Asserts that some or no line equals a string, reporting it on failure.
#
# Arguments:
#   1. negate: '1' to assert that no line equals it, '0' that some does.
#   2. expected: String to compare against.
#
# Globals:
#   lines: Lines captured by the last 'run' call.
##
_line_assert_any_equal() {
  if [ "$#" -ne 2 ]; then
    flunk "A string is required."
    return 1
  fi

  local negate="${1}"
  local expected="${2}"

  local matched
  matched="$(_line_equal_indices "${expected}")"

  # shellcheck disable=SC2206
  local -a indices=(${matched})

  if [ "${negate}" = "1" ]; then
    [ "${#indices[@]}" -eq 0 ] && return 0
  else
    [ "${#indices[@]}" -gt 0 ] && return 0
  fi

  local title
  if [ "${negate}" = "1" ]; then
    title="Output has a line equal to string, but should not"
  else
    title="Output has no line equal to string"
  fi

  local -a rows=("string" "${expected}")

  if [ "${#indices[@]}" -gt 0 ]; then
    rows+=("context" "$(_line_context "${indices[0]}")")
  fi

  format_error "${title}" "${rows[@]}" | flunk
}

##
# Asserts the number of captured lines, reporting the tally on failure.
#
# Arguments:
#   1. negate: '1' to assert that the number differs.
#   2. expected: Number of lines to expect.
#
# Globals:
#   lines: Lines captured by the last 'run' call.
##
_line_assert_count() {
  if [ "$#" -ne 2 ]; then
    flunk "A line count is required."
    return 1
  fi

  local negate="${1}"
  local expected="${2}"

  _line_validate_count "${expected}" || return 1

  local total="${#lines[@]}"

  if [ "${negate}" = "1" ]; then
    [ "${total}" -ne "${expected}" ] && return 0

    format_error "Output has the given number of lines, but should not" "line count" "${total}" | flunk
    return 1
  fi

  [ "${total}" -eq "${expected}" ] && return 0

  format_error "Output does not have the expected number of lines" "expected" "${expected}" "actual" "${total}" | flunk
}

##
# Asserts how many lines a needle matches, reporting the tally on failure.
#
# Arguments:
#   1. negate: '1' to count the lines the needle does not match.
#   2. mode: How the needle is read - 'literal', 'regex' or 'format'.
#   3. case_sensitive: '1' to match case-sensitively, '0' to ignore case.
#   4. expected: Number of lines to expect.
#   5. needle: String to search for.
#
# Globals:
#   lines: Lines captured by the last 'run' call.
##
_line_assert_count_match() {
  if [ "$#" -ne 5 ]; then
    flunk "A line count and a needle are required."
    return 1
  fi

  local negate="${1}"
  local mode="${2}"
  local case_sensitive="${3}"
  local expected="${4}"
  local needle="${5}"

  _line_validate_count "${expected}" || return 1

  local matched
  matched="$(_line_match_indices "${negate}" "${mode}" "${case_sensitive}" "${needle}")" || return 1

  # shellcheck disable=SC2206
  local -a indices=(${matched})
  local actual="${#indices[@]}"

  [ "${actual}" -eq "${expected}" ] && return 0

  local opposite
  opposite="$(_line_match_indices "${negate}" "${mode}" $((1 - case_sensitive)) "${needle}")" || return 1

  # shellcheck disable=SC2206
  local -a opposite_indices=(${opposite})

  # Lines can match under both case settings, so only the count is compared.
  local opposite_outcome=""
  [ "${#opposite_indices[@]}" -eq "${expected}" ] && opposite_outcome="passes"

  local noun
  noun="$(_string_needle_noun "${mode}")"

  local participle
  participle="$(_line_participle "${mode}" "${negate}")"

  local -a footer=()
  mapfile -t footer < <(_string_match_rows "${mode}" "${case_sensitive}" "${opposite_outcome}")

  format_error "Output does not have the expected number of lines ${participle} ${noun}" \
    "${noun}" "${needle}" \
    "${footer[@]}" \
    "expected" "${expected}" \
    "actual" "${actual}" | flunk
}
