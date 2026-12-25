#!/usr/bin/env bats
#
# Tests for string assertions.
#
# shellcheck disable=SC2129

load _test_helper

@test "assert_string_contains" {
  assert_string_contains "some needle in a haystack" "needle"
  assert_string_contains "some n[ee]dle in a haystack" "n[ee]dle"
  assert_string_contains "some NEEDLE in a haystack" "needle"
  assert_string_contains $'first line\nsecond line' $'line\nsecond'
  assert_string_contains $'xx\r\nalpha\r\nbeta\r\nyy' $'alpha\nbeta'

  run assert_string_contains "some ne edle in a haystack" "needle"
  assert_failure
  run assert_string_contains $'first line\nsecond line' $'\r'
  assert_failure
}

@test "assert_string_contains_case" {
  assert_string_contains_case "some needle in a haystack" "needle"
  assert_string_contains_case "some n[ee]dle in a haystack" "n[ee]dle"

  run assert_string_contains_case "some NEEDLE in a haystack" "needle"
  assert_failure
  run assert_string_contains_case "some ne edle in a haystack" "needle"
  assert_failure
}

@test "assert_string_not_contains" {
  assert_string_not_contains "some needle in a haystack" "otherneedle"
  assert_string_not_contains "some n[ee]dle in a haystack" "othern[ee]dle"
  assert_string_not_contains $'first line\nsecond line' $'\r'

  run assert_string_not_contains "some needle in a haystack" "needle"
  assert_failure
  run assert_string_not_contains "some n[ee]dle in a haystack" "n[ee]dle"
  assert_failure
  run assert_string_not_contains "some NEEDLE in a haystack" "needle"
  assert_failure
  run assert_string_not_contains $'first line\r\nsecond line' $'line\nsecond'
  assert_failure
}

@test "assert_string_not_contains_case" {
  assert_string_not_contains_case "some needle in a haystack" "otherneedle"
  assert_string_not_contains_case "some NEEDLE in a haystack" "needle"

  run assert_string_not_contains_case "some needle in a haystack" "needle"
  assert_failure
}

@test "assert_string_matches" {
  assert_string_matches "some needle 42" 'needle [0-9]+'
  assert_string_matches "some NEEDLE 42" 'needle [0-9]+'
  assert_string_matches "some needle" '^some'
  assert_string_matches "some needle" 'needle$'
  assert_string_matches $'alpha\r\nbeta' $'^alpha\nbeta$'

  # The anchors apply to the whole string, not to each of its lines.
  run assert_string_matches $'first\nsecond' '^second'
  assert_failure

  run assert_string_matches "some needle" 'needle [0-9]+'
  assert_failure
  run assert_string_matches "b" $'a\r?b'
  assert_failure
}

@test "assert_string_matches_case" {
  assert_string_matches_case "some needle 42" 'needle [0-9]+'

  run assert_string_matches_case "some NEEDLE 42" 'needle [0-9]+'
  assert_failure
  run assert_string_matches_case "some needle" 'needle [0-9]+'
  assert_failure
}

@test "assert_string_not_matches" {
  assert_string_not_matches "some needle" 'needle [0-9]+'
  assert_string_not_matches $'first\nsecond' '^second'
  assert_string_not_matches $'first\nsecond' $'\r$'

  run assert_string_not_matches "some needle 42" 'needle [0-9]+'
  assert_failure
  run assert_string_not_matches "some NEEDLE 42" 'needle [0-9]+'
  assert_failure
  run assert_string_not_matches $'alpha\r\nbeta' $'^alpha\nbeta$'
  assert_failure
}

@test "assert_string_not_matches_case" {
  assert_string_not_matches_case "some needle" 'needle [0-9]+'
  assert_string_not_matches_case "some NEEDLE 42" 'needle [0-9]+'

  run assert_string_not_matches_case "some needle 42" 'needle [0-9]+'
  assert_failure
}

