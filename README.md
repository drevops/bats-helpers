<p align="center">
  <a href="https://bats-helpers.drevops.com" rel="noopener">
  <img width="420" src="logo.png" alt="BATS helpers logo"></a>
</p>

<h1 align="center">BATS helpers</h1>

<div align="center">

[![GitHub Issues](https://img.shields.io/github/issues/drevops/bats-helpers.svg)](https://github.com/drevops/bats-helpers/issues)
[![GitHub Pull Requests](https://img.shields.io/github/issues-pr/drevops/bats-helpers.svg)](https://github.com/drevops/bats-helpers/pulls)
[![Test shell](https://github.com/drevops/bats-helpers/actions/workflows/test-shell.yml/badge.svg)](https://github.com/drevops/bats-helpers/actions/workflows/test-shell.yml)
[![codecov](https://codecov.io/gh/drevops/bats-helpers/graph/badge.svg?token=O0ZYROWCCK)](https://codecov.io/gh/drevops/bats-helpers)
[![OpenSSF Scorecard](https://api.scorecard.dev/projects/github.com/drevops/bats-helpers/badge)](https://scorecard.dev/viewer/?uri=github.com/drevops/bats-helpers)
[![OpenSSF Best Practices](https://www.bestpractices.dev/projects/17937/badge)](https://www.bestpractices.dev/projects/17937)
![GitHub release (latest by date)](https://img.shields.io/github/v/release/drevops/bats-helpers)
![LICENSE](https://img.shields.io/github/license/drevops/bats-helpers)
![Renovate](https://img.shields.io/badge/renovate-enabled-green?logo=renovatebot)
</div>

---

<p align="center"> Helpers and assertions for <a href="https://github.com/bats-core/bats-core">BATS</a> testing.
</p>

## Table of Contents

- [Features](#-features)
- [Installation](#-installation)
- [Usage](#-usage)
- [Documentation](#-documentation)
- [API reference](#-api-reference)
- [Contributing](#-contributing)

## ✨ Features

- Assertions for command output, its individual lines, exit status, standard error, strings, numbers, variables, arrays, files, directories, git repositories and JSON documents.
- Detection of the variables that a function leaks because of a missing `local`.
- Literal, regular expression and format matching, with case sensitivity as an explicit choice.
- Explicit removal of colours and other ANSI escape sequences, so coloured output can be asserted on as plain text.
- Snapshot assertions that keep long expected values in files beside the test, with placeholders and an update mode.
- Template assertions that match single lines of an expected block with a pattern, or let them be missing or repeated, while every other line stays literal.
- Assertions for testing your own assertions, by their verdict, title and message.
- Command mocking with per-call output, exit status and side effects, and responses selected by matched arguments.
- Mocking of shell functions through the same API, with the original function restored on request.
- Opt-in recording of what a mock receives on standard input, asserted for each call.
- An ordered log of every mocked call, asserted as a full sequence, as a partial order or by the number of calls.
- Suggested argument specifications, steps and call assertions, generated from the recorded calls.
- Mock expectations that fail the test when they go unused or when an unanticipated call arrives.
- An opt-in setting that stops the script under test at an unanticipated call, before it can run a fallback.
- An opt-in sandbox mode where an unmocked command is denied by name, with an allow-list for the commands that must run for real and a report of everything that left the mock boundary.
- Step runner for sequences of mocked calls and output assertions.
- Deferred cleanup registered next to the code that created the thing it removes.
- Retry for anything asynchronous, bounded by an attempt count, a delay and an optional deadline.
- Background processes started under a name, waited for by their output and stopped after the test.
- Data provider for running one function over many test cases, with named cases, per-case arity, a chosen assertion, expected exit statuses and matrix expansion.
- Fixture and file utilities for building and restoring test sandboxes.
- Loading of single functions from a script, so each one is tested without running the script.
- Listing of the commands a script refers to, to show what a test needs to mock.
- A plain-text archive for declaring a whole fixture file tree inline in the test, serialising a directory back to it, and asserting a directory against it with per-file diffs.
- Git repositories and commits created in 1 call each, unaffected by the git configuration of the machine.
- Isolation from the environment of the machine, with new home and temporary directories, a fixed locale and timezone, and no personal git config.
- Skips for a missing command or the wrong platform, with a clear reason and a setting that turns them into failures in CI.
- TUI helper for driving interactive scripts with scripted answers or key presses, on STDIN or in a pseudo-terminal, bounded by a deadline and asserted against the prompts the script printed.

## 📦 Installation

Requires [bats-core](https://github.com/bats-core/bats-core) `1.13` or newer, and Bash `4.0` or newer. macOS ships Bash `3.2`, so install a current one with `brew install bash`. The [JSON assertions](docs/assertions-json.md) also need `jq`, and the [pseudo-terminal runner](docs/tui.md#pseudo-terminal) needs Python 3.

### NPM

```shell
npm install -D bats-helpers@npm:@drevops/bats-helpers
```

This will also install `bats-core`.

### From source

1. Click `Code` -> `Download ZIP` in the [GitHub UI](https://github.com/drevops/bats-helpers).
2. Extract files to a desired location. Usually, next to where `bats-core` is located.

## 🚀 Usage

Create a `_loader.bash` file next to your BATS tests with content:

```bash
# For NPM installation:
export BATS_LIB_PATH="${BATS_TEST_DIRNAME}/../node_modules"

# For source installation:
# export BATS_LIB_PATH="<path/to/extracted/files>"

bats_load_library bats-helpers
```

Then use `load _loader.bash` in every BATS test file:

```bats
#!/usr/bin/env bats
load _loader.bash

@test "My test" {
 run ls
 assert_success
}
```

## 📖 Documentation

Each page documents one module of the library, and names the variables that module reads beside the behaviour they change. Match modes are the one exception, describing what every assertion family shares. The [API reference](#-api-reference) below links every public function into the page that documents it.

| Page                                              | Source                                                  | Covers                                                               |
|---------------------------------------------------|---------------------------------------------------------|----------------------------------------------------------------------|
| [Command assertions](docs/assertions-command.md)  | [`src/assert.command.bash`](src/assert.command.bash)    | Output, exit statuses and standard error of a command run with `run` |
| [Line assertions](docs/assertions-line.md)        | [`src/assert.line.bash`](src/assert.line.bash)          | Individual lines of a captured stream, by index, by any line and by count |
| [String assertions](docs/assertions-string.md)    | [`src/assert.string.bash`](src/assert.string.bash)      | Plain strings, and the string utilities behind the assertions        |
| [Number assertions](docs/assertions-number.md)    | [`src/assert.number.bash`](src/assert.number.bash)      | Comparisons of integers and decimals with a bound, a range or a tolerance |
| [Variable assertions](docs/assertions-variable.md) | [`src/assert.variable.bash`](src/assert.variable.bash) | Variables and arrays of the test shell, taken by name, and the variables a function leaks |
| [File assertions](docs/assertions-file.md)        | [`src/assert.file.bash`](src/assert.file.bash)          | Files, directories and symbolic links                                |
| [Git assertions](docs/assertions-git.md)          | [`src/assert.git.bash`](src/assert.git.bash)            | Git repositories and the files they track                            |
| [JSON assertions](docs/assertions-json.md)        | [`src/assert.json.bash`](src/assert.json.bash)          | JSON documents and the values at their paths                         |
| [Snapshot assertions](docs/assertions-snapshot.md) | [`src/assert.snapshot.bash`](src/assert.snapshot.bash) | Values compared with files stored beside the test, and their update mode |
| [Template assertions](docs/assertions-template.md) | [`src/assert.template.bash`](src/assert.template.bash) | Values compared with an expected block whose lines can carry patterns |
| [Testing assertions](docs/assertions-assertion.md) | [`src/assert.assertion.bash`](src/assert.assertion.bash) | Whether a custom assertion passes, fails, and with which message |
| [Match modes](docs/match-modes.md)                | [`src/assert.string.bash`](src/assert.string.bash)      | How a needle is read, and whether case matters                       |
| [Failure reporting](docs/failure-reporting.md)    | [`src/assert.base.bash`](src/assert.base.bash)          | The shape of every failure report, and how to raise one              |
| [Mocking](docs/mocking.md)                        | [`src/mock.bash`](src/mock.bash)                        | Command and function mocking, the call log, argument specifications, strictness and sandbox mode |
| [Step runner](docs/steps.md)                      | [`src/steps.bash`](src/steps.bash)                      | Sequences of mocked calls and output assertions                      |
| [Data provider](docs/dataprovider.md)             | [`src/dataprovider.bash`](src/dataprovider.bash)        | Running one function over many test cases                            |
| [Interactive scripts](docs/tui.md)                | [`src/tui.bash`](src/tui.bash)                          | Driving a script that asks questions                                 |
| [Retry](docs/retry.md)                            | [`src/retry.bash`](src/retry.bash)                      | Conditions that become true shortly                                  |
| [Background processes](docs/processes.md)         | [`src/process.bash`](src/process.bash)                  | Processes that run beside a test                                     |
| [Cleanup](docs/cleanup.md)                        | [`src/cleanup.bash`](src/cleanup.bash)                  | Deferred per-test cleanup                                            |
| [Fixtures](docs/fixtures.md)                      | [`src/fixture.bash`](src/fixture.bash)                  | Building, dumping and asserting file trees and git repositories      |
| [File utilities](docs/files.md)                   | [`src/file.bash`](src/file.bash)                        | Creating, trimming, backing up and restoring files                   |
| [Scripts](docs/scripts.md)                        | [`src/script.bash`](src/script.bash)                    | Loading functions and listing commands from a script without running it |
| [Environment](docs/environment.md)                | [`src/env.bash`](src/env.bash)                          | Isolating a test from the environment of the machine                 |
| [Skipping tests](docs/skip.md)                    | [`src/skip.bash`](src/skip.bash)                        | Skipping a test when a command or a platform is missing              |

## 🧩 API reference

This table lists every public function. Each name links to the file that defines the function, and the link under each description opens the page that documents it. Functions whose names start with an underscore are internal, are not part of the public API, and may change or disappear in any release without notice.

| Function | Description |
|----------|-------------|
| [`flunk`](src/assert.base.bash) | Fails the test with a message, its stack trace and stable paths<br>[Failure reporting](docs/failure-reporting.md#failure-reporting) |
| [`format_error`](src/assert.base.bash) | Formats a failure report as a titled block of aligned rows<br>[Failure reporting](docs/failure-reporting.md#failure-reporting) |
| [`assert_empty`](src/assert.string.bash) | Asserts that a string is empty<br>[String assertions](docs/assertions-string.md#assertions) |
| [`assert_not_empty`](src/assert.string.bash) | Asserts that a string is not empty<br>[String assertions](docs/assertions-string.md#assertions) |
| [`assert_equal`](src/assert.string.bash) | Asserts that two strings are equal<br>[String assertions](docs/assertions-string.md#assertions) |
| [`assert_string_contains`](src/assert.string.bash) | Asserts that a string contains a substring<br>[String assertions](docs/assertions-string.md#assertions) |
| [`assert_string_contains_case`](src/assert.string.bash) | Asserts that a string contains a substring, case-sensitively<br>[String assertions](docs/assertions-string.md#assertions) |
| [`assert_string_not_contains`](src/assert.string.bash) | Asserts that a string does not contain a substring<br>[String assertions](docs/assertions-string.md#assertions) |
| [`assert_string_not_contains_case`](src/assert.string.bash) | Asserts that a string does not contain a substring, case-sensitively<br>[String assertions](docs/assertions-string.md#assertions) |
| [`assert_string_starts_with`](src/assert.string.bash) | Asserts that a string starts with a substring<br>[String assertions](docs/assertions-string.md#assertions) |
| [`assert_string_starts_with_case`](src/assert.string.bash) | Asserts that a string starts with a substring, case-sensitively<br>[String assertions](docs/assertions-string.md#assertions) |
| [`assert_string_not_starts_with`](src/assert.string.bash) | Asserts that a string does not start with a substring<br>[String assertions](docs/assertions-string.md#assertions) |
| [`assert_string_not_starts_with_case`](src/assert.string.bash) | Asserts that a string does not start with a substring, case-sensitively<br>[String assertions](docs/assertions-string.md#assertions) |
| [`assert_string_ends_with`](src/assert.string.bash) | Asserts that a string ends with a substring<br>[String assertions](docs/assertions-string.md#assertions) |
| [`assert_string_ends_with_case`](src/assert.string.bash) | Asserts that a string ends with a substring, case-sensitively<br>[String assertions](docs/assertions-string.md#assertions) |
| [`assert_string_not_ends_with`](src/assert.string.bash) | Asserts that a string does not end with a substring<br>[String assertions](docs/assertions-string.md#assertions) |
| [`assert_string_not_ends_with_case`](src/assert.string.bash) | Asserts that a string does not end with a substring, case-sensitively<br>[String assertions](docs/assertions-string.md#assertions) |
| [`assert_string_matches`](src/assert.string.bash) | Asserts that a string matches a regular expression<br>[String assertions](docs/assertions-string.md#assertions) |
| [`assert_string_matches_case`](src/assert.string.bash) | Asserts that a string matches a regular expression, case-sensitively<br>[String assertions](docs/assertions-string.md#assertions) |
| [`assert_string_not_matches`](src/assert.string.bash) | Asserts that a string does not match a regular expression<br>[String assertions](docs/assertions-string.md#assertions) |
| [`assert_string_not_matches_case`](src/assert.string.bash) | Asserts that a string does not match a regular expression, case-sensitively<br>[String assertions](docs/assertions-string.md#assertions) |
| [`assert_string_matches_format`](src/assert.string.bash) | Asserts that a string matches a format string<br>[String assertions](docs/assertions-string.md#assertions) |
| [`assert_string_matches_format_case`](src/assert.string.bash) | Asserts that a string matches a format string, case-sensitively<br>[String assertions](docs/assertions-string.md#assertions) |
| [`assert_string_not_matches_format`](src/assert.string.bash) | Asserts that a string does not match a format string<br>[String assertions](docs/assertions-string.md#assertions) |
| [`assert_string_not_matches_format_case`](src/assert.string.bash) | Asserts that a string does not match a format string, case-sensitively<br>[String assertions](docs/assertions-string.md#assertions) |
| [`string_match`](src/assert.string.bash) | Reports whether a needle matches a haystack, without asserting on it<br>[String utilities](docs/assertions-string.md#string-utilities) |
| [`string_format_to_regex`](src/assert.string.bash) | Translates a format string into an extended regular expression<br>[String utilities](docs/assertions-string.md#string-utilities) |
| [`string_random`](src/assert.string.bash) | Generates a random alphanumeric string, 8 characters long by default<br>[String utilities](docs/assertions-string.md#string-utilities) |
| [`string_strip_ansi`](src/assert.string.bash) | Prints a string without ANSI escape sequences<br>[String utilities](docs/assertions-string.md#string-utilities) |
| [`assert_number_greater_than`](src/assert.number.bash) | Asserts that a number is greater than a bound<br>[Number assertions](docs/assertions-number.md#number-assertions) |
| [`assert_number_greater_than_or_equal`](src/assert.number.bash) | Asserts that a number is greater than or equal to a bound<br>[Number assertions](docs/assertions-number.md#number-assertions) |
| [`assert_number_less_than`](src/assert.number.bash) | Asserts that a number is less than a bound<br>[Number assertions](docs/assertions-number.md#number-assertions) |
| [`assert_number_less_than_or_equal`](src/assert.number.bash) | Asserts that a number is less than or equal to a bound<br>[Number assertions](docs/assertions-number.md#number-assertions) |
| [`assert_number_between`](src/assert.number.bash) | Asserts that a number is between 2 bounds, inclusive<br>[Number assertions](docs/assertions-number.md#number-assertions) |
| [`assert_number_within`](src/assert.number.bash) | Asserts that a number is within a tolerance of an expected number, inclusive<br>[Number assertions](docs/assertions-number.md#number-assertions) |
| [`assert_variable_set`](src/assert.variable.bash) | Asserts that a variable is set, even to an empty value<br>[Variables](docs/assertions-variable.md#variables) |
| [`assert_variable_not_set`](src/assert.variable.bash) | Asserts that a variable is not set<br>[Variables](docs/assertions-variable.md#variables) |
| [`assert_variable_exported`](src/assert.variable.bash) | Asserts that a variable is exported<br>[Variables](docs/assertions-variable.md#variables) |
| [`assert_variable_not_exported`](src/assert.variable.bash) | Asserts that a variable is not exported<br>[Variables](docs/assertions-variable.md#variables) |
| [`assert_variable_readonly`](src/assert.variable.bash) | Asserts that a variable is read-only<br>[Variables](docs/assertions-variable.md#variables) |
| [`assert_variable_not_readonly`](src/assert.variable.bash) | Asserts that a variable is not read-only<br>[Variables](docs/assertions-variable.md#variables) |
| [`assert_array_equal`](src/assert.variable.bash) | Asserts that an array holds exactly the given elements, in order<br>[Arrays](docs/assertions-variable.md#arrays) |
| [`assert_array_not_equal`](src/assert.variable.bash) | Asserts that an array does not hold exactly the given elements, in order<br>[Arrays](docs/assertions-variable.md#arrays) |
| [`assert_array_has_element`](src/assert.variable.bash) | Asserts that an array has an element equal to a value<br>[Arrays](docs/assertions-variable.md#arrays) |
| [`assert_array_not_has_element`](src/assert.variable.bash) | Asserts that an array has no element equal to a value<br>[Arrays](docs/assertions-variable.md#arrays) |
| [`assert_array_has_key`](src/assert.variable.bash) | Asserts that an array has a key<br>[Arrays](docs/assertions-variable.md#arrays) |
| [`assert_array_not_has_key`](src/assert.variable.bash) | Asserts that an array does not have a key<br>[Arrays](docs/assertions-variable.md#arrays) |
| [`assert_array_has_length`](src/assert.variable.bash) | Asserts that an array has a number of elements<br>[Arrays](docs/assertions-variable.md#arrays) |
| [`assert_array_not_has_length`](src/assert.variable.bash) | Asserts that an array does not have a number of elements<br>[Arrays](docs/assertions-variable.md#arrays) |
| [`assert_function_not_leaks`](src/assert.variable.bash) | Asserts that a function does not add, change or remove a variable outside it<br>[Leaked variables](docs/assertions-variable.md#leaked-variables) |
| [`assert_function_not_leaks_except`](src/assert.variable.bash) | Asserts that a function adds, changes or removes only the listed variables<br>[Leaked variables](docs/assertions-variable.md#leaked-variables) |
| [`assert_success`](src/assert.command.bash) | Asserts that a command succeeds<br>[Command assertions](docs/assertions-command.md#output) |
| [`assert_failure`](src/assert.command.bash) | Asserts that a command fails<br>[Command assertions](docs/assertions-command.md#output) |
| [`assert_output`](src/assert.command.bash) | Asserts that a command outputs an exact string<br>[Command assertions](docs/assertions-command.md#output) |
| [`assert_output_contains`](src/assert.command.bash) | Asserts that output contains a substring<br>[Command assertions](docs/assertions-command.md#output) |
| [`assert_output_contains_case`](src/assert.command.bash) | Asserts that output contains a substring, case-sensitively<br>[Command assertions](docs/assertions-command.md#output) |
| [`assert_output_not_contains`](src/assert.command.bash) | Asserts that output does not contain a substring<br>[Command assertions](docs/assertions-command.md#output) |
| [`assert_output_not_contains_case`](src/assert.command.bash) | Asserts that output does not contain a substring, case-sensitively<br>[Command assertions](docs/assertions-command.md#output) |
| [`assert_output_matches`](src/assert.command.bash) | Asserts that output matches a regular expression<br>[Command assertions](docs/assertions-command.md#output) |
| [`assert_output_matches_case`](src/assert.command.bash) | Asserts that output matches a regular expression, case-sensitively<br>[Command assertions](docs/assertions-command.md#output) |
| [`assert_output_not_matches`](src/assert.command.bash) | Asserts that output does not match a regular expression<br>[Command assertions](docs/assertions-command.md#output) |
| [`assert_output_not_matches_case`](src/assert.command.bash) | Asserts that output does not match a regular expression, case-sensitively<br>[Command assertions](docs/assertions-command.md#output) |
| [`assert_output_matches_format`](src/assert.command.bash) | Asserts that output matches a format string<br>[Command assertions](docs/assertions-command.md#output) |
| [`assert_output_matches_format_case`](src/assert.command.bash) | Asserts that output matches a format string, case-sensitively<br>[Command assertions](docs/assertions-command.md#output) |
| [`assert_output_not_matches_format`](src/assert.command.bash) | Asserts that output does not match a format string<br>[Command assertions](docs/assertions-command.md#output) |
| [`assert_output_not_matches_format_case`](src/assert.command.bash) | Asserts that output does not match a format string, case-sensitively<br>[Command assertions](docs/assertions-command.md#output) |
| [`assert_status`](src/assert.command.bash) | Asserts that a command exits with an exact status<br>[Exit statuses](docs/assertions-command.md#exit-statuses) |
| [`assert_failure_status`](src/assert.command.bash) | Asserts that a command fails with an exact status<br>[Exit statuses](docs/assertions-command.md#exit-statuses) |
| [`assert_failure_clean`](src/assert.command.bash) | Asserts that a command fails on its own, not because it was missing or killed<br>[Clean failures](docs/assertions-command.md#clean-failures) |
| [`assert_status_general_error`](src/assert.command.bash) | Asserts that a command exits with status `1`<br>[Exit statuses](docs/assertions-command.md#exit-statuses) |
| [`assert_status_command_not_found`](src/assert.command.bash) | Asserts that a command exits with status `127`<br>[Exit statuses](docs/assertions-command.md#exit-statuses) |
| [`assert_stderr`](src/assert.command.bash) | Asserts that a command writes an exact string to STDERR<br>[Standard error](docs/assertions-command.md#standard-error) |
| [`assert_stderr_empty`](src/assert.command.bash) | Asserts that a command wrote nothing to STDERR<br>[Standard error](docs/assertions-command.md#standard-error) |
| [`assert_stderr_captured`](src/assert.command.bash) | Asserts that STDERR was captured separately from the output<br>[Standard error](docs/assertions-command.md#standard-error) |
| [`assert_stderr_contains`](src/assert.command.bash) | Asserts that STDERR contains a substring<br>[Standard error](docs/assertions-command.md#standard-error) |
| [`assert_stderr_contains_case`](src/assert.command.bash) | Asserts that STDERR contains a substring, case-sensitively<br>[Standard error](docs/assertions-command.md#standard-error) |
| [`assert_stderr_not_contains`](src/assert.command.bash) | Asserts that STDERR does not contain a substring<br>[Standard error](docs/assertions-command.md#standard-error) |
| [`assert_stderr_not_contains_case`](src/assert.command.bash) | Asserts that STDERR does not contain a substring, case-sensitively<br>[Standard error](docs/assertions-command.md#standard-error) |
| [`assert_stderr_matches`](src/assert.command.bash) | Asserts that STDERR matches a regular expression<br>[Standard error](docs/assertions-command.md#standard-error) |
| [`assert_stderr_matches_case`](src/assert.command.bash) | Asserts that STDERR matches a regular expression, case-sensitively<br>[Standard error](docs/assertions-command.md#standard-error) |
| [`assert_stderr_not_matches`](src/assert.command.bash) | Asserts that STDERR does not match a regular expression<br>[Standard error](docs/assertions-command.md#standard-error) |
| [`assert_stderr_not_matches_case`](src/assert.command.bash) | Asserts that STDERR does not match a regular expression, case-sensitively<br>[Standard error](docs/assertions-command.md#standard-error) |
| [`assert_stderr_matches_format`](src/assert.command.bash) | Asserts that STDERR matches a format string<br>[Standard error](docs/assertions-command.md#standard-error) |
| [`assert_stderr_matches_format_case`](src/assert.command.bash) | Asserts that STDERR matches a format string, case-sensitively<br>[Standard error](docs/assertions-command.md#standard-error) |
| [`assert_stderr_not_matches_format`](src/assert.command.bash) | Asserts that STDERR does not match a format string<br>[Standard error](docs/assertions-command.md#standard-error) |
| [`assert_stderr_not_matches_format_case`](src/assert.command.bash) | Asserts that STDERR does not match a format string, case-sensitively<br>[Standard error](docs/assertions-command.md#standard-error) |
| [`output_strip_ansi`](src/assert.command.bash) | Removes ANSI escape sequences from the result of the last `run`<br>[Escape sequences](docs/assertions-command.md#escape-sequences) |
| [`assert_line`](src/assert.line.bash) | Asserts that the line at an index equals a string<br>[Line assertions](docs/assertions-line.md#by-index) |
| [`assert_line_not`](src/assert.line.bash) | Asserts that the line at an index does not equal a string<br>[Line assertions](docs/assertions-line.md#by-index) |
| [`assert_line_contains`](src/assert.line.bash) | Asserts that the line at an index contains a string<br>[Line assertions](docs/assertions-line.md#by-index) |
| [`assert_line_contains_case`](src/assert.line.bash) | Asserts that the line at an index contains a string, case-sensitively<br>[Line assertions](docs/assertions-line.md#by-index) |
| [`assert_line_not_contains`](src/assert.line.bash) | Asserts that the line at an index does not contain a string<br>[Line assertions](docs/assertions-line.md#by-index) |
| [`assert_line_not_contains_case`](src/assert.line.bash) | Asserts that the line at an index does not contain a string, case-sensitively<br>[Line assertions](docs/assertions-line.md#by-index) |
| [`assert_line_matches`](src/assert.line.bash) | Asserts that the line at an index matches a regular expression<br>[Line assertions](docs/assertions-line.md#by-index) |
| [`assert_line_matches_case`](src/assert.line.bash) | Asserts that the line at an index matches a regular expression, case-sensitively<br>[Line assertions](docs/assertions-line.md#by-index) |
| [`assert_line_not_matches`](src/assert.line.bash) | Asserts that the line at an index does not match a regular expression<br>[Line assertions](docs/assertions-line.md#by-index) |
| [`assert_line_not_matches_case`](src/assert.line.bash) | Asserts that the line at an index does not match a regular expression, case-sensitively<br>[Line assertions](docs/assertions-line.md#by-index) |
| [`assert_line_matches_format`](src/assert.line.bash) | Asserts that the line at an index matches a format string<br>[Line assertions](docs/assertions-line.md#by-index) |
| [`assert_line_matches_format_case`](src/assert.line.bash) | Asserts that the line at an index matches a format string, case-sensitively<br>[Line assertions](docs/assertions-line.md#by-index) |
| [`assert_line_not_matches_format`](src/assert.line.bash) | Asserts that the line at an index does not match a format string<br>[Line assertions](docs/assertions-line.md#by-index) |
| [`assert_line_not_matches_format_case`](src/assert.line.bash) | Asserts that the line at an index does not match a format string, case-sensitively<br>[Line assertions](docs/assertions-line.md#by-index) |
| [`assert_any_line`](src/assert.line.bash) | Asserts that some line equals a string<br>[Any line](docs/assertions-line.md#any-line) |
| [`assert_no_line`](src/assert.line.bash) | Asserts that no line equals a string<br>[Any line](docs/assertions-line.md#any-line) |
| [`assert_any_line_contains`](src/assert.line.bash) | Asserts that some line contains a string<br>[Any line](docs/assertions-line.md#any-line) |
| [`assert_any_line_contains_case`](src/assert.line.bash) | Asserts that some line contains a string, case-sensitively<br>[Any line](docs/assertions-line.md#any-line) |
| [`assert_no_line_contains`](src/assert.line.bash) | Asserts that no line contains a string<br>[Any line](docs/assertions-line.md#any-line) |
| [`assert_no_line_contains_case`](src/assert.line.bash) | Asserts that no line contains a string, case-sensitively<br>[Any line](docs/assertions-line.md#any-line) |
| [`assert_any_line_matches`](src/assert.line.bash) | Asserts that some line matches a regular expression<br>[Any line](docs/assertions-line.md#any-line) |
| [`assert_any_line_matches_case`](src/assert.line.bash) | Asserts that some line matches a regular expression, case-sensitively<br>[Any line](docs/assertions-line.md#any-line) |
| [`assert_no_line_matches`](src/assert.line.bash) | Asserts that no line matches a regular expression<br>[Any line](docs/assertions-line.md#any-line) |
| [`assert_no_line_matches_case`](src/assert.line.bash) | Asserts that no line matches a regular expression, case-sensitively<br>[Any line](docs/assertions-line.md#any-line) |
| [`assert_any_line_matches_format`](src/assert.line.bash) | Asserts that some line matches a format string<br>[Any line](docs/assertions-line.md#any-line) |
| [`assert_any_line_matches_format_case`](src/assert.line.bash) | Asserts that some line matches a format string, case-sensitively<br>[Any line](docs/assertions-line.md#any-line) |
| [`assert_no_line_matches_format`](src/assert.line.bash) | Asserts that no line matches a format string<br>[Any line](docs/assertions-line.md#any-line) |
| [`assert_no_line_matches_format_case`](src/assert.line.bash) | Asserts that no line matches a format string, case-sensitively<br>[Any line](docs/assertions-line.md#any-line) |
| [`assert_line_count`](src/assert.line.bash) | Asserts the number of lines<br>[Counts](docs/assertions-line.md#counts) |
| [`assert_line_count_not`](src/assert.line.bash) | Asserts that the number of lines differs<br>[Counts](docs/assertions-line.md#counts) |
| [`assert_line_count_contains`](src/assert.line.bash) | Asserts how many lines contain a string<br>[Counts](docs/assertions-line.md#counts) |
| [`assert_line_count_contains_case`](src/assert.line.bash) | Asserts how many lines contain a string, case-sensitively<br>[Counts](docs/assertions-line.md#counts) |
| [`assert_line_count_not_contains`](src/assert.line.bash) | Asserts how many lines do not contain a string<br>[Counts](docs/assertions-line.md#counts) |
| [`assert_line_count_not_contains_case`](src/assert.line.bash) | Asserts how many lines do not contain a string, case-sensitively<br>[Counts](docs/assertions-line.md#counts) |
| [`assert_line_count_matches`](src/assert.line.bash) | Asserts how many lines match a regular expression<br>[Counts](docs/assertions-line.md#counts) |
| [`assert_line_count_matches_case`](src/assert.line.bash) | Asserts how many lines match a regular expression, case-sensitively<br>[Counts](docs/assertions-line.md#counts) |
| [`assert_line_count_not_matches`](src/assert.line.bash) | Asserts how many lines do not match a regular expression<br>[Counts](docs/assertions-line.md#counts) |
| [`assert_line_count_not_matches_case`](src/assert.line.bash) | Asserts how many lines do not match a regular expression, case-sensitively<br>[Counts](docs/assertions-line.md#counts) |
| [`assert_line_count_matches_format`](src/assert.line.bash) | Asserts how many lines match a format string<br>[Counts](docs/assertions-line.md#counts) |
| [`assert_line_count_matches_format_case`](src/assert.line.bash) | Asserts how many lines match a format string, case-sensitively<br>[Counts](docs/assertions-line.md#counts) |
| [`assert_line_count_not_matches_format`](src/assert.line.bash) | Asserts how many lines do not match a format string<br>[Counts](docs/assertions-line.md#counts) |
| [`assert_line_count_not_matches_format_case`](src/assert.line.bash) | Asserts how many lines do not match a format string, case-sensitively<br>[Counts](docs/assertions-line.md#counts) |
| [`assert_file_exists`](src/assert.file.bash) | Asserts that a file exists<br>[File assertions](docs/assertions-file.md#files) |
| [`assert_file_not_exists`](src/assert.file.bash) | Asserts that a file does not exist<br>[File assertions](docs/assertions-file.md#files) |
| [`assert_file_contains`](src/assert.file.bash) | Asserts that a file contains a string<br>[File assertions](docs/assertions-file.md#files) |
| [`assert_file_contains_case`](src/assert.file.bash) | Asserts that a file contains a string, case-sensitively<br>[File assertions](docs/assertions-file.md#files) |
| [`assert_file_not_contains`](src/assert.file.bash) | Asserts that a file does not contain a string<br>[File assertions](docs/assertions-file.md#files) |
| [`assert_file_not_contains_case`](src/assert.file.bash) | Asserts that a file does not contain a string, case-sensitively<br>[File assertions](docs/assertions-file.md#files) |
| [`assert_file_matches`](src/assert.file.bash) | Asserts that a file matches a regular expression<br>[File assertions](docs/assertions-file.md#files) |
| [`assert_file_matches_case`](src/assert.file.bash) | Asserts that a file matches a regular expression, case-sensitively<br>[File assertions](docs/assertions-file.md#files) |
| [`assert_file_not_matches`](src/assert.file.bash) | Asserts that a file does not match a regular expression<br>[File assertions](docs/assertions-file.md#files) |
| [`assert_file_not_matches_case`](src/assert.file.bash) | Asserts that a file does not match a regular expression, case-sensitively<br>[File assertions](docs/assertions-file.md#files) |
| [`assert_file_matches_format`](src/assert.file.bash) | Asserts that a file matches a format string<br>[File assertions](docs/assertions-file.md#files) |
| [`assert_file_matches_format_case`](src/assert.file.bash) | Asserts that a file matches a format string, case-sensitively<br>[File assertions](docs/assertions-file.md#files) |
| [`assert_file_not_matches_format`](src/assert.file.bash) | Asserts that a file does not match a format string<br>[File assertions](docs/assertions-file.md#files) |
| [`assert_file_not_matches_format_case`](src/assert.file.bash) | Asserts that a file does not match a format string, case-sensitively<br>[File assertions](docs/assertions-file.md#files) |
| [`assert_files_equal`](src/assert.file.bash) | Asserts that two files are equal<br>[File assertions](docs/assertions-file.md#comparing-files) |
| [`assert_files_equal_ignore_spaces`](src/assert.file.bash) | Asserts that two files are equal, ignoring blank lines and whitespace changes<br>[File assertions](docs/assertions-file.md#comparing-files) |
| [`assert_files_not_equal`](src/assert.file.bash) | Asserts that two files are not equal<br>[File assertions](docs/assertions-file.md#comparing-files) |
| [`assert_files_not_equal_ignore_spaces`](src/assert.file.bash) | Asserts that two files are not equal, ignoring blank lines and whitespace changes<br>[File assertions](docs/assertions-file.md#comparing-files) |
| [`assert_binary_files_equal`](src/assert.file.bash) | Asserts that two binary files are equal<br>[File assertions](docs/assertions-file.md#files) |
| [`assert_binary_files_not_equal`](src/assert.file.bash) | Asserts that two binary files are not equal<br>[File assertions](docs/assertions-file.md#files) |
| [`assert_file_mode`](src/assert.file.bash) | Asserts the exact file permission mode<br>[File modes](docs/assertions-file.md#file-modes) |
| [`assert_file_executable`](src/assert.file.bash) | Asserts that a file is executable<br>[File attributes](docs/assertions-file.md#file-attributes) |
| [`assert_file_not_executable`](src/assert.file.bash) | Asserts that a file is not executable<br>[File attributes](docs/assertions-file.md#file-attributes) |
| [`assert_file_empty`](src/assert.file.bash) | Asserts that a file is empty<br>[File attributes](docs/assertions-file.md#file-attributes) |
| [`assert_file_not_empty`](src/assert.file.bash) | Asserts that a file is not empty<br>[File attributes](docs/assertions-file.md#file-attributes) |
| [`assert_file_size`](src/assert.file.bash) | Asserts that a file has a size in bytes<br>[File attributes](docs/assertions-file.md#file-attributes) |
| [`assert_file_not_size`](src/assert.file.bash) | Asserts that a file does not have a size in bytes<br>[File attributes](docs/assertions-file.md#file-attributes) |
| [`assert_file_owner`](src/assert.file.bash) | Asserts that a file belongs to a user<br>[File attributes](docs/assertions-file.md#file-attributes) |
| [`assert_file_not_owner`](src/assert.file.bash) | Asserts that a file does not belong to a user<br>[File attributes](docs/assertions-file.md#file-attributes) |
| [`assert_dir_exists`](src/assert.file.bash) | Asserts that a directory exists<br>[Directories and symlinks](docs/assertions-file.md#directories-and-symlinks) |
| [`assert_dir_not_exists`](src/assert.file.bash) | Asserts that a directory does not exist<br>[Directories and symlinks](docs/assertions-file.md#directories-and-symlinks) |
| [`assert_dir_empty`](src/assert.file.bash) | Asserts that a directory is empty<br>[Directories and symlinks](docs/assertions-file.md#directories-and-symlinks) |
| [`assert_dir_not_empty`](src/assert.file.bash) | Asserts that a directory is not empty<br>[Directories and symlinks](docs/assertions-file.md#directories-and-symlinks) |
| [`assert_dir_contains_string`](src/assert.file.bash) | Asserts that a directory contains a string in one of its files<br>[Searching a directory](docs/assertions-file.md#searching-a-directory) |
| [`assert_dir_contains_string_case`](src/assert.file.bash) | Asserts that a directory contains a string in one of its files, case-sensitively<br>[Searching a directory](docs/assertions-file.md#searching-a-directory) |
| [`assert_dir_not_contains_string`](src/assert.file.bash) | Asserts that a directory does not contain a string in any of its files<br>[Searching a directory](docs/assertions-file.md#searching-a-directory) |
| [`assert_dir_not_contains_string_case`](src/assert.file.bash) | Asserts that a directory does not contain a string in any of its files, case-sensitively<br>[Searching a directory](docs/assertions-file.md#searching-a-directory) |
| [`assert_dir_matches`](src/assert.file.bash) | Asserts that a file of a directory matches a regular expression<br>[Searching a directory](docs/assertions-file.md#searching-a-directory) |
| [`assert_dir_matches_case`](src/assert.file.bash) | Asserts that a file of a directory matches a regular expression, case-sensitively<br>[Searching a directory](docs/assertions-file.md#searching-a-directory) |
| [`assert_dir_not_matches`](src/assert.file.bash) | Asserts that no file of a directory matches a regular expression<br>[Searching a directory](docs/assertions-file.md#searching-a-directory) |
| [`assert_dir_not_matches_case`](src/assert.file.bash) | Asserts that no file of a directory matches a regular expression, case-sensitively<br>[Searching a directory](docs/assertions-file.md#searching-a-directory) |
| [`assert_dirs_equal`](src/assert.file.bash) | Asserts that two directories are equal<br>[Directories and symlinks](docs/assertions-file.md#directories-and-symlinks) |
| [`assert_symlink_exists`](src/assert.file.bash) | Asserts that a symbolic link exists<br>[Directories and symlinks](docs/assertions-file.md#directories-and-symlinks) |
| [`assert_symlink_not_exists`](src/assert.file.bash) | Asserts that a symbolic link does not exist<br>[Directories and symlinks](docs/assertions-file.md#directories-and-symlinks) |
| [`assert_symlink_target`](src/assert.file.bash) | Asserts that a symbolic link points to a target<br>[Symlink targets](docs/assertions-file.md#symlink-targets) |
| [`assert_symlink_not_target`](src/assert.file.bash) | Asserts that a symbolic link does not point to a target<br>[Symlink targets](docs/assertions-file.md#symlink-targets) |
| [`assert_git_repo`](src/assert.git.bash) | Asserts that a directory is a git repository<br>[Git assertions](docs/assertions-git.md#git-assertions) |
| [`assert_git_not_repo`](src/assert.git.bash) | Asserts that a directory is not a git repository<br>[Git assertions](docs/assertions-git.md#git-assertions) |
| [`assert_git_clean`](src/assert.git.bash) | Asserts that a git repository is clean<br>[Git assertions](docs/assertions-git.md#git-assertions) |
| [`assert_git_not_clean`](src/assert.git.bash) | Asserts that a git repository is not clean<br>[Git assertions](docs/assertions-git.md#git-assertions) |
| [`assert_git_file_tracked`](src/assert.git.bash) | Asserts that a file is tracked in git<br>[Git assertions](docs/assertions-git.md#git-assertions) |
| [`assert_git_file_not_tracked`](src/assert.git.bash) | Asserts that a file is not tracked in git<br>[Git assertions](docs/assertions-git.md#git-assertions) |
| [`assert_json_valid`](src/assert.json.bash) | Asserts that a value is a valid JSON document<br>[JSON assertions](docs/assertions-json.md#json-assertions) |
| [`assert_json_equal`](src/assert.json.bash) | Asserts that a JSON document equals another one<br>[Comparing documents](docs/assertions-json.md#comparing-documents) |
| [`assert_json_path_equal`](src/assert.json.bash) | Asserts that a path of a JSON document holds a value<br>[Comparing documents](docs/assertions-json.md#comparing-documents) |
| [`assert_json_path_exists`](src/assert.json.bash) | Asserts that a path exists in a JSON document<br>[Paths](docs/assertions-json.md#paths) |
| [`assert_json_path_not_exists`](src/assert.json.bash) | Asserts that a path does not exist in a JSON document<br>[Paths](docs/assertions-json.md#paths) |
| [`assert_output_equals_snapshot`](src/assert.snapshot.bash) | Asserts that the output of the last command equals a stored snapshot<br>[Snapshot assertions](docs/assertions-snapshot.md#snapshot-assertions) |
| [`assert_stderr_equals_snapshot`](src/assert.snapshot.bash) | Asserts that the standard error of the last command equals a stored snapshot<br>[Snapshot assertions](docs/assertions-snapshot.md#snapshot-assertions) |
| [`assert_string_equals_snapshot`](src/assert.snapshot.bash) | Asserts that a string equals a stored snapshot<br>[Snapshot assertions](docs/assertions-snapshot.md#snapshot-assertions) |
| [`assert_file_equals_snapshot`](src/assert.snapshot.bash) | Asserts that the contents of a text file equal a stored snapshot<br>[Snapshot assertions](docs/assertions-snapshot.md#snapshot-assertions) |
| [`assert_output_equals_template`](src/assert.template.bash) | Asserts that the output of the last command equals a template<br>[Template assertions](docs/assertions-template.md#template-assertions) |
| [`assert_stderr_equals_template`](src/assert.template.bash) | Asserts that the standard error of the last command equals a template<br>[Template assertions](docs/assertions-template.md#template-assertions) |
| [`assert_string_equals_template`](src/assert.template.bash) | Asserts that a string equals a template<br>[Template assertions](docs/assertions-template.md#template-assertions) |
| [`assert_assertion_passes`](src/assert.assertion.bash) | Asserts that an assertion passes<br>[Verdict](docs/assertions-assertion.md#verdict) |
| [`assert_assertion_fails`](src/assert.assertion.bash) | Asserts that an assertion fails<br>[Verdict](docs/assertions-assertion.md#verdict) |
| [`assert_assertion_fails_with_title`](src/assert.assertion.bash) | Asserts that an assertion fails with a title<br>[Title and message](docs/assertions-assertion.md#title-and-message) |
| [`assert_assertion_fails_contains`](src/assert.assertion.bash) | Asserts that an assertion fails with a message that contains a substring<br>[Title and message](docs/assertions-assertion.md#title-and-message) |
| [`assert_assertion_fails_contains_case`](src/assert.assertion.bash) | Asserts that an assertion fails with a message that contains a substring, case-sensitively<br>[Title and message](docs/assertions-assertion.md#title-and-message) |
| [`cleanup_register`](src/cleanup.bash) | Registers a command to run once the current test has finished<br>[Cleanup](docs/cleanup.md#cleanup) |
| [`cleanup_run`](src/cleanup.bash) | Runs the registered commands in reverse order. Call from `teardown()`<br>[Cleanup](docs/cleanup.md#composing-with-your-teardown) |
| [`cleanup_registry_path`](src/cleanup.bash) | Resolves the file the registry is stored in<br>[Cleanup sandbox](docs/cleanup.md#cleanup-sandbox) |
| [`retry_run`](src/retry.bash) | Runs a command until it succeeds or until a bound is reached<br>[Retry](docs/retry.md#retry) |
| [`process_start`](src/process.bash) | Starts a command in the background under a name<br>[Starting a process](docs/processes.md#starting-a-process) |
| [`process_wait_matches`](src/process.bash) | Waits until the output of a process matches a regular expression, ignoring case<br>[Waiting for output](docs/processes.md#waiting-for-output) |
| [`process_wait_matches_case`](src/process.bash) | Waits until the output of a process matches a regular expression, case-sensitively<br>[Waiting for output](docs/processes.md#waiting-for-output) |
| [`process_stop`](src/process.bash) | Stops a process together with the processes it started<br>[Stopping a process](docs/processes.md#stopping-a-process) |
| [`process_output`](src/process.bash) | Prints what a process has written so far<br>[Background processes](docs/processes.md#background-processes) |
| [`process_status`](src/process.bash) | Prints the exit status of a process that has exited<br>[Background processes](docs/processes.md#background-processes) |
| [`file_mktouch`](src/file.bash) | Creates a file and any missing parent directories<br>[File utilities](docs/files.md#file-utilities) |
| [`file_trim`](src/file.bash) | Removes the last line of a file in place<br>[File utilities](docs/files.md#file-utilities) |
| [`file_read_env`](src/file.bash) | Evaluates an expression with the variables from the `./.env` file in scope<br>[File utilities](docs/files.md#file-utilities) |
| [`file_backup_path`](src/file.bash) | Resolves the backup location of a file<br>[File backups](docs/files.md#file-backups) |
| [`file_add_var`](src/file.bash) | Appends a variable assignment to a file, backing the file up first<br>[File backups](docs/files.md#file-backups) |
| [`file_restore`](src/file.bash) | Restores a file from the backup taken by `file_add_var`<br>[File backups](docs/files.md#file-backups) |
| [`script_load_functions`](src/script.bash) | Loads named functions from a script without running anything else in it<br>[Load functions](docs/scripts.md#load-functions) |
| [`script_list_commands`](src/script.bash) | Lists the external commands a script refers to without running it<br>[List commands](docs/scripts.md#list-commands) |
| [`env_isolate`](src/env.bash) | Replaces the inherited environment with one that is the same everywhere. Call from `setup()`<br>[Environment](docs/environment.md#environment) |
| [`skip_unless_command`](src/skip.bash) | Skips the test unless every listed command is available<br>[Commands](docs/skip.md#commands) |
| [`skip_on_platform`](src/skip.bash) | Skips the test on any of the listed platforms<br>[Platforms](docs/skip.md#platforms) |
| [`skip_unless_platform`](src/skip.bash) | Skips the test unless it runs on one of the listed platforms<br>[Platforms](docs/skip.md#platforms) |
| [`fixture_prepare_dir`](src/fixture.bash) | Creates an empty directory for a fixture, removing any existing content<br>[Fixtures](docs/fixtures.md#fixtures) |
| [`fixture_export_codebase`](src/fixture.bash) | Exports the codebase at the latest commit to a destination directory<br>[Fixtures](docs/fixtures.md#fixtures) |
| [`fixture_create_dir`](src/fixture.bash) | Creates a file tree from an archive read from STDIN<br>[Fixture trees](docs/fixtures.md#fixture-trees) |
| [`fixture_dump_dir`](src/fixture.bash) | Prints a directory as an archive<br>[Fixture trees](docs/fixtures.md#fixture-trees) |
| [`fixture_assert_dir`](src/fixture.bash) | Asserts that a directory holds the file tree of an archive read from STDIN<br>[Fixture trees](docs/fixtures.md#fixture-trees) |
| [`fixture_create_repo`](src/fixture.bash) | Creates a git repository with `main` as the initial branch<br>[Git repositories](docs/fixtures.md#git-repositories) |
| [`fixture_create_commit`](src/fixture.bash) | Writes files into a git repository, commits every change and prints the SHA<br>[Git repositories](docs/fixtures.md#git-repositories) |
| [`dataprovider_run`](src/dataprovider.bash) | Runs the cases held in the `TEST_CASES` array<br>[Flat array](docs/dataprovider.md#flat-array) |
| [`dataprovider_run_cases`](src/dataprovider.bash) | Runs the cases that a function declares<br>[Declared cases](docs/dataprovider.md#declared-cases) |
| [`dataprovider_case`](src/dataprovider.bash) | Declares and runs one case<br>[Declared cases](docs/dataprovider.md#declared-cases) |
| [`dataprovider_case_status`](src/dataprovider.bash) | Declares and runs one case that also expects an exit status<br>[Exit status and output](docs/dataprovider.md#exit-status-and-output) |
| [`dataprovider_matrix`](src/dataprovider.bash) | Expands value lists into their cartesian product<br>[Matrix](docs/dataprovider.md#matrix) |
| [`mock_setup`](src/mock.bash) | Sets mocking up. Call from `setup()`<br>[Setup functions](docs/mocking.md#setup-functions) |
| [`mock_create`](src/mock.bash) | Creates a mock program that can be tracked<br>[Setup functions](docs/mocking.md#setup-functions) |
| [`mock_command`](src/mock.bash) | Mocks the provided command<br>[Setup functions](docs/mocking.md#setup-functions) |
| [`mock_function`](src/mock.bash) | Replaces a shell function with a mock<br>[Mocking functions](docs/mocking.md#mocking-functions) |
| [`mock_function_restore`](src/mock.bash) | Restores a function that `mock_function` replaced<br>[Mocking functions](docs/mocking.md#mocking-functions) |
| [`mock_set_output`](src/mock.bash) | Sets the output of the mock<br>[Setup functions](docs/mocking.md#setup-functions) |
| [`mock_set_stderr`](src/mock.bash) | Sets the text the mock writes to STDERR<br>[Setup functions](docs/mocking.md#setup-functions) |
| [`mock_set_status`](src/mock.bash) | Sets the exit status of the mock<br>[Setup functions](docs/mocking.md#setup-functions) |
| [`mock_set_side_effect`](src/mock.bash) | Sets shell code to run when the mock executes<br>[Setup functions](docs/mocking.md#setup-functions) |
| [`mock_set_strict`](src/mock.bash) | Rejects the calls the mock's expectations do not cover<br>[Strictness](docs/mocking.md#strictness) |
| [`mock_set_strict_stop`](src/mock.bash) | Stops the script under test when the mock rejects a call<br>[Stopping the script on a rejected call](docs/mocking.md#stopping-the-script-on-a-rejected-call) |
| [`mock_set_forward`](src/mock.bash) | Runs the real command for calls no specification accepts<br>[Argument specifications](docs/mocking.md#argument-specifications) |
| [`mock_set_record_stdin`](src/mock.bash) | Records what the mock receives on STDIN<br>[Recorded input](docs/mocking.md#recorded-input) |
| [`mock_spec_add`](src/mock.bash) | Adds an argument specification to the mock<br>[Argument specifications](docs/mocking.md#argument-specifications) |
| [`mock_spec_arg`](src/mock.bash) | Constrains one argument position of a specification<br>[Argument specifications](docs/mocking.md#argument-specifications) |
| [`mock_spec_env`](src/mock.bash) | Constrains one environment variable of a specification<br>[Environment constraints](docs/mocking.md#environment-constraints) |
| [`mock_spec_count`](src/mock.bash) | Pins the number of arguments a specification accepts<br>[Argument specifications](docs/mocking.md#argument-specifications) |
| [`mock_spec_set_output`](src/mock.bash) | Sets the output a specification responds with<br>[Argument specifications](docs/mocking.md#argument-specifications) |
| [`mock_spec_set_stderr`](src/mock.bash) | Sets the text a specification writes to STDERR<br>[Argument specifications](docs/mocking.md#argument-specifications) |
| [`mock_spec_set_status`](src/mock.bash) | Sets the exit status a specification responds with<br>[Argument specifications](docs/mocking.md#argument-specifications) |
| [`mock_spec_set_side_effect`](src/mock.bash) | Sets shell code a specification runs<br>[Argument specifications](docs/mocking.md#argument-specifications) |
| [`mock_log_exclude`](src/mock.bash) | Excludes commands from sequence comparisons<br>[Call log](docs/mocking.md#call-log) |
| [`mock_log_print`](src/mock.bash) | Returns every recorded call, in order<br>[Call log](docs/mocking.md#call-log) |
| [`mock_log_suggest`](src/mock.bash) | Returns test code that accepts the recorded calls<br>[Suggested specifications](docs/mocking.md#suggested-specifications) |
| [`mock_get_call_num`](src/mock.bash) | Returns the number of times the mock was called<br>[Assertion functions](docs/mocking.md#assertion-functions) |
| [`mock_get_call_args`](src/mock.bash) | Returns the arguments the mock was called with<br>[Assertion functions](docs/mocking.md#assertion-functions) |
| [`mock_get_call_user`](src/mock.bash) | Returns the user the mock was called with<br>[Assertion functions](docs/mocking.md#assertion-functions) |
| [`mock_get_call_env`](src/mock.bash) | Returns an environment variable value from a mock call<br>[Assertion functions](docs/mocking.md#assertion-functions) |
| [`mock_assert_call_args`](src/mock.bash) | Asserts the arguments the mock was called with<br>[Assertion functions](docs/mocking.md#assertion-functions) |
| [`mock_get_call_stdin`](src/mock.bash) | Returns what the mock received on STDIN<br>[Recorded input](docs/mocking.md#recorded-input) |
| [`mock_assert_call_stdin`](src/mock.bash) | Asserts what the mock received on STDIN<br>[Recorded input](docs/mocking.md#recorded-input) |
| [`mock_assert_calls`](src/mock.bash) | Asserts the ordered sequence of every mocked call<br>[Call log](docs/mocking.md#call-log) |
| [`mock_assert_calls_in_order`](src/mock.bash) | Asserts that calls happened in order, with other calls allowed in between<br>[Call log](docs/mocking.md#call-log) |
| [`mock_assert_no_calls`](src/mock.bash) | Asserts that no mocked command outside the excluded ones was called<br>[Call log](docs/mocking.md#call-log) |
| [`mock_assert_called`](src/mock.bash) | Asserts that a command was called<br>[Call log](docs/mocking.md#call-log) |
| [`mock_assert_not_called`](src/mock.bash) | Asserts that a command was not called<br>[Call log](docs/mocking.md#call-log) |
| [`mock_assert_call_count`](src/mock.bash) | Asserts that a command was called an exact number of times<br>[Call log](docs/mocking.md#call-log) |
| [`mock_assert_call_count_at_least`](src/mock.bash) | Asserts that a command was called at least a number of times<br>[Call log](docs/mocking.md#call-log) |
| [`mock_assert_call_count_at_most`](src/mock.bash) | Asserts that a command was called at most a number of times<br>[Call log](docs/mocking.md#call-log) |
| [`mock_verify`](src/mock.bash) | Asserts that every expectation was met<br>[Strictness](docs/mocking.md#strictness) |
| [`mock_sandbox_enable`](src/mock.bash) | Enables sandbox mode. Arguments seed the allow-list<br>[Sandbox mode](docs/mocking.md#sandbox-mode) |
| [`mock_sandbox_allow`](src/mock.bash) | Allows commands to run for real<br>[Sandbox mode](docs/mocking.md#allowing-a-command-to-run-for-real) |
| [`mock_sandbox_disable`](src/mock.bash) | Restores the `PATH` saved when the mode was enabled<br>[Sandbox mode](docs/mocking.md#sandbox-mode) |
| [`mock_sandbox_enabled`](src/mock.bash) | Reports whether sandbox mode is enabled<br>[Sandbox mode](docs/mocking.md#sandbox-mode) |
| [`mock_sandbox_report`](src/mock.bash) | Prints the denied and the escaped commands<br>[What escaped](docs/mocking.md#what-escaped) |
| [`mock_path_check`](src/mock.bash) | Warns when `PATH` changed after `mock_setup`<br>[When PATH is rewritten](docs/mocking.md#when-path-is-rewritten) |
| [`steps_run`](src/steps.bash) | Runs the `setup` or the `assert` phase of the `STEPS` array<br>[Step runner](docs/steps.md#step-runner) |
| [`tui_run`](src/tui.bash) | Runs the script named by `SCRIPT_FILE`, feeding it answers on STDIN<br>[Interactive scripts](docs/tui.md#interactive-scripts) |
| [`tui_run_pty`](src/tui.bash) | Runs the script in a pseudo-terminal, answering each prompt as it appears<br>[Pseudo-terminal](docs/tui.md#pseudo-terminal) |
| [`tui_keys`](src/tui.bash) | Prints an answer for `tui_run_pty` that presses keys<br>[Keys](docs/tui.md#keys) |
| [`tui_assert_prompts`](src/tui.bash) | Asserts the prompts appeared in order, ignoring case<br>[Prompt order](docs/tui.md#prompt-order) |
| [`tui_assert_prompts_case`](src/tui.bash) | Asserts the prompts appeared in order, case-sensitively<br>[Prompt order](docs/tui.md#prompt-order) |

## 🤝 Contributing

See [`CONTRIBUTING.md`](CONTRIBUTING.md) for local development setup, the linting and testing commands, and the release procedure.

---
_This repository was created using the [Scaffold](https://getscaffold.dev/) project template_
