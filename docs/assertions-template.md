# Template assertions

Assertions that compare a value with a template: an expected block of text where single lines can carry a pattern, be missing or repeat.

Source: [`src/assert.template.bash`](../src/assert.template.bash)

| Function Name                   | Description                                                           | Arguments           |
|---------------------------------|-----------------------------------------------------------------------|---------------------|
| `assert_output_equals_template` | Asserts that the output of the last command equals a template         | `[template]`        |
| `assert_stderr_equals_template` | Asserts that the standard error of the last command equals a template | `[template]`        |
| `assert_string_equals_template` | Asserts that a string equals a template                               | `string` `template` |

Use a template when most lines of the output are fixed and a few vary between runs. The output and standard error assertions read the template from STDIN when you leave it out:

```bash
@test "removes old files" {
  run my_tool clean

  assert_output_equals_template <<'TEMPLATE'
Reading config
Warning: cache is empty (literal?)
Deleted [a-z]+\.log (regex+)
Deleted %d files in %fs (format)
Done
TEMPLATE
}
```

`Reading config` and `Done` have to match exactly. The warning can be missing, the third line stands for 1 or more deleted logs, and the fourth accepts any numbers.

`assert_stderr_equals_template` needs `run --separate-stderr`. See [Standard error](assertions-command.md#standard-error).

## Markers

A marker is a mode in parentheses at the end of a line, after a space. The space and the marker aren't part of the text to match:

| Marker      | The line is                                                |
|-------------|------------------------------------------------------------|
| `(literal)` | Literal text                                               |
| `(format)`  | A [format string](match-modes.md#format-strings)           |
| `(regex)`   | An extended regular expression                             |

A pattern has to match the whole line, so `^` and `$` aren't needed. Every comparison is case-sensitive.

Add a sign after the mode to change how many times the line can appear. It works with every mode:

| Sign | Example      | The line appears |
|------|--------------|------------------|
| None | `(format)`   | Once             |
| `?`  | `(literal?)` | Once or not at all |
| `+`  | `(regex+)`   | 1 or more times  |
| `*`  | `(regex*)`   | Any number of times, or not at all |

For an empty line that can be missing, write a space followed by `(literal?)`.

## Escape a line that looks like a marker

Only the last marker of a line is read. To match text that ends in a marker, add ` (literal)` after it:

```text
Choose a mode (regex) (literal)
```

This line matches the text `Choose a mode (regex)`. Any other text in parentheses, such as `(optional)` or `(Regex)`, is literal and needs no escaping.

## Several optional or repeated lines in a row

The value equals the template when there is at least 1 way to match every line in order. A repeated line leaves the lines that a later template line needs, so this template matches any block that ends with a number and `Done`:

```text
.* (regex*)
%d (format)
Done
```

Lines keep the order of the template, even when all of them are optional. An empty value equals a template where every line can be missing.

## Failures

A mismatch fails with a diff. Lines that match count as equal and appear as the template writes them. This includes a line that can be missing, and a repeated line appears once:

```text
-- Output does not equal template --
--- expected
+++ actual
@@ -2,4 +2,4 @@
 Warning: cache is empty (literal?)
 Deleted [a-z]+\.log (regex+)
 Deleted %d files in %fs (format)
-Done
+Failed
--
```

A line of the value that looks like a marker appears in its escaped form, ready to copy into the template.

When the value is thousands of lines long or many lines differ, the assertion can stop aligning them. A few dozen differences spread over a few hundred lines can be enough. The report then has a note, and its diff can include lines that match a pattern.

A pattern that can't be used is an error that names its line:

```text
Invalid regular expression '[' on line 3 of the template.
```

## Line endings

Line endings count, as in the other equality assertions. A line of the value that ends in a carriage return matches only a template line that ends in one, after the marker if it has one. See [Line endings](match-modes.md#line-endings).
