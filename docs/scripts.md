# Scripts

Follow this page to test 1 function of a script on its own. You can leave the script as it is, because loading a function runs nothing else in the file.

Source: [`src/script.bash`](../src/script.bash)

| Function                | Description                                                             | Arguments          | Returns |
|-------------------------|-------------------------------------------------------------------------|--------------------|---------|
| `script_load_functions` | Loads named functions from a script without running anything else in it | `file`, `names...` | None    |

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

- **Other functions.** Name them in the same call, or define a replacement in the test. [`mock_function`](mocking.md#mocking-functions) replaces a function that is already defined.
- **Global variables.** Set the ones that the script sets outside the function.
- **Shell options.** Set the ones that the function relies on. For example, `set -o pipefail` at the top of the script has no effect in your test.

```bash
@test "Deploy sends a notification" {
  script_load_functions "./deploy.sh" deploy notify
  DEPLOY_ENV="staging"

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
