# Retry

Follow this page to wait for something that becomes true shortly, such as a [background process](processes.md) writing a file or a service starting. `retry_run` repeats a check until it succeeds:

```bash
@test "Server comes up" {
  process_start server ./start-server.sh

  retry_run 20 0.25 curl -sf "http://localhost:8080/health"
}
```

Source: [`src/retry.bash`](../src/retry.bash)

| Function    | Description                                                    | Arguments                                   | Returns |
|-------------|----------------------------------------------------------------|---------------------------------------------|---------|
| `retry_run` | Runs a command until it succeeds or until a bound is reached   | `attempts`, `delay`, `command`, `[args...]` | None    |

| Variable                      | Description                                                                             |
|-------------------------------|-----------------------------------------------------------------------------------------|
| `BATS_HELPERS_RETRY_TIMEOUT`  | Overall deadline in whole seconds, on top of the attempt count. Unset means no deadline  |
| `BATS_HELPERS_RETRY_ATTEMPTS` | Set by `retry_run` to the attempts made, which on success is the attempt that succeeded  |
| `BATS_HELPERS_RETRY_OUTPUT`   | Set by `retry_run` to the STDOUT and STDERR of the last attempt                          |
| `BATS_HELPERS_RETRY_ELAPSED`  | Set by `retry_run` to the whole seconds the retry spent                                  |

The first attempt runs immediately, and there is no wait after the last one. The delay can have a fraction.

You can retry any command, including the assertions of this library:

```bash
retry_run 10 0.5 assert_file_exists "${build_dir}/artifact.tar"
retry_run 10 0.5 assert_file_contains "${log}" "Ready"
```

To retry a pipeline, a redirection or several statements, put them in a function:

```bash
queue_is_drained() {
  [ "$(wc -l <"${queue}")" -eq 0 ]
}

retry_run 30 1 queue_is_drained
```

## Deadline

`BATS_HELPERS_RETRY_TIMEOUT` limits the whole retry in seconds:

```bash
export BATS_HELPERS_RETRY_TIMEOUT=10

retry_run 200 0.05 assert_file_exists "${socket}"
```

The retry ends at the first limit it reaches, the attempt count or the deadline. The deadline is checked after each failed attempt. It never interrupts an attempt that is running, so a slow command can overshoot it.

The deadline is in whole seconds, because `SECONDS` is the only clock available across the Bash versions the library supports.

## Reporting

A success on the first attempt is silent. A later success writes a notice to file descriptor 3, so you can see when a test starts to need more attempts:

```text
Retried: 'curl' succeeded on attempt 4 of 20 after 1 seconds.
```

The variables describe the last retry:

| Variable                      | Description                                                          |
|-------------------------------|----------------------------------------------------------------------|
| `BATS_HELPERS_RETRY_ATTEMPTS` | Attempts made, which on success is the attempt that succeeded        |
| `BATS_HELPERS_RETRY_OUTPUT`   | STDOUT and STDERR of the last attempt                                |
| `BATS_HELPERS_RETRY_ELAPSED`  | Whole seconds spent                                                  |

```bash
retry_run 10 0.5 curl -sf "http://localhost:8080/health"

assert_string_contains "${BATS_HELPERS_RETRY_OUTPUT}" "\"status\":\"ok\""
```

When a limit is reached, the failure names it, with the elapsed time, the attempt count and the result of the last attempt:

```text
-- Command did not succeed within the retry limit --
command     : curl
limit       : 5 attempt(s)
attempts    : 5
elapsed     : 4 second(s)
last status : 7
last output : curl: (7) Failed to connect to localhost port 8080
--
```

The `limit` row shows an attempt count as `5 attempt(s)` and a deadline as `the 10 second deadline`.

## What an attempt sees

Like `run`, `retry_run` runs each attempt in a subshell and captures its output:

- `set -e` doesn't apply inside an attempt, so only the final exit status decides whether the attempt succeeded.
- A variable that an attempt sets doesn't reach the test. To return a value, write it to a file.

`retry_run` fails before the first attempt when the command doesn't exist, so a typo is reported immediately. To wait for a command to appear, look for it in a function:

```bash
binary_is_installed() {
  command -v "${1}" >/dev/null 2>&1
}

retry_run 10 1 binary_is_installed "mytool"
```
