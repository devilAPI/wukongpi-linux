# Cloning to a new SD card

This is the procedure that was used to move the 4 GB system to a 120 GB card.
**The PARTUUID step is not optional** — skipping it produces a board that loops
on kernel panic without ever reaching systemd.

```sh
# 1. with the old card inserted (e.g. /dev/mmcblk0), unmount and image it
sudo udisksctl unmount -b /dev/mmcblk0p1
sudo dd if=/dev/mmcblk0 of=wukongpi-old-card.img bs=4M conv=noerror,sync status=progress

# 2. swap cards, then write the image to the new card
sudo dd if=wukongpi-old-card.img of=/dev/mmcblk0 bs=4M conv=fsync status=progress

# 3. grow the partition + filesystem (only if the new card is larger)
sudo parted -s /dev/mmcblk0 resizepart 1 100%
sudo blockdev --rereadpt /dev/mmcblk0
sudo e2fsck -f -y /dev/mmcblk0p1
sudo resize2fs /dev/mmcblk0p1

# 4. RESTORE THE MBR DISK SIGNATURE
#    parted/fdisk rewrite the 4-byte disk ID at offset 440, changing
#    PARTUUID from 03d7648a-01 to something else. boot.cmd hardcodes
#    root=PARTUUID=03d7648a-01, so the kernel will panic and reboot forever
#    until the signature matches again.
printf '\x8a\x64\xd7\x03' | sudo dd of=/dev/mmcblk0 bs=1 seek=440 conv=notrunc
sync
```

Check it:

```sh
sudo dd if=/dev/mmcblk0 bs=512 count=1 2>/dev/null | od -A d -t x1 | sed -n '28p'
# bytes 440-443 must read: 8a 64 d7 03
```

Notes:

* Steps 1–2 were run from a privileged container (`--device /dev/mmcblk0`) in
  this setup, since the desktop user was not in the `disk` group.
* `panic=10` in the boot args means a missing root keeps rebooting, which is
  why the board stays unreachable instead of hanging once.
* A newly fsck'd image drops the `xradio-bootguard` state file; the guard
  starts fresh on the next boot.
