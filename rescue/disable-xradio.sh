#!/bin/sh
# Run on ANOTHER machine with the Pi's SD card mounted (e.g. /mnt).
# Prevents the (currently unstable) XR819 driver from loading at boot.
set -eu
MNT="${1:?usage: disable-xradio.sh /path/to/mounted-root}"
KVER="${KVER:-6.18.67}"

mkdir -p "$MNT/etc/modprobe.d"
echo "blacklist xradio_wlan" > "$MNT/etc/modprobe.d/wukongpi-xradio.conf"

# belt and braces: make the module unloadable even if modprobe is bypassed
if [ -f "$MNT/lib/modules/$KVER/kernel/drivers/net/wireless/xradio/xradio_wlan.ko" ]; then
	mv "$MNT/lib/modules/$KVER/kernel/drivers/net/wireless/xradio/xradio_wlan.ko" \
	   "$MNT/lib/modules/$KVER/kernel/drivers/net/wireless/xradio/xradio_wlan.ko.disabled"
fi

echo "xradio disabled on $MNT (kernel $KVER)."
echo "On the Pi after boot: depmod -a $KVER   # refresh the module index"