@test "assert_string_matches_format" {
  assert_string_matches_format "Deleted 12 files in 0.5s" "Deleted %d files in %fs"
  assert_string_matches_format "DELETED 12 files" "Deleted %d files"
  assert_string_matches_format "user alex logged in" "user %s logged in"
  assert_string_matches_format "100% done" "100%% done"

  run assert_string_matches_format "Deleted some files" "Deleted %d files"
  assert_failure
}

@test "assert_string_matches_format_case" {
  assert_string_matches_format_case "Deleted 12 files" "Deleted %d files"

  run assert_string_matches_format_case "DELETED 12 files" "Deleted %d files"
  assert_failure
  run assert_string_matches_format_case "Deleted some files" "Deleted %d files"
  assert_failure
}

@test "assert_string_not_matches_format" {
  assert_string_not_matches_format "Deleted some files" "Deleted %d files"

  run assert_string_not_matches_format "Deleted 12 files" "Deleted %d files"
  assert_failure
  run assert_string_not_matches_format "DELETED 12 files" "Deleted %d files"
  assert_failure
}

@test "assert_string_not_matches_format_case" {
  assert_string_not_matches_format_case "Deleted some files" "Deleted %d files"
  assert_string_not_matches_format_case "DELETED 12 files" "Deleted %d files"

  run assert_string_not_matches_format_case "Deleted 12 files" "Deleted %d files"
  assert_failure
}

@test "assert_string_starts_with" {
  assert_string_starts_with "some needle" "some"
  assert_string_starts_with "some needle" "SOME"

  # The anchor applies to the whole string, not to each of its lines.
  assert_string_starts_with $'first\nsecond' "first"

  run assert_string_starts_with "some needle" "needle"
  assert_failure
  run assert_string_starts_with $'first\nsecond' "second"
  assert_failure
}

@test "assert_string_starts_with_case" {
  assert_string_starts_with_case "some needle" "some"

  run assert_string_starts_with_case "some needle" "SOME"
  assert_failure
  run assert_string_starts_with_case "some needle" "needle"
  assert_failure
}

@test "assert_string_not_starts_with" {
  assert_string_not_starts_with "some needle" "needle"
  assert_string_not_starts_with $'first\nsecond' "second"

  run assert_string_not_starts_with "some needle" "some"
  assert_failure
  run assert_string_not_starts_with "some needle" "SOME"
  assert_failure
}

@test "assert_string_not_starts_with_case" {
  assert_string_not_starts_with_case "some needle" "needle"
  assert_string_not_starts_with_case "some needle" "SOME"

  run assert_string_not_starts_with_case "some needle" "some"
  assert_failure
}

@test "assert_string_ends_with" {
  assert_string_ends_with "some needle" "needle"
  assert_string_ends_with "some needle" "NEEDLE"

  # The anchor applies to the whole string, not to each of its lines.
  assert_string_ends_with $'first\nsecond' "second"

  run assert_string_ends_with "some needle" "some"
  assert_failure
  run assert_string_ends_with $'first\nsecond' "first"
  assert_failure
}

@test "assert_string_ends_with_case" {
  assert_string_ends_with_case "some needle" "needle"

  run assert_string_ends_with_case "some needle" "NEEDLE"
  assert_failure
  run assert_string_ends_with_case "some needle" "some"
  assert_failure
}

@test "assert_string_not_ends_with" {
  assert_string_not_ends_with "some needle" "some"
  assert_string_not_ends_with $'first\nsecond' "first"

  run assert_string_not_ends_with "some needle" "needle"
  assert_failure
  run assert_string_not_ends_with "some needle" "NEEDLE"
  assert_failure
}

@test "assert_string_not_ends_with_case" {
  assert_string_not_ends_with_case "some needle" "some"
  assert_string_not_ends_with_case "some needle" "NEEDLE"

  run assert_string_not_ends_with_case "some needle" "needle"
  assert_failure
}

