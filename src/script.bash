#!/usr/bin/env bash
##
# @file
# Loading of functions from a script without running the script.
#

##
# Loads named functions from a script without running anything else in it.
#
# Every function is found before the first one is loaded, so a failure loads
# nothing. When the script defines a function more than once, the last
# definition is loaded.
#
# Call this directly. Calling it through 'run' or in a subshell loads the
# functions into that subshell only.
#
# Arguments:
#   1. file: Script that defines the functions.
#   2+. names: Names of the functions to load.
#
# Examples:
#   script_load_functions "./deploy.sh" version_is_valid
#   script_load_functions "./deploy.sh" version_is_valid version_bump
##
script_load_functions() {
  if [ "$#" -lt 2 ]; then
    flunk "A script file and at least one function name are required."
    return 1
  fi

  local file="${1}"
  shift

  if [ ! -f "${file}" ]; then
    format_error "File does not exist" "file" "${file}" | flunk
    return 1
  fi

  if [ ! -r "${file}" ]; then
    format_error "File is not readable" "file" "${file}" | flunk
    return 1
  fi

  local -a lines=()
  mapfile -t lines <"${file}"

  local name
  local definition
  local definitions=""

  for name in "$@"; do
    # The name becomes part of the code that is evaluated below.
    case "${name}" in
      '' | [!a-zA-Z0-9_]* | *[!a-zA-Z0-9_.:@%+,/-]*)
        flunk "Function name '${name}' is not supported."
        return 1
        ;;
    esac

    if ! (unset -f "${name}") 2>/dev/null; then
      flunk "Function '${name}' cannot be loaded: a read-only function has that name."
      return 1
    fi

    definition=""

    if ! _script_find_function "${name}"; then
      format_error "Function definition cannot be parsed" "function" "${name}" "file" "${file}" | flunk
      return 1
    fi

    if [ -z "${definition}" ]; then
      format_error "Function is not defined in the file" "function" "${name}" "file" "${file}" | flunk
      return 1
    fi

    definitions="${definitions}${definition}"$'\n'
  done

  eval "${definitions}"
}

##
# Finds the last definition of a function in a script.
#
# Arguments:
#   1. name: Name of the function.
#
# Globals:
#   lines: Lines of the script.
#   definition: Set to the code that defines the function. Left as it is when
#     the script does not define the function.
#
# Returns:
#   0 when the search is complete, 1 when a definition has no end that Bash
#   accepts.
##
_script_find_function() {
  local name="${1}"

  local index=0
  local start
  local closer

  while [ "${index}" -lt "${#lines[@]}" ]; do
    start="${index}"

    if _script_match_header "${name}" && ! _script_is_text "${start}"; then
      _script_read_definition "${start}" || return 1
    else
      index="${start}"
    fi

    index=$((index + 1))
  done
}

##
# Reports whether a function definition starts on the current line.
#
# Arguments:
#   1. name: Name of the function.
#
# Globals:
#   lines: Lines of the script.
#   index: Index of the line to check. Set to the line that opens the body.
#   closer: Set to the character that closes the body.
#
# Returns:
#   0 when a definition starts on the line, 1 when it does not.
##
_script_match_header() {
  local name="${1}"
  local pattern=$'^[ \t]*(function[ \t]+)?([^ \t()]+)[ \t]*(\\([ \t]*\\))?[ \t]*(.*)$'

  [[ ${lines[index]} =~ ${pattern} ]] || return 1
  [ "${BASH_REMATCH[2]}" = "${name}" ] || return 1
  [ -n "${BASH_REMATCH[1]}${BASH_REMATCH[3]}" ] || return 1

  local body="${BASH_REMATCH[4]}"

  # Blank lines and comments can separate the name from the body.
  while true; do
    case "${body}" in
      '{' | '{'[[:space:]\(\<\>]*)
        closer='}'
        return 0
        ;;
      '('*)
        closer=')'
        return 0
        ;;
      '' | '#'*) ;;
      *) return 1 ;;
    esac

    index=$((index + 1))
    [ "${index}" -lt "${#lines[@]}" ] || return 1

    body="${lines[index]}"
    body="${body#"${body%%[![:space:]]*}"}"
  done
}

##
# Reports whether a line is text in a here-document or a multi-line string.
#
# A line that is a syntax error in any code is inserted before the line. The
# script still parses only when the inserted line is text.
#
# Arguments:
#   1. index: Index of the line.
#
# Globals:
#   lines: Lines of the script.
#
# Returns:
#   0 when the line is text, 1 when it is code.
##
_script_is_text() {
  local index="${1}"
  local code

  printf -v code '%s\n' "${lines[@]:0:index}" ';; )' "${lines[@]:index}"

  # Code that needs 'extglob' would otherwise fail to parse for a reason other
  # than the inserted line.
  local status=0
  _script_parse "${code}" || status="$?"

  if [ "${status}" -eq 1 ]; then
    status=0
    (shopt -s extglob && _script_parse "${code}") || status="$?"
  fi

  # A here-document without an end elsewhere in the script is not an error.
  [ "${status}" -ne 1 ]
}

