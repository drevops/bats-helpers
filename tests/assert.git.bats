#!/usr/bin/env bats
#
# Tests for git assertions.
#
# shellcheck disable=SC2016,SC2129

load _test_helper

@test "assert_git_repo" {
  fixture_prepare_dir "${BATS_TEST_TMPDIR}/fixture/git_repo"
  fixture_prepare_dir "${BATS_TEST_TMPDIR}/fixture/git_repo_empty_dot_git"
  fixture_prepare_dir "${BATS_TEST_TMPDIR}/fixture/not_git_repo"
  git --work-tree="${BATS_TEST_TMPDIR}/fixture/git_repo" --git-dir="${BATS_TEST_TMPDIR}/fixture/git_repo/.git" init >/dev/null

  assert_git_repo "${BATS_TEST_TMPDIR}/fixture/git_repo"

  mkdir "${BATS_TEST_TMPDIR}/fixture/git_repo_empty_dot_git/.git"
  assert_dir_exists "${BATS_TEST_TMPDIR}/fixture/git_repo_empty_dot_git/.git"
  assert_file_not_exists "${BATS_TEST_TMPDIR}/fixture/git_repo_empty_dot_git/HEAD"
  run assert_git_repo "${BATS_TEST_TMPDIR}/fixture/git_repo_empty_dot_git"
  assert_failure

  # Repository discovery from this directory resolves to 'git_repo'.
  fixture_prepare_dir "${BATS_TEST_TMPDIR}/fixture/git_repo/nested_empty_dot_git"
  mkdir "${BATS_TEST_TMPDIR}/fixture/git_repo/nested_empty_dot_git/.git"
  run assert_git_repo "${BATS_TEST_TMPDIR}/fixture/git_repo/nested_empty_dot_git"
  assert_failure

  run assert_git_repo "${BATS_TEST_TMPDIR}/fixture/not_git_repo"
  assert_failure

  run assert_git_repo "${BATS_TEST_TMPDIR}/fixture/some_dir"
  assert_failure
}

@test "assert_git_not_repo" {
  fixture_prepare_dir "${BATS_TEST_TMPDIR}/fixture/git_repo"
  fixture_prepare_dir "${BATS_TEST_TMPDIR}/fixture/not_git_repo"
  git --work-tree="${BATS_TEST_TMPDIR}/fixture/git_repo" --git-dir="${BATS_TEST_TMPDIR}/fixture/git_repo/.git" init >/dev/null

  assert_git_not_repo "${BATS_TEST_TMPDIR}/fixture/not_git_repo"

  run assert_git_not_repo "${BATS_TEST_TMPDIR}/fixture/git_repo"
  assert_failure

  run assert_git_not_repo "${BATS_TEST_TMPDIR}/fixture/some_dir"
  assert_failure
}

@test "assert_git_clean" {
  fixture_prepare_dir "${BATS_TEST_TMPDIR}/fixture/git_repo"
  fixture_prepare_dir "${BATS_TEST_TMPDIR}/fixture/not_git_repo"
  git --work-tree="${BATS_TEST_TMPDIR}/fixture/git_repo" --git-dir="${BATS_TEST_TMPDIR}/fixture/git_repo/.git" init >/dev/null
  assert_git_repo "${BATS_TEST_TMPDIR}/fixture/git_repo"

  assert_git_clean "${BATS_TEST_TMPDIR}/fixture/git_repo"

  run assert_git_clean "${BATS_TEST_TMPDIR}/fixture/not_git_repo"
  assert_failure
  assert_output_contains "not a git repository"
  assert_output_not_contains "nothing to commit"

  file_mktouch "${BATS_TEST_TMPDIR}/fixture/git_repo/uncommitted_file"
  run assert_git_clean "${BATS_TEST_TMPDIR}/fixture/git_repo"
  assert_failure
  assert_output_contains "-- Repository has uncommitted changes --"
  assert_output_contains "directory"

  git --work-tree="${BATS_TEST_TMPDIR}/fixture/git_repo" --git-dir="${BATS_TEST_TMPDIR}/fixture/git_repo/.git" add -A >/dev/null
  git --work-tree="${BATS_TEST_TMPDIR}/fixture/git_repo" --git-dir="${BATS_TEST_TMPDIR}/fixture/git_repo/.git" commit -m "First commit" >/dev/null
  assert_git_clean "${BATS_TEST_TMPDIR}/fixture/git_repo"

  # Git exports 'GIT_DIR' to hooks, so a suite run from one inherits it.
  fixture_prepare_dir "${BATS_TEST_TMPDIR}/fixture/dirty_repo"
  git --work-tree="${BATS_TEST_TMPDIR}/fixture/dirty_repo" --git-dir="${BATS_TEST_TMPDIR}/fixture/dirty_repo/.git" init >/dev/null
  file_mktouch "${BATS_TEST_TMPDIR}/fixture/dirty_repo/uncommitted_file"
  GIT_DIR="${BATS_TEST_TMPDIR}/fixture/dirty_repo/.git" assert_git_clean "${BATS_TEST_TMPDIR}/fixture/git_repo"

  file_mktouch "${BATS_TEST_TMPDIR}/fixture/git_repo/other_uncommitted_file"
  run assert_git_clean "${BATS_TEST_TMPDIR}/fixture/git_repo"
  assert_failure
}

