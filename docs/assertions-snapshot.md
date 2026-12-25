# Snapshot assertions

Assertions that compare a value with a snapshot: a file stored beside the test that you refresh on request.

Source: [`src/assert.snapshot.bash`](../src/assert.snapshot.bash)

| Function Name                   | Description                                                              | Arguments         |
|---------------------------------|--------------------------------------------------------------------------|-------------------|
| `assert_output_equals_snapshot` | Asserts that the output of the last command equals a snapshot            | `[name]`          |
| `assert_stderr_equals_snapshot` | Asserts that the standard error of the last command equals a snapshot    | `[name]`          |
| `assert_string_equals_snapshot` | Asserts that a string equals a snapshot                                  | `string` `[name]` |
| `assert_file_equals_snapshot`   | Asserts that the contents of a text file equal a snapshot                | `file` `[name]`   |

| Variable                       | Description                                                                       |
|--------------------------------|-----------------------------------------------------------------------------------|
| `BATS_HELPERS_SNAPSHOT_UPDATE` | `1` turns on update mode, which creates missing snapshots and rewrites the ones that differ. Any other value leaves it off |

Use a snapshot when the expected value is too long to keep in the test:

```bash
@test "prints usage" {
  run my_tool --help
  assert_success
  assert_output_equals_snapshot
}
```

`assert_stderr_equals_snapshot` needs `run --separate-stderr`. See [Standard error](assertions-command.md#standard-error).

## Create and update snapshots

To create or update snapshots, run the tests in update mode:

```bash
BATS_HELPERS_SNAPSHOT_UPDATE=1 bats tests/
```

Review the changed snapshots, then commit them with the tests. Leave update mode off in CI, so that a missing snapshot fails the test there.

A mismatch fails with a unified diff that names the snapshot file:

```text
-- Output does not equal snapshot --
snapshot (1 line):
${PWD}/tests/__snapshots__/usage.bats/test_prints_usage.snap
difference (8 lines):
--- ${PWD}/tests/__snapshots__/usage.bats/test_prints_usage.snap
+++ output
@@ -1,2 +1,2 @@
 Usage: my_tool [options]
-  --force  Overwrite files
\ No newline at end of file
+  --force  Overwrite existing files
\ No newline at end of file
note (1 line):
run the test with BATS_HELPERS_SNAPSHOT_UPDATE=1 to update the snapshot
--
```

## Snapshot files

The test `prints usage` in `tests/usage.bats` uses the snapshot `tests/__snapshots__/usage.bats/test_prints_usage.snap`. The filename is the name bats-core gives the test: a space becomes `_`, and any other special character becomes its hexadecimal code. When you rename a test, rename its snapshot too.

When a test needs more than 1 snapshot, pass a name to each assertion. A name can hold letters, digits, `_`, `.` and `-`. It goes before the extension, as in `test_prints_usage.summary.snap`:

```bash
assert_output_equals_snapshot "summary"
assert_file_equals_snapshot "${BATS_TEST_TMPDIR}/config.yml" "config"
```

Update mode fails when assertions in one test compare different values with the same snapshot. It also fails to write a snapshot when that file, or one of its 2 directories, is a symlink. Delete the snapshots of removed tests yourself.

## Placeholders

A snapshot is a [format string](match-modes.md#format-strings). Where a value varies between runs, edit the snapshot and put a placeholder there:

```text
my_tool %s
Finished in %fs
Progress: 100%%
```

Write a literal `%` as `%%`. Update mode writes it that way for you.

Update mode keeps your placeholders and rewrites the lines around them. When a line with a placeholder matches no line of the new value, the update fails and leaves the snapshot unchanged. It also fails when the changed part holds a placeholder and is too long. The changed part runs from the first to the last changed line. Its line count in the snapshot multiplied by its line count in the new value can be at most 40,000. Edit the snapshot by hand, or delete it and create it again.

## What is compared

Outside the placeholders, the comparison is exact and case-sensitive:

- **Paths**: paths that change between runs become the names of the variables that hold them, as in [failure reports](failure-reporting.md#stack-traces-and-stable-paths). The temporary directory of a test becomes `${BATS_TEST_TMPDIR}`.
- **Trailing newlines**: they count. `run` drops the trailing newlines of a command, so use `run --keep-empty-lines` to compare them. Exclude `.snap` files from formatters that add a final newline.
- **Line endings**: they count. If git converts line endings on checkout, add `*.snap -text` to `.gitattributes`.
- **Binary files**: the assertion fails on a file that holds a NUL byte.
