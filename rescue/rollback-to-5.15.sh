#!/bin/sh
# Run on ANOTHER machine with the Pi's SD card mounted (e.g. /mnt).
# Restores the pre-6.18 kernel and device tree.
set -eu
MNT="${1:?usage: rollback-to-5.15.sh /path/to/mounted-root}"

[ -f "$MNT/boot/zImage.pre-6.18" ] && cp -a "$MNT/boot/zImage.pre-6.18" "$MNT/boot/zImage"
[ -f "$MNT/boot/sun8i-h2-plus-wukongpi.dtb.pre-6.18" ] && \
	cp -a "$MNT/boot/sun8i-h2-plus-wukongpi.dtb.pre-6.18" \
	      "$MNT/boot/dtb/sun8i-h2-plus-wukongpi.dtb"
echo "restored 5.15 kernel on $MNT"
