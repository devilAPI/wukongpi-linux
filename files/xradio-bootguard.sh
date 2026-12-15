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
