# Status

**State: experimental.** The 6.18 kernel boots and runs on hardware; the XR819
WiFi driver is not usable yet and is blacklisted. The board that was used for
testing is currently **unreachable** after a reboot with the latest driver
change (see below).

## Test matrix (on hardware, Linux 6.18.67)

| Area | 6.18.67 | Notes |
|---|---|---|
| Boot | ✅ | `boot.scr` loads `zImage` + `sun8i-h2-plus-wukongpi.dtb`, no initramfs |
| Board detect | ✅ | `Wukong Pi`, `allwinner,sun8i-h2-plus` |
| SD / rootfs | ✅ | `/dev/mmcblk0p1` ext4, rw |
| Ethernet | ✅ | `end0`, 100 Mb/s full duplex, DHCP |
| Pi-hole DNS | ✅ | `pihole-FTL` active, v4 + v6, answers in ms |
| USB (expansion) | ✅ | 3 host controllers / 6 root hubs |
| IR receiver | ✅ | `/dev/lirc0`, `rc0`, `sunxi-ir` |
| Audio codec | ✅ | `H3 Audio Codec`, capture + playback |
| cpufreq | ✅ | `performance`, 648/816/1008 MHz |
| WiFi (XR819) | ❌ | driver probe hangs during SDIO/firmware init |
| Stability | ⚠️ | two clean boots, third boot with new driver hung |

## What is known about the hang

Sequence of the three 6.18 boots:

1. **Boot 1** — driver fails `ieee80211_alloc_hw()` because `wake_tx_queue` is
   missing (new mandatory op since 6.9). Kernel logs a WARNING, probe aborts,
   **system boots normally** (no `wlan0`).
2. **Boot 2** — `wake_tx_queue = ieee80211_handle_wake_tx_queue` added. Next
   mandatory check fails: no channel-context ops. Same result, **system boots
   normally**.
3. **Boot 3** — emulated chanctx ops added, `ieee80211_alloc_hw()` succeeds.
   Probe now proceeds into real hardware initialisation (SDIO claim, firmware
   download) and the system **never returns to the network**.

That last step is the only difference between a working boot and the hang, which
is why the driver is the prime suspect. It cannot be confirmed without a serial
console, because a hung kernel has no network.

Secondary possibility: the 11-year-old SD card (which had been logging
`sunxi-mmc … data error`) failed at the same time. Both explanations require
physical access to distinguish.

## Open work

1. Get the board back (see `RECOVERY.md`).
2. Re-enable xradio and capture a serial console log of the probe
   (`console=ttyS0,115200`) to find the exact hang point.
3. Likely areas: `sdio_claim_host()` / firmware download timeouts, use of
   `netif_rx_ni`, or interrupt handling changes between 5.15 and 6.18.
4. Once stable: un-blacklist, re-run the matrix, tag a release.

## Why the old framework was not extended

`wukongpi_build` is an Armbian 23.02.2 snapshot. Its kernel pipeline is built
around the 5.15 patch series; adding a 6.18 target means replacing most of that
plumbing. The board only really owns one DTS and one out-of-tree driver, so this
repo carries those onto a stock stable kernel instead.

## Update: board recovered

The card was mounted on another machine, the driver blacklisted, `panic=10`
added and the sunxi watchdog armed (`RuntimeWatchdogSec=15`). The board now
boots 6.18.67 reliably with Ethernet, Pi-hole, IR, audio and USB working.
WiFi remains disabled. The watchdog means a future hard hang self-recovers in
~16 s instead of requiring physical access.
