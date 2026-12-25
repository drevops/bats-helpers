#!/usr/bin/env bats
#
# Tests for fixture helpers.
#
# shellcheck disable=SC2030,SC2031,SC2016

load _test_helper

@test "fixture_export_codebase when disabled" {
  build_dir="${BATS_TEST_TMPDIR//\/\//\/}/build-$(date +%s)"
  fixture_prepare_dir "${build_dir}"
  fixture_export_codebase "${build_dir}"
  assert_file_not_exists "${build_dir}/README.md"
}

@test "fixture_export_codebase when enabled" {
  export BATS_HELPERS_FIXTURE_EXPORT_CODEBASE_ENABLED=1

  build_dir="${BATS_TEST_TMPDIR//\/\//\/}/build-$(date +%s)"
  fixture_prepare_dir "${build_dir}"
  fixture_export_codebase "${build_dir}"
  assert_file_exists "${build_dir}/README.md"
}

@test "fixture_export_codebase with a missing destination directory" {
  export BATS_HELPERS_FIXTURE_EXPORT_CODEBASE_ENABLED=1

  build_dir="${BATS_TEST_TMPDIR//\/\//\/}/non-existing"

  run fixture_export_codebase "${build_dir}"
  assert_failure
  # 'flunk' rewrites the temporary directory path to a literal placeholder.
  assert_output_contains '-- Directory does not exist --
directory : ${BATS_TEST_TMPDIR}/non-existing
--'
}

@test "fixture_export_codebase with a missing destination directory and the caller recovers" {
  export BATS_HELPERS_FIXTURE_EXPORT_CODEBASE_ENABLED=1

  build_dir="${BATS_TEST_TMPDIR//\/\//\/}/non-existing"

  recovered=0
  fixture_export_codebase "${build_dir}" 2>/dev/null || recovered=1

  assert_equal 1 "${recovered}"
}

@test "fixture_export_codebase when the export fails" {
  export BATS_HELPERS_FIXTURE_EXPORT_CODEBASE_ENABLED=1

  build_dir="${BATS_TEST_TMPDIR//\/\//\/}/build-$(date +%s)"
  fixture_prepare_dir "${build_dir}"

  # A repository without commits has no HEAD, so 'git archive' fails.
  src_dir="${BATS_TEST_TMPDIR//\/\//\/}/src-no-commits"
  fixture_prepare_dir "${src_dir}"
  git -C "${src_dir}" init --quiet

  run fixture_export_codebase "${build_dir}" "${src_dir}"
  assert_failure
  assert_output_contains "Unable to export codebase"
}

@test "fixture_export_codebase when the export fails and the caller recovers" {
  export BATS_HELPERS_FIXTURE_EXPORT_CODEBASE_ENABLED=1

  build_dir="${BATS_TEST_TMPDIR//\/\//\/}/build-$(date +%s)"
  fixture_prepare_dir "${build_dir}"

  src_dir="${BATS_TEST_TMPDIR//\/\//\/}/src-no-commits"
  fixture_prepare_dir "${src_dir}"
  git -C "${src_dir}" init --quiet

  recovered=0
  fixture_export_codebase "${build_dir}" "${src_dir}" 2>/dev/null || recovered=1

  assert_equal 1 "${recovered}"
}

@test "fixture_export_codebase when the source is not a git repository" {
  export BATS_HELPERS_FIXTURE_EXPORT_CODEBASE_ENABLED=1

  build_dir="${BATS_TEST_TMPDIR//\/\//\/}/build-$(date +%s)"
  fixture_prepare_dir "${build_dir}"

  src_dir="${BATS_TEST_TMPDIR//\/\//\/}/src-not-a-repo"
  fixture_prepare_dir "${src_dir}"

  run fixture_export_codebase "${build_dir}" "${src_dir}"
  assert_failure
  # 'flunk' rewrites the temporary directory path to a literal placeholder.
  assert_output_contains '-- Directory is not a git repository --
directory : ${BATS_TEST_TMPDIR}/src-not-a-repo
--'
}

@test "fixture_export_codebase when the source is not a git repository and the caller recovers" {
  export BATS_HELPERS_FIXTURE_EXPORT_CODEBASE_ENABLED=1

  build_dir="${BATS_TEST_TMPDIR//\/\//\/}/build-$(date +%s)"
  fixture_prepare_dir "${build_dir}"

  src_dir="${BATS_TEST_TMPDIR//\/\//\/}/src-not-a-repo"
  fixture_prepare_dir "${src_dir}"

  recovered=0
  fixture_export_codebase "${build_dir}" "${src_dir}" 2>/dev/null || recovered=1

  assert_equal 1 "${recovered}"
}

@test "fixture_prepare_dir keeps the target of a symlink" {
  local target="${BATS_TEST_TMPDIR}/target"
  mkdir "${target}"
  touch "${target}/file"
  ln -s "${target}" "${BATS_TEST_TMPDIR}/link"

  fixture_prepare_dir "${BATS_TEST_TMPDIR}/link//"

  assert_file_exists "${target}/file"
  assert_symlink_not_exists "${BATS_TEST_TMPDIR}/link"
  assert_dir_empty "${BATS_TEST_TMPDIR}/link"
}

