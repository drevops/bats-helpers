# Background processes

Follow this page to run a server or another long process beside a test. Start the process under a name, wait until it's ready and let the cleanup stop it:

```bash
teardown() {
  cleanup_run
}

@test "Server answers" {
  process_start server ./server.sh --port 8080
  process_wait_matches server "listening on port [0-9]+"

  run curl -sf "http://localhost:8080/health"
  assert_success
}
```

Source: [`src/process.bash`](../src/process.bash)

| Function                    | Description                                                              | Arguments                      | Returns     |
|-----------------------------|--------------------------------------------------------------------------|--------------------------------|-------------|
| `process_start`             | Starts a command in the background under a name                          | `name`, `command`, `[args...]` | None        |
| `process_wait_matches`      | Waits until the output matches a regular expression, ignoring case       | `name`, `pattern`              | None        |
| `process_wait_matches_case` | Waits until the output matches a regular expression, case-sensitively    | `name`, `pattern`              | None        |
| `process_stop`              | Stops a process together with the processes it started                   | `name`                         | None        |
| `process_output`            | Prints what the process has written to STDOUT and STDERR so far          | `name`                         | Output      |
| `process_status`            | Prints the exit status. Fails while the process is running               | `name`                         | Exit status |

| Variable                            | Description                                                                  |
|-------------------------------------|------------------------------------------------------------------------------|
| `BATS_HELPERS_PROCESS_TIMEOUT`      | Whole seconds to wait for the output to match. Defaults to `30`              |
| `BATS_HELPERS_PROCESS_STOP_TIMEOUT` | Whole seconds between `SIGTERM` and `SIGKILL` when stopping. Defaults to `5` |

## Starting a process

A name holds letters, digits, `.`, `_` and `-`, and doesn't start with a dot. It belongs to the current test. You can use the name again after the process and every process in its group stop.

The command can be a function. It runs with an empty STDIN and, as under `run`, without `set -e`. The output is kept in `${BATS_TEST_TMPDIR}`, so start a process from a test or from `setup`. `process_start` fails in `setup_file`.

`process_start` closes every file descriptor the command would inherit from BATS. A process started with a plain `&` keeps them open, and BATS then hangs after the last test until that process ends.

## Waiting for output

The pattern is an extended regular expression, matched against everything the process has written, so `^` and `$` anchor to the whole output. See [match modes](match-modes.md).

Waiting ends as soon as the pattern appears. It fails when the deadline passes, or at once when the process exits without having printed a match:

```text
-- Process exited before its output matched regular expression --
process            : server
status             : 1
regular expression : listening on port [0-9]+
match mode         : regex
case               : insensitive
output             : Port 8080 is already in use
--
```

A program that writes to a file can hold its output back until a buffer fills. If a pattern never appears, turn that buffering off in the program.

To wait for a condition other than output, use [`retry_run`](retry.md). `process_status` fails while the process is running, so this waits for it to exit:

```bash
process_start job ./job.sh
retry_run 50 0.1 process_status job

assert_equal 0 "$(process_status job)"
assert_string_contains "$(process_output job)" "Done"
```

## Stopping a process

`process_start` registers `process_stop` with [`cleanup_register`](cleanup.md), so [`cleanup_run`](cleanup.md#composing-with-your-teardown) stops whatever is still running, whether the test passed or failed. Without a `cleanup_run` in `teardown`, the process keeps running after the test.

Call `process_stop` to stop a process earlier. It sends `SIGTERM` to the process and everything it started, waits for `BATS_HELPERS_PROCESS_STOP_TIMEOUT`, then sends `SIGKILL` to whatever is left. A process ended by a signal has the status `128` plus the signal number: `143` for `SIGTERM` and `137` for `SIGKILL`.

A program that moves itself into a new session, as a daemon does, is out of reach. Run it in the foreground instead.