@test "assert_git_not_clean" {
  fixture_prepare_dir "${BATS_TEST_TMPDIR}/fixture/git_repo"
  fixture_prepare_dir "${BATS_TEST_TMPDIR}/fixture/not_git_repo"
  git --work-tree="${BATS_TEST_TMPDIR}/fixture/git_repo" --git-dir="${BATS_TEST_TMPDIR}/fixture/git_repo/.git" init >/dev/null
  assert_git_repo "${BATS_TEST_TMPDIR}/fixture/git_repo"

  run assert_git_not_clean "${BATS_TEST_TMPDIR}/fixture/not_git_repo"
  assert_failure
  assert_output_contains "not a git repository"

  run assert_git_not_clean "${BATS_TEST_TMPDIR}/fixture/git_repo"
  assert_failure
  assert_output_contains "-- Repository has no uncommitted changes, but should have --"
  assert_output_contains "directory"

  file_mktouch "${BATS_TEST_TMPDIR}/fixture/git_repo/uncommitted_file"
  assert_git_not_clean "${BATS_TEST_TMPDIR}/fixture/git_repo"

  git --work-tree="${BATS_TEST_TMPDIR}/fixture/git_repo" --git-dir="${BATS_TEST_TMPDIR}/fixture/git_repo/.git" add -A >/dev/null
  git --work-tree="${BATS_TEST_TMPDIR}/fixture/git_repo" --git-dir="${BATS_TEST_TMPDIR}/fixture/git_repo/.git" commit -m "First commit" >/dev/null
  run assert_git_not_clean "${BATS_TEST_TMPDIR}/fixture/git_repo"
  assert_failure

  # Git exports 'GIT_DIR' to hooks, so a suite run from one inherits it.
  fixture_prepare_dir "${BATS_TEST_TMPDIR}/fixture/dirty_repo"
  git --work-tree="${BATS_TEST_TMPDIR}/fixture/dirty_repo" --git-dir="${BATS_TEST_TMPDIR}/fixture/dirty_repo/.git" init >/dev/null
  file_mktouch "${BATS_TEST_TMPDIR}/fixture/dirty_repo/uncommitted_file"
  GIT_DIR="${BATS_TEST_TMPDIR}/fixture/dirty_repo/.git" run assert_git_not_clean "${BATS_TEST_TMPDIR}/fixture/git_repo"
  assert_failure

  file_mktouch "${BATS_TEST_TMPDIR}/fixture/git_repo/other_uncommitted_file"
  assert_git_not_clean "${BATS_TEST_TMPDIR}/fixture/git_repo"
}

