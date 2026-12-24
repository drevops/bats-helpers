# File assertions

Assertions for files, directories and symbolic links.

Source: [`src/assert.file.bash`](../src/assert.file.bash)

## Files

| Function Name                    | Description                                            |
|----------------------------------|--------------------------------------------------------|
| `assert_file_exists`             | Asserts that a file exists                             |
| `assert_file_not_exists`         | Asserts that a file does not exist                     |
| `assert_file_contains`           | Asserts that a file contains a string                  |
| `assert_file_not_contains`       | Asserts that a file does not contain a string          |
| `assert_file_matches`            | Asserts that a file matches a regular expression       |
| `assert_file_not_matches`        | Asserts that a file does not match a regular expression |
| `assert_file_matches_format`     | Asserts that a file matches a format string            |
| `assert_file_not_matches_format` | Asserts that a file does not match a format string     |
| `assert_files_equal`             | Asserts that two files are equal                       |
| `assert_files_equal_ignore_spaces` | Asserts that two files are equal, ignoring blank lines and whitespace changes |
| `assert_files_not_equal`         | Asserts that two files are not equal                   |
| `assert_files_not_equal_ignore_spaces` | Asserts that two files are not equal, ignoring blank lines and whitespace changes |
| `assert_binary_files_equal`      | Asserts that two binary files are equal                |
| `assert_binary_files_not_equal`  | Asserts that two binary files are not equal            |
| `assert_file_mode`               | Asserts the exact file permission mode                 |
| `assert_file_executable`         | Asserts that a file is executable                      |
| `assert_file_not_executable`     | Asserts that a file is not executable                  |
| `assert_file_empty`              | Asserts that a file is empty                           |
| `assert_file_not_empty`          | Asserts that a file is not empty                       |
| `assert_file_size`               | Asserts that a file has a size in bytes                |
| `assert_file_not_size`           | Asserts that a file does not have a size in bytes      |
| `assert_file_owner`              | Asserts that a file belongs to a user                  |
| `assert_file_not_owner`          | Asserts that a file does not belong to a user          |

## Directories and symlinks

| Function Name                    | Description                                            |
|----------------------------------|--------------------------------------------------------|
| `assert_dir_exists`              | Asserts that a directory exists                        |
| `assert_dir_not_exists`          | Asserts that a directory does not exist                |
| `assert_dir_empty`               | Asserts that a directory is empty                      |
| `assert_dir_not_empty`           | Asserts that a directory is not empty                  |
| `assert_dir_contains_string`     | Asserts that a directory contains a string in one of its files |
| `assert_dir_not_contains_string` | Asserts that a directory does not contain a string in any of its files |
| `assert_dir_matches`             | Asserts that a file of a directory matches a regular expression |
| `assert_dir_not_matches`         | Asserts that no file of a directory matches a regular expression |
| `assert_dirs_equal`              | Asserts that two directories are equal                 |
| `assert_symlink_exists`          | Asserts that a symbolic link exists                    |
| `assert_symlink_not_exists`      | Asserts that a symbolic link does not exist            |
| `assert_symlink_target`          | Asserts that a symbolic link points to a target        |
| `assert_symlink_not_target`      | Asserts that a symbolic link does not point to a target |

The 6 file `contains`, `matches` and `matches_format` assertions and the 4 directory `contains_string` and `matches` assertions each have a `_case` twin that matches case-sensitively - `assert_file_contains_case`, `assert_dir_matches_case` and so on. See [Match modes](match-modes.md).

| Variable                          | Read by                                                               | Description                                                                             |
|-----------------------------------|-----------------------------------------------------------------------|-----------------------------------------------------------------------------------------|
| `BATS_HELPERS_ASSERT_DIR_EXCLUDE` | `assert_dir_contains_string`, `assert_dir_matches` and their variants | Array of directory names to exclude from the search, on top of the always-excluded four |

## Globs

