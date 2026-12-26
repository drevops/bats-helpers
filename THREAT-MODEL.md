# Threat model: BATS helpers
<!-- threat-model-format: 1 -->

## System

BATS helpers is a Bash library of assertions, mocks, fixtures and runners for BATS tests. It ships as the npm package `@drevops/bats-helpers`.
A consumer sources `load.bash` into their own test shell, on a developer machine or a CI runner. The library runs with the privileges of whoever runs the tests.
It has no network service and no user accounts.
The package ships `src/`, `load.bash`, `docs/` and `MIGRATION.md`. The workflows in `.github/` stay out of the package, but they build, sign and publish every release.

## Principals

- P1 Pull request author: anyone who opens a pull request, including from a fork. Controls: branch code, branch names and pull request titles. Trusted for: nothing until a maintainer merges the change.
- P2 Upstream publisher: the owner of an action, container image, npm package or tool that CI downloads. Controls: the content behind a version tag. Trusted for: the exact version a maintainer pinned (assumed).
- P3 Code under test: the scripts a consumer runs through the library. Controls: command arguments, output, environment variables and files in the test directory. Trusted for: running with the tester's privileges, but not for choosing what the library runs (assumed).
- P4 Test author: the consumer who writes the tests. Controls: every argument of the public API, `STEPS`, `TEST_CASES`, `SCRIPT_FILE` and the `BATS_HELPERS_*` variables. Trusted for: running any code in the test shell.
- P5 Maintainer: a person who can merge to `main` and push tags. Trusted for: releases (assumed).

## Assets

- A1 Published package: an attacker who changes it runs code on every consumer's machine and CI runner.
- A2 Release credentials: an attacker with the GPG signing key and the workflow's npm and attestation identity publishes a release that verifies.
- A3 Repository write access: an attacker with a CI token changes contents, pull requests or code scanning results.
- A4 Tester's files and shell: an attacker reads or changes the working tree and environment of whoever runs the tests.

## Wanted

- W1 A path that lets a pull request author run code with write tokens or release secrets. Where: S1, S2. Why: it reaches every consumer (assumed).
- W2 A release published from a commit outside the default branch, or with assets that don't match the tag. Where: S2. Why: consumers trust the signature and the attestation (assumed).
- W3 CI running a dependency that isn't pinned to immutable content. Where: S1, S2. Why: a moved tag changes the code without a review (assumed).
- W4 Data from the code under test, such as arguments, output or filenames, run as shell code by the library. Where: S3, S5. Why: only the test author chooses what runs (assumed).
- W5 A write or delete outside the directory that the test author named. Where: S4. Why: it destroys the tester's files (assumed).

## Not wanted

## Validation

- V1 A workflow finding names the event that triggers it, the principal that causes the event, and the token or secret it reaches.
- V2 A library finding shows the input, the principal that controls it, and the statement that runs it or writes the file.
- V3 To reproduce a library finding, run `npm ci --ignore-scripts` in `tests/`, then run a test file with `./tests/node_modules/.bin/bats`.

## Surfaces

### S1 Continuous integration

