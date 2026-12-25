#!/usr/bin/env bash
##
# @file
# Command and function mocking.
#
# A mock is a generated Bash script that sits first on PATH under the name of
# the command it stands in for. Every call it receives is recorded, appended to
# the shared call log, and answered from the responses the test configured.
#
# That generated script runs as its own process and sources this file, where the
# assertion helpers are not loaded. Every function it reaches at that point says
# so in its docblock and must never call 'flunk'.
#
# shellcheck disable=SC1090

##
## Mock directory.
##

##
# Sets up mock support.
#
# Call this from the test's 'setup' function.
#
# Globals:
#   BATS_HELPERS_MOCK_TMPDIR: Directory the mocks are stored in. Exported with
#     the resolved path.
#   PATH: Prepended with the mock directory for the duration of the test.
##
mock_setup() {
  BATS_HELPERS_MOCK_TMPDIR="$(_mock_prepare_tmp)" || return 1
  export BATS_HELPERS_MOCK_TMPDIR

  # The mock directory goes first so that a mocked name is found ahead of the
  # real command. Bats restores PATH after the test, so this reaches no further.
  PATH="${BATS_HELPERS_MOCK_TMPDIR}:${PATH}"

  _mock_path_record
}

##
# Resolves the directory that mocks are stored in.
#
# Globals:
#   BATS_HELPERS_MOCK_TMPDIR: Directory to use, when set.
#   BATS_TEST_TMPDIR: Per-test sandbox, used when no directory is set.
#
# Outputs:
#   STDOUT: Path to the directory.
#   STDERR: The reason the directory could not be resolved.
##
_mock_resolve_tmp() {
  local dir

  if [ -n "${BATS_HELPERS_MOCK_TMPDIR-}" ]; then
    dir="${BATS_HELPERS_MOCK_TMPDIR}"
  else
    dir="${BATS_TEST_TMPDIR-}"
  fi

  # The message is written directly, because the path rewriting of 'flunk' needs
  # the non-empty BATS_TEST_TMPDIR that is missing here.
  if [ -z "${dir}" ]; then
    echo "Mock directory cannot be resolved: 'BATS_TEST_TMPDIR' is not set. Set BATS_HELPERS_MOCK_TMPDIR to a writable directory." >&2
    return 1
  fi

  printf '%s\n' "${dir%/}"
}

##
# Prepares an empty directory for the mocks.
#
# The directory goes first on PATH, so it is private to the current user, and
# one that appears between the removal and the creation is an error.
#
# Outputs:
#   STDOUT: Path to the directory.
##
_mock_prepare_tmp() {
  local dir
  dir="$(_mock_resolve_tmp)" || return 1

  rm -rf "${dir}/bats-helpers-mock" || return 1
  mkdir -p "${dir}" || return 1
  (umask 077 && mkdir "${dir}/bats-helpers-mock") || return 1

  printf '%s\n' "${dir}/bats-helpers-mock"
}

##
# Records the PATH that the mocks are found on.
#
# Globals:
#   PATH: Written to the record so that a later change to it is detectable.
##
_mock_path_record() {
  local dir
  dir="$(_mock_resolve_tmp)" || return 1

  printf '%s\n' "${PATH}" >"${dir}/.path"
}

##
# Warns when PATH changed after the mocks were put on it.
#
# Code under test that rewrites PATH disables the mocking silently, so the test
# can pass while it runs the real commands.
#
# Globals:
#   PATH: Compared against the record.
#
# Outputs:
#   File descriptor 3: The warning, when PATH no longer matches the record.
#
# Returns:
#   1 when the mock directory cannot be resolved, 0 otherwise. The change is
#   reported as a warning rather than by the exit status, so that a caller can
#   report it without failing on it.
##
mock_path_check() {
  local dir
  dir="$(_mock_resolve_tmp)" || return 1

  local record="${dir}/.path"
  [ -e "${record}" ] || return 0

  local recorded
  recorded="$(cat "${record}")"

  [ "${recorded}" = "${PATH}" ] && return 0

  if _mock_path_contains "${dir}"; then
    echo "Warning: 'PATH' changed after 'mock_setup'. The mocks are still found, but a command the test did not mock may resolve differently." >&3
    return 0
  fi

  echo "Warning: 'PATH' changed after 'mock_setup' and no longer holds the mock directory '${dir}'. Mocked commands are not found and the real commands run instead." >&3

  return 0
}

##
# Reports whether a directory is on PATH.
#
# Arguments:
#   1. dir: Directory to look for.
#
# Globals:
#   PATH: Searched for the directory.
##
_mock_path_contains() {
  local dir="${1}"

  local -a entries=()
  IFS=':' read -ra entries <<<"${PATH}"

  local entry
  for entry in "${entries[@]}"; do
    [ "${entry}" = "${dir}" ] && return 0
  done

  return 1
}

##
## Creation.
##

##
# Creates a mock that records how it was called.
#
# Globals:
#   BATS_HELPERS_MOCK_TMPDIR: Directory the mock is created in. Set to the
#     resolved path.
#   BATS_HELPERS_MOCK_STRICT: Whether the mock rejects the calls its
#     expectations do not cover. Defaults to '1'.
#   BATS_HELPERS_MOCK_STRICT_STOP: Whether a rejected call also stops the script
#     under test. Defaults to '0'.
#   BATS_HELPERS_MOCK_USER: User name the generated mock records for a call,
#     in place of the real one.
#
# Outputs:
#   STDOUT: Path to the mock.
##
mock_create() {
  BATS_HELPERS_MOCK_TMPDIR="$(_mock_resolve_tmp)" || return 1

  local index
  index="$(_mock_next_index "${BATS_HELPERS_MOCK_TMPDIR}")" || return 1

  local mock="${BATS_HELPERS_MOCK_TMPDIR}/mock.$$.${index}"

  echo -n 0 >"${mock}.call_num"
  echo -n 0 >"${mock}.status"
  echo -n '' >"${mock}.output"
  echo -n '' >"${mock}.stderr"
  echo -n '' >"${mock}.side_effect"
  printf '%s' "${mock##*/}" >"${mock}.name"
  printf '%s' "${BATS_HELPERS_MOCK_STRICT:-1}" >"${mock}.strict"
  printf '%s' "${BATS_HELPERS_MOCK_STRICT_STOP:-0}" >"${mock}.strict_stop"

  # The modules are resolved to an absolute path because the code under test may
  # run the mock from any working directory.
  local src_dir
  src_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"

  _mock_write "${mock}" "${src_dir}" "${BATS_HELPERS_MOCK_TMPDIR}/mock.log"
  chmod +x "${mock}"

  printf '%s\n' "${mock}"
}

##
# Creates a mock and puts it on PATH under a command name.
#
# Arguments:
#   1. name: Name of the command to stand in for.
#
# Outputs:
#   STDOUT: Path to the mock.
##
mock_command() {
  local name="${1?'Mocked command must be specified'}"

  local mock
  mock="$(mock_create)" || return 1

  local dir="${mock%/*}"
  ln -sf "${mock}" "${dir}/${name}"

  # The call log and the name-based assertions read the mocked command here.
  printf '%s' "${name}" >"${mock}.name"

  printf '%s\n' "${mock}"
}

##
# Reserves the next unused index for a mock.
#
# Arguments:
#   1. dir: Directory the mocks are stored in.
#
# Outputs:
#   STDOUT: The index.
##
_mock_next_index() {
  local dir="${1}"
  local counter="${dir}/mock.$$.index"

  local index=0
  if [ -e "${counter}" ]; then
    index="$(_mock_counter_read "${counter}")" || return 1
  fi

  echo -n "$((index + 1))" >"${counter}"

  printf '%s\n' "${index}"
}

##
# Reads a counter from its file.
#
# The code under test can write the file, and Bash evaluates a value in an
# arithmetic expression, so only a number is accepted.
#
# Runs inside the mock's own process, so it must not call 'flunk'.
#
# Arguments:
#   1. file: Path to the file.
#
# Outputs:
#   STDOUT: The number.
#   STDERR: An error when the file holds anything else.
##
_mock_counter_read() {
  local value
  value="$(cat "${1}")" || return 1

  # A leading zero would make the number octal.
  case "${value}" in
    '' | *[!0-9]* | 0?*)
      echo "Mock counter '${1}' does not hold a number." >&2
      return 1
      ;;
  esac

  printf '%s\n' "${value}"
}

##
# Reserves the number of a call and records it as the number of calls.
#
# Calls of 1 mock can run at the same time. Creating the environment record
# without overwriting one reserves the number for a single call.
#
# Runs inside the mock's own process, so it must not call 'flunk'.
#
# Arguments:
#   1. mock: Path to the mock.
#
# Outputs:
#   STDOUT: Number of the call.
##
_mock_call_reserve() {
  local mock="${1}"

  # Another call can be writing the counter, and every reserved number is
  # skipped, so the count starts from 0 when the counter holds no number.
  local reserved
  reserved="$(_mock_counter_read "${mock}.call_num" 2>/dev/null)" || reserved=0
  reserved=$((reserved + 1))

  until (set -C && : >"${mock}.env.${reserved}") 2>/dev/null; do
    if [ ! -e "${mock}.env.${reserved}" ] && [ ! -L "${mock}.env.${reserved}" ]; then
      echo "Mock '${mock}' cannot record the call." >&2
      return 1
    fi

    reserved=$((reserved + 1))
  done

  # A call with a lower number can write the counter last, so the write is
  # repeated until no higher number is reserved.
  local last="${reserved}"
  echo "${last}" >"${mock}.call_num"

  while [ -e "${mock}.env.$((last + 1))" ]; do
    last=$((last + 1))
    echo "${last}" >"${mock}.call_num"
  done

  printf '%s\n' "${reserved}"
}

##
# Writes the script that stands in for the mocked command.
#
# Arguments:
#   1. mock: Path to the mock.
#   2. src_dir: Directory holding the library's modules.
#   3. log: Path to the shared call log.
##
_mock_write() {
  local mock="${1}"
  local src_dir="${2}"
  local log="${3}"

  # The directory comes from the consumer through BATS_HELPERS_MOCK_TMPDIR, so
  # shell syntax in an unquoted path would run with the mock.
  local mock_quoted
  local src_dir_quoted
  local log_quoted
  printf -v mock_quoted '%q' "${mock}"
  printf -v src_dir_quoted '%q' "${src_dir}"
  printf -v log_quoted '%q' "${log}"

  cat <<EOF >"${mock}"
#!/usr/bin/env bash

set -e

source ${src_dir_quoted}/assert.string.bash
source ${src_dir_quoted}/mock.bash

# The records hold the arguments and the environment of the call, which may
# carry secrets. The caller's mask is restored before anything else runs.
_mock_umask="\$(umask)"
umask 077

# An assignment to an exported name replaces the caller's value, so only
# prefixed names are assigned until the environment is recorded.
_mock_call_num="\$(_mock_call_reserve ${mock_quoted})"

for _mock_var in \$(compgen -e); do
  declare -p "\${_mock_var}"
done > ${mock_quoted}.env."\${_mock_call_num}"

mock=${mock_quoted}
call_num="\${_mock_call_num}"

printf '%s\n' "\${BATS_HELPERS_MOCK_USER:-\$(id -un)}" > "\${mock}.user.\${call_num}"

printf '%s\n' "\$*" > "\${mock}.args.\${call_num}"

name="\$(cat "\${mock}.name")"
line="\$(_mock_log_line "\${name}" "\$@")"
_mock_log_append ${log_quoted} "\${line}"

if _mock_stdin_enabled "\${mock}"; then
  _mock_stdin_record "\${mock}" "\${call_num}"

  # The side effect and the forwarded command inherit STDIN from this process.
  exec <"\${mock}.stdin.\${call_num}"
fi

if spec="\$(_mock_match_index "\${mock}" "\${call_num}" "\$@")"; then
  _mock_match_hit "\${mock}" "\${spec}"
elif ! _mock_response_ordinal_exists "\${mock}" "\${call_num}"; then
  if _mock_forward_enabled "\${mock}"; then
    umask "\${_mock_umask}"
    _mock_forward_exec "\${mock}" "\${name}" "\$@"
  fi

  if ! _mock_strict_accepts "\${mock}"; then
    _mock_strict_reject "\${mock}" "\${name}" "\${line}"

    if _mock_strict_stop_enabled "\${mock}"; then
      _mock_strict_stop
    fi

    exit 1
  fi
fi

umask "\${_mock_umask}"

cat "\$(_mock_response_file "\${mock}" 'output' "\${call_num}" "\${spec}")"

# The caller can close STDERR, so nothing opens it without a response to write.
_mock_stderr="\$(_mock_response_file "\${mock}" 'stderr' "\${call_num}" "\${spec}")"
if [ -s "\${_mock_stderr}" ]; then
  cat "\${_mock_stderr}" >&2
fi

source "\$(_mock_response_file "\${mock}" 'side_effect' "\${call_num}" "\${spec}")"

exit "\$(cat "\$(_mock_response_file "\${mock}" 'status' "\${call_num}" "\${spec}")")"
EOF
}

