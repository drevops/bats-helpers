# Skipping tests

Follow this page to skip a test when the machine doesn't have a command the test needs, or runs on the wrong platform.

Source: [`src/skip.bash`](../src/skip.bash)

| Function               | Description                                                     | Arguments      | Returns |
|------------------------|-----------------------------------------------------------------|----------------|---------|
| `skip_unless_command`  | Skips the test unless every listed command is available         | `commands...`  | None    |
| `skip_on_platform`     | Skips the test on any of the listed platforms                   | `platforms...` | None    |
| `skip_unless_platform` | Skips the test unless it runs on one of the listed platforms    | `platforms...` | None    |

| Variable                 | Description                                                                                    |
|--------------------------|------------------------------------------------------------------------------------------------|
| `BATS_HELPERS_SKIP_FAIL` | Set to `1` to fail the test instead of skipping it. An empty value or `0` keeps the skips       |

Call a helper at the start of a test, or in `setup` to cover every test in the file:

```bash
setup() {
  skip_unless_command docker jq
}

@test "Socket is private" {
  skip_on_platform windows

  ./start-server.sh
}
```

Call the helpers directly. Under `run` or inside `$(...)`, they end only the subshell and your test continues.

## Commands

The skip reason names every command that is missing:

```text
ok 1 Socket is private # skip Commands 'docker', 'jq' are not available.
```

A command is available when `PATH` has an executable file with its name. These don't count:

- Mocks from [`mock_command`](mocking.md) and [`mock_function`](mocking.md#mocking-functions).
- Shell functions and builtins.

In the [mock sandbox](mocking.md#sandbox-mode), the helper searches the `PATH` from before you turned the sandbox on. To run the command there, pass it to `mock_sandbox_allow`.

## Platforms

The platform names are `linux`, `macos` and `windows`. Windows means Git Bash, MSYS2 or Cygwin, and Windows Subsystem for Linux (WSL) is `linux`. Any other name fails the test, so a typo can't hide it.

The skip reason names the current platform:

```text
ok 1 Socket is private # skip Test does not run on platform 'windows'.
ok 2 Service starts # skip Test requires platform 'linux' or 'macos', but runs on 'windows'.
```

The helpers read the platform from Bash's `OSTYPE` variable, so a mocked `uname` has no effect.

## Fail instead of skipping

A skip can hide a test that should have run, for example after a CI image loses a tool. Set `BATS_HELPERS_SKIP_FAIL` in CI to fail those tests:

```bash
BATS_HELPERS_SKIP_FAIL=1 bats tests/
```

The failure names what was missing:

```text
-- Command is not available --
command : 'jq'
note    : BATS_HELPERS_SKIP_FAIL turns this skip into a failure
--
```

The variable covers platform skips too. If CI runs on several platforms, set it only for the platform that runs every test. It has no effect on tests that call `skip` from BATS.
