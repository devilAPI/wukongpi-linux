# Changelog

## [6.18.71-wukongpi-2] — unreleased

Repo-wide review fixes. No kernel version change.

### Driver (`patches/xradio-6.18-fixes.patch`, new)

Kept separate from the API port so `vendor/` stays byte-identical to upstream.

* `xradio.h` — `if_id > XRWL_MAX_VIFS` should be `>=`; `XRWL_GENERIC_IF_ID` is 2
  and `vif_list[]` has 2 entries, so `vif_list[2]` was read and dereferenced.
* `sta.c` — `*drv_priv = priv` wrote a pointer over `struct xradio_vif.enabled`.
* `sta.c`, `ap.c`, `scan.c` — `cancel_work_sync()` from work running on the
  driver's own single-threaded workqueue (deadlock on disconnect / scan retry);
  now non-blocking, every item re-checks `join_status` under `conf_mutex`.
* `sta.c` — purge `link_id_db[].rx_queue` before `memset()` zeroes the vif.
* `rx.c` — beacon variable part / TIM IE length checks; rate-limited the
  per-frame "no key status" warning.
* `queue.c` — bounds-check `pool[item_id]` before dereferencing it; no `BUG_ON`
  on `kmemdup(GFP_ATOMIC)` failure in the GC timer; fixed `tx_locked_cnt`
  underflow; removed a shadowed `if_id`.
* `tx.c` — a full queue drops the frame instead of panicking.
* `bh.c` — `wsm_len` (size_t) is now lower-bounded too.
* `ap.c` — stale-link-id reclaim indexed the 2-entry `link_map_cache[]` pointer
  array with a station index.
* `ht.c` — HT IE length is bounds-checked before the `memmove`.
* `main.c` — no `kfree()` of mac80211-owned `ieee80211_vif` pointers.
* `sdio.c` — probe propagates errors and clears drvdata; `remove()` stops the BH
  thread/timers before disabling the function.

### Installer

* Refuses to install when the payload has no module tree for the version, or
  carries more than one; modules are installed *before* `/boot/zImage`.
* `*.pre-6.18` backups are written once — re-installing no longer overwrites the
  only way back to 5.15.
* `/boot/rollback-6.18.sh` restores whatever exists instead of aborting under
  `set -e` when one of the two files is missing.
* The boot guard reports when it cannot write its state file (full/read-only
  rootfs) instead of letting the next boot blacklist WiFi.

### Scripts / CI

* `build.sh` fails loudly if the DTS Makefile hook or either driver patch does
  not apply; the driver step is stamp-based and idempotent.
* `package.sh` refuses a `KVER` that disagrees with `make kernelrelease`.
* `scripts/bump-kernel.sh` refuses a series move (`6.18.x` → `7.x.y`).
* `release.yml` refuses a tag that does not match the `Makefile` pin and no
  longer advertises `.deb` assets it never produced.
* `lts-update.yml` actually reports a newer LTS branch (it read an output that
  did not exist), validates kernel.org data before using it, retries the fetch,
  uses one PR branch per series and writes a step summary.

### Docs / config

* Corrected the install snippet (`mkdir -p payload`), the KVER/XRADIO
  environment usage, 8-vs-6 root hubs, the `depmod` version in recovery, the
  `debian13-wukongpi-6.18-safe.img` reference, the `of_get_mac_address` root
  cause, the hunk count, and the claim that the installer sets `panic=10`.
* `docs/CARD-REPLACEMENT.md` no longer writes a hardcoded, machine-specific disk
  signature at offset 440; it regenerates `boot.scr` from the card's own PTUUID.
* `docs/HARDWARE.md` — `1c10000.mmc` is the WiFi SDIO bus, not the card slot.
* Removed `files/` (unreferenced duplicate of the guard scripts in `install.sh`)
  and the inert `CONFIG_MODULE_COMPRESS_*` lines from `config/base.config`.

## [6.18.71-wukongpi] — unreleased

Point-release move from 6.18.67 to **6.18.71** (kernel.org `longterm`, released
2026-12-23). 6.18 is still the newest LTS branch, so this is a drop-in bump: the
board DTS, `patches/xradio-6.18-api.patch` and `config/base.config` need no
changes, and the driver port carries over unchanged within the series.

### Changed

* Pin is now `v6.18.71` — `Makefile`, `build.sh`, `package.sh`, `install.sh`,
  `rescue/disable-xradio.sh` (`install.sh` still accepts `KVER=` to override).
* `scripts/bump-kernel.sh <version>` bumps the pin everywhere it is build
  critical and lists the hardware-record files that still mention the old
  version, instead of rewriting test results.
