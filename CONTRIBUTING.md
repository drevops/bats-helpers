# Contributing

Thank you for considering a contribution to BATS helpers. Follow this guide to install the dependencies and run the same linters and tests that CI runs on your pull request, from the repository root. To release a version, follow [`RELEASING.md`](RELEASING.md).

## Reporting an issue

Search the [existing issues](https://github.com/drevops/bats-helpers/issues) before opening a new one. A report is most useful when it names the BATS version and the operating system, and includes a minimal test that reproduces the behavior.

## Shell

The linters need [ShellCheck](https://www.shellcheck.net/) and [shfmt](https://github.com/mvdan/sh) 3.11.0 or later on your `PATH`, and the tests need [jq](https://jqlang.org/) and [Python 3](https://www.python.org/). Install the BATS test dependencies, then run the linters and the tests:

```bash
npm ci --prefix tests
npm run lint
./tests/node_modules/.bin/bats tests
```

To apply the formatting that shfmt reports, run `npm run lint-fix`. It doesn't fix ShellCheck findings.

### Running the tests

To run a single file or change the output, pass the file or a flag to `bats`:

```bash
./tests/node_modules/.bin/bats tests/assert.base.bats
./tests/node_modules/.bin/bats --verbose-run tests
./tests/node_modules/.bin/bats --timing tests
```

`--verbose-run` prints each test's `BATS_TEST_TMPDIR`, which is where the fixtures for that test are built.

On Windows, run the suite from Git Bash. The symlink tests need Developer Mode or an elevated shell, because Windows creates a native symlink only with that privilege.

Coverage is measured with [kcov](https://github.com/SimonKagstrom/kcov) in CI and uploaded to [Codecov](https://codecov.io/gh/drevops/bats-helpers). CI runs the suite on Ubuntu, macOS and Windows, against both the current and the lowest supported `bats-core`. It also runs the suite on Alpine against the current one. On Alpine, `stat`, `grep` and `diff` come from BusyBox.

The current `bats-core` is pinned in `tests/package.json` and the lowest supported one in `tests/lowest/package.json`. Renovate skips the `tests` directory, so update both pins by hand when the `bats` range in the root `package.json` changes, then regenerate their lockfiles:

```bash
npm install --package-lock-only --ignore-scripts --prefix tests
npm install --package-lock-only --ignore-scripts --prefix tests/lowest
```

## Coding standards

[`AGENTS.md`](AGENTS.md) holds the conventions this library is written to: how helpers are named, how failure messages are worded and how file headers and function docblocks are laid out. Read it before adding a helper.

2 rules are easy to miss:

- A helper is named `<subject>_<verb>` after the module that owns it, because Bash has no namespaces and the prefix is the namespace. The `assert_*` family is the exception and keeps the verb first.
- Every assertion is tested for both its positive and its negative behavior, in 1 `@test` per assertion.

## Submit a change

Follow these rules for every pull request:

- Work on a fork, or on a branch of this repository if you have write access.
- Open the pull request against `main`.
- Add tests with every feature and every bug fix. A test for a bug fix fails without the fix.
- Make every check on the pull request pass. The `main` branch ruleset blocks the merge until they do.

The checks come from these sources:

- The `Test shell` workflow
- The `Audit` workflow, which scans the GitHub workflows with CodeQL
- Codecov, which compares the test coverage with `main`

To report a security issue, follow [`SECURITY.md`](SECURITY.md) instead of opening a pull request.

## Maintain the project

Only the project's maintainers need the steps in this section.

### Update from the template

To pull the latest infrastructure from the Scaffold template into this project, follow [Updating from the Template](AGENTS.md#updating-from-the-template) in `AGENTS.md`.

### Configure the GitHub repository

The Scaffold installer applies the repository settings, labels, security settings and rulesets to this project's GitHub repository. Download the installer, then verify and run it in the project's root directory:

```bash
gh release download --repo AlexSkrypnyk/scaffold --pattern install.sh --dir .artifacts/tmp --clobber &&
  gh attestation verify .artifacts/tmp/install.sh --repo AlexSkrypnyk/scaffold &&
  bash .artifacts/tmp/install.sh github
```

The installer runs only when its attestation shows that a workflow in the Scaffold repository built it. The attestation check accepts any workflow of that repository. Sign in to [GitHub CLI](https://cli.github.com) with `gh auth login` first, and store a GitHub token for the installer in `SCAFFOLD_GITHUB_TOKEN`. The [GitHub repository setup](https://getscaffold.dev/github) page lists the permissions the token needs.

After the repository is configured, follow [Harden your project](https://getscaffold.dev/harden) for the security steps that only the project's owner can take, such as earning the OpenSSF Best Practices badge.

### Run Renovate from this repository

The `Update dependencies` workflow runs Renovate on demand. It reads a GitHub token from a protected environment. To set the environment up:

1. Under **Settings > Environments**, create an environment named `renovate`.
2. Under **Deployment branches and tags**, choose **Selected branches and tags** and add the `main` branch. GitHub then gives the token only to workflows on `main`.
3. Add the token to the environment as a secret named `RENOVATE_TOKEN`.
