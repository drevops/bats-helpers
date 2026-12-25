# Step runner

The step runner takes a list of mocked commands and output assertions. It creates the mocks and checks the whole list after your script has run. Use it to test a script that runs many commands, where separate mocks and assertions are hard to keep in sync.

Source: [`src/steps.bash`](../src/steps.bash)

Call `steps_run` 2 times. The `setup` phase creates the mocks and prints a reference to each one. The `assert` phase takes these references and checks the steps. When `STEPS` has only output assertions, the `assert` phase alone is enough.

| Function    | Description                                          | Arguments            | Returns    |
|-------------|------------------------------------------------------|----------------------|------------|
| `steps_run` | Runs the `setup` or the `assert` phase of the `STEPS` array | `[phase]`, `[mocks]` | Mock references |

| Variable                   | Description                                                                  |
|----------------------------|------------------------------------------------------------------------------|
| `STEPS`                    | Array of steps to process. Declare it with `declare -a` before the call      |
| `BATS_HELPERS_STEPS_DEBUG` | Set to `1` to print every parsing and matching decision to file descriptor 3 |

The following example mocks 3 commands and checks the output:

```bash
# Both 'steps_run' calls read STEPS.
declare -a STEPS=(
  # Mock command with exit status only (status 1 = failure, no output).
  "@drush -y status --field=drupal-version # 1"

  # Mock command with exit status 0 (success) and output "success".
  "@drush -y status --fields=bootstrap # 0 # success"

  # Mock command with exit status 1 (failure) and output "failure".
  "@drush -y status --fields=bootstrap # 1 # failure"

  # Mock command with exit status, output, AND side effect.
  # Side effect creates a file when the mock is called.
  "@drush cache-rebuild # 0 # Rebuilt # touch ${BATS_TEST_TMPDIR}/done"

  # Mock command with wildcard (*) - accepts any arguments.
  "@git * # 0 # Git operation successful"

  # Escaped hash: use \# for a literal # in arguments.
  "@curl https://example.com/page\#anchor # 0 # Response body"

  # Assert that the output contains the substring "Hello world".
  "Hello world"

  # Assert that the output does NOT contain the substring "Goodbye world".
  # The leading "- " indicates negation.
  "- Goodbye world"
)

# Setup phase: creates mocks and returns references to them.
mocks="$(steps_run "setup")"

# Run the code under test.
run ./my-script.sh

# Assert phase: verifies mocks were called correctly and output assertions pass.
steps_run "assert" "${mocks}"
```

## Step types

A step can be one of the following types:

- [Command](#command) - mock a command
- [Substring presence](#substring-presence) - assert output contains string
- [Substring absence](#substring-absence) - assert output doesn't contain string
- [Expected call](#expected-call) - assert the ordered sequence of mocked calls

### Command

`@<command> [<args>|*] [ # <mock_status> ] [ # <mock_output> [ # <mock_side_effect> ]]`

Mock a command with the given status, optional output and optional side effect.

- `<command>` - the command to mock:
  - Add 1 step for each call: the first step answers the first call, the second step answers the second
  - All steps of a command share 1 mock
- `<args>` - arguments to match (optional):
  - Without arguments, the step expects a call without arguments. A call with 1 empty argument matches too
  - Match is exact, after the arguments of the call are joined by spaces
  - Write the arguments without quotes: `@git commit -m first change` matches `git commit -m "first change"`. Repeated spaces in a step count as 1, so an argument that holds them never matches
  - To check empty arguments or exact spaces, use `*` here and add an [expected call](#expected-call) step
  - Use `*` in place of all arguments to accept any arguments. `*` next to other arguments is literal
- `<mock_status>` - exit status to return (optional):
  - If not specified, `0` exit code will be used
  - To leave it out, write the output in its place, unless that output is all digits, which parses as a status
  - A step with a side effect needs the status, otherwise the side effect is ignored. For a side effect without output, write `# 0 # # touch file`
- `<mock_output>` - output to return (optional):
  - Backslash escapes are expanded, so `\n` gives a multi-line response, `\t` a tab and `\\` a literal backslash
- `<mock_side_effect>` - Bash code to run when the mock is called (optional):
  - Useful for creating files/directories, setting env vars, logging, simulating complex behaviors
  - Runs in the process of the mock, so it can't change variables of the test
  - Runs after output is generated but before exit status is returned
  - Chain multiple commands with `;` or `&&`
  - Use `${BATS_TEST_TMPDIR}` for temporary files
  - Each invocation of the same command can have different side effects

A step can have at most 3 `#` separators and no consecutive `##`. Escape a literal `#` as `\#`.

A step is a single line, and a step that holds a newline is rejected. Continue a long double-quoted step with a trailing `\`. To return a multi-line response, write `\n` in the output:

```bash
declare -a STEPS=(
  "@curl * # 0 # AccessDenied\n403"
)
```

The arguments and the side effect are used as written, so a backslash in them stays unchanged. [`mock_set_output`](mocking.md#argument-specifications) doesn't expand escapes either.

### Substring presence

`<substring>`

Assert that the output contains the given substring, ignoring case. The substring can't start with `@`, `-` or `= `, because these start the other step types. For such text, use [`assert_output_contains`](assertions-command.md#output).

### Substring absence

`- <substring>`

Assert that the output doesn't contain the given substring, ignoring case. Start the step with `- ` (a minus and a space).

### Expected call

`= <call>`

Add a call to the expected sequence. Start the step with `= ` (an equals sign and a space), then write the call in the format of the [call log](mocking.md#call-log). Together, these steps are the complete ordered sequence of mocked calls.

The `@` steps of a command check the order of its own calls. The `=` steps check the order across all commands:

```bash
declare -a STEPS=(
  "@git clone https://example.com/repo.git # 0"
  "@curl -s https://example.com/hook # 0"
  "@git checkout main # 0"

  "= git 'clone' 'https://example.com/repo.git'"
  "= curl '-s' 'https://example.com/hook'"
  "= git 'checkout' 'main'"
)

mocks="$(steps_run "setup")"
run ./deploy.sh
steps_run "assert" "${mocks}"
```

The assert phase also verifies every mock that the setup phase created. It fails when a declared step is never used. While mocks are [strict](mocking.md#strictness), it also fails when a command is called more times than the steps declare.

## Generated steps

`mock_log_suggest "steps"` prints a `STEPS` array for the calls that mocks recorded. See [Suggested specifications](mocking.md#suggested-specifications).

## Debugging

Set `BATS_HELPERS_STEPS_DEBUG` to `1` to print the parsing and matching decisions of every step to file descriptor 3:

```bash
export BATS_HELPERS_STEPS_DEBUG=1
```
