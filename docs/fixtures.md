# Fixtures

Building, dumping and asserting the file trees and git repositories a test runs against.

Source: [`src/fixture.bash`](../src/fixture.bash)

| Function Name             | Description                                                                |
|---------------------------|----------------------------------------------------------------------------|
| `fixture_prepare_dir`     | Creates an empty directory for a fixture, removing any existing content    |
| `fixture_export_codebase` | Exports the codebase at the latest commit to a destination directory       |
| `fixture_create_dir`      | Creates a file tree from an archive read from STDIN                        |
| `fixture_dump_dir`        | Prints a directory as an archive                                           |
| `fixture_assert_dir`      | Asserts that a directory holds the file tree of an archive read from STDIN |
| `fixture_create_repo`     | Creates a git repository with `main` as the initial branch                 |
| `fixture_create_commit`   | Writes files into a git repository, commits every change and prints the SHA |

| Variable                                       | Read by                   | Description                                                               |
|------------------------------------------------|---------------------------|---------------------------------------------------------------------------|
| `BATS_HELPERS_FIXTURE_EXPORT_CODEBASE_ENABLED` | `fixture_export_codebase` | Set to `1` to enable the export; anything else makes the function a no-op |

`fixture_export_codebase` takes a destination directory and, optionally, the repository to export. The default is the current directory. An export can be slow, so the function does nothing until you turn it on for the suite:

```bash
export BATS_HELPERS_FIXTURE_EXPORT_CODEBASE_ENABLED=1
```