##
## Functions.
##
## Bash looks a function up before it searches PATH, so a function is replaced
## by a wrapper that runs the mock. The wrapper exists in the calling shell, so
## these helpers have no effect from a command substitution or under 'run'.
##

##
# Replaces a function with a mock.
#
# Arguments:
#   1. name: Name of the function to stand in for.
#   2. variable: Name of the variable that receives the path to the mock.
##
mock_function() {
  # A local with the name of the caller's variable would receive the path in its
  # place, so the only local here carries a prefix.
  : "${1?'Mocked function must be specified'}" "${2?'Variable name must be specified'}"

  case "${2}" in
    '' | [!a-zA-Z_]* | *[!a-zA-Z0-9_]*)
      flunk "Variable name '${2}' is not valid."
      return 1
      ;;
  esac

  # The function must stay in place when the path cannot be handed over. An
  # attribute such as uppercase changes the value on assignment.
  if [ "${2}" = "_mock_function_path" ] || ! (printf -v "${2}" '%s' '/Mock' && [ "${!2}" = '/Mock' ]) 2>/dev/null; then
    flunk "Variable '${2}' cannot be assigned."
    return 1
  fi

  _mock_function_validate "${1}" || return 1

  local _mock_function_path
  _mock_function_path="$(mock_create)" || return 1

  _mock_function_replace "${1}" "${_mock_function_path}" || return 1

  printf -v "${2}" '%s' "${_mock_function_path}"
}

##
# Restores a function that 'mock_function' replaced.
#
# The mock keeps its records, so its calls can still be asserted.
#
# Arguments:
#   1. name: Name of the function.
##
mock_function_restore() {
  local name="${1?'Mocked function must be specified'}"

  local index
  if ! index="$(_mock_function_index "${name}")"; then
    flunk "Function '${name}' is not mocked. Mock it with 'mock_function' first."
    return 1
  fi

  unset -f "${name}" || return 1

  # The definition may hold extended patterns, which do not parse while
  # 'extglob' is off. An alias would replace words of the definition.
  local settings
  settings="$(shopt -p extglob expand_aliases)" || true
  shopt -s extglob
  shopt -u expand_aliases

  # 'eval' would record this file as the source of the function, and
  # '_mock_function_is_required' would then take it for a library function. A
  # function of the test can replace 'source' and 'eval', but not '.'.
  # shellcheck disable=SC1091 # The code comes from the here-string.
  . /dev/stdin <<<"${_BATS_HELPERS_MOCK_FUNCTION_DEFINITIONS[index]}"

  # shellcheck disable=SC1091 # The code comes from the here-string.
  . /dev/stdin <<<"${settings}"

  unset "_BATS_HELPERS_MOCK_FUNCTION_NAMES[index]"
  unset "_BATS_HELPERS_MOCK_FUNCTION_DEFINITIONS[index]"
}

##
# Validates that a function can be replaced with a mock.
#
# Arguments:
#   1. name: Name of the function.
##
_mock_function_validate() {
  local name="${1}"

  # Bash cannot export a function whose name holds a slash or an equals sign,
  # and the name becomes part of the code that defines the wrapper.
  case "${name}" in
    '' | [!a-zA-Z0-9_]* | *[!a-zA-Z0-9_.:@%+,-]*)
      flunk "Function name '${name}' is not supported."
      return 1
      ;;
  esac

  if ! declare -F "${name}" >/dev/null; then
    flunk "Function '${name}' is not defined. Define it before mocking it, or mock a command with 'mock_command'."
    return 1
  fi

  if _mock_function_index "${name}" >/dev/null; then
    flunk "Function '${name}' is already mocked. Restore it with 'mock_function_restore' first."
    return 1
  fi

  if _mock_function_is_required "${name}"; then
    flunk "Function '${name}' cannot be mocked: the library or BATS needs it, or the command or builtin of that name."
    return 1
  fi

  if ! (unset -f "${name}") 2>/dev/null; then
    flunk "Function '${name}' cannot be mocked: it is read-only."
    return 1
  fi
}

