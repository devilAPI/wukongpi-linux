# Hardware verification

Target: Wukong Pi (Allwinner H2+, `allwinner,sun8i-h2-plus`), 512 MB RAM,
Debian 13 (trixie), Pi-hole, Orange Pi Zero Interface expansion board.

## Build verification

- Kernel, modules and DTB build against `v6.18.71` with
  `arm-linux-gnueabihf-gcc` (ARM GNU Toolchain 13.3.1 cross, host GCC 13.3;
  the 6.18.67 run used GCC 14.2). `xradio_wlan.ko` builds cleanly after
  `patches/xradio-6.18-api.patch` **and** `patches/xradio-6.18-fixes.patch`
  (both are applied by `build.sh`; it fails if either does not apply), and the
  board DTB is produced by `dtbs`.
- `dtbs_check` on `sun8i-h2-plus-wukongpi.dtb` reports one finding: the board
  `compatible` (`wukong,wukongpi`) is not registered in
  `Documentation/devicetree/bindings/arm/allwinner.yaml` /
  `vendor-prefixes.yaml`, which only matters if the DTS is ever submitted
  upstream.
- `make kernelrelease` reports `6.18.71` — clean, without the `-dirty` suffix a
  git-cloned-with-edits tree adds. That matters: the payload stages modules in
  `lib/modules/6.18.71`, which is exactly the tree `install.sh` installs to and
  the kernel looks up at boot. `build.sh`/`package.sh` therefore pass
  `LOCALVERSION=`.
- The on-hardware checklist and results further down were measured on
  **6.18.67**; they still need to be re-run after flashing 6.18.71.

## On-hardware checklist

| Area | Expected |
|---|---|
| Kernel | `uname -r` = `6.18.71` |
| Root FS | mounts `/dev/mmcblk0p1` ext4, no initramfs |
| Ethernet | `end0` up, 100 Mb/s full duplex, DHCP/static as before |
| WiFi | `xradio_wlan` binds on SDIO, `wlan0` present (if firmware loads) |
| Expansion — IR | `/dev/lirc0`, `rc0`, `sunxi-ir` |
| Expansion — audio | `/proc/asound/cards` shows `H3 Audio Codec` (capture + playback) |
| Expansion — USB | 4 host controllers / 8 root hubs |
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
| USB | 4 host controllers / 8 root hubs — OK |
| WiFi (xradio) | mac80211 alloc fixed, but probe hangs during SDIO/firmware init — **blacklisted** |
| cpufreq | `performance` governor, 648/816/1008 MHz available |

Two API groups were required beyond the initial port: `wake_tx_queue`
(`ieee80211_handle_wake_tx_queue`) and the emulated channel-context ops
(`ieee80211_emulate_*_chanctx`), both mandatory checks in
`ieee80211_alloc_hw_nm()` since 6.9.

## Recovery + hardening (after the WiFi hang)

The board was recovered by editing the SD card offline:

* `blacklist xradio_wlan` + `xradio_wlan.ko` renamed to `.disabled`
* `panic=10` added to the kernel command line (`boot.scr` rebuilt)
* `RuntimeWatchdogSec=15` — the sunxi watchdog caps at 16 s, so 40 s was
  rejected; 15 s arms it ("Watchdog running with a hardware timeout of 16s")
* `e2fsck -f -y` clean

Boot after recovery:

| Check | Result |
|---|---|
| Kernel | `6.18.67`, up and stable |
| xradio | not loaded (blacklisted) |
| Ethernet | `end0` `.89`/`.90`, 100 Mb/s |
| Pi-hole / DNS | active, ms responses |
| IR / audio / USB | `/dev/lirc0`, `H3 Audio Codec`, 8 root hubs |
| Watchdog | armed, 16 s hardware timeout |
| Boot | 21.9 s |
| Load / temp | 0.02, 44 °C idle |
| Failed units / oops | none |

## Final state: WiFi working (6.18.67)

After restoring the MBR disk signature on the new card, the board booted with
the bounce-fixed XR819 driver enabled at boot:

| Check | Result |
|---|---|
| Kernel | `6.18.67`, ~17 s boot |
| `wlan0` | connected to `Adlerhorst`, `192.168.178.91/24` |
| WiFi traffic | `ping -I wlan0 192.168.178.1` 3/3, 0% loss |
| `end0` | up, `192.168.178.89/24` |
| xradio module | loaded, no oops/WARNING |
| Guard state | `ok`, no blacklist |
| rootfs | 118 GB total, 111 GB available |
| Pi-hole / DNS | active, answers |
| Expansion | `/dev/lirc0`, `H3 Audio Codec`, 8 root hubs |
| Watchdog | running, 16 s hardware timeout |
| Tuning | governor `performance`, zram 384 MB, swappiness 100, journald volatile, DBinterval 300 |
| Temp / load | 40 °C, 0.05 |

The only kernel log noise from the driver is `xradio TXRX-WRN: received frame
has no key status` during association — harmless verbosity.

> Card replacement procedure + PARTUUID pitfall: see `docs/CARD-REPLACEMENT.md`.
