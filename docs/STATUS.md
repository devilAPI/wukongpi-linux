# Status

**State: working.** The tree is pinned to **6.18.71**, the current 6.18.y LTS
point release. The test matrix below was measured on **6.18.67** — the same
series, earlier point release; the release built from `main` now ships 6.18.71.

## Test matrix (on hardware, Linux 6.18.67)

| Area | Result | Notes |
|---|---|---|
| Boot | ✅ | ~17 s (`boot.scr` → `zImage` + `sun8i-h2-plus-wukongpi.dtb`, no initramfs) |
| Board detect | ✅ | `Wukong Pi`, `allwinner,sun8i-h2-plus` |
| SD / rootfs | ✅ | ext4 on `/dev/mmcblk0p1`, grown to 118 GB on the 120 GB card |
| Ethernet | ✅ | `end0`, 100 Mb/s, `192.168.178.89` |
| WiFi (XR819) | ✅ | `xradio_wlan`, `wlan0` connected (SSID Adlerhorst, `192.168.178.91`), traffic passes |
| Pi-hole DNS | ✅ | `pihole-FTL` active, v4 + v6, answers in ms |
| USB (expansion) | ✅ | 3 host controllers / 8 root hubs |
| IR receiver | ✅ | `/dev/lirc0`, `rc0`, `sunxi-ir` |
| Audio codec | ✅ | `H3 Audio Codec`, capture + playback |
| Watchdog | ✅ | `sunxi-wdt`, systemd reports 16 s hardware timeout |
| Kernel errors | ✅ | no oops/WARNING/ext4 errors |
| Load / temp | ✅ | ~0.05 load, ~40 °C idle |

## The two real bugs (both fixed)

### 1. XR819 oops on 6.18: vmap kernel stacks

The 5.15 kernel config had `CONFIG_VMAP_STACK` **off**, 6.18 has it **on**. The
driver passes stack variables to `sdio_memcpy_*()`, which builds an sg list
with `virt_to_page()` — invalid for vmalloc addresses. Result:

```
Unable to handle kernel paging request at virtual address 00d98c27
PC is at dma_direct_map_sg
 sdio_memcpy_fromio ← xradio_reg_read ← xradio_load_firmware
```

Fix (`patches/xradio-6.18-api.patch`, `sdio.c`): detect non-linear buffers with
`is_vmalloc_addr()` and bounce them through a 4 KB `kmalloc` chunk; large
transfers already used `kmalloc`.

Two earlier fixes were also required for `ieee80211_alloc_hw_nm()` to accept the
driver at all: `wake_tx_queue` (`ieee80211_handle_wake_tx_queue`) and the
emulated channel-context ops (`ieee80211_emulate_*_chanctx`).

### 2. "Board won't boot after moving to the new SD card": PARTUUID drift

After imaging the old card onto the new 120 GB card and running
`parted resizepart`, `parted` rewrote the MBR and **changed the disk signature**
from `0x03d7648a` to `0xe740c7da`. `root=PARTUUID=03d7648a-01` no longer
matched, so the kernel panicked, `panic=10` rebooted, and it looped forever
without ever reaching systemd (which is why the boot-guard state file was
never created). Restoring bytes 440-443 of the MBR to `8a 64 d7 03` fixed it.
See `docs/CARD-REPLACEMENT.md`.

## Safety nets kept

* `RuntimeWatchdogSec=15` — sunxi watchdog (16 s max) reboots the board if the
  kernel hard-locks.
* `panic=10` in the kernel command line — panics reboot automatically.
* `xradio-bootguard.service` + `xradio-bootok.timer` — if a boot with WiFi
  enabled never reaches the 75 s "ok" marker, the next boot automatically writes
  `blacklist xradio_wlan` and comes up on Ethernet.

## Driver fixes applied on top of the port

`patches/xradio-6.18-fixes.patch` (see `docs/PORTING.md` §3) fixes, among other
things, the deadlock that could wedge `wlan0` on disconnect: `xradio_unjoin_work()`
ran `cancel_work_sync()` on work queued to its own single-threaded workqueue.
These fixes build cleanly and change no API; the on-hardware columns above were
measured **before** they landed, so re-run the checklist on the next flash.

## Remaining polish

* `xradio` logs `TXRX-WRN: received frame has no key status` during association
  (driver verbosity, not functional); it is rate-limited since the fixes patch
  instead of printing once per frame.
* Old 5.15 kernel + DTB stay on `/boot` as `*.pre-6.18` with
  `/boot/rollback-6.18.sh`.
