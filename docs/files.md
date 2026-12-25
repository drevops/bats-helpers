# File utilities

Utilities for creating, trimming, backing up and restoring the files a test works with.

Source: [`src/file.bash`](../src/file.bash)

| Function Name      | Description                                                                | Arguments               |
|--------------------|----------------------------------------------------------------------------|-------------------------|
| `file_mktouch`     | Creates a file and any missing parent directories                          | `file`                  |
| `file_trim`        | Removes the last line of a file in place                                   | `file`                  |
| `file_read_env`    | Evaluates an expression with the variables from the `./.env` file in scope | `expression`            |
| `file_backup_path` | Resolves the backup location of a file                                     | `file`                  |
| `file_add_var`     | Appends a variable assignment to a file, backing the file up first         | `file`, `name`, `value` |
| `file_restore`     | Restores a file from the backup taken by `file_add_var`                    | `file`                  |

| Variable                       | Read by                                            | Description                                                        |
|--------------------------------|----------------------------------------------------|--------------------------------------------------------------------|
| `BATS_HELPERS_FILE_BACKUP_DIR` | `file_add_var`, `file_restore`, `file_backup_path` | Backup directory. Defaults to `${BATS_TEST_TMPDIR}/bats-helpers-backup` |

## File backups

`file_add_var` backs a file up before modifying it, and `file_restore` puts that backup back. By default, backups go to `${BATS_TEST_TMPDIR}/bats-helpers-backup`, under the same path as the source file. BATS removes them with the rest of the test sandbox, and concurrent runs can't overwrite each other's backups.

Set `BATS_HELPERS_FILE_BACKUP_DIR` to store them elsewhere. Keep the directory inside `${BATS_TEST_TMPDIR}`, because BATS doesn't remove other directories and concurrent runs share them:

```bash
export BATS_HELPERS_FILE_BACKUP_DIR="${BATS_TEST_TMPDIR}/backups"
```

Each `file_add_var` call replaces the backup, so `file_restore` undoes only the last call. The backup path is the path as you write it, without a leading `/`, so write it in the same way in both calls. 2 files share a backup when their paths differ only in that `/`, such as `tmp/config` and `/tmp/config`.

Only the current user can read the backups. When the file was deleted, `file_restore` creates it with read and write access for the current user alone. A writable file that still exists keeps its permissions.

`file_add_var` and `file_restore` fail in these cases:

- The file is a symlink. Pass the path of its target.
- The path has a `..` component.
- A subdirectory of the backup directory that leads to the backup, or the backup itself, is a symlink or belongs to another user.

`file_restore` also fails when the file has no backup. `file_add_var` also fails when the file is missing, and when the file would be its own backup, as with the backup directory set to `.` and a relative path.

Use `file_backup_path` to resolve where a given file's backup is stored:

```bash
assert_file_exists "$(file_backup_path "${BATS_TEST_TMPDIR}/.env")"
```

## Reading an env file

`file_read_env` sources `./.env`, then expands the expression and prints the result. Put the expression in single quotes, so that it expands after the file is read:

```bash
run file_read_env '${APP_NAME}'
assert_output "my_app"
```

A value in the file takes precedence over a variable that is already exported. The exported variable gets its previous value back after the expansion.

Any command in the file runs in your test, so use `file_read_env` only on a file you trust.

`file_add_var` writes the value exactly as you pass it. It adds no line break before the assignment, so in a file without a final newline the assignment joins the last line. When a shell will read the file, quote a value that you don't control:

```bash
file_add_var "${BATS_TEST_TMPDIR}/.env" "TITLE" "$(printf '%q' "${title}")"
```
