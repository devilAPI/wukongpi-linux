# Hardware verification

Target: Wukong Pi (Allwinner H2+, `allwinner,sun8i-h2-plus`), 512 MB RAM,
Debian 13 (trixie), Pi-hole, Orange Pi Zero Interface expansion board.

## Build verification

- Kernel, modules and DTB build against `v6.18.67` with
  `arm-linux-gnueabihf-gcc` (GCC 14.2).
- `xradio_wlan.ko` builds cleanly after `patches/xradio-6.18-api.patch`.
- Board DTB `sun8i-h2-plus-wukongpi.dtb` is produced by the `dtbs` target.

## On-hardware checklist

| Area | Expected |
|---|---|
| Kernel | `uname -r` = `6.18.67` |
| Root FS | mounts `/dev/mmcblk0p1` ext4, no initramfs |
| Ethernet | `end0` up, 100 Mb/s full duplex, DHCP/static as before |
| WiFi | `xradio_wlan` binds on SDIO, `wlan0` present (if firmware loads) |
| Expansion — IR | `/dev/lirc0`, `rc0`, `sunxi-ir` |
| Expansion — audio | `/proc/asound/cards` shows `H3 Audio Codec` (capture + playback) |
| Expansion — USB | 3 host controllers / 6 root hubs |
| Pi-hole | `pihole-FTL` active, DNS answers on port 53 v4+v6 |
| Thermal | idle ≈ 40–50 °C, full load < 85 °C |
| Stability | no oops/panic in `dmesg`, no ext4 errors, uptime grows |

## Reporting a problem

Attach:

```sh
uname -a
dmesg | grep -iE 'error|fail|oops|panic|xradio|mmc'
journalctl -b -p 3 --no-pager
```

and the output of `/boot/rollback-6.18.sh` documentation if you had to roll back.

## Actual results (6.18.67)

| Area | Result |
|---|---|
| Kernel | `6.18.67` boots, Wukong Pi model/compatible detected |
| Root FS | ext4 on `/dev/mmcblk0p1`, no initramfs — OK |
| Ethernet | `end0` 100 Mb/s, DHCP `192.168.178.89` |
| Pi-hole | `pihole-FTL` active, DNS answers (v4/v6) |
| IR | `/dev/lirc0`, `rc0`, `sunxi-ir` — OK |
| Audio | `H3 Audio Codec` soundcard — OK |
| USB | 3 host controllers / 6 root hubs — OK |
| WiFi (xradio) | mac80211 alloc fixed, but probe hangs during SDIO/firmware init — **blacklisted** |
| cpufreq | `performance` governor, 648/816/1008 MHz available |

Two API groups were required beyond the initial port: `wake_tx_queue`
(`ieee80211_handle_wake_tx_queue`) and the emulated channel-context ops
(`ieee80211_emulate_*_chanctx`), both mandatory checks in
`ieee80211_alloc_hw_nm()` since 6.9.
