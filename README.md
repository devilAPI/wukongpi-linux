# Linux 6.18 LTS port for the Wukong Pi (Allwinner H2+)

Plain Linux 6.18.y LTS for the Wukong Pi — the Allwinner H2+ board in the
Orange Pi Zero form factor — including the board device tree, the out-of-tree
**XR819 (xradio)** WiFi driver ported to the 6.18 mac80211 API, and native
support for the Orange Pi Zero **Interface expansion board** (2× USB host, IR
receiver, analog audio/mic).

The original images were built with an Armbian 23.02.2 snapshot pinned to
`sunxi-5.15`. This project takes the only truly board-specific pieces (one DTS
plus the WiFi driver) and carries them onto a stock stable kernel, which is much
easier to keep current than the old framework.

## Quick start

```sh
# 1. build (Debian 13-ish host with gcc-arm-linux-gnueabihf)
./build.sh            # -> linux/arch/arm/boot/zImage, dtb, modules
./package.sh          # -> wukongpi-6.18-kernel.tar.gz (+ sha256)

# 2. install on the Pi
tar xzf wukongpi-6.18-kernel.tar.gz -C payload
sudo KVER=6.18.67 ./install.sh payload
sudo reboot
```

The installer keeps `*.pre-6.18` backups and writes `/boot/rollback-6.18.sh`.

## Repository layout

| Path | Purpose |
|---|---|
| `dts/sun8i-h2-plus-wukongpi.dts` | board device tree (6.18 layout under `allwinner/`) |
| `vendor/xradio/` | XR819 WiFi driver source (dbfinder/karabek_rebase) |
| `patches/xradio-6.18-api.patch` | mac80211/timer API fixes for 6.18 |
| `config/base.config` | kernel config migrated from the running 5.15 kernel |
| `build.sh` | clone + patch + configure + cross-build |
| `package.sh` | stage modules and produce the install tarball |
| `install.sh` | on-device install with backup/rollback |
| `.github/workflows/` | CI build and tagged release |

## What changed vs. the 5.15 tree

* DTS moved to `arch/arm/boot/dts/allwinner/` (kernel 6.5 reorganisation).
* The expansion-board peripherals are now **enabled in the DTS** instead of
  being applied as runtime configfs overlays. Upstream 6.18 already ships
  `sun8i-orangepi-zero-interface-board.dtso`; this DTS folds the equivalent
  nodes in.
* The XR819 driver was adapted to the 6.9+ mac80211 MLO API and the 6.16 timer
  API. See `patches/xradio-6.18-api.patch` and `docs/PORTING.md`.

## Documentation

* [`docs/PORTING.md`](docs/PORTING.md) — every API change and why.
* [`docs/INSTALL.md`](docs/INSTALL.md) — install, verify, roll back.
* [`docs/CI.md`](docs/CI.md) — the GitHub Actions build/release pipelines.
* [`docs/VERIFICATION.md`](docs/VERIFICATION.md) — what was tested on hardware.

## Known issues

* **XR819 WiFi probe hangs the boot on 6.18.** The driver now gets past
  `ieee80211_alloc_hw()` (after adding `wake_tx_queue` and the emulated channel
  context ops) and then hangs during SDIO/firmware bring-up. The installer and
  `rescue/disable-xradio.sh` blacklist the module by default; Ethernet, Pi-hole,
  IR, USB and audio are unaffected. Re-enable with `XRADIO=1` (or remove
  `/etc/modprobe.d/wukongpi-xradio.conf`) when the driver is fixed.

## License

GPL-2.0-only; the DTS is dual GPL-2.0+/X11, and `vendor/xradio` keeps its own
GPL-2.0 license. See `LICENSE`.
