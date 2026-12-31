# Recovery

If the board does not come back on the network after a reboot, the kernel is
hung before networking. Nothing can be fixed over SSH — you need one of the
paths below.

## 0. Try a power cycle once

Unplug power, wait 5 s, plug back in. If it returns, immediately disable the
unstable WiFi driver (see 1.) so it cannot hang the next boot.

## 1. Keep the data — disable the XR819 driver on the SD card

Card into any Linux machine:

```sh
lsblk                              # find the card, usually /dev/sdb1
sudo mkdir -p /mnt/sd
sudo mount /dev/sdb1 /mnt/sd
sudo ./rescue/disable-xradio.sh /mnt/sd
sudo umount /mnt/sd
```

This writes `/etc/modprobe.d/wukongpi-xradio.conf` (`blacklist xradio_wlan`)
and renames `xradio_wlan.ko`. Everything else — Pi-hole data, config, the 6.18
kernel — is untouched.

After boot, refresh the module index once:

```sh
depmod -a "$(ls /mnt/sd/lib/modules | head -1)"   # e.g. 6.18.71
```

## 2. Go back to the 5.15 kernel

The previous kernel and DTB are on the card as `*.pre-6.18`:

```sh
sudo mount /dev/sdb1 /mnt/sd
sudo ./rescue/rollback-to-5.15.sh /mnt/sd
sudo umount /mnt/sd
```

(or, on a running system, `sudo /boot/rollback-6.18.sh && sudo reboot`)

## 3. Fresh card — flash a known-good image

`debian13-wukongpi-6.18-safe.img` is a locally archived Debian 13 image (WiFi
blacklisted) kept outside this repository — it is not built by anything here.
If you do not have it, flash any Debian 13 image for the board and install the
release instead (`docs/INSTALL.md`), optionally with `XRADIO=0`:

```sh
sudo XRADIO=0 ./install.sh payload
```

## 4. Serial console (best for debugging)

Two options:

* **UART** on `ttyS0`, 115200 8N1 (3.3 V USB-UART adapter).
* **USB gadget**: the board runs `g_serial` on the OTG port (peripheral mode),
  so a micro-USB cable to a PC usually shows up as `/dev/ttyACM0`
  (`screen /dev/ttyACM0 115200`). A hang inside the driver still blocks this,
  but it shows the last kernel messages before the hang if you catch it early.

## Diagnosing the hang

When a serial console is available, add `console=ttyS0,115200 loglevel=7` to
the bootargs in `/boot/boot.cmd` (rebuild with
`mkimage -C none -A arm -T script -d /boot/boot.cmd /boot/boot.scr`), then look
for the last lines before silence — expected around
`xradio: XR819 device discovered` / `xradio_core_init()`.
