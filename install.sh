#!/bin/sh
# Install the Linux 6.18 kernel on the Wukong Pi (run as root ON the Pi).
#
# Usage:  ./install.sh /path/to/wukongpi-6.18-kernel
#
# Layout expected in the payload directory (the release tarball):
#   zImage
#   sun8i-h2-plus-wukongpi.dtb
#   lib/modules/<version>/...
#   config-<version>
#   System.map-<version>
#
# The current kernel is backed up next to the files it replaces; a rollback
# script is written to /boot/rollback-6.18.sh.
#
# Environment:
#   KVER    kernel version (default: the module tree carried by the payload)
#   XRADIO  1 = enable XR819 WiFi with boot-fallback guard (default)
#           0 = blacklist xradio_wlan
set -eu

PAYLOAD="${1:?usage: install.sh <payload-dir>}"
BOOT=/boot

die() { echo "!! $*" >&2; exit 1; }

[ "$(id -u)" = 0 ] || die "run as root"

# --- what are we installing? ------------------------------------------------
[ -f "$PAYLOAD/zImage" ] || die "missing $PAYLOAD/zImage"
[ -f "$PAYLOAD/sun8i-h2-plus-wukongpi.dtb" ] || die "missing dtb in $PAYLOAD"

# KVER: an explicit KVER= wins, otherwise the payload must carry exactly one
# module tree. Picking the first of several with `ls | head -1` installed
# modules for the wrong kernel.
if [ -z "${KVER:-}" ]; then
	trees=$(ls -1d "$PAYLOAD"/lib/modules/*/ 2>/dev/null | wc -l)
	[ "$trees" = 1 ] || die "payload carries $trees module trees; set KVER= explicitly"
	KVER=$(basename "$(ls -1d "$PAYLOAD"/lib/modules/*/)")
