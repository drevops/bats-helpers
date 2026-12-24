#!/usr/bin/env bash
##
# @file
# Assertions for JSON documents.
#

##
# Asserts that a value is a valid JSON document.
#
# Arguments:
#   1. json: Document to check. Optional, defaults to the captured output.
#
# Globals:
#   output: Output captured by the last 'run' call.
##
assert_json_valid() {
  # shellcheck disable=SC2154
  _json_normalize "JSON" "${1-${output-}}" >/dev/null
}

##
# Asserts that a JSON document equals another one.
#
# The order of object keys and the whitespace between tokens are ignored. The
# order of array items is not.
#
# Arguments:
#   1. expected: Expected document.
#   2. json: Document to check. Optional, defaults to the captured output.
#
# Globals:
#   output: Output captured by the last 'run' call.
##
assert_json_equal() {
  if [ "$#" -eq 0 ]; then
    flunk "An expected JSON document is required."
    return 1
  fi

  local expected
  local actual
  expected="$(_json_normalize "Expected JSON" "${1}")" || return 1
  actual="$(_json_normalize "JSON" "${2-${output-}}")" || return 1

  _json_assert_equal "JSON does not equal document" "${expected}" "${actual}"
}

##
# Asserts that a path of a JSON document holds a value.
#
# Arguments:
#   1. path: Path to look up, as '_json_validate_path' takes it.
#   2. expected: Expected value, as JSON. A string carries its double quotes.
#   3. json: Document to check. Optional, defaults to the captured output.
#
# Globals:
#   output: Output captured by the last 'run' call.
#
# Examples:
#   assert_json_path_equal '.items[0].name' '"first"'
##
assert_json_path_equal() {
  if [ "$#" -lt 2 ]; then
    flunk "A JSON path and an expected value are required."
    return 1
  fi

  local path="${1}"
  local expected
  local json
  local result
  expected="$(_json_normalize "Expected JSON" "${2}")" || return 1
  json="$(_json_normalize "JSON" "${3-${output-}}")" || return 1
  result="$(_json_path_query "${path}" "${json}")" || return 1

  if [ "${result}" = "false" ]; then
    format_error "JSON path does not exist" "path" "${path}" "json" "${json}" | flunk
    return 1
  fi

  _json_assert_equal "JSON path does not equal value" "${expected}" "${result#*$'\n'}" "path" "${path}"
}

##
# Asserts that a path exists in a JSON document.
#
# A path holding 'null' or 'false' exists.
#
# Arguments:
#   1. path: Path to look up, as '_json_validate_path' takes it.
#   2. json: Document to check. Optional, defaults to the captured output.
#
# Globals:
#   output: Output captured by the last 'run' call.
##
assert_json_path_exists() {
  local path="${1-}"
  local json
  local result
  json="$(_json_normalize "JSON" "${2-${output-}}")" || return 1
  result="$(_json_path_query "${path}" "${json}")" || return 1

  if [ "${result}" != "false" ]; then
    return 0
  fi

  format_error "JSON path does not exist" "path" "${path}" "json" "${json}" | flunk
}

##
# Asserts that a path does not exist in a JSON document.
#
# A path holding 'null' or 'false' exists.
#
# Arguments:
#   1. path: Path to look up, as '_json_validate_path' takes it.
#   2. json: Document to check. Optional, defaults to the captured output.
#
# Globals:
#   output: Output captured by the last 'run' call.
##
assert_json_path_not_exists() {
  local path="${1-}"
  local json
  local result
  json="$(_json_normalize "JSON" "${2-${output-}}")" || return 1
  result="$(_json_path_query "${path}" "${json}")" || return 1

  if [ "${result}" = "false" ]; then
    return 0
  fi

  format_error "JSON path exists, but should not" "path" "${path}" "value" "${result#*$'\n'}" | flunk
}

##
## JSON processing.
##

##
# Runs jq on a value.
#
# Arguments:
#   1. input: Value to pass on STDIN.
#   2+. args: Arguments of jq.
#
# Outputs:
#   STDOUT: The output of jq, followed by its diagnostics when it fails.
##
_json_run() {
  local input="${1}"
  shift

  local result
  local code=0

  # Git Bash rewrites an argument holding a key such as "/users" to a Windows
  # path unless the conversion is turned off.
  result="$(MSYS2_ARG_CONV_EXCL='*' jq "$@" <<<"${input}" 2>&1)" || code=$?

  # A Windows build of jq ends its lines with CRLF. A carriage return inside a
  # JSON string is always escaped, so a raw one is never part of a value.
  printf '%s\n' "${result//$'\r'/}"

  return "${code}"
}

