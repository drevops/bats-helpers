# Security policy

This page is for anyone who finds a security issue in `@drevops/bats-helpers` or wants to check that a release came from this project.

## Supported versions

Security fixes are released for the latest published version of `@drevops/bats-helpers`. Older versions aren't patched. Before you report an issue, confirm that it affects the latest release or `main`.

## Report a vulnerability

Report a vulnerability privately, so it stays hidden until a fix is out. Use either channel:

- Open a [private security advisory](https://github.com/drevops/bats-helpers/security/advisories/new). The same form opens from **Report a vulnerability** on the repository's **Security** tab.
- Email security@drevops.com if you can't use GitHub.

Keep the details out of public issues, pull requests and discussions.

Include the following in your report:

- The affected version, or the commit on `main`
- The platform and the BATS version
- What an attacker can do with the issue
- The steps to reproduce it, with a proof of concept when you have one
- Any fix or workaround you know of

## What happens after you report

You can expect an acknowledgement within 7 days, and an assessment of the report after it has been reproduced. When we confirm the issue, we agree a disclosure date with you and prepare the fix in a private fork.

We disclose the issue in a GitHub security advisory, published with the release that fixes it. The advisory credits you unless you ask to stay anonymous. It carries a CVE identifier when the issue needs one.

## How releases are signed

Each release carries the npm package tarball and 3 files that prove where it came from:

- A `.sha256` file holds the SHA-256 checksum of the tarball.
- A `.sha256.asc` file holds a GPG signature of that checksum file.
- An `.intoto.jsonl` file holds the build attestation, a signed record of the workflow run that built the tarball.

The release workflow signs with the maintainers' key. The public half of that key is on [keys.openpgp.org](https://keys.openpgp.org), under the project's signing address `alex+bats-helpers@drevops.com`:

```mermaid
sequenceDiagram
    participant M as Maintainers
    participant K as keys.openpgp.org
    participant W as Release workflow
    participant V as You
    M->>K: Upload the public key and confirm the signing address
    W->>K: Fetch the key confirmed for the signing address
    W->>W: Stop unless it is the signing key
    W->>V: Publish the tarball, .sha256 and .sha256.asc
    V->>K: Fetch the key confirmed for the signing address
    V->>V: Check the signature, then the checksum
```

keys.openpgp.org publishes an address on a key only after the address owner confirms it from that mailbox. When you fetch the key by the address, you get the key the maintainers confirmed. A signature that checks against that key shows that the maintainers' release workflow signed the checksums. A matching checksum shows that the tarball is the one it signed.

## Verify a release

To verify a package tarball downloaded from a release:

1. From the release page, download `drevops-bats-helpers-TAG.tgz` and `bats-helpers-nodejs-TAG.sha256`.
2. Check the checksum:

   ```bash
   sha256sum --check bats-helpers-nodejs-TAG.sha256
   ```

   On macOS, run `shasum -a 256 --check bats-helpers-nodejs-TAG.sha256` instead.

3. Download `bats-helpers-nodejs-TAG.sha256.asc`. Check the signature against the key that keys.openpgp.org has confirmed for the signing address:

   ```bash
   curl -fsSL https://keys.openpgp.org/vks/v1/by-email/alex%2Bbats-helpers%40drevops.com | gpg --dearmor > release-key.gpg
   gpgv --keyring ./release-key.gpg bats-helpers-nodejs-TAG.sha256.asc bats-helpers-nodejs-TAG.sha256
   ```

   `gpgv` trusts only the key in `release-key.gpg`, so a signature by any other key fails.

4. Check the build attestation with [GitHub CLI](https://cli.github.com/). It passes only for a file that the release workflow built from the release's tag:

   ```bash
   gh attestation verify drevops-bats-helpers-TAG.tgz --repo drevops/bats-helpers --cert-identity-regex '^https://github\.com/(?i:drevops/bats-helpers)/\.github/workflows/release-nodejs\.yml@refs/tags/\QTAG\E$'
   ```

   To check it offline, download `bats-helpers-nodejs-TAG.intoto.jsonl` from the release and save the trust roots with `gh attestation trusted-root > trusted_root.jsonl` while still online. Then add `--bundle bats-helpers-nodejs-TAG.intoto.jsonl --custom-trusted-root trusted_root.jsonl` to the command.

Replace `TAG` with the release's tag. The attestation names the repository with its exact case, so `(?i:...)` matches the repository in any case. `\Q...\E` matches the tag literally.

## Verify the npm package

The release workflow publishes the same tarball to npm and to the release. To check the one on npm, download it:

```bash
npm pack @drevops/bats-helpers@TAG
```

Then check the build attestation of `drevops-bats-helpers-TAG.tgz`, as step 4 of [Verify a release](#verify-a-release) shows.

`npm audit signatures`, run in a project that depends on the package, shows that npm signed the package you installed. It doesn't show which workflow or tag built it.
