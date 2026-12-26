#!/usr/bin/env bats
#
# Tests for variable and array assertions.
#
# The variables under test are passed by name, and some hold code that must not
# run.
# shellcheck disable=SC2016,SC2034,SC2178,SC2190,SC2329

load _test_helper

@test "assert_variable_set" {
  local filled="value"
  local empty=""
  local multiline=$'a\nb=c'
  local declared
  local -a empty_array=()
  local -A map=([a]=1)

  assert_variable_set filled
  assert_variable_set empty
  assert_variable_set multiline
  assert_variable_set empty_array
  assert_variable_set map
  assert_variable_set PATH

  run assert_variable_set declared
  assert_failure
  assert_output_contains_case "-- Variable is not set --"

  run assert_variable_set missing_variable
  assert_failure
  assert_output_contains_case "-- Variable is not set --"
  assert_output_contains_case "variable : missing_variable"
  assert_output_not_contains_case "declaration"
}

@test "assert_variable_not_set" {
  local empty=""
  local declared
  local removed="value"
  unset removed

  assert_variable_not_set missing_variable
  assert_variable_not_set declared
  assert_variable_not_set removed

  run assert_variable_not_set empty
  assert_failure
  assert_output_contains_case "-- Variable is set, but should not be --"
  assert_output_contains_case "variable    : empty"
  assert_output_contains_case 'declaration : declare -- empty=""'
}

@test "assert_variable_exported" {
  export exported_variable="value"
  local -rx exported_readonly="value"
  # The value and the name hold the letters of the attributes.
  local xr="declare -xr"

  assert_variable_exported exported_variable
  assert_variable_exported exported_readonly

  run assert_variable_exported xr
  assert_failure
  assert_output_contains_case "-- Variable is not exported --"
  assert_output_contains_case "variable    : xr"

  run assert_variable_exported missing_variable
  assert_failure
  assert_output_contains_case "-- Variable is not exported --"
}

@test "assert_variable_not_exported" {
  export exported_value="value"
  local plain="value"

  assert_variable_not_exported plain
  assert_variable_not_exported missing_variable

  run assert_variable_not_exported exported_value
  assert_failure
  assert_output_contains_case "-- Variable is exported, but should not be --"
  assert_output_contains_case 'declaration : declare -x exported_value="value"'
}

@test "assert_variable_readonly" {
  readonly readonly_global="value"
  local -r readonly_local="value"
  local -ar readonly_array=(1 2)
  local plain="value"

  assert_variable_readonly readonly_global
  assert_variable_readonly readonly_local
  assert_variable_readonly readonly_array

  run assert_variable_readonly plain
  assert_failure
  assert_output_contains_case "-- Variable is not read-only --"
  assert_output_contains_case "variable    : plain"
}

@test "assert_variable_not_readonly" {
  local -r readonly_local="value"
  local plain="value"

  assert_variable_not_readonly plain
  assert_variable_not_readonly missing_variable

  run assert_variable_not_readonly readonly_local
  assert_failure
  assert_output_contains_case "-- Variable is read-only, but should not be --"
  assert_output_contains_case 'declaration : declare -r readonly_local="value"'
}

@test "assert_array_equal: indexed arrays" {
  local -a words=("a b" "" $'c\nd' "e'f" 'g\h' '$(false)' "*" " ")
  local -a trailing=($'a\n')
  local -a sparse=([2]="x" [7]="y")
  local -a empty=()
  local -a declared
  local -ai integers=(1 2)

  assert_array_equal words "a b" "" $'c\nd' "e'f" 'g\h' '$(false)' "*" " "
  assert_array_equal words "${words[@]}"
  assert_array_equal trailing $'a\n'
  assert_array_equal sparse "x" "y"
  assert_array_equal empty
  assert_array_equal declared
  assert_array_equal integers 1 2

  run assert_array_equal trailing "a"
  assert_failure

  run assert_array_equal sparse "y" "x"
  assert_failure

  run assert_array_equal empty ""
  assert_failure
  assert_output_contains_case "expected : ''"
  assert_output_contains_case "actual   : (none)"
}

@test "assert_array_equal: elements are not joined" {
  local -a joined=("a b")
  local -a split=("a" "b")
  local -a line_break=($'a\nb')

  run assert_array_equal joined "a" "b"
  assert_failure

  run assert_array_equal split "a b"
  assert_failure

  run assert_array_equal line_break "a" "b"
  assert_failure
}

