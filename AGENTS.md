# AGENTS.md

This file provides guidance to AI agents when working with code in this repository.

## Project Overview

This is a BATS (Bash Automated Testing System) helpers library that provides assertions, mocking, data providers, step runners, and test utilities for Bash shell testing. It's published as `@drevops/bats-helpers` npm package.

## Architecture

### Core Components

- **load.bash**: Central loading point that sources all helper modules
- **src/**: Contains all helper modules:
  - `assert.*.bash`: Various assertion helpers (base, command, string, number, variable, line, file, git, json, snapshot, template, assertion); `assert.line.bash` holds assertions for the individual lines of a captured stream, and `assert.assertion.bash` holds assertions that test a custom assertion
  - `cleanup.bash`: Deferred cleanup that runs once the current test has finished
  - `retry.bash`: Retry runner for conditions that become true shortly
  - `process.bash`: Background processes that run beside a test
  - `file.bash`: File utilities for creating, trimming, backing up and restoring files
  - `script.bash`: Loading of functions from a script, and listing of the commands it refers to, without running the script
  - `env.bash`: Isolation of a test from the environment of the machine
  - `skip.bash`: Skipping of a test when a command or a platform is missing
  - `mock.bash`: Command and function mocking - the mock directory, mock creation, function replacement and restoring, responses, argument specifications, strictness, sandbox mode, the ordered call log and its assertions
  - `steps.bash`: Step runner for sequential command and string assertions
  - `dataprovider.bash`: Data provider utilities for parameterized tests
  - `fixture.bash`: Test fixture management
  - `tui.bash`: Terminal UI testing helpers
  - `tui.py`: Pseudo-terminal driver that `tui_run_pty` runs with Python 3, because Bash can't open a pseudo-terminal. It uses the standard library only, and coverage doesn't include it

### Test Structure

- **tests/**: Contains BATS test files (*.bats) that test each helper module
- **tests/_test_helper.bash**: Common test setup that loads the library and sets up mocking
- **tests/fixtures/**: Test fixture files used by tests
- **tests/package.json**: Pins the bats-core that CI runs the suite with, through its committed lockfile. The root `package-lock.json` is not committed, as in every Scaffold Node.js library
- **tests/lowest/**: Pins the lowest supported bats-core for the CI lowest-dependencies leg. Renovate skips `tests/`, so both pins move by hand

## Development Commands

### Testing
```bash
# Run all tests using BATS
./node_modules/.bin/bats tests/

# Run specific test file
./node_modules/.bin/bats tests/assert.base.bats

# Run tests with verbose output
./node_modules/.bin/bats --verbose-run tests/

# Run tests with timing information
./node_modules/.bin/bats --timing tests/
```

### Maintenance Commands (from README)
```bash
# Install dependencies
npm install

# Lint code (shellcheck + shfmt)
npm run lint

# Fix lint issues automatically
npm run lint-fix

# Run tests
npm run test
```

### Releasing
`RELEASING.md` describes how to release the project: `npm version` and a tag push start `.github/workflows/release-nodejs.yml`, which publishes to npm with provenance and attaches the package tarball, its signed checksum and its attestation to the release. When asked to release a version, follow it. Update it in the same change as any release workflow.

Every job that publishes a release uses the `release` environment, which must accept deployments from version tags only and need a reviewer's approval. Keep it that way in any new or changed release workflow.

### Security Audit
`.github/workflows/audit.yml` runs OpenSSF Scorecard and CodeQL. The results appear under **Security > Code scanning** in the GitHub repository.

### Updating from the Template
The repository infrastructure (CI workflows, release workflow, `.npmrc`, `renovate.json`, `SECURITY.md`, `RELEASING.md`) comes from the [Scaffold](https://github.com/AlexSkrypnyk/scaffold) template. Its `update-consumer-scaffold` skill rebuilds a project from scratch, which this repository's layout does not survive, so port the template's changes file by file instead: generate a fresh Scaffold project in `.artifacts/tmp/` and diff its infrastructure files against these. Generate it with the installer, never by reading the template repository's files, which still carry the installer's markers and every stack's options. Download it with `gh release download --repo AlexSkrypnyk/scaffold --pattern install.sh`, then verify it and run it from an empty directory with the options that match this project:

```bash
gh attestation verify install.sh --repo AlexSkrypnyk/scaffold && bash install.sh --namespace=DrevOps --name=bats-helpers --author="Alex Skrypnyk" --no-php --nodejs --nodejs-library --shell --no-docker --no-docs --windows
```

The generated files differ from this repository where the project needs it: `test-shell.yml` adds the lowest-dependencies and Alpine legs, runs coverage on `ubuntu-24.04`, installs the linters by checksum and uploads and comments the coverage from jobs of their own, `audit.yml` verifies the Scorecard image, `assign-author.yml` skips `deps/` branches, `update-dependencies.yml` exists only in this repository and runs Renovate from a pinned image, `renovate.json` leaves out `ignorePaths` because the `bats` pins in `tests/` move by hand, `release-nodejs.yml` pins the Node.js version, checks the npm package, removes draft assets that the run didn't build and names the workflow whose runs it waits for, `.editorconfig` lists the directories that `shfmt` skips, `release-drafter.yml` escapes `.` in titles and leaves unescaped Git author names out of the change lines, the JavaScript tooling and `test-nodejs.yml` are left out because the project ships no JavaScript, `release-shell.yml` and the step of `release-nodejs.yml` that waits for it are left out because the project has no single-file script to release, `CODEOWNERS` is left out because its generated owner is an organization, which GitHub does not accept as a code owner, the `docs/architecture` page is left out because `docs/` holds 1 page per module, and `.claude/settings.json` is left out because committing it needs `.gitignore` to ignore `.claude/settings.local.json`. Configure the GitHub repository with the same verified installer and `bash install.sh github`, which needs a token in `SCAFFOLD_GITHUB_TOKEN` and accepts `--dry-run`.

## Key Patterns

### Library Loading
Users load the library by creating a `_loader.bash` file:
```bash
export BATS_LIB_PATH="${BATS_TEST_DIRNAME}/../node_modules"
bats_load_library bats-helpers
```

### Function Naming
Bash has no namespaces: every sourced function lands in one global scope shared with the consumer's own helpers, with bats-assert and bats-file, and with every binary on `PATH`. The prefix is the namespace, so a helper is named `<subject>_<verb>` after the module that owns it - `steps_run`, `mock_setup`, `file_trim`, `fixture_prepare_dir`, `string_random`. This matches how bats-core namespaces `bats_*` and bats-support namespaces `batslib_*`.

A leading underscore marks the private surface. A function the API reference and MIGRATION.md do not document is internal: its name opens with an underscore in front of the module prefix - `_mock_log_quote`, `_line_resolve_index`, `_steps_debug` - it is not part of the public API, and it may change or disappear in any release without a deprecation alias. After the underscore the name follows the same scheme as every other, so an internal assertion a module owns reads `_string_assert_match`. The one internal function without the marker is `command_not_found_handle`: Bash mandates that exact name for the lookup-failure handler, so the sandbox defines it as a bare wrapper delegating to `_mock_sandbox_deny`, which carries the marker in its place.

Two exceptions to the subject-first shape:

- **The `assert_*` family** keeps the verb first, because there the verb is already the namespace and it matches bats-assert and bats-file exactly. Shape: `assert_<subject>_<predicate>`, e.g. `assert_file_not_exists`. An assertion a module owns still takes the module's prefix: `mock_assert_call_args`.
- **`flunk` and `format_error`** are bare verbs, mirroring bats-support's `fail`.

The subject naming a helper is what it acts on, not the file it sits in, so the internal helpers behind those two bare verbs read `_report_*` - `_report_decorate`, `_report_diff`, `_report_stack_trace`, `_report_normalize_paths` - even though they live in `src/assert.base.bash`. The failure report is the subject they share.

### Variable Naming
Every variable the library reads from the wider environment carries the `BATS_HELPERS_` prefix, for the same namespace reason as the function prefixes: `load.bash` is sourced into the consumer's test shell, so an unprefixed global would collide silently with the consumer's own. The name after the prefix identifies the module and then the subject - `BATS_HELPERS_STEPS_DEBUG`, `BATS_HELPERS_ASSERT_DIR_EXCLUDE`, `BATS_HELPERS_FIXTURE_EXPORT_CODEBASE_ENABLED`. The mocking modules follow it like every other: `BATS_HELPERS_MOCK_TMPDIR`, `BATS_HELPERS_MOCK_USER`, `BATS_HELPERS_MOCK_STRICT` and `BATS_HELPERS_MOCK_SANDBOX_REPORT`.

`STEPS`, `TEST_CASES` and `SCRIPT_FILE` are the three exceptions and stay unprefixed. They are not environment configuration but the test data itself, written on the lines directly above the call that reads them, so the declaration and its use are read together and a long prefix costs more in daily ergonomics than the collision risk costs in rare confusion. `STEPS` and `TEST_CASES` are arrays declared with `declare -a`; `SCRIPT_FILE` is a scalar path.

A deprecated name is read only when its replacement is unset **or empty**, so exporting the replacement as an empty string falls back rather than taking precedence. Every fallback in the library follows that one rule, except when the replacement is an array: a value test such as `-n "${VAR-}"` reads only element 0, which would fall back wrongly for an array like `('' 'foo')`, so an array-valued fallback tests with `[ -n "${VAR+x}" ]` instead, falling back only when the replacement is unset.

The prefix rule covers what the library provides, not what it consumes - bats-core's own `BATS_TEST_TMPDIR`, `BATS_TEST_DIRNAME` and `BATS_ROOT` keep their names.

A renamed variable is resolved into a local at the top of the function that owns it, preferring the prefixed name and falling back to the old one with a deprecation notice. The chain is written out in full at each site, for the same reason the function aliases are.

### Assertion Functions
All assertion functions follow the pattern of checking conditions and calling `flunk()` with formatted error messages on failure.

### Shell Trace Output
Coverage runs trace every line of the library, and kcov reads only the first line of each trace record. Releases before v44, which a consumer may still run, print the rest into the test log. Bash traces a `[[ ]]` test with its operands expanded and unquoted, so a `[[ ]]` whose pattern holds a newline, or whose operand may span lines, spreads across several trace lines. Test such a value with `case`, whose trace prints the word unexpanded: `case "${value}" in *$'\n'*) ... ;; esac`. `[ ]` is no substitute, since Bash before 5.3 traces a multi-line argument with its line breaks intact. The one exception is `=~` in `string_match`, which has no `case` equivalent. Each module's tests guard this with `trace_run` and `assert_trace_single_line` from `tests/_test_helper.bash`.

### Match Modes
A match mode is chosen by picking the assertion, never by passing an option or setting a variable. Every combination of the three axes has its own name, so a call site says what it compares without a reader having to resolve a flag: the verb says how the needle is read (`contains`, `starts_with`, `ends_with`, `matches`, `matches_format`), the `not_` prefix negates, and the `_case` suffix matches case-sensitively. Absent that suffix the match ignores case. The mock argument matchers speak the same vocabulary: `starts_with`, `ends_with`, `contains` and `matches` ignore case and take the same `_case` suffix, while `equals` compares exactly and `present` reads no needle, so neither takes it.

Options were considered and rejected: an assertion argument is then either a needle or a flag depending on its spelling, which costs an escape hatch, and a needle such as `--verbose` stops being a plain string. Naming every cell trades a larger surface for a call site that cannot be misread.

The cost of that trade is 100 near-identical wrappers, so none of them holds logic. `_string_assert_match` in `src/assert.string.bash` matches and builds the failure report; `_command_assert_match` resolves a needle that may come from STDIN and `_file_assert_match` resolves one from disk, then both delegate to it. Every assertion delegating there is a single line passing its subject, anchor, polarity, mode and case sensitivity as literals, in that order; the `stderr` ones first call `assert_stderr_captured`. The subject - `string`, `output`, `stderr`, `file` or `report` - is what the failure reports under, so a delegated assertion fails as `Output`, `Stderr`, `File` or `Report` rather than as `String`, and the file family names the path as a `file` row with the matched contents under `contents`. The directory content family carries the same mode and case axes through its own engine: each of its eight assertions is a single line passing polarity, mode and case to `_file_assert_dir_match`, which walks the tree with `_file_dir_match_files`, decides by whether any file matches, reports under `Directory`, and lists the matching files on the negated polarity. The 36 line assertions with these axes pass the same 3 values to `_line_assert_index_match`, `_line_assert_any_match` or `_line_assert_count_match` in `src/assert.line.bash`. Add one by writing that line, never by adding a branch below it.

Matching is Bash-native rather than a `grep` pipeline, which is what lets one engine serve every mode and both anchors. The consequence worth knowing is that `^` and `$` anchor to the whole value rather than to each of its lines, matching how bats-assert reads `--regexp`.

### Failure Message Style
Failure messages are what a consumer reads when their test breaks, so they follow one house style across `src/`, with no exceptions.

Every assertion reports through `format_error <title> [<key> <value>]... | flunk`, which renders one decorated block: a title naming what went wrong, then the values that decided it as aligned rows. A value that spans lines switches every row to a labelled form carrying its line count, so two values stay comparable rather than one collapsing onto a line and the other not; rows keyed `expected` and `actual` are then replaced by a unified diff. `flunk` appends the stack trace, wraps the whole failure in the `BEGIN ERROR MESSAGE` / `END ERROR MESSAGE` banner, and rewrites the volatile paths, so an assertion never does any of the three itself.

The banner belongs to `flunk` rather than to `format_error` because a run prints the output of the code under test as well as the library's own, and the two markers are what let a reader find one failure in it. Closing it in `flunk` puts the stack trace inside the markers; closing it in `format_error` would print the trace after `END ERROR MESSAGE` and leave the real end of the failure unmarked.

- **The title carries no values.** It names the subject and what failed - `File does not exist`, `String does not contain substring`, `Command exited with an unexpected status` - and the paths, strings and counts that fill it in go in rows. A value interpolated into a sentence is unreadable the moment it spans lines, which is the whole reason the rows exist.
- **Open the title with the capitalised subject noun** naming the thing under assertion: `File`, `Directory`, `Symlink`, `Regular file`, `String`, `Line`, `Output`, `Stderr`, `Command`. Row keys are lowercase and name the value they hold: `file`, `directory`, `string`, `substring`, `regular expression`, `format`, `expected`, `actual`, `context`.
- **Row values are written raw, not quoted.** The aligned column already bounds the value, and a quote around `insensitive` or `literal` reads as noise. Single quotes stay in the sentences a direct `flunk` call raises, where there is nothing else to bound the value: `Line index '${index}' is not an integer.`
- **Name the pair `expected` and `actual` whenever two values are compared**, and in that order. That is what turns a multi-line mismatch into a diff rather than two blobs. An assertion that compares two artifacts by reference and attaches its own precomputed difference is exempt - the file-equality assertions in `src/assert.file.bash` use `file`, `other file` and `difference` rows instead, because a difference from `diff` or `cmp` filtered by `ignore_spaces` or taken over binaries cannot be regenerated generically from the two values.
- **State the actual fact in the title, and append an expectation clause only when the fact alone does not convey it.** A positive assertion states the negated fact with no clause (`Directory is not empty`); a negative assertion states the positive fact plus a clause (`Directory is empty, but should not be`). Use the terse `, but should not` after a plain verb and `, but should not be` after a copula when the expectation is simply the negation; name the expectation outright whenever that is clearer (`Regular file exists, but should be a symlink`, `Command succeeded, but should have failed`).
- **Choose the kind by what the message is about.** `format_error` reports a fact about a subject the caller can go and inspect - a file, a directory, a string, a line - and the subject and its values become the title and the rows. A direct `flunk` raises an error about the call itself: a malformed argument, a missing precondition of the library, a command that could not run. `File does not exist` with a `file` row is the first kind; `Unable to resolve the backup path: file '${file}' contains a parent directory reference.` is the second.
- **Punctuate by message kind**: a `format_error` title takes no trailing full stop; validation and runtime errors raised by a direct `flunk` call read as sentences and end with one; row keys take neither.

### Documentation Style
File headers and function docblocks follow one house style so the library reads as one project, with no exceptions.

- **File headers**: every `.bash` file opens with the `@file` shape. `.bats` files use the plain shape without `@file`. A file-level `shellcheck disable` follows the header, separated by a blank comment line.

```bash
#!/usr/bin/env bash
##
# @file
# Assertions for files and directories.
#
# shellcheck disable=SC2119,SC2120
```

```bash
#!/usr/bin/env bats
#
# Tests for file and directory assertions.
#
```

- **Describe what the file holds**, specifically enough to tell it apart from its siblings. `Assertions for strings.` not `Bats test helpers.`
- **Test file headers** read `Tests for <subject>.`, with the subject lowercase unless it is an acronym: `Tests for git assertions.`, `Tests for TUI helpers.`
- **Function docblocks** are `##`-fenced, open with a third-person summary ending in a full stop, and carry only the sections that add something. `Arguments:` whenever the function takes any, `Globals:` whenever it reads or writes one, `Outputs:` when STDOUT is the result, `Returns:` only where the return semantics differ from the library norm of "zero, or non-zero via `flunk`", and `Examples:` when the call shape is not obvious from the argument list alone, as with `src/dataprovider.bash`'s DSL-shaped functions. Argument entries are numbered `1. name: Description.`

```bash
##
# Asserts that a directory contains a string.
#
# Arguments:
#   1. dir: Directory to search.
#   2. string: String to search for.
#
# Globals:
#   BATS_HELPERS_ASSERT_DIR_EXCLUDE: Additional directory names to exclude from
#     the search.
##
```

- **Deprecated aliases take no docblock.** The group banner above them and the notice each one prints already name the replacement.
- **Section banners** inside a long function are three lines at the indent of the code they introduce, with a sentence-case title ending in a full stop:

```bash
  ##
  ## Input validation.
  ##
```

- **Punctuate comments as sentences.** A comment that is a sentence ends with a full stop; a `Key: value` label takes neither a capital nor a stop.
- **Coverage markers** pair `# LCOV_EXCL_START` with `# LCOV_EXCL_STOP`. Those are the markers kcov recognises - `LCOV_EXCL_END` is silently ignored, leaving the region open to end of file.

### Documentation Layout

Prose documentation lives in `docs/`, one page per module of `src/`, so the question "where is this documented" has the same answer as "which file defines it". `docs/README.md` indexes the pages. A module page opens with a one-line summary and a `Source:` line linking the module it documents.

`match-modes.md` is the one page that is not per-module, and takes no `Source:` line because no one module owns it: it describes what every assertion family shares. It names the matching engine in prose instead.

**A variable is documented on the page of the feature that reads it**, in a table beside that feature's function table, so it is read next to the behaviour it changes rather than in a reference list that has to be cross-referenced to be useful. There is no environment-variable page. A variable belonging to no single feature goes in `docs/README.md`, which also carries the prefix convention and the note on the variables the library reads but does not own.

**Deprecations are documented in `MIGRATION.md` alone**, and appear nowhere in `docs/` and nowhere in `README.md` - not as a page, not as a row in the API reference table, not as a pointer. The documentation describes the surface a new test should be written against; a name that is on its way out is a migration concern, and mixing the two puts a deprecated name in front of a reader who has no reason to see it. A deprecated function never gets an API reference row, a deprecated variable never gets a row in a feature's variable table, and a deprecated argument or value is not mentioned in the prose of the function that still accepts it.

`README.md` holds only what a reader needs before choosing a page: the feature list, installation, the loader snippet, the index of documentation pages, the API reference table, and the contributing pointer. Prose that explains how a helper behaves belongs on the helper's page, never in the README.

The API reference table in `README.md` is the index of the entire public surface, with 1 row per public function and 2 columns. The Function column holds the name as inline code, linked to the source file that defines it. The Description column holds a one-line description, then a `<br>` and a link to the heading that documents the function. The table is ordered by module in `load.bash` source order, and within a module in the order that module's page presents its functions, so the documentation links run down each page's sections in turn rather than jumping between them.

**Any change to the public surface updates the documentation in the same commit**, and the change is not complete until all of the following hold:

- A function added, removed or renamed has its row added, removed or renamed in the README API reference table, and its entry added, removed or renamed in the table on its module's page.
- A change in behaviour is described on the module's page. The README description is one line and states what the function does, not how it behaves.
- A new module gets a new page under `docs/`, a row in the README documentation index, and a row in `docs/README.md`.
- A variable added, removed or renamed is reflected in the variable table on the page of the feature that reads it, or in `docs/README.md` when it belongs to no single feature.
- A deprecation is added to `MIGRATION.md`, and to nothing else. Removing a name from the public surface means removing its API reference row and its documentation, and adding it to `MIGRATION.md` in the same commit.

The documentation link points to a heading rather than to a page whenever the page has sections, so renaming a heading breaks every link pointing at it. Rename one only together with the links that target it, and remember that GitHub derives an anchor by lowercasing the heading, dropping punctuation and backticks, and replacing spaces with hyphens.

### Mocking System
The mocking system creates temporary mock executables that record calls and can return configured outputs/exit codes.

Everything mock-related lives in one `src/mock.bash`, in the same way the `assert.*` family splits by subject but each subject stays whole. The one rule the single file has to carry itself is the process boundary: the generated mock is a separate script that sources `assert.string.bash` and `mock.bash` and then runs in its own process, where `assert.base.bash` is *not* loaded. Every function that mock reaches at call time - the log writers, the whole matching engine, the response resolution, forwarding, and the strictness accept and reject pair - therefore must never call `flunk`, which would die as an unknown command under the mock's `set -e`. Each of those functions says so in its docblock; add a `flunk` to one and the mock breaks at run time rather than at lint time, so the docblock line is the only guard.

Sandbox mode crosses the same boundary through a different door: `_mock_sandbox_deny` is exported as `command_not_found_handle` and runs in whichever process hit the failed lookup, where nothing is loaded at all. It is bound by the same rule and by a stricter one - it may use builtins only, since the very reason it ran is that a command could not be found.

### Step Runner
The `steps.bash` module provides a DSL for defining test sequences with both command mocking and string assertions:
- `@<command> # <status> [ # <output> [ # <side_effect> ]]` - Mock command with status/output/side effect
- `<substring>` - Assert output contains substring  
- `- <substring>` - Assert output does NOT contain substring
- `= <call>` - Add `<call>` to the expected ordered call sequence, checked across every mocked command

Side effects are Bash code executed when the mock is called, useful for file creation, environment changes, or complex mock behaviors.

A `<call>` is the command name followed by its arguments quoted as `_mock_log_quote` renders them, e.g. `git 'clone' 'https://example.com/repo.git'`, and the `= <call>` steps together assert the order calls happened in across every mocked command, which a `@<command>` step alone cannot check since it only tracks one command's own calls.

## Testing Notes

- Tests use the `_test_helper.bash` which sets up mocking and loads the library
- Test files follow BATS naming convention (*.bats)
- CI writes the coverage reports to the `.logs/` directory
- The library includes comprehensive test coverage for all helper functions
- Every assertion is tested for both its positive and its negative behaviour; the `assert.*` test files cover both in one `@test` per assertion, while `mock.bats` and `steps.bats` split them into adjacent tests instead, trading that packaging for finer scenario granularity

### Assertion Call Style

Both shapes below work for a positive case, so the split is settled here rather than left to each new test.

- **Call the helper bare for a positive case**: `steps_run "assert" "${mocks[@]}"`. The helper's `flunk` returns non-zero, which fails the test under BATS errexit and reports the specific reason against the calling line. The `run` wrapper needs a follow-up `assert_success`, and omitting it discards the result without failing anything.
- **Wrap the call for a negative case**: `run steps_run "assert" "${mocks[@]}"` followed by `assert_failure`. The bare form would abort the test at the `flunk` before reaching the assertion.
- **Declare test data arrays with `declare -a`**: `declare -a STEPS=( ... )`, `declare -a TEST_CASES=( ... )`, `declare -a answers=( ... )`. Helpers read these arrays through BASH dynamic scoping, so the declaration marks the array as an input to the call that follows it.