@test "fixture_create_dir" {
  dir="${BATS_TEST_TMPDIR}/tree"

  fixture_create_dir "${dir}" <<'FIXTURE'
Everything before the first marker annotates the fixture and is discarded.

-- README.md --
# Project
-- src/app.sh --
#!/usr/bin/env bash
echo "one"
-- config/nested/.env --
FOO=bar
FIXTURE

  assert_file_contains "${dir}/README.md" "# Project"
  assert_file_contains "${dir}/src/app.sh" 'echo "one"'
  assert_file_contains "${dir}/config/nested/.env" "FOO=bar"
  assert_file_not_contains "${dir}/README.md" "annotates"
}

@test "fixture_create_dir preserves the content verbatim" {
  dir="${BATS_TEST_TMPDIR}/tree"

  fixture_create_dir "${dir}" <<'FIXTURE'
-- src/app.sh --
#!/usr/bin/env bash
# A hash, a $dollar and a `backtick`.
echo "value is ${UNEXPANDED}"
printf '%s\n' 'single'"double"
FIXTURE

  run cat "${dir}/src/app.sh"
  assert_success
  assert_output <<'EXPECTED'
#!/usr/bin/env bash
# A hash, a $dollar and a `backtick`.
echo "value is ${UNEXPANDED}"
printf '%s\n' 'single'"double"
EXPECTED
}

@test "fixture_create_dir with an empty entry" {
  dir="${BATS_TEST_TMPDIR}/tree"

  fixture_create_dir "${dir}" <<'FIXTURE'
-- empty.txt --
-- other.txt --
content
FIXTURE

  assert_file_exists "${dir}/empty.txt"

  run cat "${dir}/empty.txt"
  assert_success
  assert_output ""

  assert_file_contains "${dir}/other.txt" "content"
}

@test "fixture_create_dir trims the marker name" {
  dir="${BATS_TEST_TMPDIR}/tree"

  fixture_create_dir "${dir}" <<'FIXTURE'
--   src/app.sh   --
one
FIXTURE

  assert_file_contains "${dir}/src/app.sh" "one"
}

@test "fixture_create_dir with an escaped marker line" {
  dir="${BATS_TEST_TMPDIR}/tree"

  fixture_create_dir "${dir}" <<'FIXTURE'
-- doc.md --
An archive looks like this:
\-- README.md --
# Project
\\-- nested --
\keep the backslash
FIXTURE

  run cat "${dir}/doc.md"
  assert_success
  assert_output <<'EXPECTED'
An archive looks like this:
-- README.md --
# Project
\-- nested --
\keep the backslash
EXPECTED
}

@test "fixture_create_dir without a trailing newline" {
  dir="${BATS_TEST_TMPDIR}/tree"

  fixture_create_dir "${dir}" < <(printf -- '-- file.txt --\nlast line')

  run cat "${dir}/file.txt"
  assert_success
  assert_output "last line"
}

@test "fixture_create_dir with an empty archive" {
  dir="${BATS_TEST_TMPDIR}/tree"

  fixture_create_dir "${dir}" </dev/null

  assert_dir_exists "${dir}"
  assert_dir_empty "${dir}"
}

@test "fixture_create_dir keeps the files it does not name" {
  dir="${BATS_TEST_TMPDIR}/tree"
  file_mktouch "${dir}/keep.txt"

  fixture_create_dir "${dir}" <<'FIXTURE'
-- add.txt --
added
FIXTURE

  assert_file_exists "${dir}/keep.txt"
  assert_file_contains "${dir}/add.txt" "added"
}

@test "fixture_create_dir with an absolute path" {
  run fixture_create_dir "${BATS_TEST_TMPDIR}/tree" <<'FIXTURE'
-- /etc/passwd --
x
FIXTURE
  assert_failure
  assert_output_contains "Fixture path '/etc/passwd' is absolute"

  # The archive is read before anything is created.
  assert_dir_not_exists "${BATS_TEST_TMPDIR}/tree"
}

@test "fixture_create_dir with a parent directory reference" {
  run fixture_create_dir "${BATS_TEST_TMPDIR}/tree" <<'FIXTURE'
-- ../escape.txt --
x
FIXTURE
  assert_failure
  assert_output_contains "escapes the fixture directory"
}

@test "fixture_create_dir with a current directory reference" {
  run fixture_create_dir "${BATS_TEST_TMPDIR}/tree" <<'FIXTURE'
-- ./file.txt --
x
FIXTURE
  assert_failure
  assert_output_contains "contains a '.' component"
}

@test "fixture_create_dir with an empty path component" {
  run fixture_create_dir "${BATS_TEST_TMPDIR}/tree" <<'FIXTURE'
-- src//app.sh --
x
FIXTURE
  assert_failure
  assert_output_contains "contains an empty component"
}

@test "fixture_create_dir with a symlinked parent" {
  dir="${BATS_TEST_TMPDIR}/tree"
  mkdir -p "${dir}"
  mkdir -p "${BATS_TEST_TMPDIR}/outside"
  ln -s "${BATS_TEST_TMPDIR}/outside" "${dir}/src"

  run fixture_create_dir "${dir}" <<'FIXTURE'
-- src/app.sh --
x
FIXTURE
  assert_failure
  assert_output_contains "leads through the symlink"

  assert_file_not_exists "${BATS_TEST_TMPDIR}/outside/app.sh"
}