@test "assert_array_equal: associative arrays" {
  local -A map=([zebra]="3" [B]="1" ["a key"]="2" [zoo]=$'4\n')
  local -A empty=()
  local -A declared

  assert_array_equal map "1" "2" "3" $'4\n'
  assert_array_equal empty
  assert_array_equal declared

  run assert_array_equal map "2" "1" "3" $'4\n'
  assert_failure
}

@test "assert_array_equal: report" {
  local -a hosts=("web 1" "web 2" $'web\n3')

  run assert_array_equal hosts "web 1" "web 9" $'web\n3'
  assert_failure
  assert_output_contains_case "-- Array does not equal the elements --"
  assert_output_contains_case "-- expected
+++ actual"
  assert_output_contains_case " 'web 1'
-'web 9'
+'web 2'
 'web\\n3'"
}

@test "assert_array_not_equal" {
  local -a hosts=("web 1" "web 2")
  local -a empty=()

  assert_array_not_equal hosts "web 1"
  assert_array_not_equal hosts "web 2" "web 1"
  assert_array_not_equal hosts
  assert_array_not_equal empty ""

  run assert_array_not_equal hosts "web 1" "web 2"
  assert_failure
  assert_output_contains_case "-- Array equals the elements, but should not --"
  assert_output_contains_case "elements (2 lines):
'web 1'
'web 2'"

  run assert_array_not_equal empty
  assert_failure
  assert_output_contains_case "elements : (none)"
}

@test "assert_array_has_element" {
  local -a words=("a b" "" $'c\nd' "*")
  local -A map=([first]="x y")

  assert_array_has_element words "a b"
  assert_array_has_element words ""
  assert_array_has_element words $'c\nd'
  assert_array_has_element words "*"
  assert_array_has_element map "x y"

  run assert_array_has_element words "a"
  assert_failure
  assert_output_contains_case "-- Array does not have the element --"
  assert_output_contains_case "elements (4 lines):
[0] 'a b'
[1] ''
[2] 'c\\nd'
[3] '*'"

  run assert_array_has_element words "A B"
  assert_failure

  run assert_array_has_element map "first"
  assert_failure
  assert_output_contains_case "element  : first"
  assert_output_contains_case "elements : ['first'] 'x y'"
}

@test "assert_array_not_has_element" {
  local -a words=("a b" "c")
  local -a empty=()

  assert_array_not_has_element words "a"
  assert_array_not_has_element words ""
  assert_array_not_has_element empty ""

  run assert_array_not_has_element words "a b"
  assert_failure
  assert_output_contains_case "-- Array has the element, but should not --"
  assert_output_contains_case "[0] 'a b'"
}

