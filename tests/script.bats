#!/usr/bin/env bats
#
# Tests for script helpers.
#
# shellcheck disable=SC2016,SC2030,SC2031

load _test_helper

##
# Writes a script read from STDIN and names it in 'script'.
##
create_script() {
  script="${BATS_TEST_TMPDIR}/script.sh"
  cat >"${script}"
}

@test "script_load_functions" {
  create_script <<'SCRIPT'
#!/usr/bin/env bash
set -eu
touch "${BATS_TEST_TMPDIR}/ran"
greet() {
  echo "Hello, ${1}"
}

function shout {
  echo "${1}!"
}

function whisper() {
  echo "(${1})"
}
greet "main"
exit 1
SCRIPT

  script_load_functions "${script}" greet shout

  assert_equal "Hello, World" "$(greet "World")"
  assert_equal "World!" "$(shout "World")"

  run greet "run"
  assert_success
  assert_output "Hello, run"

  # Only the named functions are loaded, and nothing else runs.
  run declare -F whisper
  assert_failure
  assert_file_not_exists "${BATS_TEST_TMPDIR}/ran"

  script_load_functions "${script}" whisper
  assert_equal "(World)" "$(whisper "World")"
}

@test "script_load_functions runs a loaded function in the shell of the test" {
  create_script <<'SCRIPT'
remember() {
  remembered="${1}"
}
fail_with() { return "${1}"; }
SCRIPT

  script_load_functions "${script}" remember fail_with

  remembered=""
  remember "value"
  assert_equal "value" "${remembered}"

  run fail_with 3
  assert_failure_status 3
}

@test "script_load_functions loads functions that can be mocked" {
  create_script <<'SCRIPT'
notify() { echo "original ${1}"; }
deploy() { notify "${1}"; }
cat() { echo "original"; }
SCRIPT

  script_load_functions "${script}" deploy notify
  local before
  before="$(declare -pf notify)"

  # A second cycle covers mocking a function that was already restored.
  local mock_notify
  for _ in 1 2; do
    mock_function "notify" mock_notify
    mock_set_output "${mock_notify}" "mocked"
    assert_equal "mocked" "$(deploy "staging")"
    mock_assert_call_args "${mock_notify}" "staging" 1

    mock_function_restore "notify"
    assert_equal "${before}" "$(declare -pf notify)"
    assert_equal "original staging" "$(deploy "staging")"
  done

  # The names that the library needs stay refused.
  script_load_functions "${script}" cat
  run mock_function "cat" mock_cat
  unset -f cat
  assert_failure
  assert_output_contains "Function 'cat' cannot be mocked"
}

@test "script_load_functions loads after functions that replace builtins" {
  create_script <<'SCRIPT'
eval() { echo "loaded eval"; }
source() { echo "loaded source"; }
builtin() { echo "loaded builtin"; }
target() { echo "target"; }
SCRIPT

  # The subshell keeps the functions out of the test.
  (
    script_load_functions "${script}" eval source builtin
    script_load_functions "${script}" target
    [ "$(target)" = "target" ] || exit 1
    [ "$(builtin)" = "loaded builtin" ] || exit 1
  )
}

@test "A loaded function does not replace the builtins that mock a function" {
  create_script <<'SCRIPT'
eval() { echo "loaded eval"; }
source() { echo "loaded source"; }
target() { echo "original"; }
SCRIPT

  local mock_target

  # The subshell keeps the functions out of the test.
  (
    script_load_functions "${script}" eval source target

    mock_function "target" mock_target
    mock_set_output "${mock_target}" "mocked"
    [ "$(target)" = "mocked" ] || exit 1

    mock_function_restore "target"
    [ "$(target)" = "original" ] || exit 1
    ! shopt -q extglob || exit 1
  )
}

