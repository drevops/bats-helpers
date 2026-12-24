#!/usr/bin/env bash
##
# @file
# Assertions for shell variables and arrays, taken by name.
#
# Every local is prefixed with '_variable_' or '_array_'. A plain name would
# hide the variable under test, and fails to declare when a read-only global
# has the same name.
#

##
# Asserts that a variable is set. An empty value counts as set.
#
# Arguments:
#   1. name: Name of the variable.
##
assert_variable_set() {
  _variable_assert "set" "1" "$@"
}

##
# Asserts that a variable is not set.
#
# Arguments:
#   1. name: Name of the variable.
##
assert_variable_not_set() {
  _variable_assert "set" "0" "$@"
}

##
# Asserts that a variable is exported.
#
# Arguments:
#   1. name: Name of the variable.
##
assert_variable_exported() {
  _variable_assert "exported" "1" "$@"
}

##
# Asserts that a variable is not exported.
#
# Arguments:
#   1. name: Name of the variable.
##
assert_variable_not_exported() {
  _variable_assert "exported" "0" "$@"
}

##
# Asserts that a variable is read-only.
#
# Arguments:
#   1. name: Name of the variable.
##
assert_variable_readonly() {
  _variable_assert "read-only" "1" "$@"
}

##
# Asserts that a variable is not read-only.
#
# Arguments:
#   1. name: Name of the variable.
##
assert_variable_not_readonly() {
  _variable_assert "read-only" "0" "$@"
}

##
# Asserts that an array holds exactly the given elements, in order.
#
# The elements of an associative array are taken in the order of its sorted
# keys.
#
# Arguments:
#   1. name: Name of the array.
#   2+. elements: Expected elements. None for an empty array.
#
# Examples:
#   assert_array_equal files "a.txt" "b c.txt"
##
assert_array_equal() {
  _array_assert_equal "1" "$@"
}

##
# Asserts that an array does not hold exactly the given elements, in order.
#
# Arguments:
#   1. name: Name of the array.
#   2+. elements: Elements, as 'assert_array_equal' takes them.
##
assert_array_not_equal() {
  _array_assert_equal "0" "$@"
}

##
# Asserts that an array has an element equal to a value.
#
# Arguments:
#   1. name: Name of the array.
#   2. element: Expected element, compared exactly.
##
assert_array_has_element() {
  _array_assert_has "element" "1" "$@"
}

##
# Asserts that an array has no element equal to a value.
#
# Arguments:
#   1. name: Name of the array.
#   2. element: Unexpected element, compared exactly.
##
assert_array_not_has_element() {
  _array_assert_has "element" "0" "$@"
}

##
# Asserts that an array has a key.
#
# Arguments:
#   1. name: Name of the array.
#   2. key: Expected key, or the index in an indexed array, compared exactly.
##
assert_array_has_key() {
  _array_assert_has "key" "1" "$@"
}

##
# Asserts that an array does not have a key.
#
# Arguments:
#   1. name: Name of the array.
#   2. key: Unexpected key, or the index in an indexed array, compared exactly.
##
assert_array_not_has_key() {
  _array_assert_has "key" "0" "$@"
}

##
# Asserts that an array has a number of elements.
#
# Arguments:
#   1. name: Name of the array.
#   2. length: Expected number of elements.
##
assert_array_has_length() {
  _array_assert_length "1" "$@"
}

##
# Asserts that an array does not have a number of elements.
#
# Arguments:
#   1. name: Name of the array.
#   2. length: Unexpected number of elements.
##
assert_array_not_has_length() {
  _array_assert_length "0" "$@"
}

##
## Variable processing.
##

##
# Asserts whether a variable has a property.
#
# Arguments:
#   1. property: 'set', 'exported' or 'read-only'.
#   2. expected: '1' when the variable should have it, '0' when it should not.
#   3. name: Name of the variable.
##
_variable_assert() {
  local _variable_property="${1}"
  local _variable_expected="${2}"
  shift 2

  if [ "$#" -ne 1 ]; then
    flunk "A single variable name is required."
    return 1
  fi

  local _variable_declared
  _variable_declared="$(_variable_declaration "${1}")" || return 1

  local _variable_flags="${_variable_declared#declare -}"
  _variable_flags="${_variable_flags%% *}"

  local _variable_actual=0

  case "${_variable_property}" in
    set) _variable_is_set "${1}" "${_variable_declared}" && _variable_actual=1 ;;
    exported) case "${_variable_flags}" in *x*) _variable_actual=1 ;; esac ;;
    read-only) case "${_variable_flags}" in *r*) _variable_actual=1 ;; esac ;;
  esac

  if [ "${_variable_actual}" = "${_variable_expected}" ]; then
    return 0
  fi

  local _variable_title="Variable is not ${_variable_property}"

  if [ "${_variable_expected}" = "0" ]; then
    _variable_title="Variable is ${_variable_property}, but should not be"
  fi

  local -a _variable_rows=("variable" "${1}")

  if [ -n "${_variable_declared}" ]; then
    _variable_rows+=("declaration" "${_variable_declared}")
  fi

  format_error "${_variable_title}" "${_variable_rows[@]}" | flunk
}