@test "assert_array_has_key" {
  local -a sparse=([2]="x" [7]="")
  local -A map=(["a key"]="1" [empty]="" ["it's"]="2")

  assert_array_has_key sparse 2
  assert_array_has_key sparse 7
  assert_array_has_key map "a key"
  assert_array_has_key map "empty"
  assert_array_has_key map "it's"

  run assert_array_has_key sparse 0
  assert_failure
  assert_output_contains_case "-- Array does not have the key --"
  assert_output_contains_case "[2] 'x'
[7] ''"

  run assert_array_has_key map "a"
  assert_failure
  assert_output_contains_case "['a key'] '1'
['empty'] ''
['it\\'s'] '2'"
}

@test "assert_array_not_has_key" {
  local -a sparse=([2]="x")
  local -A map=([name]="1")

  assert_array_not_has_key sparse 0
  assert_array_not_has_key map "Name"

  run assert_array_not_has_key map "name"
  assert_failure
  assert_output_contains_case "-- Array has the key, but should not --"
  assert_output_contains_case "key      : name"
}

@test "assert_array_has_length" {
  local -a sparse=([2]="x y" [7]="")
  local -A map=([name]="1")
  local -a empty=()

  assert_array_has_length sparse 2
  assert_array_has_length map 1
  assert_array_has_length empty 0

  run assert_array_has_length empty 1
  assert_failure
  assert_output_contains_case "-- Array does not have the expected length --"
  assert_output_contains_case "expected : 1"
  assert_output_contains_case "actual   : 0"
  assert_output_contains_case "elements : (none)"
}

@test "assert_array_not_has_length" {
  local -a words=("a" "b")

  assert_array_not_has_length words 1

  run assert_array_not_has_length words 2
  assert_failure
  assert_output_contains_case "-- Array has the length, but should not --"
}

@test "Variable and array assertions: names the library uses" {
  local -a value=("a b" "c")
  local -a i=("a b" "c")
  local -a title=("a b" "c")
  local -a keys=("a b" "c")
  local -A expected=([one]="a b" [two]="c")
  local subject

  for subject in value i title keys expected; do
    assert_variable_set "${subject}"
    assert_array_equal "${subject}" "a b" "c"
    assert_array_has_element "${subject}" "c"
    assert_array_has_length "${subject}" 2

    run assert_array_has_element "${subject}" "d"
    assert_failure
    assert_output_contains_case "-- Array does not have the element --"
    assert_output_contains_case "'a b'"
  done
}

@test "Variable and array assertions: read-only globals the library names" {
  readonly name="value"
  readonly -a elements=("a b" "c")
  readonly -a title=("a b" "c")
  declare -grA keys=([one]="a b" [two]="c")

  assert_variable_set name
  assert_variable_readonly name
  assert_variable_not_exported name
  assert_array_equal elements "a b" "c"
  assert_array_equal title "a b" "c"
  assert_array_equal keys "a b" "c"
  assert_array_not_equal keys "a b"
  assert_array_has_element title "c"
  assert_array_not_has_element title "a"
  assert_array_has_key keys "two"
  assert_array_has_length elements 2

  run assert_array_has_element title "d"
  assert_failure
}

@test "Array assertions: values that are not arrays" {
  local scalar="a"
  local assertion

  for assertion in assert_array_equal assert_array_not_equal assert_array_has_element assert_array_not_has_element assert_array_has_key assert_array_not_has_key assert_array_has_length assert_array_not_has_length; do
    run "${assertion}" scalar 1
    assert_failure
    assert_output_contains_case "Variable 'scalar' is not an array."

    run "${assertion}" missing_variable 1
    assert_failure
    assert_output_contains_case "Variable 'missing_variable' is not set."
  done
}

@test "Variable and array assertions: invalid calls" {
  local -a words=("a")
  local name

  for name in "" "1a" "a b" "words[0]" 'words[$(touch "${BATS_TEST_TMPDIR}/ran")]'; do
    run assert_variable_not_set "${name}"
    assert_failure
    assert_output_contains_case "Variable name '${name}' is not valid."

    run assert_array_not_has_element "${name}" "b"
    assert_failure
    assert_output_contains_case "Variable name '${name}' is not valid."
  done

  assert_file_not_exists "${BATS_TEST_TMPDIR}/ran"

  run assert_variable_set
  assert_failure
  assert_output_contains_case "A single variable name is required."

  run assert_variable_set words words
  assert_failure
  assert_output_contains_case "A single variable name is required."

  run assert_array_equal
  assert_failure
  assert_output_contains_case "An array name is required."

  run assert_array_has_element words
  assert_failure
  assert_output_contains_case "An array name and a single element are required."

  run assert_array_has_key words 0 1
  assert_failure
  assert_output_contains_case "An array name and a single key are required."

  run assert_array_has_length words
  assert_failure
  assert_output_contains_case "An array name and a length are required."

  for name in "" "-1" "one"; do
    run assert_array_not_has_length words "${name}"
    assert_failure
    assert_output_contains_case "Length '${name}' is not a whole number."
  done
}

@test "Variable and array assertions: name references" {
  local -a words=("a")
  local -n reference=words

  run assert_variable_set reference
  assert_failure
  assert_output_contains_case "Variable 'reference' is a name reference."

  run assert_array_equal reference "a"
  assert_failure
  assert_output_contains_case "Variable 'reference' is a name reference."
}

@test "Array assertions: elements are not run as code" {
  local -a words=('$(touch "${BATS_TEST_TMPDIR}/ran")' '`touch "${BATS_TEST_TMPDIR}/ran"`' "'; touch \"\${BATS_TEST_TMPDIR}/ran\"; '" ')')
  local -A map=(['$(touch "${BATS_TEST_TMPDIR}/ran")']='"; touch "${BATS_TEST_TMPDIR}/ran"; "')

  assert_array_equal words "${words[@]}"
  assert_array_has_length map 1
  assert_array_has_key map '$(touch "${BATS_TEST_TMPDIR}/ran")'
  assert_file_not_exists "${BATS_TEST_TMPDIR}/ran"
}

@test "Variable and array assertions: trace" {
  local trace="${BATS_TEST_TMPDIR}/trace"
  local -a words=($'a\nb')
  local -A map=([$'a\nb']=$'c\nd' [z]="")

  trace_run "${trace}" assert_variable_set words
  trace_run "${trace}" assert_array_equal words $'a\nb'
  trace_run "${trace}" assert_array_has_key map $'a\nb'

  assert_trace_single_line "${trace}" "_array_load"
}

##
# Functions under test.
##

leak_nothing() {
  local tmp="${1-}"
  local -a files=("a" "b")
  local -A ports=([web]=80)
  local OPTIND=1
  local IFS=","
  tmp="${tmp}${files[*]}${ports[web]}"
}

leak_added() {
  tmp="${1-value}"
}

leak_changed() {
  subject="changed"
}

leak_removed() {
  unset subject
}

@test "assert_function_not_leaks" {
  local subject="original"

  assert_function_not_leaks leak_nothing
  assert_function_not_leaks leak_nothing "a b"

  run assert_function_not_leaks leak_added "a b"
  assert_failure
  assert_output_contains_case "-- Function leaks variables, but should not --"
  assert_output_contains_case "function : leak_added"
  assert_output_contains_case 'added    : declare -- tmp="a b"'
  assert_output_not_contains_case "changed"
  assert_output_not_contains_case "removed"

  run assert_function_not_leaks leak_changed
  assert_failure
  assert_output_contains_case "changed  : subject"
  assert_output_contains_case 'expected : declare -- subject="original"'
  assert_output_contains_case 'actual   : declare -- subject="changed"'
  assert_output_not_contains_case "added"

  run assert_function_not_leaks leak_removed
  assert_failure
  assert_output_contains_case 'removed  : declare -- subject="original"'
  assert_output_not_contains_case "changed"
}

@test "assert_function_not_leaks: direct call" {
  leak_file() {
    printf '%s|' "$@" >"${BATS_TEST_TMPDIR}/arguments"
    cat >"${BATS_TEST_TMPDIR}/input"
    printf 'printed\n'
  }

  assert_function_not_leaks leak_file "a b" "" "--" "*" <<<"typed"
  assert_file_contains_case "${BATS_TEST_TMPDIR}/arguments" "a b||--|*|"
  assert_file_contains_case "${BATS_TEST_TMPDIR}/input" "typed"

  run assert_function_not_leaks leak_file </dev/null
  assert_success
  assert_output "printed"
}

@test "assert_function_not_leaks: several variables" {
  local first="1"
  local second="2"

  leak_several() {
    zebra="z"
    apple="a"
    first="one"
    second="two"
  }

  run assert_function_not_leaks leak_several
  assert_failure
  assert_output_contains_case 'added (2 lines):
declare -- apple="a"
declare -- zebra="z"'
  assert_output_contains_case "changed (2 lines):
first
second"
  assert_output_contains_case '-declare -- first="1"
-declare -- second="2"
+declare -- first="one"
+declare -- second="two"'
}

@test "assert_function_not_leaks: values and attributes" {
  local subject=""
  local multiline=$'a\nb'
  local plain="value"

  leak_empty() { unset subject; }
  leak_line_break() { multiline=$'a\nb\n'; }
  leak_export() { export plain; }
  leak_empty_added() { blank=""; }
  leak_restored() {
    subject="changed"
    subject=""
  }

  assert_function_not_leaks leak_restored

  run assert_function_not_leaks leak_empty
  assert_failure
  assert_output_contains_case 'removed  : declare -- subject=""'

  run assert_function_not_leaks leak_line_break
  assert_failure
  assert_output_contains_case "multiline"

  run assert_function_not_leaks leak_export
  assert_failure
  assert_output_contains_case 'actual   : declare -x plain="value"'

  run assert_function_not_leaks leak_empty_added
  assert_failure
  assert_output_contains_case 'declare -- blank=""'
}

@test "assert_function_not_leaks ignores the case setting of the shell" {
  local subject="value"

  leak_case() { subject="VALUE"; }
  leak_lowercase_name() { seconds="1"; }

  shopt -s nocasematch
  run assert_function_not_leaks leak_case
  local case_status="${status}"
  local case_output="${output}"
  run assert_function_not_leaks leak_lowercase_name
  assert_function_not_leaks leak_nothing
  local is_kept=0
  shopt -q nocasematch && is_kept=1
  shopt -u nocasematch

  assert_failure
  assert_output_contains_case 'declare -- seconds="1"'
  assert_equal "1" "${case_status}"
  assert_string_contains_case "${case_output}" "changed  : subject"
  assert_equal "1" "${is_kept}"
}

@test "assert_array_equal keeps the order of an indexed array with nocasematch" {
  local -a words=(0 1 2 3 4 5 6 7 8 9 10)

  shopt -s nocasematch
  run assert_array_equal words 0 1 2 3 4 5 6 7 8 9 10
  shopt -u nocasematch

  assert_success
}

@test "assert_function_not_leaks: indexed arrays" {
  local -a words=("a" "b c")

  leak_same() { words=("a" "b c"); }
  leak_element() { words[1]="d"; }
  leak_appended() { words+=(""); }
  leak_split() { words=("a" "b" "c"); }
  leak_index() { words=([0]="a" [2]="b c"); }
  leak_unset() { unset "words[1]"; }
  leak_added_array() { added_words=("x"); }

  assert_function_not_leaks leak_same

  local function
  for function in leak_element leak_appended leak_split leak_index leak_unset; do
    run assert_function_not_leaks "${function}"
    assert_failure
    assert_output_contains_case "changed  : words"
  done

  run assert_function_not_leaks leak_added_array
  assert_failure
  assert_output_contains_case "added    : declare -a added_words="
}

@test "assert_function_not_leaks: associative arrays" {
  local -A map=([one]="1" ["a key"]="x y" ["it's"]=$'a\nb' ['$(false)']="")

  leak_same() { map["a key"]="x y"; }
  leak_element() { map["a key"]="x"; }
  leak_key() { map[two]=""; }
  leak_unset() { unset "map[one]"; }

  assert_function_not_leaks leak_same

  local function
  for function in leak_element leak_key leak_unset; do
    run assert_function_not_leaks "${function}"
    assert_failure
    assert_output_contains_case "changed  : map"
  done
}

@test "assert_function_not_leaks: associative array in another hash order" {
  # Bash prints keys that share a hash bucket in the order they were added.
  local -A map=([k119]="1" [k230]="2" [k179]="3" [k290]="4")

  leak_reordered() {
    map=()
    map[k290]="4"
    map[k179]="3"
    map[k230]="2"
    map[k119]="1"
  }

  assert_function_not_leaks leak_reordered
}

@test "assert_function_not_leaks: variables changed by Bash" {
  change_shell() {
    local number="${RANDOM}${SECONDS}${LINENO}"
    cd "${BATS_TEST_TMPDIR}" || return 1
    [[ ${number} =~ [0-9]+ ]]
    true | true
    SECONDS=100
    set +o noclobber
    shopt -s nullglob
    BATS_HELPERS_RETRY_ATTEMPTS=1
  }

  assert_function_not_leaks change_shell
}

@test "assert_function_not_leaks: variables Bash sets for a command" {
  leak_reply() { read -r <<<"text"; }
  leak_options() { getopts "a" option -a; }

  run assert_function_not_leaks leak_reply
  assert_failure
  assert_output_contains_case 'declare -- REPLY="text"'

  run assert_function_not_leaks leak_options
  assert_failure
  assert_output_contains_case "OPTIND"
  assert_output_contains_case 'declare -- option="a"'
}

@test "assert_function_not_leaks: names bats-core and the library use" {
  leak_names() {
    status=3
    output="text"
    title="text"
    keys=("text")
    message="text"
  }

  run assert_function_not_leaks leak_names
  assert_failure
  assert_output_contains_case "status"
  assert_output_contains_case "output"
  assert_output_contains_case 'declare -- title="text"'
  assert_output_contains_case "declare -a keys="
  assert_output_contains_case 'declare -- message="text"'
}

@test "assert_function_not_leaks: leaked variables the report depends on" {
  # shellcheck disable=SC2123
  leak_path() { PATH="/nonexistent"; }
  leak_path_unset() { unset PATH; }
  leak_ifs() { IFS="_0"; }
  leak_nounset() {
    set -u
    leaked="value"
  }

  run assert_function_not_leaks leak_path
  assert_failure
  assert_output_contains_case "changed  : PATH"

  run assert_function_not_leaks leak_path_unset
  assert_failure
  assert_output_contains_case "removed  : declare -x PATH="

  run assert_function_not_leaks leak_ifs
  assert_failure
  assert_output_contains_case "-- Function leaks variables, but should not --"
  assert_output_contains_case 'IFS="_0"'

  run assert_function_not_leaks leak_nounset
  assert_failure
  assert_output_contains_case 'added    : declare -- leaked="value"'
}

@test "assert_function_not_leaks: failing function" {
  fail_clean() { return 3; }
  fail_leaking() {
    leaked="value"
    return 3
  }
  fail_expected() { ! fail_clean; }
  fail_midway() {
    false
    printf 'continued\n'
  }

  run assert_function_not_leaks fail_clean
  assert_failure
  assert_output_contains_case "-- Function failed, but should have succeeded --"
  assert_output_contains_case "function : fail_clean
status   : 3"

  run assert_function_not_leaks fail_leaking
  assert_failure
  assert_output_contains_case "-- Function leaks variables, but should not --"

  assert_function_not_leaks fail_expected

  # 'errexit' stops the function where it would stop outside the assertion.
  local stopped
  set +e
  stopped="$(
    set -e
    assert_function_not_leaks fail_midway
  )"
  set -e
  assert_equal "" "${stopped}"
}

