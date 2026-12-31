# Install, verify, roll back

The Pi boots from `boot.scr`, which loads **fixed paths**:

```
/boot/zImage
/boot/dtb/sun8i-h2-plus-wukongpi.dtb
```

There is no initramfs and no distro kernel-package integration, so installing a
kernel means replacing those two files plus `/lib/modules/<version>`.

## Install

Copy `wukongpi-6.18-kernel.tar.gz` and `install.sh` to the Pi, then:

```sh
mkdir -p payload
tar xzf wukongpi-6.18-kernel.tar.gz -C payload
sudo ./install.sh payload     # KVER=… only to override the payload
sudo reboot
```

If that reports `sudo: ./install.sh: command not found`, the checkout lost the
execute bit — run `sudo sh install.sh payload` (or `chmod +x install.sh`).

`install.sh` takes the kernel version from `payload/lib/modules/<version>` and
refuses to guess if the payload carries more than one; `KVER=` still overrides it.
Run behind `sudo env KVER=… ` if you do override, and note `sudo XRADIO=0` to
blacklist the WiFi module.

What the installer does:

1. Backs up `zImage` → `/boot/zImage.pre-6.18` and the DTB → `/boot/dtb/…pre-6.18`.
   These are written **once**; a second install never overwrites them, so 5.15
   stays reachable.
2. Replaces `/lib/modules/<version>` (6.18.71 for a release build) and runs
   `depmod`. This happens *before* the kernel is touched, so a failed copy leaves
   the working kernel in place.
3. Copies the new `zImage`, DTB, `config-*`, `System.map-*`.
4. Installs the XR819 boot guard (`/usr/local/sbin/xradio-boot{guard,ok}.sh`,
   `xradio-bootguard.service`, `xradio-bootok.timer`) unless `XRADIO=0`.
5. Sets `RuntimeWatchdogSec=15` in `/etc/systemd/system.conf` and re-execs systemd.
5. Disables `wukongpi-expansion-overlays.service` — on 6.18 the expansion-board
   peripherals are enabled natively by the DTS, so the runtime configfs overlays
   must not be applied a second time.
6. Writes `/boot/rollback-6.18.sh`.

## Verify after boot

```sh
uname -r                       # 6.18.71
dmesg | grep -i xradio         # xradio driver probe
ls /dev/lirc0                  # IR receiver from the interface board
cat /proc/asound/cards         # "H3 Audio Codec"
lsusb -t                       # 4 host controllers / 8 root hubs
ip -br link                    # end0 + wlan0
systemctl is-active pihole-FTL
```

## Roll back

If the board boots the new kernel but something is wrong:

```sh
sudo /boot/rollback-6.18.sh
sudo reboot
```

If the board does **not** come back at all, power it off, put the SD card in
another machine and restore the two files:

```sh
cp /boot/zImage.pre-6.18 /boot/zImage
cp /boot/sun8i-h2-plus-wukongpi.dtb.pre-6.18 /boot/dtb/sun8i-h2-plus-wukongpi.dtb
```

A serial console on `ttyS0` (115200 8N1) shows the whole boot and is the fastest
way to see what failed.

## Notes

* The XR819 firmware is already on the image in `/lib/firmware/xr819/` and is
  reused as-is.
* File system needs ~150 MB free for the new modules.
* U-Boot is not touched.
