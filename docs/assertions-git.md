# Git assertions

Assertions for git repositories and the files they track.

Source: [`src/assert.git.bash`](../src/assert.git.bash)

| Function Name                 | Description                                     | Arguments       |
|-------------------------------|-------------------------------------------------|-----------------|
| `assert_git_repo`             | Asserts that a directory is a git repository    | `[dir]`         |
| `assert_git_not_repo`         | Asserts that a directory isn't a git repository | `[dir]`         |
| `assert_git_clean`            | Asserts that a git repository is clean          | `[dir]`         |
| `assert_git_not_clean`        | Asserts that a git repository isn't clean       | `[dir]`         |
| `assert_git_file_tracked`     | Asserts that a file is tracked in git           | `file`, `[dir]` |
| `assert_git_file_not_tracked` | Asserts that a file isn't tracked in git        | `file`, `[dir]` |

`dir` is the root of the repository, the directory that holds `.git`. It defaults to the current directory. A subdirectory of a repository and a linked worktree don't count as a repository. An untracked file makes a repository not clean, unless git ignores the file.

From outside the repository, `file` is relative to `dir`. From inside it, `file` is relative to the current directory.

These assertions run `git`, so they need it allowed when the [mock sandbox](mocking.md#sandbox-mode) is enabled.

## Repositories you don't trust

A repository's own configuration can name commands for git to run. The assertions turn off its hooks, its file system monitor and the download of missing objects in a partial clone. Its content filters still run, because a repository that uses them, such as one with Git LFS, would otherwise look changed. Don't run `assert_git_clean` or `assert_git_not_clean` on a repository whose `.git` directory came from someone you don't trust.