##
# Reports whether a variable is set.
#
# Arguments:
#   1. name: Valid name of the variable.
#   2. declaration: Declaration of the variable, or an empty string.
#
# Returns:
#   0 when the variable is set, 1 when it is not.
##
_variable_is_set() {
  case "${2}" in
    # An expansion by name reads only element 0 of an array.
    "declare -a"*=* | "declare -A"*=*) return 0 ;;
  esac

  [ -n "${!1+x}" ]
}

##
# Prints the declaration of a variable, as 'declare -p' does.
#
# Arguments:
#   1. name: Name of the variable.
#
# Outputs:
#   STDOUT: The declaration. Nothing when the variable does not exist.
##
_variable_declaration() {
  case "${1}" in
    '' | [0-9]* | *[!A-Za-z0-9_]*)
      flunk "Variable name '${1}' is not valid."
      return 1
      ;;
  esac

  local _variable_text
  _variable_text="$(declare -p "${1}" 2>/dev/null)" || true

  case "${_variable_text%%=*}" in
    "declare -"*n*" ${1}")
      flunk "Variable '${1}' is a name reference. Pass the name of the variable it refers to."
      return 1
      ;;
  esac

  printf '%s\n' "${_variable_text}"
}

##
## Array processing.
##

##
# Asserts whether an array holds exactly the given elements.
#
# Arguments:
#   1. expected: '1' when they should be equal, '0' when they should not.
#   2. name: Name of the array.
#   3+. elements: Elements to compare with.
##
_array_assert_equal() {
  local _array_expected="${1}"
  shift

  if [ "$#" -eq 0 ]; then
    flunk "An array name is required."
    return 1
  fi

  local -a _array_keys=()
  local -a _array_elements=()
  _array_load "${1}" || return 1

  local _array_name="${1}"
  shift

  local -a _array_others=("$@")
  local _array_equal=1
  local _array_i

  if [ "${#_array_elements[@]}" -ne "$#" ]; then
    _array_equal=0
  else
    for ((_array_i = 0; _array_i < $#; _array_i++)); do
      if [ "${_array_elements[_array_i]}" != "${_array_others[_array_i]}" ]; then
        _array_equal=0
        break
      fi
    done
  fi

  if [ "${_array_equal}" = "${_array_expected}" ]; then
    return 0
  fi

  if [ "${_array_expected}" = "0" ]; then
    format_error "Array equals the elements, but should not" "array" "${_array_name}" "elements" "$(_array_list "$@")" | flunk
    return 1
  fi

  format_error "Array does not equal the elements" "array" "${_array_name}" "expected" "$(_array_list "$@")" "actual" "$(_array_list "${_array_elements[@]}")" | flunk
}

##
# Asserts whether an array has an element or a key.
#
# Arguments:
#   1. subject: 'element' or 'key'.
#   2. expected: '1' when the array should have it, '0' when it should not.
#   3. name: Name of the array.
#   4. value: Element or key to look for.
##
_array_assert_has() {
  local _array_subject="${1}"
  local _array_expected="${2}"
  shift 2

  if [ "$#" -ne 2 ]; then
    flunk "An array name and a single ${_array_subject} are required."
    return 1
  fi

  local -a _array_keys=()
  local -a _array_elements=()
  _array_load "${1}" || return 1

  local -a _array_candidates=("${_array_elements[@]}")

  if [ "${_array_subject}" = "key" ]; then
    _array_candidates=("${_array_keys[@]}")
  fi

  local _array_found=0
  local _array_candidate

  for _array_candidate in "${_array_candidates[@]}"; do
    if [ "${_array_candidate}" = "${2}" ]; then
      _array_found=1
      break
    fi
  done

  if [ "${_array_found}" = "${_array_expected}" ]; then
    return 0
  fi

  local _array_title="Array does not have the ${_array_subject}"

  if [ "${_array_expected}" = "0" ]; then
    _array_title="Array has the ${_array_subject}, but should not"
  fi

  format_error "${_array_title}" "array" "${1}" "${_array_subject}" "$(_array_list "${2}")" "elements" "$(_array_list_keyed)" | flunk
}

##
# Asserts whether an array has a number of elements.
#
# Arguments:
#   1. expected: '1' when the array should have it, '0' when it should not.
#   2. name: Name of the array.
#   3. length: Number of elements.
##
_array_assert_length() {
  local _array_expected="${1}"
  shift

  if [ "$#" -ne 2 ]; then
    flunk "An array name and a length are required."
    return 1
  fi

  case "${2}" in
    '' | *[!0-9]*)
      flunk "Length '${2}' is not a whole number."
      return 1
      ;;
  esac

  local -a _array_keys=()
  local -a _array_elements=()
  _array_load "${1}" || return 1

  local _array_equal=0

  if [ "${#_array_elements[@]}" -eq "${2}" ]; then
    _array_equal=1
  fi

  if [ "${_array_equal}" = "${_array_expected}" ]; then
    return 0
  fi

  if [ "${_array_expected}" = "0" ]; then
    format_error "Array has the length, but should not" "array" "${1}" "length" "${2}" "elements" "$(_array_list_keyed)" | flunk
    return 1
  fi

  format_error "Array does not have the expected length" "array" "${1}" "expected" "${2}" "actual" "${#_array_elements[@]}" "elements" "$(_array_list_keyed)" | flunk
}

##
# Loads the keys and the elements of an array into the caller's variables.
#
# The variables are resolved through Bash dynamic scoping. An associative array
# is loaded in the byte order of its keys, because Bash keeps no order for it.
#
# Arguments:
#   1. name: Name of the array.
#
# Globals:
#   _array_keys: Array the caller declares, filled with the keys.
#   _array_elements: Array the caller declares, filled with the elements at the
#     same positions.
##
_array_load() {
  local _array_declared
  _array_declared="$(_variable_declaration "${1}")" || return 1

  case "${_array_declared}" in
    "declare -a"* | "declare -A"*) ;;
    '')
      flunk "Variable '${1}' is not set."
      return 1
      ;;
    *)
      flunk "Variable '${1}' is not an array."
      return 1
      ;;
  esac

  # Only the validated name is evaluated. Some Bash versions do not quote the
  # keys that 'declare -p' prints, so its output is not safe to evaluate.
  eval "_array_keys=(\"\${!${1}[@]}\")"
  eval "_array_elements=(\"\${${1}[@]}\")"

  case "${_array_declared}" in
    "declare -A"*) _array_sort ;;
  esac
}