##
# Reports whether the library or BATS needs a function name.
#
# The mock runs as a Bash process that inherits the exported wrapper, so a
# wrapper named after a command or a builtin that the mock runs would call the
# mock again without end.
#
# Arguments:
#   1. name: Name of a defined function.
##
_mock_function_is_required() {
  local name="${1}"

  case "${name}" in
    bats_*) return 0 ;;
    # Scripts often define 'help', and neither the library nor BATS runs the
    # builtin.
    help) ;;
    *)
      case "$(unset -f "${name}" 2>/dev/null && type -t "${name}")" in
        builtin | keyword) return 0 ;;
      esac
      ;;
  esac

  case " $(_mock_sandbox_base_commands) " in
    *" ${name} "*) return 0 ;;
  esac

  # Bash prints the file that defines a function only under 'extdebug', where a
  # failing DEBUG trap also skips commands. The subshell contains both.
  local source_file
  source_file="$(
    trap - DEBUG
    shopt -s extdebug
    declare -F "${name}"
  )"
  source_file="${source_file#* }"
  source_file="${source_file#* }"

  case "${source_file}" in
    "${BASH_SOURCE[0]%/*}"/*) return 0 ;;
    "${BATS_ROOT-}/${BATS_LIBDIR:-lib}/bats-core"/*) return 0 ;;
    "${BATS_ROOT-}/libexec/bats-core"/*) return 0 ;;
  esac

  return 1
}

##
# Saves a function and defines the wrapper that runs its mock.
#
# Arguments:
#   1. name: Name of the function.
#   2. mock: Path to the mock.
##
_mock_function_replace() {
  local name="${1}"
  local mock="${2}"

  # The call log and the name-based assertions read the function name here.
  printf '%s' "${name}" >"${mock}.name"
  echo -n '' >"${mock}.function"

  # '-p' adds the attributes, such as export, after the definition.
  _BATS_HELPERS_MOCK_FUNCTION_NAMES+=("${name}")
  _BATS_HELPERS_MOCK_FUNCTION_DEFINITIONS+=("$(declare -pf "${name}")")

  # Redefining a function keeps its attributes, so it is removed first.
  unset -f "${name}"

  local mock_quoted
  printf -v mock_quoted '%q' "${mock}"
  # A function of the test can replace 'eval', but not '.'.
  # shellcheck disable=SC1091 # The code comes from the here-string.
  . /dev/stdin <<<"function ${name} { ${mock_quoted} \"\$@\"; }"

  # Child Bash processes inherit the wrapper through the environment.
  # shellcheck disable=SC2163 # The variable holds the name to export.
  export -f "${name}"
}

##
# Finds the saved definition of a mocked function.
#
# Arguments:
#   1. name: Name of the function.
#
# Outputs:
#   STDOUT: Index of the function in the arrays that hold the saved functions.
#
# Returns:
#   0 when the function is mocked, 1 when it is not.
##
_mock_function_index() {
  local name="${1}"

  local i
  for i in "${!_BATS_HELPERS_MOCK_FUNCTION_NAMES[@]}"; do
    if [ "${_BATS_HELPERS_MOCK_FUNCTION_NAMES[i]}" = "${name}" ]; then
      printf '%s\n' "${i}"
      return 0
    fi
  done

  return 1
}

##
## Responses.
##

##
# Sets the exit status a mock responds with.
#
# Arguments:
#   1. mock: Path to the mock.
#   2. status: Status.
#   3. n: Index of the call. Optional, defaults to every call.
##
mock_set_status() {
  local mock="${1?'Mock must be specified'}"
  local status="${2?'Status must be specified'}"
  local n="${3-}"

  _mock_set_property "${mock}" 'status' "${status}" "${n}"
}

##
# Sets the output a mock responds with.
#
# Arguments:
#   1. mock: Path to the mock.
#   2. output: Output or '-' for STDIN.
#   3. n: Index of the call. Optional, defaults to every call.
##
mock_set_output() {
  local mock="${1?'Mock must be specified'}"
  local output="${2?'Output must be specified'}"
  local n="${3-}"

  _mock_set_property "${mock}" 'output' "${output}" "${n}"
}

##
# Sets the text a mock writes to STDERR.
#
# Arguments:
#   1. mock: Path to the mock.
#   2. text: Text or '-' for STDIN.
#   3. n: Index of the call. Optional, defaults to every call.
##
mock_set_stderr() {
  local mock="${1?'Mock must be specified'}"
  local text="${2?'Text must be specified'}"
  local n="${3-}"

  _mock_set_property "${mock}" 'stderr' "${text}" "${n}"
}

##
# Sets the side effect a mock runs.
#
# Arguments:
#   1. mock: Path to the mock.
#   2. side_effect: Bash code or '-' for STDIN.
#   3. n: Index of the call. Optional, defaults to every call.
##
mock_set_side_effect() {
  local mock="${1?'Mock must be specified'}"
  local side_effect="${2?'Side effect must be specified'}"
  local n="${3-}"

  _mock_set_property "${mock}" 'side_effect' "${side_effect}" "${n}"
}

##
# Records what a mock receives on STDIN.
#
# A recording mock reads STDIN to its end on every call, before it responds.
#
# Arguments:
#   1. mock: Path to the mock.
#   2. enabled: '1' to record, '0' to stop recording. Optional, defaults
#      to '1'.
##
mock_set_record_stdin() {
  local mock="${1?'Mock must be specified'}"
  local enabled="${2:-1}"

  if [ ! -e "${mock}" ]; then
    flunk "Mock '${mock}' does not exist. Create it with 'mock_command' first."
    return 1
  fi

  if [ "${enabled}" != "0" ] && [ "${enabled}" != "1" ]; then
    flunk "STDIN recording must be '0' or '1', got '${enabled}'."
    return 1
  fi

  if [ "${enabled}" = "0" ]; then
    rm -f "${mock}.record_stdin"
    return 0
  fi

  echo -n 1 >"${mock}.record_stdin"
}

##
# Reports whether a mock records what it receives on STDIN.
#
# Runs inside the mock's own process, so it must not call 'flunk'.
#
# Arguments:
#   1. mock: Path to the mock.
##
_mock_stdin_enabled() {
  local mock="${1}"

  [ -e "${mock}.record_stdin" ]
}

##
# Records the input of a call.
#
# Runs inside the mock's own process, so it must not call 'flunk'.
#
# Arguments:
#   1. mock: Path to the mock.
#   2. n: Index of the call.
##
_mock_stdin_record() {
  local mock="${1}"
  local n="${2}"
  local record="${mock}.stdin.${n}"

  # A caller can close STDIN, which 'cat' would report as an error.
  if ! { true 3<&0; } 2>/dev/null; then
    echo -n '' >"${record}"
    return 0
  fi

  cat >"${record}"
}

##
# Sets a specific response property of a mock.
#
# Arguments:
#   1. mock: Path to the mock.
#   2. property_name: Property name.
#   3. property_value: Property value or '-' for STDIN.
#   4. n: Index of the call. Optional, defaults to every call.
##
_mock_set_property() {
  local mock="${1?'Mock must be specified'}"
  local property_name="${2?'Property name must be specified'}"
  local property_value="${3?'Property value must be specified'}"
  local n="${4-}"

  case "${property_value}" in
    '-') property_value="$(cat -)" ;;
  esac

  # 'echo' would read a value of '-n', '-e' or '-E' as an option.
  if [ -z "${n}" ]; then
    printf '%s\n' "${property_value}" >"${mock}.${property_name}"

    # A response without a call index answers every call the expectations do
    # not cover.
    echo -n '' >"${mock}.default"

    return 0
  fi

  printf '%s\n' "${property_value}" >"${mock}.${property_name}.${n}"

  # A response carrying a call index is an expectation that the call arrives.
  _mock_expect_ordinal "${mock}" "${n}"
}

##
## Argument specifications.
##

##
# Adds an argument specification to a mock.
#
# A specification selects the response for the calls its matchers accept, by
# their arguments and their environment. The first specification whose every
# matcher accepts a call wins, in the order the specifications were added, and
# a call that no specification accepts falls through to the per-call and
# default responses.
#
# Arguments:
#   1. mock: Path to the mock.
#
# Outputs:
#   STDOUT: Path prefix identifying the specification, to pass to the other
#           'mock_spec_' functions.
##
mock_spec_add() {
  local mock="${1?'Mock must be specified'}"

  if [ ! -e "${mock}" ]; then
    flunk "Mock '${mock}' does not exist. Create it with 'mock_command' first."
    return 1
  fi

  local spec_num=0
  if [ -e "${mock}.spec_num" ]; then
    spec_num="$(_mock_counter_read "${mock}.spec_num")" || return 1
  fi

  spec_num=$((spec_num + 1))
  echo -n "${spec_num}" >"${mock}.spec_num"

  local spec="${mock}.spec.${spec_num}"
  echo -n 0 >"${spec}.arg_num"
  echo -n 0 >"${spec}.env_num"
  echo -n 0 >"${spec}.hits"

  printf '%s\n' "${spec}"
}

##
# Constrains one argument position of a specification.
#
# Arguments:
#   1. spec: Specification returned by 'mock_spec_add'.
#   2. position: One-based argument position, or '*' to require that some
#      argument satisfies the matcher.
#   3. matcher: One of 'equals', 'starts_with', 'ends_with', 'contains',
#      'matches' or 'present', each of which may carry a 'not_' prefix. At '*'
#      a prefixed matcher requires that no argument satisfies it. The four
#      needle matchers ignore case and each takes a '_case' suffix to match
#      case-sensitively; 'equals' compares exactly and 'present' reads no
#      needle, so neither takes the suffix.
#   4. value: Value to match against. Required by every matcher except
#      'present' and 'not_present', which take none.
##
mock_spec_arg() {
  local spec="${1?'Specification must be specified'}"
  local position="${2?'Position must be specified'}"
  local matcher="${3?'Matcher must be specified'}"
  local value="${4-}"

  if [ ! -e "${spec}.arg_num" ]; then
    flunk "Specification '${spec}' does not exist. Create it with 'mock_spec_add' first."
    return 1
  fi

  if [ "${position}" != "*" ] && ! [[ ${position} =~ ^[1-9][0-9]*$ ]]; then
    flunk "Position '${position}' is not a positive integer or '*'."
    return 1
  fi

  _mock_spec_validate_matcher "${@:3}" || return 1

  local arg_num
  arg_num="$(_mock_counter_read "${spec}.arg_num")" || return 1

  # With 2 constraints on 1 position, the result would depend on which one is
  # checked first.
  if [ "${position}" != "*" ]; then
    local i
    for ((i = 1; i <= arg_num; i++)); do
      if [ "$(cat "${spec}.arg.${i}.position")" = "${position}" ]; then
        flunk "Position '${position}' is already constrained by this specification."
        return 1
      fi
    done
  fi

  arg_num=$((arg_num + 1))
  echo -n "${arg_num}" >"${spec}.arg_num"

  echo -n "${position}" >"${spec}.arg.${arg_num}.position"
  echo -n "${matcher}" >"${spec}.arg.${arg_num}.matcher"
  printf '%s' "${value}" >"${spec}.arg.${arg_num}.value"
}

##
# Constrains one environment variable of a specification.
#
# The mock runs in its own process, so it sees only the exported variables. A
# variable that is not exported counts as unset.
#
# Arguments:
#   1. spec: Specification returned by 'mock_spec_add'.
#   2. name: Variable name.
#   3. matcher: Any matcher 'mock_spec_arg' takes. 'present' accepts a variable
#      that is set, even to an empty value. A 'not_' matcher also accepts an
#      unset variable.
#   4. value: Value to match against. Required by every matcher except
#      'present' and 'not_present', which take none.
##
mock_spec_env() {
  local spec="${1?'Specification must be specified'}"
  local name="${2?'Variable name must be specified'}"
  local matcher="${3?'Matcher must be specified'}"
  local value="${4-}"

  if [ ! -e "${spec}.env_num" ]; then
    flunk "Specification '${spec}' does not exist. Create it with 'mock_spec_add' first."
    return 1
  fi

  case "${name}" in
    '' | [!a-zA-Z_]* | *[!a-zA-Z0-9_]*)
      flunk "Variable name '${name}' is not valid."
      return 1
      ;;
  esac

  _mock_spec_validate_matcher "${@:3}" || return 1

  local env_num
  env_num="$(_mock_counter_read "${spec}.env_num")" || return 1

  local i
  for ((i = 1; i <= env_num; i++)); do
    if [ "$(cat "${spec}.env.${i}.variable")" = "${name}" ]; then
      flunk "Variable '${name}' is already constrained by this specification."
      return 1
    fi
  done

  env_num=$((env_num + 1))
  echo -n "${env_num}" >"${spec}.env_num"

  echo -n "${name}" >"${spec}.env.${env_num}.variable"
  echo -n "${matcher}" >"${spec}.env.${env_num}.matcher"
  printf '%s' "${value}" >"${spec}.env.${env_num}.value"
}

##
# Validates a matcher and the value given for it.
#
# Arguments:
#   1. matcher: Matcher, as 'mock_spec_arg' takes it.
#   2. value: Value to match against. Omitted when the caller gave none.
##
_mock_spec_validate_matcher() {
  local matcher="${1}"
  local value="${2-}"

  case "${matcher}" in
    equals | not_equals | starts_with | not_starts_with | ends_with | not_ends_with | contains | not_contains | matches | not_matches | present | not_present) ;;
    starts_with_case | not_starts_with_case | ends_with_case | not_ends_with_case | contains_case | not_contains_case | matches_case | not_matches_case) ;;
    *)
      flunk "Matcher '${matcher}' is not known. Use 'equals', 'starts_with', 'ends_with', 'contains', 'matches' or 'present', optionally prefixed with 'not_'; all but 'equals' and 'present' also take a '_case' suffix."
      return 1
      ;;
  esac

  if [ "${matcher}" = "present" ] || [ "${matcher}" = "not_present" ]; then
    if [ "$#" -gt 1 ]; then
      flunk "Matcher '${matcher}' takes no value."
      return 1
    fi
  elif [ "$#" -lt 2 ]; then
    flunk "Matcher '${matcher}' requires a value."
    return 1
  fi

  local verb="${matcher#not_}"
  local case_sensitive=0

  if [ "${verb%_case}" != "${verb}" ]; then
    case_sensitive=1
    verb="${verb%_case}"
  fi

  if [ "${verb}" = "matches" ]; then
    local match_status=0
    string_match "" "${value}" "regex" "${case_sensitive}" "anywhere" || match_status=$?

    if [ "${match_status}" -eq 2 ]; then
      flunk "Invalid regular expression '${value}'."
      return 1
    fi
  fi
}

##
# Pins the number of arguments a specification accepts.
#
# Arguments:
#   1. spec: Specification returned by 'mock_spec_add'.
#   2. count: Number of arguments.
##
mock_spec_count() {
  local spec="${1?'Specification must be specified'}"
  local count="${2?'Count must be specified'}"

  if [ ! -e "${spec}.arg_num" ]; then
    flunk "Specification '${spec}' does not exist. Create it with 'mock_spec_add' first."
    return 1
  fi

  if ! [[ ${count} =~ ^[0-9]+$ ]]; then
    flunk "Count '${count}' is not a non-negative integer."
    return 1
  fi

  echo -n "${count}" >"${spec}.argc"
}

##
# Sets the exit status a specification responds with.
#
# Arguments:
#   1. spec: Specification returned by 'mock_spec_add'.
#   2. status: Status.
##
mock_spec_set_status() {
  local spec="${1?'Specification must be specified'}"
  local status="${2?'Status must be specified'}"

  _mock_spec_set_property "${spec}" 'status' "${status}"
}

##
# Sets the output a specification responds with.
#
# Arguments:
#   1. spec: Specification returned by 'mock_spec_add'.
#   2. output: Output or '-' for STDIN.
##
mock_spec_set_output() {
  local spec="${1?'Specification must be specified'}"
  local output="${2?'Output must be specified'}"

  _mock_spec_set_property "${spec}" 'output' "${output}"
}

##
# Sets the text a specification writes to STDERR.
#
# Arguments:
#   1. spec: Specification returned by 'mock_spec_add'.
#   2. text: Text or '-' for STDIN.
##
mock_spec_set_stderr() {
  local spec="${1?'Specification must be specified'}"
  local text="${2?'Text must be specified'}"

  _mock_spec_set_property "${spec}" 'stderr' "${text}"
}

##
# Sets the side effect a specification runs.
#
# Arguments:
#   1. spec: Specification returned by 'mock_spec_add'.
#   2. side_effect: Side effect or '-' for STDIN.
##
mock_spec_set_side_effect() {
  local spec="${1?'Specification must be specified'}"
  local side_effect="${2?'Side effect must be specified'}"

  _mock_spec_set_property "${spec}" 'side_effect' "${side_effect}"
}

##
# Sets a specific property of a specification.
#
# Arguments:
#   1. spec: Specification returned by 'mock_spec_add'.
#   2. property_name: Property name.
#   3. property_value: Property value or '-' for STDIN.
##
_mock_spec_set_property() {
  local spec="${1?'Specification must be specified'}"
  local property_name="${2?'Property name must be specified'}"
  local property_value="${3?'Property value must be specified'}"

  if [ ! -e "${spec}.arg_num" ]; then
    flunk "Specification '${spec}' does not exist. Create it with 'mock_spec_add' first."
    return 1
  fi

  case "${property_value}" in
    '-') property_value="$(cat -)" ;;
  esac

  # 'echo' would read a value of '-n', '-e' or '-E' as an option.
  printf '%s\n' "${property_value}" >"${spec}.${property_name}"
}

##
# Runs the real command for calls that no specification accepts.
#
# Arguments:
#   1. mock: Path to the mock.
#   2. enabled: '1' to forward, '0' to stop forwarding. Optional, defaults
#      to '1'.
##
mock_set_forward() {
  local mock="${1?'Mock must be specified'}"
  local enabled="${2:-1}"

  if [ ! -e "${mock}" ]; then
    flunk "Mock '${mock}' does not exist. Create it with 'mock_command' first."
    return 1
  fi

  if [ "${enabled}" != "0" ] && [ "${enabled}" != "1" ]; then
    flunk "Forwarding must be '0' or '1', got '${enabled}'."
    return 1
  fi

  # Forwarding searches PATH, which never holds the original function.
  if [ "${enabled}" = "1" ] && [ -e "${mock}.function" ]; then
    flunk "Mock '$(cat "${mock}.name")' stands in for a function, so it cannot forward calls."
    return 1
  fi

  if [ "${enabled}" = "0" ]; then
    rm -f "${mock}.forward"
    return 0
  fi

  echo -n 1 >"${mock}.forward"
}

##
## Matching.
##

##
# Reports which specification accepts a call.
#
# Runs inside the mock's own process, so it must not call 'flunk'.
#
# Arguments:
#   1. mock: Path to the mock.
#   2. call_num: Index of the call, whose environment is already recorded.
#   3+. Arguments the command was called with.
#
# Outputs:
#   STDOUT: Index of the first accepting specification.
#
# Returns:
#   0 when a specification accepts the call, 1 when none does.
##
_mock_match_index() {
  local mock="${1}"
  local call_num="${2}"
  shift 2

  [ -e "${mock}.spec_num" ] || return 1

  local spec_num
  spec_num="$(_mock_counter_read "${mock}.spec_num")" || return 1

  local i
  for ((i = 1; i <= spec_num; i++)); do
    if _mock_spec_matches "${mock}.spec.${i}" "$@" && _mock_spec_env_matches "${mock}.spec.${i}" "${mock}.env.${call_num}"; then
      printf '%s\n' "${i}"
      return 0
    fi
  done

  return 1
}

##
# Records that a specification accepted a call.
#
# Runs inside the mock's own process, so it must not call 'flunk'.
#
# Arguments:
#   1. mock: Path to the mock.
#   2. index: Index of the specification.
##
_mock_match_hit() {
  local mock="${1}"
  local index="${2}"
  local spec="${mock}.spec.${index}"

  local hits
  # Another call can be writing the counter.
  hits="$(_mock_counter_read "${spec}.hits" 2>/dev/null)" || hits=0

  echo -n "$((hits + 1))" >"${spec}.hits"
}

##
# Reports whether a specification accepts the arguments of a call.
#
# Runs inside the mock's own process, so it must not call 'flunk'.
#
# Arguments:
#   1. spec: Path prefix of the specification.
#   2+. Arguments the command was called with.
#
# Returns:
#   0 when every argument matcher accepts the call, 1 when one of them does
#   not.
##
_mock_spec_matches() {
  local spec="${1}"
  shift

  if [ -e "${spec}.argc" ]; then
    [ "$#" -eq "$(cat "${spec}.argc")" ] || return 1
  fi

  local arg_num
  arg_num="$(_mock_counter_read "${spec}.arg_num")" || return 1

  local i
  local position
  local matcher
  local value
  local negate

  for ((i = 1; i <= arg_num; i++)); do
    position="$(cat "${spec}.arg.${i}.position")"
    matcher="$(cat "${spec}.arg.${i}.matcher")"

    # 'read' keeps the trailing newlines that command substitution strips, and
    # fails at the end of a file without a NUL byte.
    IFS= read -r -d '' value <"${spec}.arg.${i}.value" || true

    negate=0
    if [ "${matcher#not_}" != "${matcher}" ]; then
      negate=1
      matcher="${matcher#not_}"
    fi

    if [ "${position}" = "*" ]; then
      _mock_match_any "${matcher}" "${value}" "${negate}" "$@" || return 1
    else
      _mock_match_at "${position}" "${matcher}" "${value}" "${negate}" "$@" || return 1
    fi
  done

  return 0
}

##
# Reports whether a specification accepts the environment of a call.
#
# Runs inside the mock's own process, so it must not call 'flunk'.
#
# Arguments:
#   1. spec: Path prefix of the specification.
#   2. env_file: Path to the recorded environment of the call.
#
# Returns:
#   0 when every variable matcher accepts the call, 1 when one of them does
#   not.
##
_mock_spec_env_matches() {
  local spec="${1}"
  local env_file="${2}"

  local env_num
  env_num="$(_mock_counter_read "${spec}.env_num")" || return 1

  local i
  local name
  local matcher
  local value
  local negate
  local actual
  local -a actuals

  for ((i = 1; i <= env_num; i++)); do
    name="$(cat "${spec}.env.${i}.variable")"
    matcher="$(cat "${spec}.env.${i}.matcher")"

    # A command substitution strips trailing newlines, so both values are read
    # with a closing '.' that is removed afterwards.
    value="$(cat "${spec}.env.${i}.value" && printf '.')"
    value="${value%.}"

    actuals=()
    if actual="$(_mock_env_read "${env_file}" "${name}")"; then
      actuals=("${actual%.}")
    fi

    negate=0
    if [ "${matcher#not_}" != "${matcher}" ]; then
      negate=1
      matcher="${matcher#not_}"
    fi

    _mock_match_at 1 "${matcher}" "${value}" "${negate}" "${actuals[@]}" || return 1
  done

  return 0
}

##
# Prints the value of a variable from a recorded environment.
#
# Call it in a subshell: it declares every recorded variable. It assigns no
# variables of its own, because a recorded one can have any name.
#
# Runs inside the mock's own process, so it must not call 'flunk'.
#
# Arguments:
#   1. env_file: Path to the recorded environment.
#   2. name: Variable name.
#
# Outputs:
#   STDOUT: The value followed by a '.', which keeps its trailing newlines.
#
# Returns:
#   0 when the variable was set, 1 when it was not.
##
_mock_env_read() {
  # A read-only variable such as SHELLOPTS cannot be declared again and already
  # holds its value.
  source "${1}" 2>/dev/null || true

  # A variable of the calling functions is visible here but is not exported.
  case $'\n'"$(compgen -e)"$'\n' in
    *$'\n'"${2}"$'\n'*) ;;
    *) return 1 ;;
  esac

  # Bash exports some names, such as OLDPWD, without a value.
  [ -n "${!2+x}" ] || return 1

  printf '%s.' "${!2}"
}

##
# Reports whether the argument at a position satisfies a matcher.
#
# Runs inside the mock's own process, so it must not call 'flunk'.
#
# Arguments:
#   1. position: One-based argument position.
#   2. matcher: Matcher without its 'not_' prefix.
#   3. value: Value to match against.
#   4. negate: '1' to require that the argument does not satisfy the matcher.
#   5+. Arguments the command was called with.
##
_mock_match_at() {
  local position="${1}"
  local matcher="${2}"
  local value="${3}"
  local negate="${4}"
  shift 4

  local matched=0

  if [ "${matcher}" = "present" ]; then
    [ "${position}" -le "$#" ] && matched=1
  elif [ "${position}" -le "$#" ]; then
    _mock_match_value "${!position}" "${matcher}" "${value}" && matched=1
  fi

  [ "${negate}" = "1" ] && matched=$((1 - matched))

  [ "${matched}" = "1" ]
}

##
# Reports whether some argument satisfies a matcher.
#
# Runs inside the mock's own process, so it must not call 'flunk'.
#
# Arguments:
#   1. matcher: Matcher without its 'not_' prefix.
#   2. value: Value to match against.
#   3. negate: '1' to require that no argument satisfies the matcher.
#   4+. Arguments the command was called with.
##
_mock_match_any() {
  local matcher="${1}"
  local value="${2}"
  local negate="${3}"
  shift 3

  local matched=0

  if [ "${matcher}" = "present" ]; then
    [ "$#" -gt 0 ] && matched=1
  else
    local argument
    for argument in "$@"; do
      if _mock_match_value "${argument}" "${matcher}" "${value}"; then
        matched=1
        break
      fi
    done
  fi

  [ "${negate}" = "1" ] && matched=$((1 - matched))

  [ "${matched}" = "1" ]
}

##
# Reports whether one value satisfies a matcher.
#
# The needle matchers ignore case unless the matcher carries the '_case'
# suffix; 'equals' compares exactly.
#
# Runs inside the mock's own process, so it must not call 'flunk'.
#
# Arguments:
#   1. value: Value to test.
#   2. matcher: Matcher without its 'not_' prefix, optionally carrying its
#      '_case' suffix.
#   3. needle: Value to match against.
#
# Returns:
#   0 when the value satisfies the matcher, 1 when it does not or the matcher
#   is not known.
##
_mock_match_value() {
  local value="${1}"
  local matcher="${2}"
  local needle="${3}"

  local case_sensitive=0
  if [ "${matcher%_case}" != "${matcher}" ]; then
    case_sensitive=1
    matcher="${matcher%_case}"
  fi

  case "${matcher}" in
    equals)
      [ "${value}" = "${needle}" ]
      ;;
    starts_with)
      string_match "${value}" "${needle}" "literal" "${case_sensitive}" "start"
      ;;
    ends_with)
      string_match "${value}" "${needle}" "literal" "${case_sensitive}" "end"
      ;;
    contains)
      string_match "${value}" "${needle}" "literal" "${case_sensitive}" "anywhere"
      ;;
    matches)
      string_match "${value}" "${needle}" "regex" "${case_sensitive}" "anywhere"
      ;;
    *)
      return 1
      ;;
  esac
}

##
# Writes what a specification requires of a call.
#
# Runs inside the mock's own process, so it must not call 'flunk'.
#
# Arguments:
#   1. spec: Path prefix of the specification.
#
# Outputs:
#   STDOUT: The requirements, comma-separated.
##
_mock_spec_describe() {
  local spec="${1}"
  local description=""

  local arg_num
  arg_num="$(_mock_counter_read "${spec}.arg_num")" || return 1

  local i
  local position
  local matcher
  local value

  for ((i = 1; i <= arg_num; i++)); do
    position="$(cat "${spec}.arg.${i}.position")"
    matcher="$(cat "${spec}.arg.${i}.matcher")"
    value="$(cat "${spec}.arg.${i}.value")"

    [ -n "${description}" ] && description="${description}, "

    if [ "${position}" = "*" ]; then
      description="${description}some argument "
    else
      description="${description}argument ${position} "
    fi

    description="${description}$(_mock_spec_describe_matcher "${matcher}" "${value}")"
  done

  if [ -e "${spec}.argc" ]; then
    [ -n "${description}" ] && description="${description}, "
    description="${description}$(cat "${spec}.argc") argument(s)"
  fi

  local env_num
  env_num="$(_mock_counter_read "${spec}.env_num")" || return 1

  local name

  for ((i = 1; i <= env_num; i++)); do
    name="$(cat "${spec}.env.${i}.variable")"
    matcher="$(cat "${spec}.env.${i}.matcher")"
    value="$(cat "${spec}.env.${i}.value")"

    [ -n "${description}" ] && description="${description}, "
    description="${description}variable ${name} $(_mock_spec_describe_matcher "${matcher}" "${value}")"
  done

  [ -z "${description}" ] && description="any call"

  printf '%s\n' "${description}"
}

##
# Writes a matcher together with the value it takes.
#
# Runs inside the mock's own process, so it must not call 'flunk'.
#
# Arguments:
#   1. matcher: Matcher, with its 'not_' prefix and '_case' suffix.
#   2. value: Value to match against.
#
# Outputs:
#   STDOUT: The matcher, followed by the quoted value when it takes one.
##
_mock_spec_describe_matcher() {
  local matcher="${1}"
  local value="${2}"

  case "${matcher}" in
    present | not_present) printf '%s\n' "${matcher}" ;;
    *) printf '%s\n' "${matcher} '${value}'" ;;
  esac
}

##
# Writes what each specification of a mock requires of a call.
#
# Runs inside the mock's own process, so it must not call 'flunk'.
#
# Arguments:
#   1. mock: Path to the mock.
#
# Outputs:
#   STDOUT: One indented line per specification, and nothing when the mock has
#           none.
##
_mock_spec_describe_all() {
  local mock="${1}"

  [ -e "${mock}.spec_num" ] || return 0

  local spec_num
  spec_num="$(_mock_counter_read "${mock}.spec_num")" || return 0

  local i
  for ((i = 1; i <= spec_num; i++)); do
    echo "  specification ${i}: $(_mock_spec_describe "${mock}.spec.${i}")"
  done

  return 0
}

##
# Resolves the file holding a response property for a call.
#
# Runs inside the mock's own process, so it must not call 'flunk'.
#
# Arguments:
#   1. mock: Path to the mock.
#   2. property: Property name.
#   3. call_num: Index of the call.
#   4. spec: Index of the accepting specification. Optional.
#
# Outputs:
#   STDOUT: Path to the specification's file, else the call's own file, else
#           the mock's default file.
##
_mock_response_file() {
  local mock="${1}"
  local property="${2}"
  local call_num="${3}"
  local spec="${4-}"

  if [ -n "${spec}" ] && [ -e "${mock}.spec.${spec}.${property}" ]; then
    printf '%s\n' "${mock}.spec.${spec}.${property}"
    return 0
  fi

  if [ -e "${mock}.${property}.${call_num}" ]; then
    printf '%s\n' "${mock}.${property}.${call_num}"
    return 0
  fi

  printf '%s\n' "${mock}.${property}"
}

##
# Reports whether a call has a response of its own.
#
# Runs inside the mock's own process, so it must not call 'flunk'.
#
# Arguments:
#   1. mock: Path to the mock.
#   2. call_num: Index of the call.
#
# Returns:
#   0 when any response property is configured for the call, 1 when none is.
##
_mock_response_ordinal_exists() {
  local mock="${1}"
  local call_num="${2}"

  [ -e "${mock}.status.${call_num}" ] && return 0
  [ -e "${mock}.output.${call_num}" ] && return 0
  [ -e "${mock}.stderr.${call_num}" ] && return 0
  [ -e "${mock}.side_effect.${call_num}" ] && return 0

  return 1
}

##
# Reports whether a mock forwards unaccepted calls to the real command.
#
# Runs inside the mock's own process, so it must not call 'flunk'.
#
# Arguments:
#   1. mock: Path to the mock.
##
_mock_forward_enabled() {
  local mock="${1}"

  [ -e "${mock}.forward" ]
}

##
# Replaces the mock process with the real command.
#
# Runs inside the mock's own process, so it must not call 'flunk'.
#
# Arguments:
#   1. mock: Path to the mock.
#   2. name: Command name.
#   3+. Arguments the command was called with.
#
# Outputs:
#   STDERR: A diagnostic when the real command is not on PATH.
#
# Returns:
#   Never returns to the caller. The process is replaced by the real command,
#   or exits 127 when the real command is not on PATH.
##
_mock_forward_exec() {
  local mock="${1}"
  local name="${2}"
  shift 2

  local forward_path
  forward_path="$(_mock_forward_path "${mock%/*}")"

  local real
  real="$(PATH="${forward_path}" command -v "${name}")" || real=""

  if [ -z "${real}" ]; then
    echo "Command '${name}' is not available to forward to" >&2
    exit 127
  fi

  # A builtin resolves to a bare name, which 'exec' looks up on PATH, where the
  # mock directory would otherwise still come first.
  PATH="${forward_path}" exec "${real}" "$@"
}

##
# Writes PATH without the directory the mocks are stored in.
#
# Runs inside the mock's own process, so it must not call 'flunk'.
#
# Arguments:
#   1. dir: Directory to remove.
#   2. path: Value to remove it from. Optional, defaults to the current PATH.
#
# Globals:
#   PATH: Default for the 'path' argument when it is omitted.
#
# Outputs:
#   STDOUT: The remaining PATH entries.
##
_mock_forward_path() {
  local dir="${1}"
  local path="${2:-${PATH}}"
  local -a kept=()

  # An empty entry stands for the current directory, and 'read' drops one at the
  # end.
  local rest="${path}:"
  local entry

  while [ "${#rest}" -gt 0 ]; do
    entry="${rest%%:*}"
    rest="${rest#*:}"

    case "${entry}" in
      "${dir}") continue ;;
    esac

    # The same directory can be on PATH under another spelling.
    [ "${entry}" -ef "${dir}" ] && continue

    kept+=("${entry}")
  done

  local joined
  printf -v joined '%s:' "${kept[@]}"

  printf '%s\n' "${joined%:}"
}

##
## Strictness.
##
## An expectation is a response configured for one call index or an argument
## specification. A mock with no expectations records calls without constraining
## them; a mock with at least one expectation rejects the calls that none of
## them covers, unless a response set without a call index has declared a
## catch-all.
##

##
# Rejects the calls a mock's expectations do not cover.
#
# Arguments:
#   1. mock: Path to the mock.
#   2. enabled: '1' to reject, '0' to answer every call. Optional, defaults
#      to '1'.
##
mock_set_strict() {
  local mock="${1?'Mock must be specified'}"
  local enabled="${2:-1}"

  if [ ! -e "${mock}" ]; then
    flunk "Mock '${mock}' does not exist. Create it with 'mock_command' first."
    return 1
  fi

  if [ "${enabled}" != "0" ] && [ "${enabled}" != "1" ]; then
    flunk "Strictness must be '0' or '1', got '${enabled}'."
    return 1
  fi

  echo -n "${enabled}" >"${mock}.strict"
}

##
# Reports whether a mock rejects the calls its expectations do not cover.
#
# Runs inside the mock's own process, so it must not call 'flunk'.
#
# Arguments:
#   1. mock: Path to the mock.
##
_mock_strict_enabled() {
  local mock="${1}"

  [ -e "${mock}.strict" ] || return 1

  [ "$(cat "${mock}.strict")" = "1" ]
}

##
# Records that a response was configured for a call index.
#
# Arguments:
#   1. mock: Path to the mock.
#   2. n: Index of the call.
##
_mock_expect_ordinal() {
  local mock="${1}"
  local n="${2}"
  local file="${mock}.expect_ordinal"

  local recorded
  if [ -e "${file}" ]; then
    while IFS= read -r recorded; do
      [ "${recorded}" = "${n}" ] && return 0
    done <"${file}"
  fi

  printf '%s\n' "${n}" >>"${file}"
}

##
# Reports whether a mock has any expectation.
#
# Runs inside the mock's own process, so it must not call 'flunk'.
#
# Arguments:
#   1. mock: Path to the mock.
##
_mock_expectations_exist() {
  local mock="${1}"

  [ -e "${mock}.expect_ordinal" ] && return 0
  [ -e "${mock}.spec_num" ] && return 0

  return 1
}

##
# Reports whether a mock answers a call no expectation covers.
#
# Runs inside the mock's own process, so it must not call 'flunk'.
#
# Arguments:
#   1. mock: Path to the mock.
##
_mock_strict_accepts() {
  local mock="${1}"

  _mock_strict_enabled "${mock}" || return 0
  [ -e "${mock}.default" ] && return 0
  _mock_expectations_exist "${mock}" || return 0

  return 1
}

##
# Records a call that no expectation covers.
#
# Runs inside the mock's own process, so it must not call 'flunk'.
#
# Arguments:
#   1. mock: Path to the mock.
#   2. name: Command name.
#   3. line: The call, serialised by '_mock_log_line'.
#
# Outputs:
#   STDERR: A diagnostic naming the call and every specification that turned
#           it down.
##
_mock_strict_reject() {
  local mock="${1}"
  local name="${2}"
  local line="${3}"

  printf '%s\n' "${line}" >>"${mock}.unexpected"

  # The caller can close STDERR. The subshell contains the failed write and the
  # SIGPIPE, so the mock still completes the rejection.
  (
    echo "Mock '${name}' received a call that no expectation covers: ${line}"
    _mock_spec_describe_all "${mock}"
  ) >&2 || true
}

##
# Stops the script under test when a mock rejects a call.
#
# Applies only while the mock is strict. A script that handles the failure of
# the rejected call would otherwise carry on.
#
# Arguments:
#   1. mock: Path to the mock.
#   2. enabled: '1' to stop the script, '0' to only fail the call. Optional,
#      defaults to '1'.
##
mock_set_strict_stop() {
  local mock="${1?'Mock must be specified'}"
  local enabled="${2:-1}"

  if [ ! -e "${mock}" ]; then
    flunk "Mock '${mock}' does not exist. Create it with 'mock_command' first."
    return 1
  fi

  if [ "${enabled}" != "0" ] && [ "${enabled}" != "1" ]; then
    flunk "Stopping on a rejected call must be '0' or '1', got '${enabled}'."
    return 1
  fi

  echo -n "${enabled}" >"${mock}.strict_stop"
}

##
# Reports whether a mock stops the script under test when it rejects a call.
#
# Runs inside the mock's own process, so it must not call 'flunk'.
#
# Arguments:
#   1. mock: Path to the mock.
##
_mock_strict_stop_enabled() {
  local mock="${1}"

  [ -e "${mock}.strict_stop" ] || return 1

  [ "$(cat "${mock}.strict_stop")" = "1" ]
}

##
# Sends SIGTERM to every process between the mock and the test harness.
#
# The subshells of the script are signalled together with it, because each of
# them could run a fallback of its own. Nothing is signalled when no ancestor
# belongs to the harness.
#
# Runs inside the mock's own process, so it must not call 'flunk'.
##
_mock_strict_stop() {
  local pid="$$"
  local -a pids=()
  local harness_status

  while true; do
    pid="$(_mock_process_parent "${pid}")" || return 0

    case "${pid}" in
      '' | 0 | 1 | *[!0-9]*) return 0 ;;
    esac

    harness_status=0
    _mock_process_is_harness "${pid}" || harness_status="$?"

    case "${harness_status}" in
      0) break ;;
      2) return 0 ;;
    esac

    # The outermost process goes first.
    pids=("${pid}" ${pids[@]+"${pids[@]}"})
  done

  for pid in ${pids[@]+"${pids[@]}"}; do
    # A process of another user cannot be signalled.
    kill -s TERM "${pid}" 2>/dev/null || true
  done
}

##
# Prints the parent of a process.
#
# Runs inside the mock's own process, so it must not call 'flunk'.
#
# Arguments:
#   1. pid: Process to look up.
#
# Outputs:
#   STDOUT: Process ID of the parent, and nothing when it is not known.
##
_mock_process_parent() {
  local pid="${1}"
  local key
  local value

  if [ -r "/proc/${pid}/status" ]; then
    while read -r key value; do
      case "${key}" in
        PPid:) printf '%s\n' "${value}" ;;
      esac
    done <"/proc/${pid}/status"

    return 0
  fi

  # The absolute path works in sandbox mode and never reaches a mocked 'ps'.
  value="$(/bin/ps -o ppid= -p "${pid}" 2>/dev/null)" || true
  printf '%s\n' "${value//[[:space:]]/}"
}

##
# Prints the command line of a process, with its arguments joined by spaces.
#
# Runs inside the mock's own process, so it must not call 'flunk'.
#
# Arguments:
#   1. pid: Process to look up.
#
# Outputs:
#   STDOUT: The command line, and nothing when it is not known.
##
_mock_process_command() {
  local pid="${1}"
  local argument

  if [ -r "/proc/${pid}/cmdline" ]; then
    while IFS= read -r -d '' argument; do
      printf '%s ' "${argument}"
    done <"/proc/${pid}/cmdline"

    return 0
  fi

  /bin/ps -ww -o args= -p "${pid}" 2>/dev/null || true
}

##
# Reports whether a process belongs to the test harness.
#
# The harness is BATS and the driver that 'tui_run_pty' runs. A subshell keeps
# the command line of the shell that forked it, so the subshells of a test,
# such as the one that 'run' uses, are recognised too.
#
# Runs inside the mock's own process, so it must not call 'flunk'.
#
# Arguments:
#   1. pid: Process to check.
#
# Returns:
#   0 when the process belongs to the harness, 1 when it does not, 2 when its
#   command line is not known.
##
_mock_process_is_harness() {
  local pid="${1}"

  case "$(_mock_process_command "${pid}")" in
    '') return 2 ;;
    */bats-exec-* | *' -I '*/tui.py' '*) return 0 ;;
  esac

  return 1
}

