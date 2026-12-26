#!/usr/bin/env bats
#
# Tests for GitHub workflows.
#

load _test_helper

WORKFLOWS_DIR="${BATS_TEST_DIRNAME}/../.github/workflows"

# The built assets as the release step compares them: digest, then name.
BUILT_ASSETS=$'sha256:aaa  example.sha256\nsha256:bbb  example.tgz'

##
# Prints the script of a workflow step.
#
# Arguments:
#   1. file: Workflow file name.
#   2. step: Name of the step.
##
workflow_step_script() {
  awk -v step="      - name: ${2}" '
    $0 == step { found = 1; next }
    found && /^      - name: / { exit }
    found && inside && $0 != "" && !/^          / { exit }
    found && inside { print substr($0, 11) }
    found && /^        run: \|$/ { inside = 1 }
  ' "${WORKFLOWS_DIR}/${1}"
}

##
# Prints a job of a workflow.
#
# Arguments:
#   1. file: Workflow file name.
#   2. job: Key of the job.
##
workflow_job() {
  awk -v job="  ${2}:" '
    $0 == job { found = 1; print; next }
    found && /^  [^ ]/ { exit }
    found { print }
  ' "${WORKFLOWS_DIR}/${1}"
}

##
# Runs the script of a workflow step the way the runner does.
#
# Arguments:
#   1. file: Workflow file name.
#   2. step: Name of the step.
##
workflow_step_run() {
  workflow_step_script "${1}" "${2}" >"${BATS_TEST_TMPDIR}/step.sh"
  assert_file_not_empty "${BATS_TEST_TMPDIR}/step.sh"
  run bash -e "${BATS_TEST_TMPDIR}/step.sh"
}

##
# Prepares a package and the environment of the step that publishes it.
##
prepare_npm_publish() {
  mkdir -p "${BATS_TEST_TMPDIR}/work/.package" "${BATS_TEST_TMPDIR}/package"
  printf '{"name": "example", "version": "1.2.3"}\n' >"${BATS_TEST_TMPDIR}/package/package.json"
  tar -czf "${BATS_TEST_TMPDIR}/work/.package/example-1.2.3.tgz" -C "${BATS_TEST_TMPDIR}" package
  cd "${BATS_TEST_TMPDIR}/work" || return 1

  export PRIVATE_REPOSITORY="false"
  export TAG="1.2.3"
  export RUNNER_TEMP="${BATS_TEST_TMPDIR}"

  # The options of 'base64' and the presence of 'openssl' differ by platform.
  mock_command "openssl" >/dev/null
  mock_set_output "$(mock_command "base64")" "BUILT"
}

##
# Prepares the assets and the environment of the step that publishes a release.
#
# Arguments:
#   1. before: Names of the draft's assets before the upload.
#   2. after: Digests and names of the draft's assets after the upload.
#   3. notes: Notes that GitHub generates because there is no draft. Optional.
##
prepare_release_publish() {
  mkdir -p "${BATS_TEST_TMPDIR}/work/.release"
  touch "${BATS_TEST_TMPDIR}/work/.release/example.sha256" "${BATS_TEST_TMPDIR}/work/.release/example.tgz"
  cd "${BATS_TEST_TMPDIR}/work" || return 1

  export GH_REPO="example/example"
  export TAG="1.2.3"
  export GITHUB_SHA="abc123"
  export RUNNER_TEMP="${BATS_TEST_TMPDIR}"
  export ASSETS_BEFORE="${1}"
  export ASSETS_AFTER="${2}"
  export NOTES="${3-}"

  # The presence and the output format of 'sha256sum' differ by platform.
  mock_set_output "$(mock_command "sha256sum")" $'aaa  example.sha256\nbbb  example.tgz'

  # shellcheck disable=SC2016
  mock_set_side_effect "$(mock_command "gh")" '
    case "$*" in
      *"--json isDraft"*) [ -z "${NOTES}" ] || exit 1; echo "draft" ;;
      *"/releases/generate-notes "*) printf "%s\n" "${NOTES}" ;;
      "release create "*) cp "${RUNNER_TEMP}/notes.md" "${RUNNER_TEMP}/draft.md" ;;
      *"--json body"*) [ ! -f "${RUNNER_TEMP}/draft.md" ] || cat "${RUNNER_TEMP}/draft.md" ;;
      *"--json assets"*)
        if [ -f "${RUNNER_TEMP}/uploaded" ]; then
          printf "%s\n" "${ASSETS_AFTER}"
        else
          printf "%s\n" "${ASSETS_BEFORE}"
        fi
        ;;
      "release upload "*) touch "${RUNNER_TEMP}/uploaded" ;;
      *"/commits/refs/tags/${TAG} "*) echo "${GITHUB_SHA}" ;;
    esac
  '
}