The destination has to exist. The export needs `git` and `tar`, so allow both when the [mock sandbox](mocking.md#sandbox-mode) is enabled.

The export runs the content filters of the repository, which are commands that its git configuration names. Use it only on a repository you trust.

## Fixture trees

`fixture_create_dir` builds a file tree from a plain-text archive on STDIN, so the test shows the whole fixture. Quote the here-document delimiter to keep the content exactly as written:

```bash
fixture_create_dir "${dir}" <<'FIXTURE'
-- README.md --
# Project

-- src/app.sh --
#!/usr/bin/env bash
echo "value is ${UNEXPANDED}"

-- config/.env --
FOO=bar
FIXTURE
```

Each file starts with a marker line: `--`, a space, the path, a space and `--`. Extra spaces around the path are ignored, so you can align the markers. Every line up to the next marker is the content of the file. Parent directories are created for you.

Text before the first marker is a comment:

```bash
fixture_create_dir "${dir}" <<'FIXTURE'
The tree the installer expects to find before it runs.

-- config/.env --
FOO=bar
FIXTURE
```

`fixture_create_dir` creates the directory if needed and writes only the files the archive names. To start from an empty directory, call `fixture_prepare_dir` first. Always pass it a directory, because without an argument it empties the current one:

```bash
fixture_prepare_dir "${dir}"
fixture_create_dir "${dir}" <<'FIXTURE'
-- README.md --
# Project
FIXTURE
```

To write a content line that looks like a marker, start it with a backslash: `\-- README.md --` becomes `-- README.md --`, and `\\-- README.md --` becomes `\-- README.md --`. Any other backslash is kept.

A path in an archive is relative and names a file. These are rejected with a message that names the path: an absolute path, a `..`, `.` or empty component, a trailing slash, an empty name and a path declared twice. `fixture_create_dir` also refuses to write through a symlink inside the directory, so the files always stay inside the directory.

`fixture_dump_dir` prints an existing directory in the same format, ordered by path. Use it to see what the code under test produced, or to create the expected archive for a test:

```bash
run fixture_dump_dir "${dir}"
assert_success
```

`fixture_assert_dir` compares a directory against an inline expected tree:

```bash
fixture_assert_dir "${dir}" <<'FIXTURE'
-- README.md --
# Project
-- src/app.sh --
#!/usr/bin/env bash
FIXTURE
```

A mismatch lists every file that is missing, unexpected or different, with a unified diff of each different file:

```text
-- Directory does not match the expected fixture --
directory (1 line):
${BATS_TEST_TMPDIR}/build
summary (3 lines):
differs: src/app.sh
missing: src/missing.sh
unexpected: src/extra.sh
difference (5 lines):
--- expected src/app.sh
+++ actual src/app.sh
@@ -1 +1 @@
-#!/usr/bin/env bash
+#!/bin/sh
--
```

The format has these limits:

- **Text files only.** `fixture_dump_dir` fails on a file that holds a NUL byte.
- **No file modes.** Check them with `assert_file_mode`.
- **No symlinks.** Create them with `ln -s`. `fixture_dump_dir` leaves them out. `fixture_assert_dir` reports a symlink only when the archive names a file at that path.
- **No empty directories.** `fixture_dump_dir` leaves them out and `fixture_assert_dir` ignores them.
- **A trailing newline in every file.** `fixture_dump_dir` adds a missing one. `fixture_assert_dir` compares bytes, so a file without one is different.

## Git repositories

`fixture_create_repo` creates a repository and `fixture_create_commit` adds a commit to it and prints its SHA:

```bash
repo="${BATS_TEST_TMPDIR}/repo"

fixture_create_repo "${repo}"
first="$(fixture_create_commit "${repo}" 'README.md=# Project' 'src/app.sh=echo "one"')"
second="$(fixture_create_commit "${repo}" 'src/app.sh=echo "two"')"

run git -C "${repo}" diff --name-only "${first}" "${second}"
assert_success
assert_output "src/app.sh"
```

The repository starts on `main`, with commit and tag signing turned off. Its commits are by `Test <test@example.com>`. These settings are local to the repository, so `git -C "${repo}" config user.name 'Alice'` changes the author of later commits.

Each file is a `path=content` argument, split at the first `=`. The content gets a trailing newline unless it is empty, in which case the file is empty too. For anything longer, pass `-` and feed the [archive](#fixture-trees) that `fixture_create_dir` reads:

```bash
fixture_create_commit "${repo}" - <<'FIXTURE'
-- README.md --
# Project

-- src/app.sh --
#!/usr/bin/env bash
echo "one"
FIXTURE
```

Paths follow the same rules in both forms. The archive is only read when `-` asks for it: a here-document without the `-` is ignored.

Every commit takes in the whole working tree, apart from what the repository's own `.gitignore` excludes. So a call without files commits what the test has changed itself, such as a removed file, and makes an empty commit when nothing has changed:

```bash
rm "${repo}/README.md"
fixture_create_commit "${repo}"
```

A SHA depends on the commit time. Set `GIT_AUTHOR_DATE` and `GIT_COMMITTER_DATE` to get the same one on every run.

To commit in a clone, run `fixture_create_repo` on it first. It keeps the history and the current branch, and gives the clone the test identity:

```bash
git clone --quiet "${remote}" "${clone}"
fixture_create_repo "${clone}"
fixture_create_commit "${clone}" 'CHANGELOG.md=# Changes'
git -C "${clone}" push --quiet
```

### Isolating git from the machine

`fixture_create_repo` and `fixture_create_commit` ignore the git configuration of the machine they run on, along with `GIT_DIR` and similar variables that a git hook exports. The `git` that your test or the code under test runs still reads the global configuration. A developer's hooks, default branch or URL rewrites can then fail a test on 1 machine only. Call [`env_isolate`](environment.md#git) in `setup` to turn that configuration off for the whole file.

Both functions refuse a directory whose `.git` is a symlink or belongs to a linked worktree, because the repository is somewhere else. They also refuse one that keeps its references in another directory or has a symlink in `.git` outside `hooks`. `fixture_create_commit` doesn't run the hooks, content filters or signing program that the repository configures, and doesn't download missing objects of a partial clone. Content filters are off only with git `2.31` or newer. All of these still run for the `git` commands of your test.

Both functions run `git`, so they need it allowed when the [mock sandbox](mocking.md#sandbox-mode) is enabled.
