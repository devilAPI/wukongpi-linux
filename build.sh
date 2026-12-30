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
set -eu

KV="${KV:-v6.18.71}"
JOBS="${JOBS:-$(nproc)}"
ROOT="$(cd "$(dirname "$0")" && pwd)"
LINUX="$ROOT/linux"

cd "$ROOT"

if [ ! -d "$LINUX" ]; then
	echo ">> cloning linux $KV"
	git clone --depth 1 --branch "$KV" \
		https://git.kernel.org/pub/scm/linux/kernel/git/stable/linux.git "$LINUX"
fi

cd "$LINUX"

echo ">> installing board DTS"
cp "$ROOT/dts/sun8i-h2-plus-wukongpi.dts" arch/arm/boot/dts/allwinner/
if ! grep -q 'sun8i-h2-plus-wukongpi.dtb' arch/arm/boot/dts/allwinner/Makefile; then
	sed -i 's#^\tsun8i-h2-plus-orangepi-zero-interface-board.dtb \\#\tsun8i-h2-plus-orangepi-zero-interface-board.dtb \\\n\tsun8i-h2-plus-wukongpi.dtb \\#' \
		arch/arm/boot/dts/allwinner/Makefile
fi

echo ">> installing xradio (XR819) driver"
if [ ! -d drivers/net/wireless/xradio ]; then
	mkdir -p drivers/net/wireless/xradio
	cp "$ROOT"/vendor/xradio/*.c "$ROOT"/vendor/xradio/*.h drivers/net/wireless/xradio/
	cp "$ROOT"/vendor/xradio/Makefile drivers/net/wireless/xradio/
	sed 's/---help---/help/g' "$ROOT"/vendor/xradio/Kconfig > drivers/net/wireless/xradio/Kconfig
	grep -q 'obj-$(CONFIG_WLAN_VENDOR_XRADIO) += xradio/' drivers/net/wireless/Makefile || \
		echo 'obj-$(CONFIG_WLAN_VENDOR_XRADIO) += xradio/' >> drivers/net/wireless/Makefile
	grep -q 'source "drivers/net/wireless/xradio/Kconfig"' drivers/net/wireless/Kconfig || \
		sed -i '/source "drivers\/net\/wireless\/ti\/Kconfig"/a source "drivers/net/wireless/xradio/Kconfig"' \
			drivers/net/wireless/Kconfig
	patch -p1 --forward < "$ROOT/patches/xradio-6.18-api.patch"
fi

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