@test "script_load_functions reads every form of a definition" {
  test_form() {
    printf '%s\n' 'echo "before"' "${1}" 'echo "after"' >"${BATS_TEST_TMPDIR}/form.sh"

    unset -f target
    run script_load_functions "${BATS_TEST_TMPDIR}/form.sh" target
    assert_success
    assert_output ""

    script_load_functions "${BATS_TEST_TMPDIR}/form.sh" target
    assert_equal "${2}" "$(target 2>&1)"
  }

  test_form 'target() { echo "x"; }' "x"
  test_form 'target(){ echo "x"; }' "x"
  test_form '  target ( ) { echo "x"; }' "x"
  test_form $'\ttarget() {\n\t\techo "x"\n\t}' "x"
  test_form 'function target { echo "x"; }' "x"
  test_form 'function target() { echo "x"; }' "x"
  test_form 'function  target  () { echo "x"; }' "x"
  test_form $'target()\n{\n  echo "x"\n}' "x"
  test_form $'function target\n\n  # Comment {\n  {\n  echo "x"\n}' "x"
  test_form $'target() { # Comment }\n  echo "x"\n}' "x"
  test_form 'target() {(echo "x"); }' "x"
  test_form 'target() {>&1 echo "x"; }' "x"
  test_form 'target() (echo "x")' "x"
  test_form $'target() (\n  case "a" in a) echo "$(echo "x")" ;; esac # )\n)' "x"
  test_form $'target() {\n  (echo "x")}' "x"
  test_form $'target() {\n  if true; then { echo "x"; }; fi\n}' "x"
}

@test "script_load_functions reads past braces that do not end the function" {
  create_script <<'SCRIPT'
braces() {
  # A comment with a brace }
  echo "double }"
  echo 'single
}
'
  echo } "${1:-}" }x
  cat <<EOF
}
here ${1}
EOF
  cat <<-'EOF'
	}
	tab
	EOF
  cat <<'}'
delimiter
}
  inner() { echo "inner"; }
  inner
  echo "end"
}
echo "outside"
SCRIPT

  script_load_functions "${script}" braces

  run braces "arg"
  assert_success
  assert_output 'double }
single
}

} arg }x
}
here arg
}
tab
delimiter
inner
end'
}

@test "script_load_functions leaves out the code after a function" {
  test_trailing() {
    printf '%s\n' "${1}" 'echo "after"' >"${BATS_TEST_TMPDIR}/trailing.sh"

    script_load_functions "${BATS_TEST_TMPDIR}/trailing.sh" target >"${BATS_TEST_TMPDIR}/output"
    assert_file_empty "${BATS_TEST_TMPDIR}/output"
    assert_file_not_exists "${BATS_TEST_TMPDIR}/ran"
    assert_equal "x" "$(target)"
  }

  local ran="touch '${BATS_TEST_TMPDIR}/ran'"

  test_trailing "target() { echo 'x'; }; ${ran}"
  test_trailing "target() { echo 'x'; };${ran}"
  test_trailing "target() { echo 'x'; } && ${ran}"
  test_trailing "target() { echo 'x'; } | ${ran}"
  test_trailing "target() { echo 'x'; } & ${ran}"
  test_trailing "target() { echo 'x'; } # ; ${ran}"
  test_trailing "target() (echo 'x'); ${ran}"
  test_trailing "target() { echo 'x'; } 2>&1; ${ran}"
  test_trailing "target() {"$'\n'"  echo 'x'"$'\n'"}; if true; then ${ran}"$'\n'"fi"
  test_trailing "target() { cat <<EOF; }; ${ran}"$'\n'"x"$'\n'"EOF"
  test_trailing "target() { echo 'x'; }\\"$'\n'"; ${ran}; { :; }"
  test_trailing "target() { echo 'x'; } \\"$'\n'"\\"$'\n'"; ${ran}; { :; }"
  test_trailing "target() { echo 'x'; } <<A\\;B"$'\n'"; ${ran}"$'\n'"A"$'\n'"A;B"
  test_trailing "target() { echo 'x'; }; other() {"$'\n'"  ${ran}"$'\n'"}; other"
}