@test "assert_git_file_tracked" {
  fixture_prepare_dir "${BATS_TEST_TMPDIR}/fixture/git_repo"
  fixture_prepare_dir "${BATS_TEST_TMPDIR}/fixture/not_git_repo"
  git --work-tree="${BATS_TEST_TMPDIR}/fixture/git_repo" --git-dir="${BATS_TEST_TMPDIR}/fixture/git_repo/.git" init >/dev/null
  assert_git_repo "${BATS_TEST_TMPDIR}/fixture/git_repo"
  touch "${BATS_TEST_TMPDIR}/fixture/git_repo/1.txt"
  touch "${BATS_TEST_TMPDIR}/fixture/git_repo/2.txt"
  git --work-tree="${BATS_TEST_TMPDIR}/fixture/git_repo" --git-dir="${BATS_TEST_TMPDIR}/fixture/git_repo/.git" add 1.txt >/dev/null
  git --work-tree="${BATS_TEST_TMPDIR}/fixture/git_repo" --git-dir="${BATS_TEST_TMPDIR}/fixture/git_repo/.git" commit -m "some message" >/dev/null

  assert_git_file_tracked "1.txt" "${BATS_TEST_TMPDIR}/fixture/git_repo"

  run assert_git_file_tracked "2.txt" "${BATS_TEST_TMPDIR}/fixture/git_repo"
  assert_failure
  assert_output_contains "-- File is not tracked in git --"
  assert_output_contains "file      : 2.txt"
  assert_output_contains 'directory : ${BATS_TEST_TMPDIR}/fixture/git_repo'

  run assert_git_file_tracked "1.txt" "${BATS_TEST_TMPDIR}/fixture/not_git_repo"
  assert_failure
  assert_output_contains "-- Directory is not a git repository --"

  mkdir -p "${BATS_TEST_TMPDIR}/fixture/empty_dot_git/.git"
  run assert_git_file_tracked "1.txt" "${BATS_TEST_TMPDIR}/fixture/empty_dot_git"
  assert_failure
  assert_output_contains "-- Directory is not a git repository --"

  # Git exports 'GIT_DIR' to hooks, so a suite run from one inherits it.
  fixture_prepare_dir "${BATS_TEST_TMPDIR}/fixture/empty_repo"
  git --work-tree="${BATS_TEST_TMPDIR}/fixture/empty_repo" --git-dir="${BATS_TEST_TMPDIR}/fixture/empty_repo/.git" init >/dev/null
  GIT_DIR="${BATS_TEST_TMPDIR}/fixture/git_repo/.git" run assert_git_file_tracked "1.txt" "${BATS_TEST_TMPDIR}/fixture/empty_repo"
  assert_failure
}

@test "assert_git_file_not_tracked" {
  fixture_prepare_dir "${BATS_TEST_TMPDIR}/fixture/git_repo"
  fixture_prepare_dir "${BATS_TEST_TMPDIR}/fixture/not_git_repo"
  git --work-tree="${BATS_TEST_TMPDIR}/fixture/git_repo" --git-dir="${BATS_TEST_TMPDIR}/fixture/git_repo/.git" init >/dev/null
  assert_git_repo "${BATS_TEST_TMPDIR}/fixture/git_repo"
  touch "${BATS_TEST_TMPDIR}/fixture/git_repo/1.txt"
  touch "${BATS_TEST_TMPDIR}/fixture/git_repo/2.txt"
  git --work-tree="${BATS_TEST_TMPDIR}/fixture/git_repo" --git-dir="${BATS_TEST_TMPDIR}/fixture/git_repo/.git" add 1.txt >/dev/null
  git --work-tree="${BATS_TEST_TMPDIR}/fixture/git_repo" --git-dir="${BATS_TEST_TMPDIR}/fixture/git_repo/.git" commit -m "some message" >/dev/null

  assert_git_file_not_tracked "2.txt" "${BATS_TEST_TMPDIR}/fixture/git_repo"

  run assert_git_file_not_tracked "1.txt" "${BATS_TEST_TMPDIR}/fixture/git_repo"
  assert_failure
  assert_output_contains "-- File is tracked in git, but should not be --"
  assert_output_contains "file      : 1.txt"
  assert_output_contains 'directory : ${BATS_TEST_TMPDIR}/fixture/git_repo'

  run assert_git_file_not_tracked "2.txt" "${BATS_TEST_TMPDIR}/fixture/not_git_repo"
  assert_failure
  assert_output_contains "-- Directory is not a git repository --"

  mkdir -p "${BATS_TEST_TMPDIR}/fixture/empty_dot_git/.git"
  run assert_git_file_not_tracked "2.txt" "${BATS_TEST_TMPDIR}/fixture/empty_dot_git"
  assert_failure
  assert_output_contains "-- Directory is not a git repository --"

  # Git exports 'GIT_DIR' to hooks, so a suite run from one inherits it.
  fixture_prepare_dir "${BATS_TEST_TMPDIR}/fixture/empty_repo"
  git --work-tree="${BATS_TEST_TMPDIR}/fixture/empty_repo" --git-dir="${BATS_TEST_TMPDIR}/fixture/empty_repo/.git" init >/dev/null
  GIT_DIR="${BATS_TEST_TMPDIR}/fixture/git_repo/.git" assert_git_file_not_tracked "1.txt" "${BATS_TEST_TMPDIR}/fixture/empty_repo"
}