@test "fixture_create_dir with a symlinked file" {
  dir="${BATS_TEST_TMPDIR}/tree"
  mkdir -p "${dir}"
  echo "outside" >"${BATS_TEST_TMPDIR}/outside.txt"
  ln -s "${BATS_TEST_TMPDIR}/outside.txt" "${dir}/app.sh"

  run fixture_create_dir "${dir}" <<'FIXTURE'
-- app.sh --
x
FIXTURE
  assert_failure
  assert_output_contains "leads through the symlink"

  assert_file_contains "${BATS_TEST_TMPDIR}/outside.txt" "outside"
}

@test "fixture_create_dir with a directory path" {
  run fixture_create_dir "${BATS_TEST_TMPDIR}/tree" <<'FIXTURE'
-- src/ --
x
FIXTURE
  assert_failure
  assert_output_contains "names a directory"
}

@test "fixture_create_dir with an unnamed marker" {
  run fixture_create_dir "${BATS_TEST_TMPDIR}/tree" <<'FIXTURE'
--  --
x
FIXTURE
  assert_failure
  assert_output_contains "does not name a file"
}

@test "fixture_create_dir with a duplicate path" {
  run fixture_create_dir "${BATS_TEST_TMPDIR}/tree" <<'FIXTURE'
-- file.txt --
one
-- file.txt --
two
FIXTURE
  assert_failure
  assert_output_contains "is declared more than once"
}

@test "fixture_create_dir with a path that is a directory" {
  run fixture_create_dir "${BATS_TEST_TMPDIR}/tree" <<'FIXTURE'
-- src/app.sh --
one
-- src --
two
FIXTURE
  assert_failure
  assert_output_contains "Fixture path 'src' exists as a directory"
}

@test "fixture_create_dir with a path below a file" {
  run fixture_create_dir "${BATS_TEST_TMPDIR}/tree" <<'FIXTURE'
-- src --
one
-- src/app.sh --
two
FIXTURE
  assert_failure
  assert_output_contains "Unable to create fixture file 'src/app.sh'"
}

@test "fixture_create_dir with an unusable directory" {
  file_mktouch "${BATS_TEST_TMPDIR}/file"

  run fixture_create_dir "${BATS_TEST_TMPDIR}/file/tree" <<'FIXTURE'
-- a.txt --
x
FIXTURE
  assert_failure
  assert_output_contains "Unable to create fixture directory"
}

@test "fixture_dump_dir" {
  dir="${BATS_TEST_TMPDIR}/tree"

  fixture_create_dir "${dir}" <<'FIXTURE'
-- src/app.sh --
echo "one"
-- .hidden --
hidden
-- README.md --
# Project
FIXTURE

  run fixture_dump_dir "${dir}"
  assert_success
  assert_output <<'EXPECTED'
-- .hidden --
hidden
-- README.md --
# Project
-- src/app.sh --
echo "one"
EXPECTED
}

@test "fixture_dump_dir escapes a marker line" {
  dir="${BATS_TEST_TMPDIR}/tree"

  fixture_create_dir "${dir}" <<'FIXTURE'
-- doc.md --
An archive looks like this:
\-- README.md --
# Project
\\-- nested --
\keep the backslash
FIXTURE

  run fixture_dump_dir "${dir}"
  assert_success
  assert_output <<'EXPECTED'
-- doc.md --
An archive looks like this:
\-- README.md --
# Project
\\-- nested --
\keep the backslash
EXPECTED
}

@test "fixture_dump_dir adds a trailing newline" {
  dir="${BATS_TEST_TMPDIR}/tree"
  mkdir -p "${dir}"
  printf 'no newline' >"${dir}/file.txt"

  run fixture_dump_dir "${dir}"
  assert_success
  assert_output <<'EXPECTED'
-- file.txt --
no newline
EXPECTED
}

@test "fixture_dump_dir with an empty directory" {
  dir="${BATS_TEST_TMPDIR}/tree"
  mkdir -p "${dir}"

  run fixture_dump_dir "${dir}"
  assert_success
  assert_output ""
}

@test "fixture_dump_dir with a missing directory" {
  run fixture_dump_dir "${BATS_TEST_TMPDIR}/missing"
  assert_failure
  assert_output_contains "does not exist"
}

@test "fixture_dump_dir with a binary file" {
  dir="${BATS_TEST_TMPDIR}/tree"
  mkdir -p "${dir}"
  printf 'a\000b\n' >"${dir}/binary.bin"

  run fixture_dump_dir "${dir}"
  assert_failure
  assert_output_contains "Fixture file 'binary.bin' is not a text file"
}

@test "fixture_dump_dir with a newline in a file name" {
  dir="${BATS_TEST_TMPDIR}/tree"
  mkdir -p "${dir}"
  touch "${dir}/$(printf 'one\ntwo')"

  run fixture_dump_dir "${dir}"
  assert_failure
  assert_output_contains "contains a newline"
}

@test "fixture_dump_dir keeps each conditional on 1 trace line" {
  local trace="${BATS_TEST_TMPDIR}/trace.log"
  dir="${BATS_TEST_TMPDIR}/tree"
  mkdir -p "${dir}"
  printf 'first\nsecond\n' >"${dir}/file.txt"

  trace_run "${trace}" fixture_dump_dir "${dir}"

  assert_trace_single_line "${trace}" '+ fixture_dump_dir '
}

