# Variable assertions

Assertions for shell variables and arrays, and for the variables a function leaks.

Source: [`src/assert.variable.bash`](../src/assert.variable.bash)

Pass the name of the variable, without the `$`:

```bash
load_config "app.conf"

assert_variable_exported APP_ENV
assert_array_equal hosts "web 1" "web 2"
```

Call the function under test directly, as in this example. `run` calls it in a subshell, so the variables it sets don't reach your test:

```bash
# Fails, because 'hosts' was set in the subshell.
run load_config "app.conf"
assert_variable_set hosts
```

## Variables

| Function Name                    | Description                                                               | Arguments                |
|----------------------------------|---------------------------------------------------------------------------|--------------------------|
| `assert_variable_set`            | Asserts that a variable is set, even to an empty value                    | `name`                   |
| `assert_variable_not_set`        | Asserts that a variable isn't set                                        | `name`                   |
| `assert_variable_exported`       | Asserts that a variable is exported                                       | `name`                   |
| `assert_variable_not_exported`   | Asserts that a variable isn't exported                                   | `name`                   |
| `assert_variable_readonly`       | Asserts that a variable is read-only                                      | `name`                   |
| `assert_variable_not_readonly`   | Asserts that a variable isn't read-only                                  | `name`                   |

A variable with an empty value is set, and so is an empty array. A variable that is only declared, as with `local name` or `export name`, isn't set.

A failure shows the declaration of the variable, with its attributes and value:

```text
-- Variable is exported, but should not be --
variable    : APP_ENV
declaration : declare -x APP_ENV="dev"
--
```

## Arrays

| Function Name                    | Description                                                               | Arguments                |
|----------------------------------|---------------------------------------------------------------------------|--------------------------|
| `assert_array_equal`             | Asserts that an array holds exactly the given elements, in order          | `name`, `[elements...]`  |
| `assert_array_not_equal`         | Asserts that an array doesn't hold exactly the given elements, in order  | `name`, `[elements...]`  |
| `assert_array_has_element`       | Asserts that an array has an element equal to a value                     | `name`, `element`        |
| `assert_array_not_has_element`   | Asserts that an array has no element equal to a value                     | `name`, `element`        |
| `assert_array_has_key`           | Asserts that an array has a key                                           | `name`, `key`            |
| `assert_array_not_has_key`       | Asserts that an array doesn't have a key                                 | `name`, `key`            |
| `assert_array_has_length`        | Asserts that an array has a number of elements                            | `name`, `length`         |
| `assert_array_not_has_length`    | Asserts that an array doesn't have a number of elements                  | `name`, `length`         |

These work on indexed and associative arrays:

```bash
declare -A ports=([web]=80 [db]=5432)

assert_array_has_key ports "web"
assert_array_has_element ports "5432"
assert_array_has_length ports 2
assert_array_equal ports 5432 80
```

Elements and keys compare 1 by 1 and exactly, so `("a b")` and `("a" "b")` are different arrays. Pass no elements to `assert_array_equal` to check that an array is empty.

`assert_array_equal` ignores the indexes of an indexed array, so gaps between them don't matter. Bash keeps no order for an associative array, so its elements are compared in the byte order of their keys: `db` comes before `web` in the preceding example.

A failure lists the elements of the array 1 per line. Each one is in single quotes, with a line break shown as `\n` and a tab as `\t`:

```text
-- Array does not have the element --
array (1 line):
hosts
element (1 line):
web 3
elements (2 lines):
[0] 'web 1'
[1] 'web 2'
--
```

`assert_array_equal` compares the 2 lists in its report instead. It shows a diff when a list has more than 1 element.

## Leaked variables

| Function Name                       | Description                                                                   | Arguments                        |
|-------------------------------------|-------------------------------------------------------------------------------|----------------------------------|
| `assert_function_not_leaks`         | Asserts that a function doesn't add, change or remove a variable outside it  | `function`, `[args...]`          |
| `assert_function_not_leaks_except`  | Asserts that a function adds, changes or removes only the listed variables    | `names`, `function`, `[args...]` |

A function that forgets `local` changes the variables of its caller. Pass the function and its arguments to check that it doesn't:

```bash
version_bump() {
  part="${1##*.}"
  echo "${1%.*}.$((part + 1))"
}

assert_function_not_leaks version_bump "1.2.3"
```

This fails, because `part` needs a `local`. The report shows the declaration of each variable:

```text
-- Function leaks variables, but should not --
function : version_bump
added    : declare -- part="3"
--
```

The report lists a changed variable under `changed`, with its declarations before and after the call under `expected` and `actual`. It lists an unset variable under `removed`. Exporting a variable counts as a change too.

When the function sets some variables on purpose, list them in the first argument, separated by spaces. A listed variable can also stay the same:

```bash
assert_function_not_leaks_except "APP_ENV hosts" load_config "app.conf"
```

The assertion calls the function in the shell of the test, so everything the function changes stays changed for the rest of the test.

The test also fails when the function fails, because a function that stops early might not reach the leak. It stops at the command that failed, without a report from the assertion. To check a function that is meant to fail, wrap it:

```bash
deploy_fails() { ! deploy "missing"; }

assert_function_not_leaks deploy_fails
```

### Ignored variables

The assertions ignore these variables:

- Variables Bash changes by itself, such as `RANDOM`, `SECONDS`, `LINENO`, `PIPESTATUS` and `BASH_*`.
- `PWD`, `OLDPWD` and `DIRSTACK`, which follow the current directory, and `LINES` and `COLUMNS`, which follow the size of the terminal.
- `SHELLOPTS` and `BASHOPTS`, which list the shell options. A function can change an option and still pass.
- Names that start with `BATS_`, `bats_`, `_bats_` or `__bats_`, which covers bats-core and this library.

Every other variable is reported. That includes `OPTIND` and `OPTARG`, which `getopts` sets, and `REPLY`, which `read` sets when it gets no name. Declare them with `local` in a function that uses these commands. It also includes `output`, `status` and `lines`, because a function that leaks one of them overwrites the result of `run` in your test.

## Errors

These fail every assertion that meets them, including the `not_` ones:

- A name that isn't a valid variable name, such as `hosts[0]`.
- A name reference made with `declare -n`, for the assertions that take a variable or an array. Pass the name of the variable it refers to.
- A variable that isn't set or isn't an array, for the array assertions.
- A name that isn't a function, such as `ls`, for the leak assertions.

## Variable names

Any name works, except names that start with `_variable_` or `_array_`. The assertions use those for their own variables, and the leak assertions ignore them.

Read-only global variables have 1 limit. The [failure reporting](failure-reporting.md) uses names such as `title`, `message` and `text`. When an assertion fails and a read-only global has one of these names, the test still fails. Bash then prints `readonly variable` errors in place of the report.