- paths: `.github/workflows/test-shell.yml`, `.github/workflows/audit.yml`, `.github/workflows/assign-author.yml`, `.github/workflows/update-dependencies.yml`, `tests/package-lock.json`, `tests/lowest/package-lock.json`, `renovate.json`, `.npmrc`
- reached by: P1, P2
- input: branch code that runs as tests, the coverage report that this code writes and other jobs upload, pull request metadata, and downloaded actions, images, packages and the kcov source
- invariants:
  - I1 Every workflow sets `permissions: {}` and each job grants only what it uses. Enforced: `.github/workflows/*.yml` `permissions`.
  - I2 Pull request code runs under the `pull_request` event, never `pull_request_target`. Enforced: `.github/workflows/test-shell.yml` `on`.
  - I3 Every action and the kcov source are pinned to a full commit SHA. The Alpine and Renovate images are pinned to a digest, and the linters to a checksum. The Scorecard action selects its image by tag, so an attestation of the pinned commit is verified first. Enforced: `.github/workflows/*.yml` `uses` and `image`, `.github/workflows/test-shell.yml` `KCOV_COMMIT` and `Install linters`, `.github/workflows/update-dependencies.yml` `renovate-version`, `.github/workflows/audit.yml` `verify-scorecard`.
  - I4 Test dependencies come from a committed lockfile and install without lifecycle scripts. Enforced: `.github/workflows/test-shell.yml` `npm ci --ignore-scripts`.
  - I5 Checkout keeps its token out of the working tree. Enforced: `.github/workflows/test-shell.yml` `persist-credentials: false`.
  - I6 Only a manually started workflow uses the Renovate token. Enforced: `.github/workflows/update-dependencies.yml` `workflow_dispatch`.
  - I50 A job that runs branch code holds no write permission and no secret, and a job that writes to pull requests skips `deps/` branches. Enforced: `.github/workflows/test-shell.yml` `test-shell`, `coverage-upload` and `coverage-comment`, `.github/workflows/assign-author.yml` `if`.
- sinks: running branch code, building kcov from source with `sudo make install`, writing pull request comments

### S2 Release

- paths: `.github/workflows/release-nodejs.yml`, `.github/workflows/draft-release-notes.yml`, `.github/release-drafter.yml`, `package.json`
- reached by: P1, P2, P5
- input: the pushed tag, the merged code, the titles of merged pull requests and the headlines of commits pushed without one
- invariants:
  - I7 A release tag is a version, equals the version in `package.json` and points to a commit on the default branch. Enforced: `.github/workflows/release-nodejs.yml` `Check release tag` in the `build` job.
  - I8 The tag still points to the built commit when the publish job starts and again before the GitHub release is published. The lookup never matches a branch of the same name. Enforced: `.github/workflows/release-nodejs.yml` `Check release tag` and `Publish the release` in the `publish` job.
  - I9 Only the job that uses the `release` environment reads the signing key. Enforced: `.github/workflows/release-nodejs.yml` `environment: release`.
  - I10 Before anything is published, the checksum signature verifies against the key that keys.openpgp.org confirms for the signing address. Enforced: `.github/workflows/release-nodejs.yml` `Sign checksums`.
  - I11 Packing and publishing run no package lifecycle scripts. Enforced: `.github/workflows/release-nodejs.yml` `--ignore-scripts`.
  - I12 npm publishing uses trusted publishing, so no npm token is stored. Enforced: `.github/workflows/release-nodejs.yml` `id-token: write`.
  - I13 Pull request titles are escaped before they enter the release notes, both in the draft of Release Drafter and in the notes that GitHub generates when there is no draft, before a draft holds them. Release Drafter escapes commit headlines the same way. Enforced: `.github/release-drafter.yml` `change-title-escapes`, `.github/workflows/release-nodejs.yml` `Publish the release`.
  - I51 A version that is already on npm stops the release unless its integrity matches the built package. Enforced: `.github/workflows/release-nodejs.yml` `Publish to npm`.
  - I58 The publish job waits only for runs that a push started, and for a limited time. Enforced: `.github/workflows/release-nodejs.yml` `Publish the release` and `timeout-minutes`.
  - I52 The GitHub release is published only when the name and SHA-256 digest of every asset match the files that the run built. Enforced: `.github/workflows/release-nodejs.yml` `Publish the release`.
- sinks: `npm publish`, `gh release upload`, `gh release edit`, GPG signing

### S3 Mocks and steps

