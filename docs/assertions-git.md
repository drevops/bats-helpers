# Git assertions

Assertions for git repositories and the files they track.

Source: [`src/assert.git.bash`](../src/assert.git.bash)

| Function Name                 | Description                                      |
|-------------------------------|--------------------------------------------------|
| `assert_git_repo`             | Asserts that a directory is a git repository     |
| `assert_git_not_repo`         | Asserts that a directory is not a git repository |
| `assert_git_clean`            | Asserts that a git repository is clean           |
| `assert_git_not_clean`        | Asserts that a git repository is not clean       |
| `assert_git_file_tracked`     | Asserts that a file is tracked in git            |
| `assert_git_file_not_tracked` | Asserts that a file is not tracked in git        |

`assert_git_file_tracked` and `assert_git_file_not_tracked` report through the exit status alone and print no message.

These assertions run `git`, so they need it allowed when the [mock sandbox](mocking.md#sandbox-mode) is enabled.

## Repositories you don't trust

A repository's own configuration can name commands for git to run. The assertions turn off its hooks and its file system monitor. Its content filters still run, because a repository that uses them, such as one with Git LFS, would otherwise look changed. Don't run `assert_git_clean` or `assert_git_not_clean` on a repository whose `.git` directory came from someone you don't trust.