##
## Sandbox mode.
##
## Off until a test enables it. Once enabled, PATH holds the mock directory and
## a directory of the commands the test allowed, so a command the test neither
## mocked nor allowed does not run.
##
## This is not a security boundary. An absolute path reaches the real command
## whatever PATH holds, and the commands the library and the BATS harness run
## stay available so that both keep working inside the mode.
##

##
# Enables the sandbox mode for the current test.
#
# Arguments:
#   1+. command: Commands that must run for real, as 'mock_sandbox_allow' takes
#       them. Optional.
#
# Globals:
#   PATH: Replaced with the mock directory and the sandbox directory.
#   BATS_HELPERS_MOCK_SANDBOX_REPORT: Exported with the path to the report, so
#     that the denial reaches it from whichever process hit the failed lookup.
##
mock_sandbox_enable() {
  local dir
  dir="$(_mock_resolve_tmp)" || return 1

  local sandbox="${dir}/.sandbox"

  if ! mkdir -p "${sandbox}/bin"; then
    flunk "Sandbox directory '${sandbox}/bin' cannot be created."
    return 1
  fi

  # The value is saved once, so that enabling an already-enabled sandbox does
  # not record the sandbox over the PATH it has to be restored to.
  [ -e "${sandbox}/path" ] || printf '%s\n' "${PATH}" >"${sandbox}/path"

  _mock_sandbox_link_base "${sandbox}/bin" || return 1

  if [ "$#" -gt 0 ]; then
    mock_sandbox_allow "$@" || return 1
  fi

  BATS_HELPERS_MOCK_SANDBOX_REPORT="${sandbox}/report"
  export BATS_HELPERS_MOCK_SANDBOX_REPORT

  # Bash calls this on every failed lookup. A definition at file scope would
  # change the lookups of every shell that loads the library. The export applies
  # it to the Bash scripts under test too.
  # shellcheck disable=SC2329 # Bash calls this itself on a failed lookup.
  command_not_found_handle() { _mock_sandbox_deny "$@"; }
  export -f _mock_sandbox_deny
  export -f command_not_found_handle

  PATH="${dir}:${sandbox}/bin"

  _mock_path_record
}