- paths: `src/mock.bash`, `src/steps.bash`
- reached by: P3, P4
- input: P3 controls the arguments, environment and STDIN of each mocked call. A recording mock replays that STDIN to its side effect or forwarded command. The arguments and environment of a call select its response. P3 also controls the command lines of its own processes, so it can make one look like the harness and avoid being stopped; the rejected call still fails and is recorded. P4 controls mock names, names of mocked functions, responses (exit status, output and STDERR text), side effects and `STEPS`. Child Bash processes inherit the wrapper of a mocked function.
- invariants:
  - I14 Paths written into a generated mock are quoted for the shell. Enforced: `src/mock.bash` `_mock_write`.
  - I15 Each argument in the call log is quoted, with its line breaks escaped. Enforced: `src/mock.bash` `_mock_log_quote`.
  - I16 A mock sources only the side effect that the test author registered. Enforced: `src/mock.bash` `_mock_response_file`.
  - I21 The mock directory is created with mode 700, and its creation fails when it already exists. Enforced: `src/mock.bash` `_mock_prepare_tmp`.
  - I22 A mock writes the records of a call, including its STDIN, under umask 077. Enforced: `src/mock.bash` `_mock_write`.
  - I30 The name of a mocked function matches a fixed character set, and the mock path is quoted, before either enters the wrapper code. Enforced: `src/mock.bash` `_mock_function_validate` and `_mock_function_replace`.
  - I31 The variable that receives the path of a function's mock is a plain identifier, so assigning it never evaluates an array subscript. Enforced: `src/mock.bash` `mock_function`.
  - I37 The name of a constrained variable is a plain identifier, so reading it never evaluates an array subscript. Enforced: `src/mock.bash` `mock_spec_env`.
  - I39 Each recorded argument in suggested code is quoted as 1 Bash word on 1 line. Enforced: `src/mock.bash` `_mock_suggest_quote`.
  - I40 A recorded argument can't add a status, output or side effect to a suggested step. Its `#` is escaped, and arguments that the step runner can't read back become `*`. Enforced: `src/mock.bash` `_mock_suggest_step_args`.
  - I41 A mock that stops the script under test signals only its own ancestors below the first BATS or `src/tui.py` process, and signals nothing when no ancestor is one. Enforced: `src/mock.bash` `_mock_strict_stop`.
  - I56 The name of a denied command enters the sandbox report quoted as 1 Bash word on 1 line. Enforced: `src/mock.bash` `_mock_sandbox_deny`.
  - I59 A counter in the mock directory enters Bash arithmetic only when it holds nothing but digits. Enforced: `src/mock.bash` `_mock_counter_read`.
  - I63 Each call of a mock has records of its own, also when calls run at the same time. Enforced: `src/mock.bash` `_mock_call_reserve`.
  - I61 A recorded environment is sourced only in a process of its own, never in the test shell. Enforced: `src/mock.bash` `mock_get_call_env`.
  - I53 The shim of an allowed command replaces a symlink at its path, and never writes through it. Enforced: `src/mock.bash` `mock_sandbox_allow`.
- sinks: Bash code that `mock_log_suggest` prints for the test author to paste, `source` of side effect files, `source` of recorded environments in `mock_get_call_env` and in `_mock_env_read`, which runs in the process of the mock, `source` of the wrapper in `_mock_function_replace`, `source` of the saved definition in `mock_function_restore`, `rm -rf` of the mock directory, `kill` in `_mock_strict_stop`

### S4 Files and fixtures