@test "Git assertions do not run the commands a repository configures" {
  local repo="${BATS_TEST_TMPDIR}/repo"
  mkdir "${repo}"
  git -C "${repo}" init >/dev/null
  touch "${repo}/1.txt"
  git -C "${repo}" add 1.txt

  mkdir -p "${repo}/.git/hooks"
  printf '#!/bin/sh\ntouch "%s"\n' "${BATS_TEST_TMPDIR}/hook.marker" >"${repo}/.git/hooks/post-index-change"
  chmod +x "${repo}/.git/hooks/post-index-change"
  printf '#!/bin/sh\ntouch "%s"\n' "${BATS_TEST_TMPDIR}/fsmonitor.marker" >"${BATS_TEST_TMPDIR}/fsmonitor.sh"
  chmod +x "${BATS_TEST_TMPDIR}/fsmonitor.sh"
  git -C "${repo}" config core.fsmonitor "${BATS_TEST_TMPDIR}/fsmonitor.sh"

  # A changed modification time makes git want to refresh its index.
  touch -t 200001010000 "${repo}/1.txt"

  assert_git_repo "${repo}"
  assert_git_not_clean "${repo}"
  run assert_git_clean "${repo}"
  assert_failure
  assert_git_file_tracked "1.txt" "${repo}"
  assert_git_file_not_tracked "2.txt" "${repo}"

  assert_file_not_exists "${BATS_TEST_TMPDIR}/fsmonitor.marker"
  assert_file_not_exists "${BATS_TEST_TMPDIR}/hook.marker"
}

@test "Git assertions do not fetch the missing objects of a repository" {
  local repo="${BATS_TEST_TMPDIR}/repo"
  fixture_create_repo "${repo}"
  fixture_create_commit "${repo}" "1.txt=one" >/dev/null

  printf '#!/bin/sh\ntouch "%s"\nexit 1\n' "${BATS_TEST_TMPDIR}/fetch.marker" >"${BATS_TEST_TMPDIR}/fetch.sh"
  chmod +x "${BATS_TEST_TMPDIR}/fetch.sh"
  git -C "${repo}" config core.repositoryFormatVersion 1
  git -C "${repo}" config extensions.partialClone origin
  git -C "${repo}" config remote.origin.promisor true
  git -C "${repo}" config remote.origin.url "${BATS_TEST_TMPDIR}"
  git -C "${repo}" config remote.origin.uploadpack "${BATS_TEST_TMPDIR}/fetch.sh"

  local tree
  tree="$(git -C "${repo}" rev-parse 'HEAD^{tree}')"
  rm -f "${repo}/.git/objects/${tree:0:2}/${tree:2}"

  assert_git_file_tracked "1.txt" "${repo}"
  run assert_git_clean "${repo}"
  assert_failure
  run fixture_create_commit "${repo}"

  assert_file_not_exists "${BATS_TEST_TMPDIR}/fetch.marker"

  # Git itself runs the command, so the repository is a valid example. The
  # commit wrote the object again.
  rm -f "${repo}/.git/objects/${tree:0:2}/${tree:2}"
  run git -C "${repo}" status
  assert_file_exists "${BATS_TEST_TMPDIR}/fetch.marker"
}

@test "Git assertions are not decided by the name of a file" {
  local repo="${BATS_TEST_TMPDIR}/repo"
  mkdir "${repo}"
  git -C "${repo}" init >/dev/null
  touch "${repo}/nothing to commit" "${repo}/not a git repository"

  assert_git_repo "${repo}"
  assert_git_not_clean "${repo}"

  run assert_git_clean "${repo}"
  assert_failure
  assert_output_contains "-- Repository has uncommitted changes --"
}

@test "assert_git_clean and assert_git_not_clean when the status cannot be read" {
  local repo="${BATS_TEST_TMPDIR}/repo"
  mkdir "${repo}"
  git -C "${repo}" init >/dev/null
  echo "not an index" >"${repo}/.git/index"

  run assert_git_clean "${repo}"
  assert_failure
  assert_output_contains "Unable to read the status of repository"

  run assert_git_not_clean "${repo}"
  assert_failure
  assert_output_contains "Unable to read the status of repository"
}