##
# Allows commands to run for real inside the sandbox.
#
# Each call reaching an allowed command is recorded as an escape, so that
# 'mock_sandbox_report' names what left the mock boundary.
#
# Arguments:
#   1+. command: Command names.
##
mock_sandbox_allow() {
  if [ "$#" -eq 0 ]; then
    flunk "At least one command name is required."
    return 1
  fi

  local dir
  dir="$(_mock_resolve_tmp)" || return 1

  local sandbox="${dir}/.sandbox"

  if ! mkdir -p "${sandbox}/bin"; then
    flunk "Sandbox directory '${sandbox}/bin' cannot be created."
    return 1
  fi

  local real_path
  real_path="$(_mock_sandbox_real_path)" || return 1

  local name
  local real
  for name in "$@"; do
    # The shim needs a file to run, and 'type -P' searches PATH even when a
    # builtin or a function has the same name.
    real="$(PATH="${real_path}" type -P "${name}")" || real=""

    case "${real}" in
      /*) ;;
      *)
        flunk "Command '${name}' cannot be allowed: it is not on 'PATH'."
        return 1
        ;;
    esac

    # The path can hold the link of a base command, and a write would follow it
    # to the real one. The real PATH keeps 'rm', 'cat' and 'chmod' available
    # while the link of one of them is replaced.
    (
      PATH="${real_path}"
      rm -f "${sandbox}/bin/${name}" &&
        _mock_sandbox_write_shim "${sandbox}/bin/${name}" "${name}" "${real}" "${sandbox}/report" &&
        chmod +x "${sandbox}/bin/${name}"
    ) || return 1
  done
}

##
# Disables the sandbox mode.
#
# Globals:
#   PATH: Restored to the value saved when the mode was enabled.
#   BATS_HELPERS_MOCK_SANDBOX_REPORT: Unset. The report itself is kept, so that
#     'mock_verify' still reads it from a teardown.
##
mock_sandbox_disable() {
  local dir
  dir="$(_mock_resolve_tmp)" || return 1

  local saved="${dir}/.sandbox/path"

  if [ ! -e "${saved}" ]; then
    flunk "Mock sandbox is not enabled. Enable it with 'mock_sandbox_enable' first."
    return 1
  fi

  PATH="$(cat "${saved}")"
  rm -f "${saved}"

  unset -f command_not_found_handle
  export -fn _mock_sandbox_deny
  unset BATS_HELPERS_MOCK_SANDBOX_REPORT

  _mock_path_record
}

##
# Reports whether the sandbox mode is enabled.
##
mock_sandbox_enabled() {
  local dir
  dir="$(_mock_resolve_tmp)" || return 1

  [ -e "${dir}/.sandbox/path" ]
}

##
# Prints what left the mock boundary.
#
# Arguments:
#   1. kind: 'denied' for the commands the sandbox did not resolve, 'allowed'
#      for the ones it let run for real. Optional, defaults to both.
#
# Outputs:
#   STDOUT: One line per command, each named once, in the order the commands
#           were first seen.
##
mock_sandbox_report() {
  local kind="${1-}"

  case "${kind}" in
    '' | denied | allowed) ;;
    *)
      flunk "Kind '${kind}' is not known. Use 'denied' or 'allowed'."
      return 1
      ;;
  esac

  local dir
  dir="$(_mock_resolve_tmp)" || return 1

  local report="${dir}/.sandbox/report"
  [ -e "${report}" ] || return 0

  local -a seen=()
  local line
  local entry
  local skip

  while IFS= read -r line; do
    [ -n "${kind}" ] && [ "${line%% *}" != "${kind}" ] && continue

    skip=0
    for entry in "${seen[@]}"; do
      [ "${entry}" = "${line}" ] && skip=1
    done

    [ "${skip}" = "1" ] && continue

    seen+=("${line}")

    case "${line}" in
      denied\ *) echo "Command '${line#denied }' is not mocked and the mock sandbox denied it" ;;
      *) echo "Command '${line#allowed }' ran for real, allowed by the mock sandbox" ;;
    esac
  done <"${report}"

  return 0
}

##
# Records a command the sandbox did not resolve and reports it.
#
# Runs in whichever process hit the failed lookup, where the library is not
# loaded, so it uses builtins alone and must never call 'flunk'.
#
# Arguments:
#   1. name: Command name.
#
# Globals:
#   BATS_HELPERS_MOCK_SANDBOX_REPORT: Path to the report.
#
# Outputs:
#   STDERR: A diagnostic naming the command.
#
# Returns:
#   127 always, the status of a command that was not found.
##
_mock_sandbox_deny() {
  # The name can come from the data of the script, so its line breaks and
  # control characters are escaped.
  local name
  printf -v name '%q' "${1}"

  if [ -n "${BATS_HELPERS_MOCK_SANDBOX_REPORT-}" ]; then
    printf 'denied %s\n' "${name}" >>"${BATS_HELPERS_MOCK_SANDBOX_REPORT}"
  fi

  printf "Command '%s' is not mocked and the mock sandbox is enabled\n" "${name}" >&2

  return 127
}

##
# Writes the commands the library and the BATS harness run.
#
# These stay available inside the sandbox, so that the assertions, the file
# and fixture helpers, the retry and TUI runners, the generated mocks and
# 'run' itself keep working there. A test that needs one of them denied mocks
# it: the mock directory comes first on PATH and shadows the link. Every mock
# runs 'bash', 'cat' and 'id', so those 3 cannot be mocked. 'git', 'jq' and
# 'tar' are left out, because the sandbox exists to report such calls.
#
# Outputs:
#   STDOUT: The command names, separated by spaces.
##
_mock_sandbox_base_commands() {
  echo 'bash cat chmod cmp cp diff dirname find grep head id ln ls mkdir mktemp readlink rm sed sleep sort stat touch uname wc'
}

##
# Links the commands the library and the BATS harness run into the sandbox.
#
# On Windows each command gets a wrapper script instead, because a link to an
# MSYS binary cannot load the MSYS runtime DLL once PATH is stripped.
#
# Arguments:
#   1. bin: Directory to link them into.
##
_mock_sandbox_link_base() {
  local bin="${1}"

  local real_path
  real_path="$(_mock_sandbox_real_path)" || return 1

  local -a names=()
  read -ra names <<<"$(_mock_sandbox_base_commands)"

  local wrap=0
  case "$(uname)" in
    MINGW* | MSYS* | CYGWIN*) wrap=1 ;;
  esac

  local name
  local real
  local real_quoted
  for name in "${names[@]}"; do
    # An allowed command reports what it lets through, so its shim is not
    # replaced by a link that would let the same command through silently.
    [ -e "${bin}/${name}" ] && continue

    real="$(PATH="${real_path}" type -P "${name}")" || real=""

    # A command the machine does not have is nothing to link.
    [[ ${real} == /* ]] || continue

    if [ "${wrap}" = "1" ]; then
      # The path comes from the consumer's PATH and can hold shell syntax.
      printf -v real_quoted '%q' "${real}"
      printf '#!/bin/bash\nexec %s "$@"\n' "${real_quoted}" >"${bin}/${name}"
      chmod +x "${bin}/${name}"
      continue
    fi

    ln -sf "${real}" "${bin}/${name}"
  done

  return 0
}

##
# Writes the PATH that the real commands are found on.
#
# The mock directory is dropped from it, so that a command which is both mocked
# and allowed resolves to the real command rather than back into its own mock.
#
# Globals:
#   PATH: Used when the sandbox has no saved value yet.
#
# Outputs:
#   STDOUT: The PATH saved when the sandbox was enabled, else the current one,
#           in both cases without the mock directory.
##
_mock_sandbox_real_path() {
  local dir
  dir="$(_mock_resolve_tmp)" || return 1

  local saved="${dir}/.sandbox/path"
  local path="${PATH}"

  [ -e "${saved}" ] && path="$(cat "${saved}")"

  _mock_forward_path "${dir}" "${path}"
}

##
# Writes the script that runs an allowed command and records the escape.
#
# Arguments:
#   1. shim: Path to write the script to.
#   2. name: Command name.
#   3. real: Path to the real command.
#   4. report: Path to the report.
##
_mock_sandbox_write_shim() {
  local shim="${1}"
  local name="${2}"
  local real="${3}"
  local report="${4}"

  # The directory comes from the consumer through BATS_HELPERS_MOCK_TMPDIR, so
  # shell syntax in an unquoted path would run with the shim.
  local name_quoted
  local real_quoted
  local report_quoted
  printf -v name_quoted '%q' "${name}"
  printf -v real_quoted '%q' "${real}"
  printf -v report_quoted '%q' "${report}"

  # The shim of 'bash' is the first 'bash' on PATH, so it names its interpreter
  # by path.
  local interpreter="/usr/bin/env bash"
  [ "${name}" != "bash" ] || interpreter="${real}"

  cat <<EOF >"${shim}"
#!${interpreter}

printf 'allowed %s\n' ${name_quoted} >>${report_quoted}

exec ${real_quoted} "\$@"
EOF
}

##
## Call log.
##

##
# Writes a value in the canonical serialisation of one call argument.
#
# The value is wrapped in single quotes so that an empty argument stays visible
# and one holding whitespace stays a single field. Inside the quotes a
# backslash reads '\\', a single quote reads '\'', a tab reads '\t' and a
# newline reads '\n', so every argument occupies exactly one line and no two
# distinct arguments serialise the same way.
#
# Runs inside the mock's own process, so it must not call 'flunk'.
#
# Arguments:
#   1. value: Argument value. Optional, defaults to an empty string.
#
# Outputs:
#   STDOUT: The quoted value.
##
_mock_log_quote() {
  local value="${1-}"

  value="${value//\\/\\\\}"
  value="${value//\'/\\\'}"
  value="${value//$'\t'/\\t}"
  value="${value//$'\n'/\\n}"

  printf "'%s'" "${value}"
}

##
# Writes one call as a log line.
#
# Runs inside the mock's own process, so it must not call 'flunk'.
#
# Arguments:
#   1. name: Command name.
#   2+. Arguments the command was called with.
#
# Outputs:
#   STDOUT: The command name followed by every argument, each quoted by
#           '_mock_log_quote'.
##
_mock_log_line() {
  local name="${1}"
  shift

  local line="${name}"
  local argument

  for argument in "$@"; do
    line="${line} $(_mock_log_quote "${argument}")"
  done

  printf '%s\n' "${line}"
}

##
# Prints the arguments of one recorded call.
#
# Arguments:
#   1. line: Call serialised by '_mock_log_line'.
#
# Outputs:
#   STDOUT: The original arguments, each followed by a NUL byte.
##
_mock_log_args() {
  local rest="${1#"${1%% \'*}"}"

  # Octal escapes leave the quotes that delimit the arguments as the only ones.
  rest="${rest//\\\\/\\0134}"
  rest="${rest//\\\'/\\0047}"

  while [ -n "${rest}" ]; do
    rest="${rest# \'}"
    printf '%b\0' "${rest%%\'*}"
    rest="${rest#*\'}"
  done
}

##
# Appends a line to the call log.
#
# Runs inside the mock's own process, so it must not call 'flunk'.
#
# Arguments:
#   1. log: Path to the log.
#   2. line: Line to append.
##
_mock_log_append() {
  local log="${1}"
  local line="${2}"

  printf '%s\n' "${line}" >>"${log}"
}

##
# Resolves the path to the call log.
#
# Globals:
#   BATS_HELPERS_MOCK_TMPDIR: Directory the mocks are stored in.
#
# Outputs:
#   STDOUT: Path to the log, which does not exist until the first call.
##
_mock_log_path() {
  local dir
  dir="$(_mock_resolve_tmp)" || return 1

  printf '%s\n' "${dir}/mock.log"
}

##
# Prints the call log.
#
# Outputs:
#   STDOUT: Every recorded call, in the order the calls were made, including
#           the ones excluded from sequence comparisons.
##
mock_log_print() {
  local log
  log="$(_mock_log_path)" || return 1

  [ -e "${log}" ] || return 0

  cat "${log}"
}

##
# Excludes commands from sequence comparisons.
#
# The calls are still recorded and still visible to 'mock_log_print' and to the
# assertions that take a command name. Only 'mock_assert_calls',
# 'mock_assert_calls_in_order' and 'mock_assert_no_calls' skip them.
#
# Arguments:
#   1+. Command names to exclude.
##
mock_log_exclude() {
  if [ "$#" -eq 0 ]; then
    flunk "At least one command name is required."
    return 1
  fi

  local log
  log="$(_mock_log_path)" || return 1

  local name
  for name in "$@"; do
    printf '%s\n' "${name}" >>"${log}.excluded"
  done
}

##
# Prints the call log without the excluded commands.
#
# Outputs:
#   STDOUT: Every recorded call that 'mock_log_exclude' did not exclude.
##
_mock_log_filtered() {
  local log
  log="$(_mock_log_path)" || return 1

  [ -e "${log}" ] || return 0

  local -a excluded=()
  local name

  if [ -e "${log}.excluded" ]; then
    while IFS= read -r name; do
      [ -n "${name}" ] && excluded+=("${name}")
    done <"${log}.excluded"
  fi

  local line
  local candidate
  local skip

  while IFS= read -r line; do
    skip=0

    for candidate in "${excluded[@]}"; do
      [ "${line%% \'*}" = "${candidate}" ] && skip=1
    done

    [ "${skip}" = "1" ] && continue

    printf '%s\n' "${line}"
  done <"${log}"

  return 0
}

##
# Prints the recorded calls of one command.
#
# Arguments:
#   1. name: Command name.
#
# Outputs:
#   STDOUT: Every recorded call of the command, in the order the calls were
#           made.
##
_mock_log_calls_of() {
  local name="${1}"
  local log
  log="$(_mock_log_path)" || return 1

  [ -e "${log}" ] || return 0

  local line
  while IFS= read -r line; do
    [ "${line%% \'*}" = "${name}" ] && printf '%s\n' "${line}"
  done <"${log}"

  return 0
}

##
## Suggestions.
##

##
# Prints test code that accepts the recorded calls.
#
# The log holds no response, so the code marks with 'TODO' each place that needs
# the exit status and the output of the real command.
#
# Arguments:
#   1. form: One of 'specs' for argument specifications, 'steps' for the step
#      runner or 'calls' for 'mock_assert_calls'. Optional, defaults to all of
#      them.
#
# Outputs:
#   STDOUT: The code, without the calls that 'mock_log_exclude' excluded.
##
mock_log_suggest() {
  local form="${1-}"

  case "${form}" in
    '' | specs | steps | calls) ;;
    *)
      flunk "Form '${form}' is not known. Use 'specs', 'steps' or 'calls'."
      return 1
      ;;
  esac

  # A quote after a space opens the first argument in the log.
  local name
  while IFS= read -r name; do
    case "${name}" in
      *" '"*)
        flunk "Command name '${name}' holds a quote after a space, so its calls cannot be read from the log."
        return 1
        ;;
    esac
  done < <(_mock_names)

  local log
  log="$(_mock_log_filtered)" || return 1

  if [ -z "${log}" ]; then
    echo "# No calls were recorded."
    return 0
  fi

  local -a calls=()
  mapfile -t calls <<<"${log}"

  case "${form}" in
    specs) _mock_suggest_specs "${calls[@]}" ;;
    steps) _mock_suggest_steps "${calls[@]}" ;;
    calls) _mock_suggest_calls "${calls[@]}" ;;
    *)
      echo "# Argument specifications."
      _mock_suggest_specs "${calls[@]}"
      echo
      echo "# Step runner."
      _mock_suggest_steps "${calls[@]}"
      echo
      echo "# Call sequence."
      _mock_suggest_calls "${calls[@]}"
      ;;
  esac
}

##
# Prints argument specifications that accept calls.
#
# Arguments:
#   1+. Calls, each serialised by '_mock_log_line'.
#
# Outputs:
#   STDOUT: The code that creates each mock, and 1 specification for each
#           distinct call.
##
_mock_suggest_specs() {
  local -A known=()
  local -A named=()
  local -A variables=()
  local -a names=()
  local -a distinct=()
  local call
  local name

  for call in "$@"; do
    [ -n "${known["${call}"]-}" ] && continue
    known["${call}"]=1
    distinct+=("${call}")

    name="${call%% \'*}"
    [ -n "${named["${name}"]-}" ] && continue
    named["${name}"]=1
    names+=("${name}")
  done

  local kind
  local variable
  local base
  local suffix
  local separator=""

  for name in "${names[@]}"; do
    kind="$(_mock_suggest_kind "${name}")"

    base="$(_mock_suggest_variable "${name}")"
    [ "${kind}" = "unnamed" ] && base="mock_unnamed"

    variable="${base}"
    suffix=2
    while [ -n "${variables["${variable}"]-}" ]; do
      variable="${base}_${suffix}"
      suffix=$((suffix + 1))
    done
    variables["${variable}"]=1

    printf '%s' "${separator}"
    separator=$'\n'

    case "${kind}" in
      function) printf 'mock_function %s %s\n' "$(_mock_suggest_quote "${name}")" "${variable}" ;;
      unnamed) echo "${variable}=\"\$(mock_create)\"" ;;
      *) echo "${variable}=\"\$(mock_command $(_mock_suggest_quote "${name}"))\"" ;;
    esac

    for call in "${distinct[@]}"; do
      [ "${call%% \'*}" = "${name}" ] || continue

      echo
      _mock_suggest_spec "${variable}" "${call}"
    done
  done
}

##
# Prints the argument specification that accepts one call.
#
# Arguments:
#   1. variable: Name of the variable that holds the mock.
#   2. call: Call serialised by '_mock_log_line'.
#
# Outputs:
#   STDOUT: The code.
##
_mock_suggest_spec() {
  local variable="${1}"
  local call="${2}"
  local position=0
  local argument

  echo "spec=\"\$(mock_spec_add \"\${${variable}}\")\""

  while IFS= read -r -d '' argument; do
    position=$((position + 1))
    printf '%s\n' "mock_spec_arg \"\${spec}\" ${position} equals $(_mock_suggest_quote "${argument}")"
  done < <(_mock_log_args "${call}")

  echo "mock_spec_count \"\${spec}\" ${position}"

  # shellcheck disable=SC2016 # The variables are part of the printed code.
  printf '%s\n' \
    'mock_spec_set_status "${spec}" 0 # TODO: Set the exit status.' \
    '# TODO: Set the output: mock_spec_set_output "${spec}" "..."'
}

##
# Prints step runner steps that accept calls.
#
# Arguments:
#   1+. Calls, each serialised by '_mock_log_line'.
#
# Outputs:
#   STDOUT: The 'STEPS' array: 1 command step for each call, then the sequence
#           of the calls.
##
_mock_suggest_steps() {
  local call
  local name
  local kind
  local step_args
  local argument
  local -a arguments=()
  local -A noted=()

  echo "declare -a STEPS=("

  for call in "$@"; do
    name="${call%% \'*}"
    kind="$(_mock_suggest_kind "${name}")"

    # The step runner ends the name at a space, the command at a '#' and the
    # name in its list of mocks at a '='.
    case "${name}" in
      *[\ \#=]*) kind="unsupported" ;;
    esac

    if [ "${kind}" != "command" ]; then
      [ -n "${noted["${name}"]-}" ] && continue
      noted["${name}"]=1

      case "${kind}" in
        function) echo "  # A step cannot mock the function '${name}'. Mock it with 'mock_function'." ;;
        unnamed) echo "  # A step cannot mock '${name}': 'mock_create' picks a new name on each run." ;;
        *) echo "  # A step cannot hold the name '${name}'. Mock it with 'mock_command'." ;;
      esac

      continue
    fi

    arguments=()
    while IFS= read -r -d '' argument; do
      arguments+=("${argument}")
    done < <(_mock_log_args "${call}")

    if ! step_args="$(_mock_suggest_step_args "${arguments[@]}")"; then
      echo "  # A command step cannot hold these arguments, so '*' accepts any. The '=' step checks them."
      step_args="*"
    fi

    printf '  %s # TODO: Set the exit status and the output.\n' "$(_mock_suggest_quote "@${name}${step_args:+ ${step_args}} # 0")"
  done

  echo

  for call in "$@"; do
    case "${call}" in
      *$'\r'*) echo "  # Bash on Windows drops the carriage return from this step. Use the 'calls' form there." ;;
    esac

    printf '  %s\n' "$(_mock_suggest_quote "= ${call}")"
  done

  echo ")"
}

##
# Writes call arguments as the step runner reads them.
#
# Arguments:
#   1+. Arguments the command was called with.
#
# Outputs:
#   STDOUT: The arguments, separated by spaces.
#
# Returns:
#   0 when the step runner reads the same arguments back, 1 when it does not.
##
_mock_suggest_step_args() {
  local IFS=' '
  local joined="$*"

  # The step runner collapses spaces, reads one line, takes a lone '*' as a
  # wildcard and holds the place of an escaped '#' with '__ESCAPED_HASH__'.
  # Bash on Windows drops a carriage return from an array literal.
  case "${joined}" in
    '*' | ' '* | *' ' | *'  '* | *$'\n'* | *$'\r'* | *__ESCAPED_HASH*) return 1 ;;
  esac

  printf '%s' "${joined//\#/\\#}"
}

##
# Prints the assertion that accepts a sequence of calls.
#
# Arguments:
#   1+. Calls, each serialised by '_mock_log_line'.
#
# Outputs:
#   STDOUT: The code.
##
_mock_suggest_calls() {
  local call
  local name
  local expected=""
  local -A noted=()

  for call in "$@"; do
    expected="${expected} "$'\\\n'"  $(_mock_suggest_quote "${call}")"

    name="${call%% \'*}"
    [ -n "${noted["${name}"]-}" ] && continue
    noted["${name}"]=1

    if [ "$(_mock_suggest_kind "${name}")" = "unnamed" ]; then
      echo "# The name '${name}' changes on each run, because 'mock_create' picks it."
    fi
  done

  printf 'mock_assert_calls%s\n' "${expected}"
}

##
# Prints how the mock of a recorded name was created.
#
# Arguments:
#   1. name: Name the call log holds.
#
# Outputs:
#   STDOUT: 'command', 'function', or 'unnamed' for a mock that 'mock_create'
#           created.
##
_mock_suggest_kind() {
  local name="${1}"
  local mock

  while IFS= read -r mock; do
    [ "$(cat "${mock}.name")" = "${name}" ] || continue

    if [ "${mock##*/}" = "${name}" ]; then
      echo "unnamed"
      return 0
    fi

    if [ -e "${mock}.function" ]; then
      echo "function"
      return 0
    fi
  done < <(_mock_paths)

  echo "command"
}