@test "script_load_functions keeps the redirections of a function" {
  create_script <<'SCRIPT'
both() { echo "out"; echo "err" >&2; } &>"${log}"; echo "ran"
merged() {
  echo "err" >&2
} 2>&1 # Comment
quoted() { echo "out"; } >"${log};name" # Comment
clobber() { echo "out"; } >|"${log}"
continued() { echo "out"; } \
  >"${log}"
heredoc() { cat; } <<EOF; echo "ran"
}
input ${1}
EOF
SCRIPT

  local log="${BATS_TEST_TMPDIR}/log"

  run script_load_functions "${script}" both merged quoted clobber continued heredoc
  assert_success
  assert_output ""

  script_load_functions "${script}" both merged quoted clobber continued heredoc

  both
  assert_equal $'out\nerr' "$(cat "${log}")"
  assert_equal "err" "$(merged 2>/dev/null)"

  quoted
  assert_equal "out" "$(cat "${log};name")"

  clobber
  assert_equal "out" "$(cat "${log}")"

  rm "${log}"
  continued
  assert_equal "out" "$(cat "${log}")"

  assert_equal $'}\ninput arg' "$(heredoc "arg")"
}

@test "script_load_functions ignores a definition inside text" {
  create_script <<'SCRIPT'
target() { echo "code"; }
cat <<EOF
target() { echo "here-document"; }
EOF
usage="
target() { echo "'string'"; }
"
# target() { echo "comment"; }
SCRIPT

  script_load_functions "${script}" target
  assert_equal "code" "$(target)"

  create_script <<'SCRIPT'
cat <<EOF
only_text() { echo "here-document"; }
EOF
SCRIPT

  run script_load_functions "${script}" only_text
  assert_failure
  assert_output_contains "Function is not defined in the file"

  # The script needs an option that the test does not set.
  create_script <<'SCRIPT'
shopt -s extglob
case "x" in @(x)) : ;; esac
target() { echo "code"; }
cat <<EOF
target() { echo "here-document"; }
only_text() { echo "here-document"; }
EOF
SCRIPT

  script_load_functions "${script}" target
  assert_equal "code" "$(target)"

  run script_load_functions "${script}" only_text
  assert_failure
  assert_output_contains "Function is not defined in the file"
}

@test "script_load_functions ignores a definition inside a here-document without an end" {
  create_script <<'SCRIPT'
target() { echo "code"; }
cat <<EOF
target() { echo "here-document"; }
SCRIPT

  script_load_functions "${script}" target
  assert_equal "code" "$(target)"
}

@test "script_load_functions loads the last definition of a name" {
  create_script <<'SCRIPT'
target() { echo "first"; }
target() {
  target() { echo "nested"; }
  echo "last"
}
if false; then
  other() { echo "other"; }
fi
SCRIPT

  script_load_functions "${script}" target other
  assert_equal "last" "$(target)"
  assert_equal "other" "$(other)"
}

@test "script_load_functions does not mistake another line for a definition" {
  create_script <<'SCRIPT'
target one
target
target-long() { echo "long"; }
my_target() { echo "my"; }
function target_two { echo "two"; }
target=()
SCRIPT

  run script_load_functions "${script}" target
  assert_failure
  assert_output_contains "Function is not defined in the file"

  script_load_functions "${script}" target-long target_two
  assert_equal "long" "$(target-long)"
  assert_equal "two" "$(target_two)"
}

@test "script_load_functions reports a function that is not found" {
  create_script <<'SCRIPT'
present() { echo "x"; }
SCRIPT

  run script_load_functions "${script}" present absent
  assert_failure
  assert_output_contains '-- Function is not defined in the file --
function : absent
file     : ${BATS_TEST_TMPDIR}/script.sh
--'

  # A failure loads none of the functions.
  script_load_functions "${script}" present absent >/dev/null 2>&1 || true
  run declare -F present
  assert_failure
}

