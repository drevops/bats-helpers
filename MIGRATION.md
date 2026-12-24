# Migration

Every name below still works and will keep working until `v2.1`. When you use one, it prints a notice that names its replacement. The notice goes to file descriptor 3, so `run` and command substitutions don't capture it:

```text
Deprecated: 'assert_not_git_repo' will be removed in v2.1. Use 'assert_git_not_repo' instead.
```

Set `BATS_HELPERS_DEPRECATION_QUIET` to any non-empty value to silence those notices while you migrate:

```bash
export BATS_HELPERS_DEPRECATION_QUIET=1
```

A deprecated variable is used only when its replacement is unset or empty. An empty replacement falls back to the old name.

`BATS_HELPERS_ASSERT_DIR_EXCLUDE` is the exception, because it holds an array. It falls back only when it's *unset*, so a declared empty array takes precedence over `ASSERT_DIR_EXCLUDE`.

## Functions

| Deprecated | Replacement | Notes |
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

| Deprecated | Replacement | Notes |
| --- | --- | --- |
| `BATS_MOCK_TMPDIR` | `BATS_HELPERS_MOCK_TMPDIR` | |
| `_USER` | `BATS_HELPERS_MOCK_USER` | |
| `ASSERT_DIR_EXCLUDE` | `BATS_HELPERS_ASSERT_DIR_EXCLUDE` | An array. Set-but-empty counts as set, so an empty replacement does not fall back. |
| `RUN_STEPS_DEBUG` | `BATS_HELPERS_STEPS_DEBUG` | |
| `BATS_FIXTURE_EXPORT_CODEBASE_ENABLED` | `BATS_HELPERS_FIXTURE_EXPORT_CODEBASE_ENABLED` | |
| `BATS_HELPERS_BACKUP_DIR` | `BATS_HELPERS_FILE_BACKUP_DIR` | Renamed so the name carries its owning module, as every other variable does. |

`mock_setup` reads `BATS_MOCK_TMPDIR` but exports only `BATS_HELPERS_MOCK_TMPDIR`. Update a test that reads the mock directory after `mock_setup` to use the new name. The error message for a missing directory names the new variable too, so update a test that asserts on `Set BATS_MOCK_TMPDIR to a writable directory`.

## Arguments and values

| Deprecated | Replacement | Notes |
| --- | --- | --- |
| `assert_failure --status <n>` | `assert_failure_status <n>` | Behavior is unchanged. `--status 0` was already an error; use `assert_success`. |
| `assert_files_equal <a> <b> 1` | `assert_files_equal_ignore_spaces <a> <b>` | Only the `1` form is deprecated. `assert_files_equal <a> <b>` and `assert_files_equal <a> <b> 0` stay as they are. |
| `assert_files_not_equal <a> <b> 1` | `assert_files_not_equal_ignore_spaces <a> <b>` | As above. |
| `nothing` as a TUI answer | an empty string | `declare -a answers=("nothing")` becomes `declare -a answers=("")`. |

An empty string sends a blank line. `nothing` also sends one and prints a notice. After that special case is removed, `nothing` will reach the script as text:

```bash
tui_run "My site" "nothing" "yes"

tui_run "My site" "" "yes"
```

## Behavior changes

These names are unchanged and print no notice, so review the calls when you upgrade.

| Surface | Before | Now |
| --- | --- | --- |
| `assert_dir_contains_string`, `assert_dir_not_contains_string` | Case-sensitive; the string was read as a `grep` basic regular expression; the matched file list was printed to STDOUT | Case-insensitive and literal, with `_case` twins; a regular expression search is `assert_dir_matches` and friends, reading extended regular expressions; matched files are reported inside the failure report only |
| `assert_file_mode` | The group and other write bits were cleared before the comparison, so a `666` file passed as `644` and failed as `666`. macOS also left out the setuid, setgid and sticky bits | The exact mode is compared on every platform, including the setuid, setgid and sticky bits. Assert the real mode, such as `664` or `4755`, or set `umask 022` before the file is created |
| `mock_set_output`, `mock_set_status`, `mock_set_side_effect`, `mock_spec_set_output`, `mock_spec_set_status`, `mock_spec_set_side_effect` | The value was written with `echo -e`, so a value of `-n`, `-e` or `-E` was read as a flag and swallowed, and a backslash escape such as `\n` was expanded | The value is written literally and reaches the caller unchanged. Write a multi-line response with ANSI-C quoting: `mock_set_output "${mock}" $'AccessDenied\n403'` |
| `mock_create`, `mock_command` | A call that a mock's expectations did not cover was answered with the default status and output | Mocks are strict by default, and such a call fails with `Mock 'git' received a call that no expectation covers: git 'log'`. Declare the uncovered calls, or set `BATS_HELPERS_MOCK_STRICT=0` before the first mock is created |
| `steps_run` | A `@` step carrying a newline was truncated at it, silently dropping the status, the output and the side effect | Such a step is rejected. Keep it on one line, continuing a long one with a trailing `\`, and write a newline in its output as `\n`, which the output field expands |
