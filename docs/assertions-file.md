# File assertions

Assertions for files, directories and symbolic links.

Source: [`src/assert.file.bash`](../src/assert.file.bash)

## Files

| Function Name                    | Description                                            |
|----------------------------------|--------------------------------------------------------|
| `assert_file_exists`             | Asserts that a file exists                             |
| `assert_file_not_exists`         | Asserts that a file doesn't exist                     |
| `assert_file_contains`           | Asserts that a file contains a string                  |
| `assert_file_not_contains`       | Asserts that a file doesn't contain a string          |
| `assert_file_matches`            | Asserts that a file matches a regular expression       |
| `assert_file_not_matches`        | Asserts that a file doesn't match a regular expression |
| `assert_file_matches_format`     | Asserts that a file matches a format string            |
| `assert_file_not_matches_format` | Asserts that a file doesn't match a format string     |
| `assert_files_equal`             | Asserts that 2 files are equal                       |
| `assert_files_equal_ignore_spaces` | Asserts that 2 files are equal, ignoring blank lines and whitespace changes |
| `assert_files_not_equal`         | Asserts that 2 files aren't equal                   |
| `assert_files_not_equal_ignore_spaces` | Asserts that 2 files aren't equal, ignoring blank lines and whitespace changes |
| `assert_binary_files_equal`      | Asserts that 2 binary files are equal                |
| `assert_binary_files_not_equal`  | Asserts that 2 binary files aren't equal            |
| `assert_file_mode`               | Asserts the exact file permission mode                 |
| `assert_file_executable`         | Asserts that a file is executable                      |
| `assert_file_not_executable`     | Asserts that a file isn't executable                  |
| `assert_file_empty`              | Asserts that a file is empty                           |
| `assert_file_not_empty`          | Asserts that a file isn't empty                       |
| `assert_file_size`               | Asserts that a file has a size in bytes                |
| `assert_file_not_size`           | Asserts that a file doesn't have a size in bytes      |
| `assert_file_owner`              | Asserts that a file belongs to a user                  |
| `assert_file_not_owner`          | Asserts that a file doesn't belong to a user          |

## Directories and symlinks

| Function Name                    | Description                                            |
|----------------------------------|--------------------------------------------------------|
| `assert_dir_exists`              | Asserts that a directory exists                        |
| `assert_dir_not_exists`          | Asserts that a directory doesn't exist                |
| `assert_dir_empty`               | Asserts that a directory is empty                      |
| `assert_dir_not_empty`           | Asserts that a directory isn't empty                  |
| `assert_dir_contains_string`     | Asserts that a directory contains a string in one of its files |
| `assert_dir_not_contains_string` | Asserts that a directory doesn't contain a string in any of its files |
| `assert_dir_matches`             | Asserts that a file of a directory matches a regular expression |
| `assert_dir_not_matches`         | Asserts that no file of a directory matches a regular expression |
| `assert_dirs_equal`              | Asserts that 2 directories are equal                 |
| `assert_symlink_exists`          | Asserts that a symbolic link exists                    |
| `assert_symlink_not_exists`      | Asserts that a symbolic link doesn't exist            |
| `assert_symlink_target`          | Asserts that a symbolic link points to a target        |
| `assert_symlink_not_target`      | Asserts that a symbolic link doesn't point to a target |

The 6 file `contains`, `matches` and `matches_format` assertions and the 4 directory `contains_string` and `matches` assertions each have a `_case` twin that matches case-sensitively, such as `assert_file_contains_case` and `assert_dir_matches_case`. See [Match modes](match-modes.md).

| Variable                          | Read by                                                               | Description                                                                             |
|-----------------------------------|-----------------------------------------------------------------------|-----------------------------------------------------------------------------------------|
| `BATS_HELPERS_ASSERT_DIR_EXCLUDE` | `assert_dir_contains_string`, `assert_dir_matches` and their variants | Array of directory names or `find -name` patterns to exclude from the search, on top of the 4 that are [always excluded](#searching-a-directory) |

## Globs

`assert_file_exists` and `assert_file_not_exists` accept a glob. The first path that the glob matches decides the outcome, so a failure is reported 1 time:

```bash
assert_file_exists "${dir}/*.txt"
assert_file_not_exists "${dir}/*.rtf"
```

A glob with a space anywhere in it doesn't work, and `assert_file_not_exists` can then pass although a file matches. The other file assertions don't accept a glob.

`assert_file_exists` also passes for a directory. For both assertions, a symlink exists only when its target exists.

## Missing files

The content assertions, such as `assert_file_contains` and `assert_dir_contains_string`, fail when the file or the directory doesn't exist. The negated ones fail too, so a typo in the path or a file that was never written doesn't pass as a file without the string:

```bash
assert_file_not_contains "${dir}/install.log" "error"
```

The file content assertions need a regular file or a symlink to one, so a directory or a glob fails them. When the file is allowed to be missing, check for it first:

```bash
if [ -f "${dir}/install.log" ]; then
  assert_file_not_contains "${dir}/install.log" "error"
fi
```

## File attributes

The executable, empty, size and owner assertions report the expected and the actual value. They fail for a missing file, in the negated form too:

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

`assert_symlink_target` and `assert_symlink_not_target` compare the target as it's written in the link, so a relative target and the absolute path of the same file are different. The target can be missing, but a path that isn't a symlink fails both assertions:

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

When 2 text files differ, `assert_files_equal` and `assert_files_equal_ignore_spaces` report the difference as a unified diff. The diff labels the first file `file` and the second file `other file`.

`assert_dirs_equal` compares symlinks by their target instead of following them. It fails when it can't read a directory, and when it meets an entry that is neither a regular file nor a symlink, such as a named pipe. Empty directories and permission modes aren't compared.

## Searching a directory

`assert_dir_contains_string` and `assert_dir_not_contains_string` read the string as a literal substring. `assert_dir_matches` and `assert_dir_not_matches` read it as an extended regular expression. All 4 ignore case and have `_case` twins, as described in [Match modes](match-modes.md).

The search covers the regular files in the directory and its subdirectories:

- The contents of each file are matched as 1 string, so the string or expression to look for can span lines, and `^` and `$` anchor to the whole file.
- A string or expression without a carriage return matches a CRLF file as it matches an LF one. See [Line endings](match-modes.md#line-endings).
- Binary files, which hold a NUL byte, are skipped.
- `.git`, `.idea`, `vendor` and `node_modules` are always excluded.

Exclusions apply to the directory you pass too, so a search of `vendor` itself finds nothing. A search of a symlink to a directory also finds nothing, so pass the path of its target. When a search finds nothing for either reason, the negated assertions pass.

A failed negated assertion lists the matching files in a `files` row of its report. Set `BATS_HELPERS_ASSERT_DIR_EXCLUDE` to an array of additional directory names to exclude:

```bash
declare -a BATS_HELPERS_ASSERT_DIR_EXCLUDE=("build" "dist")
assert_dir_contains_string "${dir}" "needle"
assert_dir_matches "${dir}" 'TODO|FIXME'
```
