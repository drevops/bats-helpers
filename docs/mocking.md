# Mocking

Replace commands and shell functions with mocks, set how the mocks respond and check how they were called. A mock lets you test a script as a unit, without running the commands it depends on.

Source: [`src/mock.bash`](../src/mock.bash)

> [!NOTE]
> To declare mocks and assertions together as a list, use the [Step runner](steps.md).

## Setup functions

| Function                | Description                                                | Arguments                        | Returns   |
|-------------------------|------------------------------------------------------------|----------------------------------|-----------|
| `mock_setup`            | Sets mocking up. Call from `setup()`                       | None                             | None      |
| `mock_create`           | Creates a mock program that can be tracked                 | None                             | Mock path |
| `mock_command`          | Mocks the provided command                                 | `command_name`                   | Mock path |
| `mock_function`         | Replaces a shell function with a mock                      | `function_name`, `variable_name` | Mock path, in the named variable |
| `mock_function_restore` | Restores a function that `mock_function` replaced          | `function_name`                  | None      |
| `mock_set_output`       | Sets the output of the mock                                | `mock`, `output`, `[call_index]` | None      |
| `mock_set_stderr`       | Sets the text the mock writes to STDERR                    | `mock`, `text`, `[call_index]`   | None      |
| `mock_set_status`       | Sets the exit status of the mock                           | `mock`, `status`, `[call_index]` | None      |
| `mock_set_side_effect`  | Sets shell code to run when the mock runs              | `mock`, `code`, `[call_index]`   | None      |
| `mock_set_strict`       | Rejects the calls the mock's expectations don't cover     | `mock`, `[enabled]`              | None      |
| `mock_set_strict_stop`  | Stops the script under test when the mock rejects a call   | `mock`, `[enabled]`              | None      |
| `mock_set_forward`      | Runs the real command for calls no specification accepts   | `mock`, `[enabled]`              | None      |
| `mock_set_record_stdin` | Records what the mock receives on STDIN                    | `mock`, `[enabled]`              | None      |
| `mock_spec_add`         | Adds an argument specification to the mock                 | `mock`                           | Spec      |
| `mock_spec_arg`         | Constrains 1 argument position of a specification          | `spec`, `position`, `matcher`, `[value]` | None |
| `mock_spec_env`         | Constrains 1 environment variable of a specification       | `spec`, `name`, `matcher`, `[value]` | None  |
| `mock_spec_count`       | Pins the number of arguments a specification accepts       | `spec`, `count`                  | None      |
| `mock_spec_set_output`  | Sets the output a specification responds with              | `spec`, `output`                 | None      |
| `mock_spec_set_stderr`  | Sets the text a specification writes to STDERR             | `spec`, `text`                   | None      |
| `mock_spec_set_status`  | Sets the exit status a specification responds with         | `spec`, `status`                 | None      |
| `mock_spec_set_side_effect` | Sets shell code a specification runs                   | `spec`, `code`                   | None      |
| `mock_log_exclude`      | Excludes commands from sequence comparisons                | `command_name...`                | None      |

## Assertion functions

