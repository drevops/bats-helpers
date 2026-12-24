#!/usr/bin/env bash
# Temporary: prints where a carriage return is lost on Windows.
dir=".artifacts/tmp/debug"
mkdir -p "${dir}/__snapshots__/x.bats"
snap="${dir}/__snapshots__/x.bats/test_foo.snap"
printf 'took %%d\nsize %%d\r\n' >"${snap}"
echo "bash ${BASH_VERSION}"
od -c "${snap}"

show() { printf '%-28s %q\n' "$1" "$2"; }
printf -v value 'took 1\nsize 2\r\n'
show "printf -v" "${value}"
literal=$'took 1\nsize 2\r\n'
show "literal" "${literal}"
show "pattern substitution" "${value//zzz/y}"
IFS= read -r -d '' contents <"${snap}" || true
show "read from file" "${contents}"

mapfile -t a <<<"${value}"
show "mapfile here-string value" "$(declare -p a)"
mapfile -t b <<<"${contents}"
show "mapfile here-string file" "$(declare -p b)"
mapfile -t c < <(printf '%s\n' "${value}")
show "mapfile pipe value" "$(declare -p c)"
IFS= read -r -d '' d < <(printf '%s\n' "${value}") || true
show "read pipe value" "${d}"
show "command substitution" "$(printf '%s\n' "${value}")"
show "comsub with marker" "$(printf '%sx' "${value}")"
e=("${a[@]//'%'/%%}")
show "array substitution" "$(declare -p e)"

line=$'size 2\r'
case "${line}" in *$'\r') echo "case matches CR" ;; *) echo "case misses CR" ;; esac
regex='^size [0-9]+'$'\r''$'
if [[ ${line} =~ ${regex} ]]; then echo "regex matches CR"; else echo "regex misses CR"; fi

# The real code path.
. ./load.bash
export BATS_TEST_DIRNAME="${dir}" BATS_TEST_FILENAME="/q/x.bats" BATS_TEST_NAME="test_foo" BATS_TEST_TMPDIR="${dir}"
eval "original$(declare -f _snapshot_align)"
_snapshot_align() {
  declare -p value snapshot_lines snapshot_regexes actual_lines
  local result=0
  original_snapshot_align || result=$?
  declare -p merged_lines
  return "${result}"
}
assert_string_equals_snapshot "${value}"
echo "status $?"