##
# Prints a variable name for the mock of a command.
#
# Arguments:
#   1. name: Command name.
#
# Outputs:
#   STDOUT: The variable name.
##
_mock_suggest_variable() {
  # Other locales count accented letters as part of the ranges.
  local LC_ALL=C

  printf 'mock_%s\n' "${1//[!a-zA-Z0-9_]/_}"
}

##
# Quotes a value as Bash source code on one line.
#
# Arguments:
#   1. value: Value to quote.
#
# Outputs:
#   STDOUT: The quoted value.
##
_mock_suggest_quote() {
  local value="${1}"

  case "${value}" in
    *[[:cntrl:]]*)
      printf '%q' "${value}"
      return 0
      ;;
    *\'*) ;;
    *[\\\"\$\`]*)
      printf "'%s'" "${value}"
      return 0
      ;;
  esac

  value="${value//\\/\\\\}"
  value="${value//\"/\\\"}"
  value="${value//\$/\\\$}"
  value="${value//\`/\\\`}"

  printf '"%s"' "${value}"
}

##
## Call inspection.
##

##
# Prints the number of times a mock was called.
#
# Arguments:
#   1. mock: Path to the mock.
#
# Outputs:
#   STDOUT: Number of calls.
##
mock_get_call_num() {
  local mock="${1?'Mock must be specified'}"

  cat "${mock}.call_num"
}

