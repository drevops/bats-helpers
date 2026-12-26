# Releasing

Follow this guide to release a new version of this project. It's for maintainers with the Maintain or Admin role in the repository. To change the settings, you need the Admin role. It covers what a release publishes, the setup the release workflow needs and the steps to publish a version. To change the code, follow [`CONTRIBUTING.md`](CONTRIBUTING.md).

To change how this project releases, follow [Change the release process](#change-the-release-process).

## What a release publishes

A version tag is 3 numbers with an optional suffix, such as `1.2.3` or `1.2.3-rc.1`, with no `v`. A version tag starts the release workflow, `Release Node.js`. The workflow checks the tag before it builds anything. It stops when the tag doesn't match the version format or the version in `package.json`, or when the tagged commit isn't on `main`.

The `Draft release notes` workflow keeps a draft release. Its notes list every pull request merged into `main` since the last release, and every commit pushed there without a pull request.

In asset names, `TAG` is the version tag. A `.sha256` file holds the checksum of an asset, a `.sha256.asc` file holds the signature of that checksum file, and an `.intoto.jsonl` file holds its build attestation: a signed record of the workflow run that built it. A release of a private repository carries no `.intoto.jsonl` file, because GitHub offers attestations for private repositories only on GitHub Enterprise Cloud. [`SECURITY.md`](SECURITY.md) shows how to verify an asset with these files.

### Release approval

`Release Node.js` publishes from a job that uses the `release` environment. When the environment has a required reviewer, that job waits until the reviewer approves it, so a pushed tag publishes nothing by itself. Only jobs that use the environment can read its secrets. Set the environment up so that only version tags can deploy to it.

The approval covers only the release workflow. Anyone with write access to the repository can publish a GitHub release for an existing tag, so give write access only to people you trust to release.

To create or update the environment, download the Scaffold installer, then verify and run it in the project's root directory:

```bash
gh release download --repo AlexSkrypnyk/scaffold --pattern install.sh --dir .artifacts/tmp --clobber &&
  gh attestation verify .artifacts/tmp/install.sh --repo AlexSkrypnyk/scaffold &&
  bash .artifacts/tmp/install.sh github
```

The installer runs only when its attestation shows that a workflow in the Scaffold repository built it. The attestation check accepts any workflow of that repository. Sign in to [GitHub CLI](https://cli.github.com) with `gh auth login` first, and store a GitHub token for the installer in `SCAFFOLD_GITHUB_TOKEN`. The installer applies every section of [GitHub repository setup](https://getscaffold.dev/github), including the `tags` ruleset, which lets only the Maintain and Admin roles create, move or delete tags. When the environment has no reviewers, the command makes the token's user its reviewer. To pick the reviewers, add `--github-release-reviewers=LOGIN1,LOGIN2` to the command. With that option, the command runs without prompts and deletes the labels that aren't in its list. To keep them, add `--no-github-labels-prune` too.

Confirm that the output has a `Release environment: created`, `updated` or `unchanged` line before you store a secret in the environment. The installer keeps the deployment rules that the environment already has. Under **Settings > Environments > release**, make sure that a `*.*.*` tag rule exists, then delete every other rule. Finally, check that **Required reviewers** lists at least 1 maintainer.

With this policy, a job reads the environment's secrets only when it runs from a tag that matches `*.*.*`. Without it, a job of any branch can use the environment, and only a required reviewer stands between that job and the secrets.

### Release signing

The release workflow signs the package tarball's checksum, so anyone can confirm that a download comes from this project's maintainers. The workflow writes the tarball's SHA-256 checksum to a `.sha256` file, then signs that file with the project's GPG key as a `.sha256.asc` file. The public half of the key lives on [keys.openpgp.org](https://keys.openpgp.org) under the project's signing address, `alex+bats-helpers@drevops.com`. Verifiers fetch it from there:

```mermaid
sequenceDiagram
    participant M as Maintainer
    participant K as keys.openpgp.org
    participant W as Release workflow
    participant V as Verifier
    M->>M: Create a key for the signing address
    M->>K: Upload the public key
    K-->>M: Email a confirmation link to the address
    M->>K: Confirm the address
    M->>W: Store the private key and the address as secrets
    W->>W: Write the asset's .sha256 file
    W->>K: Fetch the key confirmed for the address
    W->>W: Stop unless it is the stored private key
    W->>W: Sign the .sha256 file as .sha256.asc
    W->>V: Publish the asset, .sha256 and .sha256.asc
    V->>K: Fetch the key confirmed for the address
    V->>V: Check the signature, then the checksum
```

keys.openpgp.org publishes an address on a key only after the address owner confirms it from that mailbox. A verifier who fetches the key by the address gets the key the maintainers confirmed. Someone who changes the repository's secrets can't replace that key without access to the mailbox.

The release workflow stops until signing is set up. keys.openpgp.org links each address to 1 key, so this project has a signing address of its own. Verifiers fetch the key by that address, as [`SECURITY.md`](SECURITY.md) shows.

To set up signing:

1. Create a signing key for the address. `gpg` asks for a passphrase and prints the key's fingerprint:

   ```bash
   gpg --quick-generate-key "bats-helpers releases <alex+bats-helpers@drevops.com>" ed25519 sign 2y
   ```

2. Upload the public key to keys.openpgp.org:

   ```bash
   gpg --export KEY_FINGERPRINT | curl -T - https://keys.openpgp.org
   ```

3. Open the link that the upload prints, and request verification of the address. Confirm it from the email that keys.openpgp.org sends.
4. Create the `release` environment, as [Release approval](#release-approval) describes.
5. Store the private key, the signing address and the passphrase. The last 2 commands prompt for their values. Enter `alex+bats-helpers@drevops.com` as `RELEASE_GPG_KEY_EMAIL`:

   ```bash
   gpg --armor --export-secret-keys KEY_FINGERPRINT | gh secret set GPG_PRIVATE_KEY --env release --repo drevops/bats-helpers
   gh secret set RELEASE_GPG_KEY_EMAIL --env release --repo drevops/bats-helpers
   gh secret set GPG_PASSPHRASE --env release --repo drevops/bats-helpers
   ```

Replace `KEY_FINGERPRINT` with the fingerprint from step 1. Export only that key into `GPG_PRIVATE_KEY`, because the workflow stops on a secret that holds more than 1 key.

The key expires after 2 years. Before then, extend it with `gpg --quick-set-expire KEY_FINGERPRINT 2y`, upload it again as in step 2 and store it again as in step 5.

### npm package

`Release Node.js` publishes the package to npm and attaches the package tarball, `drevops-bats-helpers-TAG.tgz`, to the release. Its checksum, signature and attestation go in `bats-helpers-nodejs-TAG.sha256`, `bats-helpers-nodejs-TAG.sha256.asc` and `bats-helpers-nodejs-TAG.intoto.jsonl`. Then the workflow publishes the release.

The workflow publishes through npm [trusted publishing](https://docs.npmjs.com/trusted-publishers), so you store no npm token in the repository. npm accepts the workflow only after the package exists on npm and names `release-nodejs.yml` as its trusted publisher. To release on GitHub only, set `"private": true` in `package.json` and skip this setup. The workflow then skips npm and still publishes the GitHub release.

`@drevops/bats-helpers` is already on npm. To set up trusted publishing before the first release from the workflow:

1. Check that `repository` in `package.json` points to this GitHub repository. npm compares it with the repository that runs the workflow.
2. On [npmjs.com](https://www.npmjs.com/), open the package's **Settings** and add a trusted publisher for **GitHub Actions**. Enter the repository's owner and name, `release-nodejs.yml` as the workflow filename and `release` as the environment name. npm then accepts only a job that runs in the protected `release` environment.
3. Under **Allowed actions**, allow direct publishing with `npm publish`. The workflow runs `npm publish`, and a new trusted publisher allows only `npm stage publish` by default.
4. Delete any `NPM_TOKEN` secret under **Settings > Secrets and variables > Actions**. The workflow reads no npm token.
5. On npmjs.com, revoke every access token that can publish the package. Then set **Publishing access** in the package's **Settings** to the option that disallows tokens. Deleting the secret in step 4 doesn't revoke the token.

## Release a version

A release of this project starts on your machine, with `npm version`. Follow 2 rules for every release:

- Release only by pushing the tag. `Release Node.js` stops on a published release, so clicking **Publish release** on the draft leaves the release without its assets.
- Push 1 version tag at a time. `Release Node.js` publishes 1 tag at a time, and each newly waiting run cancels the run that waited before it.

Before the first release, set up [release signing](#release-signing) and [trusted publishing](#npm-package). To release a version:

1. On an up-to-date `main` with no uncommitted changes, set the version:

   ```bash
   npm version 1.2.3
   ```

   `npm version` sets the version in `package.json`, commits the change and tags the commit `1.2.3`. The project's `.npmrc` sets the commit message to `Released 1.2.3.` and drops the `v` from the tag.

2. Push the commit and the tag:

   ```bash
   git push origin main --follow-tags
   ```

3. On the **Actions** tab, wait until every `Draft release notes` run finishes. Each run writes the notes again, so an edit made before then is lost.
4. On the repository's **Releases** page, read the notes of the draft release and edit them if needed. Edit only the notes, because `Release Node.js` removes files attached to the draft.
5. On the **Actions** tab, open the `Release Node.js` run for the tag. When it shows **Review deployments**, click it, select `release` and click **Approve and deploy**.
6. Confirm that the run passes, that npm has the version and that the release has the tarball and its 3 files, as listed in [npm package](#npm-package). Re-run a canceled or failed run from the **Actions** tab.

To release a pre-release, set a version with a suffix, such as `npm version 1.2.3-rc.1`. `Release Node.js` publishes it under the `next` npm dist-tag and marks its GitHub release as a pre-release.

Release only versions higher than every published one. Every release holds the code of `main`, so `2.4.2` after `3.0.0` would give users of `2.4` the changes of `3.0.0`. If a lower version without a suffix is released by mistake, `Release Node.js` publishes it under the `maintenance` dist-tag, and the higher version stays `latest` on npm.

## Change the release process

The maintainers decide how this project releases. To change where a release starts or where its assets get built, change the release workflows in `.github/workflows`.

When the process changes, update this guide in the same pull request as the workflow change. Keep these parts of the guide current:

- Where a release starts, and the commands or buttons that start it
- What the release workflow publishes, and where
- The secrets and settings each workflow needs
- The checks that confirm a release worked

The [Scaffold release documentation](https://getscaffold.dev/ci/release) explains each release workflow in depth.
