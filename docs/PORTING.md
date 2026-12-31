# Porting notes: 5.15 → 6.18

The board support was two pieces: a device tree and an out-of-tree WiFi driver.
Everything else comes from mainline.

## 1. Device tree

In 6.5 the ARM Allwinner DTS files moved from `arch/arm/boot/dts/` to
`arch/arm/boot/dts/allwinner/`, and `sun8i-h3.dtsi` now includes
`sunxi-h3-h5.dtsi` where the SoC nodes live. The 5.15 Wukong DTS otherwise
needed almost no changes because it was derived from the upstream Orange Pi Zero
DTS, which 6.18 still carries.

The one structural difference: in 5.15 the Orange Pi Zero **Interface board**
was supported by applying DT overlays at runtime (`configfs`, Armbian's
`usbhost2`/`usbhost3`/`cir`/`analog-codec`). In 6.18 upstream added
`arch/arm/boot/dts/allwinner/sun8i-orangepi-zero-interface-board.dtso`, so the
equivalent nodes are folded directly into the board DTS:

```dts
&codec { ... audio-routing ...; status = "okay"; };
&ir    { pinctrl-0 = <&r_ir_rx_pin>; status = "okay"; };
&ehci2 { status = "okay"; };  &ohci2 { status = "okay"; };
&ehci3 { status = "okay"; };  &ohci3 { status = "okay"; };
```

Labels `ehci0..3`, `ohci0..3`, `usb_otg`, `usbphy`, `emac`, `mmc0/1`, `pio`,
`r_pio`, `codec`, `ir` and `r_ir_rx_pin` all still exist in 6.18.

The XR819 node keeps the non-upstream bits the driver needs:

```dts
xr819: wifi@1 {
	reg = <1>;
	compatible = "xradio,xr819";
	interrupt-parent = <&pio>;
	interrupts = <6 10 IRQ_TYPE_EDGE_RISING>;
	interrupt-names = "host-wake";
};
```

## 2. XR819 driver (vendor/xradio)

Source: `dbeinder/xradio`, branch `karabek_rebase` (the same tree Armbian's
`driver_xradio_xr819()` pulls). It was written for ~5.5 and rebased to 5.13; the
changes below bring it to 6.18. All of them are in
`patches/xradio-6.18-api.patch`.

### mac80211 (6.9 multi-link rework)

| Change | Fix |
|---|---|
| `ieee80211_beacon_get(hw, vif)` | → `(hw, vif, 0)` |
| `ieee80211_beacon_get_tim(hw, vif, tim, len)` | → `(..., 0)` |
| `ieee80211_nullfunc_get(hw, vif, qos)` | → `(hw, vif, 0, qos)` |
| `bss_conf->assoc / aid / ps` | moved to `vif->cfg.*` |
| `bss_conf->arp_addr_cnt / arp_addr_list` | moved to `vif->cfg.*` |
| `sta->ht_cap`, `sta->supp_rates[]` | moved to `sta->deflink.*` |
| `ops->bss_info_changed(..., u32)` | now `u64 changed` |
| `ops->config(hw, u32)` | now `(hw, int radio_idx, u32)` |
| `ops->set_rts_threshold(hw, u32)` | now `(hw, int radio_idx, u32)` |
| `ops->conf_tx(hw, vif, u16, params)` | now `(hw, vif, link_id, u16, params)` |
| `ops->stop(hw)` | now `(hw, bool suspend)` |
| `ieee80211_tx_status()` | removed → `ieee80211_tx_status_ni()` |

### crypto / timer (6.16)

| Change | Fix |
|---|---|
| `prandom_u32()` | removed → `get_random_u32()` |
| `from_timer()` | renamed → `timer_container_of()` |
| `del_timer_sync()` | renamed → `timer_delete_sync()` |
| `<linux/timer.h>` | no longer pulled in transitively; included explicitly |

### MAC address handling

`of_get_mac_address()` changed from returning a pointer to `int
of_get_mac_address(struct device_node *np, u8 *addr)`. The vendored code
(`main.c`) used the old pointer form and copied whatever it got back, so a board
without a DT `mac-address` ended up with `00:00:00:00:00:00`. The patch uses the
new form and falls back to a random address:

```c
unsigned char addr[ETH_ALEN] = {0};
if (hw_priv->pdev->of_node)
	of_get_mac_address(hw_priv->pdev->of_node, addr);
if (!is_valid_ether_addr(addr))
	eth_random_addr(addr);
```

## 3. Driver bug fixes

`patches/xradio-6.18-fixes.patch` carries the defects found reviewing the
vendored driver — they are in the upstream snapshot, not in the port, and are
kept separate so `vendor/` stays byte-identical to it. Summary (details in the
patch header): off-by-one `if_id` bound that could index `vif_list[2]`, a pointer
written over `struct xradio_vif.enabled`, `cancel_work_sync()` on the driver's
own single-threaded workqueue (deadlock on disconnect), unvalidated beacon/TIM
IE lengths, `BUG_ON()` in TX/GC paths, unbounded `wsm_len` underflow, a
station-index-into-pointer-array bug in AP mode, `kfree()` of mac80211-owned
vifs, and a probe that could not fail.

Only two places changed cancellation semantics: `unjoin_work`,
`multicast_start_work`, `scan_work` and `scan_restart_delayed` now use the
non-blocking `cancel_work()`/`cancel_delayed_work()`. That is required (they run
on the queue they are cancelling from) and safe: every one of those items
re-checks `priv->join_status` under `conf_mutex` before touching hardware.

## 4. Kernel config

The board's `/boot/config-5.15.93-sunxi` was used as the base and migrated with
`make olddefconfig`. Notes:

* `MMC_SUNXI`, `DWMAC_SUN8I`, `EXT4_FS` stay built-in, because `boot.scr` boots
  with `root=PARTUUID=...` and **no initramfs**.
* `WLAN_VENDOR_XRADIO=m`, `IR_SUNXI=m`, `SND_SUN4I_CODEC=y` carry over.
* `olddefconfig` reports a handful of symbols that changed type between 5.15 and
  6.18 (`FB_BACKLIGHT`, `USB_FOTG210_HCD`, `FSCACHE`, `CRYPTO_LIB_CURVE25519_GENERIC`,
  `CRYPTO_LIB_POLY1305_GENERIC`); the values are re-derived automatically.
* **`olddefconfig` silently drops symbols that no longer exist or whose gate is
  unset.** Comparing `config/base.config` with the built `.config` shows ~270
  enabled symbols that never make it into 6.18 — mostly Armbian/out-of-tree
  (`88XXAU`, `AUFS_*`, `ARCH_HAS_*`), but the mechanism is invisible. One that
  mattered: `CONFIG_MODULE_COMPRESS_XZ=y` has no effect because 6.18 gates it
  behind `CONFIG_MODULE_COMPRESS`, which a 5.15 config never set — the lines were
  removed rather than left to look effective. If a future symbol behaves
  unexpectedly, diff the two files.
* Deliberately left as-is for a headless Pi-hole: `DEVMEM` (no `STRICT_DEVMEM` on
  ARM), `MAGIC_SYSRQ` (it is the recovery path documented in `docs/RECOVERY.md`),
  `DEBUG_KERNEL`, `MODULE_SIG_ALL` without `MODULE_SIG_FORCE` (out-of-tree module
  signing is not enforced), `IKCONFIG_PROC`.

## 5. Boot loader

Unchanged. `boot.scr` loads `/boot/zImage` and
`/boot/dtb/sun8i-h2-plus-wukongpi.dtb`, so installing the new kernel means
replacing those two paths (the installer backs them up).
