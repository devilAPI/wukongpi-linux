# Cloning to a new SD card

This is the procedure that was used to move the 4 GB system to a 120 GB card.
**The PARTUUID step is not optional** — skipping it produces a board that loops
on kernel panic without ever reaching systemd.

```sh
# 1. with the old card inserted, unmount and image it.
#    Swap conv=noerror for a fresh card: with a failing card it zero-fills the
#    unreadable blocks and you get a silently corrupt image instead of an error.
sudo udisksctl unmount -b /dev/mmcblk0p1
sudo dd if=/dev/mmcblk0 of=wukongpi-old-card.img bs=4M conv=fsync status=progress

# 2. swap cards -- check with `lsblk` that the device node is still the one you
#    think it is before writing, then write the image
lsblk
sudo dd if=wukongpi-old-card.img of=/dev/mmcblk0 bs=4M conv=fsync status=progress

# 3. grow the partition + filesystem (only if the new card is larger)
sudo parted -s /dev/mmcblk0 resizepart 1 100%
sudo blockdev --rereadpt /dev/mmcblk0
sudo e2fsck -f -y /dev/mmcblk0p1
sudo resize2fs /dev/mmcblk0p1

# 4. MAKE boot.scr MATCH THE NEW CARD'S PARTUUID
#    parted/fdisk rewrite the 4-byte MBR disk signature at offset 440, so the
#    PARTUUID changes. boot.scr hardcodes root=PARTUUID=<id>-01, so the kernel
#    panics and reboots forever until they match again.
#
#    Do NOT paste somebody else's disk id into the MBR: read the id the boot
#    script actually wants and regenerate boot.scr for this card instead.
sudo mount /dev/mmcblk0p1 /mnt
uuid=$(sudo blkid -s PTUUID -o value /dev/mmcblk0) || { echo "cannot read PTUUID"; exit 1; }
grep -o 'PARTUUID=[0-9a-f-]*' /mnt/boot/boot.cmd 2>/dev/null || strings /mnt/boot/boot.scr | grep -o 'PARTUUID=[0-9a-f-]*'
echo "card PTUUID: $uuid  -> expected root=PARTUUID=$uuid-01"

sed -i "s/root=PARTUUID=[0-9a-f-]*-01/root=PARTUUID=$uuid-01/" boot.cmd
sudo apt-get install -y u-boot-tools      # mkimage
mkimage -C none -A arm -T script -d boot.cmd boot.scr
sudo cp boot.scr /mnt/boot/boot.scr
sudo umount /mnt
sync
```

Check it:

```sh
sudo blkid -s PTUUID -o value /dev/mmcblk0     # disk id, e.g. 03d7648a
grep -o 'PARTUUID=[0-9a-f-]*' /mnt/boot/boot.cmd   # must be <that id>-01
# after booting: cat /proc/cmdline | grep -o 'root=[^ ]*'
```

Notes:

* Steps 1–2 were run from a privileged container (`--device /dev/mmcblk0`) in
  this setup, since the desktop user was not in the `disk` group.
* `panic=10` in the boot args means a missing root keeps rebooting, which is
  why the board stays unreachable instead of hanging once.
* A newly fsck'd image drops the `xradio-bootguard` state file; the guard
  starts fresh on the next boot.
