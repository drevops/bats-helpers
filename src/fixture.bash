#!/usr/bin/env bash
##
# @file
# Utilities for preparing test fixtures.
#

##
# Exports the codebase at the latest commit to a destination directory.
#
# Git runs the content filters that the repository configures.
#
# Arguments:
#   1. dst: Destination directory. Required.
#   2. src: Repository to export. Optional, defaults to the current directory.
#
# Globals:
#   BATS_HELPERS_FIXTURE_EXPORT_CODEBASE_ENABLED: Set to '1' to enable the
#     export. Anything else makes this function a no-op.
#   BATS_FIXTURE_EXPORT_CODEBASE_ENABLED: Deprecated name of the above.
#   BATS_HELPERS_DEPRECATION_QUIET: Non-empty suppresses this library's
#     deprecation notices.
##
fixture_export_codebase() {
  local enabled
  if [ -n "${BATS_HELPERS_FIXTURE_EXPORT_CODEBASE_ENABLED-}" ]; then
    enabled="${BATS_HELPERS_FIXTURE_EXPORT_CODEBASE_ENABLED}"
  elif [ -n "${BATS_FIXTURE_EXPORT_CODEBASE_ENABLED-}" ]; then
    [ -n "${BATS_HELPERS_DEPRECATION_QUIET-}" ] || echo "Deprecated: 'BATS_FIXTURE_EXPORT_CODEBASE_ENABLED' will be removed in v2.1. Use 'BATS_HELPERS_FIXTURE_EXPORT_CODEBASE_ENABLED' instead." >&3
    enabled="${BATS_FIXTURE_EXPORT_CODEBASE_ENABLED}"
  fi

  if [ "${enabled-}" != "1" ]; then
    return
  fi

  if [ "$#" -lt 1 ]; then
    flunk "Destination directory is required."
    return 1
  fi

  local dst="${1}"
  local src="${2:-"$(pwd)"}"

  assert_dir_exists "${dst}" || return 1
  assert_git_repo "${src}" || return 1

  local export_status=0

  # The subshell scopes both the working directory and 'pipefail', so a failing
  # 'git archive' surfaces instead of being masked by a successful 'tar'.
  (
    set -o pipefail
    cd "${src}" && git archive --format=tar HEAD | (cd "${dst}" && tar -xf -)
  ) || export_status=$?

  if [ "${export_status}" -ne 0 ]; then
    flunk "Unable to export codebase from '${src}' to '${dst}'."
    return 1
  fi
}

##
# Creates an empty directory for a fixture, removing any existing content.
#
# Arguments:
#   1. dir: Directory to prepare. Optional, defaults to the current directory.
##
fixture_prepare_dir() {
  local dir="${1:-"$(pwd)"}"
  rm -rf "${dir}"
  mkdir -p "${dir}"
  assert_dir_exists "${dir}"
}

##
## File trees.
##

##
# Creates a file tree from an archive read from STDIN.
#
# An archive is a run of file entries. Each entry opens with a marker line
# naming the file - '-- src/app.sh --' - and holds every line up to the next
# marker, so anything that is not a marker is content and the format has no
# syntax errors. Content before the first marker is a comment and is discarded.
# Parent directories are created implicitly.
#
# The directory is created when it does not exist, and only the files the
# archive names are written, so 'fixture_prepare_dir' is the way to start from
# an empty directory.
#
# Arguments:
#   1. dir: Directory to create the tree in.
##
fixture_create_dir() {
  if [ "$#" -lt 1 ]; then
    flunk "Directory is required."
    return 1
  fi

  local dir="${1}"

  local -a paths=()
  local -a contents=()
  _fixture_read_archive || return 1

  _fixture_write_files "${dir}"
}

