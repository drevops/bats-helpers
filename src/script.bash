#!/usr/bin/env bash
##
# @file
# Loading of functions from a script, and listing of the commands it refers to,
# without running the script.
#
# shellcheck disable=SC1003,SC2016,SC2030,SC2031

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

  local -a lines=()
  _script_read_file "${file}" || return 1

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

  # 'eval' would record this file as the source of the functions, and
  # 'mock_function' would then refuse them as library functions. A loaded
  # function can replace 'source' and 'builtin', but never '.', because its name
  # is not supported.
  # shellcheck disable=SC1091 # The code comes from the here-string.
  . /dev/stdin <<<"${definitions}"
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

  # A backslash can split the parentheses of the header across lines.
  local continued=$'^\\([ \t]*\\\\$'
  local next="${index}"
  local text='\'

  if [ -z "${BASH_REMATCH[3]}" ] && [[ ${body} =~ ${continued} ]]; then
    while [ "${text}" = '\' ]; do
      next=$((next + 1))
      text="${lines[next]-}"
      text="${text#"${text%%[!$' \t']*}"}"
    done

    # Any other text belongs to a subshell body.
    if [ "${text:0:1}" = ')' ]; then
      index="${next}"
      body="${text:1}"
      body="${body#"${body%%[!$' \t']*}"}"
    fi
  fi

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
  _script_parse_any "${code}" || status="$?"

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

  # Bash runs the complete commands of rejected code before it reports the
  # error, so only accepted code can be loaded.
  [ "${status}" -eq 0 ] || return 1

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
  local is_posix="${POSIXLY_CORRECT+1}"

  # Bash only warns about a here-document that has no end.
  warnings="$(
    # A function called 'set' or 'eval' would run in place of the builtin, and
    # the code would then run. Only POSIX mode finds these builtins first.
    POSIXLY_CORRECT=1
    unset -f set eval || exit 1
    [ "${is_posix}" = "1" ] || unset POSIXLY_CORRECT

    # A trace that goes to STDERR would be read as a warning.
    [ "${BASH_XTRACEFD:-2}" != "2" ] || { set +x; } 2>/dev/null
    # Older Bash loses the status of the 'eval' when 'set -n' is still on at
    # the end of the substitution, so the option stays in a subshell.
    (eval "set -n"$'\n'"${code}") 2>&1
  )" || return 1

  [ -z "${warnings}" ] || return 2
}

##
# Parses code without running it, with 'extglob' if it fails to parse without.
#
# Arguments:
#   1. code: Code to parse.
#
# Returns:
#   The same as '_script_parse'.
##
_script_parse_any() {
  local code="${1}"
  local status=0

  _script_parse "${code}" || status="$?"

  if [ "${status}" -eq 1 ]; then
    status=0
    (shopt -s extglob && _script_parse "${code}") || status="$?"
  fi

  return "${status}"
}

##
# Prints the external commands a script refers to, without running the script.
#
# Shell builtins, keywords and functions the script defines are left out. A
# comment declares the commands that reading cannot find:
#
#   # bats-helpers commands: jq curl
#
# Arguments:
#   1. file: Script to read.
#
# Outputs:
#   Names of the commands, 1 per line, in the order they first appear.
#
# Examples:
#   script_list_commands "./deploy.sh"
##
script_list_commands() (
  # Bash matches keywords and command names by case. The subshell keeps the
  # option of the consumer's shell unchanged.
  shopt -u nocasematch

  if [ "$#" -ne 1 ]; then
    flunk "A script file is required."
    return 1
  fi

  local file="${1}"
  local -a lines=()

  _script_read_file "${file}" || return 1

  local code
  local status=0
  printf -v code '%s\n' "${lines[@]}"
  _script_parse_any "${code}" || status="$?"

  # Each entry is a kind and a name, separated by a colon.
  local -a entries=()
  local functions=$'\n'

  if [ "${status}" -eq 1 ] || ! _script_read_lines _script_read_commands "${lines[@]}"; then
    format_error "Script cannot be parsed" "file" "${file}" | flunk
    return 1
  fi

  local builtins
  builtins=$'\n'"$(compgen -b)"$'\n'

  local seen=$'\n'
  local entry
  local kind
  local name

  for entry in "${entries[@]}"; do
    kind="${entry%%:*}"
    name="${entry#*:}"

    # 'command' skips functions, and 'exec' skips builtins as well.
    if [ "${kind}" = "word" ]; then
      case "${functions}" in *$'\n'"${name}"$'\n'*) continue ;; esac
    fi

    if [ "${kind}" = "word" ] || [ "${kind}" = "command" ]; then
      case "${builtins}" in *$'\n'"${name}"$'\n'*) continue ;; esac
    fi

    case "${seen}" in *$'\n'"${name}"$'\n'*) continue ;; esac
    seen="${seen}${name}"$'\n'

    printf '%s\n' "${name}"
  done
)