@test "script_load_functions reports a definition without an end" {
  test_unparsed() {
    printf '%s\n' "${1}" >"${BATS_TEST_TMPDIR}/unparsed.sh"

    run script_load_functions "${BATS_TEST_TMPDIR}/unparsed.sh" target
    assert_failure
    assert_output_contains '-- Function definition cannot be parsed --
function : target
file     : ${BATS_TEST_TMPDIR}/unparsed.sh
--'
  }

  test_unparsed $'target() {\n  echo "x"'
  test_unparsed $'target() { cat <<EOF; }\nx'
  test_unparsed $'target() { echo "x"; } \\'
  test_unparsed 'target() { echo "x"; } word'

  run script_load_functions "${BATS_TEST_TMPDIR}/unparsed.sh" echo
  assert_failure
  assert_output_contains "Function is not defined in the file"

  # The body is missing.
  printf '%s\n' 'target()' >"${BATS_TEST_TMPDIR}/unparsed.sh"
  run script_load_functions "${BATS_TEST_TMPDIR}/unparsed.sh" target
  assert_failure
  assert_output_contains "Function is not defined in the file"
}

@test "script_load_functions reads parentheses continued on the next line" {
  create_script <<'SCRIPT'
function target (\
  ) { echo "loaded"; }
(touch "${BATS_TEST_TMPDIR}/ran")
function spaced ( \
  \
) # comment
{
  echo "spaced"
}
(touch "${BATS_TEST_TMPDIR}/ran")
function subshell ( \
  echo "subshell" )
SCRIPT

  script_load_functions "${script}" target spaced subshell

  assert_equal "loaded" "$(target)"
  assert_equal "spaced" "$(spaced)"
  assert_equal "subshell" "$(subshell)"
  assert_file_not_exists "${BATS_TEST_TMPDIR}/ran"
}

@test "script_load_functions runs nothing after a here-document in a substitution" {
  create_script <<'SCRIPT'
target() { value="$(cat <<TEXT)"; }
text
TEXT
touch "${BATS_TEST_TMPDIR}/ran"
if true; then
  :
fi
SCRIPT

  # Bash versions differ in whether they accept the here-document.
  script_load_functions "${script}" target >/dev/null 2>&1 || true

  assert_file_not_exists "${BATS_TEST_TMPDIR}/ran"
}

@test "A loaded function does not replace the builtins that parse a script" {
  create_script <<'SCRIPT'
set() { echo "loaded set"; }
eval() { echo "loaded eval"; }
unset() { echo "loaded unset"; }
touch "${BATS_TEST_TMPDIR}/ran"
target() { echo "target"; }
SCRIPT

  # The subshell keeps the functions out of the test.
  (
    script_load_functions "${script}" set
    script_load_functions "${script}" target
    [ "$(target)" = "target" ] || exit 1
    [ "$(set)" = "loaded set" ] || exit 1
    script_list_commands "${script}" >"${BATS_TEST_TMPDIR}/commands"

    script_load_functions "${script}" unset
    script_list_commands "${script}" >"${BATS_TEST_TMPDIR}/commands"

    script_load_functions "${script}" eval
    script_list_commands "${script}" >"${BATS_TEST_TMPDIR}/commands"
  )

  assert_file_contains "${BATS_TEST_TMPDIR}/commands" "touch"
  assert_file_not_exists "${BATS_TEST_TMPDIR}/ran"
}

# The function under test reads the variables through dynamic scoping.
# shellcheck disable=SC2034
@test "_script_read_definition rejects code that stops parsing" {
  local -a lines=('target() { cat <<TEXT; }' 'text' 'TEXT')
  local index=0
  local closer='}'
  local definition=""

  # The first line opens a here-document, and the code is rejected after it.
  # shellcheck disable=SC2329
  _script_parse() {
    case "${1}" in *$'\n'*) return 1 ;; esac
    return 2
  }

  local status=0
  _script_read_definition 0 || status="$?"

  assert_equal 1 "${status}"
  assert_equal "" "${definition}"
}