fi
case "$KVER" in
	''|.*|*/*|*[!0-9A-Za-z._-]*) die "refusing suspicious kernel version '$KVER'" ;;
esac
[ -d "$PAYLOAD/lib/modules/$KVER" ] || die "payload has no modules for $KVER"
[ -f "$PAYLOAD/zImage" ] || die "payload has no zImage"

# --- back up once, never overwrite -----------------------------------------
# Re-installing must not replace zImage.pre-6.18 with a 6.18 image: that is the
# only way back to 5.15.
echo ">> backing up current boot files (first install only)"
[ -e "$BOOT/zImage.pre-6.18" ] || cp -a "$BOOT/zImage" "$BOOT/zImage.pre-6.18" 2>/dev/null || true
[ -e "$BOOT/sun8i-h2-plus-wukongpi.dtb.pre-6.18" ] || \
	cp -a "$BOOT/dtb/sun8i-h2-plus-wukongpi.dtb" \
	      "$BOOT/sun8i-h2-plus-wukongpi.dtb.pre-6.18" 2>/dev/null || true

# --- modules first ---------------------------------------------------------
# If the module copy fails, the old kernel is still in /boot and the board
# still boots; the reverse order would leave a kernel with no modules.
echo ">> installing modules into /lib/modules/$KVER"
rm -rf "/lib/modules/$KVER"
cp -a "$PAYLOAD/lib/modules/$KVER" /lib/modules/ || die "could not copy modules for $KVER"
chmod -R a+rX "/lib/modules/$KVER"
depmod -a "$KVER" || echo "   (depmod failed - modules are installed but unindexed)"

echo ">> installing kernel + dtb"
cp "$PAYLOAD/zImage" "$BOOT/zImage"
cp "$PAYLOAD/sun8i-h2-plus-wukongpi.dtb" "$BOOT/dtb/sun8i-h2-plus-wukongpi.dtb"
cp "$PAYLOAD/config-$KVER" "$BOOT/config-$KVER" 2>/dev/null || true
cp "$PAYLOAD/System.map-$KVER" "$BOOT/System.map-$KVER" 2>/dev/null || true

echo ">> installing XR819 boot-fallback guard"
cat > /usr/local/sbin/xradio-bootguard.sh <<'EOS'
#!/bin/sh
# XR819 boot fallback guard.
# If the previous boot never reached the 75s "ok" marker, the WiFi module
# probe hung: blacklist it automatically so the board always comes back.
STATE=/etc/wukongpi/xradio-boot.state
CONF=/etc/modprobe.d/wukongpi-xradio.conf
mkdir -p /etc/wukongpi
prev=""
[ -f "$STATE" ] && prev=$(cat "$STATE" 2>/dev/null)
if [ "$prev" = "trying" ]; then
	echo "blacklist xradio_wlan" > "$CONF"
	echo "failed" > "$STATE"
	sync
	exit 0
fi
if [ ! -f "$CONF" ]; then
	echo "trying" > "$STATE"
	sync
fi
EOS
chmod 755 /usr/local/sbin/xradio-bootguard.sh

cat > /usr/local/sbin/xradio-bootok.sh <<'EOS'
#!/bin/sh
# Mark the boot successful once the system has been up for 75s.
# If the marker cannot be written (full or read-only rootfs) the guard would
# blacklist WiFi on the next boot even though this boot was fine, so say so.
STATE=/etc/wukongpi/xradio-boot.state
CONF=/etc/modprobe.d/wukongpi-xradio.conf
[ -f "$CONF" ] && exit 0
mkdir -p /etc/wukongpi 2>/dev/null
if ! echo ok > "$STATE" 2>/dev/null; then
	logger -t xradio-bootok "cannot write $STATE - WiFi guard will trip on next boot"
	exit 1
fi
sync
EOS
chmod 755 /usr/local/sbin/xradio-bootok.sh

cat > /etc/systemd/system/xradio-bootguard.service <<'EOS'
[Unit]
Description=XR819 WiFi boot fallback guard
DefaultDependencies=no
Before=systemd-udevd.service

[Service]
Type=oneshot
ExecStart=/usr/local/sbin/xradio-bootguard.sh

[Install]
WantedBy=sysinit.target
EOS

cat > /etc/systemd/system/xradio-bootok.service <<'EOS'
[Unit]
Description=Mark boot successful for the XR819 fallback guard

[Service]
Type=oneshot
ExecStart=/usr/local/sbin/xradio-bootok.sh
EOS

cat > /etc/systemd/system/xradio-bootok.timer <<'EOS'
[Unit]
Description=Mark boot successful 75s after boot (XR819 guard)

[Timer]
OnBootSec=75s
AccuracySec=5s
Unit=xradio-bootok.service

[Install]
WantedBy=timers.target
EOS

mkdir -p /etc/systemd/system/sysinit.target.wants /etc/systemd/system/timers.target.wants
ln -sf ../xradio-bootguard.service /etc/systemd/system/sysinit.target.wants/xradio-bootguard.service
ln -sf ../xradio-bootok.timer /etc/systemd/system/timers.target.wants/xradio-bootok.timer
systemctl daemon-reload 2>/dev/null || true

if [ "${XRADIO:-1}" = "0" ]; then
	echo "blacklist xradio_wlan" > /etc/modprobe.d/wukongpi-xradio.conf
else
	rm -f /etc/modprobe.d/wukongpi-xradio.conf
	rm -rf /etc/wukongpi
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
# `[ -f x ] && cp` would abort the script under set -e when the first test
# fails, so restore whatever exists independently.
set -e
restored=0
if [ -f /boot/zImage.pre-6.18 ]; then
	cp -a /boot/zImage.pre-6.18 /boot/zImage && restored=1
fi
if [ -f /boot/sun8i-h2-plus-wukongpi.dtb.pre-6.18 ]; then
	cp -a /boot/sun8i-h2-plus-wukongpi.dtb.pre-6.18 \
	      /boot/dtb/sun8i-h2-plus-wukongpi.dtb && restored=1
fi
[ "$restored" = 1 ] || { echo "no *.pre-6.18 backup found in /boot" >&2; exit 1; }
echo "restored; reboot to boot the old kernel"
EOF
chmod +x "$BOOT/rollback-6.18.sh"

echo ">> done. Reboot to boot $KVER."
echo "   If it does not come back, put the SD card in another machine and run:"
echo "     cp /boot/zImage.pre-6.18 /boot/zImage"
echo "     cp /boot/sun8i-h2-plus-wukongpi.dtb.pre-6.18 /boot/dtb/sun8i-h2-plus-wukongpi.dtb"