@test "assert_equal" {
  assert_equal 1 1
  assert_equal $'first\r\nsecond' $'first\r\nsecond'

  run assert_equal 1 2
  assert_failure

  # Equality compares bytes, so CRLF text does not equal its LF counterpart.
  run assert_equal $'first\nsecond' $'first\r\nsecond'
  assert_failure
}

@test "assert_empty" {
  assert_empty ""

  run assert_empty "something"
  assert_failure
}

@test "assert_not_empty" {
  assert_not_empty "something"

  run assert_not_empty ""
  assert_failure
}

@test "string_random" {
  run string_random
  assert_success
  assert_equal 8 "${#output}"
  assert_empty "${output//[a-zA-Z0-9]/}"

  run string_random 16
  assert_success
  assert_equal 16 "${#output}"
  assert_empty "${output//[a-zA-Z0-9]/}"

  # A zero-padded length would be read as octal by the arithmetic loop.
  run string_random 08
  assert_success
  assert_equal 8 "${#output}"

  run string_random "abc"
  assert_failure
  assert_output_contains "Length must be a non-negative integer."
}

@test "string_match" {
  run string_match "some needle" "NEEDLE" "literal" 0 "anywhere"
  assert_success
  run string_match "some needle" "NEEDLE" "literal" 1 "anywhere"
  assert_equal 1 "${status}"

  run string_match "some needle" "some" "literal" 1 "start"
  assert_success
  run string_match "some needle" "needle" "literal" 1 "start"
  assert_equal 1 "${status}"

  run string_match "some needle" "needle" "literal" 1 "end"
  assert_success
  run string_match "some needle" "some" "literal" 1 "end"
  assert_equal 1 "${status}"

  run string_match "some needle 42" 'needle [0-9]+' "regex" 1 "anywhere"
  assert_success
  run string_match "some needle" 'needle [0-9]+' "regex" 1 "anywhere"
  assert_equal 1 "${status}"

  run string_match "some needle" 'SOME' "regex" 0 "start"
  assert_success
  run string_match "some needle" 'SOME' "regex" 1 "start"
  assert_equal 1 "${status}"

  run string_match "some needle" 'NEEDLE' "regex" 0 "end"
  assert_success
  run string_match "some needle" 'NEEDLE' "regex" 1 "end"
  assert_equal 1 "${status}"

  run string_match "some needle" "[" "regex" 1 "anywhere"
  assert_equal 2 "${status}"
}

@test "string_match leaves the shell's case matching option alone" {
  local was_set

  shopt -u nocasematch
  string_match "some needle" "absent" "literal" 0 "anywhere" || true
  was_set=0
  if shopt -q nocasematch; then was_set=1; fi
  assert_equal 0 "${was_set}"

  shopt -s nocasematch
  string_match "some needle" "absent" "literal" 1 "anywhere" || true
  was_set=0
  if shopt -q nocasematch; then was_set=1; fi
  assert_equal 1 "${was_set}"

  shopt -u nocasematch
}

