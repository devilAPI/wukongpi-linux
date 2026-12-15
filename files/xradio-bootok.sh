#!/bin/sh
# Mark the boot successful once the system has been up for 75s.
STATE=/etc/wukongpi/xradio-boot.state
CONF=/etc/modprobe.d/wukongpi-xradio.conf
[ -f "$CONF" ] && exit 0
mkdir -p /etc/wukongpi
echo ok > "$STATE"
sync
