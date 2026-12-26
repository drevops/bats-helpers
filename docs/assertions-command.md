# Command assertions

Assertions for the output, the exit status and the standard error of a command run with `run`.

Source: [`src/assert.command.bash`](../src/assert.command.bash)

## Output

Call these assertions after you run a command with `run`.

| Function Name                       | Description                                          |
|-------------------------------------|------------------------------------------------------|
| `assert_success`                    | Asserts that a command succeeds                      |
| `assert_failure`                    | Asserts that a command fails                         |
| `assert_output`                     | Asserts that a command outputs an exact string       |
| `assert_output_contains`            | Asserts that output contains a substring             |
| `assert_output_not_contains`        | Asserts that output doesn't contain a substring     |
| `assert_output_matches`             | Asserts that output matches a regular expression     |
| `assert_output_not_matches`         | Asserts that output doesn't match a regular expression |
| `assert_output_matches_format`      | Asserts that output matches a format string          |
| `assert_output_not_matches_format`  | Asserts that output doesn't match a format string   |

`assert_success` and `assert_failure` take the exact expected output as an optional argument. `assert_output` and the assertions listed after it take the text to compare with. Without an argument, they read that text from STDIN:

```bash
assert_output <<'OUTPUT'
Reading config
Done
OUTPUT
```

The 6 `contains`, `matches` and `matches_format` assertions each have a `_case` twin that matches case-sensitively, such as `assert_output_contains_case`. See [Match modes](match-modes.md).

## Exit statuses

| Function Name                     | Description                                             |
|-----------------------------------|---------------------------------------------------------|
| `assert_status`                   | Asserts that a command exits with an exact status       |
| `assert_failure_status`           | Asserts that a command fails with an exact status       |
| `assert_failure_clean`            | Asserts that a command fails on its own, not because it was missing or killed |
| `assert_status_general_error`     | Asserts that a command exits with status `1`            |
| `assert_status_command_not_found` | Asserts that a command exits with status `127`          |

`assert_success` and `assert_failure` only tell `0` from any other status. Some tools exit with `2` for a usage error and with `1` for a runtime failure. To tell these apart, assert the status itself:

```bash
run ./script.sh --nonsense

assert_status 2
```

`assert_failure_status` also takes the expected output:

```bash
run ./script.sh --nonsense

assert_failure_status 2
assert_failure_status 2 "Usage: script.sh [--verbose] <path>"
```

`run` captures the exit status in `$status`. `assert_success`, `assert_failure` and the assertions in this section fail when `$status` is unset, empty or holds anything except digits:

```text
Exit status was not captured. Run the command with 'run'.
```

### Statuses that mean more than a failure

Some statuses mean that the shell failed to run the command or that a signal ended it. `assert_failure` passes on these too, so every report that prints a status names them:

```text
-- Command exited with an unexpected status --
expected : 2
actual   : 127 (command not found)
--
```

```text
-- Command failed --
status : 137 (killed by SIGKILL)
--
```

The shell returns these statuses:

- `126` for a command it found but couldn't run, named `command not executable`.
- `127` for a command it couldn't find, named `command not found`.
- Higher than `128` for a process that a signal ended. The signal name comes from the running platform.

A program can also exit with such a status itself, so a signal name shows only what the number stands for.

When a missing command is the expected outcome, assert it:

```bash
# 'run -127' stops bats warning about the status it would otherwise read as a
# mistake in the test.
run -127 ./wrapper.sh

assert_status_command_not_found
```

### Clean failures

Use `assert_failure_clean` when the test expects the code under test to report an error on purpose:

```bash
run ./script.sh --nonsense

assert_failure_clean
assert_failure_clean "Unknown option: --nonsense"
```

It takes the same optional output as `assert_failure`, and fails on `0`, `126`, `127` and any status that stands for a signal on the running platform:

```text
-- Command did not fail cleanly --
status : 127 (command not found)
--
```

Use it for error-path tests, where a missing dependency or a crash would otherwise pass as the expected error. Keep `assert_failure` when any status except `0` is acceptable. A high status that matches no signal, such as `255`, passes. When the code under test exits with one of the rejected statuses on purpose, name it with `assert_failure_status`.

## Standard error

| Function Name                       | Description                                                 |
|-------------------------------------|-------------------------------------------------------------|
| `assert_stderr`                     | Asserts that a command writes an exact string to STDERR     |
| `assert_stderr_contains`            | Asserts that STDERR contains a substring                    |
| `assert_stderr_not_contains`        | Asserts that STDERR doesn't contain a substring            |
| `assert_stderr_matches`             | Asserts that STDERR matches a regular expression            |
| `assert_stderr_not_matches`         | Asserts that STDERR doesn't match a regular expression     |
| `assert_stderr_matches_format`      | Asserts that STDERR matches a format string                 |
| `assert_stderr_not_matches_format`  | Asserts that STDERR doesn't match a format string          |
| `assert_stderr_empty`               | Asserts that a command wrote nothing to STDERR              |
| `assert_stderr_captured`            | Asserts that STDERR was captured separately from the output |

`assert_stderr` and the `contains`, `matches` and `matches_format` assertions also read the text from STDIN when you call them without an argument.

The 6 `contains`, `matches` and `matches_format` assertions each have a `_case` twin that matches case-sensitively. See [Match modes](match-modes.md).

`run` merges STDERR into `$output`. Pass `--separate-stderr` to capture the 2 streams apart. `$output` then holds only STDOUT, and the STDERR assertions read the captured STDERR:

```bash
bats_require_minimum_version 1.13.0

@test "the script warns without polluting stdout" {
  run --separate-stderr ./script.sh

  assert_success
  assert_output "the result"
  assert_stderr_contains "Warning:"
}
```

Without a `bats_require_minimum_version` declaration of `1.5.0` or newer, bats-core prints a `BW02` warning for every `run` that carries a flag.

Each of these assertions fails when `--separate-stderr` is missing:

```text
Stderr was not captured. Run the command with 'run --separate-stderr'.
```

Use `assert_stderr_captured` to make the same check on its own.

When the captured STDERR has text, the exit status assertions add it to their reports, so you can see why the command failed:

```text
-- Command failed --
status : 3
output : Reading /etc/app/config.yml
stderr : Error: config file not found
--
```

The next plain `run` clears `$stderr`. Pass `--separate-stderr` to the `run` whose STDERR you check, and assert directly after it.

## Escape sequences

| Function Name       | Description                                                     |
|---------------------|-----------------------------------------------------------------|
| `output_strip_ansi` | Removes ANSI escape sequences from the result of the last `run` |

Colored output has invisible escape sequences between its characters, so an assertion can fail on text that looks identical on screen. Call `output_strip_ansi` after `run` to assert on the plain text:

```bash
run ./script.sh --color

output_strip_ansi

assert_output_contains "Error: file not found"
```

It rewrites `$output` and rebuilds `$lines` from it, and does the same for `$stderr` and `$stderr_lines` when the command was run with `--separate-stderr`. The exit status stays as it was. The sequences it removes are those [`string_strip_ansi`](assertions-string.md#string-utilities) removes.

The result is what `run` would have captured from a command that printed plain text. Trailing newlines are trimmed, and a line that held only sequences is left out of `$lines`. After `run --keep-empty-lines`, both are kept. `run` doesn't record that option, so `output_strip_ansi` recognizes it by an empty line or a trailing newline in the captured text. Without either, it treats the output as captured without the option.

Assertions read the output as it was captured. To check the colors themselves, assert on the output before you call `output_strip_ansi`.
