# File utilities

Utilities for creating, trimming, backing up and restoring the files a test works with.

Source: [`src/file.bash`](../src/file.bash)

| Function Name      | Description                                                                |
|--------------------|----------------------------------------------------------------------------|
| `file_mktouch`     | Creates a file and any missing parent directories                          |
| `file_trim`        | Removes the last line of a file in place                                   |
| `file_read_env`    | Evaluates an expression with the variables from the `./.env` file in scope |
| `file_backup_path` | Resolves the backup location of a file                                     |
| `file_add_var`     | Appends a variable assignment to a file, backing the file up first         |
| `file_restore`     | Restores a file from the backup taken by `file_add_var`                    |

| Variable                       | Read by                                            | Description                                                        |
|--------------------------------|----------------------------------------------------|--------------------------------------------------------------------|
| `BATS_HELPERS_FILE_BACKUP_DIR` | `file_add_var`, `file_restore`, `file_backup_path` | Backup root. Defaults to `${BATS_TEST_TMPDIR}/bats-helpers-backup` |

## File backups

`file_add_var` backs a file up before modifying it, and `file_restore` puts that backup back. Backups go to `${BATS_TEST_TMPDIR}/bats-helpers-backup`, under the same path as the source file. BATS removes them with the rest of the test sandbox, and concurrent runs can't overwrite each other's backups.

Set `BATS_HELPERS_FILE_BACKUP_DIR` to store them elsewhere. Keep the directory inside `${BATS_TEST_TMPDIR}`, because BATS doesn't remove other directories and concurrent runs share them:

```bash
export BATS_HELPERS_FILE_BACKUP_DIR="${BATS_TEST_TMPDIR}/backups"
```

Only the current user can read the backups, so `file_restore` brings back a file that was deleted with access for that user alone. A file that still exists keeps its permissions. In a custom directory, `file_add_var` and `file_restore` fail when anything on the way to the backup is a symlink or belongs to another user. Both functions fail when the file itself is a symlink, so pass the path of its target. `file_add_var` also fails when the backup path is the file itself, as it would be with the backup directory set to `.` and a relative path.

Use `file_backup_path` to resolve where a given file's backup is stored:

```bash
assert_file_exists "$(file_backup_path "${BATS_TEST_TMPDIR}/.env")"
```

## Reading an env file

`file_read_env` sources `./.env`, so any command in that file runs in your test. Use it only on a file you trust.

`file_add_var` writes the value exactly as you pass it. When a shell will read the file, quote a value that you don't control:

```bash
file_add_var "${BATS_TEST_TMPDIR}/.env" "TITLE" "$(printf '%q' "${title}")"
```
