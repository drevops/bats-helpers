#!/usr/bin/env bash
##
# @file
# Assertions for shell variables and arrays, taken by name, and for the
# variables a function leaks.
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
# Asserts that a function does not add, change or remove a variable outside it.
#
# The function is called directly, so its other effects stay in the test. It
# has to succeed.
#
# Arguments:
#   1. function: Name of the function.
#   2+. args: Arguments of the function. Optional.
#
# Examples:
#   assert_function_not_leaks version_bump "1.2.3"
##
assert_function_not_leaks() {
  _variable_assert_not_leaked " " "$@"
}

##
# Asserts that a function adds, changes or removes only the listed variables.
#
# A listed variable does not have to change.
#
# Arguments:
#   1. names: Names of the variables, separated by whitespace.
#   2. function: Name of the function.
#   3+. args: Arguments of the function. Optional.
#
# Examples:
#   assert_function_not_leaks_except "APP_ENV hosts" load_config "app.conf"
##
assert_function_not_leaks_except() {
  local -a _variable_names=()
  # 'read' returns non-zero at the end of the text.
  IFS=$' \t\n' read -r -d '' -a _variable_names <<<"${1-}" || true

  if [ "${#_variable_names[@]}" -eq 0 ]; then
    flunk "At least one variable name is required."
    return 1
  fi

  local _variable_allowed=" "
  local _variable_name

  for _variable_name in "${_variable_names[@]}"; do
    _variable_validate_name "${_variable_name}" || return 1
    _variable_allowed="${_variable_allowed}${_variable_name} "
  done

  shift

  _variable_assert_not_leaked "${_variable_allowed}" "$@"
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
  _variable_validate_name "${1}" || return 1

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
# Fails when a variable name is not a plain identifier.
#
# Arguments:
#   1. name: Name to check.
##
_variable_validate_name() {
  case "${1}" in
    '' | [0-9]* | *[!A-Za-z0-9_]*)
      flunk "Variable name '${1}' is not valid."
      return 1
      ;;
  esac
}

##
## Leak detection.
##

##
# Asserts that a function leaks no variables other than the allowed ones.
#
# Arguments:
#   1. allowed: Names of the variables to ignore, each between spaces.
#   2. function: Name of the function.
#   3+. args: Arguments of the function. Optional.
##
_variable_assert_not_leaked() {
  local _variable_allowed="${1}"
  shift

  if [ "$#" -eq 0 ]; then
    flunk "A function name is required."
    return 1
  fi

  if ! declare -F -- "${1}" >/dev/null; then
    flunk "Function '${1}' is not defined."
    return 1
  fi

  local _variable_path="${PATH-}"
  local -a _variable_names=()
  local -A _variable_state=()

  _variable_run_isolated _variable_snapshot "before" "${_variable_allowed}"

  # In an '||' list, Bash would ignore 'errexit' inside the function.
  "$@"
  local _variable_status="$?"

  _variable_run_isolated _variable_snapshot "after" "${_variable_allowed}"

  # The report runs external commands, and the function can leak these.
  local PATH="${_variable_path}"
  local IFS=$' \t\n'

  local _variable_added=""
  local _variable_changed=""
  local _variable_removed=""
  local _variable_expected=""
  local _variable_actual=""

  _variable_run_isolated _variable_compare

  local -a _variable_rows=("function" "${1}")

  if [ -n "${_variable_added}" ]; then
    _variable_rows+=("added" "${_variable_added%$'\n'}")
  fi

  if [ -n "${_variable_removed}" ]; then
    _variable_rows+=("removed" "${_variable_removed%$'\n'}")
  fi

  if [ -n "${_variable_changed}" ]; then
    _variable_rows+=("changed" "${_variable_changed%$'\n'}" "expected" "${_variable_expected%$'\n'}" "actual" "${_variable_actual%$'\n'}")
  fi

  if [ "${#_variable_rows[@]}" -gt 2 ]; then
    format_error "Function leaks variables, but should not" "${_variable_rows[@]}" | flunk
    return 1
  fi

  if [ "${_variable_status}" -ne 0 ]; then
    format_error "Function failed, but should have succeeded" "function" "${1}" "status" "${_variable_status}" | flunk
    return 1
  fi
}

##
# Runs a function without the 'DEBUG' trap of bats-core and with case-sensitive
# matching.
#
# With 'functrace' on, the trap runs for each command of the function, which
# is slow in a loop over every variable. With 'nocasematch' on in the consumer's
# shell, 'case' would treat names and values that differ only in case as equal.
#
# Arguments:
#   1. function: Name of the function.
#   2+. args: Arguments of the function. Optional.
##
_variable_run_isolated() {
  local _variable_nocasematch=0

  if shopt -q nocasematch; then
    _variable_nocasematch=1
    shopt -u nocasematch
  fi

  case "$-" in
    *T*)
      set +T
      "$@"
      set -T
      ;;
    *) "$@" ;;
  esac

  if [ "${_variable_nocasematch}" = "1" ]; then
    shopt -s nocasematch
  fi
}

