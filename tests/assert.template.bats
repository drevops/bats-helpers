#!/usr/bin/env bats
#
# Tests for template assertions.
#
# shellcheck disable=SC2030,SC2031,SC2034

load _test_helper

##
# Asserts whether a string equals a template.
#
# Arguments:
#   1. string: String to compare.
#   2. template: Template to compare with.
#
# Outputs:
#   STDOUT: 'equal' or 'different'. Any other failure prints its message.
##
template_verdict() {
  local report

  if report="$(assert_string_equals_template "${1}" "${2}" 2>&1)"; then
    echo "equal"
    return
  fi

  case "${report}" in
    *"String does not equal template"*) echo "different" ;;
    *) printf '%s\n' "${report}" ;;
  esac
}

@test "assert_output_equals_template" {
  run printf 'Reading config\nDeleted 12 files\nDone\n'
  assert_output_equals_template $'Reading config\nDeleted %d files (format)\nDone'

  run printf 'Reading config\nDeleted 12 files\nDone\n'
  assert_output_equals_template <<'TEMPLATE'
Reading config
Deleted [0-9]+ files (regex)
Done
TEMPLATE

  run printf 'Reading config\nDeleted no files\nDone\n'
  run assert_output_equals_template $'Reading config\nDeleted %d files (format)\nDone'
  assert_failure
  assert_output_contains_case "Output does not equal template"

  # An unreadable STDIN is not an empty template.
  output=""
  # shellcheck disable=SC2329
  cat() { return 1; }
  run assert_output_equals_template
  unset -f cat
  assert_failure
  assert_output_contains_case "Unable to read the template from STDIN."

  run assert_output_equals_template "one" "two"
  assert_failure
  assert_output_contains_case "A single template is required."
}

@test "assert_stderr_equals_template" {
  bats_require_minimum_version 1.13.0

  run --separate-stderr bash -c 'echo out; echo "took 5 ms" >&2'
  assert_stderr_equals_template "took %d ms (format)"

  run --separate-stderr bash -c 'echo out; echo "took 5 ms" >&2'
  assert_stderr_equals_template <<<"took %d ms (format)"

  run --separate-stderr bash -c 'echo out; echo "took long" >&2'
  run assert_stderr_equals_template "took %d ms (format)"
  assert_failure
  assert_output_contains_case "-- Stderr does not equal template --
expected : took %d ms (format)
actual   : took long
--"

  unset stderr
  run assert_stderr_equals_template "took %d ms (format)"
  assert_failure
  assert_output_contains_case "--separate-stderr"
}

@test "assert_string_equals_template" {
  assert_string_equals_template "took 5 ms" "took %d ms (format)"

  run assert_string_equals_template "took 5 s" "took %d ms (format)"
  assert_failure
  assert_output_contains_case "String does not equal template"

  run assert_string_equals_template "value"
  assert_failure
  assert_output_contains_case "A string and a template are required."
}

@test "Template lines" {
  declare -a TEST_CASES=(
    # Lines without a marker are literal.
    $'a.c\n[x]*' $'a.c\n[x]*' "equal"
    "abc" "a.c" "different"
    "Value" "value" "different"
    "a%d" "a%d" "equal"
    $'one\ntwo' "one" "different"
    "one" $'one\ntwo' "different"
    "" "" "equal"
    $'one\n' "one" "different"
    $'one\n\ntwo' $'one\n\ntwo' "equal"

    # A pattern covers its whole line and is case-sensitive.
    "in 1.5s" "in %fs (format)" "equal"
    "100% of 3" "100%% of %d (format)" "equal"
    "in 1.5s now" "in %fs (format)" "different"
    "IN 1.5s" "in %fs (format)" "different"
    "abc" "a.c (regex)" "equal"
    "xabc" "a.c (regex)" "different"
    "ab" "a|b (regex)" "different"
    "b" "a|b (regex)" "equal"
    "ABC" "a.c (regex)" "different"
    "ab" "a|ab (regex)" "equal"
    "abc" "^a.c$ (regex)" "equal"
    "ba" "a* (regex)" "different"

    # An optional line can be missing.
    $'a\nb\nc' $'a\nb (literal?)\nc' "equal"
    $'a\nc' $'a\nb (literal?)\nc' "equal"
    $'a\nb\nb\nc' $'a\nb (literal?)\nc' "different"
    $'a\nx\nc' $'a\nb (literal?)\nc' "different"
    $'a\n7' $'a\n%d (format?)' "equal"
    "a" $'a\n%d (format?)' "equal"
    $'a\n\nb' $'a\n (literal?)\nb' "equal"
    $'a\nb' $'a\n (literal?)\nb' "equal"

    # A repeated line appears at least once.
    "1" "%d (format+)" "equal"
    $'1\n2\n3' "%d (format+)" "equal"
    $'1\nx\n3' "%d (format+)" "different"
    $'a\nc' $'a\nb (literal+)\nc' "different"

    # A repeated line can be missing when it is also optional.
    $'a\nc' $'a\nb (literal*)\nc' "equal"
    $'a\nb\nb\nc' $'a\nb (literal*)\nc' "equal"

    # An empty value has no lines when every line is optional.
    "" $'a (literal?)\nb (literal*)' "equal"
    "" $'a (literal?)\nb (literal+)' "different"
    "" ".* (regex)" "equal"
    "" " (format)" "equal"
    $'\n' "a (literal?)" "different"
  )

  dataprovider_run "template_verdict" 3
}