@test "string_match reads CRLF line endings as LF unless the needle holds a CR" {
  run string_match $'first\r\nsecond' $'first\nsecond' "literal" 1 "anywhere"
  assert_success
  run string_match $'FIRST\r\nsecond' $'first\nsecond' "literal" 0 "anywhere"
  assert_success
  run string_match $'first\r\nsecond' $'^first\nsecond$' "regex" 1 "anywhere"
  assert_success
  run string_match $'first\r\nsecond\r\n' $'second\n' "literal" 1 "end"
  assert_success

  # Command substitution strips the final LF of a CRLF value, leaving its CR.
  run string_match $'first\r\nsecond\r' "second" "literal" 1 "end"
  assert_success
  run string_match $'first\r\nsecond\r' 'second$' "regex" 1 "anywhere"
  assert_success

  # A line break survives the fold, and a CR outside a line ending is text.
  run string_match $'first\r\nsecond' "firstsecond" "literal" 1 "anywhere"
  assert_equal 1 "${status}"
  run string_match $'50%\r100%' "50%100%" "literal" 1 "anywhere"
  assert_equal 1 "${status}"

  # A needle that holds a CR is matched byte for byte.
  run string_match $'first\r\nsecond' $'\r' "literal" 1 "anywhere"
  assert_success
  run string_match $'first\nsecond' $'\r' "literal" 1 "anywhere"
  assert_equal 1 "${status}"
  run string_match $'first\nsecond' $'first\r\nsecond' "literal" 1 "anywhere"
  assert_equal 1 "${status}"
  run string_match $'xxa\rbyy' $'a\rb' "literal" 1 "anywhere"
  assert_success
  run string_match "xxabyy" $'a\rb' "literal" 1 "anywhere"
  assert_equal 1 "${status}"

  # An expression that names a CR is compiled as written.
  run string_match $'first\r' $'\r$' "regex" 1 "anywhere"
  assert_success
  run string_match $'first\nsecond' $'\r$' "regex" 1 "anywhere"
  assert_equal 1 "${status}"
  run string_match "b" $'a\r?b' "regex" 1 "anywhere"
  assert_equal 1 "${status}"
  run string_match "some text" $'^[^\r]*$' "regex" 1 "anywhere"
  assert_success
}

@test "string_match keeps each conditional on 1 trace line in literal mode" {
  local trace="${BATS_TEST_TMPDIR}/trace.log"
  local haystack=$'HAYSTACK1\r\nHAYSTACK2\r\nHAYSTACK3\r'

  trace_run "${trace}" string_match "${haystack}" "haystack1" "literal" 0 "start"
  trace_run "${trace}" string_match "${haystack}" "HAYSTACK3" "literal" 1 "end"
  trace_run "${trace}" string_match "${haystack}" $'HAYSTACK2\nHAYSTACK3' "literal" 1 "anywhere"
  trace_run "${trace}" string_match "${haystack}" $'HAYSTACK2\r\nHAYSTACK3' "literal" 0 "anywhere"
  trace_run "${trace}" string_match "${haystack}" $'ABSENT\nHAYSTACK3' "literal" 1 "anywhere"

  assert_trace_single_line "${trace}" '+ string_match '
}

@test "string_format_to_regex" {
  run string_format_to_regex "Deleted %d files"
  assert_success
  assert_equal 'Deleted [0-9]+ files' "${output}"

  run string_format_to_regex "took %fs"
  assert_success
  assert_equal 'took [0-9]+(\.[0-9]+)?s' "${output}"

  run string_format_to_regex "user %s logged in"
  assert_success
  assert_equal 'user [^[:space:]]+ logged in' "${output}"

  run string_format_to_regex "100%% done"
  assert_success
  assert_equal '100% done' "${output}"

  # shellcheck disable=SC1003,SC2016
  run string_format_to_regex '.|$()[]{}?+*^\'
  assert_success
  # shellcheck disable=SC1003
  assert_equal '\.\|\$\(\)\[\]\{\}\?\+\*\^\\' "${output}"

  run string_format_to_regex ""
  assert_success
  assert_equal "" "${output}"

  run string_format_to_regex "%z"
  assert_failure
  assert_output_contains "Unknown format placeholder '%z'. Use '%d', '%f', '%s' or '%%'."

  run string_format_to_regex "100%"
  assert_failure
  assert_output_contains "Unknown format placeholder '%'."
}