##
# Compares the recorded declarations.
#
# The caller's variables are resolved through Bash dynamic scoping.
#
# Globals:
#   _variable_names, _variable_state: Filled by '_variable_snapshot'.
#   _variable_added, _variable_removed: Declarations of the variables added or
#     removed, 1 per line. Appended to.
#   _variable_changed: Names of the variables changed, 1 per line. Appended to.
#   _variable_expected, _variable_actual: Declarations of the changed variables
#     before and after, 1 per line. Appended to.
##
_variable_compare() {
  local _variable_name
  local _variable_before
  local _variable_after

  for _variable_name in "${_variable_names[@]}"; do
    _variable_before="${_variable_state["before:${_variable_name}"]-}"
    _variable_after="${_variable_state["after:${_variable_name}"]-}"

    if [ -z "${_variable_before}" ]; then
      _variable_added="${_variable_added}${_variable_after}"$'\n'
      continue
    fi

    if [ -z "${_variable_after}" ]; then
      _variable_removed="${_variable_removed}${_variable_before}"$'\n'
      continue
    fi

    case "${_variable_after}" in "${_variable_before}") continue ;; esac

    _variable_changed="${_variable_changed}${_variable_name}"$'\n'
    _variable_expected="${_variable_expected}${_variable_before}"$'\n'
    _variable_actual="${_variable_actual}${_variable_after}"$'\n'
  done
}

##
# Records the declaration of every variable.
#
# The caller's variables are resolved through Bash dynamic scoping.
#
# Arguments:
#   1. phase: 'before' or 'after'.
#   2. allowed: Names of the variables to leave out, each between spaces.
#
# Globals:
#   _variable_names: Array the caller declares. The names not recorded before
#     are appended to it.
#   _variable_state: Associative array the caller declares, filled with the
#     declarations by 'phase:name'.
##
_variable_snapshot() {
  local _variable_name
  local _variable_text

  while IFS= read -r -d '' _variable_name && IFS= read -r -d '' _variable_text; do
    _variable_text="${_variable_text%$'\n'}"

    case "${_variable_text}" in
      '') continue ;;
      "declare -A"*=*) _variable_describe_map "${_variable_name}" ;;
    esac

    if [ -z "${_variable_state["before:${_variable_name}"]+x}" ]; then
      _variable_names+=("${_variable_name}")
    fi

    _variable_state["${1}:${_variable_name}"]="${_variable_text}"
  done < <(_variable_dump "${2}")
}

##
# Prints the name and the declaration of every variable.
#
# The variables that Bash, bats-core and the library change by themselves are
# left out.
#
# Arguments:
#   1. allowed: Names of the variables to leave out, each between spaces.
#
# Outputs:
#   STDOUT: The name and the declaration of each variable, each followed by a
#     null byte.
##
_variable_dump() {
  local -a _variable_dumped=()
  mapfile -t _variable_dumped < <(compgen -v)

  local _variable_name

  for _variable_name in "${_variable_dumped[@]}"; do
    case "${_variable_name}" in
      _ | BASH | BASHOPTS | BASHPID | BASH_* | SHELLOPTS | FUNCNAME | PIPESTATUS | LINENO | HISTCMD) continue ;;
      RANDOM | SRANDOM | SECONDS | EPOCHSECONDS | EPOCHREALTIME) continue ;;
      # Bash sets these when the directory or the size of the terminal changes.
      PWD | OLDPWD | DIRSTACK | COLUMNS | LINES) continue ;;
      BATS_* | bats_* | _bats_* | __bats_* | _variable_* | _array_*) continue ;;
    esac

    case "${1}" in *" ${_variable_name} "*) continue ;; esac

    printf '%s\0' "${_variable_name}"
    declare -p "${_variable_name}" 2>/dev/null || true
    printf '\0'
  done
}

##
# Describes an associative array in the order of its sorted keys.
#
# Bash prints the elements in the order of its hash table, which can differ
# between 2 arrays that hold the same elements.
#
# Arguments:
#   1. name: Name of the array.
#
# Globals:
#   _variable_text: Declaration the caller holds, rewritten in place.
##
_variable_describe_map() {
  local -a _array_keys=()
  local -a _array_elements=()
  _array_load "${1}" || return 1

  _variable_text="${_variable_text%%=*}=("

  local _array_pair
  local _array_i

  for ((_array_i = 0; _array_i < ${#_array_keys[@]}; _array_i++)); do
    printf -v _array_pair '[%q]=%q ' "${_array_keys[_array_i]}" "${_array_elements[_array_i]}"
    _variable_text="${_variable_text}${_array_pair}"
  done

  _variable_text="${_variable_text% })"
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

  format_error "${_array_title}" "array" "${1}" "${_array_subject}" "${2}" "elements" "$(_array_list_keyed)" | flunk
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

  # 'case' would follow the 'nocasematch' option of the consumer's shell and
  # sort an indexed array too.
  if [ "${_array_declared:0:10}" = "declare -A" ]; then
    _array_sort
  fi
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