@test "_fixture_list_files with a directory it cannot walk" {
  run _fixture_list_files "${BATS_TEST_TMPDIR}/missing"
  assert_failure
  assert_output_contains "Unable to list the files"
}

@test "fixture_assert_dir" {
  dir="${BATS_TEST_TMPDIR}/tree"

  fixture_create_dir "${dir}" <<'FIXTURE'
-- README.md --
# Project
-- src/app.sh --
echo "one"
FIXTURE

  fixture_assert_dir "${dir}" <<'FIXTURE'
-- README.md --
# Project
-- src/app.sh --
echo "one"
FIXTURE

  run fixture_assert_dir "${dir}" <<'FIXTURE'
-- README.md --
# Project
-- src/app.sh --
echo "two"
FIXTURE
  assert_failure
  assert_output_contains '-- Directory does not match the expected fixture --
directory (1 line):
${BATS_TEST_TMPDIR}/tree
summary (1 line):
differs: src/app.sh
difference (5 lines):
--- expected src/app.sh
+++ actual src/app.sh
@@ -1 +1 @@
-echo "two"
+echo "one"
--'
}

@test "fixture_assert_dir with a missing file" {
  dir="${BATS_TEST_TMPDIR}/tree"

  fixture_create_dir "${dir}" <<'FIXTURE'
-- README.md --
# Project
FIXTURE

  run fixture_assert_dir "${dir}" <<'FIXTURE'
-- README.md --
# Project
-- src/app.sh --
echo "one"
FIXTURE
  assert_failure
  assert_output_contains '-- Directory does not match the expected fixture --
directory : ${BATS_TEST_TMPDIR}/tree
summary   : missing: src/app.sh
--'
}

@test "fixture_assert_dir with an unexpected file" {
  dir="${BATS_TEST_TMPDIR}/tree"

  fixture_create_dir "${dir}" <<'FIXTURE'
-- README.md --
# Project
-- src/app.sh --
echo "one"
FIXTURE

  run fixture_assert_dir "${dir}" <<'FIXTURE'
-- README.md --
# Project
FIXTURE
  assert_failure
  assert_output_contains '-- Directory does not match the expected fixture --
directory : ${BATS_TEST_TMPDIR}/tree
summary   : unexpected: src/app.sh
--'
}

@test "fixture_assert_dir with a file that has no trailing newline" {
  dir="${BATS_TEST_TMPDIR}/tree"
  mkdir -p "${dir}"
  printf 'no newline' >"${dir}/file.txt"

  # The archive always names a trailing newline, so a file without one differs.
  run fixture_assert_dir "${dir}" <<'FIXTURE'
-- file.txt --
no newline
FIXTURE
  assert_failure
  assert_output_contains "differs: file.txt"
  assert_output_contains "No newline at end of file"
}

@test "fixture_assert_dir with a symlink in place of a file" {
  dir="${BATS_TEST_TMPDIR}/tree"
  mkdir -p "${dir}"
  echo "# Project" >"${BATS_TEST_TMPDIR}/outside.md"
  ln -s "${BATS_TEST_TMPDIR}/outside.md" "${dir}/README.md"

  # The content behind the symlink matches, but the directory does not hold the
  # regular file the archive names.
  run fixture_assert_dir "${dir}" <<'FIXTURE'
-- README.md --
# Project
FIXTURE
  assert_failure
  assert_output_contains '-- Directory does not match the expected fixture --
directory : ${BATS_TEST_TMPDIR}/tree
summary   : not a regular file: README.md
--'
}

@test "fixture_assert_dir with an empty archive" {
  dir="${BATS_TEST_TMPDIR}/tree"
  mkdir -p "${dir}"

  fixture_assert_dir "${dir}" </dev/null

  file_mktouch "${dir}/extra.txt"

  run fixture_assert_dir "${dir}" </dev/null
  assert_failure
  assert_output_contains "unexpected: extra.txt"
}

@test "fixture_assert_dir with an invalid archive" {
  dir="${BATS_TEST_TMPDIR}/tree"
  mkdir -p "${dir}"

  run fixture_assert_dir "${dir}" <<'FIXTURE'
-- /etc/passwd --
x
FIXTURE
  assert_failure
  assert_output_contains "is absolute"
}

@test "fixture_assert_dir with a missing directory" {
  run fixture_assert_dir "${BATS_TEST_TMPDIR}/missing" </dev/null
  assert_failure
  assert_output_contains "does not exist"
}

@test "fixture_create_repo" {
  repo="${BATS_TEST_TMPDIR}/nested/repo"

  run fixture_create_repo "${repo}"
  assert_success
  assert_output ""

  assert_git_repo "${repo}"
  assert_equal "refs/heads/main" "$(git -C "${repo}" symbolic-ref HEAD)"
  assert_equal "Test" "$(git -C "${repo}" config --local user.name)"
  assert_equal "test@example.com" "$(git -C "${repo}" config --local user.email)"
  assert_equal "false" "$(git -C "${repo}" config --local commit.gpgsign)"
  assert_equal "false" "$(git -C "${repo}" config --local tag.gpgsign)"

  # A recorded working tree path would break a copy of the repository.
  run git -C "${repo}" config --local core.worktree
  assert_failure
}

@test "fixture_create_repo with a relative directory" {
  cd "${BATS_TEST_TMPDIR}"

  fixture_create_repo "repo"
  fixture_create_commit "repo" "a.txt=one"

  assert_git_clean "${BATS_TEST_TMPDIR}/repo"
  assert_git_file_tracked "a.txt" "${BATS_TEST_TMPDIR}/repo"
}