##
# Reads the code that defines a function.
#
# Arguments:
#   1. start: Index of the line the definition starts on.
#
# Globals:
#   lines: Lines of the script.
#   index: Index of the line that opens the body. Set to the last line of the
#     definition.
#   closer: Character that closes the body.
#   definition: Set to the code that defines the function.
#
# Returns:
#   0 when the definition is read, 1 when it has no end that Bash accepts.
##
_script_read_definition() {
  local start="${1}"

  local code=""
  if [ "${index}" -gt "${start}" ]; then
    printf -v code '%s\n' "${lines[@]:start:index-start}"
  fi

  # The body ends at the first closing character that completes the code.
  local rest
  while ! _script_read_body_line; do
    index=$((index + 1))
    [ "${index}" -lt "${#lines[@]}" ] || return 1
  done

  _script_read_redirections || return 1

  # The text of a here-document follows the line that opens it.
  local status=0
  _script_parse "${code}" || status="$?"

  while [ "${status}" -eq 2 ]; do
    index=$((index + 1))
    [ "${index}" -lt "${#lines[@]}" ] || return 1

    code="${code}"$'\n'"${lines[index]}"
    status=0
    _script_parse "${code}" || status="$?"
  done

  definition="${code}"
}

##
# Adds the current line to a definition, up to the end of the function body.
#
# Globals:
#   lines: Lines of the script.
#   index: Index of the line to add.
#   closer: Character that closes the body.
#   code: Code read so far. The line is appended to it.
#   rest: Set to the part of the line that follows the body.
#
# Returns:
#   0 when the body ends on the line, 1 when it does not.
##
_script_read_body_line() {
  local line="${lines[index]}"
  local seen=""
  local status

  rest="${line}"

  while true; do
    case "${rest}" in
      *"${closer}"*) ;;
      *) break ;;
    esac

    seen="${seen}${rest%%"${closer}"*}${closer}"
    rest="${rest#*"${closer}"}"

    # A brace closes a body only as a word of its own, so the brace of an
    # expansion is not worth parsing.
    if [ "${closer}" = '}' ]; then
      case "${seen}" in
        '}' | *[[:space:]\;\&\|\)]'}') ;;
        *) continue ;;
      esac

      case "${rest}" in
        '' | \\ | [[:space:]\;\&\|\(\)\<\>]*) ;;
        *) continue ;;
      esac
    fi

    status=0
    _script_parse "${code}${seen}" || status="$?"

    if [ "${status}" -ne 1 ]; then
      code="${code}${seen}"
      return 0
    fi
  done

  code="${code}${line}"$'\n'

  return 1
}

##
# Adds the redirections that follow a function body to its definition.
#
# Anything after the redirections is left out, because it is not part of the
# function.
#
# Globals:
#   lines: Lines of the script.
#   index: Index of the line the body ends on. Set to the line the redirections
#     end on.
#   code: Code up to the end of the body. The redirections are appended to it.
#   rest: The part of the line that follows the body.
#
# Returns:
#   0 when the end of the redirections is found, 1 when it is not.
##
_script_read_redirections() {
  local seen=""
  local status

  while true; do
    case "${rest}" in
      '&>'*) ;;
      # A backslash at the end of the line continues the redirections.
      \\)
        index=$((index + 1))
        [ "${index}" -lt "${#lines[@]}" ] || return 1

        seen="${seen}${rest}"$'\n'
        rest="${lines[index]}"
        continue
        ;;
      # An escaped separator is part of a word.
      \\?*)
        seen="${seen}${rest:0:2}"
        rest="${rest:2}"
        continue
        ;;
      '' | [\;\&\|\)]* | [[:space:]]'#'* | [[:space:]]'}'*)
        status=0
        _script_parse "${code}${seen}" || status="$?"

        if [ "${status}" -ne 1 ]; then
          code="${code}${seen}"
          return 0
        fi
        ;;
    esac

    [ -n "${rest}" ] || return 1

    seen="${seen}${rest:0:1}"
    rest="${rest:1}"
  done
}

##
# Parses code without running it.
#
# The code is parsed with the shell options of the test, such as 'extglob'.
#
# Arguments:
#   1. code: Code to parse.
#
# Returns:
#   0 when the code is complete, 1 when Bash rejects it, 2 when it is complete
#   except for the text of a here-document.
##
_script_parse() {
  local code="${1}"
  local warnings

  # Bash only warns about a here-document that has no end.
  warnings="$(
    # A trace that goes to STDERR would be read as a warning.
    [ "${BASH_XTRACEFD:-2}" != "2" ] || { set +x; } 2>/dev/null
    # Older Bash loses the status of the 'eval' when 'set -n' is still on at
    # the end of the substitution, so the option stays in a subshell.
    (eval "set -n"$'\n'"${code}") 2>&1
  )" || return 1

  [ -z "${warnings}" ] || return 2
}