| Function                          | Description                                                                     | Arguments                               | Returns          |
|-----------------------------------|---------------------------------------------------------------------------------|-----------------------------------------|------------------|
| `mock_get_call_args`              | Returns the arguments the mock was called with                                  | `mock`, `[call_index]`                  | Arguments string |
| `mock_get_call_num`               | Returns the number of times the mock was called                                 | `mock`                                  | Call count       |
| `mock_get_call_user`              | Returns the user the mock was called with                                       | `mock`, `[call_index]`                  | User name        |
| `mock_get_call_env`               | Returns an environment variable value from a mock call                          | `mock`, `var_name`, `[call_index]`      | Variable value   |
| `mock_assert_call_args`           | Asserts the arguments the mock was called with, where `*` matches any arguments | `mock`, `expected_args`, `[call_index]` | `0` when matched |
| `mock_get_call_stdin`             | Returns what the mock received on STDIN                                         | `mock`, `[call_index]`                  | Recorded input   |
| `mock_assert_call_stdin`          | Asserts what the mock received on STDIN                                         | `mock`, `expected`, `[call_index]`      | None             |
| `mock_assert_calls`               | Asserts the ordered sequence of every mocked call                               | `expected_call...`                      | None             |
| `mock_assert_calls_in_order`      | Asserts that calls happened in order, with other calls allowed in between       | `expected_call...`                      | None             |
| `mock_assert_no_calls`            | Asserts that no mocked command outside the excluded ones was called             | None                                    | None             |
| `mock_assert_called`              | Asserts that a command was called                                               | `command_name`                          | None             |
| `mock_assert_not_called`          | Asserts that a command wasn't called                                           | `command_name`                          | None             |
| `mock_assert_call_count`          | Asserts that a command was called an exact number of times                      | `command_name`, `count`                 | None             |
| `mock_assert_call_count_at_least` | Asserts that a command was called at least a number of times                    | `command_name`, `count`                 | None             |
| `mock_assert_call_count_at_most`  | Asserts that a command was called at most a number of times                     | `command_name`, `count`                 | None             |
| `mock_verify`                     | Asserts that every expectation was met                                          | `[mock...]`                             | None             |
| `mock_log_print`                  | Returns every recorded call, in order                                           | None                                    | Call log         |
| `mock_log_suggest`                | Returns test code that accepts the recorded calls                               | `[form]`                                | Test code        |

The first call has the call index `1`. Without a call index, a function that sets a response sets it for every call, and a function that reads or asserts a call uses the last one. Reading a call that didn't happen fails.

`mock_assert_call_args` compares the arguments joined by spaces, so `"a b"` and `a b` are equal. A mismatch returns `1` without a report. To tell such arguments apart, or to get a report, use `mock_assert_calls`. With `*` as the expected arguments, `mock_assert_call_args` passes even when the mock was never called, so check the call with `mock_assert_called`.

## Variables

