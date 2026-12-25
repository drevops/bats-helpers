#!/usr/bin/env bash
##
# @file
# Assertions for git repositories.
#

##
# Asserts that a directory is a git repository.
#
# Arguments:
#   1. dir: Directory to check. Optional, defaults to the current directory.
##
assert_git_repo() {
  local dir="${1:-$(pwd)}"

  assert_dir_exists "${dir}" || return 1

  if [ -d "${dir}/.git" ]; then
    if ! _git_run "${dir}" rev-parse --git-dir &>/dev/null; then
      format_error "Directory is not a git repository" "directory" "${dir}" | flunk
      return 1
    fi

    return 0
  else
    format_error "Directory is not a git repository" "directory" "${dir}" | flunk
    return 1
  fi
}

##
# Asserts that a directory is not a git repository.
#
# Arguments:
#   1. dir: Directory to check. Optional, defaults to the current directory.
##
assert_git_not_repo() {
  local dir="${1:-$(pwd)}"

  assert_dir_exists "${dir}" || return 1

  if [ -d "${dir}/.git" ]; then
    format_error "Directory is a git repository, but should not be" "directory" "${dir}" | flunk
  else
    return 0
  fi
}

##
# Asserts that a file is tracked in a git repository.
#
# Arguments:
#   1. file: File to check.
#   2. dir: Repository directory. Optional, defaults to the current directory.
##
assert_git_file_tracked() {
  local file="${1-}"
  local dir="${2:-$(pwd)}"

  assert_git_repo "${dir}" || return 1

  if _git_run "${dir}" ls-files --error-unmatch "${file}" &>/dev/null; then
    return 0
  fi

  format_error "File is not tracked in git" "file" "${file}" "directory" "${dir}" | flunk

  return 1
}

##
# Asserts that a file is not tracked in a git repository.
#
# Arguments:
#   1. file: File to check.
#   2. dir: Repository directory. Optional, defaults to the current directory.
##
assert_git_file_not_tracked() {
  local file="${1-}"
  local dir="${2:-$(pwd)}"

  assert_git_repo "${dir}" || return 1

  if ! _git_run "${dir}" ls-files --error-unmatch "${file}" &>/dev/null; then
    return 0
  fi

  format_error "File is tracked in git, but should not be" "file" "${file}" "directory" "${dir}" | flunk

  return 1
}

##
# Asserts that a git repository has no uncommitted changes.
#
# Arguments:
#   1. dir: Repository directory. Optional, defaults to the current directory.
##
assert_git_clean() {
  local dir="${1:-$(pwd)}"
  local message

  assert_git_repo "${dir}" || return 1

  message="$(_git_status "${dir}")" || return 1

  if [ -z "${message}" ]; then
    return 0
  fi

  format_error "Repository has uncommitted changes" "directory" "${dir}" "status" "${message}" | flunk

  return 1
}

##
# Asserts that a git repository has uncommitted changes.
#
# Arguments:
#   1. dir: Repository directory. Optional, defaults to the current directory.
##
assert_git_not_clean() {
  local dir="${1:-$(pwd)}"
  local message

  assert_git_repo "${dir}" || return 1

  message="$(_git_status "${dir}")" || return 1

  if [ -n "${message}" ]; then
    return 0
  fi

  format_error "Repository has no uncommitted changes, but should have" "directory" "${dir}" | flunk

  return 1
}

##
## Git commands.
##

##
# Runs git on a repository without running the commands the repository sets.
#
# The repository may come from the code under test, and its own configuration
# can name an fsmonitor command and hooks that an inspection would run. A remote
# can name a command too, which git runs to fetch a missing object, so fetching
# is off. Content filters have no such switch, so they still run.
#
# Arguments:
#   1. dir: Repository directory.
#   2+. args: Git subcommand and its arguments.
##
_git_run() {
  local dir="${1}"
  shift

  # 'GIT_NO_LAZY_FETCH' needs git 2.45, and the empty list of protocols stops a
  # fetch in the older versions.
  GIT_NO_LAZY_FETCH=1 GIT_ALLOW_PROTOCOL='' git --no-optional-locks -c core.fsmonitor=false -c core.hooksPath=/dev/null --work-tree="${dir}" --git-dir="${dir}/.git" "$@"
}

##
# Prints the uncommitted changes of a repository.
#
# Arguments:
#   1. dir: Repository directory.
#
# Outputs:
#   STDOUT: One line per change, and nothing when the repository is clean.
##
_git_status() {
  local dir="${1}"

  if ! _git_run "${dir}" status --porcelain --untracked-files=normal; then
    flunk "Unable to read the status of repository '${dir}'."
    return 1
  fi
}
