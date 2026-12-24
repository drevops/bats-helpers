#!/usr/bin/env bats
#
# Tests for JSON assertions.
#

load _test_helper

@test "assert_json_valid" {
  assert_json_valid '{"a": [1, null, "x"]}'
  assert_json_valid 'null'
  assert_json_valid 'false'
  assert_json_valid '"NaN"'

  run echo '{"a": 1}'
  assert_json_valid

  run assert_json_valid '{"a": 1'
  assert_failure
  assert_output_contains_case "-- JSON is not valid --"
  assert_output_contains_case '{"a": 1'
  assert_output_contains_case "reason"

  run echo 'not json'
  run assert_json_valid
  assert_failure
  assert_output_contains_case "-- JSON is not valid --"
}

@test "assert_json_valid rejects what jq reads leniently" {
  run assert_json_valid ''
  assert_failure
  assert_output_contains_case "expected 1 document, but got 0"

  run assert_json_valid '{} {}'
  assert_failure
  assert_output_contains_case "expected 1 document, but got 2"

  local json
  for json in 'NaN' '{"a": [NaN]}' 'Infinity' '{"a": [-Infinity]}' '{"a \" b": Infinity}'; do
    run assert_json_valid "${json}"
    assert_failure
    assert_output_contains_case "-- JSON is not valid --"
  done

  assert_json_valid '{"Infinity": "NaN", "a \" NaN": "\\\\"}'
  assert_json_valid '[1e1000, true, false, null]'
}

@test "An explicit empty document is not replaced with the output" {
  run echo '{"a": 1}'
  run assert_json_path_not_exists '.b' ''
  assert_failure
  assert_output_contains_case "-- JSON is not valid --"
}

@test "assert_json_equal" {
  assert_json_equal '{"a": 1, "b": {"c": 2, "d": [1, 2]}}' $'{"b":{"d":[1,2],\n"c":2},"a":1}'
  assert_json_equal '1.0' '1'
  assert_json_equal 'null' 'null'

  run echo '{"b": 2, "a": 1}'
  assert_json_equal '{"a": 1, "b": 2}'

  run assert_json_equal '[1, 2]' '[2, 1]'
  assert_failure

  run assert_json_equal '{"a": null}' '{}'
  assert_failure

  run assert_json_equal '"1"' '1'
  assert_failure
  assert_output_contains_case "-- JSON does not equal document --"
  assert_output_contains_case 'expected : "1"'
  assert_output_contains_case 'actual   : 1'

  run assert_json_equal
  assert_failure
  assert_output_contains_case "An expected JSON document is required."
}

@test "assert_json_equal reports a unified diff of the normalized documents" {
  run assert_json_equal '{"b": 2, "a": 1}' '{"a": 1, "b": 3}'
  assert_failure
  assert_output_contains_case "-- JSON does not equal document --"
  assert_output_contains_case $'--- expected\n+++ actual\n'
  assert_output_contains_case $' {\n   "a": 1,\n-  "b": 2\n+  "b": 3\n }'
}

@test "assert_json_path_equal" {
  local json='{"items": [{"name": "first"}, {"name": "last", "tags": {"b": 1, "a": 2}}], "off": false, "none": null}'

  assert_json_path_equal '.items[0].name' '"first"' "${json}"
  assert_json_path_equal '.items[-1].name' '"last"' "${json}"
  assert_json_path_equal '.items[1].tags' '{"a": 2, "b": 1}' "${json}"
  assert_json_path_equal '.off' 'false' "${json}"
  assert_json_path_equal '.none' 'null' "${json}"
  assert_json_path_equal '.' '[1]' '[1]'

  run echo "${json}"
  assert_json_path_equal '.items[0].name' '"first"'

  run assert_json_path_equal '.items[0].name' '"last"' "${json}"
  assert_failure
  assert_output_contains_case "-- JSON path does not equal value --"
  assert_output_contains_case 'path     : .items[0].name'
  assert_output_contains_case 'expected : "last"'
  assert_output_contains_case 'actual   : "first"'

  run assert_json_path_equal '.items[1].tags' '{"a": 3, "b": 1}' "${json}"
  assert_failure
  assert_output_contains_case $'-  "a": 3,\n+  "a": 2,'

  run assert_json_path_equal '.absent' 'null' "${json}"
  assert_failure
  assert_output_contains_case "-- JSON path does not exist --"

  run assert_json_path_equal '.items[0].name' 'first' "${json}"
  assert_failure
  assert_output_contains_case "-- Expected JSON is not valid --"

  run assert_json_path_equal '.off'
  assert_failure
  assert_output_contains_case "A JSON path and an expected value are required."
}

@test "assert_json_path_exists" {
  local json='{"a": {"none": null, "off": false}, "list": [0, null], "x y": {"/users": 1}}'

  assert_json_path_exists '.' "${json}"
  assert_json_path_exists '.a.none' "${json}"
  assert_json_path_exists '.a.off' "${json}"
  assert_json_path_exists '.list[1]' "${json}"
  assert_json_path_exists '.list[-2]' "${json}"
  assert_json_path_exists '."x y"["/users"]' "${json}"
  assert_json_path_exists '.["x y"]."/users"' "${json}"
  assert_json_path_exists '.[0][0]' '[[null]]'

  run echo "${json}"
  assert_json_path_exists '.a.none'

  run assert_json_path_exists '.a.absent' "${json}"
  assert_failure
  assert_output_contains_case "-- JSON path does not exist --"
  assert_output_contains_case ".a.absent"
}