@test "fixture_create_repo with an existing repository" {
  repo="${BATS_TEST_TMPDIR}/repo"

  fixture_create_repo "${repo}"
  sha="$(fixture_create_commit "${repo}" "a.txt=one")"
  git -C "${repo}" checkout --quiet -b feature

  fixture_create_repo "${repo}"

  assert_equal "${sha}" "$(git -C "${repo}" rev-parse HEAD)"
  assert_equal "refs/heads/feature" "$(git -C "${repo}" symbolic-ref HEAD)"
}

@test "fixture_create_repo with a missing or unusable directory" {
  run fixture_create_repo
  assert_failure
  assert_output_contains "Directory is required"

  run fixture_create_repo ""
  assert_failure
  assert_output_contains "Directory is required"

  file_mktouch "${BATS_TEST_TMPDIR}/file"
  run fixture_create_repo "${BATS_TEST_TMPDIR}/file/repo"
  assert_failure
  assert_output_contains "Unable to create fixture directory"
}

@test "fixture_create_repo when git fails" {
  repo="${BATS_TEST_TMPDIR}/repo"
  mkdir -p "${repo}"
  echo "not a repository" >"${repo}/.git"

  run fixture_create_repo "${repo}"
  assert_failure
  assert_output_contains "Unable to create a git repository"
}

@test "fixture_create_commit with pairs" {
  repo="${BATS_TEST_TMPDIR}/repo"
  fixture_create_repo "${repo}"

  run fixture_create_commit "${repo}" "README.md=# Project" "config/.env=FOO=bar" "empty.txt=" $'lines.txt=one\ntwo'
  assert_success
  assert_output "$(git -C "${repo}" rev-parse HEAD)"

  assert_equal "FOO=bar" "$(cat "${repo}/config/.env")"
  assert_equal $'# Project\n.' "$(cat "${repo}/README.md" && printf .)"
  assert_equal $'one\ntwo\n.' "$(cat "${repo}/lines.txt" && printf .)"
  assert_equal "." "$(cat "${repo}/empty.txt" && printf .)"

  assert_git_clean "${repo}"
  assert_git_file_tracked "config/.env" "${repo}"
  assert_equal "Test <test@example.com> Commit" "$(git -C "${repo}" log -1 --format='%an <%ae> %s')"
}

@test "fixture_create_commit with an archive" {
  repo="${BATS_TEST_TMPDIR}/repo"
  fixture_create_repo "${repo}"

  fixture_create_commit "${repo}" - <<'FIXTURE'
-- README.md --
# Project
-- src/app.sh --
echo "${UNEXPANDED}"
FIXTURE

  assert_git_clean "${repo}"
  assert_equal $'README.md\nsrc/app.sh' "$(git -C "${repo}" ls-files)"
  assert_equal 'echo "${UNEXPANDED}"' "$(git -C "${repo}" show HEAD:src/app.sh)"
}

@test "fixture_create_commit without files" {
  repo="${BATS_TEST_TMPDIR}/repo"
  fixture_create_repo "${repo}"

  first="$(fixture_create_commit "${repo}")"
  second="$(fixture_create_commit "${repo}" "a.txt=one" "b.txt=two")"
  third="$(fixture_create_commit "${repo}")"
  assert_equal "$(git -C "${repo}" rev-parse "${second}^{tree}")" "$(git -C "${repo}" rev-parse "${third}^{tree}")"
  assert_equal "${first}" "$(git -C "${repo}" rev-parse "${third}~2")"

  # Changes made by the test itself are committed as well.
  rm "${repo}/a.txt"
  fixture_create_commit "${repo}"
  assert_equal "b.txt" "$(git -C "${repo}" ls-tree --name-only HEAD)"
}

@test "fixture_create_commit with pinned dates" {
  export GIT_AUTHOR_DATE="2020-01-01T00:00:00Z"
  export GIT_COMMITTER_DATE="2020-01-01T00:00:00Z"

  fixture_create_repo "${BATS_TEST_TMPDIR}/one"
  fixture_create_repo "${BATS_TEST_TMPDIR}/two"

  one="$(fixture_create_commit "${BATS_TEST_TMPDIR}/one" "a.txt=one")"
  two="$(fixture_create_commit "${BATS_TEST_TMPDIR}/two" "a.txt=one")"

  assert_equal "${one}" "${two}"
  assert_equal "1577836800 1577836800" "$(git -C "${BATS_TEST_TMPDIR}/one" log -1 --format='%at %ct')"
}

@test "fixture_create_commit in a clone" {
  export GIT_CONFIG_GLOBAL=/dev/null
  export GIT_CONFIG_NOSYSTEM=1

  repo="${BATS_TEST_TMPDIR}/repo"
  fixture_create_repo "${repo}"
  fixture_create_commit "${repo}" "a.txt=one"

  git clone --quiet --bare "${repo}" "${BATS_TEST_TMPDIR}/remote.git"
  git clone --quiet "${BATS_TEST_TMPDIR}/remote.git" "${BATS_TEST_TMPDIR}/clone"

  fixture_create_repo "${BATS_TEST_TMPDIR}/clone"
  sha="$(fixture_create_commit "${BATS_TEST_TMPDIR}/clone" "b.txt=two")"
  git -C "${BATS_TEST_TMPDIR}/clone" push --quiet origin main

  assert_equal "${sha}" "$(git -C "${BATS_TEST_TMPDIR}/remote.git" rev-parse main)"
}