##
# Reads a script into an array of lines.
#
# Arguments:
#   1. file: Script to read.
#
# Globals:
#   lines: Set to the lines of the script.
##
_script_read_file() {
  local file="${1}"

  if [ ! -f "${file}" ]; then
    format_error "File does not exist" "file" "${file}" | flunk
    return 1
  fi

  if [ ! -r "${file}" ]; then
    format_error "File is not readable" "file" "${file}" | flunk
    return 1
  fi

  mapfile -t lines <"${file}"
}

##
# Runs a reader over lines of code.
#
# The readers share the position through dynamic scoping: 'lines' holds the
# code, 'index' the current line and 'rest' the unread part of that line. Each
# reader returns non-zero when the code ends before the construct does.
#
# Arguments:
#   1. reader: Function that reads the code. Called with an empty closer.
#   2+. lines: Lines of the code.
##
_script_read_lines() {
  local reader="${1}"
  shift

  local -a lines=("$@")
  local index=0
  local rest="${lines[0]-}"

  # Each here-document is '1' or '0' for stripped tabs, '1' or '0' for a quoted
  # delimiter, and the delimiter.
  local -a heredocs=()

  # Set by '_script_skip_balanced'.
  local is_double_closed=0

  # Stands for an expansion in a word, where a dollar sign can be literal.
  local marker=$'\001'

  "${reader}" ""
}

##
# Moves to the next line.
#
# Globals:
#   lines, index, rest: Position in the code.
#
# Returns:
#   0 when there is a next line, 1 at the end of the code.
##
_script_next_line() {
  index=$((index + 1))
  rest="${lines[index]-}"

  [ "${index}" -lt "${#lines[@]}" ]
}

##
# Ends a line of code, reading the here-documents opened on it.
#
# Globals:
#   lines, index, rest: Position in the code.
#   heredocs: Here-documents to read. Emptied.
#
# Returns:
#   0 when there is a next line, 1 at the end of the code.
##
_script_end_line() {
  _script_next_line || return 1

  # An odd number of backslashes at the end of the line.
  local continued='(^|[^\])(\\\\)*\\$'
  local -a pending=("${heredocs[@]}")
  local heredoc
  local line
  local -a body

  heredocs=()

  for heredoc in "${pending[@]}"; do
    body=()

    while true; do
      line="${rest}"
      [ "${heredoc:0:1}" = "0" ] || line="${line#"${line%%[!$'\t']*}"}"

      # Bash joins continued lines before it looks for the delimiter.
      if [ "${heredoc:1:1}" = "0" ]; then
        while [[ ${line} =~ ${continued} ]] && _script_next_line; do
          line="${line%?}${rest}"
        done
      fi

      [ "${line}" != "${heredoc:2}" ] || break

      body+=("${line}")
      _script_next_line || break
    done

    # Bash expands the text only when the delimiter is not quoted.
    if [ "${heredoc:1:1}" = "0" ]; then
      _script_read_lines _script_read_double "${body[@]}" || return 1
    fi

    _script_next_line || return 1
  done
}

