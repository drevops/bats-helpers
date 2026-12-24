# Variable assertions

Assertions for shell variables and arrays, taken by name.

Source: [`src/assert.variable.bash`](../src/assert.variable.bash)

Pass the name of the variable, without the `$`:

```bash
load_config "app.conf"

assert_variable_exported APP_ENV
assert_array_equal hosts "web 1" "web 2"
```

Call the function under test directly, as above. `run` calls it in a subshell, so the variables it sets don't reach your test:

```bash
# Fails, because 'hosts' was set in the subshell.
run load_config "app.conf"
assert_variable_set hosts
```

## Variables

| Function Name                    | Description                                                               | Arguments                |
|----------------------------------|---------------------------------------------------------------------------|--------------------------|
| `assert_variable_set`            | Asserts that a variable is set, even to an empty value                    | `name`                   |
| `assert_variable_not_set`        | Asserts that a variable is not set                                        | `name`                   |
| `assert_variable_exported`       | Asserts that a variable is exported                                       | `name`                   |
| `assert_variable_not_exported`   | Asserts that a variable is not exported                                   | `name`                   |
| `assert_variable_readonly`       | Asserts that a variable is read-only                                      | `name`                   |
| `assert_variable_not_readonly`   | Asserts that a variable is not read-only                                  | `name`                   |

A variable with an empty value is set, and so is an empty array. A variable that is only declared, as with `local name` or `export name`, is not set.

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
| `assert_array_not_equal`         | Asserts that an array does not hold exactly the given elements, in order  | `name`, `[elements...]`  |
| `assert_array_has_element`       | Asserts that an array has an element equal to a value                     | `name`, `element`        |
| `assert_array_not_has_element`   | Asserts that an array has no element equal to a value                     | `name`, `element`        |
| `assert_array_has_key`           | Asserts that an array has a key                                           | `name`, `key`            |
| `assert_array_not_has_key`       | Asserts that an array does not have a key                                 | `name`, `key`            |
| `assert_array_has_length`        | Asserts that an array has a number of elements                            | `name`, `length`         |
| `assert_array_not_has_length`    | Asserts that an array does not have a number of elements                  | `name`, `length`         |

These work on indexed and associative arrays:

```bash
declare -A ports=([web]=80 [db]=5432)

assert_array_has_key ports "web"
assert_array_has_element ports "5432"
assert_array_has_length ports 2
assert_array_equal ports 5432 80
```

Elements and keys compare 1 by 1 and exactly, so `("a b")` and `("a" "b")` are different arrays. Pass no elements to `assert_array_equal` to check that an array is empty.

`assert_array_equal` ignores the indexes of an indexed array, so gaps between them don't matter. Bash keeps no order for an associative array, so its elements are compared in the byte order of their keys: `db` comes before `web` in the example above.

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

`assert_array_equal` shows a diff of the 2 lists instead.

## Errors

These fail every assertion that meets them, including the `not_` ones:

- A name that isn't a valid variable name, such as `hosts[0]`.
- A name reference made with `declare -n`. Pass the name of the variable it refers to.
- A variable that isn't set or isn't an array, for the array assertions.

## Variable names

Any name works, except names that start with `_variable_` or `_array_`. The assertions use those for their own variables.

Read-only global variables have 1 limit. When an assertion fails and a read-only global is called `title`, `message`, `text` or another name the [failure reporting](failure-reporting.md) uses, the test still fails, but Bash prints `readonly variable` errors in place of the report.
