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
