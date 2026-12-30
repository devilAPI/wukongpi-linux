# GitHub Actions

Three workflows live in `.github/workflows/`.

## `build.yml` — continuous build

* Trigger: push to `main`, pull requests, manual `workflow_dispatch`
  (optional `kernel_version` input, default `v6.18.71`).
* Installs the armhf cross toolchain on `ubuntu-24.04`.
* Uses `ccache` (keyed per kernel version) so incremental builds are fast.
* Runs `build.sh` → `package.sh`.
* Uploads `wukongpi-6.18-kernel.tar.gz` + `.sha256` as a build artifact
  (30 days).

## `release.yml` — publish a release

* Trigger: pushing a tag `v*`, or manual `workflow_dispatch` with
  `kernel_version` and an optional `release_tag`.
* Same build as above, then:
  * best-effort `make bindeb-pkg` to produce `linux-image-*.deb` and
    `linux-headers-*.deb`;
  * generates release notes;
  * publishes a GitHub Release with the tarball, its checksum and any debs.
* Requires the default `GITHUB_TOKEN` with `contents: write` (already declared
  in the workflow).

### Cutting a release

```sh
git tag v6.18.71
git push origin v6.18.71
```

The workflow builds and publishes `Linux 6.18.71 for Wukong Pi`.

## `lts-update.yml` — keep the LTS pin current

* Triggers: daily `schedule` (`23 4 * * *`) plus `workflow_dispatch`.
* Reads the pinned version from `KV ?= v<version>` in the `Makefile`, fetches
  `https://www.kernel.org/releases.json`, and looks for `moniker: longterm`
  entries inside the same series (`6.18.x`).
* Newer point release → runs `scripts/bump-kernel.sh <version>` and opens a pull
  request (`kernel: bump 6.18.71 -> 6.18.72`) touching only the pins and the
  current-build docs. Merge it, then tag to publish a release.
* Newer **LTS branch** than the pinned series (e.g. when 7.x becomes the LTS) →
  opens an issue instead of a PR: a series move needs the XR819 driver re-ported
  by hand (`docs/PORTING.md`), so it must not be automated.
* Deliberately does not touch `docs/VERIFICATION.md`, `docs/STATUS.md`,
  `docs/RECOVERY.md` or `CHANGELOG.md` — those record what was measured on the
  board and are updated after actually flashing the new kernel.

### One-time setup

PRs created with the default `GITHUB_TOKEN` do not trigger other workflows, so
`build.yml` would not run on the bump PR. Add a fine-grained PAT (repository
`devilAPI/wukongpi-linux`, permissions *Contents: read/write* and *Pull
requests: read/write*) as the `LTS_UPDATE_TOKEN` secret; the workflow prefers it
and falls back to `GITHUB_TOKEN`.

## Bumping the pin by hand

```sh
./scripts/bump-kernel.sh 6.18.72     # or any explicit v6.18.72 / 6.18.72
```

It rewrites the pin in `Makefile`, `build.sh`, `package.sh`, `install.sh`,
`rescue/disable-xradio.sh`, both release/build workflows and `docs/CI.md`,
`docs/INSTALL.md`, `README.md`, then prints the hardware-record files that still
mention the old version so you can update them deliberately.

## Local equivalents

```sh
./build.sh          # same as CI build step
./package.sh        # same as CI package step
```