@test "assert_function_not_leaks_except" {
  local subject="original"

  leak_both() {
    leak_added
    leak_changed
  }

  assert_function_not_leaks_except "tmp" leak_added "a b"
  assert_equal "a b" "${tmp}"
  unset tmp

  assert_function_not_leaks_except $'tmp\t\n subject' leak_both
  assert_equal "changed" "${subject}"

  assert_function_not_leaks_except "subject" leak_removed
  assert_function_not_leaks_except "tmp missing_variable" leak_nothing

  unset tmp
  subject="original"
  run assert_function_not_leaks_except "subject" leak_both
  assert_failure
  assert_output_contains_case 'added    : declare -- tmp="value"'
  assert_output_not_contains_case "subject"

  run assert_function_not_leaks_except "tm mp" leak_added
  assert_failure
  assert_output_contains_case "tmp"
}

@test "Leak assertions: invalid calls" {
  local name

  run assert_function_not_leaks
  assert_failure
  assert_output_contains_case "A function name is required."

  run assert_function_not_leaks_except "tmp"
  assert_failure
  assert_output_contains_case "A function name is required."

  for name in "" "missing_function" "ls" "cd" "-x"; do
    run assert_function_not_leaks "${name}"
    assert_failure
    assert_output_contains_case "Function '${name}' is not defined."
  done

  run assert_function_not_leaks_except
  assert_failure
  assert_output_contains_case "At least one variable name is required."

  run assert_function_not_leaks_except " " leak_added
  assert_failure
  assert_output_contains_case "At least one variable name is required."

  for name in "1a" "*" "words[0]"; do
    run assert_function_not_leaks_except "tmp ${name}" leak_added
    assert_failure
    assert_output_contains_case "Variable name '${name}' is not valid."
  done
}

@test "Leak assertions: values are not run as code" {
  local -A map=(['$(touch "${BATS_TEST_TMPDIR}/ran")']='"; touch "${BATS_TEST_TMPDIR}/ran"; "')
  local text='$(touch "${BATS_TEST_TMPDIR}/ran")'

  assert_function_not_leaks leak_nothing
  assert_file_not_exists "${BATS_TEST_TMPDIR}/ran"
}

@test "Leak assertions: trace" {
  local trace="${BATS_TEST_TMPDIR}/trace"
  local multiline=$'a\nb'
  local -A map=([$'a\nb']=$'c\nd')

  trace_run "${trace}" assert_function_not_leaks leak_nothing

  assert_trace_single_line "${trace}" "_variable_snapshot"
}