@test "script_load_functions parses with the shell options of the test" {
  create_script <<'SCRIPT'
shopt -s extglob
target() {
  case "${1}" in
    !(a|b)) echo "other" ;;
  esac
}
SCRIPT

  run script_load_functions "${script}" target
  assert_failure
  assert_output_contains "Function definition cannot be parsed"

  shopt -s extglob
  script_load_functions "${script}" target
  assert_equal "other" "$(target "c")"
}

@test "script_load_functions with invalid arguments" {
  run script_load_functions
  assert_failure
  assert_output_contains "A script file and at least one function name are required."

  create_script </dev/null

  run script_load_functions "${script}"
  assert_failure
  assert_output_contains "A script file and at least one function name are required."

  run script_load_functions "${script}" target
  assert_failure
  assert_output_contains "Function is not defined in the file"

  run script_load_functions "${BATS_TEST_TMPDIR}/absent.sh" target
  assert_failure
  assert_output_contains '-- File does not exist --
file : ${BATS_TEST_TMPDIR}/absent.sh
--'

  run script_load_functions "${BATS_TEST_TMPDIR}" target
  assert_failure
  assert_output_contains "File does not exist"

  declare -a names=("" "two names" 'a;b' '$(id)' "-flag" $'two\nlines')
  local name
  for name in "${names[@]}"; do
    run script_load_functions "${script}" "${name}"
    assert_failure
    assert_output_contains "is not supported."
  done
}

@test "script_load_functions with an unreadable file" {
  skip_without_modes

  create_script <<<'target() { echo "x"; }'
  chmod 000 "${script}"

  run script_load_functions "${script}" target
  assert_failure
  assert_output_contains "File is not readable"
}

@test "script_load_functions does not replace a read-only function" {
  create_script <<'SCRIPT'
first() { echo "first"; }
locked() { echo "script"; }
SCRIPT

  # A subshell keeps the read-only function out of the BATS teardown.
  load_locked() {
    # shellcheck disable=SC2329 # Defined to be read-only, not to be called.
    locked() { echo "test"; }
    readonly -f locked
    script_load_functions "${script}" first locked || true
    declare -F first || echo "first is not loaded"
  }

  run load_locked
  assert_output_contains "Function 'locked' cannot be loaded: a read-only function has that name."
  assert_output_contains "first is not loaded"
}

@test "script_load_functions works with tracing to STDERR" {
  create_script <<<'target() { echo "x"; }'

  local setting
  for setting in 'unset BASH_XTRACEFD' 'BASH_XTRACEFD=2'; do
    run bash -c 'source "${1}"; '"${setting}"'; set -x; script_load_functions "${2}" target; target' _ "${BATS_TEST_DIRNAME}/../load.bash" "${script}"
    assert_success
    assert_output_matches "x$"
  done
}

@test "script_load_functions keeps each conditional on 1 trace line" {
  local trace="${BATS_TEST_TMPDIR}/trace.log"

  create_script <<'SCRIPT'
target() {
  cat <<EOF
}
EOF
} >&2
SCRIPT

  trace_run "${trace}" script_load_functions "${script}" target

  assert_trace_single_line "${trace}" '+ script_load_functions'
}

##
# Asserts the commands listed for a script passed as text.
#
# Arguments:
#   1. code: Text of the script.
#   2. expected: Names of the commands, separated by blanks.
##
assert_commands() {
  local file="${BATS_TEST_TMPDIR}/commands.sh"
  local commands
  printf '%s\n' "${1}" >"${file}"

  commands="$(script_list_commands "${file}")" || return 1
  commands="${commands:+${commands//$'\n'/ } }"

  assert_equal "${2}" "${commands}"
}

@test "script_list_commands" {
  create_script <<'SCRIPT'
#!/usr/bin/env bash
# Deploys the site; rsync is not used.
# bats-helpers commands: jq
set -eu
notify() {
  curl --data "$(render "${1}")" "https://example.com"
}
if ! git diff --quiet; then
  echo "tar is not run" | tee log
fi
cat <<EOF
gzip $(date) text
EOF
notify "done"
git push
SCRIPT

  run script_list_commands "${script}"
  assert_success
  assert_output 'jq
curl
render
git
tee
cat
date'
}

