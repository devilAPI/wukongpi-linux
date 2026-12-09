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

### Known issues

* XR819 probe hangs during SDIO/firmware init after `ieee80211_alloc_hw()`
  succeeds. WiFi is blacklisted by default (`XRADIO=1` to enable).
* One test board became unreachable after enabling the driver; recovery is
  physical. See `docs/RECOVERY.md`.

### Verification

Boots on hardware; Ethernet, Pi-hole/DNS, IR (`/dev/lirc0`), `H3 Audio Codec`
and 6 USB root hubs verified. Full matrix in `docs/VERIFICATION.md`.
