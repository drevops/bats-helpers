# Cleanup

Register cleanup next to the code that creates the thing to remove. The cleanup then runs after the test, whichever way the test ends:

```bash
@test "Build writes an artifact" {
  build_dir="${BATS_TEST_TMPDIR}/build"
  mkdir -p "${build_dir}"
  cleanup_register rm -rf "${build_dir}"

  run ./build.sh "${build_dir}"
  assert_success
  assert_file_exists "${build_dir}/artifact.tar"
}
```

Source: [`src/cleanup.bash`](../src/cleanup.bash)

| Function                | Description                                                           | Arguments              | Returns       |
|-------------------------|-----------------------------------------------------------------------|------------------------|---------------|
| `cleanup_register`      | Registers a command to run after the current test has finished         | `command`, `[args...]` | None          |
| `cleanup_run`           | Runs the registered commands in reverse order. Call from `teardown()` | None                   | None          |
| `cleanup_registry_path` | Resolves the file the registry is stored in                           | None                   | Registry path |

| Variable                   | Description                                                               |
|----------------------------|---------------------------------------------------------------------------|
| `BATS_HELPERS_CLEANUP_DIR` | Directory holding the cleanup registry. Defaults to `${BATS_TEST_TMPDIR}` |

## Composing with your teardown

`teardown` belongs to your test file, so call `cleanup_run` from it, the way you call `mock_setup` from `setup`:

```bash
setup() {
  mock_setup
}

teardown() {
  cleanup_run
}
```

The registered commands run only when `teardown` makes this call. Add it once to each test file, or to the helper that every test file loads.

## Order and statuses

The commands run in the reverse order of their registration, so a resource created inside another one is removed while the outer one still exists:

```bash
cleanup_register rm -rf "${repo_dir}"
cleanup_register git -C "${repo_dir}" worktree remove "${worktree_dir}"
```

BATS runs `teardown` after a test that passed and after one that failed, so the commands run in both cases:

- A cleanup that succeeds doesn't change the result of the test. A test that failed still reports its own failure.
- A cleanup that fails also fails a test that passed, and reports the command and its exit status.
- The remaining cleanups run after 1 fails. If the test failed too, both failures are reported.

## Registering a command

The arguments are stored when you register the command, so you can reassign a variable afterward:

```bash
dir="${BATS_TEST_TMPDIR}/first"
cleanup_register rm -rf "${dir}"

# The registered command still removes "first".
dir="${BATS_TEST_TMPDIR}/second"
```

For a pipeline, a redirection or several statements, register a function:

```bash
archive_logs() {
  tar -czf "${1}.tar.gz" "${1}"
}

cleanup_register archive_logs "${log_dir}"
```

## Cleanup sandbox

The registry is the file `${BATS_TEST_TMPDIR}/bats-helpers-cleanup`. BATS removes it with the rest of the test sandbox, and concurrent runs can't overwrite each other's registrations. Because the registry is a file, a command registered in a subshell still reaches `cleanup_run`. Subshells include `run`, command substitutions and pipelines.

Set `BATS_HELPERS_CLEANUP_DIR` to store the registry elsewhere. Keep the directory inside `${BATS_TEST_TMPDIR}`, because BATS doesn't remove other directories and concurrent runs share them:

```bash
export BATS_HELPERS_CLEANUP_DIR="${BATS_TEST_TMPDIR}/cleanup"
```

`cleanup_run` runs each registered line as shell code. `cleanup_register` signs the line with a key that only the test process and its subshells hold. A line that anything else wrote, such as a script that the test runs, doesn't run and fails the cleanup. Signing needs the `od` command, and the `sha256sum` or `shasum` command. Both `cleanup_register` and `cleanup_run` fail when the registry is a symlink or belongs to another user.

Use `cleanup_registry_path` to resolve where the registry is stored:

```bash
assert_file_not_exists "$(cleanup_registry_path)"
```

`cleanup_run` empties the registry before it runs the commands, so a second call runs only what was registered after that point.
