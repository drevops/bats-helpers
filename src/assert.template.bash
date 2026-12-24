#!/usr/bin/env bash
##
# @file
# Assertions comparing values with templates, whose lines can carry patterns.
#

##
# Asserts that the output of the last command equals a template.
#
# Arguments:
#   1. template: Expected output, where a line ending in a marker is a rule, see
#      '_template_parse'. Optional, read from STDIN when omitted.
#
# Globals:
#   output: Output captured by the last 'run' call.
##
assert_output_equals_template() {
  # shellcheck disable=SC2154
  _template_assert "output" "${output-}" "$@"
}

##
# Asserts that the standard error of the last command equals a template.
#
# Arguments:
#   1. template: Expected standard error, where a line ending in a marker is a
#      rule, see '_template_parse'. Optional, read from STDIN when omitted.
#
# Globals:
#   stderr: Standard error captured by the last 'run --separate-stderr' call.
##
assert_stderr_equals_template() {
  assert_stderr_captured || return 1

  # shellcheck disable=SC2154
  _template_assert "stderr" "${stderr-}" "$@"
}

##
# Asserts that a string equals a template.
#
# Arguments:
#   1. string: String to compare.
#   2. template: Expected string, where a line ending in a marker is a rule, see
#      '_template_parse'.
##
assert_string_equals_template() {
  if [ "$#" -ne 2 ]; then
    flunk "A string and a template are required."
    return 1
  fi

  _template_assert "string" "$@"
}

##
## Comparison.
##

##
# Asserts that a value equals a template.
#
# Arguments:
#   1. subject: What the value is - 'string', 'output' or 'stderr'.
#   2. value: Value to compare.
#   3. template: Template to compare with. Optional, read from STDIN when
#      omitted.
##
_template_assert() {
  local subject="${1}"
  local value="${2}"
  local template

  if [ "$#" -eq 2 ]; then
    if ! template="$(cat -)"; then
      flunk "Unable to read the template from STDIN."
      return 1
    fi
  elif [ "$#" -eq 3 ]; then
    template="${3}"
  else
    flunk "A single template is required."
    return 1
  fi

  local -a template_lines=()
  local -a template_modes=()
  local -a template_texts=()
  local -a template_quantifiers=()
  _template_parse "${template}" || return 1

  # The here-string ends the value with one more newline, so a trailing newline
  # in the value becomes a last empty line.
  local -a actual_lines=()
  mapfile -t actual_lines <<<"${value}"

  # An empty value is 1 empty line or no lines at all, and only the second reads
  # as every optional line being absent.
  case "${value}" in '') ! _template_is_optional || return 0 ;; esac

  local -a merged_lines=()
  local limit_exceeded=0
  _template_align && return 0

  local merged
  printf -v merged '%s\n' "${merged_lines[@]}"

  local -a rows=("expected" "${template}" "actual" "${merged%$'\n'}")
  [ "${limit_exceeded}" = "0" ] || rows+=("note" "the difference is too large to align, so it can hold lines that match a rule")

  format_error "$(_string_subject_noun "${subject}") does not equal template" "${rows[@]}" | flunk
}

##
# Reads a template into the caller's arrays.
#
# A line ending in ' (<mode>)' is a rule, and the marker is not part of its
# text. The mode is 'literal', 'regex' or 'format'. It can be followed by '?'
# for a line that may be absent, '+' for a line that may repeat, or '*' for
# both. Only the last marker of a line is read, so ' (literal)' escapes a line
# that ends in a marker. Every other line is literal.
#
# Arguments:
#   1. template: Template to read.
#
# Globals:
#   template_lines: Array the caller declares, filled with the lines as written.
#   template_modes: Array the caller declares, filled with 'literal' or 'regex'.
#   template_texts: Array the caller declares, filled with the text or the
#     expression each line is matched with. An expression leaves out the
#     carriage return at the end of its line.
#   template_quantifiers: Array the caller declares, filled with '?', '+', '*'
#     or an empty string.
##
_template_parse() {
  mapfile -t template_lines <<<"${1}"

  local index
  local text
  local mode
  local quantifier
  local carriage_return
  local match_status

  for index in "${!template_lines[@]}"; do
    text="${template_lines[index]}"
    mode="literal"
    quantifier=""
    carriage_return=""

    case "${text}" in
      *$'\r')
        carriage_return=$'\r'
        text="${text%$'\r'}"
        ;;
    esac

    if _template_read_marker "${text}"; then
      text="${text%" (${mode}${quantifier})"}"
    fi

    case "${mode}" in
      format)
        if ! _string_format_is_valid "${text}"; then
          flunk "Unknown format placeholder in '${text}' on line $((index + 1)) of the template. Use '%d', '%f', '%s' or '%%'."
          return 1
        fi

        # The anchors keep the expression of an empty format from being empty.
        text="^$(string_format_to_regex "${text}")\$"
        mode="regex"
        ;;
      regex)
        # Whether an empty expression compiles depends on the platform.
        if [ -z "${text}" ]; then
          flunk "Empty regular expression on line $((index + 1)) of the template."
          return 1
        fi

        match_status=0
        string_match "" "${text}" "regex" 1 "anywhere" || match_status=$?

        if [ "${match_status}" -eq 2 ]; then
          flunk "Invalid regular expression '${text}' on line $((index + 1)) of the template."
          return 1
        fi
        ;;
      *)
        text="${text}${carriage_return}"
        ;;
    esac

    template_modes+=("${mode}")
    template_texts+=("${text}")
    template_quantifiers+=("${quantifier}")
  done
}

