#!/bin/sh
# Install the Linux 6.18 kernel on the Wukong Pi (run as root ON the Pi).
#
# Usage:  ./install-6.18.sh /path/to/wukongpi-6.18-kernel
#
# Layout expected in the payload directory:
#   zImage
#   sun8i-h2-plus-wukongpi.dtb
#   lib/modules/<version>/...
#   config-<version>
#   System.map-<version>
#
# The current kernel is backed up next to the files it replaces; a rollback
# script is written to /boot/rollback-6.18.sh.
set -eu

PAYLOAD="${1:?usage: install-6.18.sh <payload-dir>}"
KVER="${KVER:-6.18.67}"
BOOT=/boot

[ "$(id -u)" = 0 ] || { echo "run as root"; exit 1; }
[ -x "$PAYLOAD/zImage" ] || chmod +x "$PAYLOAD/zImage" 2>/dev/null || true
[ -f "$PAYLOAD/zImage" ] || { echo "missing $PAYLOAD/zImage"; exit 1; }
[ -f "$PAYLOAD/sun8i-h2-plus-wukongpi.dtb" ] || { echo "missing dtb"; exit 1; }

echo ">> backing up current boot files"
cp -a "$BOOT/zImage" "$BOOT/zImage.pre-6.18" 2>/dev/null || true
cp -a "$BOOT/dtb/sun8i-h2-plus-wukongpi.dtb" "$BOOT/sun8i-h2-plus-wukongpi.dtb.pre-6.18" 2>/dev/null || true

echo ">> installing kernel + dtb"
cp "$PAYLOAD/zImage" "$BOOT/zImage"
cp "$PAYLOAD/sun8i-h2-plus-wukongpi.dtb" "$BOOT/dtb/sun8i-h2-plus-wukongpi.dtb"
cp "$PAYLOAD/config-$KVER" "$BOOT/config-$KVER" 2>/dev/null || true
cp "$PAYLOAD/System.map-$KVER" "$BOOT/System.map-$KVER" 2>/dev/null || true

echo ">> installing modules into /lib/modules/$KVER"
rm -rf "/lib/modules/$KVER"
cp -a "$PAYLOAD/lib/modules/$KVER" /lib/modules/
chmod -R a+rX "/lib/modules/$KVER"
depmod -a "$KVER"

# XR819 WiFi is not yet reliable on 6.18 (probe can hang the boot), so it is
# blacklisted by default. Re-enable with XRADIO=1 once the driver is fixed.
if [ "${XRADIO:-0}" = "1" ]; then
	rm -f /etc/modprobe.d/wukongpi-xradio.conf
else
	echo "blacklist xradio_wlan" > /etc/modprobe.d/wukongpi-xradio.conf
fi

# Hardware watchdog: the sunxi watchdog caps at 16 s, so 15 s is used; a hard
# kernel hang then reboots the board instead of leaving it unreachable.
if grep -q '^RuntimeWatchdogSec=' /etc/systemd/system.conf; then
	sed -i 's/^RuntimeWatchdogSec=.*/RuntimeWatchdogSec=15/' /etc/systemd/system.conf
else
	sed -i '/^\[Manager\]/a RuntimeWatchdogSec=15' /etc/systemd/system.conf
fi
systemctl daemon-reexec 2>/dev/null || true

# On 6.18 the expansion-board peripherals (IR, codec, USB2/3) are enabled
# natively by the board DTS, so the configfs overlay unit is not needed.
if systemctl list-unit-files | grep -q wukongpi-expansion-overlays.service; then
	echo ">> disabling configfs overlay unit (native in 6.18 DTS)"
	systemctl disable wukongpi-expansion-overlays.service 2>/dev/null || true
fi

cat > "$BOOT/rollback-6.18.sh" <<'EOF'
#!/bin/sh
# Restore the pre-6.18 kernel and reboot.
set -e
[ -f /boot/zImage.pre-6.18 ] && cp -a /boot/zImage.pre-6.18 /boot/zImage
[ -f /boot/sun8i-h2-plus-wukongpi.dtb.pre-6.18 ] && \
	cp -a /boot/sun8i-h2-plus-wukongpi.dtb.pre-6.18 /boot/dtb/sun8i-h2-plus-wukongpi.dtb
echo "restored; reboot to boot the old kernel"
EOF
chmod +x "$BOOT/rollback-6.18.sh"

echo ">> done. Reboot to boot $KVER."
echo "   If it does not come back, put the SD card in another machine and run:"
echo "     cp /boot/zImage.pre-6.18 /boot/zImage"
echo "     cp /boot/sun8i-h2-plus-wukongpi.dtb.pre-6.18 /boot/dtb/sun8i-h2-plus-wukongpi.dtb"