@test "git fixtures ignore the configuration of the machine" {
  home="${BATS_TEST_TMPDIR}/home"
  fixture_create_dir "${home}" <<'FIXTURE'
-- .gitconfig --
[user]
  name = Developer
  email = developer@example.com
[init]
  defaultBranch = trunk
  templateDir = ~/template
[commit]
  gpgsign = true
[gpg]
  program = false
[core]
  hooksPath = ~/hooks
-- hooks/pre-commit --
#!/bin/sh
exit 1
-- template/from-template --
-- .config/git/ignore --
*.txt
-- .config/git/attributes --
*.txt text
FIXTURE
  chmod +x "${home}/hooks/pre-commit"

  export HOME="${home}"
  export XDG_CONFIG_HOME="${home}/.config"
  export GIT_TEMPLATE_DIR="${home}/template"
  export GIT_AUTHOR_NAME="Developer"
  export GIT_COMMITTER_EMAIL="developer@example.com"
  unset GIT_CONFIG_GLOBAL GIT_CONFIG_NOSYSTEM

  repo="${BATS_TEST_TMPDIR}/repo"
  fixture_create_repo "${repo}"
  fixture_create_commit "${repo}" $'a.txt=one\r'

  # The 'text' attribute would strip the CR from the 5 bytes of 'one\r\n'.
  assert_equal "5" "$(git -C "${repo}" cat-file -s HEAD:a.txt)"
  assert_equal "refs/heads/main" "$(git -C "${repo}" symbolic-ref HEAD)"
  assert_equal "Test <test@example.com> Test <test@example.com>" "$(git -C "${repo}" log -1 --format='%an <%ae> %cn <%ce>')"
  assert_git_file_tracked "a.txt" "${repo}"
  assert_file_not_exists "${repo}/.git/from-template"

  # The environment of the test is left alone.
  assert_equal "Developer" "${GIT_AUTHOR_NAME}"
  assert_equal "" "${GIT_CONFIG_GLOBAL-}"
}

@test "git fixtures ignore the repository of a surrounding hook" {
  outer="${BATS_TEST_TMPDIR}/outer"
  fixture_create_repo "${outer}"
  sha="$(fixture_create_commit "${outer}" "a.txt=one")"

  export GIT_DIR="${outer}/.git"
  export GIT_WORK_TREE="${outer}"
  export GIT_INDEX_FILE="${outer}/.git/index"

  repo="${BATS_TEST_TMPDIR}/repo"
  fixture_create_repo "${repo}"
  fixture_create_commit "${repo}" "b.txt=two"

  unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE

  assert_equal "${sha}" "$(git -C "${outer}" rev-parse HEAD)"
  assert_git_clean "${outer}"
  assert_equal "b.txt" "$(git -C "${repo}" ls-files)"
}

@test "fixture_create_commit in a directory below a repository" {
  outer="${BATS_TEST_TMPDIR}/outer"
  fixture_create_repo "${outer}"
  sha="$(fixture_create_commit "${outer}" "nested/a.txt=one")"

  run fixture_create_commit "${outer}/nested" "b.txt=two"
  assert_failure
  assert_output_contains "Directory is not a git repository"

  assert_file_not_exists "${outer}/nested/b.txt"
  assert_equal "${sha}" "$(git -C "${outer}" rev-parse HEAD)"

  # The isolated git does not look for a repository in the parent directories.
  run _fixture_git "${outer}/nested" rev-parse HEAD
  assert_failure
}

@test "git fixtures do not follow a link to another repository" {
  outer="${BATS_TEST_TMPDIR}/outer"
  fixture_create_repo "${outer}"
  git -C "${outer}" config user.name "Developer"
  sha="$(fixture_create_commit "${outer}" "a.txt=one")"

  mkdir -p "${BATS_TEST_TMPDIR}/symlink" "${BATS_TEST_TMPDIR}/gitfile"
  ln -s "${outer}/.git" "${BATS_TEST_TMPDIR}/symlink/.git"
  echo "gitdir: ${outer}/.git" >"${BATS_TEST_TMPDIR}/gitfile/.git"

  run fixture_create_repo "${BATS_TEST_TMPDIR}/symlink"
  assert_failure
  assert_output_contains "is not a directory"

  run fixture_create_commit "${BATS_TEST_TMPDIR}/symlink" "b.txt=two"
  assert_failure
  assert_output_contains "is not a directory"

  run fixture_create_repo "${BATS_TEST_TMPDIR}/gitfile"
  assert_failure
  assert_output_contains "is not a directory"

  run fixture_create_commit "${BATS_TEST_TMPDIR}/gitfile" "b.txt=two"
  assert_failure
  assert_output_contains "Directory is not a git repository"
  assert_output_contains "is not a directory"

  git -C "${outer}" worktree add --quiet --detach "${BATS_TEST_TMPDIR}/worktree"
  mkdir -p "${BATS_TEST_TMPDIR}/commondir"
  cp -R "${outer}/.git/worktrees/worktree" "${BATS_TEST_TMPDIR}/commondir/.git"
  echo "${outer}/.git" >"${BATS_TEST_TMPDIR}/commondir/.git/commondir"

  run fixture_create_commit "${BATS_TEST_TMPDIR}/commondir" "b.txt=two"
  assert_failure
  assert_output_contains "shares the data of another repository"

  assert_equal "${sha}" "$(git -C "${outer}" rev-parse HEAD)"
  assert_equal "Developer" "$(git -C "${outer}" config --local user.name)"
  assert_git_clean "${outer}"
}

