# Line assertions

Assertions for single lines of the output. `run` splits the output it captures into `${lines[@]}`, and these assertions read that array.

Source: [`src/assert.line.bash`](../src/assert.line.bash)

## By index

Assert a line by index. A negative index counts back from the end, so `-1` is the last line:

| Function Name                    | Description                                                        |
|----------------------------------|--------------------------------------------------------------------|
| `assert_line`                    | Asserts that the line at an index equals a string                  |
| `assert_line_not`                | Asserts that the line at an index doesn't equal a string          |
| `assert_line_contains`           | Asserts that the line at an index contains a string                |
| `assert_line_not_contains`       | Asserts that the line at an index doesn't contain a string        |
| `assert_line_matches`            | Asserts that the line at an index matches a regular expression     |
| `assert_line_not_matches`        | Asserts that the line at an index doesn't match a regular expression |
| `assert_line_matches_format`     | Asserts that the line at an index matches a format string          |
| `assert_line_not_matches_format` | Asserts that the line at an index doesn't match a format string   |

## Any line

Assert that some line matches, without pinning which one. The positive reads `any`, the negative reads `no`:

| Function Name                       | Description                                            |
|-------------------------------------|--------------------------------------------------------|
| `assert_any_line`                   | Asserts that some line equals a string                 |
| `assert_no_line`                    | Asserts that no line equals a string                   |
| `assert_any_line_contains`          | Asserts that some line contains a string               |
| `assert_no_line_contains`           | Asserts that no line contains a string                 |
| `assert_any_line_matches`           | Asserts that some line matches a regular expression    |
| `assert_no_line_matches`            | Asserts that no line matches a regular expression      |
| `assert_any_line_matches_format`    | Asserts that some line matches a format string         |
| `assert_no_line_matches_format`     | Asserts that no line matches a format string           |

## Counts

Assert how many lines there are, or how many of them a needle matches:

| Function Name                        | Description                                                |
|--------------------------------------|------------------------------------------------------------|
| `assert_line_count`                  | Asserts the number of lines                                |
| `assert_line_count_not`              | Asserts that the number of lines differs                   |
| `assert_line_count_contains`         | Asserts how many lines contain a string                    |
| `assert_line_count_not_contains`     | Asserts how many lines don't contain a string             |
| `assert_line_count_matches`          | Asserts how many lines match a regular expression          |
| `assert_line_count_not_matches`      | Asserts how many lines don't match a regular expression   |
| `assert_line_count_matches_format`   | Asserts how many lines match a format string               |
| `assert_line_count_not_matches_format` | Asserts how many lines don't match a format string      |

Every `contains`, `matches` and `matches_format` assertion on this page has a `_case` twin that matches case-sensitively, such as `assert_line_contains_case`. The other assertions compare exactly and have no twin. See [Match modes](match-modes.md).

## Negation

`not` negates the word that follows it:

- `assert_line_count_not_contains 3 "error"` asserts that 3 lines don't contain `error`. Any number of other lines can contain it.
- `assert_line_not` and `assert_line_count_not` have no word after `not`, so they negate the comparison: the line or the number of lines is different.

The following example shows assertions of each kind:

```bash
run ./script.sh

assert_line 0 "Usage: script.sh [options]"
assert_line -1 "Done."
assert_line_contains 2 "config"
assert_any_line_matches 'Deleted [0-9]+ files'
assert_no_line_contains "Warning"
assert_line_count 4
assert_line_count_contains 2 "error"
```

## Failures

An index outside the captured lines is an error that names the index and the number of lines:

```text
Line index '5' is out of range for output with 2 lines.
```

The assertions by index and the `assert_no_line` assertions show the line with the lines around it. A `>` marks the line:

```text
-- Line does not contain substring --
line (1 line):
2
substring (1 line):
error
match mode (1 line):
literal
case (1 line):
insensitive
context (4 lines):
  0: Usage: tool.sh
  1: Reading config
> 2: all good
  3: Done.
--
```

## Empty lines and indices

`run` drops empty lines, so every index after an empty line shifts. Pass `--keep-empty-lines` when the test checks empty lines, or when an index has to match the output as it was printed:

```bash
bats_require_minimum_version 1.13.0

# 'lines' holds 'first' and 'third'; the empty line is not an element.
run printf '%s\n' "first" "" "third"
assert_line_count 2
assert_line 1 "third"

# 'lines' holds all three, and the indices match the printed output.
run --keep-empty-lines printf '%s\n' "first" "" "third"
assert_line_count 3
assert_line 1 ""
assert_line 2 "third"
```

The `bats_require_minimum_version` declaration has to be `1.5.0` or newer. Otherwise bats-core prints a `BW02` warning for every `run` that has a flag.