##
# Prints a directory as an archive.
#
# Only regular files are serialised, so symlinks, empty directories and file
# modes are not represented. A file that does not end with a newline is printed
# with one, because the format is line-based.
#
# Arguments:
#   1. dir: Directory to serialise.
#
# Outputs:
#   STDOUT: The archive, with the entries ordered by path.
##
fixture_dump_dir() {
  if [ "$#" -lt 1 ]; then
    flunk "Directory is required."
    return 1
  fi

  local dir="${1}"

  assert_dir_exists "${dir}" || return 1

  local listing
  listing="$(_fixture_list_files "${dir}")" || return 1

  [ -n "${listing}" ] || return 0

  # A content line that would otherwise be read as a marker, and one already
  # carrying the escape, both take one more backslash.
  local marker_line='^\\*-- .* --$'
  local file
  local line

  while IFS= read -r file; do
    if _file_is_binary "${dir}/${file}"; then
      flunk "Fixture file '${file}' is not a text file."
      return 1
    fi

    printf -- '-- %s --\n' "${file}"

    while IFS= read -r line || [ -n "${line}" ]; do
      if [[ ${line} =~ ${marker_line} ]]; then
        line="\\${line}"
      fi

      printf '%s\n' "${line}"
    done <"${dir}/${file}"
  done <<<"${listing}"

  return 0
}

##
# Asserts that a directory holds the file tree of an archive read from STDIN.
#
# Only regular files are compared, and the comparison is byte-exact, so a file
# that does not end with a newline differs from the archive, which always names
# one.
#
# Arguments:
#   1. dir: Directory to compare.
##
fixture_assert_dir() {
  if [ "$#" -lt 1 ]; then
    flunk "Directory is required."
    return 1
  fi

  local dir="${1}"

  assert_dir_exists "${dir}" || return 1

  local -a paths=()
  local -a contents=()
  _fixture_read_archive || return 1

  local listing
  listing="$(_fixture_list_files "${dir}")" || return 1

  ##
  ## Expected files.
  ##

  local actual=$'\n'"${listing}"$'\n'
  local expected=$'\n'
  local summary=""
  local report=""
  local differences=0
  local index
  local path
  local target
  local file_diff

  for ((index = 0; index < ${#paths[@]}; index++)); do
    path="${paths[index]}"
    expected="${expected}${path}"$'\n'
    target="${dir}/${path}"

    # The listing decides what the directory holds, so a symlink standing where
    # the archive names a regular file is a difference rather than something to
    # read through.
    if ! _fixture_list_holds "${actual}" "${path}"; then
      if [ -L "${target}" ]; then
        summary="${summary}not a regular file: ${path}"$'\n'
      else
        summary="${summary}missing: ${path}"$'\n'
      fi

      differences=$((differences + 1))
      continue
    fi

    file_diff="$(diff -u -L "expected ${path}" -L "actual ${path}" <(printf '%s' "${contents[index]}") "${target}")" && continue

    summary="${summary}differs: ${path}"$'\n'
    report="${report}${file_diff}"$'\n'
    differences=$((differences + 1))
  done

  ##
  ## Unexpected files.
  ##

  local file
  while IFS= read -r file; do
    [ -n "${file}" ] || continue

    if _fixture_list_holds "${expected}" "${file}"; then
      continue
    fi

    summary="${summary}unexpected: ${file}"$'\n'
    differences=$((differences + 1))
  done <<<"${listing}"

  ##
  ## Failure report.
  ##

  [ "${differences}" -eq 0 ] && return 0

  local -a rows=("directory" "${dir}" "summary" "${summary%$'\n'}")

  if [ -n "${report}" ]; then
    rows+=("difference" "${report%$'\n'}")
  fi

  format_error "Directory does not match the expected fixture" "${rows[@]}" | flunk
}

##
## Git repositories.
##

##
# Creates a git repository with 'main' as the initial branch.
#
# The repository gets a local test identity and has commit and tag signing
# turned off. The directory is created when it does not exist. An existing
# repository keeps its history and its current branch.
#
# Arguments:
#   1. dir: Directory to create the repository in.
##
fixture_create_repo() {
  if [ "$#" -lt 1 ] || [ -z "${1}" ]; then
    flunk "Directory is required."
    return 1
  fi

  local dir="${1}"
  local output

  if ! mkdir -p "${dir}"; then
    flunk "Unable to create fixture directory '${dir}'."
    return 1
  fi

  if ! output="$(
    {
      _fixture_git "${dir}" init --initial-branch=main &&
        _fixture_git "${dir}" config --local user.name 'Test' &&
        _fixture_git "${dir}" config --local user.email 'test@example.com' &&
        _fixture_git "${dir}" config --local commit.gpgsign false &&
        _fixture_git "${dir}" config --local tag.gpgsign false
    } 2>&1
  )"; then
    flunk "Unable to create a git repository in '${dir}'."$'\n'"${output}"
    return 1
  fi
}

##
# Writes files into a git repository and commits every change in it.
#
# Without any files, the working tree is committed as it is, which makes an
# empty commit when nothing has changed.
#
# Arguments:
#   1. dir: Repository directory.
#   2+. files: Files to write, each as 'path=content', or a single '-' to read
#      an archive from STDIN. Optional.
#
# Outputs:
#   STDOUT: The SHA of the commit.
#
# Examples:
#   fixture_create_commit "${repo}" 'README.md=# Project' 'src/app.sh=echo one'
#   fixture_create_commit "${repo}" - <<'FIXTURE'
#   fixture_create_commit "${repo}"
##
fixture_create_commit() {
  if [ "$#" -lt 1 ] || [ -z "${1}" ]; then
    flunk "Directory is required."
    return 1
  fi

  local dir="${1}"
  shift
  local output

  assert_dir_exists "${dir}" || return 1

  if ! output="$(_fixture_git "${dir}" rev-parse --git-dir 2>&1)"; then
    format_error "Directory is not a git repository" "directory" "${dir}" "output" "${output}" | flunk
    return 1
  fi

  local -a paths=()
  local -a contents=()

  case "${1-}" in
    -)
      if [ "$#" -gt 1 ]; then
        flunk "An archive on STDIN cannot be combined with 'path=content' pairs."
        return 1
      fi

      _fixture_read_archive || return 1
      ;;
    *)
      _fixture_read_pairs "$@" || return 1
      ;;
  esac

  _fixture_write_files "${dir}" || return 1

  if ! output="$({ _fixture_git "${dir}" add --all && _fixture_git "${dir}" commit --quiet --allow-empty --message 'Commit'; } 2>&1)"; then
    flunk "Unable to commit to the git repository in '${dir}'."$'\n'"${output}"
    return 1
  fi

  _fixture_git "${dir}" rev-parse HEAD
}

