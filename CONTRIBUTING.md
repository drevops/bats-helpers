# Contributing

Thank you for considering a contribution to BATS helpers.

## Reporting an issue

Search the [existing issues](https://github.com/drevops/bats-helpers/issues) before opening a new one. A report is most useful when it names the BATS version and the operating system, and includes a minimal test that reproduces the behaviour.

## Local setup

Requires [Node.js](https://nodejs.org). `bats-core` is installed alongside the other dependencies:

```shell
npm install
```

Linting additionally requires [shellcheck](https://www.shellcheck.net) and [shfmt](https://github.com/mvdan/sh).

## Running the tests

```shell
npm run test
```

Pass any other flag, or a single file, to `bats` directly:

```shell
./node_modules/.bin/bats tests/assert.base.bats
./node_modules/.bin/bats --verbose-run tests/
./node_modules/.bin/bats --timing tests/
```

`--verbose-run` prints each test's `BATS_TEST_TMPDIR`, which is where the fixtures for that test are built.

On Windows, run the suite from Git Bash. The symlink tests need Developer Mode or an elevated shell, because Windows creates a native symlink only with that privilege.

Coverage is measured with [kcov](https://github.com/SimonKagstrom/kcov) in CI and uploaded to [Codecov](https://codecov.io/gh/drevops/bats-helpers). CI runs the suite on Ubuntu, macOS and Windows, against both the current and the lowest supported `bats-core`. It also runs it on Alpine against the current one, where `stat`, `grep` and `diff` are BusyBox rather than GNU or BSD tools.

The lowest supported `bats-core` is pinned in `tests/lowest/package.json`. Renovate skips the `tests` directory, so when the `bats` range in `package.json` changes, update that pin by hand and regenerate its lockfile:

```shell
npm install --package-lock-only --ignore-scripts --prefix tests/lowest
```

## Linting

```shell
npm run lint
```

`npm run lint-fix` applies the `shfmt` formatting in place. It does not fix `shellcheck` findings.

## Coding standards

[`CLAUDE.md`](CLAUDE.md) holds the conventions this library is written to: how helpers are named, how failure messages are worded, and how file headers and function docblocks are laid out. Read it before adding a helper.

Two rules that are easy to miss:

- A helper is named `<subject>_<verb>` after the module that owns it, because Bash has no namespaces and the prefix is the namespace. The `assert_*` family is the exception and keeps the verb first.
- Every assertion is tested for both its positive and its negative behaviour, in one `@test` per assertion.

## Submit a change

Changes reach `main` through pull requests. To submit one:

1. Fork the repository, or create a branch in it if you have write access.
2. Add a test with every new feature and every bug fix. A bug fix's test fails without the fix.
3. Run the linter and the tests:

   ```shell
   npm run lint
   npm run test
   ```

4. Open a pull request against `main`.

A pull request merges after every required check passes. The `main` ruleset requires these checks by name:

- `Deps normal, <os>` and `Deps lowest, <os>` from the `Test shell` workflow, where `<os>` is `ubuntu-latest`, `ubuntu-22.04`, `ubuntu-24.04`, `macos-15`, `macos-26` or `windows-latest`
- `Deps normal, alpine` from the `Test shell` workflow
- `Audit` and `Security` from the `Audit` workflow
- `CodeQL`, which also blocks a merge that adds a high or critical security alert, or an error-level alert

## Releasing

A release starts with `npm version` and a tag push, and the `Release Node.js` workflow publishes to npm and to GitHub. [`RELEASING.md`](RELEASING.md) covers the steps and the configuration the workflow needs.