@test "Template with several optional or repeated lines in a row" {
  declare -a TEST_CASES=(
    # Optional lines keep their order.
    $'a\nb' $'a (literal?)\nb (literal?)' "equal"
    "b" $'a (literal?)\nb (literal?)' "equal"
    $'b\na' $'a (literal?)\nb (literal?)' "different"

    # An earlier line gives back what a later one needs.
    "1" $'%d (format?)\n1' "equal"
    $'1\n2' $'%d (format+)\n%d (format+)' "equal"
    "1" $'%d (format+)\n%d (format+)' "different"
    $'1\n2\n3' $'.* (regex*)\n%d (format+)\n3' "equal"
    $'a\nb\nend\nc\nend' $'.* (regex*)\nend' "equal"
    $'a\nb\nend\nc' $'.* (regex*)\nend' "different"
    $'1\n2\n3\n4' $'%d (format?)\n%d (format?)\n%d (format?)' "different"
    $'1\nx\n2\nx' $'%d (format*)\n[0-9x] (regex*)\n2\nx (literal+)' "equal"
    $'a\na\na' $'a (literal*)\na (literal*)\na (literal*)\nb' "different"
  )

  dataprovider_run "template_verdict" 3
}

@test "Template markers" {
  declare -a TEST_CASES=(
    # Only the last marker is read, so '(literal)' escapes a marker.
    "a.c (regex)" "a.c (regex) (literal)" "equal"
    "abc" "a.c (regex) (literal)" "different"
    "a (literal)" "a (literal) (literal)" "equal"
    "a" "a (literal)" "equal"
    "7 (format+)" "%d (format+) (format)" "equal"
    $'a (regex)\na (regex)' "a (regex) (literal+)" "equal"

    # Anything else is text.
    "a (regexp)" "a (regexp)" "equal"
    "a (Regex)" "a (Regex)" "equal"
    "a (regex??)" "a (regex??)" "equal"
    "a (?)" "a (?)" "equal"
    "a ()" "a ()" "equal"
    "(regex)" "(regex)" "equal"
    "a(regex)" "a(regex)" "equal"
    "a (regex) " "a (regex) " "equal"
    "(regex) a" "(regex) a" "equal"
  )

  dataprovider_run "template_verdict" 3
}

@test "Template with an invalid pattern" {
  run assert_string_equals_template "value" $'value\n[ (regex)'
  assert_failure
  assert_output_contains_case "Invalid regular expression '[' on line 2 of the template."
  assert_output_not_contains_case "does not equal template"

  # The pattern is checked when its line is optional too.
  run assert_string_equals_template "value" $'value\n\n( (regex?)'
  assert_failure
  assert_output_contains_case "Invalid regular expression '(' on line 3 of the template."

  run assert_string_equals_template "value" " (regex)"
  assert_failure
  assert_output_contains_case "Empty regular expression on line 1 of the template."

  local line
  for line in '%x' '100%' '%d %%%'; do
    run assert_string_equals_template "value" "value"$'\n'"${line} (format)"
    assert_failure
    assert_output_contains_case "Unknown format placeholder in '${line}' on line 2 of the template. Use '%d', '%f', '%s' or '%%'."
  done
}

