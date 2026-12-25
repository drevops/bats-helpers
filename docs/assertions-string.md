# String assertions

Assertions and utilities for plain strings.

Source: [`src/assert.string.bash`](../src/assert.string.bash)

## Assertions

| Function Name                   | Description                                               |
|---------------------------------|-----------------------------------------------------------|
| `assert_empty`                  | Asserts that a string is empty                            |
| `assert_not_empty`              | Asserts that a string isn't empty                        |
| `assert_equal`                  | Asserts that 2 strings are equal                        |
| `assert_string_contains`        | Asserts that a string contains a given substring          |
| `assert_string_not_contains`    | Asserts that a string doesn't contain a substring        |
| `assert_string_starts_with`     | Asserts that a string starts with a substring             |
| `assert_string_not_starts_with` | Asserts that a string doesn't start with a substring     |
| `assert_string_ends_with`       | Asserts that a string ends with a substring               |
| `assert_string_not_ends_with`   | Asserts that a string doesn't end with a substring       |
| `assert_string_matches`         | Asserts that a string matches a regular expression        |
| `assert_string_not_matches`     | Asserts that a string doesn't match a regular expression |
| `assert_string_matches_format`     | Asserts that a string matches a format string          |
| `assert_string_not_matches_format` | Asserts that a string doesn't match a format string   |

Every `assert_string_*` assertion has a `_case` twin that matches case-sensitively, such as `assert_string_contains_case`. `assert_empty`, `assert_not_empty` and `assert_equal` compare exactly and have no twin. See [Match modes](match-modes.md).

`assert_equal` takes the expected string first and the actual string second. The string, file and directory `contains` assertions take the container first and the string to look for second:

```bash
assert_string_contains "some needle in a haystack" "needle"
assert_file_contains "${file}" "needle"
assert_dir_contains_string "${dir}" "needle"
```

## String utilities

| Function Name            | Description                                                          |
|--------------------------|----------------------------------------------------------------------|
| `string_random`          | Generates a random alphanumeric string, 8 characters long by default |
| `string_strip_ansi`      | Prints a string without ANSI escape sequences                        |
| `string_match`           | Reports whether a needle matches a haystack, without asserting on it |
| `string_format_to_regex` | Translates a format string into an extended regular expression       |

`string_match` makes the same comparison as an assertion, but returns its result without a failure report. Call it in a condition, because a bare call that doesn't match still fails the test. Its arguments are:

1. The haystack.
2. The needle.
3. The mode: `literal` or `regex`. For a format string, pass the result of `string_format_to_regex` as the needle and `regex` as the mode.
4. The case sensitivity: `1` to match case, `0` to ignore it.
5. The anchor: `anywhere`, `start` or `end`.

The following example checks a prefix, then expands a format string:

```bash
# Haystack, needle, mode, case sensitivity, anchor.
if string_match "Deleted 12 files" "deleted" "literal" 0 "start"; then
  echo "The files were deleted."
fi

# Prints 'Deleted [0-9]+ files'.
string_format_to_regex "Deleted %d files"
```

`string_match` returns `0` when the needle matches, `1` when it doesn't, and `2` when the needle isn't a usable regular expression. It reports through the exit status alone and prints nothing.

A needle without a carriage return matches CRLF text as it matches LF text, and a needle that holds one is matched byte for byte. See [Line endings](match-modes.md#line-endings).

`string_strip_ansi` takes the string as an argument, or reads it from STDIN when called without one:

```bash
# Prints 'Error: file not found'.
string_strip_ansi $'\033[31mError:\033[0m file not found'

plain="$(string_strip_ansi <"${log_file}")"
```

It removes colors, cursor movement, window titles, hyperlinks (the link text stays) and the other escape sequences that start with the `ESC` character. Everything else is kept, including multi-byte characters, carriage returns and a sequence that was cut off before its end. To strip the result of `run`, use [`output_strip_ansi`](assertions-command.md#escape-sequences).