* `.github/workflows/lts-update.yml` — daily kernel.org check that opens a pull
  request when a newer `6.18.y` point release appears, and an issue when a new
  LTS branch shows up (a series move needs the xradio re-port, `docs/PORTING.md`).

### Fixed

* Builds from a git-cloned tree used to report `6.18.71-dirty` and stage modules
  in `lib/modules/6.18.71-dirty`, while `install.sh`/`package.sh` assumed
  `6.18.71` — the payload then carried no module tree under the installed
  version. `build.sh` and `package.sh` now pass `LOCALVERSION=` (clean
  `6.18.71`), and `install.sh` derives `KVER` from `payload/lib/modules/`
  instead of assuming it.

### Verification

* `./build.sh` cross-builds `zImage`, `sun8i-h2-plus-wukongpi.dtb` and
  `xradio_wlan.ko` against `v6.18.71`; the xradio patch, the DTS hook and
  `olddefconfig` all apply unchanged (see `docs/VERIFICATION.md`).
* The on-hardware results in `docs/VERIFICATION.md` and `docs/STATUS.md` are
  still the 6.18.67 run — re-flash and re-run the checklist for 6.18.71.

## [6.18.67-wukongpi] — unreleased

Port of the Wukong Pi board support from Armbian's `sunxi-5.15` tree to
Linux 6.18.67 LTS.

### Added

* `dts/sun8i-h2-plus-wukongpi.dts` for 6.18 (moved to
  `arch/arm/boot/dts/allwinner/`), with the Orange Pi Zero Interface board
  enabled natively (`&ehci2/3`, `&ohci2/3`, `&ir`, `&codec`).
* `patches/xradio-6.18-api.patch` — 42 hunks porting the XR819 driver to the
  6.18 mac80211/timer APIs.
* Reproducible `build.sh` / `package.sh`, on-device `install.sh` with automatic
  backup + rollback, and `rescue/` helpers for offline recovery.
* GitHub Actions: `build.yml` (artifact) and `release.yml` (tagged release with
  tarball, checksum and best-effort debs).

### Fixed in the driver

* `ieee80211_beacon_get*()`, `ieee80211_nullfunc_get()` gained `link_id`.
* `bss_conf->{assoc,aid,ps,arp_addr_*}` → `vif->cfg.*`.
* `sta->ht_cap` / `sta->supp_rates` → `sta->deflink.*`.
* `bss_info_changed()` takes `u64`, `config()`/`set_rts_threshold()` take
  `radio_idx`, `conf_tx()` takes `link_id`, `stop()` takes `bool suspend`.
* `ieee80211_tx_status()` → `ieee80211_tx_status_ni()`.
* `prandom_u32()` → `get_random_u32()`.
* `from_timer()` → `timer_container_of()`, `del_timer_sync()` →
  `timer_delete_sync()`; explicit `<linux/timer.h>`.
* MAC address: `of_get_mac_address()` changed to `(np, addr)`; the result is now
  validated with `is_valid_ether_addr()` so a random MAC is used when the DT has
  none (the old pointer form handed back `NULL` silently).
* Added mandatory `wake_tx_queue` (`ieee80211_handle_wake_tx_queue`) and
  emulated channel-context ops required by `ieee80211_alloc_hw_nm()` since 6.9.

### WiFi fix (final)

* XR819 oops at `dma_direct_map_sg` was caused by `CONFIG_VMAP_STACK=y`: stack
  buffers passed to `sdio_memcpy_*` are vmalloc addresses and `virt_to_page()`
  cannot map them. `sdio_data_read/write` now bounce non-linear buffers through
  a 4 KB `kmalloc` chunk.
* Verified on hardware: `wlan0` associates, DHCP works, traffic passes.
* `install.sh` enables WiFi by default and installs a boot-fallback guard:
  `xradio-bootguard.service` + `xradio-bootok.timer` auto-blacklist the driver
  if a boot never reaches the 75 s "ok" marker. `XRADIO=0` forces blacklisting.
* Hardware watchdog (`RuntimeWatchdogSec=15`, sunxi 16 s cap) keeps the board
  self-recovering; `panic=10` is set in the image's `boot.cmd` (the installer
  does not touch the boot script).
* Documented the SD-card clone procedure including the PARTUUID/disk-signature
  pitfall (`docs/CARD-REPLACEMENT.md`).

### Known issues

* Harmless `xradio TXRX-WRN: received frame has no key status` log noise
  during association.

### Verification

Full matrix in `docs/VERIFICATION.md`: 6.18.67, Ethernet, WiFi (xradio),
Pi-hole/DNS, IR, audio, 8 USB root hubs, watchdog, 17 s boot, no kernel
errors.