##
# Prints the arguments a mock was called with.
#
# Arguments:
#   1. mock: Path to the mock.
#   2. n: Index of the call. Optional, defaults to the last one.
#
# Outputs:
#   STDOUT: The arguments, separated by spaces.
##
mock_get_call_args() {
  local mock="${1?'Mock must be specified'}"
  local n
  n="$(_mock_resolve_n "${mock}" "${2-}")" || return 1

  cat "${mock}.args.${n}"
}

##
# Prints the user a mock was called as.
#
# Arguments:
#   1. mock: Path to the mock.
#   2. n: Index of the call. Optional, defaults to the last one.
#
# Outputs:
#   STDOUT: User name.
##
mock_get_call_user() {
  local mock="${1?'Mock must be specified'}"
  local n
  n="$(_mock_resolve_n "${mock}" "${2-}")" || return 1

  cat "${mock}.user.${n}"
}

##
# Prints the value an environment variable held when a mock was called.
#
# Arguments:
#   1. mock: Path to the mock.
#   2. var: Variable name.
#   3. n: Index of the call. Optional, defaults to the last one.
#
# Outputs:
#   STDOUT: Variable value.
##
mock_get_call_env() {
  local mock="${1?'Mock must be specified'}"
  : "${2?'Variable name must be specified'}"
  local n
  n="$(_mock_resolve_n "${mock}" "${3-}")" || return 1

  # The code under test can rewrite the record, so it runs in a process that
  # holds no unexported variable of the test. The record can declare any name,
  # so the script uses only positional parameters.
  # shellcheck disable=SC2016 # The inner shell expands the variables.
  "${BASH}" -c 'source "${1}"; printf "%s\n" "${!2}"' bash "${mock}.env.${n}" "${2}"
}

##
# Reports whether a mock was called with the expected arguments.
#
# Arguments:
#   1. mock: Path to the mock.
#   2. expected_args: Expected arguments, separated by spaces, or '*' to accept
#      any arguments.
#   3. n: Index of the call. Optional, defaults to the last one.
#
# Returns:
#   0 when the arguments match, 1 when they do not. The mismatch is not
#   reported, so that a caller can word the failure in its own terms.
##
mock_assert_call_args() {
  local mock="${1?'Mock must be specified'}"
  local expected_args="${2?'Expected arguments must be specified'}"
  local n="${3-}"

  [ "${expected_args}" = "*" ] && return 0

  local actual_args
  actual_args="$(mock_get_call_args "${mock}" "${n}")" || return 1

  [ "${expected_args}" = "${actual_args}" ]
}