@test "git fixtures do not write through a symlink in the repository" {
  repo="${BATS_TEST_TMPDIR}/repo"
  fixture_create_repo "${repo}"
  sha="$(fixture_create_commit "${repo}" "a.txt=one")"

  touch "${BATS_TEST_TMPDIR}/outside"
  rm "${repo}/.git/logs/HEAD"
  ln -s "${BATS_TEST_TMPDIR}/outside" "${repo}/.git/logs/HEAD"

  run fixture_create_commit "${repo}" "b.txt=two"
  assert_failure
  assert_output_contains "contains symlinks: ./logs/HEAD"

  assert_equal "" "$(cat "${BATS_TEST_TMPDIR}/outside")"
  assert_equal "${sha}" "$(git -C "${repo}" rev-parse HEAD)"

  # A linked hook is common and never runs.
  rm "${repo}/.git/logs/HEAD"
  mkdir -p "${repo}/.git/hooks"
  ln -s "${BATS_TEST_TMPDIR}/outside" "${repo}/.git/hooks/pre-commit"
  fixture_create_commit "${repo}" "b.txt=two"

  # Git copies its sample hooks into the hooks directory of a repository.
  rm -r "${repo}/.git/hooks"
  mkdir "${BATS_TEST_TMPDIR}/hooks"
  ln -s "${BATS_TEST_TMPDIR}/hooks" "${repo}/.git/hooks"
  run fixture_create_repo "${repo}"
  assert_failure
  assert_output_contains "contains symlinks: ./hooks"
  assert_dir_empty "${BATS_TEST_TMPDIR}/hooks"
}

@test "fixture_create_commit does not run the file monitor of the repository" {
  repo="${BATS_TEST_TMPDIR}/repo"
  fixture_create_repo "${repo}"
  fixture_create_commit "${repo}" "a.txt=one"

  printf '#!/bin/sh\ntouch "%s"\n' "${BATS_TEST_TMPDIR}/marker" >"${BATS_TEST_TMPDIR}/monitor"
  chmod +x "${BATS_TEST_TMPDIR}/monitor"
  git -C "${repo}" config core.fsmonitor "${BATS_TEST_TMPDIR}/monitor"

  fixture_create_commit "${repo}" "b.txt=two"
  assert_file_not_exists "${BATS_TEST_TMPDIR}/marker"
}

@test "fixture_create_commit with a file named after a git error" {
  repo="${BATS_TEST_TMPDIR}/repo"
  fixture_create_repo "${repo}"
  touch "${repo}/not a git repository"

  fixture_create_commit "${repo}"
  assert_git_file_tracked "not a git repository" "${repo}"
}

@test "fixture_create_commit does not run the hooks of the repository" {
  repo="${BATS_TEST_TMPDIR}/repo"
  fixture_create_repo "${repo}"
  mkdir -p "${repo}/.git/hooks"
  printf '#!/bin/sh\nexit 1\n' >"${repo}/.git/hooks/pre-commit"
  chmod +x "${repo}/.git/hooks/pre-commit"

  fixture_create_commit "${repo}" "a.txt=one"

  # The hook stays in place for the commits of the test.
  run git -C "${repo}" commit --quiet --allow-empty --message "Rejected"
  assert_failure
}

@test "fixture_create_commit does not run the programs of the repository" {
  repo="${BATS_TEST_TMPDIR}/repo"
  fixture_create_repo "${repo}"

  printf '#!/bin/sh\ntouch "%s"\ncat\n' "${BATS_TEST_TMPDIR}/program.marker" >"${BATS_TEST_TMPDIR}/program.sh"
  chmod +x "${BATS_TEST_TMPDIR}/program.sh"

  # A driver name can hold the character that separates a key from its value.
  git -C "${repo}" config filter.one.clean "${BATS_TEST_TMPDIR}/program.sh"
  git -C "${repo}" config filter.one.required true
  git -C "${repo}" config filter.two=2.process "${BATS_TEST_TMPDIR}/program.sh"
  git -C "${repo}" config filter.two=2.required true
  git -C "${repo}" config commit.gpgSign true
  git -C "${repo}" config gpg.program "${BATS_TEST_TMPDIR}/program.sh"

  fixture_create_commit "${repo}" ".gitattributes=*.one filter=one"$'\n'"*.two filter=two=2" "a.one=one" "b.two=two"

  assert_file_not_exists "${BATS_TEST_TMPDIR}/program.marker"

  run git -C "${repo}" show HEAD:a.one
  assert_success
  assert_output "one"

  # The filter stays in place for the git commands of the test.
  echo "three" >"${repo}/c.one"
  run git -C "${repo}" add c.one
  assert_file_exists "${BATS_TEST_TMPDIR}/program.marker"
}