##
# Runs git in a directory, isolated from the configuration of the machine.
#
# The repository is named explicitly, because git otherwise looks for one in the
# parent directories too, and would write to the repository holding the tests.
#
# Arguments:
#   1. dir: Directory to run git in.
#   2+. args: Arguments to pass to git.
#
# Outputs:
#   STDOUT: The output of git.
#
# Returns:
#   The exit status of git, or 1 when '.git' leads to another repository.
##
_fixture_git() {
  local dir="${1}"
  shift

  # Git follows a symlink or a 'gitdir:' file to a repository elsewhere.
  if [ -L "${dir}/.git" ] || [ -f "${dir}/.git" ]; then
    echo "'${dir}/.git' is not a directory." >&2
    return 1
  fi

  if [ -e "${dir}/.git/commondir" ]; then
    echo "'${dir}/.git' shares the data of another repository." >&2
    return 1
  fi

  # Git writes through a symlink in '.git', such as one in place of a log. The
  # hooks never run, so a script can link each of them to a file elsewhere.
  if [ -d "${dir}/.git" ]; then
    local links
    links="$(cd "${dir}/.git" && find . -path './hooks/*' -prune -o -type l -print)" || return 1

    if [ -n "${links}" ]; then
      echo "'${dir}/.git' contains symlinks: ${links}" >&2
      return 1
    fi
  fi

  (
    # Git exports variables such as 'GIT_INDEX_FILE' to hooks, so a suite run
    # from one inherits them.
    local_env_vars="$(git rev-parse --local-env-vars)" || exit 1
    mapfile -t local_env_vars <<<"${local_env_vars}"
    unset "${local_env_vars[@]}" || exit 1
    unset GIT_TEMPLATE_DIR GIT_AUTHOR_NAME GIT_AUTHOR_EMAIL GIT_COMMITTER_NAME GIT_COMMITTER_EMAIL

    export GIT_CONFIG_GLOBAL=/dev/null
    export GIT_CONFIG_NOSYSTEM=1
    export GIT_ATTR_NOSYSTEM=1

    # Git before 2.32 ignores 'GIT_CONFIG_GLOBAL' and reads the global
    # configuration from the home directory.
    export HOME=/dev/null
    export XDG_CONFIG_HOME=/dev/null

    # Git reads the ignore and attributes files of the user from their default
    # locations even without a global configuration.
    # A hook left by the code under test would run on, or reject, the commit.
    git -C "${dir}" --git-dir=.git --work-tree=. -c core.excludesFile= -c core.attributesFile= -c core.hooksPath=/dev/null -c core.fsmonitor=false "$@"
  )
}

