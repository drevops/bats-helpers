# Migration

Follow this page to update tests that use the removed names. Replace each function, variable, argument and value with its replacement from the tables.

A removed function fails with `command not found`. These don't fail on their own, so search your tests for them:

- **A removed function called with `run`** exits with status 127, so a following `assert_failure` still passes.
- **Removed variables** are ignored, and the default applies.
- **The third argument** of `assert_files_equal` and `assert_files_not_equal` is ignored, so whitespace changes count as a difference. An `assert_files_not_equal <a> <b> 1` call can then pass when it should fail.
- **The `nothing` answer** reaches the script as text.

## Functions

| Removed | Replacement | Notes |
| --- | --- | --- |
| `assert_contains` | `assert_string_contains` | Arguments swap: the old form took the needle first, the replacement takes the string first. |
| `assert_not_contains` | `assert_string_not_contains` | Arguments swap, as above. |
| `random_string` | `string_random` | |
| `assert_not_git_repo` | `assert_git_not_repo` | |
| `assert_git_file_is_tracked` | `assert_git_file_tracked` | |
| `assert_git_file_is_not_tracked` | `assert_git_file_not_tracked` | |
| `mktouch` | `file_mktouch` | |
| `trim_file` | `file_trim` | |
| `read_env` | `file_read_env` | |
| `add_var_to_file` | `file_add_var` | |
| `restore_file` | `file_restore` | |
| `run_steps` | `steps_run` | |
| `setup_mock` | `mock_setup` | |

Each replacement keeps the arguments, the standard output and the return semantics, so you only change the name. The 2 `contains` functions are the exception. The old ones take the needle first and the replacements take the string first, so swap the arguments as well:

```bash
assert_contains "needle" "some needle in a haystack"

assert_string_contains "some needle in a haystack" "needle"
```

## Variables

| Removed | Replacement | Notes |
| --- | --- | --- |
| `BATS_MOCK_TMPDIR` | `BATS_HELPERS_MOCK_TMPDIR` | |
| `_USER` | `BATS_HELPERS_MOCK_USER` | |
| `ASSERT_DIR_EXCLUDE` | `BATS_HELPERS_ASSERT_DIR_EXCLUDE` | An array. |
| `RUN_STEPS_DEBUG` | `BATS_HELPERS_STEPS_DEBUG` | |
| `BATS_FIXTURE_EXPORT_CODEBASE_ENABLED` | `BATS_HELPERS_FIXTURE_EXPORT_CODEBASE_ENABLED` | |
| `BATS_HELPERS_BACKUP_DIR` | `BATS_HELPERS_FILE_BACKUP_DIR` | |
| `BATS_HELPERS_DEPRECATION_QUIET` | None | The library prints no deprecation notices, so remove it. |

`mock_setup` exports the mock directory as `BATS_HELPERS_MOCK_TMPDIR`. The error message for a missing directory names this variable too, so update a test that asserts on `Set BATS_MOCK_TMPDIR to a writable directory`.

## Arguments and values

| Removed | Replacement | Notes |
| --- | --- | --- |
| `assert_failure --status <n>` | `assert_failure_status <n>` | For status `0`, use `assert_success`. |
| `assert_files_equal <a> <b> 1` | `assert_files_equal_ignore_spaces <a> <b>` | For `assert_files_equal <a> <b> 0`, drop the `0`. |
| `assert_files_not_equal <a> <b> 1` | `assert_files_not_equal_ignore_spaces <a> <b>` | As above. |
| `nothing` as a TUI answer | an empty string | `declare -a answers=("nothing")` becomes `declare -a answers=("")`. |

An empty string sends a blank line:

```bash
tui_run "My site" "nothing" "yes"

tui_run "My site" "" "yes"
```

## Behavior changes

These names are unchanged, so review the calls when you upgrade.

| Surface | Before | Now |
| --- | --- | --- |
| `assert_dir_contains_string`, `assert_dir_not_contains_string` | Case-sensitive; the string was read as a `grep` basic regular expression; the matched file list was printed to STDOUT | Case-insensitive and literal, with `_case` twins; a regular expression search is `assert_dir_matches` and friends, reading extended regular expressions; matched files are reported inside the failure report only |
| `assert_git_file_tracked`, `assert_git_file_not_tracked` | A failure printed no message, and a directory with a broken `.git` counted as a repository | A failure is reported like any other assertion's, and a directory with a broken `.git` fails as `Directory is not a git repository` |
| `assert_file_mode` | The group and other write bits were cleared before the comparison, so a `666` file passed as `644` and failed as `666`. macOS also left out the setuid, setgid and sticky bits | The exact mode is compared on every platform, including the setuid, setgid and sticky bits. Assert the real mode, such as `664` or `4755`, or set `umask 022` before the file is created |
| `mock_set_output`, `mock_set_status`, `mock_set_side_effect`, `mock_spec_set_output`, `mock_spec_set_status`, `mock_spec_set_side_effect` | The value was written with `echo -e`, so a value of `-n`, `-e` or `-E` was read as a flag and swallowed, and a backslash escape such as `\n` was expanded | The value is written literally and reaches the caller unchanged. Write a multi-line response with ANSI-C quoting: `mock_set_output "${mock}" $'AccessDenied\n403'` |
| `mock_create`, `mock_command` | A call that a mock's expectations did not cover was answered with the default status and output | Mocks are strict by default, and such a call fails with `Mock 'git' received a call that no expectation covers: git 'log'`. Declare the uncovered calls, or set `BATS_HELPERS_MOCK_STRICT=0` before the first mock is created |
| `steps_run` | A `@` step carrying a newline was truncated at it, silently dropping the status, the output and the side effect | Such a step is rejected. Keep it on one line, continuing a long one with a trailing `\`, and write a newline in its output as `\n`, which the output field expands |
| `cleanup_run` | Lines written straight to the registry file ran too | Only a command that the test or its subshells registered with `cleanup_register` runs, and any other line fails the cleanup. Register a cleanup in the test, not from a script that the test runs. `cleanup_register` needs `od`, and `sha256sum` or `shasum` |
| `file_add_var`, `file_restore` | A symlink was followed, and its target was changed | A symlink fails as `File is a symlink, but should not be`. Pass the path of the target |
| `fixture_create_repo`, `fixture_create_commit` | The content filters and the hooks in the git configuration of the repository ran, and a commit was signed when the repository turned signing on | None of them runs, so a commit holds the content as written. For a filtered or signed commit, run `git` in the test |
| `fixture_create_commit`, the git assertions | Git downloaded the missing objects of a partial clone | Nothing is downloaded, so a call that needs a missing object fails. Fetch the objects first |
| `fixture_create_commit` | A repository could keep its references in another directory | Such a repository is refused. Create the repository with `fixture_create_repo` |
| `mock_get_call_env` | A variable that the call didn't export could resolve to an unexported variable of the test | Only the environment of the call and exported variables are read, so the value is empty |
| `mock_sandbox_report` and the message of a denied command | The name was printed as is | A name with spaces, line breaks or control characters is printed with shell escapes, such as `my\ command` |