@test "Template failure shows matched lines as equal" {
  run assert_string_equals_template $'start\ntook 5 ms\n1\n2\nfailed\nend' $'start\ntook %d ms (format)\nnote (literal?)\n%d (format+)\npassed\nend'
  assert_failure
  assert_output_contains_case "-- String does not equal template --
--- expected
+++ actual
@@ -2,5 +2,5 @@
 took %d ms (format)
 note (literal?)
 %d (format+)
-passed
+failed
 end
--"

  # A difference inside a repeated run does not split the run.
  run assert_string_equals_template $'1\nx\n2\nend' $'%d (format+)\nend'
  assert_failure
  assert_output_contains_case " %d (format+)
+x
 end"

  # Lines missing from both ends of the value.
  run assert_string_equals_template $'b\n3' $'a\nb\n%d (format)\nc'
  assert_failure
  assert_output_contains_case "-a
 b
 %d (format)
-c"

  # Lines after the end of the template.
  run assert_string_equals_template $'3\nb\nc' "%d (format)"
  assert_failure
  assert_output_contains_case " %d (format)
+b
+c"
}

@test "Template failure escapes a line that looks like a marker" {
  run assert_string_equals_template "took %d ms (format)" "took %d ms (format)"
  assert_failure
  assert_output_contains_case "expected : took %d ms (format)
actual   : took %d ms (format) (literal)"

  run assert_string_equals_template $'a\nb (regex)\r' $'a\nb (regex)\r'
  assert_failure
  # Git Bash drops the carriage returns from the report.
  assert_output_contains_case "-b (regex)"
  assert_output_contains_case "+b (regex) (literal)"
}

@test "Template line endings" {
  assert_string_equals_template $'took 1\r\nsize 2\r' $'took %d (format)\r\nsize [0-9] (regex)\r'
  assert_string_equals_template $'took 1\r' $'took 1 (literal)\r'

  run assert_string_equals_template $'took 1\r\nend' $'took %d (format)\nend'
  assert_failure

  run assert_string_equals_template $'took 1\nend' $'took %d (format)\r\nend'
  assert_failure

  run assert_string_equals_template $'end\r' "end"
  assert_failure
}

@test "Template ignores the case setting of the shell" {
  shopt -s nocasematch
  local verdicts
  verdicts="$(template_verdict "VALUE" "value")"
  verdicts="${verdicts} $(template_verdict "USER x" "user %s (format)")"
  verdicts="${verdicts} $(template_verdict "a (REGEX)" "a (REGEX)")"
  verdicts="${verdicts} $(template_verdict "7" "%D (format)")"
  shopt -u nocasematch

  assert_string_starts_with_case "${verdicts}" "different different equal "
  assert_string_contains_case "${verdicts}" "Unknown format placeholder in '%D' on line 1 of the template."
}

@test "Template keeps the numbers of back-references" {
  # POSIX leaves back-references in extended expressions to the platform.
  if ! string_match "abb" '^(a)(b)\2$' "regex" 1 "anywhere" || string_match "aba" '^(a)(b)\2$' "regex" 1 "anywhere"; then
    skip "The platform has no back-references in extended regular expressions."
  fi

  assert_string_equals_template "abb" '(a)(b)\2 (regex)'

  # Git Bash does not match a back-reference to a group with alternatives.
  if string_match "bb" '^(a|b)\1$' "regex" 1 "anywhere"; then
    assert_string_equals_template "bb" '(a|b)\1 (regex)'
  fi

  run assert_string_equals_template "aba" '(a)(b)\2 (regex)'
  assert_failure
}

@test "Template failure above the alignment limit" {
  local -a expected=("took %d ms (format)")
  local -a actual=("took 5 ms")
  local i

  for ((i = 0; i < 150; i++)); do
    expected+=("expected ${i}")
    actual+=("actual ${i}")
  done

  local template
  local value
  printf -v template '%s\n' "${expected[@]}"
  printf -v value '%s\n' "${actual[@]}"

  run assert_string_equals_template "${value}" "${template}"
  assert_failure
  assert_output_contains_case " took %d ms (format)"
  assert_output_contains_case "-expected 149"
  assert_output_contains_case "+actual 149"
  assert_output_contains_case "the difference is too large to align"
}

@test "assert_string_equals_template keeps each conditional on 1 trace line" {
  local trace="${BATS_TEST_TMPDIR}/trace"

  trace_run "${trace}" assert_string_equals_template $'one\ntook 1' $'one\ntook %d (format)\ny (literal?)'

  assert_trace_single_line "${trace}" "_template_align"
}
