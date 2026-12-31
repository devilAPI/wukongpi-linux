#!/bin/sh
# Reproducible build of Linux 6.18.y for the Wukong Pi (Allwinner H2+,
# Orange Pi Zero form factor).
#
# Produces arch/arm/boot/zImage, the board DTB and the module tree
# (including the out-of-tree xradio XR819 driver) under ./linux.
#
# Requirements: Debian 13-ish userland with gcc-arm-linux-gnueabihf,
# git, bison, flex, libssl-dev, libelf-dev, bc, kmod, device-tree-compiler.
#
#   KV=v6.18.71 ./build.sh
#
# KV may carry a package-revision suffix (v6.18.71-2): the kernel tag that gets
# cloned is always the part before the dash, because the suffix only names this
# repository's package revision, not an upstream tag.
set -eu

KV="${KV:-v6.18.71}"
KTAG="${KV%%-*}"
JOBS="${JOBS:-$(nproc)}"
ROOT="$(cd "$(dirname "$0")" && pwd)"
LINUX="$ROOT/linux"

cd "$ROOT"

if [ ! -d "$LINUX" ]; then
	echo ">> cloning linux $KTAG"
	git clone --depth 1 --branch "$KTAG" \
		https://git.kernel.org/pub/scm/linux/kernel/git/stable/linux.git "$LINUX"
fi

cd "$LINUX"

DTB_MAKEFILE=arch/arm/boot/dts/allwinner/Makefile

echo ">> installing board DTS"
cp "$ROOT/dts/sun8i-h2-plus-wukongpi.dts" arch/arm/boot/dts/allwinner/
if ! grep -q 'sun8i-h2-plus-wukongpi.dtb' "$DTB_MAKEFILE"; then
	sed -i 's#^\tsun8i-h2-plus-orangepi-zero-interface-board.dtb \\#\tsun8i-h2-plus-orangepi-zero-interface-board.dtb \\\n\tsun8i-h2-plus-wukongpi.dtb \\#' \
		"$DTB_MAKEFILE"
fi
# The hook above matches one exact upstream line; if that changes, fail loudly
# here instead of silently building no DTB (which only shows up in package.sh).
grep -q 'sun8i-h2-plus-wukongpi.dtb' "$DTB_MAKEFILE" || {
	echo "!! could not hook the board DTS into $DTB_MAKEFILE" >&2
	echo "!! expected a 'sun8i-h2-plus-orangepi-zero-interface-board.dtb' line" >&2
	exit 1
}

# The driver is vendored (no local edits, see docs/PORTING.md) and then patched:
#   1. xradio-6.18-api.patch   - 5.13 -> 6.18 mac80211/timer/SDIO API port
#   2. xradio-6.18-fixes.patch - the driver bugs found in review
# A stamp keyed on both patches makes reruns deterministic: an interrupted run
# that left the directory half-copied or half-patched is redone from vendor/.
STAMP="$LINUX/.wukongpi-xradio-stamp"
WANT=$(cat "$ROOT"/patches/xradio-6.18-api.patch "$ROOT"/patches/xradio-6.18-fixes.patch | sha256sum | cut -d' ' -f1)

if [ "$(cat "$STAMP" 2>/dev/null)" != "$WANT" ]; then
	echo ">> installing xradio (XR819) driver"
	rm -rf drivers/net/wireless/xradio
	mkdir -p drivers/net/wireless/xradio
	cp "$ROOT"/vendor/xradio/*.c "$ROOT"/vendor/xradio/*.h drivers/net/wireless/xradio/
	cp "$ROOT"/vendor/xradio/Makefile drivers/net/wireless/xradio/
	sed 's/---help---/help/g' "$ROOT"/vendor/xradio/Kconfig > drivers/net/wireless/xradio/Kconfig
	for p in xradio-6.18-api.patch xradio-6.18-fixes.patch; do
		echo ">> applying $p"
		patch -p1 --forward < "$ROOT/patches/$p" || {
			echo "!! $p did not apply cleanly" >&2
			exit 1
		}
	done
	echo "$WANT" > "$STAMP"
fi

grep -q 'obj-$(CONFIG_WLAN_VENDOR_XRADIO) += xradio/' drivers/net/wireless/Makefile || \
	echo 'obj-$(CONFIG_WLAN_VENDOR_XRADIO) += xradio/' >> drivers/net/wireless/Makefile
grep -q 'source "drivers/net/wireless/xradio/Kconfig"' drivers/net/wireless/Kconfig || \
	sed -i '/source "drivers\/net\/wireless\/ti\/Kconfig"/a source "drivers/net/wireless/xradio/Kconfig"' \
		drivers/net/wireless/Kconfig

echo ">> configuring"
if [ ! -f .config ]; then
	cp "$ROOT/config/base.config" .config
fi
# LOCALVERSION= is set (to empty) on purpose: without it scripts/setlocalversion
# appends "-dirty" to a cloned-with-local-edits tree, and the module tree would
# land in /lib/modules/$KV-dirty while install.sh looks up /lib/modules/$KV.
make ARCH=arm CROSS_COMPILE=arm-linux-gnueabihf- LOCALVERSION= olddefconfig

echo ">> building (using $JOBS jobs)"
make -j"$JOBS" ARCH=arm CROSS_COMPILE=arm-linux-gnueabihf- LOCALVERSION= zImage modules dtbs

echo ">> kernelrelease: $(make -s ARCH=arm CROSS_COMPILE=arm-linux-gnueabihf- LOCALVERSION= kernelrelease)"
echo ">> done"
ls -l arch/arm/boot/zImage arch/arm/boot/dts/allwinner/sun8i-h2-plus-wukongpi.dtb