@test "fixture_create_commit does not run the hooks that the configuration names" {
  repo="${BATS_TEST_TMPDIR}/repo"
  fixture_create_repo "${repo}"

  printf '#!/bin/sh\ntouch "%s"\n' "${BATS_TEST_TMPDIR}/hook.marker" >"${BATS_TEST_TMPDIR}/hook.sh"
  chmod +x "${BATS_TEST_TMPDIR}/hook.sh"

  local event
  for event in pre-commit commit-msg post-index-change reference-transaction; do
    git -C "${repo}" config "hook.my ${event}.event" "${event}"
    git -C "${repo}" config "hook.my ${event}.command" "${BATS_TEST_TMPDIR}/hook.sh"
  done

  fixture_create_commit "${repo}" "a.txt=one"

  assert_file_not_exists "${BATS_TEST_TMPDIR}/hook.marker"
}

@test "fixture_create_commit does not run the programs of a nested repository" {
  repo="${BATS_TEST_TMPDIR}/repo"
  fixture_create_repo "${repo}"
  fixture_create_repo "${repo}/nested dir/sub"
  fixture_create_commit "${repo}/nested dir/sub" ".gitattributes=* filter=one" "a.txt=one"

  printf '#!/bin/sh\ntouch "%s"\ncat\n' "${BATS_TEST_TMPDIR}/program.marker" >"${BATS_TEST_TMPDIR}/program.sh"
  chmod +x "${BATS_TEST_TMPDIR}/program.sh"
  git -C "${repo}/nested dir/sub" config filter.one.clean "${BATS_TEST_TMPDIR}/program.sh"

  fixture_create_commit "${repo}"

  # A changed modification time makes git compare the content again.
  touch -t 200001010000 "${repo}/nested dir/sub/a.txt"
  fixture_create_commit "${repo}"
  assert_file_not_exists "${BATS_TEST_TMPDIR}/program.marker"

  # Git itself runs the program, so the repository is a valid example.
  touch -t 200001020000 "${repo}/nested dir/sub/a.txt"
  run git -C "${repo}" status
  assert_file_exists "${BATS_TEST_TMPDIR}/program.marker"
}

@test "fixture_create_commit rejects a repository with its references elsewhere" {
  repo="${BATS_TEST_TMPDIR}/repo"
  fixture_create_repo "${repo}"
  mkdir "${BATS_TEST_TMPDIR}/outside"
  git config --file "${repo}/.git/config" core.repositoryFormatVersion 1
  git config --file "${repo}/.git/config" extensions.refStorage "files://${BATS_TEST_TMPDIR}/outside"

  run fixture_create_commit "${repo}" "a.txt=one"
  assert_failure
  assert_output_contains "keeps its references in another directory"
  assert_dir_empty "${BATS_TEST_TMPDIR}/outside"
}

@test "fixture_create_commit with invalid arguments" {
  repo="${BATS_TEST_TMPDIR}/repo"
  fixture_create_repo "${repo}"

  run fixture_create_commit
  assert_failure
  assert_output_contains "Directory is required"

  run fixture_create_commit "${BATS_TEST_TMPDIR}/missing"
  assert_failure
  assert_output_contains "Directory does not exist"

  run fixture_create_commit "${repo}" "a.txt=one" "README.md"
  assert_failure
  assert_output_contains "Fixture file 'README.md' is not a 'path=content' pair."

  run fixture_create_commit "${repo}" "a.txt=one" "../b.txt=two"
  assert_failure
  assert_output_contains "escapes the fixture directory"

  run fixture_create_commit "${repo}" "a.txt=one" "=two"
  assert_failure
  assert_output_contains "contains an empty component"

  run fixture_create_commit "${repo}" "a.txt=one" "a.txt=two"
  assert_failure
  assert_output_contains "Fixture path 'a.txt' is declared more than once."

  run fixture_create_commit "${repo}" - "a.txt=one" </dev/null
  assert_failure
  assert_output_contains "cannot be combined"

  run fixture_create_commit "${repo}" - <<'FIXTURE'
-- /etc/passwd --
x
FIXTURE
  assert_failure
  assert_output_contains "is absolute"

  # The input is read before anything is written.
  assert_file_not_exists "${repo}/a.txt"
}

@test "fixture_create_commit with a path that cannot be written" {
  repo="${BATS_TEST_TMPDIR}/repo"
  fixture_create_repo "${repo}"

  run fixture_create_commit "${repo}" "src=one" "src/app.sh=two"
  assert_failure
  assert_output_contains "Unable to create fixture file 'src/app.sh'"
}

@test "fixture_create_commit when git fails" {
  repo="${BATS_TEST_TMPDIR}/repo"
  fixture_create_repo "${repo}"
  touch "${repo}/.git/index.lock"

  run fixture_create_commit "${repo}" "a.txt=one"
  assert_failure
  assert_output_contains "Unable to commit to the git repository"
  assert_output_contains "index.lock"
}

@test "_fixture_read_pairs keeps each conditional on 1 trace line" {
  local trace="${BATS_TEST_TMPDIR}/trace.log"
  local -a paths=()
  local -a contents=()

  trace_run "${trace}" _fixture_read_pairs $'a.txt=first\nsecond'

  assert_trace_single_line "${trace}" '+ _fixture_read_pairs '

  # The trace runs in a subshell, so the arrays are filled by a second call.
  _fixture_read_pairs $'a.txt=first\nsecond'
  assert_equal "a.txt" "${paths[*]}"
  assert_equal $'first\nsecond\n' "${contents[*]}"
}