##
# Skips blanks and line continuations.
#
# Globals:
#   lines, index, rest: Position in the code.
##
_script_skip_blanks() {
  while true; do
    rest="${rest#"${rest%%[![:blank:]]*}"}"

    [ "${rest}" = '\' ] || return 0
    _script_next_line || return 0
  done
}

##
# Reads commands up to a closer.
#
# Arguments:
#   1. closer: ')' for a subshell or a substitution, ';;' for a branch of a
#     'case', or empty to read to the end of the code.
#
# Globals:
#   lines, index, rest: Position in the code.
#   entries: Commands found. Appended to.
#   functions: Names of the functions found, each followed by a line break.
#     Appended to.
##
_script_read_commands() {
  local closer="${1}"

  # Whether the next word is in the position of a command name.
  local is_command=1
  # 'command' or 'exec' while the word that it runs is not read.
  local prefix=""

  local word=""
  local is_quoted=0
  local is_assignment=0

  while true; do
    _script_skip_blanks

    case "${rest}" in
      '')
        if ! _script_end_line; then
          [ -z "${closer}" ]
          return
        fi

        is_command=1
        prefix=""
        continue
        ;;
      '#'*)
        _script_read_comment
        continue
        ;;
      ';;'* | ';&'*)
        [ "${closer}" = ";;" ] || return 1
        rest="${rest#;}"
        rest="${rest#;}"
        rest="${rest#&}"
        return 0
        ;;
      '<('* | '>('*) ;;
      '&>'* | [\<\>]*)
        _script_read_redirection || return 1
        continue
        ;;
      [\;\&\|]*)
        rest="${rest:1}"
        is_command=1
        prefix=""
        continue
        ;;
      ')'*)
        [ "${closer}" = ")" ] || return 1
        rest="${rest:1}"
        return 0
        ;;
      '('*)
        [ "${is_command}" -eq 1 ] || return 1
        _script_read_parentheses || return 1
        continue
        ;;
    esac

    if [ "${is_command}" -eq 1 ]; then
      _script_read_word "command" || return 1
    else
      _script_read_word "argument" || return 1
    fi

    # A number or a name in braces before a redirection is a file descriptor.
    case "${is_quoted}:${rest}" in
      0:[\<\>]*) [[ ! ${word} =~ ^([0-9]+|\{[a-zA-Z0-9_]+\})$ ]] || continue ;;
    esac

    if [ -n "${prefix}" ]; then
      _script_read_prefixed || return 1
      continue
    fi

    [ "${is_command}" -eq 1 ] || continue

    if [ "${is_quoted}" -eq 0 ]; then
      case "${word}" in
        'if' | 'then' | 'elif' | 'else' | 'fi' | 'while' | 'until' | 'do' | 'done' | '{' | '}' | '!')
          continue
          ;;
        'time')
          _script_skip_blanks
          case "${rest}" in '-p' | '-p'[[:blank:]]*) rest="${rest:2}" ;; esac
          continue
          ;;
        'coproc')
          _script_skip_coproc_name
          continue
          ;;
        'for' | 'select')
          _script_skip_blanks
          # The parentheses of an arithmetic loop are read as a command.
          case "${rest}" in '('*) ;; *) _script_read_word "argument" || return 1 ;; esac
          continue
          ;;
        'in')
          # The values of a loop follow.
          is_command=0
          continue
          ;;
        'function')
          _script_skip_blanks
          _script_read_word "argument" || return 1
          _script_skip_blanks
          functions="${functions}${word}"$'\n'
          case "${rest}" in '('*) _script_read_function_parentheses || return 1 ;; esac
          continue
          ;;
        'case')
          _script_read_case || return 1
          continue
          ;;
        'esac')
          [ "${closer}" = ";;" ] || return 1
          rest="esac${rest}"
          return 0
          ;;
        '[[')
          _script_read_conditional || return 1
          continue
          ;;
      esac
    fi

    # An assignment can precede the command.
    [ "${is_assignment}" -eq 0 ] || continue

    _script_skip_blanks
    case "${rest}" in
      '('*)
        functions="${functions}${word}"$'\n'
        _script_read_function_parentheses || return 1
        continue
        ;;
    esac

    _script_add_command "word"
    is_command=0

    case "${word}" in 'command' | 'exec') prefix="${word}" ;; esac
  done
}