@test "script_list_commands finds commands in every position" {
  assert_commands 'a x; b & c && d || e | f |& g' 'a b c d e f g '
  assert_commands '! a; (b); { c; }; ( (d) ); time e; time -p f' 'a b c d e f '
  assert_commands 'if a; then b; elif c; then d; else e; fi' 'a b c d e '
  assert_commands $'while a\ndo b; done; until c; do d; done | e' 'a b c d e '
  assert_commands $'for x in no $(a); do b; done\nfor x do c; done; for x\nin no; do d; done' 'a b c d '
  assert_commands 'for ((i = $(a); i < 2; i++)); do b; done; select x in no; do c; done' 'a b c '
  assert_commands 'coproc a; coproc NAME { b; }; coproc NAME (c)' 'a b c '
  assert_commands $'a \\\n  no; b\\\nc' 'a bc '
  assert_commands 'x=1 y+=2 z[i + 1]=3 a no; x=1; x=$(b) y=`c`' 'a b c '
  assert_commands '"x=1" no; x="1 2" a; y\=1 no; z[1]="1" b' 'x=1 a y=1 b '
  assert_commands 'x=(no $(a) "$(b)") c; declare -a y=(no <(d))' 'a b c d '
  assert_commands $'x=(\n  no # don\'t\n  $(a)\n)' 'a '
}

@test "script_list_commands reads case branches" {
  assert_commands $'case "$(a)" in\n  # don\'t\n  no | no) b ;;\n  (no) c ;&\n  "no") d ;;&\n  *) e\nesac | f' 'a b c d e f '
  assert_commands 'x=$(case y in y) a ;; esac); b' 'a b '
  assert_commands $'case x\nin y) case z in *) a ;; esac ;; esac; b' 'a b '
  assert_commands $'shopt -s extglob\ncase x in @(no|no)) a ;; !(no)) b ;; esac' 'a b '
}

@test "script_list_commands reads substitutions" {
  assert_commands 'echo "$(a "$(b)")" `c \`d\`` "`e \"f\" \x`" `g "\"" \"`' 'a b c d e g '
  assert_commands $'echo `a\nb`; diff <(c) >(d) 2> >(e)' 'a b diff c d e '
  assert_commands 'echo "${x:-$(a)}" ${y#`b`} "${z//"$(c)"/$'"'\\''"'}" "${w:-'"'}'"'}" "\$(no)"' 'a b c '
  assert_commands 'echo $((1 + $(a))) $(( (2) )); ((x = $(b))); let y=1' 'a b '
  assert_commands 'echo $((a); b); ((c); d)' 'a b c d '
  assert_commands '[[ $x =~ ^(no|#no)$ && -n $(a) || "]]" < <(b) ]] && c' 'a b c '
  assert_commands $'[[ x == @(no|no) &&\n  y ]]; a' 'a '
}

@test "script_list_commands reads single quotes in a quoted expansion" {
  # Bash runs a substitution in the default value, but not in a pattern.
  assert_commands 'echo "${x:-'"'"'$(a)`b`'"'"'}" "${x+'"'"'}$(c)'"'"'}"; d' 'a b c d '
  assert_commands 'echo "${x:-${y:='"'"'$(a)'"'"'}}"; b' 'a b '
  assert_commands 'echo "${x#'"'"'$(no)}'"'"'}" "${x/'"'"'$(no)'"'"'/x}" ${x:-'"'"'$(no)}'"'"'}; a' 'a '
  assert_commands $'cat <<A\n${x:-\'$(a)\'} ${x:-it\'s} $(b)\nA\nc' 'cat a b c '
}