`assert_file_exists` and `assert_file_not_exists` accept a glob. Only the first match decides the outcome, and the failure is reported once however many paths the glob expands to:

```bash
assert_file_exists "${dir}/*.txt"
assert_file_not_exists "${dir}/*.rtf"
```

## File attributes

The executable, empty, size and owner assertions report the expected and the actual value. A missing file fails both the positive and the negative form:

```bash
assert_file_executable "${dir}/install.sh"
assert_file_not_empty "${dir}/install.log"
assert_file_size "${dir}/archive.tar" 10240
assert_file_owner "${dir}/config.yml" "www-data"
```

They follow symlinks. The executable, empty and size assertions need a regular file, so a directory fails them, while the owner assertions also accept a directory. The executable assertions check whether the current user can run the file.

An owner is a user name or a numeric user ID. Use the ID in a container where the user has no name:

```bash
assert_file_owner "${dir}/config.yml" 1000
```

## File modes

`assert_file_mode` compares the exact permission mode of a file or a directory, so a `666` file fails for `644`. Write the mode as 3 octal digits. Add a leading digit only when the setuid, setgid or sticky bit is set:

```bash
assert_file_mode "${dir}/config.yml" 644
assert_file_mode "${dir}/bin/helper" 4755
```

The mode of a new file depends on the umask. Set the umask before the code under test creates the file, so the assertion gets the same mode on every machine:

```bash
umask 022
touch "${dir}/config.yml"
assert_file_mode "${dir}/config.yml" 644
```

For a symlink, `assert_file_mode` reads the mode of the link itself, which differs between Linux and macOS. Pass the path of the target instead.

## Symlink targets

`assert_symlink_target` and `assert_symlink_not_target` compare the target as it's written in the link, so a relative target and the absolute path of the same file are different. The target doesn't have to exist, but the link does - a path that isn't a symlink fails both assertions:

```bash
ln -s "../shared/config.yml" "${dir}/config.yml"
assert_symlink_target "${dir}/config.yml" "../shared/config.yml"
assert_symlink_not_target "${dir}/config.yml" "${root}/shared/config.yml"
```

## Comparing files

`assert_files_equal_ignore_spaces` and `assert_files_not_equal_ignore_spaces` compare 2 text files ignoring blank lines and whitespace changes:

```bash
assert_files_equal_ignore_spaces "${file1}" "${file2}"
assert_files_not_equal_ignore_spaces "${file1}" "${file2}"
```

When 2 text files differ, `assert_files_equal` and `assert_files_equal_ignore_spaces` report the difference as a unified diff. Its 2 sides are labeled `file` and `other file`, after the rows that name the paths.

`assert_dirs_equal` compares symlinks by their target instead of following them. It fails when it can't read a directory, and when it meets an entry that is neither a regular file nor a symlink, such as a named pipe. Empty directories aren't compared.

## Searching a directory

`assert_dir_contains_string` and `assert_dir_not_contains_string` read the string as a literal substring. `assert_dir_matches` and `assert_dir_not_matches` read it as an extended regular expression. All 4 ignore case and have `_case` twins, as described in [Match modes](match-modes.md).

The search covers the regular files in the directory and its subdirectories:

- The contents of each file are matched as 1 string, so a needle can span lines, and `^` and `$` anchor to the whole file.
- A needle without a carriage return matches a CRLF file as it matches an LF one. See [Line endings](match-modes.md#line-endings).
- Binary files, which hold a NUL byte, are skipped.
- `.git`, `.idea`, `vendor` and `node_modules` are always excluded.

A failed negated assertion lists the matching files in a `files` row of its report. Set `BATS_HELPERS_ASSERT_DIR_EXCLUDE` to an array of additional directory names to exclude:

```bash
declare -a BATS_HELPERS_ASSERT_DIR_EXCLUDE=("build" "dist")
assert_dir_contains_string "${dir}" "needle"
assert_dir_matches "${dir}" 'TODO|FIXME'
```
