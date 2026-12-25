# Data provider

Run 1 function over many test cases.

Source: [`src/dataprovider.bash`](../src/dataprovider.bash)

| Function                   | Description                                                 | Arguments                                          |
|----------------------------|-------------------------------------------------------------|----------------------------------------------------|
| `dataprovider_run`         | Runs the cases held in the `TEST_CASES` array               | `func_name`, `[args_per_row]`, `[assertion]`       |
| `dataprovider_run_cases`   | Runs the cases that a function declares                     | `func_name`, `cases_func`, `[assertion]`           |
| `dataprovider_case`        | Declares and runs 1 case                                    | `label`, `[arg...]`, `expected`                    |
| `dataprovider_case_status` | Declares and runs 1 case that also expects an exit status   | `label`, `expected_status`, `[arg...]`, `expected` |
| `dataprovider_matrix`      | Expands value lists into their cartesian product            | `case_func`, `list_name...`                        |

| Variable     | Read by            | Description                                                                                        |
|--------------|--------------------|----------------------------------------------------------------------------------------------------|
| `TEST_CASES` | `dataprovider_run` | Array of test cases, each row ending with its expected value. Declared with `declare -a` before the call |

Pick the form that matches your cases:

- **Flat array**: every case has the same shape and reads well as a table.
- **Declared cases**: a case needs a name, the number of arguments differs, or a value is empty or holds spaces, tabs or newlines. This form can also check the [exit status and the output](#exit-status-and-output) together.
- **Matrix**: the cases are every combination of 2 or more value lists.

Every form runs the function under test with `run`, then passes the expected value of the case to an assertion. The default is `assert_output_contains`. Any assertion that takes 1 argument works, such as `assert_output` or `assert_status`.

## Flat array

`TEST_CASES` holds the cases as rows, one after another. `args_per_row` sets the number of values in a row, including the expected value at the end. The default is `1`, which passes no arguments to the function:

```bash
# Function to test.
add_numbers() {
  echo "$(($1 + $2))"
}

@test "Test add_numbers" {
  # Numbers: first two are inputs, last is expected output.
  declare -a TEST_CASES=(
    1 2 3
    4 5 9
  )
  dataprovider_run "add_numbers" 3
}
```

A failure names the rows that failed by their index, which starts at 0:

```text
Failed sets (0-based): 1, 3
Total failed test sets: 2
```

An expected value can't be empty here, because an empty last column usually means that a row is too short. Use declared cases for a case whose expected value is empty.

Pass an assertion as the third argument to replace the default:

```bash
declare -a TEST_CASES=(
  1 2 3
)
dataprovider_run "add_numbers" 3 "assert_output"
```

## Declared cases

A function declares 1 case with each `dataprovider_case` call. Each call can have a different number of arguments, and a value can be empty or hold spaces, tabs or newlines. The run fails when the function that declares the cases returns a non-zero status or declares no cases:

```bash
# Function to test.
count_args() {
  echo "count=$#"
}

provide_cases() {
  dataprovider_case "no arguments" "count=0"
  dataprovider_case "one argument" "a" "count=1"
  dataprovider_case "an empty argument" "" "count=1"
  # An empty label reports the case by its index instead.
  dataprovider_case "" "a" "b" "count=2"
}

@test "Test count_args" {
  dataprovider_run_cases "count_args" "provide_cases"
}
```

A failure names the case by its label:

```text
Error: Failed for set 'an empty argument'

Failed sets: 'an empty argument'
Total failed test sets: 1
```

A call needs a label and an expected value. A call with fewer than 2 values fails the run and is reported as a `malformed case`.

## Exit status and output

`dataprovider_case` ignores the exit status when it checks the output. `dataprovider_case_status` takes the expected exit status after the label and checks it together with the output:

```bash
# Function to test.
validate_number() {
  case "${1}" in
    '' | *[!0-9]*)
      echo "Not a number: ${1}"
      return 1
      ;;
  esac

  echo "Valid: ${1}"
}

provide_cases() {
  dataprovider_case_status "accepts a number" 0 "42" "Valid: 42"
  dataprovider_case_status "rejects a word" 1 "abc" "Not a number: abc"
}

@test "Test validate_number" {
  dataprovider_run_cases "validate_number" "provide_cases" "assert_output"
}
```

The third argument of `dataprovider_run_cases` checks the output, so pass an assertion that reads the output. Both checks always run, and a failure says whether the status, the output or both were wrong:

```text
Error: Failed for set 'accepts a number': unexpected output
Error: Failed for set 'rejects a word': unexpected status and output

Failed sets: 'accepts a number', 'rejects a word'
Total failed test sets: 2
```

The status is an integer between 0 and 255. A call with an invalid or missing status fails the run and is reported as a `malformed case`.

A cases function can use both `dataprovider_case` and `dataprovider_case_status`. `dataprovider_case_status` also works in the function that a [matrix](#matrix) calls for each combination.

## Matrix

`dataprovider_matrix` passes every combination of the value lists to a function. The function turns the combination into a case, with a label and an expected value built from it:

```bash
# Function to test.
describe_match() {
  echo "${1}:${2}"
}

emit_case() {
  dataprovider_case "${1}, case ${2}" "${1}" "${2}" "${1}:${2}"
}

provide_cases() {
  dataprovider_matrix "emit_case" modes flags
}

@test "Test describe_match" {
  declare -a modes=("literal" "regex" "format")
  declare -a flags=(0 1)

  dataprovider_run_cases "describe_match" "provide_cases"
}
```

This runs 6 cases in the order `literal 0`, `literal 1`, `regex 0`, `regex 1`, `format 0`, `format 1`. The last list varies fastest.

Pass the lists by name. `dataprovider_matrix` uses the names `values`, `counts`, `list`, `name`, `ref` and `case_func` itself, so give your lists other names. Inside `dataprovider_run_cases`, avoid `func_name`, `cases_func` and `assertion` too. An empty list is an error, because it would produce no cases and the test would pass without checking anything.