##
# Adds the current word to the commands, unless an expansion decides its value.
#
# Arguments:
#   1. kind: 'word' for a name that Bash looks up as usual, 'command' or 'exec'
#     for a name that follows that builtin.
#
# Globals:
#   word: Word that names the command.
#   marker: Character that stands for an expansion in a word.
#   is_quoted: Whether a part of the word is quoted.
#   entries: Commands found. Appended to.
##
_script_add_command() {
  case "${word}" in '' | *"${marker}"*) return 0 ;; esac

  if [ "${is_quoted}" -eq 0 ]; then
    case "${word}" in *[*?]* | *'{'*'}'*) return 0 ;; esac
  fi

  entries+=("${1}:${word}")
}

##
# Handles a word that follows 'command' or 'exec'.
#
# Globals:
#   lines, index, rest: Position in the code.
#   word: Word to handle.
#   prefix: Builtin that the word follows, with '--' appended after the end of
#     its options. Emptied when no command name can follow.
##
_script_read_prefixed() {
  case "${prefix}:${word}" in
    # The word after '--' is the command, even when it starts with a dash.
    *--:*)
      _script_add_command "${prefix%--}"
      prefix=""
      ;;
    *:--) prefix="${prefix}--" ;;
    # 'command -v' looks a command up without running it.
    command:-*[vV]*) prefix="" ;;
    exec:-*a)
      _script_skip_blanks
      _script_read_word "argument"
      ;;
    *:-*) ;;
    *)
      _script_add_command "${prefix}"
      prefix=""
      ;;
  esac
}

##
# Reads a comment, adding the commands it declares.
#
# Globals:
#   rest: Comment. Emptied.
#   entries: Commands found. Appended to.
##
_script_read_comment() {
  local pattern='^#+[[:blank:]]*bats-helpers[[:blank:]]+commands:(.*)$'
  local -a names=()
  local name

  if [[ ${rest} =~ ${pattern} ]]; then
    IFS=$' \t,' read -r -a names <<<"${BASH_REMATCH[1]}"

    for name in "${names[@]}"; do
      [ -z "${name}" ] || entries+=("declared:${name}")
    done
  fi

  rest=""
}

##
# Reads a redirection, up to the end of its target.
#
# Globals:
#   lines, index, rest: Position in the code.
#   heredocs: Here-documents opened on the line. Appended to.
##
_script_read_redirection() {
  local word=""
  local is_quoted=0
  local operator

  for operator in '<<<' '<<-' '<<' '&>>' '&>' '>>' '>|' '>&' '<&' '<>' '>' '<'; do
    case "${rest}" in "${operator}"*) break ;; esac
  done

  rest="${rest:${#operator}}"
  _script_skip_blanks

  case "${operator}" in
    '<<' | '<<-') _script_read_delimiter || return 1 ;;
    *) _script_read_word "argument" || return 1 ;;
  esac

  case "${operator}" in
    '<<') heredocs+=("0${is_quoted}${word}") ;;
    '<<-') heredocs+=("1${is_quoted}${word}") ;;
  esac
}

##
# Reads the delimiter of a here-document, which Bash does not expand.
#
# Globals:
#   lines, index, rest: Position in the code.
#   word: Set to the delimiter without its quotes.
#   is_quoted: Set to 1 when a part of the delimiter is quoted, 0 otherwise.
##
_script_read_delimiter() {
  local text=""
  local chunk

  word=""
  is_quoted=0

  while true; do
    case "${rest}" in
      '' | [[:blank:]\;\&\|\<\>\(\)]*) return 0 ;;
      '\') _script_next_line || return 0 ;;
      '\'*)
        word="${word}${rest:1:1}"
        rest="${rest:2}"
        is_quoted=1
        ;;
      "'"*)
        _script_read_single || return 1
        word="${word}${text}"
        is_quoted=1
        ;;
      "\$'"*)
        _script_read_escaped || return 1
        word="${word}${text}"
        is_quoted=1
        ;;
      '"'* | '$"'*)
        rest="${rest#"$"}"
        rest="${rest:1}"
        is_quoted=1

        while true; do
          chunk="${rest%%[\\\"]*}"
          word="${word}${chunk}"
          rest="${rest:${#chunk}}"

          case "${rest}" in
            '"'*) break ;;
            '\'[\\\"\`\$]*)
              word="${word}${rest:1:1}"
              rest="${rest:2}"
              ;;
            '\'?*)
              word="${word}\\"
              rest="${rest:1}"
              ;;
            *) return 1 ;;
          esac
        done

        rest="${rest:1}"
        ;;
      '$'*)
        word="${word}\$"
        rest="${rest:1}"
        ;;
      *)
        chunk="${rest%%[[:blank:]\;\&\|\<\>\(\)\\\'\"\$]*}"
        word="${word}${chunk}"
        rest="${rest:${#chunk}}"
        ;;
    esac
  done
}

