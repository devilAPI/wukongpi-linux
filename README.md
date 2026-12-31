# Linux 6.18 LTS for the Wukong Pi (Allwinner H2+)

![build](https://github.com/devilAPI/wukongpi-linux/actions/workflows/build.yml/badge.svg)

Plain Linux 6.18.y LTS for the Wukong Pi — the Allwinner H2+ board in the
Orange Pi Zero form factor — including the board device tree, the out-of-tree
**XR819 (xradio)** WiFi driver ported to the 6.18 mac80211 API, and native
support for the Orange Pi Zero **Interface expansion board** (2× USB host, IR
receiver, analog audio/mic).

> **Status: working.** The tree is pinned to **6.18.71** (current 6.18.y LTS
> point release); the hardware verification in `docs/VERIFICATION.md` was done
> on 6.18.67, which boots in ~17 s with Ethernet, Pi-hole, the expansion board
> (USB, IR, audio) and **XR819 WiFi** all up. The driver fix (vmap-stack bounce
> buffers) is in `patches/xradio-6.18-api.patch`, and a boot-fallback guard +
> hardware watchdog keep the board reachable if a future WiFi change ever
> misbehaves. See [`docs/STATUS.md`](docs/STATUS.md).

The original images were built with an Armbian 23.02.2 snapshot pinned to
`sunxi-5.15`. This project takes the only truly board-specific pieces (one DTS
plus the WiFi driver) and carries them onto a stock stable kernel, which is much
easier to keep current than the old framework.

## Quick start

```sh
# 1. build (Debian 13-ish host with gcc-arm-linux-gnueabihf, patch, bc, bison,
#    flex, libssl-dev, libelf-dev, kmod, device-tree-compiler)
./build.sh            # -> linux/arch/arm/boot/zImage, dtb, modules
./package.sh          # -> wukongpi-6.18-kernel.tar.gz (+ sha256)

# 2. install on the Pi (run from the directory holding the tarball)
tar xzf wukongpi-6.18-kernel.tar.gz -C payload   # mkdir -p payload first
sudo ./install.sh payload            # KVER= comes from the payload
                                     # (or: sudo sh install.sh payload)
sudo reboot
```

`sudo XRADIO=0 ./install.sh payload` blacklists the WiFi module instead. The
installer keeps `*.pre-6.18` backups (written once, never overwritten) and writes
`/boot/rollback-6.18.sh`.

## Repository layout

| Path | Purpose |
|---|---|
| `dts/sun8i-h2-plus-wukongpi.dts` | board device tree (6.18 layout under `allwinner/`) |
| `vendor/xradio/` | XR819 WiFi driver source (dbeinder/karabek_rebase) |
| `patches/xradio-6.18-api.patch` | mac80211/timer/chanctx API fixes for 6.18 |
| `patches/xradio-6.18-fixes.patch` | driver bug fixes (bounds, BUG_ON, probe/teardown, workqueue) |
| `config/base.config` | kernel config migrated from the running 5.15 kernel |
| `build.sh` | clone + patch + configure + cross-build |
| `package.sh` | stage modules and produce the install tarball |
| `install.sh` | on-device install with backup/rollback |
| `scripts/bump-kernel.sh` | bump the pinned kernel version everywhere it matters |
| `Makefile` | `make build` / `make package` / `make clean` wrappers |
| `rescue/` | offline recovery scripts (disable WiFi / roll back kernel) |
| `.github/workflows/` | CI build and tagged release |

## Documentation

* [`docs/HARDWARE.md`](docs/HARDWARE.md) — board, expansion board, SD card, tuning.
* [`docs/PORTING.md`](docs/PORTING.md) — every API change and why.
* [`docs/STATUS.md`](docs/STATUS.md) — test matrix, the WiFi hang, open work.
* [`docs/INSTALL.md`](docs/INSTALL.md) — install, verify, roll back.
* [`docs/RECOVERY.md`](docs/RECOVERY.md) — when it does not come back.
* [`docs/CARD-REPLACEMENT.md`](docs/CARD-REPLACEMENT.md) — cloning to a new SD card (PARTUUID pitfall).
* [`docs/CI.md`](docs/CI.md) — the GitHub Actions build/release pipelines.
* [`docs/VERIFICATION.md`](docs/VERIFICATION.md) — observed results.
* [`CHANGELOG.md`](CHANGELOG.md)

## What changed vs. the 5.15 tree

* DTS moved to `arch/arm/boot/dts/allwinner/` (kernel 6.5 reorganisation).
* The expansion-board peripherals are now **enabled in the DTS** instead of
  being applied as runtime configfs overlays. Upstream 6.18 already ships
  `sun8i-orangepi-zero-interface-board.dtso`; this DTS folds the equivalent
  nodes in.
* The XR819 driver was adapted to the 6.9+ mac80211 MLO API, the mandatory
  `wake_tx_queue`/channel-context ops, and the 6.16 timer API.

## License

GPL-2.0-only; the DTS is dual GPL-2.0+/X11, and `vendor/xradio` keeps its own
GPL-2.0 license. See `LICENSE`.
