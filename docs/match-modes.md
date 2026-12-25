# Match modes

The name of an assertion says how it reads the needle, which is the text to look for, and whether case matters. To change the match mode, pick another assertion.

The modes apply to the string, output, standard error, line, file and directory assertions. The matching code is in [`src/assert.string.bash`](../src/assert.string.bash).

The verb says **how the needle is read**:

| Verb             | The needle is                             |
|------------------|-------------------------------------------|
| `contains`       | A literal substring                       |
| `starts_with`    | A literal prefix                          |
| `ends_with`      | A literal suffix                          |
| `matches`        | An extended regular expression            |
| `matches_format` | A [format string](#format-strings)         |

The `not_` prefix **negates the match**. The `_case` suffix makes it **case-sensitive**. Without the suffix, the match ignores case:

```bash
assert_output_contains            "Deleted 12 files"    # ignores case
assert_output_contains_case       "Deleted 12 files"    # case-sensitive
assert_output_not_contains        "Removed"
assert_output_not_contains_case   "removed"

assert_output_matches             'Deleted [0-9]+ files'
assert_output_matches_case        'Deleted [0-9]+ files'
assert_output_matches_format      "Deleted %d files"

assert_string_starts_with_case    "${line}" "WARNING"
assert_file_not_matches_case      "${log}" 'FATAL'
```

`string`, `output`, `stderr` and `file` each have these 12 names for `contains`, `matches` and `matches_format`. The [line assertions](assertions-line.md) have them too, for a line at an index, for any line and for a count of lines. The [directory assertions](assertions-file.md#searching-a-directory) have `contains_string` and `matches`. The prefix and suffix assertions exist for `string` only. A needle that looks like an option needs no escaping:

```bash
assert_output_contains "usage: --verbose enables logging"
```

## Format strings

**Prefer a literal assertion.** Its needle can hold any character, and its failure report is easier to compare with the value. When part of a value varies between runs, use `matches_format` if a placeholder fits that part, such as a number or a word. Use `matches` for anything else, such as a timestamp:

| Placeholder | Matches                                   |
|-------------|-------------------------------------------|
| `%d`        | A run of digits                           |
| `%f`        | A number with an optional fractional part |
| `%s`        | A run of non-whitespace characters        |
| `%%`        | A literal `%`                             |

A `%` before any other character is an error, so write a literal one as `%%`. All other text is literal. A format string can match any part of the value:

```bash
assert_output_matches_format "Deleted %d files in %fs"
assert_file_matches_format "${log}" "user %s logged in"
```

## Anchoring

The prefix and suffix assertions, and `^` and `$` in a regular expression, apply to the whole value and not to each of its lines:

```bash
# The whole output is 'Done', not merely one of its lines.
assert_output_matches '^Done$'
```

## Line endings

A needle without a carriage return matches CRLF text as it matches LF text. Before the match, a carriage return is dropped from the value when it precedes a line feed or ends the value. A carriage return anywhere else is part of the text:

```bash
# Both pass whether the output ends its lines with LF or with CRLF.
assert_output_contains $'Reading config\nDone'
assert_output_matches 'Done$'
```

A needle that holds a carriage return is matched byte for byte, so an assertion can check the line endings themselves:

```bash
# The output holds a carriage return.
assert_output_contains $'\r'

# The output holds no carriage return.
assert_output_not_contains $'\r'
```

The equality assertions compare bytes, so a CRLF value doesn't equal its LF counterpart. That covers `assert_equal`, `assert_output`, `assert_stderr`, `assert_line`, `assert_any_line`, the file and directory equality assertions, the snapshot and template assertions and the `equals` mock matcher. The `_ignore_spaces` file assertions are the exception, because they treat a carriage return at the end of a line as whitespace.

## Failures

A needle that isn't a valid regular expression is an error, so a `not_matches` assertion fails on it too:

```text
Invalid regular expression '['.
```

The failure report names the mode and the case sensitivity. A note says when the opposite case sensitivity would have changed the result:

```text
-- String does not contain substring --
string     : some text
substring  : SOME
match mode : literal
case       : sensitive
note       : it matches without the '_case' suffix
--
```

For an assertion that counts lines, the note says that it `passes` with the opposite case sensitivity.

## Matching without asserting

`string_match` makes the same comparison without asserting on it, and `string_format_to_regex` expands a format string. See [String utilities](assertions-string.md#string-utilities).