##
# Writes the caller's entry arrays into a directory.
#
# Arguments:
#   1. dir: Directory to write to, created when it does not exist.
#
# Globals:
#   paths: Array the caller declares, holding the path of every entry.
#   contents: Array the caller declares, holding the matching contents.
##
_fixture_write_files() {
  local dir="${1}"

  if ! mkdir -p "${dir}"; then
    flunk "Unable to create fixture directory '${dir}'."
    return 1
  fi

  local index
  local path
  local target

  for ((index = 0; index < ${#paths[@]}; index++)); do
    path="${paths[index]}"
    target="${dir}/${path}"

    _fixture_validate_target "${dir}" "${path}" || return 1

    if [ -d "${target}" ]; then
      flunk "Fixture path '${path}' exists as a directory."
      return 1
    fi

    if ! file_mktouch "${target}" || ! printf '%s' "${contents[index]}" >"${target}"; then
      flunk "Unable to create fixture file '${path}'."
      return 1
    fi
  done

  return 0
}

##
# Validates a path and adds an empty entry for it to the caller's arrays.
#
# Arguments:
#   1. path: Path of the entry, relative to the fixture directory.
#
# Globals:
#   paths: Array the caller declares, extended with the path.
#   contents: Array the caller declares, extended with an empty value.
##
_fixture_add_entry() {
  local path="${1}"
  local index

  _fixture_validate_path "${path}" || return 1

  for ((index = 0; index < ${#paths[@]}; index++)); do
    if [ "${paths[index]}" = "${path}" ]; then
      flunk "Fixture path '${path}' is declared more than once."
      return 1
    fi
  done

  paths+=("${path}")
  contents+=("")
}

##
# Reads an archive from STDIN into the caller's entry arrays.
#
# The arrays are resolved through Bash dynamic scoping, so the caller declares
# them as locals and this function fills them in place.
#
# Globals:
#   paths: Array the caller declares, filled with the path of every entry, in
#     the order the entries appear.
#   contents: Array the caller declares, filled with the matching contents.
##
_fixture_read_archive() {
  # A content line carrying the escape loses one backslash, so a line that is
  # marker-shaped after the removal is the one to unescape.
  local escaped_marker='^\\+-- .* --$'
  local index=-1
  local line
  local path

  while IFS= read -r line || [ -n "${line}" ]; do
    if [[ ${line} == '-- '*' --' ]]; then
      path="${line:3:${#line}-6}"
      # Strip the whitespace a marker may carry around the name, so that a name
      # can be padded to line the markers up.
      path="${path#"${path%%[![:space:]]*}"}"
      path="${path%"${path##*[![:space:]]}"}"

      if [ -z "${path}" ]; then
        flunk "Fixture marker line '${line}' does not name a file."
        return 1
      fi

      _fixture_add_entry "${path}" || return 1
      index=$((index + 1))

      continue
    fi

    [ "${index}" -ge 0 ] || continue

    if [[ ${line} =~ ${escaped_marker} ]]; then
      line="${line:1}"
    fi

    contents[index]+="${line}"$'\n'
  done

  return 0
}

##
# Reads 'path=content' pairs into the caller's entry arrays.
#
# Arguments:
#   1+. pairs: Pairs to read, each split at its first '='. Optional.
#
# Globals:
#   paths: Array the caller declares, filled with the path of every pair.
#   contents: Array the caller declares, filled with the matching contents.
##
_fixture_read_pairs() {
  local pair
  local content

  for pair in "$@"; do
    case "${pair}" in
      *=*) ;;
      *)
        flunk "Fixture file '${pair}' is not a 'path=content' pair."
        return 1
        ;;
    esac

    _fixture_add_entry "${pair%%=*}" || return 1

    content="${pair#*=}"
    contents[${#contents[@]} - 1]="${content:+${content}$'\n'}"
  done
}

##
# Prints the regular files of a directory.
#
# Arguments:
#   1. dir: Directory to walk.
#
# Outputs:
#   STDOUT: One path per line, relative to the directory and sorted.
##
_fixture_list_files() {
  local dir="${1}"

  local -a files=()
  local file

  # The walk runs in a process substitution, where its exit status is out of
  # reach, so a failure is signalled in band with an empty record - a shape no
  # path printed below '.' can take.
  while IFS= read -r -d '' file; do
    if [ -z "${file}" ]; then
      flunk "Unable to list the files of fixture directory '${dir}'."
      return 1
    fi

    file="${file#./}"

    case "${file}" in
      *$'\n'*)
        flunk "Fixture file name '${file}' contains a newline, which a marker line cannot hold."
        return 1
        ;;
    esac

    files+=("${file}")
  done < <({ cd "${dir}" && find . -type f -print0; } || printf '\0')

  [ "${#files[@]}" -gt 0 ] || return 0

  printf '%s\n' "${files[@]}" | LC_ALL=C sort
}

##
# Validates that a path is one an archive may name.
#
# Arguments:
#   1. path: Path to validate, relative to the fixture directory.
##
_fixture_validate_path() {
  local path="${1}"

  case "${path}" in
    /*)
      flunk "Fixture path '${path}' is absolute, but must be relative to the fixture directory."
      return 1
      ;;
    */)
      flunk "Fixture path '${path}' names a directory, but must name a file."
      return 1
      ;;
  esac

  case "/${path}/" in
    */../*)
      flunk "Fixture path '${path}' escapes the fixture directory."
      return 1
      ;;
    */./*)
      flunk "Fixture path '${path}' contains a '.' component, but must be a plain relative path."
      return 1
      ;;
    *//*)
      flunk "Fixture path '${path}' contains an empty component, but must be a plain relative path."
      return 1
      ;;
  esac

  return 0
}

##
# Validates that no component of a path below a directory is a symlink.
#
# A path is validated against what is already on disk, rather than against the
# archive, because a symlink left by an earlier fixture or by the code under
# test would send the write outside the directory.
#
# Arguments:
#   1. dir: Directory the path is relative to.
#   2. path: Path to walk.
##
_fixture_validate_target() {
  local dir="${1}"
  local path="${2}"

  local remainder="${path}"
  local walked="${dir}"
  local component

  while [ -n "${remainder}" ]; do
    component="${remainder%%/*}"

    if [ "${component}" = "${remainder}" ]; then
      remainder=""
    else
      remainder="${remainder#*/}"
    fi

    walked="${walked}/${component}"

    if [ -L "${walked}" ]; then
      flunk "Fixture path '${path}' leads through the symlink '${walked}'."
      return 1
    fi
  done

  return 0
}

##
# Reports whether a newline-delimited list holds a path.
#
# The list is matched as text rather than held as an array, so that a path of
# '@' or '*' stays an ordinary value instead of becoming a subscript.
#
# Arguments:
#   1. list: Newline-delimited list, opened and closed by a newline.
#   2. path: Path to look for.
#
# Returns:
#   0 when the list holds the path, 1 when it does not.
##
_fixture_list_holds() {
  local list="${1}"
  local path="${2}"

  case "${list}" in
    *$'\n'"${path}"$'\n'*)
      return 0
      ;;
  esac

  return 1
}