##
# Reads a subshell or an arithmetic command.
#
# Globals:
#   lines, index, rest: Position in the code.
#   entries: Commands found. Appended to.
##
_script_read_parentheses() {
  case "${rest}" in
    '(('*) ! _script_read_arithmetic || return 0 ;;
  esac

  rest="${rest:1}"
  _script_read_commands ")"
}

##
# Reads a substitution, from its opening parenthesis.
#
# Globals:
#   lines, index, rest: Position in the code.
#   entries: Commands found. Appended to.
##
_script_read_substitution() {
  # A here-document opened before the substitution starts after it.
  local -a heredocs=()

  _script_read_parentheses
}

##
# Reads an arithmetic expression, from 2 opening to 2 closing parentheses.
#
# Globals:
#   lines, index, rest: Position in the code. Left as it is when the
#     parentheses hold nested subshells and not an expression.
#   entries: Commands found. Appended to.
#
# Returns:
#   0 when the expression is read, 1 when it is not an expression.
##
_script_read_arithmetic() {
  local start_index="${index}"
  local start_rest="${rest}"
  local start_count="${#entries[@]}"
  local is_double_closed=0

  rest="${rest:1}"

  if _script_skip_balanced "(" ")" 0 && [ "${is_double_closed}" -eq 1 ]; then
    return 0
  fi

  index="${start_index}"
  rest="${start_rest}"
  entries=("${entries[@]:0:start_count}")

  return 1
}

##
# Skips the parentheses that follow the name of a function.
#
# Globals:
#   lines, index, rest: Position in the code.
##
_script_read_function_parentheses() {
  rest="${rest:1}"
  _script_skip_blanks

  case "${rest}" in
    ')'*) rest="${rest:1}" ;;
    *) return 1 ;;
  esac
}

##
# Skips the name of a coprocess, which only a compound command can follow.
#
# Globals:
#   lines, index, rest: Position in the code.
##
_script_skip_coproc_name() {
  local pattern='^[a-zA-Z_][a-zA-Z0-9_]*[[:blank:]]+(([{(]|\[\[|if|while|until|for|select|case)([[:blank:]].*)?|\(.*)$'

  _script_skip_blanks

  if [[ ${rest} =~ ${pattern} ]]; then
    rest="${BASH_REMATCH[1]}"
  fi
}

##
# Reads a 'case' command that follows its keyword.
#
# Globals:
#   lines, index, rest: Position in the code.
##
_script_read_case() {
  local word=""
  local is_quoted=0

  _script_skip_blanks
  _script_read_word "argument" || return 1

  _script_skip_lines || return 1
  _script_read_word "argument" || return 1
  [ "${word}" = "in" ] || return 1

  while true; do
    _script_skip_lines || return 1

    case "${rest}" in
      '('*) rest="${rest:1}" ;;
      'esac' | 'esac'[[:blank:]\;\&\|\<\>\)]*)
        rest="${rest:4}"
        return 0
        ;;
    esac

    # The patterns of the branch.
    while true; do
      _script_skip_blanks

      case "${rest}" in
        ')'*) break ;;
        '|'*) rest="${rest:1}" ;;
        '' | [\;\&\<\>\(]*) return 1 ;;
        *) _script_read_word "argument" || return 1 ;;
      esac
    done

    rest="${rest:1}"
    _script_read_commands ";;" || return 1
  done
}