##
# Reads the marker at the end of a line into the caller's variables.
#
# Arguments:
#   1. line: Line to read, without a carriage return at its end.
#
# Globals:
#   mode: Variable the caller declares, set to the mode the marker names.
#   quantifier: Variable the caller declares, set to '?', '+', '*' or an empty
#     string.
#
# Returns:
#   0 when the line ends in a marker, 1 when it does not.
##
_template_read_marker() {
  case "${1}" in
    *" ("*")") ;;
    *) return 1 ;;
  esac

  local marker="${1##*" ("}"
  marker="${marker%")"}"
  local name="${marker%[?+*]}"

  # 'case' would follow the 'nocasematch' option of the consumer's shell.
  if [ "${name}" = "literal" ] || [ "${name}" = "regex" ] || [ "${name}" = "format" ]; then
    mode="${name}"
    quantifier="${marker#"${name}"}"
    return 0
  fi

  return 1
}

##
# Reports whether every line of the template may be absent.
#
# Globals:
#   template_quantifiers: See '_template_parse'.
#
# Returns:
#   0 when every line may be absent, 1 when any is required.
##
_template_is_optional() {
  local quantifier

  for quantifier in "${template_quantifiers[@]}"; do
    case "${quantifier}" in '' | '+') return 1 ;; esac
  done

  return 0
}

##
## Alignment.
##

