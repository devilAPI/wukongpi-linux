# Hardware: Wukong Pi

## Board

| | |
|---|---|
| Model string | `Wukong Pi` |
| DT compatible | `wukong,wukongpi`, `allwinner,sun8i-h2-plus` |
| SoC | Allwinner H2+ (sun8i family), 4× Cortex-A7 (ARMv7, NEON) |
| CPU clock (5.15) | 480 / 648 / 816 / 960 / 1008 MHz, `ondemand` |
| CPU clock (6.18) | 648 / 816 / 1008 MHz exposed, `cpufreq-dt` |
| RAM | 512 MB (`MemTotal` ≈ 491 MiB) |
| Storage | 120 GB SD card (migrated from the original 4 GB `SA04G`, CID date 05/2014) |
| Network | 1× 10/100 Ethernet (`dwmac-sun8i`, internal PHY), XR819 SDIO WiFi (`xradio`) |
| Serial | `ttyS0` @ 115200, plus USB gadget console on `ttyGS0` (`g_serial`) |
| Expansion | Orange Pi Zero "Interface" board on the 13-pin header |

## Form factor / accessory

The board is an Orange Pi Zero clone. The **Orange Pi Zero Interface board**
(`OP0014`) is a passive breakout that adds:

* 2× USB 2.0 host ports → SoC `ehci2/3` + `ohci2/3`
* IR receiver → `ir@1f02000`, pin `PL11`, `/dev/lirc0`
* microphone + analog AV out → `codec@1c22c00` (`H3 Audio Codec`)

On the Armbian 5.15 image these were enabled by runtime configfs overlays
(`usbhost2`, `usbhost3`, `cir`, `analog-codec`). On 6.18 they are part of the
board DTS.

## Role

It is the household **Pi-hole**:

* `pihole-FTL` v6.9, DNS on port 53 (v4 + v6), web UI on port 80
* address `192.168.178.89` on `end0`
* Debian 13 (trixie), no desktop (`multi-user.target`), no initramfs

## Observed hardware issues

* `sunxi-mmc 1c10000.mmc: data error, sending stop command` (25 times in 21
  days) is logged on **mmc1** — that is the XR819 SDIO bus, not the card slot
  (`1c0f000.mmc`). Watch the `1c0f000`/`mmcblk0` errors if you suspect the card;
  the original 4 GB card was 11+ years old and has since been replaced.
* Boot is dominated by SD probing (`dev-mmcblk0p1.device`, ~7 s).
* Idle temperature ~35 °C (5.15/ondemand), 42 °C (6.18/performance);
  full 4-core load ~64 °C. No throttling observed.

## Performance tuning applied on the live 5.15 system

These are system-level (not kernel) and are **not** part of the 6.18 image:

| Change | Effect |
|---|---|
| zram swap 384 MB (`lzo-rle`) | absorbs memory spikes on a 512 MB board |
| CPU governor → `performance` | ~14% faster short bursts vs `ondemand` |
| journald → volatile (RAM), 32 MB cap | removes constant SD writes |
| Pi-hole `database.DBinterval` 60 → 300 s | 5× fewer query-DB flushes |
| masked `NetworkManager-wait-online` | boot 28.6 s → 20.8 s |
| default target → `multi-user`, ModemManager off | less RAM/CPU at boot |

sysctl in `/etc/sysctl.d/99-wukongpi-perf.conf`: `swappiness=100`,
`dirty_ratio=10`, `dirty_background_ratio=5`, `vfs_cache_pressure=50`,
`min_free_kbytes=16384`.