##
# Skips blanks, comments and line breaks.
#
# Globals:
#   lines, index, rest: Position in the code.
##
_script_skip_lines() {
  while true; do
    _script_skip_blanks

    case "${rest}" in
      '') _script_end_line || return 1 ;;
      '#'*) _script_read_comment ;;
      *) return 0 ;;
    esac
  done
}

##
# Reads a conditional that follows its opening brackets.
#
# Globals:
#   lines, index, rest: Position in the code.
##
_script_read_conditional() {
  local word=""
  local is_quoted=0

  while true; do
    _script_skip_lines || return 1

    case "${rest}" in
      '<('* | '>('*) ;;
      [\;\&\|\<\>\(\)]*)
        rest="${rest:1}"
        # A regular expression can hold '#' after a parenthesis.
        rest="${rest#"#"}"
        continue
        ;;
    esac

    _script_read_word "conditional" || return 1

    case "${is_quoted}:${word}" in '0:]]') return 0 ;; esac
  done
}

##
# Reads a word.
#
# Arguments:
#   1. position: 'command' where a command name or an assignment can be,
#     'conditional' between double brackets, and 'argument' anywhere else.
#
# Globals:
#   lines, index, rest: Position in the code.
#   word: Set to the word without its quotes. 'marker' stands for an expansion,
#     and a blank for a line break in quotes.
#   is_quoted: Set to 1 when a part of the word is quoted, 0 otherwise.
#   is_assignment: Set to 1 when the word assigns a variable, 0 otherwise. Set
#     only in the 'command' position.
##
_script_read_word() {
  local position="${1}"

  # Reading an expansion reads words of its own, so the result is set last.
  local value=""
  local has_quotes=0
  local has_assignment=0
  local text=""
  local chunk

  while true; do
    case "${rest}" in
      '') break ;;
      '\') _script_next_line || break ;;
      '\'*)
        value="${value}${rest:1:1}"
        rest="${rest:2}"
        has_quotes=1
        ;;
      "'"*)
        _script_read_single || return 1
        value="${value}${text}"
        has_quotes=1
        ;;
      '"'* | '$"'*)
        rest="${rest#"$"}"
        rest="${rest:1}"
        _script_read_double '"' || return 1
        value="${value}${text}"
        has_quotes=1
        ;;
      "\$'"*)
        _script_read_escaped || return 1
        value="${value}${text}"
        has_quotes=1
        ;;
      '$' | '$'[!a-zA-Z0-9_@*#?\$!\(\{\[-]*)
        value="${value}\$"
        rest="${rest:1}"
        ;;
      '$'*)
        _script_read_expansion 0 || return 1
        value="${value}${marker}"
        ;;
      '`'*)
        _script_read_backticks 0 || return 1
        value="${value}${marker}"
        ;;
      '<('* | '>('*)
        rest="${rest:1}"
        _script_read_substitution || return 1
        value="${value}${marker}"
        ;;
      '('*)
        case "${position}:${value}" in
          conditional:* | 'command:!') break ;;
          *=)
            rest="${rest:1}"
            _script_read_array || return 1
            ;;
          *[?*+@!])
            rest="${rest:1}"
            _script_skip_balanced "(" ")" 0 || return 1
            value="${value}*"
            ;;
          *) break ;;
        esac
        ;;
      '['*)
        rest="${rest:1}"
        value="${value}["

        # The subscript of an assignment can hold blanks.
        if [ "${position}" = "command" ] && [[ ${value} =~ ^[a-zA-Z_][a-zA-Z0-9_]*\[$ ]]; then
          _script_skip_balanced "[" "]" 0 || return 1
          value="${value}]"
        fi
        ;;
      [[:blank:]\;\&\|\<\>\)]*) break ;;
      *)
        chunk="${rest%%[[:blank:]\;\&\|\<\>\(\)\[\\\'\"\`\$]*}"
        value="${value}${chunk}"
        rest="${rest:${#chunk}}"

        # A quote before the equals sign makes the word a command name.
        if [ "${has_quotes}" -eq 0 ] && [[ ${value} =~ ^[a-zA-Z_][a-zA-Z0-9_]*(\[\])?\+?= ]]; then
          has_assignment=1
        fi
        ;;
    esac
  done

  word="${value}"
  is_quoted="${has_quotes}"
  [ "${position}" != "command" ] || is_assignment="${has_assignment}"
}

