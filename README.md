# dns-quorum-filter-packages

Signed apt and dnf repositories for the server edition of
[DNS Quorum Filter](https://github.com/user137/dns-quorum-filter) (`dnsqb-service`), served by GitHub Pages at
<https://user137.github.io/dns-quorum-filter-packages/> (live from the first release with Linux packages).
Install commands are on that page and in the main repository's
[`packaging/linux/README.md`](https://github.com/user137/dns-quorum-filter/blob/main/packaging/linux/README.md).

## Signing key

`key.asc` — RSA 4096, no expiry, fingerprint `C1B7 FBD2 2619 C93D 3A29 2ACB C4BA 2F6A 6C61 EC92`.
Passphrase-protected backups of the secret key are kept by the maintainer (not on a public service); this
repository's `publish` environment holds a copy with its own passphrase and signs only after the maintainer approves
the run. A rotated or revoked key does not reach installed
machines by itself: an admin re-downloads `key.asc` (see the main repository's notes when that happens).

## What a publish run does (`publish.yml`)

1. Takes the newest three published releases of the main repository that carry Linux packages, up to the given tag
   (pre-releases never). Each `.deb`/`.rpm` must match the release's `SHA256SUMS` and carry a build provenance
   attestation from the main repository's `release.yml` for that tag (`gh attestation verify`); otherwise nothing is
   signed.
2. Signs each release's `.rpm` files once and keeps them as a release of this repository (so a version never changes
   bytes); the `.deb` files are served unchanged — apt checks the signed `InRelease`, which carries their hashes.
3. Builds the site (`scripts/build-site.sh`), installs from it with the README's commands in clean Debian 12/13,
   Ubuntu 24.04/26.04, Fedora 45 and Rocky Linux 8/9/10 containers (amd64; Ubuntu 26.04 and Fedora 45 on arm64),
   upgrades and downgrades between the kept versions, and checks that tampered metadata is refused.
4. With `deploy`, publishes the site to Pages and installs from the live site.

`run_id` mode runs steps 1 and 3 on one `release.yml` run's artifact with a throwaway key; it never deploys.
`selftest.yml` runs the whole pipeline on every push with stand-in packages and a throwaway key.

## A signed release that has to be redone

Signed `.rpm` files are kept as a release of this repository and reused by every later run, so their bytes never
change. If one turns out to be wrong (the client tests fail on it, or a file is missing), delete that release and its
tag (`gh release delete <tag> --cleanup-tag`) and run `publish.yml` again: it signs that version anew.

## Older versions

`sudo apt-get install --allow-downgrades dnsqb-service=<version>` or `sudo dnf downgrade dnsqb-service-<version>`;
the repository keeps the three newest releases.

## Known limits

- The `Release` file has no `Valid-Until`: an old, validly signed `Release` replayed by a man in the middle is not
  detected (HTTPS to GitHub Pages is what prevents it).
- Right after a deploy, the Pages CDN may briefly serve old and new files together (`Hash Sum mismatch`); retry.