##
# Aligns the lines of a value with the lines of a template.
#
# The search visits states in the order of their cost, which is the number of
# required template lines left out plus the number of value lines no rule
# matches. The value equals the template when the end is reached at cost 0, and
# otherwise the first path to reach the end has the fewest differences.
#
# A state is '<template index> <value index> <repeating>', where the last is '1'
# once the repeated line at that index has matched.
#
# Globals:
#   template_lines, template_modes, template_texts, template_quantifiers: See
#     '_template_parse'.
#   actual_lines: Lines of the value.
#   merged_lines: Array the caller declares, filled with the lines of the value,
#     where the lines a rule matches are replaced by that rule. A rule whose
#     line may be absent is included when no line matches it.
#   limit_exceeded: Variable the caller declares, set to '1' when the difference
#     is too large to align, so the rest of the value is included as it is.
#
# Returns:
#   0 when every line matches, 1 when the value differs from the template.
##
_template_align() {
  local states_limit=10000

  local template_count="${#template_lines[@]}"
  local actual_count="${#actual_lines[@]}"

  local -A parents=()
  local -a stack=("0 0 0")
  local -a stack_parents=("start")
  local -a next=()
  local -a next_parents=()

  local cost=0
  local visited=0
  local furthest="0 0 0"
  local furthest_sum=0
  local state
  local top
  local i
  local j
  local repeating
  local quantifier
  local matches

  ##
  ## Search.
  ##

  while true; do
    if [ "${#stack[@]}" -eq 0 ]; then
      cost=$((cost + 1))
      stack=("${next[@]}")
      stack_parents=("${next_parents[@]}")
      next=()
      next_parents=()
    fi

    top=$((${#stack[@]} - 1))
    state="${stack[top]}"

    if [ -n "${parents[${state}]+x}" ]; then
      unset "stack[top]" "stack_parents[top]"
      continue
    fi

    parents["${state}"]="${stack_parents[top]}"
    unset "stack[top]" "stack_parents[top]"
    _template_read_state "${state}"

    if [ $((i + j)) -gt "${furthest_sum}" ]; then
      furthest="${state}"
      furthest_sum=$((i + j))
    fi

    if [ "${i}" -eq "${template_count}" ] && [ "${j}" -eq "${actual_count}" ]; then
      [ "${cost}" -gt 0 ] || return 0
      break
    fi

    visited=$((visited + 1))

    if [ "${cost}" -gt 0 ] && [ "${visited}" -gt "${states_limit}" ]; then
      limit_exceeded=1
      break
    fi

    matches=0
    ! _template_line_matches "${i}" "${j}" || matches=1
    quantifier="${template_quantifiers[i]-}"

    # The stack is read from its end, so the last state added is tried first.
    if [ "${repeating}" = "1" ]; then
      _template_add_state stack "$((i + 1)) ${j} 0"
    elif [ "${i}" -lt "${template_count}" ]; then
      case "${quantifier}" in
        '?' | '*') _template_add_state stack "$((i + 1)) ${j} 0" ;;
        *) [ "${matches}" = "1" ] || _template_add_state next "$((i + 1)) ${j} 0" ;;
      esac
    fi

    if [ "${matches}" = "1" ]; then
      case "${quantifier}" in
        '+' | '*') _template_add_state stack "${i} $((j + 1)) 1" ;;
        *) _template_add_state stack "$((i + 1)) $((j + 1)) 0" ;;
      esac
    elif [ "${j}" -lt "${actual_count}" ]; then
      _template_add_state next "${i} $((j + 1)) ${repeating}"
    fi
  done

  ##
  ## Lines along the path.
  ##

  # The search stops at its limit before it reaches the end.
  [ "${limit_exceeded}" = "0" ] || state="${furthest}"

  local -a path=()

  while [ "${state}" != "start" ]; do
    path+=("${state}")
    state="${parents[${state}]}"
  done

  local step
  local from_i=0
  local from_j=0
  local from_repeating=0

  for ((step = ${#path[@]} - 1; step >= 0; step--)); do
    _template_read_state "${path[step]}"

    if [ "${j}" -eq "${from_j}" ]; then
      # A repeated line was added when it first matched.
      if [ "${i}" -gt "${from_i}" ] && [ "${from_repeating}" = "0" ]; then
        case "${template_quantifiers[from_i]}" in '?' | '*') merged_lines+=("${template_lines[from_i]}") ;; esac
      fi
    elif [ "${i}" -gt "${from_i}" ] || [ "${repeating}" -gt "${from_repeating}" ]; then
      merged_lines+=("${template_lines[from_i]}")
    elif ! _template_line_matches "${from_i}" "${from_j}"; then
      _template_add_actual "${actual_lines[from_j]}"
    fi

    from_i="${i}"
    from_j="${j}"
    from_repeating="${repeating}"
  done

  for (( ; j < actual_count; j++)); do
    _template_add_actual "${actual_lines[j]}"
  done

  return 1
}

##
# Reads the parts of a state into the caller's variables.
#
# Arguments:
#   1. state: State to read.
#
# Globals:
#   i, j, repeating: Variables the caller declares, set to the parts of the
#     state, see '_template_align'.
##
_template_read_state() {
  i="${1%% *}"
  j="${1#* }"
  j="${j% *}"
  repeating="${1##* }"
}

##
# Adds a state to a list of the search, reached from the current state.
#
# Arguments:
#   1. list: List to add to. 'stack' for a state of the same cost, 'next' for a
#      state that costs 1 more.
#   2. state: State to add.
#
# Globals:
#   state: Current state of the search.
#   stack, stack_parents, next, next_parents: See '_template_align'.
##
_template_add_state() {
  if [ "${1}" = "stack" ]; then
    stack+=("${2}")
    stack_parents+=("${state}")
  else
    next+=("${2}")
    next_parents+=("${state}")
  fi
}

##
# Adds a line of the value that no rule matches to the merged lines.
#
# A line that ends in a marker is added in its escaped form, so it cannot be
# identical to the rule it did not match.
#
# Arguments:
#   1. line: Line to add.
#
# Globals:
#   merged_lines: See '_template_align'.
##
_template_add_actual() {
  local line="${1}"
  local carriage_return=""
  local mode
  local quantifier

  case "${line}" in
    *$'\r')
      carriage_return=$'\r'
      line="${line%$'\r'}"
      ;;
  esac

  ! _template_read_marker "${line}" || line="${line} (literal)"

  merged_lines+=("${line}${carriage_return}")
}

##
# Reports whether a line of the value matches a line of the template.
#
# Arguments:
#   1. template_index: Index of the template line.
#   2. actual_index: Index of the line of the value.
#
# Globals:
#   template_lines, template_modes, template_texts: See '_template_parse'.
#   actual_lines: Lines of the value.
#
# Returns:
#   0 when the line matches, 1 when it does not or either index is past the end.
##
_template_line_matches() {
  if [ "${1}" -ge "${#template_texts[@]}" ] || [ "${2}" -ge "${#actual_lines[@]}" ]; then
    return 1
  fi

  local line="${actual_lines[${2}]}"

  if [ "${template_modes[${1}]}" != "regex" ]; then
    [ "${template_texts[${1}]}" = "${line}" ]
    return
  fi

  case "${template_lines[${1}]}" in
    *$'\r')
      case "${line}" in
        *$'\r') line="${line%$'\r'}" ;;
        *) return 1 ;;
      esac
      ;;
  esac

  _string_line_matches "${line}" "${template_texts[${1}]}"
}