@test "assert_json_path_not_exists" {
  local json='{"a": {"none": null, "off": false}, "list": [0, null], "text": "x"}'

  assert_json_path_not_exists '.absent' "${json}"
  assert_json_path_not_exists '.absent.child' "${json}"
  assert_json_path_not_exists '.a.none.child' "${json}"
  assert_json_path_not_exists '.list[2]' "${json}"
  assert_json_path_not_exists '.list[-3]' "${json}"
  assert_json_path_not_exists '.list.name' "${json}"
  assert_json_path_not_exists '.a[0]' "${json}"
  assert_json_path_not_exists '.text.child' "${json}"

  run echo "${json}"
  assert_json_path_not_exists '.absent'

  run assert_json_path_not_exists '.a.none' "${json}"
  assert_failure
  assert_output_contains_case "-- JSON path exists, but should not --"
  assert_output_contains_case "path  : .a.none"
  assert_output_contains_case "value : null"

  run assert_json_path_not_exists '.a.off' "${json}"
  assert_failure
  assert_output_contains_case "value : false"
}

@test "Path assertions reject a path that does not name a single location" {
  local path

  for path in '' 'a' '.a.' '.a[' '.a b' '.[]' '.a[]' '.a[1:2]' '.a, .b' '.a // .b' '.a | length' 'env' '."\(env)"' $'.a\n.b'; do
    run assert_json_path_exists "${path}" '{"a": 1}'
    assert_failure
    assert_output_contains_case "is not valid. Use a path such as"

    run assert_json_path_not_exists "${path}" '{"a": 1}'
    assert_failure
    assert_output_contains_case "is not valid. Use a path such as"

    run assert_json_path_equal "${path}" '1' '{"a": 1}'
    assert_failure
    assert_output_contains_case "is not valid. Use a path such as"
  done
}

@test "Every JSON assertion fails on invalid JSON" {
  run assert_json_equal '{' '{}'
  assert_failure
  assert_output_contains_case "-- Expected JSON is not valid --"

  run assert_json_equal '{}' '{'
  assert_failure
  assert_output_contains_case "-- JSON is not valid --"

  run assert_json_path_equal '.a' '1' '{'
  assert_failure
  assert_output_contains_case "-- JSON is not valid --"

  run assert_json_path_exists '.a' '{'
  assert_failure
  assert_output_contains_case "-- JSON is not valid --"

  run assert_json_path_not_exists '.a' '{'
  assert_failure
  assert_output_contains_case "-- JSON is not valid --"
}

@test "Every JSON assertion fails without jq" {
  local message="JSON assertions require 'jq', which is not on 'PATH'."

  mock_sandbox_enable

  run assert_json_valid '{}'
  assert_failure
  assert_output_contains_case "${message}"

  run assert_json_equal '{}' '{}'
  assert_failure
  assert_output_contains_case "${message}"

  run assert_json_path_equal '.' '{}' '{}'
  assert_failure
  assert_output_contains_case "${message}"

  run assert_json_path_exists '.' '{}'
  assert_failure
  assert_output_contains_case "${message}"

  run assert_json_path_not_exists '.a' '{}'
  assert_failure
  assert_output_contains_case "${message}"
}

@test "The library loads without jq" {
  mock_sandbox_enable

  # shellcheck disable=SC2016 # The inner shell expands the argument.
  run bash -c 'source "${1}" && type -t assert_json_valid' _ "${BATS_TEST_DIRNAME}/../load.bash"
  assert_success
  assert_output "function"
}

@test "JSON assertions work inside the sandbox when jq is allowed" {
  mock_sandbox_enable "jq"

  assert_json_valid '{"a": 1}'
  assert_json_equal '{"a": 1}' '{ "a": 1 }'
  assert_json_path_equal '.a' '1' '{"a": 1}'
  assert_json_path_exists '.a' '{"a": 1}'
  assert_json_path_not_exists '.b' '{"a": 1}'
}

@test "JSON assertions fail when jq gives no verdict" {
  local mock_jq
  mock_jq="$(mock_command "jq")"
  mock_set_output "${mock_jq}" "unexpected"

  run assert_json_equal '{}' '{}'
  assert_failure
  assert_output_contains_case "Unable to compare JSON documents: unexpected"

  run assert_json_path_not_exists '.a' '{}'
  assert_failure
  assert_output_contains_case "Unable to look up JSON path '.a': unexpected"
}

@test "JSON assertions keep each conditional on 1 trace line" {
  local trace="${BATS_TEST_TMPDIR}/trace.log"
  local json=$'{\n"a": {"b": 1}\n}'

  trace_run "${trace}" assert_json_equal '{"a": {"b": 1}}' "${json}"
  trace_run "${trace}" assert_json_path_equal '.a' '{"b": 1}' "${json}"
  trace_run "${trace}" assert_json_path_not_exists '.b' "${json}"

  assert_trace_single_line "${trace}" '+ assert_json_equal '
}
