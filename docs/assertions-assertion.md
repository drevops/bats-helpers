# Testing assertions

Follow this page to test an assertion you wrote with [`flunk` and `format_error`](failure-reporting.md). Each check runs your assertion and fails the test when the result isn't the one you expect.

Source: [`src/assert.assertion.bash`](../src/assert.assertion.bash)

The examples test this assertion:

```bash
assert_server_running() {
  if [ "${status}" -ne 0 ]; then
    format_error "Server is not running" "server" "${1}" | flunk
    return 1
  fi
}
```

## Verdict

| Function Name             | Description                      | Arguments                |
|---------------------------|----------------------------------|--------------------------|
| `assert_assertion_passes` | Asserts that an assertion passes | `assertion`, `[args...]` |
| `assert_assertion_fails`  | Asserts that an assertion fails  | `assertion`, `[args...]` |

Pass the name of your assertion, followed by its arguments:

```bash
@test "assert_server_running" {
  run true
  assert_assertion_passes assert_server_running "web"

  run false
  assert_assertion_fails assert_server_running "web"
}
```

## Title and message

| Function Name                          | Description                                                                                | Arguments                          |
|----------------------------------------|--------------------------------------------------------------------------------------------|------------------------------------|
| `assert_assertion_fails_with_title`    | Asserts that an assertion fails with a title                                               | `title`, `assertion`, `[args...]`  |
| `assert_assertion_fails_contains`      | Asserts that an assertion fails with a message that contains a substring                   | `needle`, `assertion`, `[args...]` |
| `assert_assertion_fails_contains_case` | Asserts that an assertion fails with a message that contains a substring, case-sensitively | `needle`, `assertion`, `[args...]` |

The title is the first argument of `format_error`. The whole title has to match, including its case:

```bash
run false
assert_assertion_fails_with_title "Server is not running" assert_server_running "web"
assert_assertion_fails_contains "server : web" assert_server_running "web"
```

The message is everything your assertion prints, including the title and the rows of its report. The banner and the stack trace are left out, so a function name in the trace never matches. A message from a direct `flunk` call has no title, so check it with `assert_assertion_fails_contains`.

`flunk` and `format_error` replace paths with variable names, as described in [Stack traces and stable paths](failure-reporting.md#stack-traces-and-stable-paths). Put the needle in single quotes to match one: `'${BATS_TEST_TMPDIR}/app.log'`.

## What your assertion reads

Your assertion reads `output`, `status`, `lines` and `stderr` from the last `run`, and any other variable of the test. It runs in a subshell, so these variables keep their values after the check, even when your assertion calls `run` itself.

`errexit` is off inside your assertion, as it is under `run`. Add `return 1` after `flunk` when more code follows it, otherwise your assertion continues and can pass.

## Failures

A failed check shows the report of your assertion:

```text
-- Assertion failed --
assertion (1 line):
assert_server_running
status (1 line):
1
report (8 lines):
-- Server is not running --
server : web
--

-- stack trace --
${PWD}/tests/server.bats:5: flunk
${PWD}/tests/server.bats:13: assert_assertion_passes
--
--
```

These fail every check, including the ones that expect a failure:

- A name that isn't a function, such as a misspelled assertion.
- A command inside your assertion that isn't found or can't run, when its status becomes the status of your assertion. The checks that expect a failure title this report `Assertion did not fail cleanly`.
- An assertion that ends with the status of a signal.
