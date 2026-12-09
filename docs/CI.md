# GitHub Actions

Two workflows live in `.github/workflows/`.

## `build.yml` — continuous build

* Trigger: push to `main`, pull requests, manual `workflow_dispatch`
  (optional `kernel_version` input, default `v6.18.67`).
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
git tag v6.18.67
git push origin v6.18.67
```

The workflow builds and publishes `Linux 6.18.67 for Wukong Pi`.

## Local equivalents

```sh
./build.sh          # same as CI build step
./package.sh        # same as CI package step
```
