# Scripts

Follow this page to test 1 function of a script on its own, or to list the commands a script needs mocked. You can leave the script as it is, because neither helper runs it.

Source: [`src/script.bash`](../src/script.bash)

| Function                | Description                                                             | Arguments          | Returns              |
|-------------------------|-------------------------------------------------------------------------|--------------------|----------------------|
| `script_load_functions` | Loads named functions from a script without running anything else in it | `file`, `names...` | None                 |
| `script_list_commands`  | Lists the external commands a script refers to without running it       | `file`             | Commands, 1 per line |

## Load functions

Pass the script and the names of the functions to load:

```bash
@test "Version is valid" {
  script_load_functions "./deploy.sh" version_is_valid

  version_is_valid "1.2.3"

  run version_is_valid "latest"
  assert_failure
}
```

Call `script_load_functions` directly. Under `run` or inside `$(...)`, the functions load into a subshell and never reach your test. To load the same functions for every test, call it in `setup`.

## What a function needs

`script_load_functions` loads only the functions you name. Your test provides everything else they use:

- **Other functions.** Name them in the same call, or define a replacement in the test. To mock one, define an empty function of that name in the test and pass the name to [`mock_function`](mocking.md#mocking-functions). `mock_function` refuses a function that `script_load_functions` loaded.
- **Global variables.** Set the ones that the script sets outside the function.
- **Shell options.** Set the ones that the function relies on. For example, `set -o pipefail` at the top of the script has no effect in your test.

```bash
@test "Deploy sends a notification" {
  script_load_functions "./deploy.sh" deploy
  DEPLOY_ENV="staging"

  notify() { :; }
  local mock_notify
  mock_function "notify" mock_notify

  deploy

  mock_assert_calls "notify 'staging'"
}
```

## Which definitions it reads

`script_load_functions` reads both `name() {` and `function name {`. The opening brace can be on a later line, and the body can be in parentheses. Redirections after the body are part of the function.

Bash itself decides where a function ends, so braces in strings, comments and here-documents are safe. A definition inside a here-document or a string is ignored.

When a script defines a function more than once, the last definition loads. This includes definitions in different branches of an `if`.

## Limits

- A definition has to start its line. In `a() { :; }; b() { :; }`, only `a` can be loaded.
- The body has to be in braces or parentheses. Bash also accepts a body such as `[[ ... ]]`, but `script_load_functions` doesn't.
- A redirection after the body has to end on its line. A line can continue with a backslash.
- `BASH_SOURCE` and `LINENO` in a loaded function don't point to the script.
- If the script turns on `extglob`, run `shopt -s extglob` in your test before you load a function that uses its patterns.

## Errors

The test fails when the file or a function is missing, and none of the functions load:

```text
-- Function is not defined in the file --
function : version_is_valid
file     : ./deploy.sh
--
```

`Function definition cannot be parsed` means that Bash found no valid end for the function. The function has a syntax error, or it needs `extglob`.

## List commands

`script_list_commands` reads a script and prints the commands to mock, in the order they first appear:

```bash
script_list_commands "./deploy.sh"
```

```text
git
curl
tar
```

Shell builtins, keywords and the functions that the script defines are left out. Commands in pipelines, conditions and substitutions are included, even in a branch that rarely runs. A command that the script names by its path is listed with that path.

To fail a test when a script starts using a new command, compare the list with the commands you expect:

```bash
@test "Deploy uses only known commands" {
  assert_equal $'git\ncurl\ntar' "$(script_list_commands "./deploy.sh")"
}
```

[Sandbox mode](mocking.md#sandbox-mode) reports the unmocked commands that a test reached.

### Commands it can't detect

`script_list_commands` finds only the names written where Bash expects a command. It misses:

- **A name held in a variable**, such as `"${EDITOR}" file.txt` or `"${BIN_DIR}/tool"`.
- **A command that another command runs**, such as `jq` in `xargs jq`, `env jq` or `find -exec jq`. The names after `command` and `exec` are found.
- **Code in a string**, such as the arguments of `eval`, `trap` and `bash -c`.
- **Commands in a sourced file.** List that file separately. A function that the file defines is listed as a command.
- **Commands in `${ command; }`**, the substitution added in Bash 5.3.

Declare these commands in a comment anywhere in the script. Separate the names with spaces or commas:

```bash
# bats-helpers commands: jq gzip
find . -name '*.json' -print0 | xargs -0 jq .
find . -name '*.log' -exec gzip {} +
```

Declared names are always listed, even when one is a builtin or a function.

### Scripts it can't read

Bash checks the syntax of the script first. The test fails with `Script cannot be parsed` when the script has a syntax error, or when data such as an embedded archive follows its code.
