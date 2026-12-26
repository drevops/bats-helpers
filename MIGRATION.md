# Migration

Follow this page to update tests that use the removed names. Replace each function, variable, argument and value with its replacement from the tables, or remove it when the table lists none.

A test that calls a removed function fails with `command not found`. Search your tests for the following cases, because they don't fail by themselves:

- **A removed function called with `run`** exits with status 127, so a following `assert_failure` still passes.
- **Removed variables** are ignored, and the default applies.
- **The third argument** of `assert_files_equal` and `assert_files_not_equal` is ignored, so whitespace changes count as a difference. An `assert_files_not_equal <a> <b> 1` call can then pass when it should fail.
- **The `nothing` answer** of the TUI helpers reaches the script under test as text.

## Functions

| Removed | Replacement | Notes |
| --- | --- | --- |
| `assert_contains` | `assert_string_contains` | Arguments swap: the old form took the needle first, the replacement takes the string first. |
| `assert_not_contains` | `assert_string_not_contains` | The arguments swap here too. |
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

Except for the 2 `contains` functions, each replacement keeps the arguments, the standard output and the return semantics, so you only change the name. For the 2 `contains` functions, swap the arguments as well:

```bash
# Before.
assert_contains "needle" "some needle in a haystack"

# After.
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
| `assert_files_not_equal <a> <b> 1` | `assert_files_not_equal_ignore_spaces <a> <b>` | For `assert_files_not_equal <a> <b> 0`, drop the `0`. |
| `nothing` as a TUI answer | an empty string | `declare -a answers=("nothing")` becomes `declare -a answers=("")`. |

An empty string sends a blank line:

```bash
# Before.
tui_run "My site" "nothing" "yes"

# After.
tui_run "My site" "" "yes"
```

## Behavior changes

These names are unchanged, so review the calls when you upgrade.

| Surface | Before | Now |
| --- | --- | --- |
| `assert_dir_contains_string`, `assert_dir_not_contains_string` | Case-sensitive; the string was read as a `grep` basic regular expression; the matched file list was printed to STDOUT | Case-insensitive and literal, with `_case` twins; a regular expression search is `assert_dir_matches` and friends, reading extended regular expressions; matched files are reported inside the failure report only |
| `assert_git_file_tracked`, `assert_git_file_not_tracked` | A failure printed no message, and a directory with a broken `.git` counted as a repository | A failure is reported like any other assertion's, and a directory with a broken `.git` fails as `Directory is not a git repository` |
| `assert_file_mode` | The group and other write bits were cleared before the comparison, so for a `666` file, asserting `644` passed and asserting `666` failed. macOS also left out the setuid, setgid and sticky bits | The exact mode is compared on every platform, including the setuid, setgid and sticky bits. Assert the real mode, such as `664` or `4755`, or set `umask 022` before the file is created |
| `mock_set_output`, `mock_set_status`, `mock_set_side_effect`, `mock_spec_set_output`, `mock_spec_set_status`, `mock_spec_set_side_effect` | The value was written with `echo -e`, so a value of `-n`, `-e` or `-E` was read as a flag and swallowed, and a backslash escape such as `\n` was expanded | The value is written literally and reaches the caller unchanged. Write a multi-line response with ANSI-C quoting: `mock_set_output "${mock}" $'AccessDenied\n403'` |
| `mock_create`, `mock_command` | A call that a mock's expectations didn't cover was answered with the default status and output | Mocks are strict by default, and such a call fails with `Mock 'git' received a call that no expectation covers: git 'log'`. Declare the uncovered calls, or set `BATS_HELPERS_MOCK_STRICT=0` before the first mock is created |
| `steps_run` | A `@` step carrying a newline was truncated at it, silently dropping the status, the output and the side effect | Such a step is rejected. Keep it on 1 line. In a double-quoted step, a trailing `\` continues the line. Write a newline in its output as `\n`, which the output field expands |
| `file_read_env` | A variable that was already exported kept its value during the evaluation, and a direct call left the value from `./.env` behind | The value from `./.env` applies during the evaluation, and the exported variable gets its previous value back afterwards |

## Stricter calls

A call that passed before can fail or give another result when it breaks one of these rules:

| Surface | Rule | What to change |
| --- | --- | --- |
| `assert_success`, `assert_failure`, `assert_failure_clean` | An unset, empty or non-numeric `$status` fails as `Exit status was not captured. Run the command with 'run'.` | Run the command with `run` before the assertion |
| `cleanup_run` | Runs only the commands that the test or its subshells registered with `cleanup_register`. Any other line in the file that holds the registered commands fails the cleanup | Register a cleanup in the test, not from a script that the test runs |
| `cleanup_register` | Needs `od`, and `sha256sum` or `shasum` | Install the missing commands |
| `file_add_var`, `file_restore` | A symlink fails as `File is a symlink, but should not be` | Pass the path of the target |
| `assert_file_not_contains`, `assert_file_not_matches`, `assert_file_not_matches_format`, `assert_dir_not_contains_string`, `assert_dir_not_matches` and their `_case` twins | A path that doesn't exist fails. For the file assertions, a directory or a glob fails too | Correct the path. When the path is meant to be missing, use `assert_file_not_exists` or `assert_dir_not_exists` |
| `assert_dirs_equal` | Symlinks are compared by their target. A special file, such as a named pipe, and an unreadable directory fail | Create the same symlinks in both directories, and remove special files |
| `dataprovider_case` | A call without a label and an expected value fails the run, even when a valid case follows it | Pass both values. The label can be empty |
| `mock_assert_not_called`, `mock_assert_call_count`, `mock_assert_call_count_at_most` | Calls of a command whose name holds a space are counted | Correct the expected number of calls |
| `assert_assertion_fails_with_title`, `assert_function_not_leaks`, `assert_function_not_leaks_except` | A difference in case counts, even with `shopt -s nocasematch` | Write the title in its exact case, and fix or list the leaked variable |
| `dataprovider_matrix`, `env_isolate`, `script_list_commands` | A difference in case counts, even with `shopt -s nocasematch` | Pass indexed arrays only to `dataprovider_matrix`, name each variable to keep in its exact case, and expect the commands that are spelled like a keyword in another case |
| The git assertions | Missing objects of a partial clone aren't downloaded, so a call that needs one fails | Fetch the objects first |
| `mock_get_call_env` | The result is the value in the environment of the mocked command. For a variable that isn't in it, the result is the value that the test exports now, or an empty value | Export the variable before the call |
| `mock_sandbox_report` and the message for a command that sandbox mode denies | A name with spaces, line breaks or control characters is printed with shell escapes, such as `my\ command` | Update a test that asserts on such a name |