##
# Prints what a mock received on STDIN.
#
# Arguments:
#   1. mock: Path to the mock.
#   2. n: Index of the call. Optional, defaults to the last one.
#
# Outputs:
#   STDOUT: The input, byte for byte.
##
mock_get_call_stdin() {
  local mock="${1?'Mock must be specified'}"
  local record
  record="$(_mock_stdin_path "${mock}" "${2-}")" || return 1

  cat "${record}"
}

##
# Asserts what a mock received on STDIN.
#
# The whole input is compared, including its trailing newlines.
#
# Arguments:
#   1. mock: Path to the mock.
#   2. expected: Expected input.
#   3. n: Index of the call. Optional, defaults to the last one.
##
mock_assert_call_stdin() {
  local mock="${1?'Mock must be specified'}"
  local expected="${2?'Expected input must be specified'}"
  local record
  record="$(_mock_stdin_path "${mock}" "${3-}")" || return 1

  # 'read' keeps the trailing newlines that command substitution strips, and
  # succeeds only when it stops at a NUL byte.
  local actual
  if IFS= read -r -d '' actual <"${record}"; then
    flunk "Input of call '${record##*.}' holds a NUL byte, which a string cannot hold. Compare the output of 'mock_get_call_stdin' as a file instead."
    return 1
  fi

  case "${actual}" in
    "${expected}") return 0 ;;
  esac

  format_error "Mock received unexpected input" "command" "$(cat "${mock}.name")" "call" "${record##*.}" "expected" "${expected}" "actual" "${actual}" | flunk
}

##
# Resolves the path to the recorded input of a call.
#
# Arguments:
#   1. mock: Path to the mock.
#   2. n: Index of the call. Optional, defaults to the last one.
#
# Outputs:
#   STDOUT: Path to the record.
##
_mock_stdin_path() {
  local mock="${1}"
  local n
  n="$(_mock_resolve_n "${mock}" "${2-}")" || return 1

  if [ ! -e "${mock}.stdin.${n}" ]; then
    flunk "Mock '$(cat "${mock}.name")' did not record the input of call '${n}'. Enable recording with 'mock_set_record_stdin' before the call."
    return 1
  fi

  printf '%s\n' "${mock}.stdin.${n}"
}

##
# Resolves a call index, defaulting to the last call.
#
# Arguments:
#   1. mock: Path to the mock.
#   2. n: Index of the call. Optional.
#
# Outputs:
#   STDOUT: Call index.
##
_mock_resolve_n() {
  local mock="${1?'Mock must be specified'}"

  local call_num
  call_num="$(_mock_counter_read "${mock}.call_num")" || return 1

  local n="${2:-${call_num}}"
  [ "${n}" -eq 0 ] && n=1

  if [ "${n}" -gt "${call_num}" ]; then
    flunk "Mock must be called at least '${n}' time(s)."
    return 1
  fi

  printf '%s\n' "${n}"
}

##
## Registry.
##

##
# Reports whether a command name belongs to a mock.
#
# Arguments:
#   1. name: Command name.
#
# Returns:
#   0 when a mock is registered under the name, 1 when none is.
##
_mock_name_registered() {
  local name="${1}"
  local registered

  while IFS= read -r registered; do
    [ "${registered}" = "${name}" ] && return 0
  done < <(_mock_names)

  return 1
}

##
# Asserts that a command name belongs to a mock.
#
# Arguments:
#   1. name: Command name.
##
_mock_assert_registered() {
  local name="${1}"

  _mock_name_registered "${name}" && return 0

  flunk "Command '${name}' is not mocked. Register it with 'mock_command' first."
}

##
# Prints the mocks created by the test.
#
# Outputs:
#   STDOUT: One mock path per line.
##
_mock_paths() {
  local dir
  dir="$(_mock_resolve_tmp)" || return 1

  local name_file
  for name_file in "${dir}"/*.name; do
    [ -e "${name_file}" ] || continue
    printf '%s\n' "${name_file%.name}"
  done

  return 0
}

##
# Prints the commands mocked by the test.
#
# Outputs:
#   STDOUT: One command name per line.
##
_mock_names() {
  local paths
  paths="$(_mock_paths)" || return 1

  [ -n "${paths}" ] || return 0

  local mock
  while IFS= read -r mock; do
    cat "${mock}.name"
    echo
  done <<<"${paths}"

  return 0
}

##
## Assertions.
##

##
# Asserts that the mocked commands were called in the given order.
#
# Arguments:
#   1+. Expected calls, one per argument, each in the serialisation
#       '_mock_log_quote' documents. No arguments asserts that nothing was
#       called.
##
mock_assert_calls() {
  local expected=""

  # The captured log has no trailing newline, so the expectations end without
  # one too.
  if [ "$#" -gt 0 ]; then
    printf -v expected '%s\n' "$@"
    expected="${expected%$'\n'}"
  fi

  local actual
  actual="$(_mock_log_filtered)" || return 1

  [ "${expected}" = "${actual}" ] && return 0

  format_error "Call log does not match the expected sequence" "expected" "${expected}" "actual" "${actual}" | flunk
}

##
# Asserts that the given calls happened in the given order.
#
# Other calls may happen before, between and after them. A call given more than
# once has to be recorded as many times.
#
# Arguments:
#   1+. Expected calls, one per argument, each in the serialisation
#       '_mock_log_quote' documents.
##
mock_assert_calls_in_order() {
  if [ "$#" -eq 0 ]; then
    flunk "At least one expected call is required."
    return 1
  fi

  local call
  for call in "$@"; do
    # A call can lack the quotes around its arguments, so its first word is
    # checked before the name that ends at the first quoted argument.
    _mock_name_registered "${call%% *}" || _mock_assert_registered "${call%% \'*}" || return 1
  done

  local log
  log="$(_mock_log_filtered)" || return 1

  # A here-string of an empty log would read as one empty call.
  local -a recorded=()
  [ -n "${log}" ] && mapfile -t recorded <<<"${log}"

  local -a after=()
  local position=0

  for call in "$@"; do
    while [ "${position}" -lt "${#recorded[@]}" ] && [ "${recorded[position]}" != "${call}" ]; do
      position=$((position + 1))
    done

    if [ "${position}" -eq "${#recorded[@]}" ]; then
      format_error "Call was not found in the expected order" "call" "${call}" "${after[@]}" "log" "${log}" | flunk
      return 1
    fi

    after=("after" "${call}")
    position=$((position + 1))
  done
}

##
# Asserts that no mocked command was called.
##
mock_assert_no_calls() {
  local actual
  actual="$(_mock_log_filtered)" || return 1

  [ -z "${actual}" ] && return 0

  format_error "Mocked commands were called, but none should have been" "calls" "${actual}" | flunk
}

##
# Asserts that a command was called.
#
# Arguments:
#   1. name: Command name.
##
mock_assert_called() {
  local name="${1?'Command name must be specified'}"

  _mock_assert_registered "${name}" || return 1

  local matched
  matched="$(_mock_log_calls_of "${name}")" || return 1

  [ -n "${matched}" ] && return 0

  format_error "Command was not called" "command" "${name}" | flunk
}

##
# Asserts that a command was not called.
#
# Arguments:
#   1. name: Command name.
##
mock_assert_not_called() {
  local name="${1?'Command name must be specified'}"

  _mock_assert_registered "${name}" || return 1

  local matched
  matched="$(_mock_log_calls_of "${name}")" || return 1

  [ -z "${matched}" ] && return 0

  format_error "Command was called, but should not have been" "command" "${name}" "calls" "${matched}" | flunk
}

##
# Asserts that a command was called an exact number of times.
#
# Arguments:
#   1. name: Command name.
#   2. count: Expected number of calls.
##
mock_assert_call_count() {
  _mock_assert_count "${1?'Command name must be specified'}" "${2?'Count must be specified'}" "exactly"
}

##
# Asserts that a command was called at least a number of times.
#
# Arguments:
#   1. name: Command name.
#   2. count: Lowest accepted number of calls.
##
mock_assert_call_count_at_least() {
  _mock_assert_count "${1?'Command name must be specified'}" "${2?'Count must be specified'}" "at least"
}

##
# Asserts that a command was called at most a number of times.
#
# Arguments:
#   1. name: Command name.
#   2. count: Highest accepted number of calls.
##
mock_assert_call_count_at_most() {
  _mock_assert_count "${1?'Command name must be specified'}" "${2?'Count must be specified'}" "at most"
}

##
# Asserts how the number of calls of a command compares to a count.
#
# Arguments:
#   1. name: Command name.
#   2. count: Number of calls to compare to.
#   3. bound: One of 'exactly', 'at least' or 'at most'.
##
_mock_assert_count() {
  local name="${1}"
  local count="${2}"
  local bound="${3}"

  case "${count}" in
    '' | *[!0-9]*)
      flunk "Count '${count}' is not a non-negative integer."
      return 1
      ;;
  esac

  _mock_assert_registered "${name}" || return 1

  local matched
  matched="$(_mock_log_calls_of "${name}")" || return 1

  # A here-string of an empty log would read as one empty call.
  local -a calls=()
  [ -n "${matched}" ] && mapfile -t calls <<<"${matched}"

  local actual="${#calls[@]}"

  case "${bound}" in
    'exactly') [ "${actual}" -eq "${count}" ] && return 0 ;;
    'at least') [ "${actual}" -ge "${count}" ] && return 0 ;;
    'at most') [ "${actual}" -le "${count}" ] && return 0 ;;
  esac

  format_error "Command was called an unexpected number of times" "command" "${name}" "expected" "${bound} ${count}" "actual" "${actual}" "calls" "${matched}" | flunk
}

##
# Asserts that every expectation of every mock was met.
#
# The sandbox belongs to the test and not to a mock, so its report is always
# checked, whichever mocks are named.
#
# Arguments:
#   1+. Mocks to verify. Optional, defaults to every mock of the test.
#
# Outputs:
#   File descriptor 3: The commands the sandbox allowed to run for real, and
#     the warning that PATH changed after 'mock_setup'.
##
mock_verify() {
  local -a mocks=()

  if [ "$#" -gt 0 ]; then
    mocks=("$@")
  else
    mapfile -t mocks < <(_mock_paths)
  fi

  local mock
  for mock in "${mocks[@]}"; do
    if [ ! -e "${mock}.call_num" ]; then
      flunk "Mock '${mock}' does not exist. Create it with 'mock_command' first."
      return 1
    fi
  done

  local -a problems=()
  local problem

  for mock in "${mocks[@]}"; do
    while IFS= read -r problem; do
      problems+=("${problem}")
    done < <(_mock_verify_mock "${mock}")
  done

  mock_path_check

  # A denied command fails the verification. An allowed one ran on request, so
  # it is only printed.
  while IFS= read -r problem; do
    problems+=("${problem}")
  done < <(mock_sandbox_report 'denied')

  local escape
  while IFS= read -r escape; do
    echo "${escape}" >&3
  done < <(mock_sandbox_report 'allowed')

  [ "${#problems[@]}" -eq 0 ] && return 0

  local message
  printf -v message '%s\n' "${problems[@]}"

  format_error "Mock expectations were not met" "unmet" "${message%$'\n'}" | flunk
}

##
# Prints the unmet expectations of one mock.
#
# Arguments:
#   1. mock: Path to the mock.
#
# Outputs:
#   STDOUT: One line per unmet expectation, and nothing when all of them
#           were met.
#
# Returns:
#   0 always. An unmet expectation is reported on STDOUT rather than by the
#   exit status.
##
_mock_verify_mock() {
  local mock="${1}"

  local name
  name="$(cat "${mock}.name")"

  if [ -e "${mock}.unexpected" ]; then
    local line
    while IFS= read -r line; do
      echo "Mock '${name}' received a call that no expectation covers: ${line}"
    done <"${mock}.unexpected"

    _mock_spec_describe_all "${mock}"
  fi

  local call_num
  if ! call_num="$(_mock_counter_read "${mock}.call_num" 2>&1)"; then
    echo "${call_num}"
    return 0
  fi

  if [ -e "${mock}.expect_ordinal" ]; then
    local ordinal
    while IFS= read -r ordinal; do
      [ "${ordinal}" -le "${call_num}" ] && continue
      echo "Mock '${name}' has a response configured for call ${ordinal}, but was called ${call_num} time(s)"
    done <"${mock}.expect_ordinal"
  fi

  [ -e "${mock}.spec_num" ] || return 0

  local spec_num
  if ! spec_num="$(_mock_counter_read "${mock}.spec_num" 2>&1)"; then
    echo "${spec_num}"
    return 0
  fi

  local i
  for ((i = 1; i <= spec_num; i++)); do
    [ "$(cat "${mock}.spec.${i}.hits")" = "0" ] || continue
    echo "Mock '${name}' argument specification ${i} never accepted a call"
  done

  return 0
}