| Variable                           | Read by                       | Description                                                                                                          |
|------------------------------------|-------------------------------|----------------------------------------------------------------------------------------------------------------------|
| `BATS_HELPERS_MOCK_TMPDIR`         | `mock_setup`, `mock_create`   | Directory that holds the `bats-helpers-mock` directory. Defaults to `${BATS_TEST_TMPDIR}`, and `mock_setup` exports the resolved path  |
| `BATS_HELPERS_MOCK_USER`           | Every mock, when it is called | User recorded for the call. Defaults to `id -un`                                                                     |
| `BATS_HELPERS_MOCK_STRICT`         | `mock_create`                 | Set to `0` to answer the calls a mock's expectations don't cover. Defaults to `1`, and is read when the mock is created |
| `BATS_HELPERS_MOCK_STRICT_STOP`    | `mock_create`                 | Set to `1` to [stop the script under test](#stopping-the-script-on-a-rejected-call) when a mock rejects a call. Defaults to `0`, and is read when the mock is created |
| `BATS_HELPERS_MOCK_SANDBOX_REPORT` | The sandbox denial handler    | Path to the sandbox report. Exported by `mock_sandbox_enable` so that a denial recorded in a child process reaches it |

## Mock directory

`mock_setup` writes the mocks to `${BATS_TEST_TMPDIR}/bats-helpers-mock` and puts that directory first on `PATH`. BATS removes the mocks with the rest of the test sandbox, and concurrent runs can't delete each other's mocks.

Set `BATS_HELPERS_MOCK_TMPDIR` to write the mocks to a `bats-helpers-mock` directory elsewhere. Keep the directory inside `${BATS_TEST_TMPDIR}`, because BATS doesn't remove other directories and concurrent runs share them:

```bash
export BATS_HELPERS_MOCK_TMPDIR="${BATS_TEST_TMPDIR}/mocks"
```

Every mocked call records its arguments and the whole exported environment, including any tokens in it, so that `mock_get_call_args` and `mock_get_call_env` can read them back. A mock also records its STDIN when you [turn that on](#recorded-input). Only the current user can read the mock directory and those records, but records kept outside the test sandbox stay on disk until the next `mock_setup` or until you remove them.

`mock_setup` also exports `BATS_HELPERS_MOCK_TMPDIR` with the resolved path, so a test can read back where the mocks ended up.

`mock_get_call_user` reports the user each call was made as. The default is the result of `id -un`. To record a different user, set `BATS_HELPERS_MOCK_USER` before the call:

```bash
export BATS_HELPERS_MOCK_USER="deploy"
```

## Commands that a mock can't replace

Bash uses a function or a shell builtin before it searches `PATH`, so `mock_command` can't replace functions, nor builtins such as `echo`. To replace a function, use [`mock_function`](#mocking-functions).

Bash also remembers where it found a command. When your test has already run the real command, run `hash -r` after `mock_command`.

## Mocking functions

Bash looks a function up before it searches `PATH`, so `mock_command` can't stand in for a function: the function always wins. `mock_function` replaces the function itself, and the result is a mock like any other. Its calls go to the [call log](#call-log), and responses, [argument specifications](#argument-specifications), [strictness](#strictness) and [recorded input](#recorded-input) work the same way:

```bash
source ./deploy.sh

local mock_notify
mock_function "notify" mock_notify
mock_set_output "${mock_notify}" "sent"

deploy "production"

mock_assert_calls "notify 'production'"
```

If sourcing the script would run it, load the functions with [`script_load_functions`](scripts.md#load-functions) instead.

The second argument names the variable that receives the mock path. Call `mock_function` directly, never inside `$(...)` or under `run`: both use a subshell, where replacing the function has no effect on the test.

`mock_function_restore` brings the original function back during the test. The recorded calls stay available:

```bash
mock_function_restore "notify"
```

You don't need to restore anything at the end of a test, because BATS runs each test in its own process.

A script that the test runs as a child Bash process calls the mock too. If that script defines a function of the same name itself, its own function wins.

A few things differ from the original function:

- The mock runs in its own process, so a [side effect](#setup-functions) can't change variables in the calling shell. It can read only the exported ones.
- `mock_set_forward` isn't available, because the mock's process can't reach the original function.
- Inside a restored function, `BASH_SOURCE` no longer names the file that first defined it. Restore a function that locates files this way by sourcing its file again.

`mock_function` refuses a function that isn't defined, is read-only or is already mocked. It also refuses the names that the library or BATS needs: their own functions, shell builtins other than `help`, and the commands listed under [sandbox mode](#allowing-a-command-to-run-for-real).

## Error output

Commands usually report a failure on STDERR. `mock_set_stderr` sets the text a mock writes there. Combine it with the output and the exit status to reproduce the whole failure:

```bash
mock_curl="$(mock_command "curl")"
mock_set_output "${mock_curl}" "partial body"
mock_set_stderr "${mock_curl}" "curl: (18) transfer closed"
mock_set_status "${mock_curl}" 18

run --separate-stderr curl "https://example.com"

assert_failure_status 18
assert_output "partial body"
assert_stderr "curl: (18) transfer closed"
```

Pass a call index as the third argument to answer only that call. For an [argument specification](#argument-specifications), use `mock_spec_set_stderr`. Pass `-` as the text to read it from STDIN.

## Recorded input

`mock_set_record_stdin` makes a mock record the data piped into it, so a test can check the body of a request as well as its arguments:

```bash
mock_curl="$(mock_command "curl")"
mock_set_record_stdin "${mock_curl}"

echo "status=done" | curl -d @- "https://example.com/hook"

mock_assert_call_stdin "${mock_curl}" $'status=done\n'
```

`mock_assert_call_stdin` compares the whole input, including trailing newlines. `echo` adds a newline, so the expected value ends with `\n`.

To check part of the input, pass the output of `mock_get_call_stdin` to another assertion:

```bash
assert_string_contains "$(mock_get_call_stdin "${mock_curl}")" "done"
```

`mock_get_call_stdin` prints every byte the mock received, but `$(...)` strips trailing newlines and drops NUL bytes. Redirect the output to a file to compare binary input. `mock_assert_call_stdin` fails on input that holds a NUL byte.

Each call has its own record, and both functions use the last call unless you pass a call index. They fail when the mock didn't record the call, so turn recording on before the code under test runs. Pass `0` as the second argument of `mock_set_record_stdin` to turn it off again.

A side effect and a [forwarded command](#argument-specifications) can still read the whole input.

> [!WARNING]
> A recording mock reads STDIN to its end on every call. It waits for as long as the caller keeps STDIN open. Inside a `while read` loop, it consumes the lines meant for the next iterations. Mocks don't read STDIN until you turn recording on.

## Call log

Every mock adds its calls to 1 log for the whole test, so you can assert the order in which different commands ran:

```bash
mock_command "git" >/dev/null
mock_command "curl" >/dev/null

run ./deploy.sh

mock_assert_calls \
  "git 'clone' 'https://example.com/repo.git'" \
  "curl '-s' 'https://example.com/hook'" \
  "git 'checkout' 'main'"
```

A mismatch is reported as a unified diff, or as an `expected` and an `actual` row when neither side has more than 1 call.

Each line is the command name followed by its arguments, each in single quotes. The quotes are required. They keep an empty argument visible as `''` and an argument with spaces in 1 piece. Inside the quotes, 4 characters are escaped:

| Character    | Written as    |
|--------------|---------------|
| `\`          | `\\`          |
| `'`          | `\'`          |
| Tab          | `\t`          |
| Newline      | `\n`          |

```bash
mock_command "git" >/dev/null

git commit -m "first line
second line" ""

mock_assert_calls "git 'commit' '-m' 'first line\nsecond line' ''"
```

When only some of the calls matter, list those calls in `mock_assert_calls_in_order`. Other calls can happen before, between and after them:

```bash
mock_assert_calls_in_order \
  "git 'clone' 'https://example.com/repo.git'" \
  "git 'checkout' 'main'"
```

It takes the same call format as `mock_assert_calls`. List a call twice to require it twice. A failure names the first call that wasn't found, the expected call before it and the log. The assertion also fails when it gets no calls, or when a call names a command that was never mocked.

`mock_assert_no_calls` asserts that no mocked command ran, apart from those excluded with `mock_log_exclude`. `mock_assert_called` and `mock_assert_not_called` check 1 command, by its name. They fail when that command was never mocked, so a typo can't pass:

```bash
mock_command "git" >/dev/null

mock_assert_not_called "git"

# Fails with "Command 'gti' is not mocked", rather than passing trivially.
mock_assert_not_called "gti"
```

To check how often a command ran, pass its name and a count:

```bash
mock_assert_call_count "git" 2
mock_assert_call_count_at_least "curl" 1
mock_assert_call_count_at_most "curl" 3
```

A failure reports the expected count, the actual count and the recorded calls of that command. These assertions also fail for a command that was never mocked.

Some commands, such as a logger, run so often that they would clutter every expected sequence. Exclude them with `mock_log_exclude`. `mock_assert_calls`, `mock_assert_calls_in_order` and `mock_assert_no_calls` then skip the command. It stays visible to `mock_log_print` and to the assertions that take a command name:

```bash
mock_command "logger" >/dev/null
mock_log_exclude "logger"
```

## Argument specifications

A response set with a call index depends on the order in which the script calls the command. An argument specification selects the response by the arguments of the call, so the test keeps passing when the script changes that order:

```bash
mock_git="$(mock_command "git")"

status="$(mock_spec_add "${mock_git}")"
mock_spec_arg "${status}" 1 equals "status"
mock_spec_set_output "${status}" "nothing to commit"

push="$(mock_spec_add "${mock_git}")"
mock_spec_arg "${push}" 1 equals "push"
mock_spec_arg "${push}" '*' equals "--force"
mock_spec_set_status "${push}" 1
mock_spec_set_stderr "${push}" "rejected"
```

You can use call indexes and specifications on 1 mock. The first specification that accepts the call answers it, in the order you added them. When none accepts it, the mock uses the response for that call index, then forwarding if `mock_set_forward` is on, then the response set without an index. A specification can set the output, the STDERR text, the status and the side effect. Any of them that it doesn't set comes from the response for that call index, or from the one set without an index.

A response is written literally, so a value such as `-n` or one with a backslash stays unchanged. The value `-` is the exception: it reads the response from STDIN. The output ends with a newline. Write a multi-line response with ANSI-C quoting:

```bash
mock_set_output "${mock_curl}" $'AccessDenied\n403'
```

The output field of a [step](steps.md#command) expands escapes instead, because a step is a single line.

`mock_spec_arg` takes the specification that `mock_spec_add` returned, a position, a matcher and a value. The position is an argument index that starts at 1, or `*` for any argument. The matchers are:

| Matcher       | Accepts when the argument                     |
|---------------|-----------------------------------------------|
| `equals`      | is exactly the value                          |
| `starts_with` | starts with the value                         |
| `ends_with`   | ends with the value                           |
| `contains`    | holds the value anywhere                      |
| `matches`     | matches the value as an extended regexp       |
| `present`     | exists, whatever its value. Takes no value    |

Matchers have 2 variants:

- Every matcher takes a `not_` prefix. At an index, it negates the match of that argument, and it accepts a call that has no such argument. At `*`, it requires that no argument matches.
- `starts_with`, `ends_with`, `contains` and `matches` ignore case, and take a `_case` suffix to match case-sensitively, as the [assertions](match-modes.md) do. `equals` compares exactly and `present` reads no value, so neither takes the suffix.

The following constraints use them:

```bash
# Argument 2 is not a tag.
mock_spec_arg "${spec}" 2 not_matches '^v[0-9]+$'

# No argument is '--force'.
mock_spec_arg "${spec}" '*' not_equals "--force"

# Argument 1 holds 'Accept' with exactly this case.
mock_spec_arg "${spec}" 1 contains_case "Accept"
```

`starts_with`, `ends_with`, `contains` and `matches` also read line endings as the assertions do: a value without a carriage return matches a CRLF argument as it matches an LF one. `equals` compares bytes. See [Line endings](match-modes.md#line-endings).

`mock_spec_count` pins how many arguments the call carries:

```bash
mock_spec_count "${spec}" 2
```

You can constrain each argument index once per specification, and a second constraint on it is an error. You can repeat `*`, and each repetition is a separate requirement.

To mock only some calls of a command, use `mock_set_forward`. It runs the real command for each call that no specification accepts and that has no response for its call index:

```bash
mock_curl="$(mock_command "curl")"
mock_set_forward "${mock_curl}"

# Only the health check is answered by the mock; every other call is real.
spec="$(mock_spec_add "${mock_curl}")"
mock_spec_arg "${spec}" '*' ends_with "/health"
mock_spec_set_output "${spec}" "OK"
```

The real command is found by searching `PATH` without the mock directory. When there is none, the call fails with status `127`. A forwarded call is recorded in the call log like any other, and forwarding takes precedence over the response set without a call index.

### Environment constraints

Some commands read their settings from environment variables, so 2 calls with the same arguments can mean different things. `mock_spec_env` constrains a variable in the environment of the call:

```bash
mock_deploy="$(mock_command "deploy")"

production="$(mock_spec_add "${mock_deploy}")"
mock_spec_arg "${production}" 1 equals "start"
mock_spec_env "${production}" "APP_ENV" equals "production"
mock_spec_set_output "${production}" "Deploying to production"

preview="$(mock_spec_add "${mock_deploy}")"
mock_spec_arg "${preview}" 1 equals "start"
mock_spec_env "${preview}" "APP_ENV" not_present
mock_spec_set_output "${preview}" "Deploying a preview"

APP_ENV="production" deploy start
deploy start
```

A specification accepts a call only when all its argument and environment constraints hold.

The matchers are the ones `mock_spec_arg` takes, with the same `not_` and `_case` forms. An unset variable and an empty one are different:

| Constraint     | Unset    | Empty    |
|----------------|----------|----------|
| `present`      | Rejected | Accepted |
| `not_present`  | Accepted | Rejected |
| `equals ""`    | Rejected | Accepted |
| `not_equals ""`| Accepted | Rejected |

Every `not_` matcher accepts an unset variable. To accept only a variable that is set, first add another specification that accepts the call with `not_present`.

The mock runs in its own process, so it can read only exported variables. A variable that isn't exported counts as unset. You can constrain each variable once per specification.

## Suggested specifications

`mock_log_suggest` prints test code that accepts the calls in the [call log](#call-log), so you can copy it instead of writing each expectation by hand. Mock the commands with no expectations, run the script and print the suggestion:

```bash
@test "Deploy" {
  mock_command "git" >/dev/null
  mock_command "curl" >/dev/null

  run ./deploy.sh

  mock_log_suggest "specs" >&3
}
```

BATS hides the output of a passing test, so the example writes to file descriptor 3. Copy the parts you need into the test, in place of the `mock_command` lines:

```bash
mock_git="$(mock_command "git")"

spec="$(mock_spec_add "${mock_git}")"
mock_spec_arg "${spec}" 1 equals "checkout"
mock_spec_arg "${spec}" 2 equals "main"
mock_spec_count "${spec}" 2
mock_spec_set_status "${spec}" 0 # TODO: Set the exit status.
# TODO: Set the output: mock_spec_set_output "${spec}" "..."
```

Each `TODO` marks an exit status or output that the log can't supply. Until you fill it in, the mock exits with `0` and prints nothing.

The argument selects the form. Without one, the function prints all 3:

| Form    | Prints                                                                                                         |
|---------|----------------------------------------------------------------------------------------------------------------|
| `specs` | [Argument specifications](#argument-specifications), 1 for each distinct call, so a repeated call adds nothing |
| `steps` | A `STEPS` array for the [step runner](steps.md), with 1 command step for each call and the call sequence       |
| `calls` | A `mock_assert_calls` assertion with every call in order                                                       |

Commands passed to `mock_log_exclude` are left out, so keep that line in the test.

Some calls don't fit every form, and a comment in the suggestion says so:

- A command step can't hold a newline, a carriage return, repeated spaces, a space at either end or an empty argument next to others. It can't hold a lone `*` or the text `__ESCAPED_HASH` either. The suggested step accepts any arguments with `*`, and the `= <call>` step checks the exact ones.
- Bash on Windows drops a carriage return from the `STEPS` array. Use the `calls` form there.
- A step can't hold a command name with a space, a `#` or a `=`. Mock it with `mock_command` before the setup phase.
- A step can't mock a function. Mock it with `mock_function` before the setup phase.
- A mock made with `mock_create` gets a new name on each run, so its calls can't be matched by name.

## Strictness

> [!IMPORTANT]
> Mocks are strict by default. After you set a response with a call index or add an argument specification, any call they don't cover fails, unless the mock forwards it or has a response without an index. Set `BATS_HELPERS_MOCK_STRICT=0` to turn this off for a whole suite.

A mock without responses and specifications accepts every call and records it. A response with a call index, or an argument specification, declares an expectation: that the call arrives. From then on, the mock rejects the calls that its expectations don't cover:

```bash
mock_git="$(mock_command "git")"
mock_set_status "${mock_git}" 0 1

git status

# Fails the call, writing "Mock 'git' received a call that no expectation
# covers: git 'log'" to STDERR and exiting non-zero.
git log
```

When the mock has argument specifications, the message lists what each of them requires:

```text
Mock 'git' received a call that no expectation covers: git 'log' '--oneline'
  specification 1: argument 1 equals 'status'
  specification 2: argument 1 equals 'push', some argument not_equals '--force', variable GIT_DIR present
```

A response set without a call index answers every call, so it turns strictness off for that mock. `mock_set_strict "${mock_git}" 1` doesn't turn it back on after such a response. To turn it off explicitly, use `mock_set_strict "${mock_git}" 0`. To turn strictness off for a whole suite, use `BATS_HELPERS_MOCK_STRICT`:

```bash
setup() {
  mock_setup
  export BATS_HELPERS_MOCK_STRICT=0
}
```

The variable is read when a mock is created, so set it before the first `mock_command` call.

A test can pass although an expected call never arrived. `mock_verify` reports the missing calls and the rejected ones. Call it from `teardown()` to cover every test in a file:

```bash
teardown() {
  mock_verify
}
```

Without arguments, it verifies every mock of the test. Pass mocks to verify only those. Both forms also check for commands that the [sandbox](#what-escaped) denied. The [step runner](steps.md) calls it for its own mocks at the end of the assert phase.

### Stopping the script on a rejected call

A rejected call returns a failure status. A script that handles the failure carries on with its fallback, and the test can fail far from the real cause. `mock_set_strict_stop` ends the script at the rejected call instead:

```bash
mock_git="$(mock_command "git")"
mock_set_status "${mock_git}" 0 1
mock_set_strict_stop "${mock_git}"

# deploy.sh runs 'git fetch || use_cached_copy' as its second call to git, and
# never reaches 'use_cached_copy'.
run ./deploy.sh
assert_failure_status 143
```

It's off by default. To turn it on for a whole suite, export `BATS_HELPERS_MOCK_STRICT_STOP=1` before the first mock is created. `mock_set_strict_stop "${mock_git}" 0` turns it off for 1 mock.

The mock prints its diagnostic, then sends `SIGTERM` to the script and to each process between the script and the mock, such as a subshell, a pipeline or a command substitution. The script exits with status `143`, and its `EXIT` trap still runs. It works under `run`, `tui_run`, `tui_run_pty` and `process_start`.

The mock never signals a BATS process, so the remaining tests always run. That sets some limits:

- Code that runs in the test's own shell, such as a function loaded from a script, isn't stopped, even under `run`. The rejected call only fails.
- A script that traps `SIGTERM` without exiting carries on.
- A process that isn't an ancestor of the call, such as the other commands of a pipeline or a background job, isn't signaled.
- A process that has outlived the script that started it isn't stopped, and neither is one that runs as another user.
- A script that discards STDERR discards the diagnostic too. `mock_verify` still reports the call.
- A process with `/bats-exec-` in its command line is taken for BATS, and neither it nor anything that started it is signaled.

## Sandbox mode

When a test forgets to mock a command, the real one runs. Sandbox mode prevents this. It replaces `PATH` with the mock directory and a directory of allowed commands, so any other command is denied:

```bash
setup() {
  mock_setup
  mock_sandbox_enable
}

@test "Deploy" {
  mock_command "curl" >/dev/null

  run ./deploy.sh

  # 'curl' is answered by its mock. An unmocked 'aws' fails the call with
  # "Command 'aws' is not mocked and the mock sandbox is enabled" instead of
  # reaching the real one.
}
```

| Function                          | Description                                                     | Arguments        | Returns |
|-----------------------------------|-----------------------------------------------------------------|------------------|---------|
| `mock_sandbox_enable`             | Enables the mode. Arguments seed the allow-list                 | `[command...]`   | None    |
| `mock_sandbox_allow`              | Allows commands to run for real                                 | `command...`     | None    |
| `mock_sandbox_disable`            | Restores the `PATH` saved when the mode was enabled             | None             | None    |
| `mock_sandbox_enabled`            | Reports whether the mode is enabled                             | None             | `0` when enabled |
| `mock_sandbox_report`             | Prints the denied and the escaped commands                      | `[kind]`         | Report  |
| `mock_path_check`                 | Warns when `PATH` changed after `mock_setup`                    | None             | None    |

Call `mock_sandbox_enable` from `setup` to turn the mode on for a whole file. `mock_sandbox_disable` restores the real `PATH` during a test, and fails when the mode isn't enabled. You don't need to restore anything at the end of a test, because BATS runs each test in its own process.

> [!WARNING]
> This isn't a security boundary. The mode catches commands that a test forgot to mock. A command called by its path, such as `/usr/bin/curl` or `./script.sh`, still runs.

### Allowing a command to run for real

Some commands have to run, such as a `tar` that produces a real archive. `mock_sandbox_allow` lets them run for real and records each call:

```bash
mock_sandbox_enable "date" "tar"

# The same, after the fact.
mock_sandbox_allow "git"
```

An allowed command has to be a file on `PATH` when you allow it, so a typo fails at that line. Shell builtins always run and don't need to be allowed.

The commands that the library and BATS need stay available: `bash`, `cat`, `chmod`, `cmp`, `cp`, `diff`, `dirname`, `find`, `grep`, `head`, `id`, `ln`, `ls`, `mkdir`, `mktemp`, `readlink`, `rm`, `sed`, `sleep`, `sort`, `stat`, `touch`, `uname` and `wc`.

Every mock runs `bash`, `cat` and `id`, so don't mock these 3. Creating a mock runs `chmod`, `dirname` and `ln`, so mock those after every other command.

`git`, `tar` and `jq` aren't on that list. Allow them for [git assertions](assertions-git.md), [git fixtures](fixtures.md#git-repositories), `fixture_export_codebase` and [JSON assertions](assertions-json.md).

A [forwarding mock](#argument-specifications) runs the real command, so allow its command too.

### What escaped

`mock_sandbox_report` lists each command that was denied or ran for real, once, in the order they first appeared:

```text
Command 'aws' is not mocked and the mock sandbox denied it
Command 'date' ran for real, allowed by the mock sandbox
```

A denied name with spaces, line breaks or control characters is printed with shell escapes. Pass `denied` or `allowed` to print 1 kind. `mock_verify` reads both. A denied command fails the verification, and an allowed one is printed to file descriptor 3:

```bash
teardown() {
  mock_verify
}
```

Call `mock_verify` from `teardown()` in every file that uses the mode. Otherwise a test passes when its script ignores the exit status of a denied command.

Bash scripts that the test runs print the same message, because the mode exports a `command_not_found_handle` function. The function isn't called when `exec` or a compiled program starts the command, or when the shell doesn't support the function. The report doesn't list those commands, and the program that started the command decides the message and the exit status. Most shells print `command not found` and exit with status `127`, but a program can also ignore the failure.

### When PATH is rewritten

When the code under test rewrites `PATH`, the mocks can stop working and the real commands run instead. `mock_setup` records `PATH` and `mock_verify` compares it, so you get a warning:

```text
Warning: 'PATH' changed after 'mock_setup' and no longer holds the mock directory '/.../bats-helpers-mock'. Mocked commands are not found and the real commands run instead.
```

A change that keeps the mock directory on `PATH` gives a different warning, because other commands can still resolve differently. Both warnings go to file descriptor 3 and don't fail the test. To run the check at any time, call `mock_path_check`.

## Example

```bash
setup() {
  mock_setup
}

# Test notify.sh, which uses curl to notify an external system.
@test "Notify" {
  app_id="9876543210"

  # Mock curl command.
  mock_curl="$(mock_command "curl")"

  # Setup mock responses for the curl calls made by notify.sh.
  mock_set_output "${mock_curl}" "12345678910-1234567890-${app_id}-12345" 1
  mock_set_output "${mock_curl}" "201" 2

  run ./notify.sh
  assert_success

  # Single line mock assertion example.
  assert_equal "-s -X GET https://api.example.com/v2/applications.json" \
    "$(mock_get_call_args "${mock_curl}" 1)"

  # Multi-line mock assertion example.
  url="https://api.example.com/v2/applications/${app_id}/deployments.json"
  assert_equal "-X POST ${url} -d {
  \"deployment\": {
    \"description\": \"example description\",
  }
}" "$(mock_get_call_args "${mock_curl}" 2)"
}
```