@test "string_strip_ansi" {
  local esc=$'\033'
  local bel=$'\a'
  local st=$'\033\\'

  declare -a TEST_CASES=(
    # Text without sequences.
    "" ""
    "plain [31m text" "plain [31m text"
    $'first\n\n  second\t\\n\r\n' $'first\n\n  second\t\\n\r\n'
    # Colours.
    "${esc}[31mred${esc}[0m" "red"
    "a${esc}[mb${esc}[1;38;5;208mc${esc}[38:2::255:100:0md" "abcd"
    "a${esc}[31m${esc}[1m${esc}[4mb" "ab"
    $'\033[31mfirst\nsecond\033[0m\n' $'first\nsecond\n'
    # Cursor movement, erasing and modes.
    "a${esc}[2Jb${esc}[10;20Hc${esc}[Kd${esc}[?25le" "abcde"
    "a${esc}[1 qb${esc}[!pc${esc}[200~d${esc}[3@e" "abcde"
    # Window titles.
    "a${esc}]0;My title${bel}b${esc}]2;My title${st}c" "abc"
    "a${esc}kMy title${st}b" "ab"
    # Hyperlinks.
    "a ${esc}]8;;https://example.com/?a=1&b=[2]${st}link${esc}]8;;${st} b" "a link b"
    "a ${esc}]8;id=1;https://example.com${bel}link${esc}]8;;${bel} b" "a link b"
    # Other control strings, where BEL is data.
    "a${esc}P1\$r0m${bel}x${st}b${esc}_data${st}c${esc}^data${st}d${esc}Xdata${st}e" "abcde"
    # Short escapes.
    "a${esc}(Bb${esc}7c${esc}8d${esc}=e${esc}cf${esc}#8g${st}h" "abcdefgh"
    # Multi-byte characters.
    "${esc}[32m✓${esc}[0m café ${esc}[1m日本語${esc}[0m 🎉" "✓ café 日本語 🎉"
    "é${esc}]0;título 日本${bel}ü" "éü"
    # Incomplete sequences.
    "a${esc}" "a${esc}"
    "a${esc}[" "a${esc}["
    "a${esc}[31" "a${esc}[31"
    "a${esc}[31é" "a${esc}[31é"
    "a${esc}(" "a${esc}("
    "a${esc}éb" "a${esc}éb"
    "a${esc}]0;title" "a${esc}]0;title"
    "a${esc}]0;title${esc}[31mb" "a${esc}]0;titleb"
    "a${esc}${esc}[31mb" "a${esc}b"
  )

  local i
  local actual

  for ((i = 0; i < ${#TEST_CASES[@]}; i += 2)); do
    # The marker keeps trailing newlines out of reach of the substitution.
    actual="$(string_strip_ansi "${TEST_CASES[i]}" && printf 'x')"
    assert_equal "${TEST_CASES[i + 1]}"$'\n'"x" "${actual}"
  done
}

@test "string_strip_ansi reads STDIN when no string is given" {
  run string_strip_ansi <<<$'\033[31mred\033[0m\ntext'
  assert_success
  assert_equal $'red\ntext' "${output}"

  # The text keeps exactly the trailing newlines it had.
  local actual
  actual="$(printf '\033[31mred\033[0m\n\n\n' | string_strip_ansi && printf 'x')"
  assert_equal $'red\n\n\nx' "${actual}"
  actual="$(printf '\033[31mred\033[0m' | string_strip_ansi && printf 'x')"
  assert_equal 'redx' "${actual}"

  run string_strip_ansi "" <<<"unread"
  assert_success
  assert_empty "${output}"
}

@test "string_strip_ansi keeps each conditional on 1 trace line" {
  local trace="${BATS_TEST_TMPDIR}/trace.log"

  trace_run "${trace}" string_strip_ansi $'\033[31mfirst\nsecond\033]0;a\nb\033\\third\nfourth\033' >/dev/null

  assert_trace_single_line "${trace}" '+ string_strip_ansi '
}

@test "_string_assert_match" {
  # A needle spelled like an option is matched as text.
  assert_string_contains "the --regex option" "--regex"
  assert_string_contains "some -- text" "--"

  run assert_string_contains "some needle"
  assert_failure
  assert_output_contains "A haystack and a needle are required."

  run assert_string_contains "some needle" "needle" "extra"
  assert_failure
  assert_output_contains "A haystack and a needle are required."

  run assert_string_matches "some needle" "["
  assert_failure
  assert_output_contains "Invalid regular expression '['."

  # An unusable expression is an error, so the negated form fails on it too.
  run assert_string_not_matches "some needle" "["
  assert_failure
  assert_output_contains "Invalid regular expression '['."

  run assert_string_matches_format "some needle" "%z"
  assert_failure
  assert_output_contains "Unknown format placeholder '%z'."
}

@test "Failure report describes the match under the opposite case setting" {
  # A negated bracket expression can match only when case is respected.
  run assert_string_matches "A" '^[^a]$'
  assert_failure
  assert_output_contains "it matches with the '_case' suffix"

  run assert_string_not_matches_case "A" '^[^a]$'
  assert_failure
  assert_output_contains "it does not match without the '_case' suffix"

  run printf 'A\n'
  run assert_line_matches 0 '^[^a]$'
  assert_failure
  assert_output_contains "it matches with the '_case' suffix"

  run printf 'A\n'
  run assert_any_line_matches '^[^a]$'
  assert_failure
  assert_output_contains "it matches with the '_case' suffix"

  mkdir "${BATS_TEST_TMPDIR}/tree"
  printf 'A' >"${BATS_TEST_TMPDIR}/tree/file.txt"
  run assert_dir_matches "${BATS_TEST_TMPDIR}/tree" '^[^a]$'
  assert_failure
  assert_output_contains "it matches with the '_case' suffix"
}

# A report carries the string it was given, so each case clears the capture the
# previous 'run' left behind. Otherwise the text of an earlier failure could
# satisfy a later assertion.
@test "Failure report names the match mode and the case sensitivity" {
  output=""
  run assert_string_contains_case "some text" "SOME"
  assert_failure
  assert_output_contains "-- String does not contain substring --
string     : some text
substring  : SOME
match mode : literal
case       : sensitive
note       : it matches without the '_case' suffix
--"

  output=""
  run assert_string_not_contains "some text" "SOME"
  assert_failure
  assert_output_contains "-- String contains substring, but should not --"
  assert_output_contains "case       : insensitive"
  assert_output_contains "note       : it does not match with the '_case' suffix"

  # Case did not decide the outcome, so it is not called out.
  output=""
  run assert_string_contains "some text" "absent"
  assert_failure
  assert_output_contains "case       : insensitive"
  assert_output_not_contains "note"

  output=""
  run assert_string_matches "some text" '^absent'
  assert_failure
  assert_output_contains "-- String does not match regular expression --"
  assert_output_contains "regular expression : ^absent"
  assert_output_contains "match mode         : regex"

  output=""
  run assert_string_not_matches "some text" '^some'
  assert_failure
  assert_output_contains "-- String matches regular expression, but should not --"

  output=""
  run assert_string_matches_format "Deleted some files" "Deleted %d files"
  assert_failure
  assert_output_contains "-- String does not match format --"
  assert_output_contains "format     : Deleted %d files"
  assert_output_contains "match mode : format"

  output=""
  run assert_string_starts_with "some text" "text"
  assert_failure
  assert_output_contains "-- String does not start with substring --"

  output=""
  run assert_string_not_starts_with "some text" "some"
  assert_failure
  assert_output_contains "-- String starts with substring, but should not --"

  output=""
  run assert_string_ends_with "some text" "some"
  assert_failure
  assert_output_contains "-- String does not end with substring --"

  output=""
  run assert_string_not_ends_with "some text" "text"
  assert_failure
  assert_output_contains "-- String ends with substring, but should not --"
}

@test "A multi-line string is reported as a block rather than in the title" {
  output=""
  run assert_string_contains $'first line\nsecond line' "absent"
  assert_failure
  assert_output_contains "-- String does not contain substring --
string (2 lines):
first line
second line
substring (1 line):
absent"
}