##
# Prints a JSON document with its keys sorted and its whitespace unified.
#
# Arguments:
#   1. subject: Name of the document, which opens the title of the report.
#   2. json: Document to normalize.
#
# Outputs:
#   STDOUT: The normalized document.
##
_json_normalize() {
  local subject="${1}"
  local json="${2}"

  if ! type -P jq >/dev/null; then
    flunk "JSON assertions require 'jq', which is not on 'PATH'. Install it, or allow it with 'mock_sandbox_allow' when the mock sandbox is enabled."
    return 1
  fi

  # jq reads any number of documents.
  # shellcheck disable=SC2016 # The interpolation belongs to jq.
  local program='if length == 1 then .[0] else error("expected 1 document, but got \(length)") end'

  local result
  if ! result="$(_json_run "${json}" --slurp --sort-keys "${program}")"; then
    format_error "${subject} is not valid" "json" "${json}" "reason" "${result}" | flunk
    return 1
  fi

  # jq accepts 'NaN' and 'Infinity', and prints them as other values. They are
  # looked for in the source text, outside its strings.
  local tokens
  tokens="$(LC_ALL=C sed -E 's/"([^"\\]|\\.)*"//g' <<<"${json}")"

  case "${tokens}" in
    *[Nn][Aa][Nn]* | *[Ii][Nn][Ff]*)
      format_error "${subject} is not valid" "json" "${json}" "reason" "NaN and Infinity are not JSON values" | flunk
      return 1
      ;;
  esac

  printf '%s\n' "${result}"
}

##
# Asserts that two normalized JSON documents are equal.
#
# Arguments:
#   1. title: Title of the report.
#   2. expected: Expected document.
#   3. actual: Actual document.
#   4+. key value: Rows to open the report with, given as a key and a value
#       each. Optional.
##
_json_assert_equal() {
  local title="${1}"
  local expected="${2}"
  local actual="${3}"
  shift 3

  # The text alone cannot decide, because '1' and '1.0' are the same number.
  local result
  result="$(_json_run "${expected}"$'\n'"${actual}" --slurp '.[0] == .[1]')"

  case "${result}" in
    true) return 0 ;;
    false) format_error "${title}" "$@" "expected" "${expected}" "actual" "${actual}" | flunk ;;
    *) flunk "Unable to compare JSON documents: ${result}." ;;
  esac
}

##
# Looks up a path in a normalized JSON document.
#
# Arguments:
#   1. path: Path to look up.
#   2. json: Document to search.
#
# Outputs:
#   STDOUT: 'true' and the value on the lines after it when the path exists,
#           'false' when it does not.
##
_json_path_query() {
  local path="${1}"
  local json="${2}"

  _json_validate_path "${path}" || return 1

  # Reading a missing key returns 'null', so each step of the path is checked
  # for existence instead.
  # shellcheck disable=SC2016 # The variables belong to jq.
  # kcov counts each line of a multi-line string as a line of code.
  # LCOV_EXCL_START
  local program='
    reduce $keys[] as $key ({found: true, value: .};
      .value as $value
      | ($value | type) as $type
      | if .found | not then .
        elif ($key | type) == "string" and $type == "object" and ($value | has($key)) then .value = $value[$key]
        elif ($key | type) == "number" and $type == "array" then
          (if $key < 0 then $key + ($value | length) else $key end) as $index
          | if $index >= 0 and $index < ($value | length) then .value = $value[$index] else .found = false end
        else .found = false end
    )
    | if .found then true, .value else false end
  '
  # LCOV_EXCL_STOP

  local result
  result="$(_json_run "${json}" --sort-keys "(null | path(${path})) as \$keys | ${program}")" || result="error: ${result}"

  case "${result}" in
    false | true$'\n'?*) printf '%s\n' "${result}" ;;
    *)
      flunk "Unable to look up JSON path '${path}': ${result}."
      return 1
      ;;
  esac
}

##
# Validates a JSON path.
#
# A path names a single location: '.' for the whole document, or any number of
# '.name', '."quoted name"', '["quoted name"]' and '[index]' steps opened by a
# dot. Any other jq filter is rejected, because it can return several values or
# compute one that the document does not hold.
#
# Arguments:
#   1. path: Path to validate.
##
_json_validate_path() {
  local path="${1}"

  local string='"([^"\\[:cntrl:]]|\\(["\\/bfnrt]|u[0-9a-fA-F]{4}))*"'
  local name="\\.([a-zA-Z_][a-zA-Z0-9_]*|${string})"
  local bracket="\\[(-?[0-9]+|${string})\\]"

  if ! string_match "${path}" "^(\\.|(${name}|\\.${bracket})(${name}|${bracket})*)\$" "regex" 1 "anywhere"; then
    flunk "JSON path '${path}' is not valid. Use a path such as '.items[0].name' or '.[\"quoted name\"]'."
    return 1
  fi
}