- paths: `src/fixture.bash`, `src/file.bash`, `src/env.bash`, `src/assert.file.bash`, `src/assert.git.bash`, `src/assert.snapshot.bash`
- reached by: P3, P4
- input: P4 controls directory names, archives, `path=content` pairs, expressions, snapshot names, update mode and the names of the variables to keep. P3 controls the values compared with snapshots, and the files and symlinks already in a directory with their mode, size, owner and target, which assertions only compare and report. `assert_file_mode` compares every permission bit, including group and other write, setuid, setgid and sticky.
- invariants:
  - I17 A fixture archive names only relative paths without `..`, `.` or empty components. Enforced: `src/fixture.bash` `_fixture_validate_path`.
  - I18 A fixture file is never written through a symlink below the fixture directory. Enforced: `src/fixture.bash` `_fixture_validate_target`.
  - I19 A backup path never contains a parent directory reference. Enforced: `src/file.bash` `file_backup_path`.
  - I23 Before a backup creates a directory or a file, every component of its path below the backup root is absent, or is owned by the current user and isn't a symlink. Enforced: `src/file.bash` `_file_validate_backup`.
  - I55 A file to add a variable to or to restore is never a symlink. Enforced: `src/file.bash` `_file_validate_target`.
  - I24 A backup is always a new file, created under umask 077, so a link at its path is replaced and its target stays unchanged. Enforced: `src/file.bash` `_file_write_backup`.
  - I62 A file is restored only from an open backup that belongs to the current user. Enforced: `src/file.bash` `file_restore`.
  - I25 Git assertions run with the repository's file system monitor, hooks and fetching of missing objects turned off. Content filters that the repository configures still run. Enforced: `src/assert.git.bash` `_git_run`.
  - I26 `assert_dirs_equal` compares symlinks by target, rejects special files, and fails when it can't list a directory. Enforced: `src/assert.file.bash` `_file_dirs_equal_one_way`.
  - I64 A file content assertion fails unless its path is a regular file, and a directory content assertion fails unless its path is a directory. Both rules hold for the negated forms too. Enforced: `src/assert.file.bash` `_file_assert_match`, `_file_assert_dir_match`.
  - I42 A git fixture writes only to the repository of the directory it names, never to one in a parent directory, in an inherited `GIT_DIR` or behind a `.git` file, a `commondir` file, a reference storage location or a symlink at or below `.git`. Enforced: `src/fixture.bash` `_fixture_git`.
  - I43 A git fixture runs no hook, content filter or signing program that the repository or one nested in it names, and fetches no objects. This covers hook files and hooks in the git configuration. Enforced: `src/fixture.bash` `_fixture_git`.
  - I32 A snapshot is written only in update mode, below `__snapshots__` beside the test file, and never through a symlink there. Enforced: `src/assert.snapshot.bash` `_snapshot_write`.
  - I33 The record of the snapshots a test used is read or appended to only when it is absent, or is owned by the current user and isn't a symlink. Enforced: `src/assert.snapshot.bash` `_snapshot_assert`.
  - I34 The directory of an isolated environment is created with mode 700 at a fixed path below the test sandbox, and a symlink in its place is removed, not followed. Enforced: `src/env.bash` `_env_prepare_dir`.
- sinks: `rm -rf` in `fixture_prepare_dir` and `_env_prepare_dir`, file writes in `_fixture_write_files`, `_snapshot_write` and `_snapshot_mark_used`, `git add` and `git commit` in `fixture_create_commit`, sourcing `./.env` and `eval` in `file_read_env`

### S5 Runners and cleanup