##
# Reads the values of an array, up to the closing parenthesis.
#
# Globals:
#   lines, index, rest: Position in the code.
##
_script_read_array() {
  local word=""
  local is_quoted=0

  while true; do
    _script_skip_lines || return 1

    case "${rest}" in
      ')'*)
        rest="${rest:1}"
        return 0
        ;;
      '<('* | '>('*) ;;
      [\;\&\|\<\>\(]*) return 1 ;;
    esac

    _script_read_word "argument" || return 1
  done
}

##
# Reads a string in single quotes, from the opening quote.
#
# Globals:
#   lines, index, rest: Position in the code.
#   text: Set to the text of the string, with a blank for each line break.
##
_script_read_single() {
  rest="${rest:1}"
  text=""

  while true; do
    case "${rest}" in
      *"'"*)
        text="${text}${rest%%"'"*}"
        rest="${rest#*"'"}"
        return 0
        ;;
    esac

    text="${text}${rest} "
    _script_next_line || return 1
  done
}

##
# Reads a string in single quotes that follows a dollar sign.
#
# Globals:
#   lines, index, rest: Position in the code.
#   text: Set to the decoded text, with a blank for each line break. Set to
#     'marker' when the text holds a control character.
##
_script_read_escaped() {
  local chunk

  rest="${rest:2}"
  text=""

  while true; do
    chunk="${rest%%[\\\']*}"
    text="${text}${chunk}"
    rest="${rest:${#chunk}}"

    case "${rest}" in
      "'"*)
        rest="${rest:1}"
        # '%b' ends its output at '\c'.
        case "${text}" in *'\c'*) text="${marker}" ;; *) printf -v text '%b' "${text}" ;; esac
        case "${text}" in *[[:cntrl:]]*) text="${marker}" ;; esac
        return 0
        ;;
      # '%b' does not decode these.
      '\'[\'\"?]*)
        text="${text}${rest:1:1}"
        rest="${rest:2}"
        ;;
      '\'?*)
        text="${text}${rest:0:2}"
        rest="${rest:2}"
        ;;
      *)
        text="${text} "
        _script_next_line || return 1
        ;;
    esac
  done
}

##
# Reads text that Bash expands as in double quotes.
#
# Arguments:
#   1. closer: '"' for a string, or empty to read to the end of the code.
#
# Globals:
#   lines, index, rest: Position in the code.
#   text: Set to the text, with 'marker' for each expansion and a blank for each
#     line break.
##
_script_read_double() {
  local closer="${1}"
  local context=1
  local value=""
  local chunk

  [ -n "${closer}" ] || context=2

  while true; do
    chunk="${rest%%[\\\"\`\$]*}"
    value="${value}${chunk}"
    rest="${rest:${#chunk}}"

    case "${rest}" in
      '' | '\')
        if ! _script_next_line; then
          [ -z "${closer}" ]
          return
        fi

        value="${value} "
        ;;
      '\'[\\\"\`\$]*)
        value="${value}${rest:1:1}"
        rest="${rest:2}"
        ;;
      '\'*)
        value="${value}\\"
        rest="${rest:1}"
        ;;
      '"'*)
        rest="${rest:1}"

        if [ -n "${closer}" ]; then
          text="${value}"
          return 0
        fi
        ;;
      '`'*)
        _script_read_backticks 1 || return 1
        value="${value}${marker}"
        ;;
      '$' | '$'[!a-zA-Z0-9_@*#?\$!\(\{\[-]*)
        value="${value}\$"
        rest="${rest:1}"
        ;;
      *)
        _script_read_expansion "${context}" || return 1
        value="${value}${marker}"
        ;;
    esac
  done
}

