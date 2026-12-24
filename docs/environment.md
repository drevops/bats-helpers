# Environment

Follow this page to stop a developer's locale, timezone, git config or shell settings from changing the result of your tests.

Source: [`src/env.bash`](../src/env.bash)

| Function      | Description                                                              | Arguments    | Returns |
|---------------|--------------------------------------------------------------------------|--------------|---------|
| `env_isolate` | Replaces the inherited environment with one that is the same everywhere | `[names...]` | None    |

Call `env_isolate` first in `setup`:

```bash
setup() {
  env_isolate
  mock_setup
}
```

`env_isolate` changes the shell that calls it. Call it directly, because `run env_isolate` isolates nothing. It needs `BATS_TEST_TMPDIR`, so it fails in `setup_file` and `setup_suite`.

## Variables it sets

| Variable                                                  | Value                                                    |
|-----------------------------------------------------------|----------------------------------------------------------|
| `HOME`                                                    | `${BATS_TEST_TMPDIR}/bats-helpers-env/home`              |
| `TMPDIR`                                                  | `${BATS_TEST_TMPDIR}/bats-helpers-env/tmp`               |
| `XDG_RUNTIME_DIR`                                         | `${BATS_TEST_TMPDIR}/bats-helpers-env/runtime`           |
| `XDG_CONFIG_HOME`                                         | `.config` in the new home directory                      |
| `XDG_CACHE_HOME`                                          | `.cache` in the new home directory                       |
| `XDG_DATA_HOME`                                           | `.local/share` in the new home directory                 |
| `XDG_STATE_HOME`                                          | `.local/state` in the new home directory                 |
| `LANG`, `LC_ALL`                                          | `C`                                                      |
| `TZ`                                                      | `UTC`                                                    |
| `TERM`                                                    | `dumb`                                                   |
| `PAGER`                                                   | `cat`                                                    |
| `EDITOR`, `VISUAL`                                        | `true`, which exits at once and leaves the file as it is |
| `GIT_CONFIG_NOSYSTEM`, `GIT_ATTR_NOSYSTEM`                | `1`                                                      |
| `GIT_CONFIG_COUNT`, `GIT_CONFIG_KEY_0`, `GIT_CONFIG_VALUE_0` | The git setting `user.useConfigOnly=true`             |

Every test gets its own directories, readable by the current user only. BATS removes them with the rest of `BATS_TEST_TMPDIR`. A second call in the same test empties them.

On Windows, `env_isolate` also points `USERPROFILE`, `APPDATA`, `LOCALAPPDATA`, `TEMP` and `TMP` at these directories.

## Variables it removes

`env_isolate` unsets every other exported variable, such as `CDPATH`, `GREP_OPTIONS` and `CI`. It also unsets exported functions, because they replace the command of the same name.

These stay:

- `PATH` and `PWD`. Use the [mock sandbox](mocking.md#sandbox-mode) to control which commands run.
- Variables that start with `BATS_`, which include the settings of this library.
- Functions replaced with [`mock_function`](mocking.md#mocking-functions).
- `NO_COLOR` and `SCRIPT_FILE`. The library reads them in the test shell, but the programs your test runs don't receive them.
- The variables that Windows programs need to start, such as `SYSTEMROOT`.
- The variables that `kcov` uses to measure coverage.

## Keep a variable

Pass the names of the variables your tests need. A kept variable stays exactly as it was, even when it's 1 that `env_isolate` sets:

```bash
setup() {
  env_isolate DOCKER_HOST TZ
}
```

Pass the name of an exported function to keep that function.

To give a variable a value of your own, export it after the call:

```bash
setup() {
  env_isolate
  export LC_ALL=C.UTF-8
}
```

## Git

Git ignores the global and system configuration of the machine. `git config --global` writes to the new home directory, so your test can set what it needs.

Git normally guesses a missing identity from the user and host names, which works on some machines only. After `env_isolate`, a commit without an identity fails on git `2.31` or newer. Older versions still guess. Set one before the code under test commits:

```bash
git config --global user.name 'Test'
git config --global user.email 'test@example.com'
```

A repository from [`fixture_create_repo`](fixtures.md#git-repositories) already has an identity.