##
# Sorts the caller's keys and elements by key.
#
# Globals:
#   _array_keys, _array_elements: Arrays the caller declares, sorted in place.
##
_array_sort() {
  local _array_key
  local _array_element
  local _array_i
  local _array_j

  for ((_array_i = 1; _array_i < ${#_array_keys[@]}; _array_i++)); do
    _array_key="${_array_keys[_array_i]}"
    _array_element="${_array_elements[_array_i]}"

    for ((_array_j = _array_i; _array_j > 0; _array_j--)); do
      # Unlike '[[ ]]', '[ ]' compares bytes in every locale.
      if ! [ "${_array_keys[_array_j - 1]}" \> "${_array_key}" ]; then
        break
      fi

      _array_keys[_array_j]="${_array_keys[_array_j - 1]}"
      _array_elements[_array_j]="${_array_elements[_array_j - 1]}"
    done

    _array_keys[_array_j]="${_array_key}"
    _array_elements[_array_j]="${_array_element}"
  done
}

##
# Lists values for a report.
#
# Arguments:
#   1+. values: Values to list. Optional.
#
# Outputs:
#   STDOUT: 1 line per value, quoted by '_mock_log_quote', or '(none)'.
##
_array_list() {
  if [ "$#" -eq 0 ]; then
    printf '(none)\n'
    return 0
  fi

  local _array_value

  for _array_value in "$@"; do
    printf '%s\n' "$(_mock_log_quote "${_array_value}")"
  done
}

##
# Lists the caller's elements with their keys for a report.
#
# Globals:
#   _array_keys, _array_elements: Arrays the caller declares.
#
# Outputs:
#   STDOUT: 1 '[key] element' line per element, or '(none)'.
##
_array_list_keyed() {
  if [ "${#_array_keys[@]}" -eq 0 ]; then
    printf '(none)\n'
    return 0
  fi

  local _array_i
  local _array_key

  for ((_array_i = 0; _array_i < ${#_array_keys[@]}; _array_i++)); do
    _array_key="${_array_keys[_array_i]}"

    case "${_array_key}" in
      '' | *[!0-9]*) _array_key="$(_mock_log_quote "${_array_key}")" ;;
    esac

    printf '[%s] %s\n' "${_array_key}" "$(_mock_log_quote "${_array_elements[_array_i]}")"
  done
}