@test "script_list_commands ignores text" {
  assert_commands $'# no; no\na # no | no\na#b; echo c#no' 'a a#b '
  assert_commands $'echo "no; no\nno" \'no; no\nno\' $\'no\\\'; no\n\' $"no; no" no\\;no "\\"; no" "$\'" "x\\\ny"; a' 'a '
  assert_commands $'a <<A <<\'B\' | b\nno $(c) `d` "it\'s\nA\nno $(no)\nB\ne' 'a b c d e '
  assert_commands $'cat <<-A\n\tno; no\n\tA\na' 'cat a '
  assert_commands $'cat <<"A B"\nno $(no)\nA B\na <<<"no"' 'cat a '
  assert_commands $'cat <<A\nA\na' 'cat a '
  assert_commands $'cat <<A\nno $(a)' 'cat a '
  assert_commands $'x=$(cat <<A\n)no\nA\n); a' 'cat a '
}

@test "script_list_commands finds the end of a here-document" {
  # A here-document starts after a substitution that opens on its line.
  assert_commands $'a <<A "$(\n  b\n)" <(\nc\n)\nno\nA\nd' 'a b c d '
  assert_commands $'a <<A; (\nno\nA\nb)' 'a b '

  # The delimiter is not expanded.
  assert_commands $'a <<"${X}"\nno\n${X}\nb' 'a b '
  assert_commands $'a <<$X-1\nno $(b)\n$X-1\nc' 'a b c '
  assert_commands $'a <<\\A\\ B\nno $(no)\nA B\nb' 'a b '
  assert_commands $'a <<$\'A\' <<$"B"\nno $(no)\nA\nno $(no)\nB\nb' 'a b '
  assert_commands $'a <<\\\nA\nno\nA\nb' 'a b '

  # Quotes and escape sequences are removed.
  assert_commands $'a <<$\'E\\x4fF\'\nno $(no)\nEOF\nb' 'a b '
  assert_commands $'a <<$\'E\\\'F\'\nno\nE\'F\nb' 'a b '
  assert_commands $'a <<"A\\\\B\\q\\"\\$"\nno\nA\\B\\q"$\nb' 'a b '

  # Continued lines are joined first, unless the delimiter is quoted.
  assert_commands $'a <<A\nB\\\nA\n\\\nA\nb' 'a b '
  assert_commands $'a <<A\nB\\\\\nA\nb' 'a b '
  assert_commands $'a <<"A"\nB\\\nA\nb' 'a b '
  assert_commands $'a <<-A\n\tB\\\n\tA\n\tA\nb' 'a b '
}

@test "script_list_commands reads redirections" {
  assert_commands '>no a 2>&1 &>no &>>no >>no >|no <no <>no >&2 <&-; 2>no b; {fd}>no c; <<<no d' 'a b c d '
  assert_commands '{ a; } >no 2>&1 | b' 'a b '
  assert_commands '"2">no no; "{fd}">no no; \3>no no' '2 {fd} 3 '
}

@test "script_list_commands leaves out builtins and functions of the script" {
  assert_commands 'echo x; [ -n x ]; test x; printf x; cd x; eval no; . no; source no' ''
  assert_commands $'a; b; c\na() { d; }\nfunction b { e; }\nfunction c() (f)\ng ( )\n{ h; }' 'd e f h '
}

@test "script_list_commands reads the command after 'command' and 'exec'" {
  assert_commands 'git() { command git "$@"; }; git x' 'git '
  assert_commands 'command -p a no; command -v no; command -V no; command echo no; command $x no' 'a '
  assert_commands 'command -- -a no; command -p -- b no; exec -- -c no; command -- echo no; exec -- echo' '-a b -c echo '
  assert_commands 'exec a no; exec -a no b; exec -cl echo; exec 3>no; exec' 'a b echo '
}