- paths: `load.bash`, `src/cleanup.bash`, `src/tui.bash`, `src/tui.py`, `src/retry.bash`, `src/process.bash`, `src/script.bash`, `src/skip.bash`, `src/dataprovider.bash`, `src/assert.assertion.bash`, `src/assert.base.bash`, `src/assert.command.bash`, `src/assert.json.bash`, `src/assert.line.bash`, `src/assert.number.bash`, `src/assert.string.bash`, `src/assert.template.bash`, `src/assert.variable.bash`
- reached by: P3, P4
- input: P4 controls the commands to run, the custom assertions to test, answers, templates with their patterns, test cases with their expected values and exit statuses, the functions to load from a script, the function a leak assertion calls, the names of the commands and platforms a test requires, and the names of the variables under a variable, array or leak assertion with the elements, keys and lengths to expect. P3 controls the text of that script, the text of a script whose commands are listed with the names that its comments declare, the output and exit status that assertions read, the values, keys and elements of those variables, the names and values of every shell variable that a leak assertion compares, the escape sequences that `string_strip_ansi` and `output_strip_ansi` parse, the terminal output that decides when an answer is typed, and the state files of a background process, which name the process group to signal.
- invariants:
  - I20 Each cleanup command is stored with shell quoting, so its arguments run as they were registered. Enforced: `src/cleanup.bash` `cleanup_register`.
  - I27 The cleanup registry is appended to or evaluated only when it is absent, or is owned by the current user and isn't a symlink. Before evaluation, the opened file is checked too. Enforced: `src/cleanup.bash` `_cleanup_validate_registry`, `cleanup_run`.
  - I57 A registry line is evaluated only when its signature matches a key that is never exported. Enforced: `src/cleanup.bash` `cleanup_run`, `_cleanup_sign`.
  - I28 The cleanup registry is created under umask 077. Enforced: `src/cleanup.bash` `cleanup_register`.
  - I29 ASCII control characters other than newline and tab are made visible in report values and in messages passed to `flunk` as arguments. Enforced: `src/assert.base.bash` `_report_escape_control`.
  - I44 A JSON path enters a `jq` program only when it matches a grammar of keys and indexes, which excludes string interpolation. Enforced: `src/assert.json.bash` `_json_validate_path`.
  - I45 A process name can't leave the process directory of the test, which is created under umask 077. The directory is used only when it is absent, or is owned by the current user and isn't a symlink. Enforced: `src/process.bash` `_process_dir`, `process_start`.
  - I35 A value under a number assertion enters Bash arithmetic only when it holds nothing but a sign, digits and 1 dot, so it's never evaluated as an expression. Enforced: `src/assert.number.bash` `_number_normalize`.
  - I36 Only the name of an array under an array or leak assertion enters `eval`, after it is checked to be a plain identifier, so keys and elements never run as code. Enforced: `src/assert.variable.bash` `_variable_validate_name`, `_array_load`.
  - I46 Loading functions from a script evaluates only the definitions of the named functions, and Bash parses the rest without running it. Enforced: `src/script.bash` `_script_read_definition`, `_script_parse`.
  - I38 The name of a function to load matches a fixed character set. Enforced: `src/script.bash` `script_load_functions`.
  - I47 A key name matches a fixed set, and any other answer is typed as literal bytes. Enforced: `src/tui.bash` `_tui_add_keys`.
  - I48 The process group of a pseudo-terminal command is signalled only before its leader is reaped, so a reused group is never signalled. Enforced: `src/tui.py` `terminate`.
  - I49 Listing the commands of a script never runs its text. Bash parses it under `set -n`, which a loaded function called `set` can't replace, and the reader handles it only as strings. Enforced: `src/script.bash` `_script_parse`, `_script_read_lines`.
  - I60 The state files of an interactive script and of a background process are created anew, and never written through a symlink. Enforced: `src/tui.bash` `tui_run` and `_tui_exec`, `src/tui.py` `main`, `src/process.bash` `_process_record`.
  - I54 The fields of a pseudo-terminal report enter Bash arithmetic only when they hold nothing but digits. Enforced: `src/tui.bash` `tui_run_pty`.
  - I64 An exit status assertion fails when `status` is unset, empty or holds a character that isn't a digit. Enforced: `src/assert.command.bash` `_command_assert_status_captured`.
- sinks: command names that `script_list_commands` prints as the script spells them, which can hold slashes, `..` and glob characters, `eval` in `cleanup_run`, `eval` in `_array_load`, `source` of the loaded definitions in `script_load_functions`, indirect expansion in `_variable_is_set`, running `SCRIPT_FILE` and stopping its processes in `_tui_exec` and `src/tui.py`, SIGKILL in `_tui_end_group` to the process group of a script that was already reaped, after a check that the group still exists, removing and writing the run's report in `BATS_TEST_TMPDIR`, running a command and signalling its process group in `src/process.bash`, `rm -rf` of a process directory in `process_start`

## Global invariants

- G1 `load.bash` sources only files from its own directory. Enforced: `load.bash` `source`.
