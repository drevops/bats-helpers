# Failure reporting

How the library reports a failure, and the 2 functions to report one from your own assertions.

Source: [`src/assert.base.bash`](../src/assert.base.bash)

| Function Name  | Description                                                     | Arguments                   |
|----------------|-----------------------------------------------------------------|-----------------------------|
| `flunk`        | Fails the test with a message, its stack trace and stable paths | `[message]`                 |
| `format_error` | Formats a failure report as a titled block of aligned rows      | `title`, `[key value]...`   |

| Variable                    | Read by        | Description                                                                                                        |
|-----------------------------|----------------|--------------------------------------------------------------------------------------------------------------------|
| `BATS_HELPERS_REPORT_COLOR` | `format_error` | `0` to never color a diff, `1` to color it whenever `diff` supports the flag. Unset or empty defers to `NO_COLOR`   |

`format_error` prints the report and `flunk` reads it from STDIN, so pipe one into the other to fail the test:

```bash
format_error "Server is not running" "server" "${name}" | flunk
```

A helper reports a failure by writing a message to STDERR and returning a non-zero status. Helpers don't call `exit`, so you can combine them with `||`, use them in an `if` or capture the status with `run`:

```bash
# Recover from a failure and carry on.
fixture_export_codebase "${build_dir}" \
  || echo "Export failed - continuing without a codebase."

# Capture the status and the message.
run tui_run "${answers[@]}"
assert_failure
assert_output_contains "SCRIPT_FILE is not set."
```

A bare call still fails the test at that point, because BATS runs tests with `errexit` enabled.

## The report

A report has a title that names the failure and aligned rows with the values that caused it. A banner marks where the report and its stack trace start and end, so you can find them in the output of the run:

```text
##################################################
#             BEGIN ERROR MESSAGE                #
##################################################
-- String does not contain substring --
string     : some text
substring  : SOME
match mode : literal
case       : sensitive
note       : it matches without the '_case' suffix
--

-- stack trace --
${PWD}/tests/example.bats:12: assert_string_contains_case
--
##################################################
#              END ERROR MESSAGE                 #
##################################################
```

The other examples in this documentation leave out the banner.

## Multi-line values

When any value spans lines, every row switches to a labeled form with its line count:

```text
-- Line does not contain substring --
line (1 line):
1
substring (1 line):
absent
match mode (1 line):
literal
case (1 line):
insensitive
context (4 lines):
  0: Usage: tool.sh
> 1: Reading config
  2: Deleted 12 files
  3: Done.
--
```

## Control characters

Captured output can hold escape sequences that move the cursor or clear the screen. A report shows the control characters of a value in caret notation, so they can't change how your terminal shows the failure. An escape reads `^[` and a carriage return reads `^M`. Newlines and tabs are kept as they are.

`flunk` does the same for a message passed as an argument. A message piped to it is printed unchanged.

## Diffs

When a report has an `expected` and an `actual` row and either value spans lines, the report shows a unified diff of the 2:

```text
-- Strings are not equal --
--- expected
+++ actual
@@ -1,3 +1,3 @@
 first
-second
+changed
 third
--
```

The diff is colored when the platform's `diff` supports `--color`. Set `NO_COLOR` to any non-empty value to turn the color off, or `BATS_HELPERS_REPORT_COLOR` to override `NO_COLOR`:

```bash
export BATS_HELPERS_REPORT_COLOR=0
```

## Stack traces and stable paths

The stack trace names the file, line and function of each of your own frames, and leaves out those of the library and bats-core. A failure deep inside a helper points at the helper as well as the test.

Paths that change between runs become the names of the variables that hold them, so the same failure has the same text on every machine. This covers the bats-core temporary directories, the working directory and the home directory.