@test "script_list_commands lists a name as the script spells it" {
  assert_commands './a.sh; /usr/bin/b; ~/c; "d"; e'"'f'"'; \g; "h i"' './a.sh /usr/bin/b ~/c d ef g h i '
  assert_commands "'./a\$b'; ./c\\\$d; \"./e\\f\\\\g\\\$h\"; \$'\\x69'; \$'no\\t'; \$'no\\cx'; \$\"j\"" './a$b ./c$d ./e\f\g$h i j '
  assert_commands './a$; "./b$"; ./c$/d; "./e$ f"; $$ no; $? no; "$" no; ./no$1' './a$ ./b$ ./c$/d ./e$ f $ '
  assert_commands '$x no; "${x}/no" y; $(a) no; `b`; "" no; ./*.sh; {no,no}' 'a b '
}

@test "script_list_commands ignores the case setting of the shell" {
  shopt -s nocasematch
  assert_commands $'Function foo\nTime bar\nIF baz\nExec qux\nnotify one\nNotify two' 'Function Time IF Exec notify Notify '
  assert_commands $'a() { b; }\nA; Echo x; echo x' 'b A Echo '
  shopt -u nocasematch
}

@test "script_list_commands includes the commands declared in a comment" {
  assert_commands $'# bats-helpers commands: a, b,c\n#bats-helpers commands: echo a\nd # bats-helpers commands: e' 'a b c echo d e '
  assert_commands $'# bats-helpers commands:\n# commands: no\necho "# bats-helpers commands: no"' ''
  assert_commands $'case x in\n  # bats-helpers commands: a\n  x) ;;\nesac' 'a '
}

@test "script_list_commands does not run the script" {
  create_script <<'SCRIPT'
touch "${BATS_TEST_TMPDIR}/ran"
x="$(touch "${BATS_TEST_TMPDIR}/ran")"
set +n
touch "${BATS_TEST_TMPDIR}/ran"
exit 1
SCRIPT

  run script_list_commands "${script}"
  assert_success
  assert_output "touch"
  assert_file_not_exists "${BATS_TEST_TMPDIR}/ran"

  # The reader needs no external command, so it works in the sandbox.
  mock_sandbox_enable
  run script_list_commands "${script}"
  mock_sandbox_disable
  assert_success
  assert_output "touch"
}

@test "script_list_commands leaves no variables behind" {
  create_script <<<'a "$(b)" $((1)) `c` <<<"x"'

  assert_function_not_leaks script_list_commands "${script}"
}

@test "script_list_commands with invalid arguments" {
  run script_list_commands
  assert_failure
  assert_output_contains "A script file is required."

  create_script </dev/null

  run script_list_commands "${script}" "${script}"
  assert_failure
  assert_output_contains "A script file is required."

  run script_list_commands "${script}"
  assert_success
  assert_output ""

  run script_list_commands "${BATS_TEST_TMPDIR}/absent.sh"
  assert_failure
  assert_output_contains '-- File does not exist --
file : ${BATS_TEST_TMPDIR}/absent.sh
--'
}

@test "script_list_commands reports a script that cannot be parsed" {
  declare -a scripts=('a; if b' 'a "b' 'a $(b' 'a )' 'a ;; b' 'case x in y) a' 'a() b; }')
  local code
  for code in "${scripts[@]}"; do
    printf '%s\n' "${code}" >"${BATS_TEST_TMPDIR}/unparsed.sh"

    run script_list_commands "${BATS_TEST_TMPDIR}/unparsed.sh"
    assert_failure
    assert_output_contains '-- Script cannot be parsed --
file : ${BATS_TEST_TMPDIR}/unparsed.sh
--'
  done
}

@test "script_list_commands with an unreadable file" {
  skip_without_modes

  create_script <<<'a'
  chmod 000 "${script}"

  run script_list_commands "${script}"
  assert_failure
  assert_output_contains "File is not readable"
}

@test "script_list_commands keeps each conditional on 1 trace line" {
  local trace="${BATS_TEST_TMPDIR}/trace.log"

  create_script <<'SCRIPT'
a "b
c" 'd
e' <<EOF
f $(g)
EOF
SCRIPT

  trace_run "${trace}" script_list_commands "${script}"

  assert_trace_single_line "${trace}" '+ script_list_commands'
}