@test "Every workflow drops the default permissions" {
  local file

  for file in "${WORKFLOWS_DIR}"/*.yml; do
    assert_file_contains_case "${file}" $'\npermissions: {}\n'
  done
}

@test "Every action is pinned to a commit" {
  local file
  local line

  for file in "${WORKFLOWS_DIR}"/*.yml; do
    while IFS= read -r line; do
      case "${line}" in
        *' uses: '*) assert_string_matches_case "${line}" ' uses: [^@ ]+@[0-9a-f]{40}( |$)' ;;
      esac
    done <"${file}"
  done
}

@test "Test jobs hold no write permission" {
  local job

  for job in test-shell test-shell-alpine; do
    run workflow_job "test-shell.yml" "${job}"
    assert_success
    assert_output_contains_case "contents: read"
    assert_output_not_contains_case ": write"
  done
}

@test "The coverage comment job runs no code of the branch" {
  run workflow_job "test-shell.yml" "coverage-comment"
  assert_success
  assert_output_contains_case "pull-requests: write"
  assert_output_not_contains_case "actions/checkout"
  assert_output_not_contains_case " run:"
}

@test "Jobs with a write permission skip dependency update branches" {
  local condition="!startsWith(github.head_ref, 'deps/')"

  run workflow_job "test-shell.yml" "coverage-comment"
  assert_success
  assert_output_contains_case "${condition}"

  run workflow_job "assign-author.yml" "assign-author"
  assert_success
  assert_output_contains_case "${condition}"
}

@test "The Codecov token is not in a job that runs code of the branch" {
  run workflow_job "test-shell.yml" "test-shell"
  assert_success
  assert_output_not_contains_case "secrets."

  run workflow_job "test-shell.yml" "coverage-upload"
  assert_success
  assert_output_contains_case "secrets.CODECOV_TOKEN"
  assert_output_not_contains_case " run:"
  assert_output_not_contains_case ": write"
}

@test "Scorecard runs only after its image is verified" {
  run workflow_job "audit.yml" "audit"
  assert_success
  assert_output_contains_case "needs: verify-scorecard"

  mkdir -p "${BATS_TEST_TMPDIR}/work/.github/workflows"
  cp "${WORKFLOWS_DIR}/audit.yml" "${BATS_TEST_TMPDIR}/work/.github/workflows/audit.yml"
  cd "${BATS_TEST_TMPDIR}/work"

  local mock_gh
  mock_gh="$(mock_command "gh")"
  mock_set_output "${mock_gh}" $'runs:\n  using: "docker"\n  image: "docker://ghcr.io/example/image:v1"' 1
  mock_set_status "${mock_gh}" 1 2

  workflow_step_run "audit.yml" "Verify the image of the Scorecard action"
  assert_failure

  run mock_get_call_args "${mock_gh}" 2
  assert_success
  assert_output_matches_case '^attestation verify oci://ghcr.io/example/image:v1 .* --source-digest [0-9a-f]{40}$'
}

@test "Documentation runs no script straight from a download" {
  local file

  for file in AGENTS.md CONTRIBUTING.md README.md RELEASING.md; do
    assert_file_not_matches "${BATS_TEST_DIRNAME}/../${file}" $'(curl|wget)[^\n]*\\|[^\n]*sh'
  done
}

@test "Downloaded tools have exact versions" {
  assert_file_matches_case "${WORKFLOWS_DIR}/update-dependencies.yml" 'renovate-version: [0-9.]+@sha256:[0-9a-f]{64}'
  assert_file_matches_case "${WORKFLOWS_DIR}/test-shell.yml" ' version: v[0-9]+\.[0-9]+\.[0-9]+'

  assert_file_matches_case "${WORKFLOWS_DIR}/release-nodejs.yml" 'node-version: [0-9]+\.[0-9]+\.[0-9]+'
  assert_file_not_matches_case "${WORKFLOWS_DIR}/release-nodejs.yml" $'node-version: [0-9]+\n'
}

@test "Linters are installed only when their checksums match" {
  mkdir -p "${BATS_TEST_TMPDIR}/work"
  cd "${BATS_TEST_TMPDIR}/work"

  export RUNNER_TEMP="${BATS_TEST_TMPDIR}"
  export GITHUB_PATH="${BATS_TEST_TMPDIR}/path"
  export SHELLCHECK_VERSION="1.0.0" SHELLCHECK_SHA256="aaa"
  export SHFMT_VERSION="2.0.0" SHFMT_SHA256="bbb"

  mock_command "curl" >/dev/null
  mock_command "tar" >/dev/null
  mock_set_status "$(mock_command "sha256sum")" 1

  workflow_step_run "test-shell.yml" "Install linters"
  assert_failure

  mock_assert_call_count "sha256sum" 1
  mock_assert_not_called "tar"
  assert_file_not_exists "${GITHUB_PATH}"
}

@test "Pull request titles are escaped in the release notes" {
  local config="${BATS_TEST_DIRNAME}/../.github/release-drafter.yml"
  local escapes
  local char

  escapes="$(grep '^change-title-escapes:' "${config}")"
  escapes="${escapes#change-title-escapes: }"

  for char in '\<' '*' '_' '&' '[' '@' '`' ':' '.'; do
    assert_string_contains_case "${escapes}" "${char}"
  done
}

@test "Change lines in the release notes hold no raw Git author names" {
  local config="${BATS_TEST_DIRNAME}/../.github/release-drafter.yml"

  # '$CHANGE_AUTHORS' includes the Git names of co-authors in every template,
  # and '$CHANGE_AUTHOR' is a Git name only for a commit.
  run grep -E '^(change|commit|pr)-template:' "${config}"
  assert_success
  assert_output_contains_case "commit-template:"
  assert_output_not_contains_case "\$CHANGE_AUTHORS"

  run grep '^commit-template:' "${config}"
  assert_success
  assert_output_not_contains_case "AUTHOR"
}

@test "Publish to npm accepts an existing version that matches the package" {
  prepare_npm_publish

  local mock_npm
  mock_npm="$(mock_command "npm")"
  mock_set_output "${mock_npm}" "1.2.3" 1
  mock_set_output "${mock_npm}" "sha512-BUILT" 2

  workflow_step_run "release-nodejs.yml" "Publish to npm"
  assert_success
  assert_output_contains_case "example@1.2.3 is already on npm."
  mock_assert_call_count "npm" 2
}

@test "Publish to npm rejects an existing version that differs from the package" {
  prepare_npm_publish

  local mock_npm
  mock_npm="$(mock_command "npm")"
  mock_set_output "${mock_npm}" "1.2.3" 1
  mock_set_output "${mock_npm}" "sha512-OTHER" 2

  workflow_step_run "release-nodejs.yml" "Publish to npm"
  assert_failure
  assert_output_contains_case "has integrity sha512-OTHER, not sha512-BUILT"
  mock_assert_call_count "npm" 2
}

@test "Publish the release removes the assets that the run did not build" {
  prepare_release_publish $'example.tgz\nother file.zip' "${BUILT_ASSETS}"

  workflow_step_run "release-nodejs.yml" "Publish the release"
  assert_success

  run mock_log_print
  assert_success
  assert_output_contains_case "gh 'release' 'delete-asset' '1.2.3' 'other file.zip' '--yes'"
  assert_output_not_contains_case "'delete-asset' '1.2.3' 'example.tgz'"
  assert_output_contains_case "'--draft=false'"
}

@test "Publish the release escapes the titles in generated notes" {
  # shellcheck disable=SC2016
  prepare_release_publish "" "${BUILT_ASSETS}" '## Changes
* Fixed [a](b.c) by @x in <y> & `z`\ by @author[bot] in https://github.com/example/example/pull/1

**Full Changelog**: https://github.com/example/example/compare/1.2.2...1.2.3'

  workflow_step_run "release-nodejs.yml" "Publish the release"
  assert_success

  # shellcheck disable=SC2016
  assert_equal '## Changes
* Fixed \[a](b\.c) by \@x in \<y> \& \`z\`\\ by @author[bot] in https://github.com/example/example/pull/1

**Full Changelog**: https://github.com/example/example/compare/1.2.2...1.2.3' "$(cat "${BATS_TEST_TMPDIR}/draft.md")"
  assert_files_equal "${BATS_TEST_TMPDIR}/draft.md" "${BATS_TEST_TMPDIR}/notes.md"
}

@test "Publish the release waits a limited time and only for runs of a push" {
  local job
  job="$(workflow_job "release-nodejs.yml" "publish")"

  assert_string_matches_case "${job}" $'\n    timeout-minutes: [0-9]+\n'
  assert_string_contains_case "${job}" "gh run list --workflow draft-release-notes.yml --event push "
  assert_string_contains_case "${job}" "timeout 600 gh run watch "
}

@test "The release looks its tag up as a tag" {
  export GH_REPO="example/example"
  export TAG="1.2.3"
  export GITHUB_SHA="abc123"

  # shellcheck disable=SC2016
  mock_set_side_effect "$(mock_command "gh")" '
    case "$*" in
      *"/commits/refs/tags/${TAG} "*) echo "abc123" ;;
      *) echo "branch" ;;
    esac
  '

  # The build job has a step of the same name before this one.
  workflow_job "release-nodejs.yml" "publish" >"${BATS_TEST_TMPDIR}/publish.yml"
  WORKFLOWS_DIR="${BATS_TEST_TMPDIR}"
  workflow_step_run "publish.yml" "Check release tag"
  assert_success
}

@test "Publish the release stops when the draft holds another asset" {
  prepare_release_publish "" "${BUILT_ASSETS}"$'\nsha256:ccc  other.zip'

  workflow_step_run "release-nodejs.yml" "Publish the release"
  assert_failure
  assert_output_contains_case "are not the files this run built."

  run mock_log_print
  assert_success
  assert_output_not_contains_case "'--draft=false'"
}

@test "Publish the release stops when an asset of the draft was replaced" {
  prepare_release_publish "" $'sha256:aaa  example.sha256\nsha256:ccc  example.tgz'

  workflow_step_run "release-nodejs.yml" "Publish the release"
  assert_failure
  assert_output_contains_case "are not the files this run built."

  run mock_log_print
  assert_success
  assert_output_not_contains_case "'--draft=false'"
}

@test "Scorecard runs on a push only for the default branch" {
  local job

  for job in verify-scorecard audit; do
    run workflow_job "audit.yml" "${job}"
    assert_success
    assert_output_contains_case "(github.event_name != 'push' || github.ref_name == github.event.repository.default_branch)"
  done
}
