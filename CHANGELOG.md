# Changelog

## [6.18.67-wukongpi] — unreleased

Port of the Wukong Pi board support from Armbian's `sunxi-5.15` tree to
Linux 6.18.67 LTS.

### Added

* `dts/sun8i-h2-plus-wukongpi.dts` for 6.18 (moved to
  `arch/arm/boot/dts/allwinner/`), with the Orange Pi Zero Interface board
  enabled natively (`&ehci2/3`, `&ohci2/3`, `&ir`, `&codec`).
* `patches/xradio-6.18-api.patch` — 40 hunks porting the XR819 driver to the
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
* MAC address: use `is_valid_ether_addr()` so a random MAC is generated when the
  DT has none (the 5.13 rebase left an always-false check).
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
* Hardware watchdog (`RuntimeWatchdogSec=15`, sunxi 16 s cap) and `panic=10`
  keep the board self-recovering.
* Documented the SD-card clone procedure including the PARTUUID/disk-signature
  pitfall (`docs/CARD-REPLACEMENT.md`).

### Known issues

* Harmless `xradio TXRX-WRN: received frame has no key status` log noise
  during association.

### Verification

Full matrix in `docs/VERIFICATION.md`: 6.18.67, Ethernet, WiFi (xradio),
Pi-hole/DNS, IR, audio, 8 USB root hubs, watchdog, 17 s boot, no kernel
errors.