##
# Reads an expansion, from the dollar sign.
#
# Only the dollar sign of a plain variable is read, because its name can hold
# nothing that starts another construct.
#
# Arguments:
#   1. context: 1 inside double quotes, 2 in a here-document, 0 otherwise.
#
# Globals:
#   lines, index, rest: Position in the code.
##
_script_read_expansion() {
  local context="${1}"

  case "${rest}" in
    '$('*)
      rest="${rest:1}"
      _script_read_substitution
      ;;
    '${'*)
      rest="${rest:2}"

      # Quotes in a pattern keep their meaning inside double quotes.
      local pattern='^!?([a-zA-Z0-9_]+|[@*#?$!-])(\[[^]]*\])?:?[-=+?]'
      [[ ${rest} =~ ${pattern} ]] || context=0

      _script_skip_balanced "" "}" "${context}"
      ;;
    "\$'"*)
      if [ "${context}" -ne 0 ]; then
        rest="${rest:1}"
      else
        _script_read_escaped
      fi
      ;;
    '$$'*) rest="${rest:2}" ;;
    *) rest="${rest:1}" ;;
  esac
}

##
# Reads a command substitution in backticks, from the opening one.
#
# Arguments:
#   1. is_double: 1 inside double quotes, 0 otherwise.
#
# Globals:
#   lines, index, rest: Position in the code.
##
_script_read_backticks() {
  local is_double="${1}"
  local -a code=()
  local line=""
  local chunk

  rest="${rest:1}"

  while true; do
    chunk="${rest%%[\\\`]*}"
    line="${line}${chunk}"
    rest="${rest:${#chunk}}"

    case "${rest}" in
      '')
        code+=("${line}")
        line=""
        _script_next_line || return 1
        ;;
      '`'*)
        rest="${rest:1}"
        break
        ;;
      '\'[\\\`\$]*)
        line="${line}${rest:1:1}"
        rest="${rest:2}"
        ;;
      '\"'*)
        [ "${is_double}" -eq 1 ] || line="${line}\\"
        line="${line}\""
        rest="${rest:2}"
        ;;
      *)
        line="${line}\\"
        rest="${rest:1}"
        ;;
    esac
  done

  code+=("${line}")
  _script_read_lines _script_read_commands "${code[@]}"
}

##
# Skips text up to an unbalanced closer, reading the substitutions in it.
#
# Arguments:
#   1. opener: Character that opens a nested pair, or empty when pairs do not
#     nest.
#   2. closer: Character that closes a pair.
#   3. context: How single quotes are read. 0 for quotes, 1 for quotes that hide
#     the closer but not substitutions, 2 for text.
#
# Globals:
#   lines, index, rest: Position in the code.
#   is_double_closed: Set to 1 when the last 2 closers are adjacent, 0
#     otherwise.
##
_script_skip_balanced() {
  local opener="${1}"
  local closer="${2}"
  local context="${3}"

  local depth=1
  local is_hidden=0
  local text=""
  local is_after_closer=0
  local was_after_closer

  while true; do
    was_after_closer="${is_after_closer}"
    is_after_closer=0

    case "${rest}" in
      '' | '\') _script_next_line || return 1 ;;
      '\'*) rest="${rest:2}" ;;
      '"'*)
        rest="${rest:1}"
        _script_read_double '"' || return 1
        ;;
      '`'*) _script_read_backticks 0 || return 1 ;;
      '$'*) _script_read_expansion "${context}" || return 1 ;;
      "'"*)
        case "${context}" in
          0) _script_read_single || return 1 ;;
          1)
            is_hidden=$((1 - is_hidden))
            rest="${rest:1}"
            ;;
          *) rest="${rest:1}" ;;
        esac
        ;;
      "${closer}"*)
        rest="${rest:1}"
        [ "${is_hidden}" -eq 0 ] || continue
        depth=$((depth - 1))

        if [ "${depth}" -eq 0 ]; then
          is_double_closed="${was_after_closer}"
          return 0
        fi

        is_after_closer=1
        ;;
      *)
        [ "${rest:0:1}" != "${opener}" ] || depth=$((depth + 1))
        rest="${rest:1}"
        # Skip the characters that no branch handles.
        rest="${rest#"${rest%%[][(){\}\\\'\"\`\$]*}"}"
        ;;
    esac
  done
}
